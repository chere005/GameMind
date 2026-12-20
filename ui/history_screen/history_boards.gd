## Read-only pictures of one finished or given-up puzzle, drawn into a rectangle of the history screen. Static: they
## read a history entry (a Dictionary saved by a model in core/) and nothing else, so they never show a puzzle still
## being played.
extends RefCounted

const Art := preload("res://ui/art.gd")

## Draws `e` of game `id` in `area`; returns how many lines of its list (Word Hive) are out of sight below `scroll`.
static func draw(item: CanvasItem, id: String, area: Rect2, e: Dictionary, scroll := 0) -> int:
	match id:
		"sudoku": _sudoku(item, area, e)
		"wordle": _wordle(item, area, e)
		"tiles": _tiles(item, area, e)
		"mini": _mini(item, area, e)
		"bee": return _bee(item, area, e, scroll)
	return 0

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
	Style.box(item, r, Style.color(&"cell"), 0.06 * c)
	for k in range(1, 9):
		if k % 3 != 0:
			_rule(item, r, k * c, Style.color(&"line"), maxf(1, 0.02 * c))
	for k in [3, 6]:
		_rule(item, r, k * c, bold, line_w)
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

static func _rule(item: CanvasItem, r: Rect2, at: float, color: Color, width: float) -> void:
	item.draw_line(r.position + Vector2(at, 0), r.position + Vector2(at, r.size.y), color, width)
	item.draw_line(r.position + Vector2(0, at), r.position + Vector2(r.size.x, at), color, width)

static func _wordle(item: CanvasItem, area: Rect2, e: Dictionary) -> void:
	var gap := 0.06
	var rows := Wordle.TRIES + (Wordle.TRIES - 1) * gap
	var cols := Wordle.LENGTH + (Wordle.LENGTH - 1) * gap
	var line := 1.6 * Style.px(item, &"body")
	var t := minf((area.size.y - line) / rows, area.size.x / cols)
	var x := area.position.x + (area.size.x - cols * t) / 2
	var top := area.position.y + maxf(0.0, (area.size.y - line - rows * t) / 2)
	var answer: String = e["answer"]
	var guesses: Array = e["guesses"]
	for row in Wordle.TRIES:
		var marks: Array[int] = []
		if row < guesses.size():
			marks = Wordle.marks(guesses[row], answer)
		for col in Wordle.LENGTH:
			var r := Rect2(x + col * (1 + gap) * t, top + row * (1 + gap) * t, t, t)
			if row >= guesses.size():
				Style.box(item, r, Style.color(&"cell"), 0.19 * t, Style.color(&"line"), 1)
				continue
			Style.box(item, r, Style.color([&"miss", &"near", &"hit"][marks[col]]), 0.19 * t)
			Style.letter(item, r.get_center(), String(guesses[row][col]).to_upper(), Style.letter_px(r.size.y, r.size.x, 0.68, 0.84), Style.color(&"text" if marks[col] == Wordle.MISS else &"mark_text"))
	var said := "The word was %s." % answer.to_upper()
	Style.say(item, Vector2(area.get_center().x, top + rows * t + line / 2), said, roundf(Style.WORDLE * Style.px(item, &"body")), Style.color(&"text"), area.size.x, 1, true)

static func _tiles(item: CanvasItem, area: Rect2, e: Dictionary) -> void:
	var side := minf(area.size.x, area.size.y)
	var board := _square(area, side)
	board.position.y += (area.size.y - side) / 2
	Style.panel(item, board, Style.color(&"tile_board"), 0.045 * side, Style.color(&"tile_empty"))
	var pad := 0.021 * side
	var cell := (side - 5 * pad) / Tiles.SIDE
	var grid: Array = e["grid"]
	for i in grid.size():
		var r := Rect2(board.position + Vector2(pad + (i % Tiles.SIDE) * (cell + pad), pad + (i / Tiles.SIDE) * (cell + pad)), Vector2(cell, cell))
		var v := int(grid[i])
		if v == 0:
			Style.box(item, r, Style.color(&"tile_empty"), 0.15 * cell)
			continue
		var level := mini(12, roundi(log(v) / log(2.0)) - 1)
		var paint := Style.color("tile%d" % level)
		Style.box(item, r, paint.darkened(0.18), cell * 0.15)
		r.size.y -= cell * 0.038
		var rim := Style.color(&"tile1") if v >= Tiles.GOAL else paint.lightened(0.24)
		Style.box(item, r, paint, cell * 0.15, rim, cell * (0.035 if v >= Tiles.GOAL else 0.015))
		Style.title(item, r.get_center(), str(v), cell * 0.5, Style.color(&"deep" if level < 4 else &"mark_text"), cell * 0.84)

## The words of a crossword's entries in order: [number, "Across"/"Down", word, clue].
static func mini_entries(grid: String) -> Array:
	Mini.load_clues()
	var m := Mini.new()
	m.grid = grid
	var out := []
	for k in m.starts.size():
		var word := ""
		for i in m.cells(k):
			word += grid[i]
		out.append([m.numbers[k], "Across" if k < m.across else "Down", word, Mini.clues.get(word, "")])
	return out

static func _mini(item: CanvasItem, area: Rect2, e: Dictionary) -> void:
	var grid: String = e["grid"]
	var px := Style.px(item, &"body")
	var step := 1.45 * px
	var wide := area.size.x >= 1.3 * area.size.y
	var side: float
	var list: Rect2
	if wide:
		side = minf(area.size.y, 0.45 * area.size.x)
		list = Rect2(area.position.x + side + 0.04 * area.size.x, area.position.y, area.size.x - side - 0.04 * area.size.x, area.size.y)
		var used := side + 0.04 * area.size.x + minf(list.size.x, 30 * px)
		list.position.x = area.position.x + (area.size.x - used) / 2 + side + 0.04 * area.size.x
		list.size.x = minf(list.size.x, 30 * px)
		side = minf(side, area.size.y)
		var left := area.position.x + (area.size.x - used) / 2
		_mini_grid(item, Rect2(left, area.position.y + maxf(0.0, (area.size.y - side) / 2), side, side), grid)
		list.position.y = area.position.y + maxf(0.0, (area.size.y - 10 * step) / 2)
	else:
		side = minf(area.size.x, maxf(0.3 * area.size.y, area.size.y - 10 * step - 0.03 * area.size.y))
		_mini_grid(item, _square(area, side), grid)
		list = Rect2(area.position.x, area.position.y + side + 0.03 * area.size.y, area.size.x, area.end.y - area.position.y - side - 0.03 * area.size.y)
		step = minf(step, list.size.y / 10)
	var small := Style.px(item, &"small")
	var lpx := minf(px, 0.72 * step)
	lpx = maxf(lpx, minf(small, px))
	var y := list.position.y + step / 2
	for entry: Array in mini_entries(grid):
		var head := "%d %s" % [entry[0], entry[1].substr(0, 1)]
		Style.text(item, Vector2(list.position.x + Style.width(head, lpx) / 2, y), head, lpx, Style.color(&"dim"))
		var word: String = String(entry[2]).to_upper()
		var x := list.position.x + 3.2 * lpx
		Style.title(item, Vector2(x + Style.strong_width(word, lpx) / 2, y), word, lpx, Style.color(&"entry"))
		x += Style.strong_width(word, lpx) + 0.7 * lpx
		var clue := Style.clip(entry[3], lpx, maxf(0.0, list.end.x - x))
		Style.text(item, Vector2(x + Style.width(clue, lpx) / 2, y), clue, lpx, Style.color(&"text"))
		y += step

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
		Style.title(item, cell.get_center(), grid[i].to_upper(), side * 0.53, Style.color(&"text"))

## Word Hive: the seven letters, then every word of the puzzle's list, found ones bright (pangrams in the hive colour)
## and missed ones dim. A list longer than its room scrolls; returns how many lines are below the ones shown.
static func _bee(item: CanvasItem, area: Rect2, e: Dictionary, scroll: int) -> int:
	var wide := area.size.x >= 1.3 * area.size.y
	var spacing := 1.06
	var tall := 2 * spacing * sqrt(3.0) + 2.0
	var across := 2 * spacing * sqrt(3.0) + sqrt(3.0)
	var comb: Rect2
	var list: Rect2
	var gap := 0.03 * minf(area.size.x, area.size.y)
	if wide:
		var radius := minf(area.size.y * 0.8 / tall, 0.34 * area.size.x / across)
		comb = Rect2(area.position, Vector2(across * radius, tall * radius))
		var left := area.position.x + maxf(0.0, (area.size.x - comb.size.x - gap - minf(area.size.x - comb.size.x - gap, 36 * Style.px(item, &"body"))) / 2)
		comb.position = Vector2(left, area.position.y + (area.size.y - comb.size.y) / 2)
		list = Rect2(comb.end.x + gap, area.position.y, minf(area.end.x - comb.end.x - gap, 36 * Style.px(item, &"body")), area.size.y)
	else:
		var radius := minf(0.3 * area.size.y / tall, area.size.x * 0.6 / across)
		comb = Rect2(area.position.x + (area.size.x - across * radius) / 2, area.position.y, across * radius, tall * radius)
		list = Rect2(area.position.x, comb.end.y + gap, area.size.x, area.end.y - comb.end.y - gap)
	var r := comb.size.y / tall
	var step := spacing * sqrt(3.0) * r
	var centre := comb.get_center()
	var letters: Array = [e["center"]] + e["outer"]
	for k in 7:
		var at := centre if k == 0 else centre + Vector2.from_angle(deg_to_rad(60.0 * (k - 1))) * step
		var fill := Style.color(&"hive" if k == 0 else &"key")
		Art.hexagon(item, at + Vector2.DOWN * 0.05 * r, r, fill.darkened(0.26) if k == 0 else Style.color(&"line"))
		Art.hexagon(item, at, r - 1.5, fill)
		Style.title(item, at, String(letters[k]).to_upper(), 0.73 * r, Style.color(&"bg" if k == 0 else &"text"))
	var possible: Array = e["possible"]
	var found: Array = e["found"]
	var px := Style.px(item, &"body")
	var small := Style.px(item, &"small")
	var head := "Found %d of %d words" % [found.size(), possible.size()]
	Style.text(item, Vector2(list.position.x + Style.width(head, small) / 2, list.position.y + small * 0.6), head, small, Style.color(&"dim"))
	# Flow the words into lines.
	var line_h := 1.4 * px
	var lines := []
	var current := []
	var x := 0.0
	for w: String in possible:
		var width := Style.width(w, px)
		if x + width > list.size.x and not current.is_empty():
			lines.append(current)
			current = []
			x = 0.0
		current.append([w, x])
		x += width + 0.8 * px
	if not current.is_empty():
		lines.append(current)
	var top := list.position.y + small * 1.6 + line_h * 0.5
	var visible := maxi(1, int((list.end.y - top + line_h * 0.5) / line_h))
	var hidden := maxi(0, lines.size() - visible)
	var first := clampi(scroll, 0, hidden)
	for n in range(first, mini(lines.size(), first + visible)):
		var y := top + (n - first) * line_h
		for p: Array in lines[n]:
			var w: String = p[0]
			var got := w in found
			var ink := Style.color(&"hive" if Bee.is_pangram(w) else &"text") if got else Style.color(&"dim")
			Style.text(item, Vector2(list.position.x + p[1] + Style.width(w, px) / 2, y), w, px, ink)
	if hidden > 0:
		var more := "%d more lines: scroll" % (hidden - first) if first < hidden else "end of list"
		Style.text(item, Vector2(list.end.x - Style.width(more, small) / 2, list.position.y + small * 0.6), more, small, Style.color(&"dim"))
	return hidden
