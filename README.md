# GameMind

Single-player puzzle games in Godot 4.6 (the multiplayer games are in QuipMind and BoardMind). Today: Sudoku, Word Guess (a five-letter word in six tries), 2048 and Tiny Crossword, on Wacom pen displays, iPhone (touch), Mac (mouse and keyboard) and the web. GameMind keeps the bundle ID `com.seancheren.sudokumind` and the `SudokuMind` save folder from PuzzleMind. Existing games carry over.

The interface uses Source Sans 3 Regular for body text, Medium for headings and Semibold for emphasis. Both themes use softly shaded violet controls, brighter primary actions and rounded edges.

**Editions.** GameMind has one deck, Tame (family-friendly words), and no deck switch. The same games and code can ship as another app, an *edition*, with its own deck, names and icon, from an *edition overlay*: a separate folder, outside this repo, holding `edition.json` and the edition's files. VileMind is a private edition built this way. `core/edition.gd` (`Edition`: `NAME`, `TONE`, `FEED`, `Lists`, `word_guess_pool()`) says which app a build is, and every word game reads its deck from it; the checkout is GameMind. `py -I tools/stage.py <new folder>` (`python3 -I` on the Mac) copies an isolated GameMind project; `py -I tools/stage.py <overlay> <new folder>` (or `--edition <overlay> <new folder>`) copies one for the overlay's edition. The overlay's `edition.json` gives its `name`, site `slug`, `bundle_id` and `user_dir`, which the stage writes into `project.godot` and `export_presets.cfg` (config/name, export and product names, bundle ID, user data folder; the update feed follows config/name). It also lists files to `copy` in (replacing `core/edition.gd`, the icons, its lists and grids), files to `append` to staged ones (words for `data/words.txt`, clues for `data/mini.txt`) and files to `remove`. `--info` prints the name, slug and bundle ID for the lanes. The checkout-only tools (`tools/words.py`, `tools/mini.py`, `tools/stage.py`, `tests/test_editions.py`) stay out of every stage. A game saved by an older version on another deck is not restored (its history is kept), and a deck choice left in `user://start.cfg` is ignored.

The two word magnets (G, white, and M, violet) on the plum tray live in `icon.svg`, the same style as QuipMind. Regenerate all platform sizes with `godot --headless --path . -s tools/icons.gd`; `... -s tools/icons.gd -- <overlay>` does the same for an overlay's `icon.svg` into its `export/icons/`. The iOS 1024 icon is written as opaque RGB with no alpha channel, because App Store Connect rejects any alpha (ITMS-90717).

## Licence

GameMind is © 2026 Sean Cheren, licensed under the GNU Affero General Public License v3.0 or later (`LICENSE`). Every build shows that notice and the full licence first under ⓘ → Attribution and in `COPYRIGHT.txt`, with a link to this source. Sean is the only copyright holder, which lets him also publish the app under the App Store's and Google Play's terms; outside contributions are not accepted without a contributor licence agreement assigning or licensing those rights to him. An edition (an overlay) states its own notice and licence in its `core/edition.gd`.

## Platforms

| Platform | Where | Built by |
|---|---|---|
| Web | https://seancheren.com/gamemind/ | `tools/dtp.sh` |
| Mac, Apple silicon and Intel | `/gamemind/downloads/GameMind-<version>-macOS-arm64.zip` and `-macOS-x86_64.zip` (each cut from one universal app, notarized and stapled); the universal app is installed in `/Applications` | `tools/dtp.sh` |
| Windows (x86_64) | `/gamemind/downloads/GameMind-<version>-windows-x64-setup.exe` (per-user installer, no admin, unsigned) and `-windows-x64.zip` (one exe, kept for compatibility) | `tools/dtp.sh` |
| Linux, x86_64 and arm64 | `/gamemind/downloads/GameMind-<version>-linux-x86_64.tar.gz` and `-linux-arm64.tar.gz`: a `GameMind/` folder with the binary (pck embedded), `GameMind.desktop`, `GameMind.png`, `README.txt` (run `./GameMind`) and `COPYRIGHT.txt`; packaged and checked by `tools/linux.sh` | `tools/dtp.sh` |
| iPhone | installed on the paired phone | `tools/ios.sh`, run last by `tools/dtp.sh` |

An edition has the same rows under its own slug and file names: `tools/dtp.sh --edition <overlay>` builds them and `tools/ios.sh --edition <overlay>` the iPhone app.

The downloads are listed on seancheren.com/installers/ from `/gamemind/downloads/release.json`, which also lists `SHA256SUMS.txt` and its signature `SHA256SUMS.txt.sig`.

## Play

The picker and games use purple light and dark themes that follow the system appearance. Word Guess marks guesses in violet and lilac, each with a shape, and Sudoku shows conflicts in red.

**Text:** every string comes from one type scale in `ui/style.gd` (`Style.TYPE`: small, body, label, heading, display), sized from the window (a 24th of its width or a 40th of its height, at least 15 points), so all screens agree and text grows from phone to TV. Text that does not fit wraps (clues: two lines), shrinks no smaller than the small size, then ends in `…`. Letters and digits on game pieces (tiles, cells, keys) are sized to fill their piece. A two-word game title wraps in a narrow top bar when it would otherwise be cut.

**Screen size:** every screen lays itself out from its window (minus a phone's safe area), so boards and pieces grow from phone to TV. Tall windows stack board and keys; wide ones (at least 1.2 times as wide as tall) put them side by side: Word Guess and Tiny Crossword put the keyboard right of the grid (only when its keys come out at least 9 in 10 of the stacked keys' size or 48 points, so windows just past square, up to about 1.45 wide, stay stacked; a keyboard beside the grid takes the width 48-point keys need when the window has it, and on a phone on its side the Word Guess tiles and the Mini clue give up room so the keys reach 44 points; where a Mini keyboard cannot, its grid shrinks until a square is about as wide as a key), 2048 puts Score and Best either side of the board (both left of it in a near-square window), and Sudoku (unless clearly portrait) puts the keypad right of the board, giving it the spare width (up to 7 cells wide). A stacked keyboard may be up to 1.2 window heights wide; stacked Word Guess keys take 9% of the height, up to 10% where that keeps them at 44 points. A near-square window puts the Mini clue right of the grid, both above the keys. A tall phone gives Sudoku's spare height to a 3 × 3 keypad. Sudoku's Undo, Erase and Notes shrink to fit their keys rather than being cut. Stacked Tiny Crossword keeps the clue's room first, so the clue and its arrows never cover the grid or the keys. The game picker goes to two columns when that keeps its rows at least 75% as tall, so landscape and mid-size desktop windows use the width; the Seed button stays at least 44 points tall, a short window closing the gaps between rows first. The level screen keeps its title under the bar, closing the gaps between its buttons in a short window. Buttons, the quit window's included, stay at least 2.2 label sizes (about 44 points) tall. In a short window the Seed screen widens its column, sets the help as a caption, packs the rows and lets a message take the help's place, so it fits without scrolling down to the smallest window (320x400 points). `tests/test.gd` checks fill, fit, overlap and touch size at 390x844, 390x763 and 750x369 (an iPhone inside its safe area), 844x390, 852x393, 667x375, 768x1024, 960x800, 1100x800, 1024x600, 1280x800, 1920x1080, 2560x1080, 2560x1440, and the smallest window as 640x800 pixels on Retina, 320x400 and 640x800 at 1x (`Style.force_scale` sets the display scale in tests), and taps still land after ten mid-game resizes.

**Game picker:** the app always opens on it; a game in progress says `Continue` and is kept. Its `Quit` (right end of its button) opens a window, `Quit <game>?` with `Keep playing` (Enter, Escape) and `Quit`, which drops that game; 2048 keeps its best score. The title is the app's name (`Edition.NAME`). There is no deck choice, and a game's top bar shows no deck. Tap a game or press 1-4; `‹ Games` (top left; Escape on every game screen, the level screen and the Seed screen) returns to the picker.

**Info and attribution** — Tap ⓘ at the bottom right of the GameMind picker. Support and Privacy open the corresponding pages on seancheren.com in your browser. Choose Attribution to read the notices. Up/Down and Enter also work. Back or Escape returns to Info and then to Games. The notices show the app's own notice and licence first (`Edition.NOTICE`, `Edition.LICENSE_FILE`), then Godot's licence and third-party notices and the fonts' licences (`Notices.text()`, the same text as `COPYRIGHT.txt`; the licence files `fonts/*.txt` are in every export). The reader scrolls by touch, wheel, Up/Down, PageUp/PageDown, Home/End. In a window so short that the rows reach the corner the button is cut back to the space left.

**Seed:** one seed, exactly six digits (000000-999999, leading zeros kept) shown as `123 456`, decides the puzzles of every game. It always exists: the first run makes one and it is kept in `user://shared-sequence.cfg` (a missing or damaged file, or any saved seed that is not exactly six digits, gets a fresh seed). The picker's top button shows it and opens the Seed screen: the seed, `New seed`, `Copy`, a field to enter or paste a seed (`Paste`, `Use seed` or Enter) and `‹ Games`. The field asks phones for the number pad (the web build too) and you type the six digits; spaces and hyphens are ignored. Only six-digit seeds exist: a seed saved by an older version (letters such as `K7M-4QX`, or `G2-` and hex) (also an all-digit one saved as `123-456`) is replaced by a fresh six-digit seed on the next launch, its puzzle counts cleared. The field takes digits, spaces and hyphens only: typing or pasting anything else empties it and says older seeds with letters no longer work, so what is left of an old code is never read as another seed. An entry that is not a seed says so. A new or entered seed restarts every game at its first puzzle (2048 keeps its best score); while a game is under way the first press only asks, and a second press does it. Each game counts the puzzles it has dealt; puzzle number n of a game is `SharedSeed.sequence(seed, game, n)`. Two players with the same seed, the same level or deck and the same number get the same puzzle in every game; progress stays on each device. For 2048 the same moves give the same tiles. Use the same GameMind version on both devices.

**Next puzzle:** a solved puzzle stays on screen for 2.5 s, then the next one of that game is dealt: Sudoku solved, Word Guess won, Tiny Crossword solved. Word Guess lost and 2048 with no move left wait, so the answer and the board stay readable. In all of them the top-right button reads `Next ›` instead of `New` once the puzzle is over and deals the next puzzle at once (no `Sure?`). 2048 has no pause: reaching 2048 says so, play goes on, and `Next ›` is offered. A game opened on a finished puzzle deals the next one. The counter only moves when a puzzle is dealt, so quitting and relaunching resumes the unsolved puzzle rather than skipping it; `New`, a level choice and Quit drop the current puzzle and the next one comes from the counter. Sudoku keeps the level, and the word games use the app's deck.

**Solved puzzles (history):** every game screen has a `History` button at the right end of its top bar, just left of `New` (a clock in a narrow bar; in Sudoku at the far right, after the level), and `[` opens the same screen from the keyboard. It shows the puzzles of that game you finished or dropped, newest first, read-only: Sudoku the board (given-up: your digits plus the answer dimmed, a wrong digit red), Word Guess the rows and the answer, 2048 the final board and score, Tiny Crossword the grid and every clue with its answer. A line says how it ended (`Solved`, `Solved in 3`, `Reached 2048`, `No moves left`, `Not solved` for a lost Word Guess, `Gave up`, `Ended early` for 2048), when, the level (or the deck, only for an entry of the other deck kept from before the apps split), the seed and puzzle number, the score and the time (wall clock from the deal to the end; left out past a day or when unknown). `‹ Previous` steps to an older puzzle and `Next ›` to a newer one (Left/Right or `[`/`]` do the same, Home/End jump to the newest/oldest); `‹ Current puzzle` (also Escape) returns to the puzzle in play. It never shows the puzzle in progress: only finished entries are kept, and an entry for the puzzle being played (the same seed entered again, or a crossword grid that comes round) stays hidden until that puzzle ends (`shown_history()`), so a given-up entry never gives away the answer of the replay. Dropping a puzzle that has entries (New, another level, Quit, a new seed) saves it as given up with its answer; an untouched one is not kept. Each game keeps its last 100 (`History.CAP`) in its own save under `history`, additive: an older save loads with an empty history (`No solved puzzles yet`), a damaged entry is dropped. Tiny Crossword keeps its history (older entries may be of the other deck) in `[history]` of `user://mini.cfg`, which a new seed leaves alone.

**Decks:** one per app (`Edition.TONE`). GameMind's deck is Tame: its answers are clean, and its dictionary (`data/words.txt`) leaves out swearing and adult or violent words. No deck accepts a slur: the dictionary's offensive-flagged words are dropped. An edition may weight its answers by the seed's roll (`Edition.word_guess_pool(roll)`) and add words to its dictionary.

**Word Guess:** type or tap letters, Enter guesses (it must be a word of the deck's list), Backspace deletes. The bottom row has Enter on the left and Backspace on the right. Tiles turn strong violet with a short bar along the foot (right letter, right place), pale lilac with a dot in the top right corner (right letter, elsewhere in the word) or grey (not in the word), so the marks read without colour; the keyboard keys carry the same marks and the history board draws them too; the keyboard keys show the best mark per letter. Tile and key letters are bold capitals sized to fill their tile or key (cap height about 68% of a tile, 56% of a key), the grid and keyboard use as much of the screen as fits, and its messages are drawn 1.3 times body size. Six tries. `New` abandons the game (press twice while guesses stand). Saved in `user://word_guess.json`; a save left in `user://wordguess.json` by an older version moves there on the first start, and seed counters saved under the old game id `wordle` are read once and written back as `word_guess` (a seed still deals the same words).

**Tiny Crossword** has ten crossing clues in a 5×5 grid. Grids come in several shapes with a few black squares (symmetric under a half turn), mostly 4- and 5-letter answers; every letter is in one across and one down entry, numbered as in print. Clues lean on wordplay, misdirection (a `?` marks a pun), trivia and fill-in-the-blanks rather than plain definitions. Tap the current cell or press Space to switch between Across and Down. The arrows beside the clue step through entries. Enter advances and Backspace erases. Check marks incorrect letters. Solved, `Next ›` brings up the next crossword. It does not follow the calendar: the grid is puzzle number n of the seed (one of 730 per deck, `sequence(seed, "mini", n)` modulo 730), so two devices on the same seed agree whatever the date. The number counts finished crosswords, not days. The letters are kept in `user://mini.cfg` under the deck's name, with the puzzle they belong to; letters an older version kept for the other deck are never shown. Quit clears the letters.

**2048:** a 4x4 grid with purple tiles. A bright rim marks 2048 and higher. Swipe, or use the arrow keys or WASD, to slide every tile; two equal tiles that meet merge into one of twice the value and add it to the score (once per tile per move). A 2 (one time in ten a 4) appears after every move that moved something. Reaching 2048 says so and the game goes on; with no move left it says `No moves left.` The best score is kept across games. No deck. `New` starts the next puzzle (press twice while a game is under way and 2048 is not reached). Saved in `user://2048.json`.

**Sudoku**

| Device | Select a cell | Enter a digit | Erase | Other |
|---|---|---|---|---|
| Touch | tap | tap a key | Erase key | tap a level on the level screen (`‹ Levels`) |
| Pen | tap | tap a key | pen eraser end on a cell (Mac app only; browsers do not report it), lower button (set to Right Click in the Wacom driver) on a cell, or Erase key | hovering shows a ring on the cell |
| Mouse | click | click a key | right-click a cell | hover ring |
| Keyboard | arrows (start from the centre) | 1-9 | 0, Backspace, Delete | N notes, Z undo (also Cmd/Ctrl+Z), Escape clears selection and lock |

Two entry orders; only one is active at a time.

- **Cell first:** press a cell to select it (press it again to deselect), then press a digit key. The digit goes into the selected cell.
- **Digit first:** with no cell selected, press a digit key to lock it (press it again to unlock), then press cells. Each press puts the locked digit in that cell.

**Notes** switches digit entry between a real digit and a pencil mark. A placed digit removes that mark from its peers. A digit placed nine times is dimmed on the keypad. Entries that clash with a peer are drawn red. **Undo** steps back through every change of this puzzle (the undo history is not saved).

**Levels:** Sudoku from the picker opens the play screen when a puzzle is started and not solved, else the level screen. `‹ Levels` in the play screen's top-left corner shows the level screen: a `Continue <Level>` button (only while the current puzzle is started and not solved) above one button per level. Tap a level, or press its number (1-4), to start a new puzzle; if the current puzzle has any entries, the screen first asks `Abandon this <Level> game?` with `Keep playing` (also Enter or Escape) and `New <Level> game`; tap Continue, or press Enter, to return to the current one. The level name (or `Solved`) is on the right of the play screen's top bar, just left of `History`. The game is saved on every change and when the app loses focus.

| Level | Givens (target) |
|---|---|
| Easy | 40 |
| Medium | 34 |
| Hard | 29 |
| Expert | 24 |

Difficulty is the number of givens, nothing more. Every puzzle has exactly one solution and is point-symmetric. A puzzle lands on the target, or a clue or two above it when nothing more can be removed. Expert is the exception: 24 is the floor, and most Expert puzzles end at 26.

## Map

```
project.godot        project settings
main.tscn            the one scene: App > HomeScreen, LevelScreen, PlayScreen > TopBar, Board, Keypad; WordGuessScreen, TilesScreen, MiniScreen, SeedScreen, HistoryScreen, LicencesScreen
icon.svg             source mark for tools/icons.gd and export/icons/ (GameMind)
palette/palette.json light and dark colours shared by all screens
export/              files read at export time, never packed: ios-launch.png (1x1 transparent, so only the launch background colour shows), icons/ (from tools/icons.gd)
export_presets.cfg   Web, macOS and iOS export targets
core/                rules and state; knows nothing of ui/
  edition.gd         Edition: this app's name, deck (TONE), update feed and answer lists (GameMind: tame)
  puzzle.gd          Puzzle: generate, solve, count solutions, peers, conflicts, LEVELS (pure static functions)
  game.gd            Game: one session: givens, grid, notes, undo, save/load
  words.gd           Words: the dictionary (data/words.txt) and this app's answer lists (Edition)
  word_guess.gd      WordGuess: one Word Guess game: marks, guesses, save/load
  mini.gd            Tiny Crossword: crossword of this app's deck picked by the seed, entry selection and progress
  shared_seed.gd     SharedSeed: seed text, `sequence(seed, game, n)` and the seeded random helpers (pure static)
  seed_state.gd      SeedState: the one seed and each game's puzzle counter, saved in user://shared-sequence.cfg
  tiles.gd           Tiles: one 2048 game: slide and merge, score, best, save/load
  notices.gd         Notices: `text()`, the app's own notice and licence (Edition), the engine's, its components' and the fonts' licence notices (no nodes; the attribution reader and COPYRIGHT.txt)
  history.gd         History: the capped list of finished puzzles every model keeps, entry checks, time and date text (pure static)
  lists/             tame.gd: Word Guess answers (an edition brings its own)
LICENSE              AGPL-3.0 full text (GameMind's licence; shipped in every export)
fonts/               Source Sans 3 body.ttf, title.ttf, strong.ttf and OFL.txt
data/                words.txt (every accepted word), LICENSE-words.txt (dictionary licence)
  mini.txt           Clue bank: 3-5 letter answers and clues (an edition may append clues; ! marks an edition's flagged clue)
  mini_*.txt         Generated grids, 730 per deck (tools/mini.py)
ui/                  everything drawn or touched
  style.gd           Style: theme, typography, panels, Word Guess shape marks
  art.gd             Picker illustrations and honeycomb geometry
  app.gd             App: owns the games, background, safe area, which screen is shown, saving, boot settings (user://start.cfg)
  home_screen/
    home_screen.gd   HomeScreen: the app's name, Seed button, one button per game and the small ⓘ (Info)
  level_screen/
    level_screen.gd  LevelScreen: Continue and one button per level
  licences_screen/
    licences_screen.gd LicencesScreen: Info links and, on request, Notices.text() in a scrolling list (touch drag, wheel, Up/Down, PageUp/PageDown, Home/End), built when first shown
  seed_screen/
    seed_screen.gd   SeedScreen: the seed, New seed, Copy, enter or paste a seed
  game_screen/
    game_screen.gd   Shared top bar, hit list, keys, two-step New
    keyboard_screen.gd Shared letter keyboard and drawn Backspace key
  mini_screen/
    mini_screen.gd   Crossword grid and clue navigation
  word_guess_screen/
    word_guess_screen.gd WordGuessScreen: tiles and keyboard
  tiles_screen/
    tiles_screen.gd  TilesScreen: score boxes, board, swipe and arrow keys
  history_screen/
    history_screen.gd HistoryScreen: the one screen of solved puzzles for every game (bar, Previous/Next, details, keys)
    history_boards.gd Read-only pictures of a finished puzzle per game (static)
  play_screen/
    play_screen.gd   PlayScreen: selection, lock, notes mode, layout, keyboard, routing into Game
    top_bar.gd       view: Levels button, level name / Solved
    board.gd         view: the 9x9 grid, cell pointer input, hover
    keypad.gd        view: digit keys and Undo / Erase / Notes
core/update_check.gd Update logic: versions, feed, sums, signature and hash checks (no nodes, no network)
ui/updater.gd        Updater: checks the feed, shows the Install / Later bar, downloads, verifies, installs (desktop only)
data/update-key.pub.pem  public key the updater verifies with (committed; the private key is never in a repo)
tests/update.gd      updater checks: feed, asset per platform and arch, signatures, loopback downloads, the Linux swap script
tests/lane.sh        lane checks: Linux packaging and verification, presets, what tools/dtp.sh builds and signs
tests/test.gd        headless checks, including damaged saves and settings (the app opens on the picker and Escape leaves every game); runs in any stage too
tests/test_editions.py  stage checks: GameMind stages as it is, an overlay brings its files, additions, removals and names; the checkout holds GameMind's deck only; opaque RGB iOS icon
tools/mini.py        Rebuild data/mini_tame.txt from data/mini.txt (an edition's flagged clues and grids: --flagged FILE --flagged-out FILE)
tools/notices.gd     writes Notices.text(): the engine's licence notices and the fonts' (fonts/OFL.txt)
tools/words.py       builds data/words.txt from a Hunspell en_US dictionary (words left out: --blocklist FILE, an overlay's; --extra-out FILE) and checks the answer lists
tools/windows/installer.nsi  NSIS script for the per-user Windows setup (same file in every Mind app)
tools/linux.sh       packages and verifies the Linux tar.gz downloads
tools/icons.gd       every platform icon from icon.svg (or an overlay's: -- <overlay>)
tools/stage.py       copies an isolated project: GameMind, or an edition from an overlay
tools/dtp.sh         release lane: tools/dtp.sh [--edition <overlay>]
tools/ios.sh         iPhone lane: export, themed launch screen, build, install: tools/ios.sh [--edition <overlay>]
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

## Run and test

```
G=/Applications/Godot.app/Contents/MacOS/Godot
$G --path .                                   # play (opens a window)
$G --headless --path . --import               # after adding scripts or assets
$G --headless --path . -s tests/test.gd       # tests; exit code 0 if all pass
$G --headless --path . -s tests/update.gd     # updater tests (loopback server, throwaway keys); exit code 0 if all pass
python3 -I tests/test_editions.py             # stage checks (stages in a temp folder, deleted after)
python3 -I tools/stage.py /tmp/s/GameMind && $G --headless --path /tmp/s/GameMind --import && $G --headless --path /tmp/s/GameMind -s tests/test.gd   # a stage runs the same tests
$G --headless --path . -s tools/notices.gd -- COPYRIGHT.txt   # engine licence notices, at release
```

## Install and updates

**Windows.** Run `GameMind-<version>-windows-x64-setup.exe`. It installs for the current user only (no admin) to `%LOCALAPPDATA%\Programs\GameMind`, adds a Start menu shortcut (in a shared `GameMind` folder with the other games, `Start > GameMind > GameMind`) and an entry in Settings > Apps, and upgrades in place over an older bare `GameMind.exe` in that folder. Uninstalling removes the program and the shortcut (and the `GameMind` Start folder once it is empty), never saves or settings (they live in the user data folder). `/S` installs silently, `/D=<folder>` picks the folder, `/UPDATE` starts the app again afterwards. A running copy is asked to close first. The setup is not code-signed, so SmartScreen may ask once.

**Mac.** The zip holds the notarized app; drag it to `/Applications`.

**Updates (Windows, Mac and Linux; never the web build or iOS).** At launch and every 6 hours the app reads `https://seancheren.com/gamemind/release.json`. A newer version shows a small bar at the bottom, "Update to X.Y.Z", with Install and Later (Later hides it until the next launch); play is never blocked. Install downloads `SHA256SUMS.txt` and `SHA256SUMS.txt.sig`, checks the signature with the public key built into the app, downloads the setup (Windows), the zip for this Mac's architecture or the tar.gz for this Linux's, and checks its SHA-256 against the signed list. Any failure shows a short message and runs nothing. Windows then runs the setup with `/S /UPDATE` and quits; on the Mac the app unzips, checks `codesign --verify --deep --strict` and that the Team ID equals the running app's, and a detached script swaps the `.app` after the app exits (old aside, new in, old deleted; old back if anything fails) and reopens it. On Linux the app untars and a detached script copies the folder's files (`UpdateCheck.linux_plan`: binary, .desktop, icon, README, notices) in beside the old ones after the app exits, swaps them (old back if anything fails) and starts it again. Downloads sit in the user cache folder and are deleted for good afterwards. `MIND_UPDATE_FEED` points the check at another feed (tests; plain http only on 127.0.0.1). Without `data/update-key.pub.pem` in the build no update is ever offered.

**The key.** The lane signs `SHA256SUMS.txt` with the original RSA-3072 updater key in `~/.mindgames/update-key.pem` or `$MIND_UPDATE_KEY`. When moving release machines, restore the existing private key outside all repositories. The lane checks it against `data/update-key.pub.pem`. Changing that public key breaks updates for installed copies.

## Release

Run `tools/dtp.sh --check-signing` on any branch to check the Keychain, read notarization history and compare the updater key before building. This performs no signing, upload or deployment. Add `--edition <overlay>` for an edition. Private editions only require the Mac identity.

`tools/signing.sh` selects one valid Developer ID Application certificate. Pin its fingerprint or full name with `MIND_SIGN_IDENTITY` (then `CODESIGN_IDENTITY`, then `MAC_SIGN_IDENTITY` in priority order). Selection must be unique and match `APPLE_TEAM_ID` when set. Both Mac downloads and the local universal build use the same fingerprint. The iOS build inherits the team and uses Apple Development. Set `MIND_BUILD_AREA` to the mounted APFS build volume for Xcode if it differs from the default.

Both downloads use the same notarytool Keychain profile (`MIND_NOTARY_PROFILE`, then `NOTARY_PROFILE`, default `DisplayMind`). The lane validates each stapled ticket and checks the signature before packaging. `tests/signing.sh` exercises selection and preflight with local fixtures.

`tools/dtp.sh [--edition <overlay>]` (GameMind without one), from a clean `main` (and a clean overlay). Bump `config/version` in `project.godot` first (every release is a minor: `x.y.0`); the tag is that version. The lane stages the app with `tools/stage.py` in a temp folder and does every step below from the stage, which it deletes at the end; a stage with `tests/edition.gd` (an edition's own checks) runs that too. Only the GameMind run tags and pushes. An edition ships the same version from the same `main` to its own slug and `/Applications/<Name>.app`. A private edition (`"private": true` in its `edition.json`, which also removes `data/update-key.pub.pem` so the updater never fetches anything) publishes nothing: no web build, downloads, feed or installers row; it installs `/Applications/<Name>.app` and the iPhone app and tags its overlay repo with the version.

1. Runs the tests.
2. Exports the `Web` and `macOS` presets from `export_presets.cfg` into `build/` (ignored by git and, through `.gdignore`, by Godot).
3. Writes Godot's and the fonts' licence notices to `COPYRIGHT.txt` and ships them with both builds.
4. Signs the universal (Apple Silicon and Intel) Mac app with the Developer ID certificate. It is not notarized: it is installed on this Mac, not distributed.
5. Publishes the web build to https://seancheren.com/gamemind/ (an edition: its slug): uploads beside the live folder, checks it on the host, swaps, keeps one previous copy, then checks that the site serves the bytes just built.
6. Installs the Mac app in `/Applications`, tags, and pushes `main` with the tag.

The lane also builds the Windows setup with `makensis` and signs `SHA256SUMS.txt` (see Install and updates).

The web build is a single-threaded PWA, so it needs no special headers and can be added to an iPhone Home Screen. Its loading page is theme-coloured and shows a thin progress bar only after 1.5 s.

For the iPhone, `tools/ios.sh [--edition <overlay>] [build dir]` stages the app, exports the `iOS` preset (an Xcode project), checks that its Info.plist sets `ITSAppUsesNonExemptEncryption` to false (Godot 4.6's iOS template already does, so uploads skip the export-compliance question; the preset does not add it a second time), patches the launch screen to a `LaunchBackground` colour set (#0f1115 dark, #f6f5f2 light), builds it with the Apple Development identity and installs it on every paired device that already has the app. The default build dir is in the ClaudeDev build image (`~/Library/Developer/ClaudeDev/<App>/ios`, an APFS image from Big Music's `CLAUDIO` folder); the script refuses to run when it is not attached. `--patch-only` stops after the export and the patch.

Exports need Godot's export templates for the editor's exact version (Web, macOS, iOS) in `~/Library/Application Support/Godot/export_templates/`.
