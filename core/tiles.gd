## 2048: 4x4 grid; a move slides tiles, equal neighbours merge once; then a 2 (1 in 10: a 4) spawns.
## No nodes/ui; only App and TilesScreen call it.
class_name Tiles
extends RefCounted

signal changed

const SIDE := 4
const GOAL := 2048
const LEFT := Vector2i.LEFT
const RIGHT := Vector2i.RIGHT
const UP := Vector2i.UP
const DOWN := Vector2i.DOWN
const _MAX := 1 << 17  ## largest possible tile

## "" disables saving (tests).
static var save_path: String = "user://2048.json"

var grid: Array[int] = []  ## row-major, 0 empty; empty until started
var _rng: RandomNumberGenerator
var score := 0
var best := 0  ## kept across new games
var started := 0  ## unix time the puzzle was dealt; 0 unknown
var origin := {}  ## {"seed", "n"} it was dealt from; {} unknown
var history: Array = []  ## ended games, newest last (History); kept across new games
var _logged := false  ## this game is in history

## Empty game if the save is invalid.
static func restore() -> Tiles:
	var t := Tiles.new()
	t._load()
	return t

## Row after sliding to index 0: gaps close, equal neighbours merge once. Returns [row, points].
static func slide(row: Array[int]) -> Array:
	var out: Array[int] = []
	var gained := 0
	var tiles := row.filter(func(v: int) -> bool: return v != 0)
	var i := 0
	while i < tiles.size():
		if i + 1 < tiles.size() and tiles[i] == tiles[i + 1]:
			out.append(tiles[i] * 2)
			gained += tiles[i] * 2
			i += 2
		else:
			out.append(tiles[i])
			i += 1
	while out.size() < row.size():
		out.append(0)
	return [out, gained]

## `_deck` unused (word games only).
func new_game(_deck: String = "", seed_value := -1, from := {}) -> void:
	_abandon()
	started = History.now()
	origin = from
	_logged = false
	_rng = SharedSeed.random(seed_value)
	grid.assign(range(SIDE * SIDE).map(func(_i: int) -> int: return 0))
	score = 0
	_spawn()
	_spawn()
	changed.emit()
	save()

## Keeps the best score.
func clear() -> void:
	_abandon()
	started = 0
	origin = {}
	_logged = false
	grid = []
	score = 0
	changed.emit()
	save()

## False, changing nothing, if no tile moves.
func move(dir: Vector2i) -> bool:
	if grid.is_empty() or over():
		return false
	var moved := false
	var gained := 0
	for line in SIDE:
		var cells := _cells(dir, line)
		var row: Array[int] = []
		for c in cells:
			row.append(grid[c])
		var result := slide(row)
		for k in SIDE:
			if grid[cells[k]] != result[0][k]:
				grid[cells[k]] = result[0][k]
				moved = true
		gained += result[1]
	if not moved:
		return false
	score += gained
	best = maxi(best, score)
	_spawn()
	if over() and not _logged:
		_log("over")
	changed.emit()
	save()
	return true

func over() -> bool:
	if grid.is_empty() or grid.has(0):
		return false
	for i in grid.size():
		if i % SIDE < SIDE - 1 and grid[i] == grid[i + 1]:
			return false
		if i + SIDE < grid.size() and grid[i] == grid[i + SIDE]:
			return false
	return true

func top() -> int:
	return 0 if grid.is_empty() else grid.max()

## A tile reached GOAL (play continues).
func won() -> bool:
	return top() >= GOAL

func in_progress() -> bool:
	return not grid.is_empty() and not over()

## New game would lose progress.
func has_entries() -> bool:
	return score > 0 and in_progress()

func save() -> void:
	if save_path.is_empty():
		return
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file:  # write temp, rename: a kill cannot truncate the save
		var data := {"grid": Array(grid), "score": score, "best": best, "started": started, "origin": origin, "history": history}
		if _rng != null:
			data["rng"] = str(_rng.state)
		file.store_string(JSON.stringify(data))
		file.close()
		DirAccess.rename_absolute(save_path + ".tmp", save_path)

## A game dropped with a score is kept as ended early.
func _abandon() -> void:
	if has_entries():
		_log(History.GAVE_UP)

func _log(state: String) -> void:
	_logged = true
	var e := History.stamp(state, started, origin)
	e["grid"] = grid.duplicate()
	e["score"] = score
	e["top"] = top()
	History.add(history, e)

## The history the history screen shows (a 2048 board hides no answer, and an ended game is never dealt again).
func shown_history() -> Array:
	return history

static func _entry_ok(e: Dictionary) -> bool:
	if not History.stamp_ok(e, ["over", History.GAVE_UP]) or not History.is_num(e.get("score")) or not History.is_num(e.get("top")) or not e.get("grid") is Array or e["grid"].size() != SIDE * SIDE:
		return false
	for v: Variant in e["grid"]:
		if not v is float and not v is int or v < 0 or v > _MAX:
			return false
	return true

# Indices of line `line`, nearest the `dir` edge first.
func _cells(dir: Vector2i, line: int) -> Array[int]:
	var out: Array[int] = []
	for k in SIDE:
		match dir:
			LEFT: out.append(line * SIDE + k)
			RIGHT: out.append(line * SIDE + SIDE - 1 - k)
			UP: out.append(k * SIDE + line)
			_: out.append((SIDE - 1 - k) * SIDE + line)
	return out

func _spawn() -> void:
	var empty: Array[int] = []
	for i in grid.size():
		if grid[i] == 0:
			empty.append(i)
	if not empty.is_empty():
		grid[empty[SharedSeed.pick(empty.size(), _rng)]] = 4 if SharedSeed.pick(10, _rng) == 0 else 2

func _load() -> bool:
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK:
		return false
	var d: Variant = json.data
	if d is Dictionary:
		history = History.clean(d.get("history"), _entry_ok, ["score", "top", "grid"])
	if not d is Dictionary or not d.get("grid") is Array or d["grid"].size() != SIDE * SIDE or not d.get("score") is float or not d.get("best") is float or d["score"] < 0 or d["best"] < d["score"]:
		return false
	for v: Variant in d["grid"]:
		if not v is float or not (v == 0 or (v >= 2 and v <= _MAX and (int(v) & (int(v) - 1)) == 0)):
			return false
	grid.assign(d["grid"].map(func(v: float) -> int: return int(v)))
	if d.get("rng") is String and d["rng"].is_valid_int():
		_rng = SharedSeed.random(0)
		_rng.state = int(d["rng"])
	score = int(d["score"])
	best = int(d["best"])
	started = History.clean_time(d.get("started"))
	origin = History.clean_origin(d.get("origin"))
	_logged = over()
	return true
