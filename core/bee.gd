## Word Hive game: 7 letters; find 4+ letter words using them, middle letter required.
## No nodes/ui; only App and BeeScreen call it.
class_name Bee
extends RefCounted

signal changed

const MIN_LENGTH := 4
const PANGRAM_BONUS := 7
const MIN_WORDS := 25  ## fewer: redeal
const MIN_POINTS := 60
## [name, share of points]
const RANKS: Array = [["Newbie", 0.0], ["Getting going", 0.02], ["Moving up", 0.05], ["Good", 0.08], ["Solid", 0.15], ["Nice", 0.25], ["Great", 0.4], ["Amazing", 0.5], ["Genius", 0.7], ["Complete", 1.0]]

## "" disables saving (tests).
static var save_path: String = "user://wordhive.json"

var tone := Edition.TONE  ## the deck the game was dealt from (always this app's)
var center := ""  ## required letter; "" until started
var outer: Array[String] = []  ## shown order
var found: Array[String] = []
var possible: Array[String] = []  ## sorted
var total := 0  ## of all possible words
var started := 0  ## unix time the puzzle was dealt; 0 unknown
var origin := {}  ## {"seed", "n"} it was dealt from; {} unknown
var history: Array = []  ## finished and given-up puzzles, newest last (History)
var _logged := false  ## this puzzle is in history

## Empty game if the save is invalid.
static func restore() -> Bee:
	var b := Bee.new()
	b._load()
	return b

static func points(word: String) -> int:
	var n := 1 if word.length() == MIN_LENGTH else word.length()
	return n + (PANGRAM_BONUS if is_pangram(word) else 0)

static func is_pangram(word: String) -> bool:
	return _letters(word).size() == 7

## Pangram from this app's deck; random middle letter.
func new_game(seed_value := -1, from := {}) -> void:
	_abandon()
	started = History.now()
	origin = from
	_logged = false
	tone = Edition.TONE
	var rng := SharedSeed.random(seed_value)
	var seeds := Words.bee_seeds(SharedSeed.pick(5, rng))
	for attempt in 60:
		var letters := _letters(seeds[SharedSeed.pick(seeds.size(), rng)]).keys()
		center = letters[SharedSeed.pick(7, rng)]
		outer.assign(letters.filter(func(l: String) -> bool: return l != center))
		SharedSeed.shuffle(outer, rng)
		_solve()
		if possible.size() >= MIN_WORDS and total >= MIN_POINTS:
			break
	found = []
	changed.emit()
	save()

func clear() -> void:
	_abandon()
	started = 0
	origin = {}
	_logged = false
	center = ""
	outer = []
	found = []
	possible = []
	total = 0
	changed.emit()
	save()

## Returns {"ok", "message", "points"}.
func submit(word: String) -> Dictionary:
	word = word.to_lower()
	var why := ""
	if center.is_empty():
		why = "No puzzle yet."
	elif word.length() < MIN_LENGTH:
		why = "Too short."
	elif center not in word:
		why = "Missing the middle letter."
	elif word.length() != word.count(center) + _count_in(word, outer):
		why = "Bad letters."
	elif word in found:
		why = "Already found."
	elif word not in possible:
		why = "Not in the word list."
	if why != "":
		return {"ok": false, "message": why, "points": 0}
	found.append(word)
	if finished() and not _logged:
		_log(History.SOLVED)
	changed.emit()
	save()
	var p := points(word)
	return {"ok": true, "message": "Pangram! +%d" % p if is_pangram(word) else "+%d" % p, "points": p}

func shuffle() -> void:
	outer.shuffle()
	changed.emit()
	save()

func score() -> int:
	var n := 0
	for w in found:
		n += points(w)
	return n

## Last RANKS entry whose share is reached.
func rank() -> String:
	var name: String = RANKS[0][0]
	for r: Array in RANKS:
		if score() >= ceili(r[1] * total):
			name = r[0]
	return name

## Share for the next rank; 1 if none.
func next_share() -> float:
	for r: Array in RANKS:
		if score() < ceili(r[1] * total):
			return r[1]
	return 1.0

func in_progress() -> bool:
	return not center.is_empty() and not finished()

## Every word found (rank Complete).
func finished() -> bool:
	return not center.is_empty() and found.size() >= possible.size()

## New game would lose progress.
func has_entries() -> bool:
	return not found.is_empty() and in_progress()

func save() -> void:
	if save_path.is_empty():
		return
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file:  # write temp, rename: a kill cannot truncate the save
		file.store_string(JSON.stringify({"tone": tone, "center": center, "outer": Array(outer), "found": Array(found), "started": started, "origin": origin, "history": history}))
		file.close()
		DirAccess.rename_absolute(save_path + ".tmp", save_path)

## A puzzle dropped with words found is kept as given up.
func _abandon() -> void:
	if has_entries():
		_log(History.GAVE_UP)

func _log(state: String) -> void:
	_logged = true
	var e := History.stamp(state, started, origin)
	e["tone"] = tone
	e["center"] = center
	e["outer"] = outer.duplicate()
	e["found"] = found.duplicate()
	e["possible"] = possible.duplicate()
	e["score"] = score()
	e["total"] = total
	e["rank"] = rank()
	History.add(history, e)

## The history the history screen shows: never the puzzle being played.
func shown_history() -> Array:
	if not in_progress():
		return history
	var now := _hive(center, outer)
	return History.others(history, func(e: Dictionary) -> bool: return _hive(e["center"], e["outer"]) == now)

static func _hive(middle: String, ring: Array) -> String:
	var letters := ring.duplicate()
	letters.sort()
	return middle + "".join(letters)

static func _entry_ok(e: Dictionary) -> bool:
	return History.stamp_ok(e, [History.SOLVED, History.GAVE_UP]) and e.get("tone") in Words.DECKS and History.is_words([e.get("center")], 1) and History.is_words(e.get("outer"), 1) and e["outer"].size() == 6 and History.is_words(e.get("found")) and History.is_words(e.get("possible")) and History.is_num(e.get("score")) and History.is_num(e.get("total")) and e.get("rank") is String

static func _letters(word: String) -> Dictionary:
	var out := {}
	for c in word:
		out[c] = true
	return out

func _count_in(word: String, letters: Array[String]) -> int:
	var n := 0
	for c in word:
		if c in letters:
			n += 1
	return n

# Deck words fitting the puzzle.
func _solve() -> void:
	var ok := {center: true}
	for l in outer:
		ok[l] = true
	possible = []
	total = 0
	for w: String in Words.words():
		if w.length() < MIN_LENGTH or not w.contains(center):
			continue
		var fits := true
		for c in w:
			if not ok.has(c):
				fits = false
				break
		if fits:
			possible.append(w)
			total += points(w)
	possible.sort()

func _load() -> bool:
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK:
		return false
	var d: Variant = json.data
	if d is Dictionary:
		history = History.clean(d.get("history"), _entry_ok, ["score", "total"])
	if not d is Dictionary or not d.get("tone") is String or not d["tone"] in Words.TONES or not d.get("center") is String or d["center"].length() != 1 or not d.get("outer") is Array or d["outer"].size() != 6 or not d.get("found") is Array:
		return false
	var seen := {d["center"]: true}
	for l: Variant in d["outer"]:
		if not l is String or l.length() != 1 or seen.has(l):
			return false
		seen[l] = true
	tone = d["tone"]
	center = d["center"]
	outer.assign(d["outer"])
	_solve()
	found.assign(d["found"].filter(func(w: Variant) -> bool: return w is String and w in possible))
	started = History.clean_time(d.get("started"))
	origin = History.clean_origin(d.get("origin"))
	_logged = finished()
	return true
