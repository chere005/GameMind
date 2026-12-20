## Which app this build is. The checkout is GameMind: the tame deck. An edition overlay (a separate repo; see
## tools/stage.py) replaces this file in its stage. Every word game reads its deck from here; no screen chooses one.
class_name Edition

const NAME := "GameMind"
const TONE := "tame"
## This app's own copyright and licence, first in Notices.text(); LICENSE_FILE is its licence's full text ("" for none).
const NOTICE := "GameMind © 2026 Sean Cheren. Licensed under the GNU Affero General Public License v3.0 or later (AGPL-3.0-or-later); the full text follows.\nSource code: https://github.com/chere005/GameMind"
const LICENSE_FILE := "res://LICENSE"
## The update feed UpdateCheck derives from config/name (tests check that they agree).
const FEED := "https://seancheren.com/gamemind/downloads/release.json"
## Word Guess answers of TONE.
const Lists := preload("res://core/lists/tame.gd")

## Word Guess answers (space separated) for `roll` (0-4, from the seed; -1: all of them).
static func word_guess_pool(_roll: int) -> String:
	return Lists.WORD_GUESS
