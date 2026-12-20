## Base of the Word Guess and 2048 screens: top bar, hit list, mouse and keyboard input, two-step "New".
## Subclasses fill `_hits` in _layout_body(), draw in _body(), handle _act(). Emits back_pressed/new_pressed (New, or Next once the puzzle is over); no model changes except subclass moves.
extends Control

signal back_pressed
signal new_pressed
signal history_pressed  ## the history button (or [): the screen of solved puzzles

const _BACK := "‹ Games"

var message := ""  ## line under the board: refusal reason or score
var message_good := false
var _hits: Array = []  ## [Rect2, action], _layout() order
var _sure := false  ## "New" pressed once
var _history_hit := Rect2()  ## the history button, at the right end just left of New; set by _layout()
var _history := Style.HISTORY[0]  ## its label, the longest that leaves the title its full size

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_sure = false  # never outlives the screen
		message = ""

func _draw() -> void:
	_layout()
	var bh := bar_height()
	var px := bar_px()
	var edge := 0.6 * px
	Style.text(self, Vector2(edge + Style.width(_BACK, px) / 2, bh / 2), _BACK, px, Style.color(&"link"))
	var label := "Sure?" if _sure else _top_action()
	Style.text(self, Vector2(size.x - edge - Style.width(label, px) / 2, bh / 2), label, px, Style.color(&"conflict" if _sure else &"link"))
	var pill := _history_hit
	Style.history_pill(self, Rect2(pill.position.x + 0.15 * px, 0.16 * bh, pill.size.x - 0.3 * px, 0.68 * bh), _history, px)
	var t := _title_parts(px)
	var name: String = t["name"]
	var tpx: float = t["px"]
	var lines := name.split(" ") if t["stack"] else PackedStringArray([name])
	for i in lines.size():
		var y := bh / 2 + (i - (lines.size() - 1) * 0.5) * 1.14 * tpx
		Style.title(self, Vector2(t["x"] + t["total"] / 2, y), lines[i], tpx, Style.color(&"heading-1"), INF, &"head")
	draw_line(Vector2(0, bh), Vector2(size.x, bh), Style.color(&"line"))
	_body()

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b == null or not b.pressed or b.button_index != MOUSE_BUTTON_LEFT:
		return
	_layout()
	if _history_hit.has_point(b.position):
		_press(&"history")
		return
	for h: Array in _hits:
		if h[0].has_point(b.position):
			_press(h[1])
			return

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.alt_pressed or k.is_command_or_control_pressed():
		return
	if k.echo and k.keycode != KEY_BACKSPACE:
		return
	if k.keycode == KEY_ESCAPE:
		_press(&"back")
	elif k.keycode == KEY_BRACKETLEFT:
		_press(&"history")
	elif k.keycode >= KEY_A and k.keycode <= KEY_Z:
		_press(char(k.keycode).to_lower())
	elif k.keycode == KEY_BACKSPACE or k.keycode == KEY_DELETE:
		_press(&"delete")
	elif k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_press(&"enter")
	elif k.keycode == KEY_SPACE:
		_press(&"shuffle")

func bar_height() -> float:
	return maxf(minf(0.07 * size.y, 0.14 * size.x), 2.2 * Style.px(self, &"label"))

## Top bar text: the label role.
func bar_px() -> float:
	return Style.px(self, &"label")

## Rect of the button doing `action`; empty if none.
func hit_rect(action: Variant) -> Rect2:
	_layout()
	if is_same(action, &"history"):
		return _history_hit
	for h: Array in _hits:
		if is_same(h[1], action):
			return h[0]
	return Rect2()

func reset() -> void:
	message = ""
	_sure = false
	_clear()
	queue_redraw()

## Fills `_hits`: bar buttons, then _layout_body()'s.
func _layout() -> void:
	var bh := bar_height()
	var px := bar_px()
	var label := "Sure?" if _sure else _top_action()
	_hits = [
		[Rect2(0, 0, Style.width(_BACK, px) + 1.2 * px, bh), &"back"],
		[Rect2(size.x - Style.width(label, px) - 1.2 * px, 0, Style.width(label, px) + 1.2 * px, bh), &"new"],
	]
	_history = _history_label(px)
	var w := Style.history_width(_history, px)
	_history_hit = Rect2(_hits[1][0].position.x - w, 0, w, bh)
	_layout_body()

func _press(action: Variant) -> void:
	if is_same(action, &"back"):
		back_pressed.emit()
		return
	if is_same(action, &"history"):
		_sure = false
		history_pressed.emit()
		return
	if is_same(action, &"new"):
		if _model_has_entries() and not _sure:
			_sure = true
			message = "Press New again to start over."
			message_good = false
		else:
			_sure = false
			message = ""
			new_pressed.emit()
	else:
		_sure = false
		_act(action)
	queue_redraw()

## The title as drawn: centred in the room between Games and the history button; a narrow window shrinks it, then
## stacks a two-word name before clipping it. {name, px, x (left edge), total (width)}; call after _layout().
func _title_parts(px: float) -> Dictionary:
	var room := _title_room(px)
	var name := _title()
	var tpx := px
	var total := Style.strong_width(name, tpx, &"head")
	var stack := false
	while total > room and tpx > Style.px(self, &"small"):
		tpx -= 1
		total = Style.strong_width(name, tpx, &"head")
	if total > room:
		var words := name.split(" ")
		if words.size() == 2:
			var widest := maxf(Style.strong_width(words[0], tpx, &"head"), Style.strong_width(words[1], tpx, &"head"))
			if widest <= room:
				stack = true
				total = widest
		if not stack:
			name = Style.clip(name, tpx, room, &"head")
			total = Style.strong_width(name, tpx, &"head")
	var left: float = _hits[0][0].end.x + 0.3 * px
	var x := clampf((size.x - total) / 2, left, maxf(left, _history_hit.position.x - 0.3 * px - total))
	return {"stack": stack, "name": name, "px": tpx, "x": x, "total": total}

## The bar's title and the name as drawn, for tests.
func title_rect() -> Rect2:
	_layout()
	var px := bar_px()
	var t := _title_parts(px)
	var bh := bar_height()
	var height: float = (2.34 if t["stack"] else 1.2) * t["px"]
	return Rect2(t["x"], (bh - height) / 2, t["total"], height)

func title_shown() -> String:
	_layout()
	return _title_parts(bar_px())["name"]

## Room for the title between Games and the history button (centred, so at most twice the narrower side).
func _title_room(px: float) -> float:
	return _history_hit.position.x - _hits[0][0].end.x - 0.6 * px

## The longest history label that takes no more than a third of the bar and leaves the title its full size (a phone
## gets the clock and keeps "Word Guess"); the clock when none does.
func _history_label(px: float) -> String:
	var title := Style.strong_width(_title(), px, &"head")
	var right := maxf(Style.width("Sure?", px), Style.width(_top_action(), px)) + 1.2 * px
	var start := Style.width(_BACK, px) + 1.2 * px
	for label: String in Style.HISTORY:
		var w := Style.history_width(label, px)
		if w <= 0.34 * size.x and size.x - start - w - right - 0.6 * px >= title:
			return label
	return Style.HISTORY[-1]

# Subclass hooks.
func _title() -> String:
	return ""
func _model_has_entries() -> bool:
	return false
## The puzzle is over (App deals the next one soon; the top button does it now).
func _finished() -> bool:
	return false
func _layout_body() -> void:
	pass
func _body() -> void:
	pass
func _act(_action: Variant) -> void:
	pass
func _clear() -> void:
	pass

func _button(r: Rect2, label: String, fill: Color, ink: Color, border: Color = Color.TRANSPARENT) -> void:
	Style.panel(self, r, fill, 0.44 * minf(r.size.x, r.size.y), Color.TRANSPARENT if border == Style.color(&"line") else border)
	Style.say(self, r.get_center(), label, minf(Style.px(self, &"label"), 0.5 * r.size.y), ink, 0.86 * r.size.x, 1, true)


func _top_action() -> String:
	return "Next ›" if _finished() else "New"
