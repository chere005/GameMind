## View: digit keys 1-9 and Undo/Erase/Notes; one row of nine when wide, else a 3x3 block.
## Emits key_pressed; never changes the Game.
extends Control

signal key_pressed(id: Variant)  ## an int 1-9, or &"undo", &"erase", &"notes"

const PlayScreen := preload("res://ui/play_screen/play_screen.gd")
const _IDS: Array = [1, 2, 3, 4, 5, 6, 7, 8, 9, &"undo", &"erase", &"notes"]

var play: PlayScreen
var _down := -1  # key under a held pointer

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_down = -1
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or button.button_index != MOUSE_BUTTON_LEFT:
		return
	_down = _hit(button.position) if button.pressed else -1
	queue_redraw()
	if _down >= 0:
		key_pressed.emit(_IDS[_down])

func _draw() -> void:
	var rects := key_rects()
	for k in _IDS.size():
		var r := rects[k]
		var d := k + 1 if k < 9 else 0
		var on := (d > 0 and d == play.locked) or (k == 11 and play.notes_mode)
		var used_up := d > 0 and play.game.grid.count(d) >= 9
		var fill := Color.TRANSPARENT if used_up else Style.color(&"key")
		if on:
			fill = Style.color(&"entry")
		elif k == _down:
			fill = Style.color(&"key_down")
		var ink := &"bg" if on else (&"dim" if used_up else &"text")
		var side := minf(r.size.x, r.size.y)
		if not used_up or on:
			Style.panel(self, r, fill, 0.19 * side, Style.color(&"line"))
		if d > 0:
			Style.title(self, r.get_center(), str(d), 0.54 * side, Style.color(ink), r.size.x * 0.9)
		else:
			Style.title(self, r.get_center(), label(k), label_px(k), Style.color(ink), 0.88 * r.size.x)

## Undo, Erase or Notes for action key `k` (9-11).
func label(k: int) -> String:
	return str(_IDS[k]).capitalize()

## Size of action key `k`'s label: the label role, smaller when the key is short or narrow, so the word is never cut.
func label_px(k: int) -> float:
	var r := key_rects()[k]
	var px := minf(Style.px(self, &"label"), 0.45 * r.size.y)
	return floorf(minf(px, px * 0.88 * r.size.x / maxf(1.0, Style.strong_width(label(k), px))))  # drawn at a whole size

## In _IDS order; for drawing and hit-testing.
func key_rects() -> Array[Rect2]:
	var wide := size.x > size.y * 1.8
	var per := 9 if wide else 3
	var split := size.y * (0.56 if wide else 0.75)  # action row top
	var out: Array[Rect2] = []
	for k in _IDS.size():
		var digit := k < 9
		var cell := Vector2(size.x / (per if digit else 3), split * per / 9 if digit else size.y - split)
		var at := Vector2((k % per if digit else k - 9) * cell.x, floori(k / float(per)) * cell.y if digit else split)
		out.append(Rect2(at, cell).grow(-0.04 * minf(cell.x, cell.y)))
	return out

func _hit(p: Vector2) -> int:
	var rects := key_rects()
	for k in rects.size():
		if rects[k].has_point(p):
			return k
	return -1
