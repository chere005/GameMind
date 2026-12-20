## Levels on the left, history in the centre and a brief Solved status on the right.
## Emits back_pressed and history_pressed; never changes the Game.
extends Control

signal back_pressed
signal history_pressed

const PlayScreen := preload("res://ui/play_screen/play_screen.gd")
const _back := "‹ Levels"

var play: PlayScreen

func _draw() -> void:
	var px := _px()
	Style.text(self, Vector2(Style.width(_back, px) / 2, size.y / 2), _back, px, Style.color(&"link"))
	Style.history_icon(self, history_rect())
	if play.game.solved():
		Style.text(self, Vector2(size.x - Style.width("Solved", px) / 2, size.y / 2), "Solved", px, Style.color(&"entry"))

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

# The 0.6 em margin after the name belongs to the button.
func _back_rect() -> Rect2:
	var px := _px()
	return Rect2(0, 0, Style.width(_back, px) + 0.6 * px, size.y)

func history_rect() -> Rect2:
	return Style.history_rect(size, _px())

func _get_tooltip(at: Vector2) -> String:
	return "History" if history_rect().has_point(at) else ""
