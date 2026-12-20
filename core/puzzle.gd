## Pure static Sudoku rules; grid = PackedInt32Array of 81 digits, row-major, 0 = empty.
## No Game, nodes or input.
class_name Puzzle

## Level name -> target givens.
const LEVELS: Dictionary = {"Easy": 40, "Medium": 34, "Hard": 29, "Expert": 24}
const _DIGITS: Array = [1, 2, 3, 4, 5, 6, 7, 8, 9]

static var _peers: Array[PackedInt32Array] = []
static var _units := PackedInt32Array()  # per cell: row, column, box index (27 masks)
static var _pop := PackedByteArray()  # popcount of 10-bit masks

## The 20 cells sharing a row, column or box.
static func peers(i: int) -> PackedInt32Array:
	_build()
	return _peers[i]

## Empty if unsolvable.
static func solve(grid: PackedInt32Array) -> PackedInt32Array:
	var g := grid.duplicate()
	return g if _fill(g, 1, false) == 1 else PackedInt32Array()

## Counts up to limit.
static func count_solutions(grid: PackedInt32Array, limit: int = 2) -> int:
	return _fill(grid.duplicate(), limit, false)

## Unique-solution, 180-degree-symmetric puzzle dug to `givens` clues (a clue or two more if stuck).
## A stuck dig is retried up to 8 times for the best.
static func generate(givens: int, rng: RandomNumberGenerator = null) -> PackedInt32Array:
	var best := _dig(givens, rng)
	for attempt in 7:
		if best.count(0) >= 81 - givens - 2:
			break
		var g := _dig(givens, rng)
		if g.count(0) > best.count(0):
			best = g
	return best

static func _dig(givens: int, rng: RandomNumberGenerator) -> PackedInt32Array:
	var g := PackedInt32Array()
	g.resize(81)
	_fill(g, 1, true, rng)
	var left := 81
	var pairs := range(41)  # i and mirror 80 - i; 40 is its own
	SharedSeed.shuffle(pairs, rng)
	for i: int in pairs:
		var cost := 1 if i == 40 else 2
		if left - cost < givens:  # never below target
			continue
		var a := g[i]
		var b := g[80 - i]
		g[i] = 0
		g[80 - i] = 0
		if count_solutions(g) == 1:
			left -= cost
		else:
			g[i] = a
			g[80 - i] = b
	return g

static func conflict(grid: PackedInt32Array, i: int) -> bool:
	if grid[i] == 0:
		return false
	for p in peers(i):
		if grid[p] == grid[i]:
			return true
	return false

static func solved(grid: PackedInt32Array) -> bool:
	for i in 81:
		if grid[i] == 0 or conflict(grid, i):
			return false
	return true

@warning_ignore("integer_division")
static func _build() -> void:
	if not _peers.is_empty():
		return
	_pop.resize(1024)
	for m in range(1, 1024):
		_pop[m] = _pop[m >> 1] + (m & 1)
	for i in 81:
		_units.append_array(PackedInt32Array([i / 9, 9 + i % 9, 18 + i / 27 * 3 + i % 9 / 3]))
	for i in 81:
		var p := PackedInt32Array()
		for j in 81:
			for u in 3:
				if j != i and _units[i * 3 + u] == _units[j * 3 + u]:
					p.append(j)
					break
		_peers.append(p)

static func _toggle(used: PackedInt32Array, cell: int, bit: int) -> void:
	for u in 3:
		used[_units[cell * 3 + u]] ^= bit

# Fills g with up to `limit` solutions, returns the count; g keeps the last.
# `shuffle` randomizes digit order (random full grid from empty).
static func _fill(g: PackedInt32Array, limit: int, shuffle: bool, rng: RandomNumberGenerator = null) -> int:
	_build()
	var used := PackedInt32Array()
	used.resize(27)
	for i in 81:
		if g[i] != 0:
			var bit := 1 << g[i]
			for u in 3:
				if used[_units[i * 3 + u]] & bit:
					return 0
			_toggle(used, i, bit)
	return _search(g, used, limit, shuffle, rng)

# Branches on the empty cell with fewest candidates.
static func _search(g: PackedInt32Array, used: PackedInt32Array, limit: int, shuffle: bool, rng: RandomNumberGenerator) -> int:
	var cell := -1
	var mask := 0
	var fewest := 10
	for i in 81:
		if g[i] == 0:
			var m := ~(used[_units[i * 3]] | used[_units[i * 3 + 1]] | used[_units[i * 3 + 2]]) & 0x3FE
			if _pop[m] < fewest:
				cell = i
				mask = m
				fewest = _pop[m]
				if fewest < 2:
					break
	if cell < 0:
		return 1
	var order := _DIGITS
	if shuffle:
		order = _DIGITS.duplicate()
		SharedSeed.shuffle(order, rng)
	var found := 0
	for d: int in order:
		var bit := 1 << d
		if mask & bit:
			g[cell] = d
			_toggle(used, cell, bit)
			found += _search(g, used, limit - found, shuffle, rng)
			if found >= limit:
				return found
			g[cell] = 0
			_toggle(used, cell, bit)
	return found
