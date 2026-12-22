## Seed text and the seeded random helpers (pure static). One seed (`123456`) feeds every game: puzzle n of a game is `sequence(seed, game, n)`.
class_name SharedSeed
extends RefCounted

const GAMES := ["sudoku", "word_guess", "tiles", "mini"]
const OLD_IDS := {"wordle": "word_guess"}  ## game ids before the rename; saved counters under them are read once

## The seed from what a player typed or pasted; "" if it is not a seed.
## A seed is exactly six digits (000000-999999, leading zeros kept); spaces and hyphens a player types are ignored.
static func normalize(text: String) -> String:
	var body := ""
	for c in text.strip_edges():
		if c == "-" or c == " ":
			continue
		if c not in "0123456789":
			return ""
		body += c
	return body if body.length() == 6 else ""

## A fresh random seed: six digits.
static func generate() -> String:
	return "%06d" % randi_range(0, 999999)

## How a seed is shown: `123 456`.
static func display(code: String) -> String:
	return code.substr(0, 3) + " " + code.substr(3) if code.length() == 6 else code

## The number inside a normalized seed.
static func number(code: String) -> int:
	return code.to_int()

static func random(value: int) -> RandomNumberGenerator:
	if value < 0:
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng

static func shuffle(items: Array, rng: RandomNumberGenerator) -> void:
	if rng == null:
		items.shuffle()
		return
	for i in range(items.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var item: Variant = items[i]
		items[i] = items[j]
		items[j] = item

static func pick(count: int, rng: RandomNumberGenerator) -> int:
	return randi_range(0, count - 1) if rng == null else rng.randi_range(0, count - 1)

## Entry `index` (0-based) of a deck of `size` entries dealt from this seed under `key`: the seed's own shuffle of
## the whole deck, lap after lap, so no entry comes twice before every entry has come once, and a new lap never
## opens with the entry the last lap closed on.
static func deal(seed_value: int, key: String, index: int, size: int) -> int:
	if size <= 0:
		return 0
	var lap := index / size
	var order := _lap(seed_value, key, lap, size)
	if lap > 0 and size > 2 and order[0] == _lap(seed_value, key, lap - 1, size)[-1]:  # a swap never moves a last entry
		var first: int = order[0]
		order[0] = order[1]
		order[1] = first
	return order[index % size]

static func _lap(seed_value: int, key: String, lap: int, size: int) -> Array:
	var order := range(size)
	shuffle(order, random(sequence(seed_value, key, lap)))
	return order

static func sequence(seed_value: int, game: String, index: int) -> int:
	# Word Guess keeps hashing under its old id so a seed deals the same words as before the rename.
	var key: String = OLD_IDS.find_key(game) if OLD_IDS.find_key(game) != null else game
	return ("%d:%s:%d" % [seed_value, key, index]).sha256_text().substr(0, 8).hex_to_int()
