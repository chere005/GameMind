## Screen: Word Guess. Owns typed letters and layout; reads WordGuess read-only, changes it only via guess().
## Keyboard keys take the colour of the best mark their letter earned.
extends "res://ui/game_screen/keyboard_screen.gd"

var game: WordGuess
var typed := ""  ## row being typed
var _tiles: Array[Rect2] = []  ## TRIES x LENGTH, row by row
var _status_at := Vector2.ZERO
var _status_w := 0.0  ## room for the line under the board

func _model_has_entries() -> bool:
	return game.has_entries()

func _finished() -> bool:
	return game.finished()

func _clear() -> void:
	typed = ""

func _layout_body() -> void:
	var bh := bar_height()
	var line := 1.35 * message_px()
	var gap := 0.045
	var rows := WordGuess.TRIES + (WordGuess.TRIES - 1) * gap
	var cols := WordGuess.LENGTH + (WordGuess.LENGTH - 1) * gap
	var top: float
	var avail: float
	var t: float  # tile height
	var tw: float  # and width
	var x: float
	var m := 0.03 * size.y
	var wide_avail := size.y - m - line - (bh + m)
	var wide_t := minf(wide_avail / rows, (0.5 * size.x - 2 * m) / cols)
	# A phone on its side: the tiles (not touch targets) give up to a third of their size so the keys beside them
	# reach 44 points.
	wide_t = minf(wide_t, maxf(0.65 * wide_t, (size.x - 3 * m - keys_width(44)) / cols))
	var keys := wide_keys(cols * wide_t)
	_wide = side_by_side(keys, true)
	if _wide:  # board left, keyboard right; the pair is centred
		top = bh + m
		avail = wide_avail
		t = wide_t
		tw = t
		var total := cols * t + m + keys.size.x
		x = (size.x - total) / 2
		keys.position.x = x + cols * t + m
		_keys(true, keys)
	else:
		var kb_top := _keys(true)
		top = bh + 0.01 * size.y
		avail = kb_top - line - 0.005 * size.y - top
		var room := minf(size.x * 0.97, size.y * 0.75)
		t = minf(avail / rows, room / cols)
		tw = minf(1.2 * t, (room - (WordGuess.LENGTH - 1) * gap * t) / WordGuess.LENGTH)  # width left over widens the tiles
		x = (size.x - _board_w(tw, gap * t)) / 2
	top += maxf(0.0, avail - rows * t) / 2  # centred in its room
	_tiles = []
	for row in WordGuess.TRIES:
		for col in WordGuess.LENGTH:
			_tiles.append(Rect2(x + col * (tw + gap * t), top + row * (1 + gap) * t, tw, t))
	_status_at = Vector2(x + _board_w(tw, gap * t) / 2, top + WordGuess.TRIES * (1 + gap) * t + line / 2 - gap * t / 2)
	_status_w = cols * t + 0.03 * size.y if wide() else 0.95 * size.x

static func _board_w(tile_w: float, gap: float) -> float:
	return WordGuess.LENGTH * tile_w + (WordGuess.LENGTH - 1) * gap

## Letter size that fills the tile: cap height 69% of it (clear of Style.mark()), the widest capital inside the sides.
static func tile_letter_px(r: Rect2) -> float:
	return Style.letter_px(r.size.y, r.size.x, 0.69, 0.88)

## Where a tile's letter is centred: Q sits higher, so its tail stays in the tile.
static func tile_letter_at(r: Rect2, letter: String) -> Vector2:
	return r.get_center() - Vector2(0, 0.07 * r.size.y if letter == "q" else 0.0)

## Word Guess messages: body text made extra big.
func message_px() -> float:
	return roundf(Style.WORD_GUESS * Style.px(self, &"body"))

func _body() -> void:
	var marks := game.letter_marks()
	for row in WordGuess.TRIES:
		var done := row < game.guesses.size()
		var m: Array[int] = []
		if done:
			m = WordGuess.marks(game.guesses[row], game.answer)
		for col in WordGuess.LENGTH:
			var r := _tiles[row * WordGuess.LENGTH + col]
			var letter := ""
			if done:
				letter = game.guesses[row][col]
			elif row == game.guesses.size() and col < typed.length() and not game.finished():
				letter = typed[col]
			var fill := Style.color(&"cell")
			var border := Style.color(&"line")
			var ink := Style.color(&"text")
			if done:
				fill = Style.color([&"miss", &"near", &"hit"][m[col]])
				border = Color.TRANSPARENT
				ink = Style.color(&"text" if m[col] == WordGuess.MISS else &"near_text" if m[col] == WordGuess.NEAR else &"mark_text")
			elif row == game.guesses.size() and not game.finished():
				border = Style.color(&"guess" if col == typed.length() else &"bold")
				fill = fill.lerp(Style.color(&"guess_fill"), 0.09)
			Style.box(self, r, fill, 0.19 * r.size.y, border, 2 if border == Style.color(&"guess") else 1)
			if letter != "":
				Style.letter(self, tile_letter_at(r, letter), letter.to_upper(), tile_letter_px(r), ink)
			if done:
				Style.mark(self, r, m[col], true)
	var status := message
	if status.is_empty() and game.guesses.is_empty():
		status = "Guess a five-letter word"
	var good := message_good
	if game.won():
		status = "Solved in %d." % game.guesses.size()
		good = true
	elif game.lost():
		status = "The word was %s." % game.answer.to_upper()
	Style.say(self, _status_at, status, message_px(), Style.color(&"entry" if good else &"text"), _status_w)
	_draw_keys(marks)

func _act(action: Variant) -> void:
	message = ""
	if game.finished():
		return
	if action is String:
		if typed.length() < WordGuess.LENGTH:
			typed += action
	elif action == &"delete":
		typed = typed.substr(0, typed.length() - 1)
	elif action == &"enter":
		var why := game.guess(typed)
		if why == "":
			typed = ""
		else:
			message = why
			message_good = false
