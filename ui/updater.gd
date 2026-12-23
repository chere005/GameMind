## Self-update for the desktop apps (Windows, macOS, Linux). Same file in every Mind app; UpdateCheck holds the logic.
## Checks <site>/<slug>/release.json at launch and every 6 h; a newer version shows a small bar at the bottom
## (Install / Later). Install downloads SHA256SUMS.txt and its signature, checks the signature with the key built
## into the app, downloads the platform asset and checks its SHA-256; any failure shows a message and runs nothing.
## Windows: runs the setup with /S /UPDATE and quits. macOS: unzips, checks codesign and the Team ID, then a detached
## script swaps the .app after this process exits and reopens it. Linux: untars, then a detached script replaces the
## folder's files (UpdateCheck.linux_plan) after this process exits and starts it again. Never on web or iOS.
## Never blocks play.
extends Control

signal refreshed  ## the offer, message or bar may have changed (the Info screen redraws)
signal checked(offer: Dictionary)  ## after every check; {} = nothing to offer
signal verified(path: String)  ## the asset is downloaded and verified
signal failed(message: String)
signal quit_requested  ## the update is ready to take over: App saves and quits

const INTERVAL := 6.0 * 3600.0
const STEP := 900.0  ## timers stop while the computer sleeps, so every step asks the clock whether a check is due
const ENV_FEED := "MIND_UPDATE_FEED"  ## test override of the feed URL (http://127.0.0.1 allowed then)

var os_name := OS.get_name()
var arch := Engine.get_architecture_name()
var running := UpdateCheck.running_version()
var feed := UpdateCheck.feed_url()
var cache_dir := OS.get_cache_dir().path_join(UpdateCheck.slug() + "-update")
var automatic := true  ## checks at launch and every 6 h
var launch := true  ## false: stop after the asset is verified (tests)
var offer := {}
var message := ""
var outcome := &""  ## the last check: &"" (none yet), &"checking", &"offer", &"current" (nothing newer) or &"failed"
var _loose := false  ## the feed came from the environment: plain http on loopback is accepted
var _hidden := false  ## "Later": no bar until the next launch
var _busy := false
var _checked_at := Time.get_unix_time_from_system()  ## the last check, or the launch
var _bar := PanelContainer.new()
var _label := Label.new()
var _install := Button.new()
var _later := Button.new()
var _styled := Color.TRANSPARENT

func _ready() -> void:
	theme = Theme.new()
	theme.default_font = preload("res://fonts/body.ttf")
	theme.set_font("font", "Button", preload("res://fonts/strong.ttf"))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_bar.add_child(row)
	row.add_child(_label)
	for b: Button in [_install, _later]:
		b.custom_minimum_size = Vector2(76, 32)
		row.add_child(b)
	_install.text = "Install"
	_later.text = "Later"
	_install.pressed.connect(install)
	_later.pressed.connect(hide_until_next_launch)
	add_child(_bar)
	_bar.visible = false
	resized.connect(_place)
	var env := OS.get_environment(ENV_FEED)
	if env != "":
		feed = env
		_loose = true
	if not UpdateCheck.supported(os_name) or DisplayServer.get_name() == "headless" or UpdateCheck.public_key() == "":
		return  # web, iOS, tests, and builds without the key (a private edition): never
	wipe(cache_dir)  # what an earlier update left (a running setup is skipped, the next launch gets it)
	if automatic:
		var timer := Timer.new()
		timer.wait_time = STEP
		timer.timeout.connect(_step)
		add_child(timer)
		timer.start()
		get_tree().create_timer(3.0).timeout.connect(check)

func _step() -> void:
	if due(Time.get_unix_time_from_system()):
		check()

func due(now: float) -> bool:
	return absf(now - _checked_at) >= INTERVAL

## Fetches the feed; returns the offer ({} = none) and shows the bar when there is one.
func check() -> Dictionary:
	if _busy or not UpdateCheck.supported(os_name):
		return {}
	_busy = true
	outcome = &"checking"
	_checked_at = Time.get_unix_time_from_system()
	var r := await _fetch(feed)
	_busy = false
	offer = {}
	outcome = &"failed"
	if r.get("ok", false):
		var data := UpdateCheck.parse_feed(r["body"].get_string_from_utf8())
		offer = UpdateCheck.offer(data, running, os_name, arch)
		if not data.is_empty() and not UpdateCheck.newer(data["version"], running):
			outcome = &"current"
		if not offer.is_empty() and not (_url_ok(offer["url"]) and _url_ok(offer["sums_url"]) and _url_ok(offer["sig_url"])):
			offer = {}
	if not offer.is_empty():
		outcome = &"offer"
	message = ""
	_refresh()
	checked.emit(offer)
	return offer

## The update button on the Info screen: only in the Mac and Windows desktop apps that update themselves.
func has_button() -> bool:
	return UpdateCheck.button(os_name)

## What that button says; `asked`: it was pressed since the screen opened.
func button_label(asked: bool) -> String:
	if not offer.is_empty():
		return message if _busy and message != "" else "Update to %s" % offer["version"]
	if asked:
		match outcome:
			&"checking": return "Checking…"
			&"current": return "Up to date"
			&"failed": return "Could not check. Try again"
	return "Check for updates"

## The button is pressed: install what was found, else check now. The bar shows again even after Later.
func press_button() -> void:
	_hidden = false
	_refresh()
	if offer.is_empty():
		check()
	else:
		install()

## Room the bar takes at the bottom of the window (0: it is not shown).
func bar_room() -> float:
	return size.y - _bar.position.y if _bar.visible else 0.0

func hide_until_next_launch() -> void:
	if not _busy:
		_hidden = true
		_refresh()

func install() -> void:
	if offer.is_empty() or _busy:
		return
	_busy = true
	_say("Downloading %s" % offer["version"])
	wipe(cache_dir)
	DirAccess.make_dir_recursive_absolute(cache_dir)
	var sums := await _fetch(offer["sums_url"])
	var sig := await _fetch(offer["sig_url"])
	if not sums.get("ok", false) or not sig.get("ok", false):
		_fail("Could not download the update.")
		return
	if not UpdateCheck.verify_signature(sums["body"], sig["body"]):
		_fail("The update is not signed by us. Nothing was installed.")
		return
	var path := cache_dir.path_join(offer["asset"])
	var got := await _fetch(offer["url"], path)
	if not got.get("ok", false):
		_fail("Could not download the update.")
		return
	if not UpdateCheck.file_matches(path, offer["asset"], UpdateCheck.parse_sums(sums["body"].get_string_from_utf8())):
		_fail("The download is damaged. Nothing was installed.")
		return
	verified.emit(path)
	if launch:
		_apply(path)
	else:
		_busy = false

func _apply(path: String) -> void:
	var err := ""
	match os_name:
		"Windows":
			err = _apply_windows(path)
		"Linux":
			err = _apply_linux(path)
		_:
			err = _apply_mac(path)
	if err != "":
		_fail(err)
		return
	quit_requested.emit()

func _apply_windows(setup: String) -> String:
	return "" if OS.create_process(setup, ["/S", "/UPDATE"]) > 0 else "Could not start the installer."

func _apply_mac(zip: String) -> String:
	var current := OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir()
	if not current.ends_with(".app"):
		return "Not running from an app. Nothing was installed."
	var parent := current.get_base_dir()
	var probe := parent.path_join(".update-probe-%d" % OS.get_process_id())
	if DirAccess.make_dir_absolute(probe) != OK:
		return "No permission to replace the app in %s." % parent
	DirAccess.remove_absolute(probe)
	var out := []
	var unpacked := cache_dir.path_join("unpacked")
	if OS.execute("/usr/bin/ditto", ["-x", "-k", zip, unpacked], out, true) != 0:
		return "Could not unpack the update."
	var fresh := ""
	for d in DirAccess.get_directories_at(unpacked):
		if d == UpdateCheck.app_name() + ".app":
			fresh = unpacked.path_join(d)
	if fresh == "":
		return "The update has no %s app." % UpdateCheck.app_name()
	out = []
	if OS.execute("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh], out, true) != 0:
		return "The update's signature is invalid. Nothing was installed."
	var team := _team(fresh)
	if team == "" or team != _team(current):
		return "The update comes from another developer. Nothing was installed."
	var script := cache_dir.path_join("apply.sh")
	var f := FileAccess.open(script, FileAccess.WRITE)
	if f == null:
		return "Could not prepare the update."
	f.store_string(MAC_SCRIPT)
	f.close()
	if OS.create_process("/bin/sh", [script, str(OS.get_process_id()), current, fresh, cache_dir]) <= 0:
		return "Could not start the update."
	return ""

## Waits for the app to exit, swaps the bundle (old aside, new in, old deleted; old back if anything fails), reopens it.
const MAC_SCRIPT := """#!/bin/sh
pid=$1; old=$2; new=$3; work=$4
n=0
while kill -0 "$pid" 2>/dev/null && [ "$n" -lt 200 ]; do sleep 0.3; n=$((n+1)); done
stage="$old.update-new"; aside="$old.update-old"
rm -rf "$stage" "$aside"
if ditto "$new" "$stage" && codesign --verify --deep --strict "$stage" && mv "$old" "$aside"; then
  if mv "$stage" "$old"; then rm -rf "$aside"; else mv "$aside" "$old"; rm -rf "$stage"; fi
else
  rm -rf "$stage"
fi
rm -rf "$work"
open "$old"
"""

func _apply_linux(archive: String) -> String:
	var unpacked := cache_dir.path_join("unpacked")
	DirAccess.make_dir_recursive_absolute(unpacked)
	var out := []
	if OS.execute("tar", ["-xzf", archive, "-C", unpacked], out, true) != 0:
		return "Could not unpack the update."
	var dirs := DirAccess.get_directories_at(unpacked)
	if dirs.size() != 1:
		return "The update has no %s folder." % UpdateCheck.app_name()
	var fresh := unpacked.path_join(dirs[0])
	var plan := UpdateCheck.linux_plan(OS.get_executable_path(), Array(DirAccess.get_files_at(fresh)))
	if plan.has("error"):
		return plan["error"]
	var probe := str(plan["dir"]).path_join(".update-probe-%d" % OS.get_process_id())
	if DirAccess.make_dir_absolute(probe) != OK:
		return "No permission to replace the app in %s." % plan["dir"]
	DirAccess.remove_absolute(probe)
	var script := cache_dir.path_join("apply.sh")
	var f := FileAccess.open(script, FileAccess.WRITE)
	if f == null:
		return "Could not prepare the update."
	f.store_string(LINUX_SCRIPT)
	f.close()
	var args := [script, str(OS.get_process_id()), plan["dir"], fresh, cache_dir, plan["exe"]]
	args.append_array(plan["files"])
	if OS.create_process("/bin/sh", args) <= 0:
		return "Could not start the update."
	return ""

## Waits for the app to exit; copies every file in beside its old one, then swaps them (old aside, new in);
## if any step fails every old file goes back and files the old folder lacked are removed.
## Then deletes the leftovers and starts the app again.
const LINUX_SCRIPT := """#!/bin/sh
pid=$1; dir=$2; new=$3; work=$4; exe=$5; shift 5
n=0
while kill -0 "$pid" 2>/dev/null && [ "$n" -lt 200 ]; do sleep 0.3; n=$((n+1)); done
ok=1; added=/
for f in "$@"; do cp "$new/$f" "$dir/.$f.update-new" || { ok=0; break; }; done
[ "$ok" = 1 ] && chmod 755 "$dir/.$exe.update-new" || ok=0
if [ "$ok" = 1 ]; then
  for f in "$@"; do
    if [ -e "$dir/$f" ]; then mv -f "$dir/$f" "$dir/.$f.update-old" || { ok=0; break; }; else added="$added$f/"; fi
    mv -f "$dir/.$f.update-new" "$dir/$f" || { ok=0; break; }
  done
fi
for f in "$@"; do
  if [ "$ok" = 1 ]; then rm -f "$dir/.$f.update-old"
  elif [ -e "$dir/.$f.update-old" ]; then mv -f "$dir/.$f.update-old" "$dir/$f"
  else case "$added" in *"/$f/"*) rm -f "$dir/$f" ;; esac
  fi
  rm -f "$dir/.$f.update-new"
done
rm -rf "$work"
cd "$dir" && nohup "./$exe" >/dev/null 2>&1 &
"""

static func _team(app: String) -> String:
	var out := []
	OS.execute("/usr/bin/codesign", ["-dvv", app], out, true)
	var m := RegEx.create_from_string("TeamIdentifier=(\\w+)").search("\n".join(out))
	return m.get_string(1) if m != null else ""

func _url_ok(url: String) -> bool:
	return url.begins_with("https://") or (_loose and url.begins_with("http://127.0.0.1"))

## {"ok": bool, "body": PackedByteArray}; `file` saves the body there instead.
func _fetch(url: String, file := "") -> Dictionary:
	if not _url_ok(url):
		return {}
	var http := HTTPRequest.new()
	http.timeout = 60
	http.accept_gzip = false
	if file == "":
		http.body_size_limit = 1 << 20
	else:
		http.download_file = file
	add_child(http)
	if http.request(url) != OK:
		http.queue_free()
		return {}
	var r: Array = await http.request_completed
	http.queue_free()
	return {"ok": r[0] == HTTPRequest.RESULT_SUCCESS and r[1] == 200, "body": r[3]}

func _fail(text: String) -> void:
	_busy = false
	wipe(cache_dir)
	_say(text)
	failed.emit(text)

func _say(text: String) -> void:
	message = text
	_refresh()

## Deletes a folder of files for good (never to the Recycle Bin / Trash).
static func wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for d in DirAccess.get_directories_at(dir):
		wipe(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

## Called by App with every redraw (theme changes).
func refresh() -> void:
	_refresh()

func _refresh() -> void:
	if not is_node_ready():
		return
	_bar.visible = not offer.is_empty() and not _hidden
	visible = _bar.visible  # App counts the visible screens: this is one only while the bar shows
	_label.text = message if message != "" else "Update to %s" % offer.get("version", "")
	_install.disabled = _busy
	_later.disabled = _busy
	if Style.color(&"bg") != _styled:
		_restyle()
	_place()
	refreshed.emit()

func _restyle() -> void:
	_styled = Style.color(&"bg")
	var ink := Style.color(&"text")
	var bar := StyleBoxFlat.new()
	bar.bg_color = Style.color(&"cell")
	bar.set_corner_radius_all(20)
	bar.set_content_margin_all(8)
	_bar.add_theme_stylebox_override("panel", bar)
	_label.add_theme_color_override("font_color", ink)
	for b: Button in [_install, _later]:
		b.add_theme_color_override("font_color", ink)
		b.add_theme_color_override("font_hover_color", ink)
		b.add_theme_color_override("font_pressed_color", ink)
		b.add_theme_color_override("font_disabled_color", Style.color(&"dim"))
		for state in ["normal", "hover", "pressed", "disabled"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Style.color(&"key" if state == "normal" else &"key_down")
			box.set_corner_radius_all(24)
			b.add_theme_stylebox_override(state, box)

func _place() -> void:
	if not is_node_ready() or not _bar.visible:
		return
	_bar.reset_size()
	var s := _bar.get_combined_minimum_size()
	_bar.size = s
	_bar.position = Vector2((size.x - s.x) / 2, size.y - s.y - 12)
