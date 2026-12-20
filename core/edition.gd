## Which app this build is. The checkout is GameMind: the tame deck. An edition overlay (a separate repo; see
## tools/stage.py) replaces this file in its stage. Every word game reads its deck from here; no screen chooses one.
class_name Edition

const NAME := "GameMind"
const TONE := "tame"
## The update feed UpdateCheck derives from config/name (tests check that they agree).
const FEED := "https://seancheren.com/gamemind/downloads/release.json"
## Word Guess answers and Word Hive seed words of TONE.
const Lists := preload("res://core/lists/tame.gd")

## Word Guess answers (space separated) for `roll` (0-4, from the seed; -1: all of them).
static func wordle_pool(_roll: int) -> String:
	return Lists.WORDLE

## Word Hive seed words (space separated) for `roll`, as wordle_pool().
static func bee_pool(_roll: int) -> String:
	return Lists.BEE
