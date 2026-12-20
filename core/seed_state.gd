## The one seed every game takes its puzzles from, and how many puzzles each game has dealt with it.
## Saved in save_path; a missing or damaged file, or any saved seed that is not exactly six digits, gets a fresh seed. No nodes/ui; only App changes it.
class_name SeedState
extends RefCounted

## "" disables saving (tests).
static var save_path: String = "user://shared-sequence.cfg"

var code := ""  ## six digits, "123456"; always set
var counts := {}  ## game id -> puzzles dealt with this seed (Tiny Crossword: finished)

static func restore() -> SeedState:
	var s := SeedState.new()
	s._load()
	return s

## A new random seed; every counter starts over.
func generate() -> void:
	_start(SharedSeed.generate())

## False, changing nothing, if `text` is not a seed; else it is the seed and every counter starts over.
func set_code(text: String) -> bool:
	var c := SharedSeed.normalize(text)
	if c.is_empty():
		return false
	_start(c)
	return true

func count(game: String) -> int:
	return int(counts.get(game, 0))

## The puzzle `game` is to deal (Tiny Crossword: is on): seed, game and counter alone decide it, so the same on every device.
func value(game: String) -> int:
	return SharedSeed.sequence(SharedSeed.number(code), game, count(game))

## `game` moved on to its next puzzle.
func advance(game: String) -> void:
	counts[game] = count(game) + 1
	save()

func save() -> void:
	if save_path.is_empty():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("sequence", "seed", code)
	cfg.set_value("sequence", "counts", counts)
	if cfg.save(save_path + ".tmp") == OK:  # write temp, rename: a kill cannot truncate the file
		DirAccess.rename_absolute(save_path + ".tmp", save_path)

func _start(c: String) -> void:
	code = c
	counts = {}
	save()

func _load() -> void:
	var cfg := ConfigFile.new()
	if not save_path.is_empty() and cfg.load(save_path) == OK:
		var text := str(cfg.get_value("sequence", "seed", "")).strip_edges()
		# exactly six digits as saved; anything else (K7M-4QX, 123-456, G2-...) is an older seed: a fresh one replaces it
		code = text if text.length() == 6 and SharedSeed.normalize(text) == text else ""
		var saved: Variant = cfg.get_value("sequence", "counts", {})
		if saved is Dictionary and not code.is_empty():
			var moved := false
			for key: Variant in saved:
				var game: Variant = SharedSeed.OLD_IDS.get(key, key)
				if game != key and saved.has(game):  # both ids saved: the new one wins
					continue
				moved = moved or game != key
				if game in SharedSeed.GAMES and saved[key] is int and saved[key] > 0:
					counts[game] = saved[key]
			if moved:
				save()
	if code.is_empty():
		counts = {}
		generate()
