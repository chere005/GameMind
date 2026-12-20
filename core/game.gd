## Sudoku play session: givens, grid, pencil marks, undo, save/load.
## No nodes/ui; only App and PlayScreen call it.
class_name Game
extends RefCounted

signal changed

## "" disables saving (tests).
static var save_path: String = "user://game.json"

var level := "Easy"
var givens := PackedInt32Array()
var grid := PackedInt32Array()
var notes := PackedInt32Array()  # bit d = mark d
var _undo: Array = []  # [grid, notes]; arrays replaced, never mutated
var started := 0  ## unix time the puzzle was dealt; 0 unknown
var origin := {}  ## {"seed", "n"} it was dealt from; {} unknown
var history: Array = []  ## finished and given-up puzzles, newest last (History)
var _logged := false  ## this puzzle is in history

## Empty game (level "Easy") if the save is invalid.
static func restore() -> Game:
	var game := Game.new()
	game._load()
	return game

## Blocks while generating.
func new_game(lv: String, seed_value := -1, from := {}) -> void:
	_abandon()
	level = lv
	started = History.now()
	origin = from
	_logged = false
	givens = Puzzle.generate(Puzzle.LEVELS[lv], SharedSeed.random(seed_value))
	grid = givens.duplicate()
	notes = givens.duplicate()
	notes.fill(0)
	_undo.clear()
	changed.emit()
	save()

func clear() -> void:
	_abandon()
	started = 0
	origin = {}
	_logged = false
	givens = PackedInt32Array()
	grid = PackedInt32Array()
	notes = PackedInt32Array()
	_undo.clear()
	changed.emit()
	save()

## Same digit again clears. Ignores givens.
func place(i: int, d: int) -> void:
	if is_given(i):
		return
	var g := grid.duplicate()
	var n := notes.duplicate()
	g[i] = 0 if g[i] == d else d
	n[i] = 0
	if g[i] != 0:
		for p in Puzzle.peers(i):
			n[p] &= ~(1 << d)
	_apply(g, n)

## Toggle mark d; empty non-given cells only.
func note(i: int, d: int) -> void:
	if grid[i] == 0:
		var n := notes.duplicate()
		n[i] ^= 1 << d
		_apply(grid, n)

func erase(i: int) -> void:
	place(i, grid[i])

## The undo stack is not saved.
func undo() -> void:
	if _undo.is_empty():
		return
	var snapshot: Array = _undo.pop_back()
	grid = snapshot[0]
	notes = snapshot[1]
	changed.emit()
	save()

func is_given(i: int) -> bool:
	return givens[i] != 0

## False with no puzzle.
func solved() -> bool:
	return not grid.is_empty() and Puzzle.solved(grid)

## Started and not solved.
func in_progress() -> bool:
	return not givens.is_empty() and not solved()

## New game would lose progress.
func has_entries() -> bool:
	return grid != givens or notes.count(0) != notes.size()

func save() -> void:
	if save_path.is_empty():
		return
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file:  # write temp, rename: a kill cannot truncate the save
		file.store_string(JSON.stringify({
			"level": level, "givens": Array(givens), "grid": Array(grid),
			"notes": Array(notes),
			"started": started, "origin": origin, "history": history,
		}))
		file.close()
		DirAccess.rename_absolute(save_path + ".tmp", save_path)

func _apply(g: PackedInt32Array, n: PackedInt32Array) -> void:
	if g == grid and n == notes:
		return
	_undo.append([grid, notes])
	grid = g
	notes = n
	if solved() and not _logged:
		_log(History.SOLVED)
	changed.emit()
	save()

## A puzzle dropped with entries in it is kept as given up.
func _abandon() -> void:
	if in_progress() and has_entries():
		_log(History.GAVE_UP)

func _log(state: String) -> void:
	_logged = true
	var e := History.stamp(state, started, origin)
	e["level"] = level
	e["givens"] = History.digits(givens)
	e["grid"] = History.digits(grid)
	e["solution"] = History.digits(grid if state == History.SOLVED else Puzzle.solve(givens))
	History.add(history, e)

## The history the history screen shows: never the puzzle being played.
func shown_history() -> Array:
	if not in_progress():
		return history
	var now := History.digits(givens)
	return History.others(history, func(e: Dictionary) -> bool: return e["givens"] == now)

static func _entry_ok(e: Dictionary) -> bool:
	return History.stamp_ok(e, [History.SOLVED, History.GAVE_UP]) and Puzzle.LEVELS.has(e.get("level")) and History.is_digits(e.get("givens"), 81) and History.is_digits(e.get("grid"), 81) and History.is_digits(e.get("solution"), 81)

func _load() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK:
		return false
	var d: Variant = json.data
	if d is Dictionary:
		history = History.clean(d.get("history"), _entry_ok)
	if not d is Dictionary or not Puzzle.LEVELS.has(d.get("level")):
		return false
	var parts: Array[PackedInt32Array] = []
	for key in ["givens", "grid", "notes"]:
		if not d.get(key) is Array or d[key].size() != 81:
			return false
		parts.append(PackedInt32Array(d[key]))
	for i in 81:
		var g := parts[0][i]
		if g < 0 or g > 9 or parts[1][i] < 0 or parts[1][i] > 9 or parts[2][i] < 0 or parts[2][i] > 1022 or (g != 0 and parts[1][i] != g):
			return false
	level = d["level"]
	givens = parts[0]
	grid = parts[1]
	notes = parts[2]
	started = History.clean_time(d.get("started"))
	origin = History.clean_origin(d.get("origin"))
	_logged = solved()
	return true
