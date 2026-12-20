## View: "‹ Levels" button left, the name, the level (or "Solved") and the history button at the right end.
## Emits back_pressed and history_pressed; never changes the Game.
extends Control

signal back_pressed
signal history_pressed

const PlayScreen := preload("res://ui/play_screen/play_screen.gd")
const _back := "‹ Levels"
const _NAME := "Sudoku"

var play: PlayScreen

func _draw() -> void:
	var px := _px()
	Style.text(self, Vector2(Style.width(_back, px) / 2, size.y / 2), _back, px, Style.color(&"link"))
	var pill := _history_rect()
	Style.history_pill(self, Rect2(pill.position.x + 0.15 * px, 0.1 * size.y, pill.size.x - 0.15 * px, 0.8 * size.y), history_label(), px)
	var solved := play.game.solved()
	var right := "Solved" if solved else play.game.level
	Style.text(self, Vector2(pill.position.x - 0.45 * px - Style.width(right, px) / 2, size.y / 2), right, px, Style.color(&"entry" if solved else &"dim"))
	# The name in the gap between Levels and the level: centred on the bar when it can be, else moved toward the side
	# with room; left out only when the gap is under 3 em.
	var gap := name_gap(right)
	if gap.size.x >= 3 * px:
		var w := minf(Style.strong_width(_NAME, px, &"head"), gap.size.x)
		var cx := clampf(size.x / 2, gap.position.x + w / 2, gap.end.x - w / 2)
		Style.say(self, Vector2(cx, size.y / 2), _NAME, px, Style.color(&"heading-1"), w + 1, 1, &"head")

## The label role, kept inside the bar (one cell high).
func _px() -> float:
	return minf(minf(Style.px(self, &"label"), 0.55 * size.y), 0.3 * size.x * 100 / maxf(1.0, Style.width(_back, 100)))

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b != null and b.pressed and b.button_index == MOUSE_BUTTON_LEFT:
		if _back_rect().has_point(b.position):
			back_pressed.emit()
		elif _history_rect().has_point(b.position):
			history_pressed.emit()

# The 0.6 em margin after the name belongs to the button.
func _back_rect() -> Rect2:
	var px := _px()
	return Rect2(0, 0, Style.width(_back, px) + 0.6 * px, size.y)

## The history button's label: the longest that leaves the name its full size beside the widest level (a phone gets
## the clock); the clock when none does.
func history_label() -> String:
	var px := _px()
	var right := Style.width("Solved", px)
	for level: String in Puzzle.LEVELS:
		right = maxf(right, Style.width(level, px))
	for label: String in Style.HISTORY:
		var w := Style.history_width(label, px)
		if w <= 0.36 * size.x and size.x - w - 0.6 * px - right - 0.3 * px - _back_rect().end.x >= Style.strong_width(_NAME, px):
			return label
	return Style.HISTORY[-1]

## The room for the name between Levels and the level text `right`, which sits just left of the history button.
func name_gap(right: String) -> Rect2:
	var px := _px()
	var left := _back_rect().end.x
	return Rect2(left, 0, maxf(0.0, _history_rect().position.x - 0.6 * px - Style.width(right, px) - 0.3 * px - left), size.y)

## The history button at the right end; the whole bar high.
func _history_rect() -> Rect2:
	var px := _px()
	var w := Style.history_width(history_label(), px)
	return Rect2(size.x - w, 0, w, size.y)

func history_rect() -> Rect2:
	return _history_rect()
