## The dictionary (data/words.txt) and this app's answer lists, read on first use. Static; knows nothing of the games
## or ui/. Each app has one deck, Edition.TONE: data/words.txt is every word it accepts (an edition's stage may add
## words to it), and Edition gives the Word Guess answers and Word Hive seed words.
class_name Words

## The deck this app plays: a saved game of another deck is not restored.
const TONES: Array[String] = [Edition.TONE]
## Every deck a history entry may name (history kept from before the apps split).
const DECKS: Array[String] = ["sick", "tame"]

static var _all := {}  # set
static var _words := []  # the same words, as a list

static func valid(word: String) -> bool:
	_load()
	return _all.has(word)

static func words() -> Array:
	_load()
	return _words

## Word Guess answers of this app's deck; `roll` (0-4, from the seed) may pick a part of them, -1 all.
static func wordle_answers(roll := -1) -> PackedStringArray:
	return _list(Edition.wordle_pool(roll))

## Word Hive seed words of this app's deck; `roll` as for wordle_answers().
static func bee_seeds(roll := -1) -> PackedStringArray:
	return _list(Edition.bee_pool(roll))

static func _list(text: String) -> PackedStringArray:
	return text.replace("\n", " ").split(" ", false)

static func _load() -> void:
	if not _all.is_empty():
		return
	for w in FileAccess.get_file_as_string("res://data/words.txt").split("\n", false):
		_all[w] = true
	_words = _all.keys()
