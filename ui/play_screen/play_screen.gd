## Screen: one puzzle being played. Owns selection, locked digit and notes mode; turns view signals into Game calls.
## Views read it as `play` and never know each other.
extends Control

signal back_pressed
signal new_pressed
signal history_pressed  ## the history button (or [)

var game: Game  ## set by App
var selected := -1  ## -1 for none
var locked := 0  ## digit-first entry; 0 for none
var notes_mode := false

@onready var _top_bar: Control = $TopBar
@onready var _board: Control = $Board
@onready var _keypad: Control = $Keypad

func _ready() -> void:
	for view: Control in [_top_bar, _board, _keypad]:
		view.play = self
	_top_bar.new_pressed.connect(new_pressed.emit)
	_top_bar.back_pressed.connect(back_pressed.emit)
	_top_bar.history_pressed.connect(history_pressed.emit)
	_board.cell_pressed.connect(_cell_pressed)
	_keypad.key_pressed.connect(_key_pressed)
	_layout()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_node_ready():
		_layout()

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.alt_pressed or (k.is_command_or_control_pressed() and k.keycode != KEY_Z):
		return
	if k.echo and k.keycode not in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		return  # held digits and N must not repeat
	_top_bar.cancel_new()
	match k.keycode:
		KEY_LEFT: _move(-1, 0)
		KEY_RIGHT: _move(1, 0)
		KEY_UP: _move(0, -1)
		KEY_DOWN: _move(0, 1)
		KEY_ESCAPE:
			selected = -1
			locked = 0
			refresh()
		KEY_BACKSPACE, KEY_DELETE: _key_pressed(&"erase")
		KEY_BRACKETLEFT: history_pressed.emit()
		KEY_N: _key_pressed(&"notes")
		KEY_Z: _key_pressed(&"undo")
		_:  # top row and keypad digits alike; 0 erases
			var d := k.unicode - KEY_0
			if d == 0:
				_key_pressed(&"erase")
			elif d > 0 and d < 10:
				_key_pressed(d)

func refresh() -> void:
	for view: Control in [_top_bar, _board, _keypad]:
		view.queue_redraw()

func reset() -> void:
	_top_bar.cancel_new()
	selected = -1
	locked = 0
	notes_mode = false
	refresh()

## A solved puzzle ends selection and lock.
func game_changed() -> void:
	_top_bar.cancel_new()
	if game.solved():
		selected = -1
		locked = 0

## Locked digit, else the selected cell's digit.
func focus_digit() -> int:
	if locked > 0:
		return locked
	return game.grid[selected] if selected >= 0 else 0

func _live() -> bool:
	return not game.solved()

func _apply(i: int, d: int) -> void:
	if notes_mode:
		game.note(i, d)
	else:
		game.place(i, d)

func _cell_pressed(i: int, erase: bool) -> void:
	_top_bar.cancel_new()
	if not _live():
		return
	if erase:
		game.erase(i)
	elif locked > 0:
		_apply(i, locked)
	else:
		selected = -1 if selected == i else i
	refresh()

func _key_pressed(id: Variant) -> void:
	_top_bar.cancel_new()
	if not _live():
		return
	match id:
		&"undo": game.undo()
		&"erase":
			if selected >= 0:
				game.erase(selected)
		&"notes": notes_mode = not notes_mode
		_:
			if selected >= 0:
				_apply(selected, id)
			else:
				locked = 0 if locked == id else id
	refresh()

func _move(dx: int, dy: int) -> void:
	if _live():
		var i := selected if selected >= 0 else 40
		selected = clampi(i % 9 + dx, 0, 8) + 9 * clampi(floori(i / 9.0) + dy, 0, 8)
		locked = 0
		refresh()

func _layout() -> void:
	var area := Rect2(Vector2.ZERO, size)
	var m := 0.03 * minf(area.size.x, area.size.y)
	var c: float
	var origin: Vector2
	var pad: Rect2
	if area.size.y >= area.size.x * 1.15:
		c = minf((area.size.x - 2 * m) / 9, (area.size.y - 2 * m) / 13.4)
		var kh := minf(area.size.y - 2 * m - 10.4 * c, 6 * c)  # a tall phone gives the spare height to the keys
		var leftover := area.size.y - 2 * m - 10.4 * c - kh
		origin = Vector2((area.size.x - 9 * c) / 2, m + 0.5 * leftover)
		pad = Rect2(origin + Vector2(0, 10.4 * c), Vector2(9 * c, kh))
	else:
		c = minf((area.size.y - 2 * m) / 10, (area.size.x - 3 * m) / 13.2)
		var kw := clampf(area.size.x - 3 * m - 9 * c, 4.2 * c, 7 * c)  # a landscape window gives its spare width to the keys
		var kh := minf(9 * c, kw * 4 / 3)
		origin = (area.size - Vector2(9 * c + m + kw, 10 * c)) / 2
		pad = Rect2(origin + Vector2(9 * c + m, c + (9 * c - kh) / 2), Vector2(kw, kh))
	_place(_top_bar, Rect2(origin, Vector2(9 * c, c)))
	_place(_board, Rect2(origin + Vector2(0, c), Vector2(9 * c, 9 * c)))
	_place(_keypad, pad)

func _place(view: Control, r: Rect2) -> void:
	view.position = r.position
	view.size = r.size
