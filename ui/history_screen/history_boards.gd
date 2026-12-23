## Read-only pictures of one finished or given-up puzzle, drawn into a rectangle of the history screen. Static: they
## read a history entry (a Dictionary saved by a model in core/) and nothing else, so they never show a puzzle still
## being played.
extends RefCounted

const MiniScreen := preload("res://ui/mini_screen/mini_screen.gd")
const TileBoard := preload("res://ui/tiles_screen/tile_board.gd")

## Draws `e` of game `id` in `area`.
static func draw(item: CanvasItem, id: String, area: Rect2, e: Dictionary) -> void:
	match id:
		"sudoku": _sudoku(item, area, e)
		"word_guess": _word_guess(item, area, e)
		"tiles": _tiles(item, area, e)
		"mini": _mini(item, area, e)

## A square of side `side` at the top middle of `area`.
static func _square(area: Rect2, side: float) -> Rect2:
	return Rect2(area.position.x + (area.size.x - side) / 2, area.position.y, side, side)

static func _sudoku(item: CanvasItem, area: Rect2, e: Dictionary) -> void:
	var side := minf(area.size.x, area.size.y)
	var r := _square(area, side)
	r.position.y += (area.size.y - side) / 2
	var c := side / 9
	var bold := Style.color(&"bold")
	var line_w := maxf(2, 0.042 * c)
	var inside := Style.within(item, r, line_w)
	Style.box(item, r, Style.color(&"cell"), 0.12 * c)
	for k in range(1, 9):
		if k % 3 != 0:
			_rule(item, r, inside, k * c, Style.color(&"line"), maxf(1, 0.02 * c))
	for k in [3, 6]:
		_rule(item, r, inside, k * c, bold, line_w)
	Style.box(item, r, Color.TRANSPARENT, 0.12 * c, bold, line_w)
	var givens: String = e["givens"]
	var grid: String = e["grid"]
	var solution: String = e["solution"]
	for i in 81:
		var at := r.position + Vector2(i % 9 + 0.5, i / 9 + 0.5) * c
		if grid[i] != "0":
			Style.title(item, at, grid[i], 0.59 * c, Style.color(&"given" if givens[i] != "0" else (&"entry" if grid[i] == solution[i] else &"conflict")))
		elif solution[i] != "0":  # given up: the answer, dimmed
			Style.title(item, at, solution[i], 0.59 * c, Style.color(&"dim"))

static func _rule(item: CanvasItem, r: Rect2, inside: Rect2, at: float, color: Color, width: float) -> void:
	item.draw_line(Vector2(r.position.x + at, inside.position.y), Vector2(r.position.x + at, inside.end.y), color, width)
	item.draw_line(Vector2(inside.position.x, r.position.y + at), Vector2(inside.end.x, r.position.y + at), color, width)

static func _word_guess(item: CanvasItem, area: Rect2, e: Dictionary) -> void:
	var gap := 0.06
	var rows := WordGuess.TRIES + (WordGuess.TRIES - 1) * gap
	var cols := WordGuess.LENGTH + (WordGuess.LENGTH - 1) * gap
	var line := 1.6 * Style.px(item, &"body")
	var t := minf((area.size.y - line) / rows, area.size.x / cols)
	var x := area.position.x + (area.size.x - cols * t) / 2
	var top := area.position.y + maxf(0.0, (area.size.y - line - rows * t) / 2)
	var answer: String = e["answer"]
	var guesses: Array = e["guesses"]
	for row in WordGuess.TRIES:
		var marks: Array[int] = []
		if row < guesses.size():
			marks = WordGuess.marks(guesses[row], answer)
		for col in WordGuess.LENGTH:
			var r := Rect2(x + col * (1 + gap) * t, top + row * (1 + gap) * t, t, t)
			if row >= guesses.size():
				Style.box(item, r, Style.color(&"cell"), 0.19 * t, Style.color(&"line"), 1)
				continue
			Style.box(item, r, Style.color([&"miss", &"near", &"hit"][marks[col]]), 0.19 * t)
			Style.letter(item, r.get_center(), String(guesses[row][col]).to_upper(), Style.letter_px(r.size.y, r.size.x, 0.68, 0.84), Style.color(&"text" if marks[col] == WordGuess.MISS else &"near_text" if marks[col] == WordGuess.NEAR else &"mark_text"))
			Style.mark(item, r, marks[col])
	var said := "The word was %s." % answer.to_upper()
	Style.say(item, Vector2(area.get_center().x, top + rows * t + line / 2), said, roundf(Style.WORD_GUESS * Style.px(item, &"body")), Style.color(&"text"), area.size.x, 1, true)

static func _tiles(item: CanvasItem, area: Rect2, e: Dictionary) -> void:
	var side := minf(area.size.x, area.size.y)
	var board := _square(area, side)
	board.position.y += (area.size.y - side) / 2
	TileBoard.draw(item, board, e["grid"])

## The words of a crossword's entries in order: [number, "Across"/"Down", word, clue]: the clues puzzle `pick`
## showed (a history entry's "pick"), or each word's first clue when it is null.
static func mini_entries(grid: String, pick: Variant = null) -> Array:
	Mini.load_clues()
	var m := Mini.new()
	m.grid = grid
	var out := []
	for k in m.starts.size():
		var word := ""
		for i in m.cells(k):
			word += grid[i]
		out.append([m.numbers[k], "Across" if k < m.across else "Down", word, Mini.clue_of(word, pick) if pick is int else Mini.clues.get(word, "")])
	return out

const _LINE := 1.2  ## line step of a clue's wrapped lines, in text sizes
const _ROW := 0.25  ## added between rows, so a one-line row steps 1.45 text sizes
const _TIGHT := 1.15  ## the least line step, for a list with too little height

## One row of the Tiny Crossword list at text size `lpx` in a list `width` wide: its answer ("word", left edge "at")
## and its clue in "lines" of whole words that start at "x" and have "room" (a word too long for a line is cut with …,
## and "cut" says so). `memo` keeps what was measured, for a caller that lays out many lists; the row is the memo's
## own, not to be changed.
static func _mini_row(entry: Array, lpx: float, width: float, memo: Dictionary) -> Dictionary:
	var key := [entry[2], entry[3], lpx, width]
	if not memo.has(key):
		var word := String(entry[2]).to_upper()
		var at := 3.2 * lpx
		var x := at + Style.strong_width(word, lpx) + 0.7 * lpx
		var room := maxf(0.0, width - x)
		var lines := PackedStringArray([entry[3]])
		var cut := false
		if Style.width(entry[3], lpx) > room:
			lines = Style.wrap_lines(entry[3], lpx, room)
			for i in lines.size():
				if not lines[i].contains(" "):
					var whole := lines[i]
					lines[i] = Style.clip(whole, lpx, room)
					cut = cut or lines[i] != whole
		memo[key] = {"word": word, "at": at, "x": x, "room": room, "lines": lines, "cut": cut}
	return memo[key]

## Where a finished Tiny Crossword's grid and its list of `entries` (mini_entries) go in `area`, for body text of `px`
## and small text of `small`: {"grid", "list" (Rect2), "px" (text size), "line" (line step), "rows"}. A row is a
## _mini_row with its "head" (7 A) and "y", the centre of its first line: the number and the answer sit there, and a
## clue too long for the line goes on under itself, broken between words. The list takes the height its rows need and
## the grid what is left. Where that is too little (stacked: under 3/10 of the area's height for the grid) the text
## drops toward the small size, then the lines close up, then a stacked grid gives way down to 2/10; only an area
## that still cannot hold the list cuts the longest clues with …. The text also drops toward the small size while a
## word is too long for its line (a hyphenated one in the narrow list beside the grid). Pure arithmetic: _mini draws it
## and tests/test.gd measures it (`memo`: see _mini_row).
static func mini_layout(area: Rect2, px: float, small: float, entries: Array, memo := {}) -> Dictionary:
	var wide := area.size.x >= 1.3 * area.size.y
	var gap := 0.04 * area.size.x if wide else 0.03 * area.size.y
	var side := minf(area.size.y, 0.45 * area.size.x) if wide else 0.3 * area.size.y
	var width := minf(area.size.x - side - gap, 30 * px) if wide else area.size.x
	var room := area.size.y if wide else area.size.y - gap - side
	var lpx := px
	var lines := 0
	while true:  # the largest text that cuts no word and whose rows fit at their usual spacing; the small size when none does
		lines = 0
		var cut := false
		for entry: Array in entries:
			var row := _mini_row(entry, lpx, width, memo)
			lines += row["lines"].size()
			cut = cut or row["cut"]
		if (not cut and (lines * _LINE + entries.size() * _ROW) * lpx <= room) or lpx <= minf(px, small):
			break
		lpx = maxf(minf(px, small), lpx - 1)
	var rows := []
	for entry: Array in entries:
		var row: Dictionary = _mini_row(entry, lpx, width, memo).duplicate()
		row["head"] = "%d %s" % [entry[0], entry[1].substr(0, 1)]
		rows.append(row)
	if not wide:
		room = clampf(lines * _TIGHT * lpx, room, area.size.y - gap - 0.2 * area.size.y)
	while lines > rows.size() and lines * _TIGHT * lpx > room:  # still too tall: the row with the most lines loses one
		var most: Dictionary = rows[0]
		for row: Dictionary in rows:
			if row["lines"].size() >= most["lines"].size():
				most = row
		var kept: PackedStringArray = most["lines"].duplicate()
		var n := kept.size()
		kept[n - 2] = Style.clip(kept[n - 2] + " " + kept[n - 1], lpx, most["room"])
		kept.remove_at(n - 1)
		most["lines"] = kept
		lines -= 1
	var loose := (lines * _LINE + rows.size() * _ROW) * lpx
	var tight := lines * _TIGHT * lpx
	var ease := clampf((room - tight) / maxf(1.0, loose - tight), 0.0, 1.0)  # 1: the usual spacing, 0: closed up
	var line := minf(lerpf(_TIGHT, _LINE, ease) * lpx, room / maxi(1, lines))
	var between := ease * _ROW * lpx
	var height := lines * line + rows.size() * between
	var square: Rect2
	var list: Rect2
	if wide:
		var left := area.position.x + (area.size.x - side - gap - width) / 2
		square = Rect2(left, area.position.y + (area.size.y - side) / 2, side, side)
		list = Rect2(left + side + gap, area.position.y + (area.size.y - height) / 2, width, height)
	else:
		side = minf(area.size.x, area.size.y - gap - height)
		square = _square(area, side)
		list = Rect2(area.position.x, area.position.y + side + gap, width, height)
	var y := list.position.y
	for row: Dictionary in rows:
		row["y"] = y + (between + line) / 2
		y += row["lines"].size() * line + between
	return {"grid": square, "list": list, "px": lpx, "line": line, "rows": rows}

static func _mini(item: CanvasItem, area: Rect2, e: Dictionary) -> void:
	var grid: String = e["grid"]
	var lay := mini_layout(area, Style.px(item, &"body"), Style.px(item, &"small"), mini_entries(grid, e.get("pick")))
	_mini_grid(item, lay["grid"], grid)
	var lpx: float = lay["px"]
	var left: float = lay["list"].position.x
	for row: Dictionary in lay["rows"]:
		var y: float = row["y"]
		Style.text(item, Vector2(left + Style.width(row["head"], lpx) / 2, y), row["head"], lpx, Style.color(&"dim"))
		Style.title(item, Vector2(left + row["at"] + Style.strong_width(row["word"], lpx) / 2, y), row["word"], lpx, Style.color(&"entry"))
		for line: String in row["lines"]:
			Style.text(item, Vector2(left + row["x"] + Style.width(line, lpx) / 2, y), line, lpx, Style.color(&"text"))
			y += lay["line"]

static func _mini_grid(item: CanvasItem, r: Rect2, grid: String) -> void:
	var m := Mini.new()
	m.grid = grid
	var side := r.size.x / 5
	Style.box(item, r.grow(2), Style.color(&"deep"), side * 0.1)
	for i in 25:
		if grid[i] == "#":
			continue
		var cell := Rect2(r.position + Vector2(i % 5, i / 5) * side, Vector2.ONE * side).grow(-1)
		Style.box(item, cell, Style.color(&"mini_cell"), side * 0.07)
		var n := m.starts.find(i)
		if n >= 0:
			Style.text(item, cell.position + Vector2.ONE * side * 0.17, str(m.numbers[n]), side * 0.25, Style.color(&"text"))
		Style.letter(item, MiniScreen.letter_at(cell), grid[i].to_upper(), MiniScreen.letter_px(cell), Style.color(&"text"))
