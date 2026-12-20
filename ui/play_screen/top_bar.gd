## Levels, History and New. A solved board briefly shows Solved before the next puzzle.
extends Control

signal back_pressed
signal new_pressed
signal history_pressed

const PlayScreen := preload("res://ui/play_screen/play_screen.gd")
const _back := "‹ Levels"

var play: PlayScreen
var _sure := false

func cancel_new() -> void:
	if _sure:
		_sure = false
		queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		cancel_new()

func _action() -> String:
	if play.game.solved():
		return "Solved"
	return "Sure?" if _sure else "New"

func _draw() -> void:
	var px := _px()
	Style.text(self, Vector2(Style.width(_back, px) / 2, size.y / 2), _back, px, Style.color(&"link"))
	Style.history_icon(self, history_rect())
	var label := _action()
	var ink := Style.color(&"conflict" if _sure else &"link")
	Style.text(self, Vector2(size.x - Style.width(label, px) / 2, size.y / 2), label, px, ink)

## The label role, kept inside the bar (one cell high).
func _px() -> float:
	return minf(minf(Style.px(self, &"label"), 0.55 * size.y), 0.3 * size.x * 100 / maxf(1.0, Style.width(_back, 100)))

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b != null and b.pressed and b.button_index == MOUSE_BUTTON_LEFT:
		if _back_rect().has_point(b.position):
			back_pressed.emit()
		elif history_rect().has_point(b.position):
			history_pressed.emit()
		elif new_rect().has_point(b.position) and not play.game.solved():
			if play.game.has_entries() and not _sure:
				_sure = true
				queue_redraw()
			else:
				cancel_new()
				new_pressed.emit()

func new_rect() -> Rect2:
	var px := _px()
	var w := maxf(44.0 * Style.scale(), Style.width("Sure?", px) + 0.6 * px)
	return Rect2(size.x - w, 0, w, size.y)

# The 0.6 em margin after the name belongs to the button.
func _back_rect() -> Rect2:
	var px := _px()
	return Rect2(0, 0, Style.width(_back, px) + 0.6 * px, size.y)

func history_rect() -> Rect2:
	return Style.history_rect(size, _px())

func _get_tooltip(at: Vector2) -> String:
	return "History" if history_rect().has_point(at) else ""
