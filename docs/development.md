[GameMind](../README.md) · [How to play](play.md) · [Install and update](distribution.md)

# Build and test

Open [project.godot](../project.godot) in Godot 4.8 and press **F5** to play. To build a standalone copy, install the matching Godot export templates and select **Project → Export**. The commands below run from the repository root on macOS.

## Run and test

```
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --path .                                   # play (opens a window)
$G --headless --path . --import               # after adding scripts or assets
$G --headless --path . -s tests/test.gd       # tests; exit code 0 if all pass
$G --headless --path . -s tests/update.gd     # updater tests (loopback server, throwaway keys); exit code 0 if all pass
tools/round-check.sh                          # rounded corners: lint, then every screen drawn unseen and measured (--full for four screen scales)
python3 -I tests/test_editions.py             # stage checks (stages in a temp folder, deleted after)
python3 -I tools/stage.py /tmp/s/GameMind && $G --headless --path /tmp/s/GameMind --import && $G --headless --path /tmp/s/GameMind -s tests/test.gd   # a stage runs the same tests
$G --headless --path . -s tools/notices.gd -- COPYRIGHT.txt   # engine licence notices, at release
```

## Project overview

Single-player puzzle games in Godot 4.8 (the multiplayer games are in QuipMind and BoardMind). Today: Sudoku, Word Guess (a five-letter word in six tries), 2048 and Tiny Crossword, on Wacom pen displays, iPhone (touch), Mac (mouse and keyboard) and the web. GameMind keeps the bundle ID `com.seancheren.sudokumind` and the `SudokuMind` save folder from PuzzleMind. Existing games carry over.

The interface uses Source Sans 3 Regular for body text, Medium for headings and Semibold for emphasis. Both themes use softly shaded violet controls, brighter primary actions and rounded edges.

**Editions.** GameMind has one deck, Tame (family-friendly words), and no deck switch. The same games and code can ship as another app, an *edition*, with its own deck, names and icon, from an *edition overlay*: a separate folder, outside this repo, holding `edition.json` and the edition's files. VileMind is a private edition built this way. `core/edition.gd` (`Edition`: `NAME`, `TONE`, `FEED`, `Lists`, `word_guess_pool()`) says which app a build is, and every word game reads its deck from it; the checkout is GameMind. `py -I tools/stage.py <new folder>` (`python3 -I` on the Mac) copies an isolated GameMind project; `py -I tools/stage.py <overlay> <new folder>` (or `--edition <overlay> <new folder>`) copies one for the overlay's edition. The overlay's `edition.json` gives its `name`, site `slug`, `bundle_id` and `user_dir`, which the stage writes into `project.godot` and `export_presets.cfg` (config/name, export and product names, bundle ID, user data folder; the update feed follows config/name). It also lists files to `copy` in (replacing `core/edition.gd`, the icons, its lists and grids), files to `append` to staged ones (words for `data/words.txt`, clues for `data/mini.txt`) and files to `remove`. `--info` prints the name, slug and bundle ID for the lanes. The checkout-only tools (`tools/words.py`, `tools/mini.py`, `tools/stage.py`, `tests/test_editions.py`) stay out of every stage. A game saved by an older version on another deck is not restored (its history is kept), and a deck choice left in `user://start.cfg` is ignored.

The two word magnets (G, white, and M, violet) on the plum tray live in `icon.svg`, the same style as QuipMind. Regenerate all platform sizes with `godot --headless --path . -s tools/icons.gd`; `... -s tools/icons.gd -- <overlay>` does the same for an overlay's `icon.svg` into its `export/icons/`. The iOS 1024 icon is written as opaque RGB with no alpha channel, because App Store Connect rejects any alpha (ITMS-90717).

## Map

```
project.godot        project settings
main.tscn            the one scene: App > HomeScreen, LevelScreen, PlayScreen > TopBar, Board, Keypad; WordGuessScreen, TilesScreen, MiniScreen, SeedScreen, HistoryScreen, LicencesScreen
icon.svg             source mark for tools/icons.gd and export/icons/ (GameMind)
palette/palette.json light and dark colours shared by all screens
export/              files read at export time, never packed: ios-launch.png (1x1 transparent, so only the launch background colour shows), icons/ (from tools/icons.gd), ios/tap-share.swift (the iPhone half of tap to share, compiled in by tools/ios.sh)
export_presets.cfg   Web, macOS and iOS export targets
core/                rules and state; knows nothing of ui/
  edition.gd         Edition: this app's name, deck (TONE), update feed and answer lists (GameMind: tame)
  puzzle.gd          Puzzle: generate, solve, count solutions, peers, conflicts, LEVELS (pure static functions)
  game.gd            Game: one session: givens, grid, notes, undo, save/load
  words.gd           Words: the dictionary (data/words.txt) and this app's answer lists (Edition)
  word_guess.gd      WordGuess: one Word Guess game: the dealt answer, marks, guesses, save/load
  mini.gd            Tiny Crossword: crossword of this app's deck dealt from the seed, one clue per word per puzzle, entry selection and progress
  shared_seed.gd     SharedSeed: seed text, `sequence(seed, game, n)`, `deal` (a deck dealt without repeats) and the seeded random helpers (pure static)
  seed_state.gd      SeedState: the one seed and each game's puzzle counter, saved in user://shared-sequence.cfg
  tap_share.gd       TapShare: the seed passed between two iPhones held together, through two small files shared with export/ios/tap-share.swift
  tiles.gd           Tiles: one 2048 game: slide and merge, score, best, save/load
  notices.gd         Notices: `text()`, the app's own notice and licence (Edition), the engine's, its components' and the font and dictionary licence notices (no nodes; the attribution reader and COPYRIGHT.txt)
  history.gd         History: the capped list of finished puzzles every model keeps, entry checks, time and date text (pure static)
  lists/             tame.gd: Word Guess answers (an edition brings its own)
LICENSE              AGPL-3.0 full text (GameMind's licence; shipped in every export)
fonts/               Source Sans 3 body.ttf, title.ttf, strong.ttf and OFL.txt
data/                words.txt (every accepted word), LICENSE-words.txt (dictionary licence)
  mini.txt           Clue bank: `word clue | another clue` per 3-5 letter answer (an edition may append lines, which replace the word's; ! marks an edition's flagged clue)
  mini_*.txt         Generated grids, at least 730 per deck (tools/mini.py)
ui/                  everything drawn or touched
  style.gd           Style: theme, typography, panels, Word Guess shape marks; every rounded shape (box, panel, disc: outlines of at least RING, 2 pixels, on whole pixels)
  art.gd             Picker illustrations and honeycomb geometry
  app.gd             App: owns the games, background, safe area, which screen is shown, saving, boot settings (user://start.cfg)
  home_screen/
    home_screen.gd   HomeScreen: the app's name, Seed button, one button per game and the small ⓘ (Info)
  level_screen/
    level_screen.gd  LevelScreen: Continue and one button per level
  licences_screen/
    licences_screen.gd LicencesScreen: Info: Check for updates (Mac and Windows apps with an update key: `Updater.has_button()`), its links and, on request, Notices.text() in a scrolling list (touch drag, wheel, Up/Down, PageUp/PageDown, Home/End), built when first shown
  seed_screen/
    seed_screen.gd   SeedScreen: the seed, New seed, Copy, enter or paste a seed
  game_screen/
    game_screen.gd   Shared top bar, hit list, keys, two-step New
    keyboard_screen.gd Shared letter keyboard (letters fill their keys) and drawn Backspace key
  mini_screen/
    mini_screen.gd   Crossword grid and clue navigation
  word_guess_screen/
    word_guess_screen.gd WordGuessScreen: tiles and keyboard
  tiles_screen/
    tiles_screen.gd  TilesScreen: score boxes, touch and keyboard input
    tile_board.gd    Tile colors, numbers and geometry for play and history
  history_screen/
    history_screen.gd HistoryScreen: the one screen of solved puzzles for every game (bar, Previous/Next, details, keys)
    history_boards.gd Read-only pictures of a finished puzzle per game (static); mini_layout places the Tiny Crossword grid and its wrapped clue list
  play_screen/
    play_screen.gd   PlayScreen: selection, lock, notes mode, layout, keyboard, routing into Game
    top_bar.gd       view: Levels button, centred history icon, Solved status
    board.gd         view: the 9x9 grid, cell pointer input, hover
    keypad.gd        view: digit keys and Undo / Erase / Notes
core/update_check.gd Update logic: versions, feed, sums, signature and hash checks (no nodes, no network)
ui/updater.gd        Updater: checks the feed, shows the Install / Later bar, downloads, verifies, installs (desktop only)
data/update-key.pub.pem  public key the updater verifies with (committed; the private key is never in a repo)
tests/update.gd      updater checks: feed, asset per platform and arch, signatures, loopback downloads, the Linux swap script
tests/lane.sh        lane checks: Linux packaging and verification, presets, what tools/dtp.sh builds and signs
tests/round.gd       the scenes the rounded-corner check draws, dark and light: the picker and its quit window, the levels, each game in play, the seed screen, two histories, the licences
tools/round-check.sh the rounded-corner check: a lint of the drawing code (`--lint`, any system), then every scene of tests/round.gd drawn by the real renderer in a window nobody sees and measured (`--full`: 100%, 125%, 150% and 200% screens at two window sizes; tools/dtp.sh runs that). The measuring is AgentSuite's `tools/round-check`
tests/test.gd        headless checks, including damaged saves and settings (the app opens on the picker and Escape leaves every game) and the history's clue list (every grid, every clue of its words and 43-character clues, at six window sizes; the clues each puzzle shows at three near-square ones); runs in any stage too
tests/test_editions.py  stage checks: GameMind stages as it is, an overlay brings its files, additions, removals and names; the checkout holds GameMind's deck only, and no slurs in its dictionary; opaque RGB iOS icon
tools/mini.py        Rebuild data/mini_tame.txt from data/mini.txt (--count N grids, default 1095; an edition's flagged clues and grids: --flagged FILE --flagged-out FILE)
tools/notices.gd     writes Notices.text(): the engine's licence notices and the fonts' (fonts/OFL.txt)
tools/words.py       builds data/words.txt from a Hunspell en_US dictionary (words left out: --blocklist FILE, an overlay's; --extra-out FILE) and checks the answer lists
tools/windows/installer.nsi  NSIS script for the per-user Windows setup (same file in every Mind app)
tools/linux.sh       packages and verifies the Linux tar.gz downloads
tools/icons.gd       every platform icon from icon.svg (or an overlay's: -- <overlay>)
tools/stage.py       copies an isolated project: GameMind, or an edition from an overlay
tools/dtp.sh         release lane: tools/dtp.sh [--edition <overlay>]
tools/ios.sh         iPhone lane: export, themed launch screen, tap to share, build, install: tools/ios.sh [--edition <overlay>]
tools/appstore.sh    App Store lane: archive, Distribution .ipa, optional upload: tools/appstore.sh --version X.Y.Z [--edition <overlay>] [--plan | --check | --upload]
```

## How it fits together

`core/` knows nothing of `ui/`, and `puzzle.gd` knows nothing of `game.gd`. The folder tree mirrors the node tree. App shows one screen at a time and gives them all the same rectangle. Screens and views read their game (read-only), `Style` and `Puzzle`'s read-only queries and level table; they emit signals and never know each other. Only App (`new_game`) and PlayScreen (`place`, `note`, `erase`, `undo`) change the Game; only App (`new_game`) and WordGuessScreen (`guess`) the WordGuess; only App (`new_game`) and TilesScreen (`move`) the Tiles. Only App changes the SeedState and deals puzzles from it (`_deal`).

```
HomeScreen --game_chosen, tone_chosen--> App --show / new_game--> a screen / WordGuess
WordGuessScreen, TilesScreen --new_pressed--> App --new_game--> WordGuess / Tiles; --back_pressed--> App --show--> HomeScreen
LevelScreen --level_chosen--> App --new_game--> Game
LevelScreen --continue_pressed--> App --show--> PlayScreen
PlayScreen  --back_pressed--> App --show--> LevelScreen
TopBar/Board/Keypad --signal--> PlayScreen --> Game --changed--> App.refresh() --> both screens redraw
```

App creates the Game, the WordGuess and the Tiles (`restore()`, empty when there is no valid save), and hands each to its screens; it opens as the picker paragraph above says. Views reach their screen as `play`. PlayScreen interprets view signals with the selection, the locked digit and the notes mode and calls the Game; the Game changes, saves and emits `changed`. All play layout is computed in `PlayScreen._layout()` from one cell size.

Web page: `export_presets.cfg` (`html/head_include`) holds the page colours and a script that corrects the page size when Safari's bar grows with the phone's text while the game is open.

No flash at launch: `project.godot` sets `config/project_settings_override` to `user://start.cfg`, which Godot reads before it makes the window. App rewrites it on focus-out, pause and close and when the theme changes: the current `bg` colour (boot splash and clear colour) and, on desktop, the window size and position. Window size on macOS defaults to 900x1400 px (`window_*_override.macos` in `project.godot`; the saved size is written under the same tagged key) and is only corrected when the saved rect is on no screen. The web shell (`html/head_include` in `export_presets.cfg`) and the iPhone launch screen (`tools/ios.sh`) take the same two colours from the system theme.

## Extend

- **New level:** add an entry to `Puzzle.LEVELS` (`core/puzzle.gd`). `LevelScreen` (one more button, digit key up to 9) and the generator read it from there; the level name shows in the top bar.
- **New colour or theme:** add both variants of a role to `palette/palette.json` and read it with `Style.color(&"role")`.
- **New key:** append an id to `_IDS` in `ui/play_screen/keypad.gd` (and extend `key_rects()` if it is not one of the three action keys), then add its case to `PlayScreen._key_pressed()` in `ui/play_screen/play_screen.gd`. A keyboard shortcut is a case in `PlayScreen._unhandled_key_input()`.
- **New input method (for example handwriting on the board):** recognise it in `Board._gui_input()` (`ui/play_screen/board.gd`), emit a new signal such as `digit_drawn(index, digit)`, connect it in `PlayScreen._ready()` and have the handler call `PlayScreen._apply()`.
- **New game with a top bar:** a model in `core/` like `WordGuess` or `Tiles` that saves itself; a screen extending `ui/game_screen/game_screen.gd`; an entry in `HomeScreen.GAMES` and its case in `App._game_chosen()`. Give its model a `history` list (`_log` on finish and on drop, `_entry_ok`, save under `"history"`, `shown_history()` leaving out the puzzle in play), a picture in `HistoryBoards`, and an entry in `HistoryScreen.NAMES` and `App._ready()`'s history loop.
- **New word or answer:** a word GameMind accepts is a line in `data/words.txt` (rebuild it with `tools/words.py`); an answer is an entry in `core/lists/tame.gd` (`WORD_GUESS`), which `tools/words.py` and the tests check. An edition's words and answers live in its overlay.
- **New screen:** add a child Control to `main.tscn` under App, in `ui/<name>/<name>.gd`, with a `game` var. In `ui/app.gd`: set `game` and connect its signals in `_ready()`, give it the rectangle in `_layout()`, show/hide it in `_show()` and redraw it in `refresh()`.
- **New play view:** add a child Control under PlayScreen with its own script holding a `play` reference. In `ui/play_screen/play_screen.gd`: add it to the list in `_ready()` that hands out `play`, connect its signal there, give it a rectangle in `_layout()` and add it to the list in `refresh()`.
- **Rule variant:** jigsaw is the box index (third entry per cell) in `Puzzle._build()` plus the bold lines in `Board._draw()`; peers, conflicts, solver and generator follow from the unit table. Diagonals need a fourth unit per cell, so first generalise the stride of 3 in `_units`, `_toggle()`, `_fill()` and `_search()` and the 27 masks.

## Licence

GameMind is © 2026 Sean Cheren, licensed under the GNU Affero General Public License v3.0 or later (`LICENSE`). Every build shows that notice and the full licence first under ⓘ → Attribution and in `COPYRIGHT.txt`, with a link to this source. Attribution includes the [English dictionary notices](../data/LICENSE-words.txt) alongside the Godot and Source Sans 3 notices. Sean is the only copyright holder, which lets him also publish the app under the App Store's and Google Play's terms; outside contributions are not accepted without a contributor licence agreement assigning or licensing those rights to him. An edition (an overlay) states its own notice and licence in its `core/edition.gd`.
