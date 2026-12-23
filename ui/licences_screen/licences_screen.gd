## Info opens first; in the Mac and Windows apps its first button checks for updates (updater.gd). Attribution reveals the licence notices (Notices.text(): Godot's, its components', the fonts'), read-only, in a scrolling list.
## Built the first time it is shown (the text is long). Scrolls by touch drag, wheel, Up/Down, PageUp/PageDown, Home/End.
## Emits back_pressed (button or Escape).
extends Control

signal back_pressed

const _BACK := "‹ Games"
const _LINKS := ["https://seancheren.com/support/", "https://seancheren.com/privacy/"]
const _ACTIONS := ["Support", "Privacy", "Attribution"]  ## after the update button, when there is one
const _CHUNK := 60  ## lines per Label

var open_link: Callable = OS.shell_open
var updater: Control:  ## App sets it
	set(value):
		updater = value
		if updater != null and not updater.refreshed.is_connected(_updated):
			updater.refreshed.connect(_updated)
var _asked := false  ## the update button was pressed since the screen opened
var _reading := false
var _focus := -1
var _scroll := ScrollContainer.new()
var _column := VBoxContainer.new()
var _labels: Array[Label] = []
var _built := false
var _styled := Color.TRANSPARENT

func _ready() -> void:
	add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.name = "Margin"
	_scroll.add_child(margin)
	margin.add_child(_column)
	_column.add_theme_constant_override("separation", 0)
	resized.connect(_layout)
	_layout()
	if visible:
		_set_reading(false)

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and visible:
		_focus = -1
		_asked = false
		_set_reading(false)

func _updated() -> void:
	_layout()
	queue_redraw()

## The buttons, top to bottom: "update" (the update button), then _ACTIONS.
func actions() -> Array:
	return (["update"] if updater != null and updater.has_button() else []) + _ACTIONS

func _set_reading(active: bool) -> void:
	_reading = active
	_scroll.visible = active
	if active:
		_build()
		_scroll.scroll_vertical = 0
	queue_redraw()

func _back() -> void:
	if _reading:
		_set_reading(false)
	else:
		back_pressed.emit()

func _choose(index: int) -> void:
	var id: String = actions()[index] if index >= 0 else ""
	if id == "update":
		_asked = true
		updater.press_button()
		queue_redraw()
	elif id == "Attribution":
		_set_reading(true)
	elif id != "":
		open_link.call(_LINKS[_ACTIONS.find(id)])

func action_rect(index: int) -> Rect2:
	var px := Style.px(self, &"label")
	var body := body_rect()
	var w := minf(20.0 * px, size.x * 0.86)
	var h := clampf(body.size.y * 0.134, 2.25 * px, 3.1 * px)
	var pitch := h * 1.19
	var center := body.get_center() + Vector2.DOWN * ((index - (actions().size() - 1) / 2.0) * pitch + 0.35 * h)
	return Rect2(center - Vector2(w, h) * 0.5, Vector2(w, h))

func _index(at: Vector2) -> int:
	for i in actions().size():
		if action_rect(i).has_point(at):
			return i
	return -1

func _menu() -> void:
	var first := action_rect(0)
	var h := first.size.y
	var ink := Style.color(&"link")
	var title := Vector2(size.x / 2, first.position.y - h * 0.95)
	Style.say(self, title, Edition.NAME, 0.58 * h, Style.color(&"heading-1"), first.size.x, 1, &"head")
	Style.say(self, title + Vector2.DOWN * h * 0.51, "Version " + str(ProjectSettings.get_setting("application/config/version")), 0.29 * h, Style.color(&"dim"), first.size.x)
	var list := actions()
	for i in list.size():
		var id: String = list[i]
		var r := action_rect(i)
		var fill := Style.color(&"key")
		Style.panel(self, r, fill.lerp(ink, 0.1) if i == _focus else fill, h / 2, ink if i == _focus else Color.TRANSPARENT)
		var y := r.get_center().y
		Style.say_left(self, r.position.x + h * 0.5, y, updater.button_label(_asked) if id == "update" else id, Style.px(self, &"label"), Style.color(&"text"), r.size.x - h * 1.5, true)
		var c := Vector2(r.end.x - h * 0.57, y)
		var d := h * 0.11
		var stroke := maxf(1.5, h * 0.04)
		if id == "update":  # a down arrow
			draw_line(c - Vector2(0, 1.4 * d), c + Vector2(0, 1.2 * d), ink, stroke, true)
			draw_polyline(PackedVector2Array([c + Vector2(-d, 0.2 * d), c + Vector2(0, 1.2 * d), c + Vector2(d, 0.2 * d)]), ink, stroke, true)
		elif id != "Attribution":
			draw_line(c + Vector2(-d, d), c + Vector2(d, -d), ink, stroke, true)
			draw_polyline(PackedVector2Array([c - Vector2(d, d), c + Vector2(d, -d), c + Vector2(d, d)]), ink, stroke, true)
		else:
			draw_polyline(PackedVector2Array([c + Vector2(-0.5 * d, -d), c + Vector2(0.5 * d, 0), c + Vector2(-0.5 * d, d)]), ink, stroke, true)

func _build() -> void:
	if _built:
		return
	_built = true
	var lines := reflow(Notices.text()).split("\n")
	for start in range(0, lines.size(), _CHUNK):
		var label := Label.new()
		label.text = "\n".join(lines.slice(start, start + _CHUNK))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_column.add_child(label)
		_labels.append(label)
	_styled = Color.TRANSPARENT
	_layout()
	queue_redraw()

## The notices with their hard-wrapped sentences joined, so the label wraps them to the window: a line joins the one
## before when it continues a sentence (starts in lower case, or follows a comma or a dangling OR/AND/OF/...).
static func reflow(text: String) -> String:
	var out := PackedStringArray()
	for line in text.split("\n"):
		var t := line.strip_edges()
		if not out.is_empty() and t != "" and out[-1] != "" and _continues(out[-1], t):
			out[-1] += " " + t
		else:
			out.append(t)
	return "\n".join(out)

static func _continues(prev: String, line: String) -> bool:
	if line.begins_with("==") or line.begins_with("Copyright") or line.begins_with("License:"):
		return false
	var first := line.unicode_at(0)
	if first >= 97 and first <= 122:
		return true
	if prev.ends_with(","):
		return true
	for w in [" OR", " AND", " OF", " THE", " IN", " FOR", " NO", " TO", " ANY", " A", " BY", " ON"]:
		if prev.ends_with(w):
			return true
	return false

func back_rect() -> Rect2:
	var px := Style.px(self, &"label")
	var h := maxf(minf(0.07 * size.y, 0.14 * size.x), 2.2 * px)
	return Rect2(0, 0, Style.width(_back_label(), px) + 1.2 * px, h)

func _back_label() -> String:
	return "‹ Info" if _reading else _BACK

## The area under the bar (and above the update bar, while that shows): the buttons, or the list that scrolls.
func body_rect() -> Rect2:
	var top := back_rect().size.y
	return Rect2(0, top, size.x, maxf(0.0, size.y - top - (updater.bar_room() if updater != null else 0.0)))

func _layout() -> void:
	var body := body_rect()
	_scroll.position = body.position
	_scroll.size = body.size
	var pad := Style.px(self, &"small")
	var margin: MarginContainer = _scroll.get_node("Margin")
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, roundi(pad))
	var width := maxf(1.0, body.size.x - 2 * pad - 12)  # 12: room for the scroll bar
	var font := roundi(Style.px(self, &"small"))
	for label in _labels:
		label.custom_minimum_size.x = width
		label.add_theme_font_size_override("font_size", font)
		label.add_theme_font_override("font", Style.font(false))

## How far the list is scrolled, in pixels.
func scrolled() -> int:
	return _scroll.scroll_vertical

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.color(&"bg"))
	var bar := back_rect().size.y
	var px := Style.px(self, &"label")
	Style.text(self, back_rect().get_center(), _back_label(), px, Style.color(&"link"))
	if not _reading:
		_menu()
		return
	var room := size.x - 2 * back_rect().size.x
	Style.say(self, Vector2(size.x / 2, bar / 2), "Attribution", Style.px(self, &"heading"), Style.color(&"heading-1"), maxf(room, 0.3 * size.x), 1, &"head")
	draw_line(Vector2(0, bar), Vector2(size.x, bar), Style.color(&"line"))
	var ink := Style.color(&"text").lerp(Style.color(&"bg"), 0.15)
	if _styled != ink:
		_styled = ink
		for label in _labels:
			label.add_theme_color_override("font_color", ink)

func _gui_input(event: InputEvent) -> void:
	if not _reading and event is InputEventMouseMotion:
		_focus = _index(event.position)
		queue_redraw()
	var b := event as InputEventMouseButton
	if b != null and b.pressed and b.button_index == MOUSE_BUTTON_LEFT:
		if back_rect().has_point(b.position):
			_back()
		elif not _reading:
			_choose(_index(b.position))

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.alt_pressed or k.is_command_or_control_pressed():
		return
	if k.keycode == KEY_ESCAPE:
		if not k.echo:
			_back()
		return
	if not _reading:
		match k.keycode:
			KEY_UP: _focus = actions().size() - 1 if _focus <= 0 else _focus - 1
			KEY_DOWN: _focus = (_focus + 1) % actions().size()
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not k.echo:
					_choose(_focus)
		queue_redraw()
		return
	var line := roundi(1.25 * Style.px(self, &"small"))
	var page := roundi(0.9 * _scroll.size.y)
	match k.keycode:
		KEY_DOWN: _scroll.scroll_vertical += line
		KEY_UP: _scroll.scroll_vertical -= line
		KEY_PAGEDOWN: _scroll.scroll_vertical += page
		KEY_PAGEUP: _scroll.scroll_vertical -= page
		KEY_HOME: _scroll.scroll_vertical = 0
		KEY_END: _scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
