## View: the 9x9 grid with digits, notes, highlights, hover ring. Owns cell hit-testing and the pen eraser end.
## Emits cell_pressed; never changes the Game.
extends Control

signal cell_pressed(index: int, erase: bool)

const PlayScreen := preload("res://ui/play_screen/play_screen.gd")

var play: PlayScreen
var _hover := -1
var _pen_inverted := false  # remembered from motion; presses carry no tilt

func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_pen_inverted = false
		_set_hover(-1)

func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	var button := event as InputEventMouseButton
	if motion:
		_pen_inverted = motion.pen_inverted
		_set_hover(_cell_at(motion.position))
	elif button and button.pressed and button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		cell_pressed.emit(_cell_at(button.position), button.button_index == MOUSE_BUTTON_RIGHT or _pen_inverted)

func _draw() -> void:
	var c := size.x / 9
	var grid := play.game.grid
	var focus := play.focus_digit()
	var bold := Style.color(&"bold")
	var line_w := maxf(2, 0.042 * c)
	Style.box(self, Rect2(Vector2.ZERO, size), Style.color(&"cell"), 0.06 * c)
	for i in 81:
		var role := &""
		if i == play.selected:
			role = &"select"
		elif focus > 0 and grid[i] == focus:
			role = &"same"
		elif play.selected >= 0 and Puzzle.peers(play.selected).has(i):
			role = &"peer"
		if role != &"":
			if role == &"select":
				Style.box(self, _rect(i).grow(-0.04 * c), Style.color(role), 0.16 * c, Style.color(&"entry"), maxf(1, c * 0.04))
			else:
				draw_rect(_rect(i), Style.color(role))
	for k in range(1, 9):
		if k % 3 != 0:
			_rule(k * c, Style.color(&"line"), maxf(1, 0.02 * c))
	for k in [3, 6]:
		_rule(k * c, bold, line_w)
	Style.box(self, Rect2(Vector2.ZERO, size), Color.TRANSPARENT, 0.12 * c, bold, line_w)
	if _hover >= 0 and not DisplayServer.is_touchscreen_available():
		Style.box(self, _rect(_hover).grow(-0.06 * c), Color.TRANSPARENT, 0.1 * c, Style.color(&"dim"), 0.04 * c)
	for i in 81:
		var r := _rect(i)
		if grid[i] != 0:
			var given := play.game.is_given(i)  # only player digits turn red
			Style.title(self, r.get_center(), str(grid[i]), 0.59 * c, Style.color(&"given" if given else (&"conflict" if Puzzle.conflict(grid, i) else &"entry")))
			continue
		for d in range(1, 10):
			if play.game.notes[i] & (1 << d):
				var at := r.position + Vector2((d - 1) % 3 + 0.5, floori((d - 1) / 3.0) + 0.5) * c / 3
				Style.text(self, at, str(d), 0.3 * c, Style.color(&"entry" if d == focus else &"note"))

func _rect(i: int) -> Rect2:
	var c := size.x / 9
	return Rect2(Vector2(i % 9, floori(i / 9.0)) * c, Vector2(c, c))

func _cell_at(p: Vector2) -> int:
	var c := size.x / 9
	return clampi(floori(p.y / c), 0, 8) * 9 + clampi(floori(p.x / c), 0, 8)

func _rule(at: float, color: Color, width: float) -> void:
	draw_line(Vector2(at, 0), Vector2(at, size.y), color, width)
	draw_line(Vector2(0, at), Vector2(size.x, at), color, width)

func _set_hover(i: int) -> void:
	if i != _hover:
		_hover = i
		queue_redraw()
