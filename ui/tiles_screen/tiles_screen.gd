## Screen: 2048. Moves by swipe (press-release over a fifth of a tile) or arrows/WASD; changes Tiles only via move().
extends "res://ui/game_screen/game_screen.gd"

const _KEYS := {KEY_LEFT: &"left", KEY_RIGHT: &"right", KEY_UP: &"up", KEY_DOWN: &"down", KEY_A: &"left", KEY_D: &"right", KEY_W: &"up", KEY_S: &"down"}
const _DIRS := {&"left": Vector2i.LEFT, &"right": Vector2i.RIGHT, &"up": Vector2i.UP, &"down": Vector2i.DOWN}

var game: Tiles
var _board := Rect2()
var _score_box := Rect2()
var _best_box := Rect2()
var _status_at := Vector2.ZERO
var _press_at := Vector2(-1, -1)  ## (-1, -1) when up

func _title() -> String:
	return "2048"

func _model_has_entries() -> bool:
	return game.has_entries() and not game.won()

## No move left, or 2048 reached (the game may go on; Next deals the next one).
func _finished() -> bool:
	return game.over() or game.won()

func board_rect() -> Rect2:
	_layout()
	return _board

func _layout_body() -> void:
	var bh := bar_height()
	var side := minf(size.x * 0.92, (size.y - bh) * 0.69)
	# Wide windows: Score left of the board and Best right of it, so the board takes the height.
	var m := 0.03 * size.y
	var line := 1.8 * Style.px(self, &"body")
	var tall := minf(size.y - bh - 2 * m - line, size.x / 1.9)
	if tall > 1.08 * side:
		var top := bh + (size.y - bh - tall - line) / 2
		_board = Rect2((size.x - tall) / 2, top, tall, tall)
		_score_box = Rect2(_board.position.x - 0.38 * tall, top, 0.32 * tall, 0.15 * tall)
		_best_box = Rect2(_board.end.x + 0.06 * tall, top, 0.32 * tall, 0.15 * tall)
		_status_at = Vector2(size.x / 2, _board.end.y + line / 2)
		return
	# Near-square windows: Score above Best, both left of the board.
	tall = minf(size.y - bh - 2 * m - line, size.x / 1.45)
	if tall > 1.08 * side:
		var top := bh + (size.y - bh - tall - line) / 2
		var left := (size.x - 1.38 * tall) / 2
		_board = Rect2(left + 0.38 * tall, top, tall, tall)
		_score_box = Rect2(left, top, 0.32 * tall, 0.15 * tall)
		_best_box = Rect2(left, top + 0.19 * tall, 0.32 * tall, 0.15 * tall)
		_status_at = Vector2(_board.get_center().x, _board.end.y + line / 2)
		return
	var box_h := 0.15 * side
	var content := box_h + 0.04 * side + side + 0.12 * side
	var top := bh + maxf(0.0, (size.y - bh - content) / 2)
	_board = Rect2((size.x - side) / 2, top + box_h + 0.04 * side, side, side)
	_score_box = Rect2(_board.position.x, top, 0.32 * side, box_h)
	_best_box = Rect2(_board.end.x - 0.32 * side, top, 0.32 * side, box_h)
	_status_at = Vector2(size.x / 2, _board.end.y + 0.07 * side)

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b != null and b.button_index == MOUSE_BUTTON_LEFT:
		if b.pressed:
			_press_at = b.position
			super._gui_input(event)
		elif _press_at.x >= 0:
			_layout()
			var d := b.position - _press_at
			_press_at = Vector2(-1, -1)
			if _board.has_point(b.position - d) and maxf(absf(d.x), absf(d.y)) > _board.size.x / 20:
				_press(&"right" if d.x > 0 else &"left" if absf(d.x) > absf(d.y) else &"down" if d.y > 0 else &"up")

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.alt_pressed or k.is_command_or_control_pressed():
		return
	if k.keycode == KEY_ESCAPE:
		_press(&"back")
	elif k.keycode == KEY_BRACKETLEFT:
		_press(&"history")
	elif _KEYS.has(k.keycode):
		_press(_KEYS[k.keycode])

func _body() -> void:
	if game.grid.is_empty():
		return
	_stat(_score_box, "Score", game.score)
	_stat(_best_box, "Best", game.best)
	Style.panel(self, _board, Style.color(&"tile_board"), 0.045 * _board.size.x, Style.color(&"tile_empty"))
	var pad := 0.021 * _board.size.x
	var cell := (_board.size.x - 5 * pad) / Tiles.SIDE
	for i in game.grid.size():
		var r := Rect2(_board.position + Vector2(pad + (i % Tiles.SIDE) * (cell + pad), pad + (i / Tiles.SIDE) * (cell + pad)), Vector2(cell, cell))
		var v: int = game.grid[i]
		if v == 0:
			Style.box(self, r, Style.color(&"tile_empty"), 0.15 * cell)
			continue
		var level := mini(12, roundi(log(v) / log(2.0)) - 1)
		var paint := Style.color("tile%d" % level)
		Style.box(self, r, paint.darkened(0.18), cell * 0.15)
		r.size.y -= cell * 0.038
		var rim := Style.color(&"tile1") if v >= Tiles.GOAL else paint.lightened(0.24)
		Style.box(self, r, paint, cell * 0.15, rim, cell * (0.035 if v >= Tiles.GOAL else 0.015))
		Style.title(self, r.get_center(), str(v), cell * 0.5, Style.color(&"deep" if level < 4 else &"mark_text"), cell * 0.84)
	var status := "Swipe or use the arrow keys."
	var ink := Style.color(&"dim")
	if game.over():
		status = "No moves left."
		ink = Style.color(&"text")
	elif game.won():
		status = "%d! Keep going." % Tiles.GOAL
		ink = Style.color(&"entry")
	elif message != "":
		status = message
		ink = Style.color(&"text")
	Style.say(self, _status_at, status, Style.px(self, &"body"), ink, 0.95 * size.x)

func _stat(r: Rect2, label: String, value: int) -> void:
	Style.panel(self, r, Style.color(&"key"), 0.22 * r.size.y, Style.color(&"line"))
	Style.text(self, r.get_center() + Vector2(0, -0.22 * r.size.y), label, minf(Style.px(self, &"small"), 0.3 * r.size.y), Style.color(&"dim"))
	var px := 0.42 * r.size.y
	px *= minf(1.0, 0.9 * r.size.x / maxf(1.0, Style.width(str(value), px)))
	Style.title(self, r.get_center() + Vector2(0, 0.2 * r.size.y), str(value), px, Style.color(&"entry" if label == "Score" else &"text"), r.size.x * 0.9)

func _act(action: Variant) -> void:
	if _DIRS.has(action):
		game.move(_DIRS[action])
