## Word Guess: a hidden 5-letter word, six guesses marked per letter.
## No nodes/ui; only App and WordleScreen call it.
class_name Wordle
extends RefCounted

signal changed

const LENGTH := 5
const TRIES := 6
const MISS := 0  ## not in the word
const NEAR := 1  ## in the word, elsewhere
const HIT := 2  ## right place

## "" disables saving (tests).
static var save_path: String = "user://wordguess.json"

var tone := Edition.TONE  ## the deck the game was dealt from (always this app's)
var answer := ""  ## "" until started
var guesses: Array[String] = []
var started := 0  ## unix time the puzzle was dealt; 0 unknown
var origin := {}  ## {"seed", "n"} it was dealt from; {} unknown
var history: Array = []  ## finished and given-up puzzles, newest last (History)
var _logged := false  ## this puzzle is in history

## Empty game if the save is invalid.
static func restore() -> Wordle:
	var w := Wordle.new()
	w._load()
	return w

## HIT/NEAR/MISS per letter of `guess`; a repeated letter is marked no more often than the answer holds it.
static func marks(guess: String, answer: String) -> Array[int]:
	var out: Array[int] = []
	var spare := {}  # unmatched answer letters
	for i in guess.length():
		out.append(MISS)
		if guess[i] == answer[i]:
			out[i] = HIT
		else:
			spare[answer[i]] = spare.get(answer[i], 0) + 1
	for i in guess.length():
		if out[i] == MISS and spare.get(guess[i], 0) > 0:
			out[i] = NEAR
			spare[guess[i]] -= 1
	return out

## A new puzzle of this app's deck.
func new_game(seed_value := -1, from := {}) -> void:
	_abandon()
	started = History.now()
	origin = from
	_logged = false
	tone = Edition.TONE
	var rng := SharedSeed.random(seed_value)
	var list := Words.wordle_answers(SharedSeed.pick(5, rng))
	var next := list[SharedSeed.pick(list.size(), rng)]
	while rng == null and list.size() > 1 and next == answer:
		next = list[SharedSeed.pick(list.size(), rng)]
	answer = next
	guesses = []
	changed.emit()
	save()

func clear() -> void:
	_abandon()
	started = 0
	origin = {}
	_logged = false
	answer = ""
	guesses = []
	changed.emit()
	save()

## Returns the refusal reason, "" if taken.
func guess(word: String) -> String:
	word = word.to_lower()
	if answer.is_empty() or finished():
		return "The game is over."
	if word.length() < LENGTH:
		return "Not enough letters."
	if not Words.valid(word):
		return "Not in the word list."
	guesses.append(word)
	if finished() and not _logged:
		_log("won" if won() else "lost")
	changed.emit()
	save()
	return ""

func won() -> bool:
	return not guesses.is_empty() and guesses.back() == answer

func lost() -> bool:
	return not won() and guesses.size() >= TRIES

func finished() -> bool:
	return won() or lost()

func in_progress() -> bool:
	return not answer.is_empty() and not finished()

## New game would lose progress.
func has_entries() -> bool:
	return not guesses.is_empty() and not finished()

func letter_marks() -> Dictionary:
	var out := {}
	for g in guesses:
		var m := marks(g, answer)
		for i in g.length():
			out[g[i]] = maxi(out.get(g[i], MISS), m[i])
	return out

func save() -> void:
	if save_path.is_empty():
		return
	var file := FileAccess.open(save_path + ".tmp", FileAccess.WRITE)
	if file:  # write temp, rename: a kill cannot truncate the save
		file.store_string(JSON.stringify({"tone": tone, "answer": answer, "guesses": Array(guesses), "started": started, "origin": origin, "history": history}))
		file.close()
		DirAccess.rename_absolute(save_path + ".tmp", save_path)

## A puzzle dropped with guesses in it is kept as given up.
func _abandon() -> void:
	if has_entries():
		_log(History.GAVE_UP)

func _log(state: String) -> void:
	_logged = true
	var e := History.stamp(state, started, origin)
	e["tone"] = tone
	e["answer"] = answer
	e["guesses"] = guesses.duplicate()
	History.add(history, e)

## The history the history screen shows: never the puzzle being played.
func shown_history() -> Array:
	if not in_progress():
		return history
	return History.others(history, func(e: Dictionary) -> bool: return e["answer"] == answer)

static func _entry_ok(e: Dictionary) -> bool:
	return History.stamp_ok(e, ["won", "lost", History.GAVE_UP]) and e.get("tone") in Words.DECKS and History.is_words([e.get("answer")], LENGTH) and History.is_words(e.get("guesses"), LENGTH) and e["guesses"].size() <= TRIES

func _load() -> bool:
	if save_path.is_empty() or not FileAccess.file_exists(save_path):
		return false
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(save_path)) != OK:
		return false
	var d: Variant = json.data
	if d is Dictionary:
		history = History.clean(d.get("history"), _entry_ok)
	if not d is Dictionary or not d.get("tone") is String or not d["tone"] in Words.TONES or not d.get("answer") is String or d["answer"].length() != LENGTH or not d.get("guesses") is Array or d["guesses"].size() > TRIES:
		return false
	for g: Variant in d["guesses"]:
		if not g is String or g.length() != LENGTH:
			return false
	tone = d["tone"]
	answer = d["answer"]
	guesses.assign(d["guesses"])
	started = History.clean_time(d.get("started"))
	origin = History.clean_origin(d.get("origin"))
	_logged = finished()
	return true
