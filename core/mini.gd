## Tiny Crossword: a 5x5 crossword of this app's deck picked by the seed, entry selection and progress (kept per deck).
## A grid is 25 letters or "#" (black); its entries are the runs of 3+ letters, across ones first, numbered as in print.
## No nodes/ui; only App and MiniScreen call it.
class_name Mini
extends RefCounted

signal changed  ## a letter was typed

static var save_path := "user://mini.cfg"
static var clues := {}  ## word -> its first clue
static var options := {}  ## word -> all its clues (PackedStringArray, never empty)
static var _grids := PackedStringArray()  ## this app's grids file
var value := -1  ## the puzzle (SharedSeed.sequence); -1 until loaded
var number := 1  ## 1-based puzzle number, shown only
var tone := Edition.TONE
var grid := "":  ## the answer; setting it lays out the entries
	set(value):
		grid = value
		_lay_out()
var starts: Array[int] = []  ## first cell of each entry, across ones first
var numbers: Array[int] = []  ## each entry's printed number
var across := 0  ## entries below this index are across
var letters := ""
var entry := 0
var cell := 0
var seed_code := ""  ## the seed the puzzle came from, shown in history
var started := 0  ## unix time of the first letter of this puzzle; 0 none yet
var history: Array = []  ## solved crosswords (older ones may be of the other deck), newest last (History), kept in save_path under [history]
var _logged := false  ## this puzzle is in history

## Forgets every saved crossword (a new seed starts over); solved ones stay in history.
static func wipe() -> void:
	if save_path == "" or not FileAccess.file_exists(save_path):
		return
	var cfg := ConfigFile.new()
	if cfg.load(save_path) == OK and cfg.has_section("history"):
		var kept := ConfigFile.new()
		kept.set_value("history", "entries", cfg.get_value("history", "entries"))
		kept.save(save_path)
	else:
		DirAccess.remove_absolute(save_path)

## [word, clues] of a bank line `word clue | another clue`; a "!" before a clue is dropped.
static func split_line(line: String) -> Array:
	var found := PackedStringArray()
	for part in line.substr(line.find(" ")+1).split(" | ",false):
		var text := part.strip_edges().trim_prefix("!").strip_edges()
		if not text.is_empty():
			found.append(text)
	if found.is_empty():
		found.append("")
	return [line.get_slice(" ",0), found]

## Fills `clues` and `options` once; a later line for a word replaces the earlier one.
static func load_clues() -> void:
	if clues.is_empty():
		for line in FileAccess.get_file_as_string("res://data/mini.txt").split("\n",false):
			var parts := split_line(line)
			options[parts[0]] = parts[1]
			clues[parts[0]] = parts[1][0]

static func grid_count() -> int:
	return _deck().size()

static func _deck() -> PackedStringArray:
	if _grids.is_empty():
		_grids = FileAccess.get_file_as_string("res://data/mini_%s.txt" % Edition.TONE).split("\n",false)
	return _grids

## This app's grid for the puzzle `seed_value`, with its saved letters if they were typed into that grid.
## `pick` is the grid's place in the grids file; -1: `seed_value` chooses it.
func load_puzzle(seed_value: int, puzzle_number := 1, pick := -1) -> void:
	tone = Edition.TONE
	value = seed_value
	number = puzzle_number
	load_clues()
	var grids := _deck()
	grid = grids[(pick if pick >= 0 else seed_value) % grids.size()]
	letters = ".".repeat(25)
	started = 0
	var cfg := ConfigFile.new()
	if save_path != "" and cfg.load(save_path) == OK:
		history = History.clean(cfg.get_value("history","entries",[]),_entry_ok)
		if cfg.get_value(tone,"puzzle",-1) == value and str(cfg.get_value(tone,"grid","")) == grid:
			var saved: Variant = cfg.get_value(tone,"letters","")
			if saved is String and _fits(saved):
				letters = saved
				started = History.clean_time(cfg.get_value(tone,"started",0))
	_logged = solved()
	select_entry(0)

func save() -> void:
	if save_path == "":
		return
	var cfg := ConfigFile.new()
	cfg.load(save_path)
	cfg.set_value(tone,"puzzle",value)
	cfg.set_value(tone,"grid",grid)
	cfg.set_value(tone,"letters",letters)
	cfg.set_value(tone,"started",started)
	cfg.set_value("history","entries",history)
	cfg.save(save_path)

func cells(k: int) -> Array[int]:
	var result: Array[int] = []
	var i := starts[k]
	while i < 25 and grid[i] != "#" and (k >= across or i/5 == starts[k]/5):
		result.append(i)
		i += 1 if k < across else 5
	return result

func _lay_out() -> void:
	starts.clear()
	numbers.clear()
	var downs: Array[int] = []
	var number_at := {}
	for i in 25:
		if grid.length() != 25 or grid[i] == "#":
			continue
		var opens_across := (i%5 == 0 or grid[i-1] == "#") and i%5 < 4 and grid[i+1] != "#"
		var opens_down := (i < 5 or grid[i-5] == "#") and i < 20 and grid[i+5] != "#"
		if opens_across or opens_down:
			number_at[i] = number_at.size() + 1
		if opens_across:
			starts.append(i)
		if opens_down:
			downs.append(i)
	across = starts.size()
	starts.append_array(downs)
	for i in starts:
		numbers.append(number_at[i])

func clue() -> String:
	var word := ""
	for i in cells(entry):
		word += grid[i]
	return clue_for(word)

## The clue this puzzle shows for `word`: the puzzle alone picks among the word's clues.
func clue_for(word: String) -> String:
	return clue_of(word, value)

## The clue puzzle `pick` (a puzzle's `value`) shows for `word`; "" for a word the bank no longer has.
static func clue_of(word: String, pick: int) -> String:
	load_clues()
	if not options.has(word):
		return ""
	var all: PackedStringArray = options[word]
	var letters := 0  # from the word's letters alone: the same in every build, which String.hash() does not promise
	for i in word.length():
		letters = (letters * 31 + word.unicode_at(i)) % 1000003
	return all[posmod(pick + letters, all.size())]

func select_entry(k: int) -> void:
	entry = posmod(k,starts.size())
	cell = starts[entry]
	for i in cells(entry):
		if letters[i] == ".":
			cell = i
			break

func select(i: int) -> void:
	var want_across := (entry<across) != (cell==i)
	for k in starts.size():
		if (k<across) == want_across and i in cells(k):
			entry = k
	cell = i

func solved() -> bool:
	return not grid.is_empty() and letters.replace("#",".") == grid.replace("#",".")

func in_progress() -> bool:
	return not grid.is_empty() and letters != ".".repeat(25) and not solved()

func clear() -> void:
	started = 0
	letters = ".".repeat(25)
	select_entry(0)
	save()

func type_letter(letter: String) -> void:
	_type(letter)
	if solved() and not _logged:
		_logged = true
		var e := History.stamp(History.SOLVED, started, {"seed": seed_code, "n": number})
		e["tone"] = tone
		e["grid"] = grid
		e["pick"] = value  # which of each word's clues it showed (clue_of)
		History.add(history, e)
		save()
	changed.emit()

## The history the history screen shows: never the crossword being played (a grid comes round again).
func shown_history() -> Array:
	if grid.is_empty() or solved():
		return history
	return History.others(history, func(e: Dictionary) -> bool: return e["grid"] == grid)

static func _entry_ok(e: Dictionary) -> bool:
	if not History.stamp_ok(e, [History.SOLVED]) or not e.get("tone") in Words.DECKS or not e.get("grid") is String or e["grid"].length() != 25:
		return false
	for c: String in e["grid"]:
		if c != "#" and (c < "a" or c > "z"):
			return false
	if e.has("pick"):  # entries from before a word had several clues have none
		if not (e["pick"] is int or e["pick"] is float):
			return false
		e["pick"] = int(e["pick"])
	return true

func _fits(text: String) -> bool:
	if text.length() != 25:
		return false
	for c in text:
		if c != "." and (c < "a" or c > "z"):
			return false
	return true

func _type(letter: String) -> void:
	if solved():
		return
	if started == 0 and letter != ".":
		started = History.now()
	var line := cells(entry)
	var j := line.find(cell)
	if letter == "." and letters[cell] == "." and j>0:
		cell = line[j-1]
	letters[cell] = letter
	if letter != ".":
		for n in range(j+1,line.size()):
			if letters[line[n]] == ".":
				cell = line[n]
				save()
				return
		if letters.contains("."):
			for k in range(1,starts.size()+1):
				for i in cells((entry+k)%starts.size()):
					if letters[i] == ".":
						select_entry(entry+k)
						save()
						return
	save()
