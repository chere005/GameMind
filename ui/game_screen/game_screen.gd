## Base of the Word Guess, Tiny Crossword and 2048 screens: top bar, hit list, mouse and keyboard input, two-step "New".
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
var _history_hit := Rect2()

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
	Style.history_icon(self, _history_hit)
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
	_history_hit = Style.history_rect(Vector2(size.x, bh), px)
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

func _get_tooltip(at: Vector2) -> String:
	return "History" if _history_hit.has_point(at) else ""

# Subclass hooks.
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
