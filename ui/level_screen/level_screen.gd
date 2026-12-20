## Screen: pick a difficulty. A puzzle with entries asks first ("Keep playing" / "New <Level> game").
## Emits continue_pressed/level_chosen/back_pressed; never changes the Game.
extends Control

signal back_pressed
signal continue_pressed
signal level_chosen(level: String)

var game: Game
const _BACK := "‹ Games"

var asking := ""  ## level to confirm, "" if not asking

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		asking = ""  # never outlives the screen

func _draw() -> void:
	var bpx := Style.px(self, &"label")
	Style.text(self, Vector2(0.6 * bpx + Style.width(_BACK, bpx) / 2, back_rect().size.y / 2), _BACK, bpx, Style.color(&"link"))
	var rects := button_rects()
	var labels := _labels()
	if asking != "":
		var r := rects[0]
		var question := "Abandon this %s game?" % game.level
		Style.say(self, Vector2(size.x / 2, r.position.y - 0.9 * r.size.y), question, Style.px(self, &"body"), Style.color(&"text"), r.size.x, 2)
	else:
		var first := rects[0]
		Style.say(self, Vector2(size.x / 2, title_y()), "Sudoku", Style.px(self, &"heading"), Style.color(&"heading-1"), 0.9 * size.x, 1, &"head")
	for k in rects.size():
		var primary := _has_continue() and k == 0
		var r := rects[k]
		Style.panel(self, r, Style.color(&"entry" if primary else &"key"), 0.23 * r.size.y, Color.TRANSPARENT if primary else Style.color(&"line"))
		# Level dots sit left of the label, so it keeps clear of them.
		Style.say(self, r.get_center(), labels[k], minf(Style.px(self, &"label"), 0.45 * r.size.y), Style.color(&"bg" if primary else &"text"), r.size.x - 2 * 0.95 * r.size.y, 1, true)
		if not primary and asking == "":
			var h := r.size.y
			var level := k - int(_has_continue())
			for i in 4:
				var at := r.position + Vector2(0.34 + 0.14 * i, 0.5) * h
				draw_circle(at, 0.048 * h, Style.color(&"entry" if i <= level else &"line"), true, -1, true)

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b == null or not b.pressed or b.button_index != MOUSE_BUTTON_LEFT:
		return
	if back_rect().has_point(b.position):
		back_pressed.emit()
		return
	var rects := button_rects()
	for k in rects.size():
		if rects[k].has_point(b.position):
			_press(k)
			return

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.echo or k.alt_pressed or k.is_command_or_control_pressed():
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER] and _has_continue():
		_press(0)
	elif k.keycode == KEY_ESCAPE:
		if asking != "":
			_press(0)
		else:
			back_pressed.emit()
	elif asking == "":
		var n := k.unicode - KEY_0  # 1-based level
		if n >= 1 and n <= Puzzle.LEVELS.size():
			_press(n - 1 + (1 if _has_continue() else 0))

## Centre line of the title: near the first button, never nearer the bar than halfway.
func title_y() -> float:
	var first := button_rects()[0]
	return maxf(first.position.y - first.size.y * 0.85, (back_rect().end.y + first.position.y) / 2)

func back_rect() -> Rect2:
	var px := Style.px(self, &"label")
	var h := maxf(minf(0.07 * size.y, 0.14 * size.x), 2.2 * px)
	return Rect2(0, 0, Style.width(_BACK, px) + 1.2 * px, h)

## In _labels() order. Centred, but never above the bar and a title's room under it: a short window (a phone on its
## side, the smallest desktop window) moves the buttons down and closes the gaps between them, then shrinks them.
func button_rects() -> Array[Rect2]:
	var count := _labels().size()
	var h := maxf(minf(0.1 * size.y, 0.18 * size.x), 2.2 * Style.px(self, &"label"))
	var w := minf(0.8 * size.x, 6 * h)
	var gap := 0.25 * h
	var extra := 0.5 * h if _has_continue() else 0.0  # first button stands apart
	var high := back_rect().end.y + 1.5 * Style.px(self, &"heading")
	var low := 0.97 * size.y
	var spacing := (count - 1) * gap + extra
	if count * h > low - high:
		h = (low - high) / count
	var squeeze := clampf((low - high - count * h) / maxf(1.0, spacing), 0.0, 1.0)
	gap *= squeeze
	extra *= squeeze
	var y := maxf(high, (size.y - (count * h + (count - 1) * gap + extra)) / 2)
	var out: Array[Rect2] = []
	for k in count:
		out.append(Rect2((size.x - w) / 2, y, w, h))
		y += h + gap + (extra if k == 0 else 0.0)
	return out

func _has_continue() -> bool:
	return game.in_progress()

func _labels() -> Array[String]:
	if asking != "":
		return ["Keep playing", "New %s game" % asking]
	var out: Array[String] = []
	if _has_continue():
		out.append("Continue " + game.level)
	for level: String in Puzzle.LEVELS:
		out.append(level)
	return out

func _press(k: int) -> void:
	if asking != "":
		var level := asking
		asking = ""
		queue_redraw()
		if k == 0:
			continue_pressed.emit()
		else:
			level_chosen.emit(level)
		return
	if _has_continue():
		if k == 0:
			continue_pressed.emit()
			return
		k -= 1
	var chosen: String = Puzzle.LEVELS.keys()[k]
	if _has_continue() and game.has_entries():
		asking = chosen
		queue_redraw()
	else:
		level_chosen.emit(chosen)
