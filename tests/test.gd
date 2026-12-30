## Headless checks for the rules, the session and a smoke test of the UI driven through the engine.
## Run: Godot --headless --path . -s tests/test.gd   (exit code 0 only if every check passes)
## Never touches the real save or start.cfg (save_path/start_path emptied or sent to the cache folder).
extends SceneTree

const TileBoard := preload("res://ui/tiles_screen/tile_board.gd")
const HistoryBoards := preload("res://ui/history_screen/history_boards.gd")

const App := preload("res://ui/app.gd")

var _failed := 0
var _frames := 0
var _path := OS.get_cache_dir().path_join("gamemind-test.json")

func _initialize() -> void:
	SeedState.save_path = ""
	Game.save_path = ""
	WordGuess.save_path = ""
	Mini.save_path = ""
	Tiles.save_path = ""
	App.start_path = ""
	_seed_core()
	_deal_core()
	_mini_core()
	_palette()
	_puzzle()
	_game()
	_words()
	_word_guess()
	_migrations()
	_tiles_core()
	_history_core()
	_type_scale()
	_notices()
	for size in [Vector2i(393, 852), Vector2i(1920, 1080)]:
		await _ui(size)
		await _seed_ui(size)
		await _tap_ui(size)
		await _word_ui(size)
		await _mini_ui(size)
		await _tiles_ui(size)
		await _quit_ui(size)
		await _licences_ui(size)
		await _history_ui(size)
		await _damaged_ui(size)
	await _history_clues()
	# [pixels, display scale]: phones in points (both ways up, and inside the safe area), tablets, desktop windows
	# down to the smallest (320x400 points: 640x800 pixels on a Retina screen, 320x400 at 1x), TVs.
	var sizes := [[Vector2i(640, 1136), 2.0], [Vector2i(393, 852), 1.0], [Vector2i(390, 844), 1.0], [Vector2i(390, 763), 1.0], [Vector2i(430, 721), 1.0], [Vector2i(645, 1081), 3.0], [Vector2i(844, 390), 1.0], [Vector2i(750, 369), 1.0],
		[Vector2i(667, 375), 1.0], [Vector2i(852, 393), 1.0], [Vector2i(768, 1024), 1.0], [Vector2i(960, 800), 1.0],
		[Vector2i(1100, 800), 1.0], [Vector2i(1024, 600), 1.0], [Vector2i(1280, 800), 1.0], [Vector2i(1920, 1080), 1.0],
		[Vector2i(2560, 1080), 1.0], [Vector2i(2560, 1440), 1.0], [Vector2i(640, 800), 2.0], [Vector2i(320, 400), 1.0],
		[Vector2i(640, 800), 1.0]]
	for i in sizes.size():
		var spec: Array = sizes[i]
		TapShare.folder = OS.get_cache_dir() if i < 10 else ""  # phones: the Seed screen also says how to tap
		Style.force_scale = spec[1]
		await _fit_ui(spec[0])
		await _edges_ui(spec[0])
	Style.force_scale = 0.0
	TapShare.offer("")
	TapShare.folder = ""
	await _big_letters()
	_web_page()
	await _resize_ui()
	print("%d failed" % _failed)
	quit(1 if _failed else 0)

# Word Guess and Tiny Crossword letters use the room a phone has, also in a browser that enlarges its pages for bigger
# text: the page then has fewer points and pixels on the same screen, and the letters keep their share of it.
func _big_letters() -> void:
	var shares := {}
	for zoom: float in [1.0, 1.25, 1.5, 2.0, 3.0]:
		Style.force_scale = 3.0
		var window := Vector2(1290, 2163) / zoom
		root.size = Vector2i(window)
		var app := await _open()
		var ws: Control = app.get_node("WordGuessScreen")
		var ms: Control = app.get_node("MiniScreen")
		var out := {}
		app._show(ws)
		await process_frame
		ws._layout()
		var tile: Rect2 = ws._tiles[0]
		out["tile letter"] = Style.cap_height(ws.tile_letter_px(tile)) / window.x
		out["key letter"] = Style.cap_height(ws.key_letter_px(ws.hit_rect("w"))) / window.x
		app._show(ms)
		await process_frame
		ms._layout()
		out["crossword letter"] = Style.cap_height(ms.letter_px(ms._square(0))) / window.x
		if zoom == 1.0:
			shares = out
			_check("on a phone tile letters are 10.5 percent of the width, key letters 7, crossword letters 8.5", out["tile letter"] >= 0.105 and out["key letter"] >= 0.07 and out["crossword letter"] >= 0.085)
			var q: Vector2 = ws.tile_letter_at(tile, "q")
			var qpx := roundi(ws.tile_letter_px(tile))
			_check("the tail of a Q stays in its tile", q.y + (Style.CAP / 2 + 0.17) * qpx < tile.end.y and q.y - Style.CAP / 2 * qpx > tile.position.y)
			_check("Word Guess on a phone: the board takes 85% of the width", ws._tiles[4].end.x - tile.position.x >= 0.85 * window.x)
		for k: String in out:
			_check("%s stays as big with the page enlarged %.2f times (%.3f, %.3f)" % [k, zoom, out[k], shares[k]], out[k] >= 0.95 * shares[k])
		app.queue_free()
		await process_frame
	Style.force_scale = 0.0

# The web page corrects its size when Safari's bar grows with the phone's text (export_presets.cfg, head_include).
func _web_page() -> void:
	var presets := ConfigFile.new()
	var read := presets.load("res://export_presets.cfg") == OK
	var head: String = presets.get_value("preset.0.options", "html/head_include", "")
	_check("the web page watches the phone's text size and nudges its own", read and head.contains("-apple-system-body") and head.contains("new ResizeObserver") and head.contains("scrollTo(0, 1)") and head.count("<script>") == 1 and head.ends_with("</script>"))

# Watchdog: a script error inside an await would hang the run.
func _process(_delta: float) -> bool:
	_frames += 1
	if _frames > 4000:
		print("FAIL  timeout")
		quit(2)
	return false

func _check(label: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + label)
	if not ok:
		_failed += 1

# One type scale: roles grow in order, stay readable on a phone and a TV, and long text is wrapped or cut to fit.
func _type_scale() -> void:
	var order := [&"small", &"body", &"label", &"heading", &"display"]
	for area in [Vector2(393, 852), Vector2(852, 393), Vector2(1920, 1080), Vector2(3840, 2160)]:
		root.size = Vector2i(area)
		var u := Style.unit(area)
		var grows := u >= 15.0
		for k in range(1, order.size()):
			grows = grows and Style.TYPE[order[k]] > Style.TYPE[order[k - 1]]
		_check("type scale at %s: roles grow, small at least 15 px" % area, grows)
	_check("Word Guess messages are larger than body text", Style.WORD_GUESS > 1.2)
	var long := "Antidisestablishmentarianism is a very long word in a clue"
	var cut := Style.clip(long, 40, 300)
	_check("clip cuts long text with … to fit", cut.ends_with("…") and Style.width(cut, 40) <= 300 and Style.clip("Hi", 40, 300) == "Hi")
	var lines := Style.wrap_lines(long, 30, 400)
	var fits := lines.size() > 1
	for line in lines.slice(1):
		fits = fits and Style.width(line, 30) <= 400
	_check("wrap_lines breaks between words", fits and " ".join(lines) == long)

func _puzzle() -> void:
	for level: String in Puzzle.LEVELS:
		var target: int = Puzzle.LEVELS[level]
		var ok := true
		var start := Time.get_ticks_msec()
		for n in 5:
			var p := Puzzle.generate(target)
			var givens := 81 - p.count(0)
			ok = ok and Puzzle.count_solutions(p) == 1 and givens >= target and givens <= target + 4
			ok = ok and Puzzle.solved(Puzzle.solve(p))
			for i in 81:
				ok = ok and (p[i] == 0) == (p[80 - i] == 0)
		_check("%s: unique, symmetric, solvable, givens in [%d, %d]" % [level, target, target + 4], ok)
		print("      %s: %.0f ms average to generate" % [level, (Time.get_ticks_msec() - start) / 5.0])
	var full := Puzzle.solve(Puzzle.generate(40))
	_check("a solution is solved", Puzzle.solved(full))
	full[1] = full[0]
	_check("a planted duplicate is a conflict", Puzzle.conflict(full, 0) and Puzzle.conflict(full, 1))
	_check("a grid with two equal givens has no solution", Puzzle.solve(full).is_empty())

func _game() -> void:
	var g := Game.new()
	g.new_game("Easy")
	var e := g.givens.find(0)
	var given := 0
	while g.givens[given] == 0:
		given += 1
	g.place(given, 9 if g.givens[given] != 9 else 1)
	_check("givens cannot change", g.grid == g.givens)
	g.place(e, 5)
	_check("place sets the digit", g.grid[e] == 5 and g.grid.count(5) == g.givens.count(5) + 1 and g.in_progress())
	g.place(e, 5)
	_check("placing the same digit clears it", g.grid[e] == 0)
	g.note(e, 3)
	_check("note sets a pencil mark", g.notes[e] == 1 << 3)
	_check("a chosen level is in progress before any move", g.in_progress())
	g.place(e, 5)
	_check("placing clears the cell's notes", g.notes[e] == 0)
	g.erase(e)
	_check("erase empties the cell", g.grid[e] == 0)
	for n in 5:
		g.undo()
	_check("undo walks back to the start", g.grid == g.givens and g.notes.count(0) == 81)
	var peer := -1
	for p in Puzzle.peers(e):
		if g.grid[p] == 0:
			peer = p
	g.note(peer, 5)
	g.place(e, 5)
	_check("placing removes the mark from peers", g.notes[peer] == 0)
	g.undo()
	_check("undo restores the peer's mark", g.notes[peer] == 1 << 5 and g.grid[e] == 0)
	var solution := Puzzle.solve(g.givens)
	for i in 81:
		g.place(i, solution[i])
	_check("filling in the solution solves it", g.solved() and not g.in_progress())
	Game.save_path = _path
	g.save()
	var r := Game.restore()
	_check("save and restore round trip", r.level == g.level and r.givens == g.givens and r.grid == g.grid and r.notes == g.notes)
	_check("a valid file is accepted", not _rejects(g, func(_d: Dictionary) -> void: pass))
	_check("an old save with a seconds key is accepted", not _rejects(g, func(d: Dictionary) -> void: d["seconds"] = 5.0))
	_check("a wrong-size array is rejected", _rejects(g, func(d: Dictionary) -> void: d["grid"].pop_back()))
	_check("an unknown level is rejected", _rejects(g, func(d: Dictionary) -> void: d["level"] = "Nope"))
	_check("an out-of-range digit is rejected", _rejects(g, func(d: Dictionary) -> void: d["grid"][e] = 10))
	_check("a grid that contradicts a given is rejected", _rejects(g, func(d: Dictionary) -> void: d["grid"][given] = g.givens[given] % 9 + 1))
	DirAccess.remove_absolute(_path)
	var empty := Game.restore()
	_check("a missing save restores an empty game", empty.givens.is_empty() and empty.level == "Easy" and not empty.in_progress())
	Game.save_path = ""

# Reports whether restore() refuses g's save after `edit`: refused = fresh game, different givens.
func _rejects(g: Game, edit: Callable) -> bool:
	var d := {"level": g.level, "givens": Array(g.givens), "grid": Array(g.grid), "notes": Array(g.notes)}
	edit.call(d)
	var file := FileAccess.open(_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(d))
	file.close()
	return Game.restore().givens != g.givens

func _click(view: Control, at: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pressed
		e.position = view.global_position + at
		e.global_position = e.position
		root.push_input(e)

func _key(code: Key, echo := false, command := false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.unicode = code if code >= KEY_0 and code <= KEY_9 else 0
		e.pressed = pressed
		e.echo = echo and pressed
		e.command_or_control_autoremap = command
		root.push_input(e)

func _ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	var app := await _open()
	var level_screen: Control = app.get_node("LevelScreen")
	var play: Control = app.get_node("PlayScreen")
	var home: Control = app.get_node("HomeScreen")
	var game: Game = app.game
	_click(home, home.signature_rect().get_center())
	_check(where + "the signature shows only a local credit", home._credit != null and home.CREDIT == "Made with love by Sean Cheren" and home.visible)
	_click(home, home.signature_rect().get_center())
	_check(where + "the credit can be dismissed", home._credit == null and home.visible)
	_check(where + "picker order matches its number keys", home.GAMES.map(func(g: Array) -> String: return g[0]) == ["mini", "word_guess", "sudoku", "tiles"])
	_check(where + "no save: opens on the game picker", home.visible and not level_screen.visible and not play.visible)
	_click(home, home.button_rects()[2].get_center())
	_check(where + "Sudoku opens the level screen with no Continue", level_screen.visible and not home.visible and level_screen.button_rects().size() == Puzzle.LEVELS.size())
	_click(level_screen, Vector2(2, 2))
	_check(where + "the Games button returns to the picker", home.visible and not level_screen.visible)
	_key(KEY_3)
	_check(where + "key 3 opens Sudoku", level_screen.visible and not home.visible)
	_click(level_screen, level_screen.button_rects()[0].get_center())
	_check(where + "picking Easy opens a fresh Easy puzzle", play.visible and not level_screen.visible and game.level == "Easy" and game.givens.count(0) < 81 and game.grid == game.givens)
	var window := Rect2(Vector2.ZERO, Vector2(size))
	var first := game.givens
	var views: Array[Control] = [play.get_node("TopBar"), play.get_node("Board"), play.get_node("Keypad")]
	_click(views[0], Vector2(2, views[0].size.y / 2))
	_check(where + "the Levels button shows the level screen", level_screen.visible and not play.visible)
	var buttons: Array[Rect2] = level_screen.button_rects()
	var stacked := buttons.size() == Puzzle.LEVELS.size() + 1
	for k in buttons.size():
		stacked = stacked and window.encloses(buttons[k]) and (k == 0 or buttons[k - 1].end.y <= buttons[k].position.y)
	_check(where + "Continue plus one button per level, stacked inside the window", stacked)
	_click(level_screen, buttons[3].get_center())
	_check(where + "a level press starts a new puzzle of that level", play.visible and not level_screen.visible and game.level == "Hard" and game.givens != first)
	var rects: Array[Rect2] = []
	for v in views:
		rects.append(Rect2(v.global_position, v.size))
	var inside := true
	for r in rects:
		inside = inside and window.encloses(r)
	_check(where + "views lie inside the window", inside)
	_check(where + "views do not overlap", not (rects[0].intersects(rects[1]) or rects[1].intersects(rects[2]) or rects[0].intersects(rects[2])))
	var board := views[1]
	var keys: Array[Rect2] = views[2].key_rects()
	var cell := game.givens.find(0)
	var centre := Vector2(cell % 9 + 0.5, floori(cell / 9.0) + 0.5) * board.size.x / 9
	_click(board, centre)
	_check(where + "pressing a cell selects it", play.selected == cell)
	_click(views[2], keys[4].get_center())
	_check(where + "key 5 places 5", game.grid[cell] == 5)
	_click(views[2], keys[9].get_center())
	_check(where + "Undo empties it", game.grid[cell] == 0)
	_click(board, centre)
	_check(where + "pressing the cell again deselects it", play.selected == -1)
	_click(views[2], keys[6].get_center())
	_check(where + "key 7 with no selection locks 7", play.selected == -1 and play.locked == 7)
	_click(board, centre)
	_check(where + "pressing a cell places the locked digit", game.grid[cell] == 7)
	_click(board, centre, MOUSE_BUTTON_RIGHT)
	_check(where + "right press erases", game.grid[cell] == 0)
	_key(KEY_ESCAPE)
	_check(where + "Escape clears the lock", play.locked == 0)
	_click(board, centre)
	_click(views[2], keys[11].get_center())
	_click(views[2], keys[4].get_center())
	_check(where + "notes mode through the keypad puts a mark, not a digit", game.notes[cell] == 1 << 5 and game.grid[cell] == 0 and play.notes_mode)
	_click(views[2], keys[11].get_center())
	_key(KEY_BACKSPACE)
	_check(where + "Backspace erases the marks", game.notes[cell] == 0)
	_key(KEY_5)
	_check(where + "a digit key places", game.grid[cell] == 5)
	_key(KEY_6, true)
	_check(where + "an echo digit does nothing", game.grid[cell] == 5)
	_key(KEY_6, false, true)
	_check(where + "Cmd+digit does nothing", game.grid[cell] == 5)
	_key(KEY_BACKSPACE)
	_check(where + "Backspace erases the digit", game.grid[cell] == 0)
	_key(KEY_5)
	_key(KEY_ESCAPE)
	_check(where + "Escape clears the selection", play.selected == -1)
	var played := game.givens
	_click(views[0], Vector2(2, views[0].size.y / 2))
	_check(where + "the Levels button returns to the level screen", level_screen.visible and not play.visible)
	buttons = level_screen.button_rects()
	_check(where + "Continue is shown while in progress", buttons.size() == Puzzle.LEVELS.size() + 1)
	_click(level_screen, buttons[0].get_center())
	_check(where + "Continue returns to the same puzzle", play.visible and game.givens == played and game.grid[cell] == 5)
	_click(views[0], Vector2(2, views[0].size.y / 2))
	_key(KEY_ENTER)
	_check(where + "Enter continues", play.visible and game.givens == played)
	_click(views[0], Vector2(2, views[0].size.y / 2))
	_click(level_screen, level_screen.button_rects()[1].get_center())
	_check(where + "a level press with entries asks first", level_screen.visible and level_screen.asking == "Easy" and level_screen.button_rects().size() == 2 and game.givens == played)
	_key(KEY_3)
	_check(where + "level keys are ignored while asking", level_screen.visible and level_screen.asking == "Easy" and game.givens == played)
	_click(level_screen, level_screen.button_rects()[0].get_center())
	_check(where + "Keep playing returns to the same puzzle", play.visible and game.givens == played and game.grid[cell] == 5)
	_click(views[0], Vector2(2, views[0].size.y / 2))
	_check(where + "the question is gone when the level screen comes back", level_screen.asking == "")
	_click(level_screen, level_screen.button_rects()[1].get_center())
	_key(KEY_ESCAPE)
	_check(where + "Escape keeps playing", play.visible and game.givens == played)
	_click(views[0], Vector2(2, views[0].size.y / 2))
	_click(level_screen, level_screen.button_rects()[1].get_center())
	_click(level_screen, level_screen.button_rects()[1].get_center())
	_check(where + "New Easy game abandons the puzzle", play.visible and game.level == "Easy" and game.givens != played and game.grid == game.givens)
	_click(views[0], Vector2(2, views[0].size.y / 2))
	_check(where + "a fresh puzzle counts as started: Continue is shown", level_screen.button_rects().size() == Puzzle.LEVELS.size() + 1)
	_key(KEY_2)
	_check(where + "key 2 on the level screen starts Medium", play.visible and game.level == "Medium")
	_key(KEY_5)
	_check(where + "key 2 reached only the level screen; play keys work once shown", play.locked == 5 and game.grid == game.givens)
	var bar := views[0]
	var fresh: Vector2 = bar.new_rect().get_center()
	var sequence: int = app.seeds.count("sudoku")
	_click(bar, fresh)
	_check(where + "Sudoku New advances once at the current level", app.seeds.count("sudoku") == sequence + 1 and game.level == "Medium" and play.locked == 0)
	var blank := game.grid.find(0)
	game.note(blank, 3)
	_click(bar, fresh)
	_check(where + "New protects notes until confirmed", bar._action() == "Sure?" and game.has_entries() and app.seeds.count("sudoku") == sequence + 1)
	_key(KEY_ESCAPE)
	_check(where + "Escape cancels New", bar._action() == "New" and game.has_entries())
	_click(bar, fresh)
	_click(bar, bar.history_rect().get_center())
	_key(KEY_ESCAPE)
	_check(where + "visiting History cancels New", play.visible and bar._action() == "New")
	_click(bar, fresh)
	_click(bar, fresh)
	_check(where + "confirmed New deals once and clears notes", app.seeds.count("sudoku") == sequence + 2 and not game.has_entries() and bar._action() == "New")
	app.queue_free()
	await process_frame
	await _opening(size)

func _opening(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	Game.save_path = _path
	var g := Game.new()
	g.new_game("Medium")
	g.place(g.givens.find(0), 4)
	var app := await _open()
	var game: Game = app.game
	_check(where + "a game in progress still opens on the game picker, with the same puzzle kept", app.get_node("HomeScreen").visible and not app.get_node("PlayScreen").visible and game.givens == g.givens and game.grid == g.grid and game.level == "Medium")
	app.queue_free()
	await process_frame
	var solution := Puzzle.solve(g.givens)
	for i in 81:
		if g.grid[i] != solution[i]:  # placing a cell's own digit would clear it
			g.place(i, solution[i])
	app = await _open()
	game = app.game
	_check(where + "a solved game opens on the game picker", app.get_node("HomeScreen").visible and not app.get_node("PlayScreen").visible)
	app.queue_free()
	await process_frame
	g.new_game("Expert")
	app = await _open()
	_check(where + "an untouched puzzle opens on the game picker, with it kept", app.get_node("HomeScreen").visible and app.game.givens == g.givens)
	_click(app.get_node("HomeScreen"), app.get_node("HomeScreen").button_rects()[2].get_center())
	_check(where + "Sudoku from the picker continues that puzzle", app.get_node("PlayScreen").visible and app.game.givens == g.givens)
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(_path)
	Game.save_path = ""
	WordGuess.save_path = _path + ".w"
	var w := WordGuess.new()
	w.new_game()
	w.guess(Words.word_guess_answers()[0] if w.answer != Words.word_guess_answers()[0] else Words.word_guess_answers()[1])
	app = await _open()
	_check(where + "a Word Guess in progress opens on the picker and Word Guess continues it", app.get_node("HomeScreen").visible and app.word_guess.answer == w.answer and app.word_guess.guesses == w.guesses)
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(WordGuess.save_path)
	WordGuess.save_path = ""
	Tiles.save_path = _path + ".t"
	var t := Tiles.new()
	t.new_game()
	t.move(Tiles.LEFT)
	t.move(Tiles.UP)
	app = await _open()
	_check(where + "a 2048 game in progress opens on the picker with the same grid kept", app.get_node("HomeScreen").visible and app.tiles.grid == t.grid and app.tiles.score == t.score)
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(Tiles.save_path)
	Tiles.save_path = ""
	App.start_path = _path + ".cfg"
	var cfg := ConfigFile.new()
	var other := "sick" if Edition.TONE == "tame" else "tame"  # the deck this app does not have
	cfg.set_value("puzzlemind", "tone", other)
	cfg.set_value("gamemind", "tone", other)
	_check(where + "the legacy deck fixture is writable", cfg.save(App.start_path) == OK)
	app = await _open()
	app._game_chosen("word_guess")
	_check(where + "a deck saved by an older version is ignored: Word Guess deals this app's deck", app.word_guess.tone == Edition.TONE and app.word_guess.answer in Words.word_guess_answers())
	app._game_chosen("mini")
	_check(where + "and so does Tiny Crossword", app.mini.tone == Edition.TONE)
	app._show(app.get_node("HomeScreen"))
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(where + "saving settings writes no deck", cfg.load(App.start_path) == OK and cfg.get_value("gamemind", "tone") == other and cfg.get_value("puzzlemind", "tone") == other)
	_check(where + "losing focus writes the theme colour for the next boot", cfg.load(App.start_path) == OK and cfg.get_value("application", "boot_splash/bg_color") == Style.color(&"bg") and cfg.get_value("rendering", "environment/defaults/default_clear_color") == Style.color(&"bg"))
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(App.start_path)
	App.start_path = ""

# Damaged saves and settings never strand the app: it opens on the picker and every game leaves by Escape.
func _damaged_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	var files := {}
	for name: String in ["game", "word_guess", "tiles", "mini", "start", "seed"]:
		files[name] = OS.get_cache_dir().path_join("gamemind-%d-damaged-%s" % [OS.get_process_id(), name])
	Game.save_path = files.game
	WordGuess.save_path = files.word_guess
	Tiles.save_path = files.tiles
	Mini.save_path = files.mini
	App.start_path = files.start
	SeedState.save_path = files.seed
	var junk := {
		"empty": "",
		"text": "not a save [[[",
		"a list": "[1, 2]",
		"null": "null",
		"binary": char(1) + char(255) + "{",
		"wrong kinds": JSON.stringify({"level": 5, "givens": "x", "grid": {}, "notes": 3, "tone": [1], "answer": 4, "guesses": 7, "center": 9, "outer": "z", "found": 2, "score": "a", "best": null}),
	}
	var screens := {"sudoku": "LevelScreen", "word_guess": "WordGuessScreen", "tiles": "TilesScreen", "mini": "MiniScreen"}
	for label: String in junk:
		for name: String in files:
			var file := FileAccess.open(files[name], FileAccess.WRITE)
			file.store_string(junk[label])
			file.close()
		var app := await _open()
		_check(where + "%s saves and settings open on the picker only" % label, _only(app, "HomeScreen") and not app.game.in_progress() and not app.word_guess.in_progress() and not app.tiles.in_progress())
		for game: String in screens:
			app._game_chosen(game)
			_check(where + "%s opens %s from the picker after %s files" % [game, screens[game], label], _only(app, screens[game]))
			_key(KEY_ESCAPE)
			_check(where + "Escape leaves %s for the picker" % game, _only(app, "HomeScreen"))
		_check(where + "%s settings still give a valid seed" % label, SharedSeed.normalize(app.seeds.code) == app.seeds.code)
		app._open_seed()
		_check(where + "the Seed screen opens over %s settings" % label, _only(app, "SeedScreen"))
		_key(KEY_ESCAPE)
		_check(where + "Escape leaves the Seed screen", _only(app, "HomeScreen"))
		app._show(app.get_node("LicencesScreen"))
		_check(where + "the Licences screen opens over %s settings" % label, _only(app, "LicencesScreen"))
		_key(KEY_ESCAPE)
		_check(where + "Escape leaves the Licences screen", _only(app, "HomeScreen"))
		_check(where + "Android's Back on the picker closes the app", not app.go_back() and _only(app, "HomeScreen"))
		for game: String in screens:
			app._game_chosen(game)
			_check(where + "Back leaves %s for the picker" % game, app.go_back() and _only(app, "HomeScreen"))
		app._game_chosen("sudoku")
		app._level_chosen("Easy")
		_check(where + "Back leaves a Sudoku for its levels, then the picker", app.go_back() and _only(app, "LevelScreen") and app.go_back() and _only(app, "HomeScreen"))
		app._open_seed()
		_check(where + "Back leaves the Seed screen", app.go_back() and _only(app, "HomeScreen"))
		app._show(app.get_node("LicencesScreen"))
		_check(where + "Back leaves the Licences screen", app.go_back() and _only(app, "HomeScreen"))
		app.get_node("HomeScreen").asking = "sudoku"
		_check(where + "Back answers the picker's question first", app.go_back() and app.get_node("HomeScreen").asking == "")
		app.queue_free()
		await process_frame
	for name: String in files:
		DirAccess.remove_absolute(files[name])
	Game.save_path = ""
	WordGuess.save_path = ""
	Tiles.save_path = ""
	Mini.save_path = ""
	App.start_path = ""
	SeedState.save_path = ""

func _notices() -> void:
	var text := Notices.text()
	_check("the CA certificate notice links to the matching source", text.contains("https://github.com/godotengine/godot/blob/4.8-stable/thirdparty/certs/ca-bundle.crt"))
	_check("the notices open with this app's own notice", text.begins_with(Edition.NOTICE) and (Edition.LICENSE_FILE == "" or text.contains(FileAccess.get_file_as_string(Edition.LICENSE_FILE))))
	if Edition.NAME == "GameMind":
		_check("GameMind's notice is AGPL-3.0-or-later with a source link and the full licence", text.contains("AGPL-3.0-or-later") and text.contains("https://github.com/chere005/GameMind") and text.contains("GNU AFFERO GENERAL PUBLIC LICENSE"))
	if OS.get_name() in ["macOS", "iOS"]:
		var cereal := FileAccess.get_file_as_string("res://data/LICENSE-cereal.txt")
		_check("the Apple build credits MoltenVK and includes the cereal notice", text.contains("MoltenVK") and cereal.contains("Randolph Voorhies") and text.contains(cereal))
	var dictionary := FileAccess.get_file_as_string("res://data/LICENSE-words.txt")
	_check("the full dictionary notices are available in Attribution and in the release notices", dictionary.contains("SCOWL") and text.contains("modified word list") and text.contains(dictionary))
	_check("the notices carry Godot's licence, its components and the fonts'", text.contains("Godot Engine") and text.contains("Source Sans 3") and text.contains("SIL OPEN FONT LICENSE") and text.contains("Reserved Font Name") and text.length() > 50000)

# Each edition opens Info before Attribution; Escape and its button leave; it scrolls by keys and wheel.
func _licences_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	var app := await _open()
	var home: Control = app.get_node("HomeScreen")
	var screen: Control = app.get_node("LicencesScreen")
	_check(where + "the Licences screen is not built before it is shown", not screen._built and not screen.visible)
	_click(home, home.info_rect().get_center())
	await process_frame
	await process_frame
	var opened: Array[String] = []
	screen.open_link = func(url: String) -> void: opened.append(url)
	_check(where + "Info initially hides notices", _only(app, "LicencesScreen") and not screen._built and not screen._scroll.visible)
	var updates: bool = screen.updater.has_button()
	_check(where + "Info lists its actions; the update button comes first where there is one", screen.actions() == (["update"] if updates else []) + ["Support", "Privacy", "Attribution"])
	_check(where + "Info's title stays clear of the back button", screen.action_rect(0).position.y - 1.24 * screen.action_rect(0).size.y >= 0.5 * screen.back_rect().size.y)
	for i in screen.actions().size():
		var r: Rect2 = screen.action_rect(i)
		_check(where + "Info action fits and can be tapped", screen.body_rect().encloses(r) and r.size.y >= 44 * Style.scale())
		if screen.actions()[i] in ["Support", "Privacy"]:
			_click(screen, r.get_center())
	_check(where + "Support and Privacy open only their web pages", opened == ["https://seancheren.com/support/", "https://seancheren.com/privacy/"] and not screen._built)
	_click(screen, screen.action_rect(screen.actions().find("Attribution")).get_center())
	await process_frame
	await process_frame
	_check(where + "the licence reader shows the notices", _only(app, "LicencesScreen") and screen._built and screen._labels.size() > 1 and screen._labels[0].text.begins_with(Edition.NAME + " ©"))
	_check(where + "the notices are readable: body size or larger, Source Sans 3, wrapped inside the window", screen._labels[0].get_theme_font_size("font_size") >= Style.px(screen, &"small") - 1 and screen._labels[0].get_theme_font("font") == Style.font(false) and screen._labels[0].size.x <= screen.size.x and screen._labels[0].size.y > 0)
	_check(where + "the back button keeps its touch height", screen.back_rect().size.y >= 2.2 * Style.px(screen, &"label") - 0.5)
	_key(KEY_PAGEDOWN)
	await process_frame
	var first: int = screen.scrolled()
	_check(where + "PageDown scrolls the notices (%d)" % first, first > 0)
	_key(KEY_DOWN)
	await process_frame
	_check(where + "Down scrolls further", screen.scrolled() > first)
	_key(KEY_PAGEUP)
	_key(KEY_UP)
	await process_frame
	_check(where + "Up and PageUp scroll back", screen.scrolled() < first)
	_key(KEY_HOME)
	await process_frame
	_check(where + "Home returns to the top", screen.scrolled() == 0)
	_click(screen, screen.body_rect().get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	await process_frame
	_check(where + "the mouse wheel scrolls (%d)" % screen.scrolled(), screen.scrolled() > 0)
	_key(KEY_ESCAPE)
	_check(where + "Escape returns to Info", _only(app, "LicencesScreen") and not screen._scroll.visible)
	_key(KEY_ESCAPE)
	_check(where + "Escape leaves for the picker", _only(app, "HomeScreen"))
	_click(home, home.info_rect().get_center())
	await process_frame
	_check(where + "reopening Info hides Attribution", not screen._scroll.visible)
	_key(KEY_UP)
	_key(KEY_ENTER)
	await process_frame
	_check(where + "keyboard opens Attribution", screen._scroll.visible)
	_click(screen, screen.back_rect().get_center())
	_check(where + "the reader's back button opens Info", not screen._scroll.visible)
	_check(where + "the screen opens at the top again", _only(app, "LicencesScreen") and screen.scrolled() == 0)
	_click(screen, screen.back_rect().get_center())
	_check(where + "its back button returns to the picker", _only(app, "HomeScreen"))
	app.queue_free()
	await process_frame

# True if `name` is the one screen showing.
func _only(app: Control, name: String) -> bool:
	var shown := []
	for child: Node in app.get_children():
		if child is Control and child.visible:
			shown.append(str(child.name))
	return shown == [name]

func _open() -> Control:
	var app: Control = load("res://main.tscn").instantiate()
	root.add_child(app)
	await process_frame
	return app

# --- word data and word games ---

func _words() -> void:
	_check("this app has one deck, the edition's", Words.TONES == [Edition.TONE] and Edition.TONE in Words.DECKS)
	_check("the edition names this app", Edition.NAME == ProjectSettings.get_setting("application/config/name"))
	_check("the edition's feed is the one the updater reads", Edition.FEED == UpdateCheck.feed_url())
	_check("the deck's lists and crossword grids are in the project", FileAccess.file_exists("res://core/lists/%s.gd" % Edition.TONE) and FileAccess.file_exists("res://data/mini_%s.txt" % Edition.TONE))
	# The edition's pools drive the word game; each roll draws a part of the whole deck.
	var all := Words.word_guess_answers()
	_check("the word games draw from the edition's lists", all == Words._list(Edition.word_guess_pool(-1)))
	for roll in 5:
		var guess := Words.word_guess_answers(roll)
		var inside := not guess.is_empty()
		for w in guess:
			inside = inside and w in all
		_check("roll %d draws its answers from the deck" % roll, inside)
	var ok := all.size() >= 100
	var seen := {}
	for w in all:
		ok = ok and w.length() == 5 and Words.valid(w) and not seen.has(w)
		seen[w] = true
	_check("%s: Word Guess answers (%d) are five letters, valid and unique" % [Edition.TONE, all.size()], ok)
	_check("a nonsense word is refused", not Words.valid("qzxqz"))
	_check("the dictionary holds every word, 4 to 15 letters", Words.words().size() > 50000 and Words.valid("puzzle") and not Words.valid("abc"))

## Saves and counters written before Word Guess was renamed; temp files only, never user://.
func _migrations() -> void:
	var old := _path + ".old"
	var new := _path + ".new"
	for p: String in [old, new, new + ".tmp"]:
		DirAccess.remove_absolute(p)
	var file := FileAccess.open(old, FileAccess.WRITE)
	file.store_string(JSON.stringify({"tone": Edition.TONE, "answer": "crane", "guesses": ["slate"]}))
	file.close()
	_check("migration: an old Word Guess save moves to the new path and the old one is deleted", WordGuess.migrate(old, new) and not FileAccess.file_exists(old) and FileAccess.file_exists(new))
	WordGuess.save_path = new
	var moved := WordGuess.restore()
	_check("migration: the moved save restores", moved.answer == "crane" and moved.guesses == ["slate"])
	file = FileAccess.open(old, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	_check("migration: an existing new save is never replaced and the old file stays", not WordGuess.migrate(old, new) and FileAccess.file_exists(old) and WordGuess.restore().answer == "crane")
	DirAccess.remove_absolute(old)
	_check("migration: nothing to move is a no-op", not WordGuess.migrate(old, _path + ".none") and not FileAccess.file_exists(_path + ".none"))
	DirAccess.remove_absolute(new)
	WordGuess.save_path = ""
	_check("migration: the old and new save paths differ and the new one is word_guess.json", WordGuess.SAVE_PATH == "user://word_guess.json" and WordGuess.OLD_SAVE_PATH != WordGuess.SAVE_PATH)
	# seed counters saved under the old id are read once and written back under the new one
	SeedState.save_path = _path + ".seed"
	file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=\"123456\"\ncounts={\n\"wordle\": 3,\n\"mini\": 1\n}\n")
	file.close()
	_check("migration: seed counters under the old id load under the new one", SeedState.restore().counts == {"word_guess": 3, "mini": 1})
	var cfg := ConfigFile.new()
	cfg.load(SeedState.save_path)
	_check("migration: the counters are written back under the new id only", cfg.get_value("sequence", "counts") == {"word_guess": 3, "mini": 1})
	file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=\"123456\"\ncounts={\n\"wordle\": 3,\n\"word_guess\": 5\n}\n")
	file.close()
	_check("migration: when both ids are saved the new one wins", SeedState.restore().counts == {"word_guess": 5})
	DirAccess.remove_absolute(SeedState.save_path)
	SeedState.save_path = ""
	_check("migration: a seed deals the same Word Guess words as before the rename", SharedSeed.sequence(42, "word_guess", 3) == ("42:wordle:3").sha256_text().substr(0, 8).hex_to_int())

func _word_guess() -> void:
	var m := WordGuess.marks("crane", "crane")
	_check("a right guess is all hits", m == [2, 2, 2, 2, 2])
	m = WordGuess.marks("eerie", "there")  # t h e r e
	_check("repeated letters are marked no more often than the answer has them", m == [1, 0, 1, 0, 2])
	m = WordGuess.marks("sassy", "glass")
	_check("a letter twice in the guess, once in the answer: one mark", m == [1, 1, 0, 2, 0])
	var w := WordGuess.new()
	w.new_game()
	_check("a new game has an answer of this app's deck and no guesses", w.tone == Edition.TONE and w.answer in Words.word_guess_answers() and Words.valid(w.answer) and w.guesses.is_empty() and w.in_progress() and not w.has_entries())
	_check("a short guess is refused", w.guess("cat") != "" and w.guesses.is_empty())
	_check("a nonsense guess is refused", w.guess("qzxqz") != "" and w.guesses.is_empty())
	var other := ""
	for a in Words.word_guess_answers():
		if a != w.answer:
			other = a
			break
	_check("a word of the list is taken", w.guess(other.to_upper()) == "" and w.guesses == [other] and w.has_entries())
	_check("a guess marks letters", w.letter_marks().size() > 0)
	for i in 5:
		w.guess(other)
	_check("six wrong guesses lose", w.lost() and w.finished() and not w.in_progress() and w.guess(other) != "")
	w.new_game()
	_check("a new game starts empty", w.guesses.is_empty() and not w.lost())
	w.guess(w.answer)
	_check("the right word wins", w.won() and not w.in_progress())
	WordGuess.save_path = _path + ".w"
	w.save()
	var r := WordGuess.restore()
	_check("save and restore round trip", r.answer == w.answer and r.guesses == w.guesses and r.tone == Edition.TONE)
	var file := FileAccess.open(WordGuess.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"tone": "sick", "answer": "toolong", "guesses": []}))
	file.close()
	_check("a bad save is refused", WordGuess.restore().answer == "")
	# A game of the other deck, saved before the apps split: not restored, its history kept.
	var other_deck := "sick" if Edition.TONE == "tame" else "tame"
	var old := {"state": "won", "ended": 1700000000, "started": 1699999000, "origin": {}, "tone": other_deck, "answer": "crane", "guesses": ["crane"]}
	file = FileAccess.open(WordGuess.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"tone": other_deck, "answer": "slate", "guesses": ["crane"], "history": [old]}))
	file.close()
	r = WordGuess.restore()
	_check("a game of the other deck is not restored, its history is", r.answer == "" and not r.in_progress() and r.history.size() == 1 and r.history[0]["tone"] == other_deck)
	r.new_game()
	_check("the next game is of this app's deck", r.tone == Edition.TONE and r.answer in Words.word_guess_answers())
	DirAccess.remove_absolute(WordGuess.save_path)
	WordGuess.save_path = ""

func _word_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	var window := Rect2(Vector2.ZERO, Vector2(size))
	var app := await _open()
	var home: Control = app.get_node("HomeScreen")
	var ws: Control = app.get_node("WordGuessScreen")
	var rects: Array[Rect2] = home.button_rects()
	var fits := true
	for r in rects:
		fits = fits and window.encloses(r)
	for k in rects.size() - 1:
		fits = fits and not rects[k].intersects(rects[k + 1])
	_check(where + "the picker's four buttons fit and do not overlap", fits and rects.size() == 4)
	_check(where + "the picker has no deck switch", not home.has_method("switch_rects") and not home.has_signal("tone_chosen") and not "tone" in home and not "tone" in app)
	_key(KEY_S)
	_key(KEY_T)
	_check(where + "S and T choose nothing on the picker", home.visible and not ws.visible)
	_click(home, home.button_rects()[1].get_center())
	_check(where + "Word Guess starts a game of this app's deck", ws.visible and app.word_guess.in_progress() and app.word_guess.tone == Edition.TONE and app.word_guess.answer in Words.word_guess_answers())
	_check(where + "the Word Guess bar shows no deck tag", not ws.has_method("_title") and not ws.has_method("_tone"))
	var all: Array = []
	var ok := true
	for k in ["a", "e", "z", &"enter", &"delete"]:
		var r: Rect2 = ws.hit_rect(k)
		ok = ok and window.encloses(r) and r.size.x > 20 and r.size.y > 20
		for o: Rect2 in all:
			ok = ok and not o.intersects(r)
		all.append(r)
	_check(where + "Word Guess has Enter left of Delete", ws.hit_rect(&"enter").end.x < ws.hit_rect(&"delete").position.x)
	_check(where + "Word Guess keys fit, are tappable and do not overlap", ok)
	var tiles: Array[Rect2] = ws._tiles
	var inside := true
	for t in tiles:
		inside = inside and window.encloses(t) and t.size.x > 20
	var keys: Rect2 = ws.keyboard_rect()
	var clear: bool = tiles.back().end.y < keys.position.y or tiles.back().end.x < keys.position.x  # above it, or left of it when wide
	_check(where + "Word Guess tiles fit and stay clear of the keyboard", inside and tiles.size() == 30 and clear)
	var big := true
	for t in tiles:
		var px: float = ws.tile_letter_px(t)
		big = big and Style.cap_height(px) >= 0.55 * t.size.y and Style.cap_height(px) <= 0.8 * t.size.y and Style.width("W", px) <= 0.9 * t.size.x
	_check(where + "Word Guess tile letters fill the tile (cap height 55-80% of it, W inside the sides)", big)
	var kr: Rect2 = ws.hit_rect("w")
	_check(where + "Word Guess key letters scale with the key", Style.cap_height(ws.key_letter_px(kr)) >= 0.4 * kr.size.y and Style.strong_width("W", ws.key_letter_px(kr)) <= 0.95 * kr.size.x)
	for c in "ab":
		_click(ws, ws.hit_rect(c).get_center())
	_check(where + "key taps type letters", ws.typed == "ab")
	_click(ws, ws.hit_rect(&"delete").get_center())
	_check(where + "Delete removes one", ws.typed == "a")
	_click(ws, ws.hit_rect(&"enter").get_center())
	_check(where + "Enter on a short word refuses with a message", ws.message == "Not enough letters." and app.word_guess.guesses.is_empty())
	var next := ""
	for a in Words.word_guess_answers():
		if a != app.word_guess.answer:
			next = a
			break
	for c in next:
		_click(ws, ws.hit_rect(c).get_center())
	_check(where + "five letters fill the row, no more", ws.typed == "a" + next.substr(0, 4))
	_click(ws, ws.hit_rect(&"delete").get_center())
	for i in 5:
		_click(ws, ws.hit_rect(&"delete").get_center())
	for c in next:
		_click(ws, ws.hit_rect(c).get_center())
	_click(ws, ws.hit_rect(&"enter").get_center())
	_check(where + "Enter takes a real word", app.word_guess.guesses == [next] and ws.typed == "")
	for c in "qzxqz":
		_key(char(c.unicode_at(0) - 32).unicode_at(0) as Key)
	_check(where + "physical keys type", ws.typed == "qzxqz")
	_key(KEY_ENTER)
	_check(where + "a physical Enter refuses a nonsense word", ws.message == "Not in the word list." and app.word_guess.guesses.size() == 1)
	_click(ws, ws.hit_rect(&"new").get_center())
	_check(where + "New asks first while guesses stand", ws._sure and app.word_guess.guesses.size() == 1)
	var old: String = app.word_guess.answer
	_click(ws, ws.hit_rect(&"new").get_center())
	_check(where + "the second New starts a new game", app.word_guess.guesses.is_empty() and ws.typed == "" and not ws._sure)
	_click(ws, ws.hit_rect(&"back").get_center())
	_check(where + "‹ Games returns to the picker, the game stays", home.visible and not ws.visible and app.word_guess.in_progress())
	_click(home, home.button_rects()[1].get_center())
	_check(where + "the picker continues a game in progress", ws.visible and app.word_guess.guesses.is_empty())
	_click(home, Vector2(-5, -5))
	_click(ws, ws.hit_rect(&"back").get_center())
	app.queue_free()
	await process_frame

func _tiles_core() -> void:
	var row: Array[int] = [2, 2, 2, 2]
	_check("a row of four 2s slides to two 4s", Tiles.slide(row) == [[4, 4, 0, 0], 8])
	row = [2, 2, 2, 0]
	_check("three 2s: the first pair merges, once per move", Tiles.slide(row) == [[4, 2, 0, 0], 4])
	row = [4, 0, 4, 8]
	_check("a gap does not stop a merge", Tiles.slide(row) == [[8, 8, 0, 0], 8])
	row = [2, 2, 4, 4]
	_check("two pairs merge into two tiles", Tiles.slide(row) == [[4, 8, 0, 0], 12])
	row = [2, 4, 8, 16]
	_check("no equal neighbours: nothing changes", Tiles.slide(row) == [[2, 4, 8, 16], 0])
	var t := Tiles.new()
	t.new_game()
	_check("a new game has two tiles, 2 or 4, and no score", t.grid.size() == 16 and 16 - t.grid.count(0) == 2 and t.grid.all(func(v: int) -> bool: return v in [0, 2, 4]) and t.score == 0 and t.in_progress() and not t.has_entries())
	t.grid.assign([2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 4])
	_check("a move merges, scores and adds one tile", t.move(Tiles.LEFT) and t.grid[0] == 4 and t.score == 4 and 16 - t.grid.count(0) == 3 and t.has_entries())
	t.grid.assign([2, 0, 0, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	var before := t.grid.duplicate()
	_check("a move that moves nothing is refused and spawns nothing", not t.move(Tiles.LEFT) and t.grid == before)
	t.grid.assign([0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2])
	t.move(Tiles.UP)
	_check("up slides to the top row and merges", t.grid[3] == 4)
	t.grid.assign([2, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	t.move(Tiles.DOWN)
	_check("down merges towards the bottom", t.grid[12] == 4)
	t.grid.assign([2, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	t.move(Tiles.RIGHT)
	_check("right merges towards the right", t.grid[3] == 4)
	t.grid.assign([2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 4, 2])
	_check("a full grid with no equal neighbours is over", t.over() and not t.in_progress() and not t.move(Tiles.LEFT))
	t.grid.assign([2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 4, 4])
	_check("a full grid with a pair left is not over", not t.over())
	t.grid.assign([1024, 1024, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	t.score = 10
	t.best = 10
	t.move(Tiles.LEFT)
	_check("reaching 2048 wins and the game goes on", t.won() and not t.over() and t.score == 2058 and t.best == 2058)
	t.new_game()
	_check("a new game keeps the best score", t.best == 2058 and t.score == 0)
	Tiles.save_path = _path + ".t"
	t.move(Tiles.LEFT)
	t.move(Tiles.DOWN)
	t.save()
	var r := Tiles.restore()
	_check("save and restore round trip", r.grid == t.grid and r.score == t.score and r.best == t.best)
	var file := FileAccess.open(Tiles.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"grid": [3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "score": 0, "best": 0}))
	file.close()
	_check("a grid with a tile that is not a power of two is refused", Tiles.restore().grid.is_empty())
	DirAccess.remove_absolute(Tiles.save_path)
	Tiles.save_path = ""

func _drag(view: Control, from: Vector2, to: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = view.global_position + (from if pressed else to)
		e.global_position = e.position
		root.push_input(e)

func _tiles_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	var window := Rect2(Vector2.ZERO, Vector2(size))
	var app := await _open()
	var home: Control = app.get_node("HomeScreen")
	var ts: Control = app.get_node("TilesScreen")
	var rects: Array[Rect2] = home.button_rects()
	var fits := true
	for r in rects:
		fits = fits and window.encloses(r)
	for k in rects.size() - 1:
		fits = fits and not rects[k].intersects(rects[k + 1])
	_check(where + "the picker's four buttons fit and do not overlap", fits and rects.size() == 4)
	_click(home, home.button_rects()[3].get_center())
	_check(where + "the touch hint describes swiping only", ts.move_hint(true) == "Swipe to slide the tiles.")
	_check(where + "the desktop hint describes arrow keys", "arrow keys" in ts.move_hint(false))
	_check(where + "2048 starts a game", ts.visible and app.tiles.in_progress() and app.tiles.score == 0)
	var board: Rect2 = ts.board_rect()
	var ok: bool = window.encloses(board) and absf(board.size.x - board.size.y) < 1.0 and board.position.y > ts.bar_height() and board.size.x > 150
	for a in [&"new", &"back"]:
		ok = ok and window.encloses(ts.hit_rect(a))
	_check(where + "the board is a square inside the window below the bar", ok)
	var c := board.get_center()
	var step := board.size.x / 3
	for dir in [[Vector2(-step, 0), Tiles.LEFT], [Vector2(0, -step), Tiles.UP],
			[Vector2(step, 0), Tiles.RIGHT], [Vector2(0, step), Tiles.DOWN],
			[Vector2(step * 0.2, -step), Tiles.UP], [Vector2(step * 0.2, step), Tiles.DOWN]]:
		app.tiles.grid.assign([0, 0, 0, 0, 0, 8, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
		_drag(ts, c, c + dir[0])
		var want: int = {Tiles.LEFT: 4, Tiles.UP: 1, Tiles.RIGHT: 7, Tiles.DOWN: 13}[dir[1]]
		_check(where + "swipe %s follows its dominant axis" % str(dir[0]), app.tiles.grid[want] == 8)
	app.tiles.grid.assign([0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	_drag(ts, c, c + Vector2(2, 1))
	_check(where + "a tap is not a swipe", app.tiles.grid[5] == 2 and app.tiles.grid.count(0) == 15)
	_key(KEY_LEFT)
	_check(where + "the left arrow slides left", app.tiles.grid[4] == 2)
	app.tiles.grid.assign([0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	_key(KEY_D)
	_check(where + "D slides right", app.tiles.grid[7] == 2)
	app.tiles.grid.assign([2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 4, 2])
	app.tiles.score = 40
	ts.queue_redraw()
	await process_frame
	_check(where + "a game over is not in progress", not app.tiles.in_progress())
	app.tiles.grid.assign([0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	_click(ts, ts.hit_rect(&"new").get_center())
	_check(where + "New asks first while a game is under way", ts._sure and app.tiles.score == 40)
	_click(ts, ts.hit_rect(&"new").get_center())
	_check(where + "the second New starts a new game", app.tiles.score == 0 and app.tiles.grid.count(0) == 14)
	_click(ts, ts.hit_rect(&"back").get_center())
	_check(where + "‹ Games returns to the picker", home.visible and not ts.visible)
	app.queue_free()
	await process_frame

func _quit_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	var window := Rect2(Vector2.ZERO, Vector2(size))
	var app := await _open()
	var home: Control = app.get_node("HomeScreen")
	var ok := true
	for k in 4:
		ok = ok and home.quit_rect(k) == Rect2()
	_check(where + "no game in progress: no Quit area", ok)
	app.game.new_game("Easy")
	app.word_guess.new_game()
	app.tiles.new_game()
	await process_frame
	var rects: Array[Rect2] = []
	ok = true
	for k in [2, 1, 3]:
		var q: Rect2 = home.quit_rect(k)
		ok = ok and window.encloses(q) and q.size.x > 40 and home.button_rects()[k].encloses(q)
		rects.append(q)
	_check(where + "each game in progress has a Quit area inside its button", ok)
	_click(home, rects[1].get_center())
	var dialog: Array[Rect2] = home.dialog_rects()
	_check(where + "Quit opens the window and quits nothing yet", home.asking == "word_guess" and app.word_guess.in_progress() and window.encloses(dialog[0]) and dialog[0].encloses(dialog[1]) and dialog[0].encloses(dialog[2]) and not dialog[1].intersects(dialog[2]) and home.visible)
	_click(home, home.button_rects()[3].get_center())
	_check(where + "while asking, other presses do nothing", home.asking == "word_guess" and home.visible and app.tiles.in_progress())
	_click(home, dialog[1].get_center())
	_check(where + "Keep playing closes the window and keeps the game", home.asking == "" and app.word_guess.in_progress())
	_click(home, rects[1].get_center())
	_key(KEY_ESCAPE)
	_check(where + "Escape keeps the game", home.asking == "" and app.word_guess.in_progress())
	_click(home, rects[1].get_center())
	_click(home, dialog[2].get_center())
	_check(where + "Quit in the window quits that game only", home.asking == "" and not app.word_guess.in_progress() and app.game.in_progress() and app.tiles.in_progress() and home.quit_rect(1) == Rect2())
	for k in [2, 3]:
		_click(home, home.quit_rect(k).get_center())
		_click(home, dialog[2].get_center())
	_check(where + "Sudoku and 2048 quit the same way", not app.game.in_progress() and not app.tiles.in_progress() and app.tiles.best >= 0)
	_click(home, home.button_rects()[1].get_center())
	_check(where + "a quit game starts afresh from the picker", app.get_node("WordGuessScreen").visible and app.word_guess.in_progress() and app.word_guess.guesses.is_empty())
	app.queue_free()
	await process_frame
	var g := Game.new()
	g.new_game("Easy")
	g.clear()
	var w := WordGuess.new()
	w.new_game()
	w.clear()
	var t := Tiles.new()
	t.new_game()
	t.move(Tiles.LEFT)
	t.move(Tiles.UP)
	var best := t.best
	t.clear()
	_check("clear() leaves nothing in progress", not g.in_progress() and not w.in_progress() and not t.in_progress() and t.best == best)

func _palette() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://palette/palette.json"))
	for dark in [true, false]:
		Style.set_dark(dark)
		var mode := "dark" if dark else "light"
		var ok := true
		for role in data.roles:
			ok = ok and Style.color(role) == Color(data.roles[role][mode])
		_check(mode + " palette roles", ok)
		var fills := {}
		for i in 17:
			var fill := "tile%d" % i
			fills[Style.color(fill)] = true
			_check(mode + " readable tile %d" % (2 << i), _contrast(TileBoard.ink(i), fill) >= 7.0)
		_check(mode + " each tile value has its own color", fills.size() == 17)
		var readable := true
		for fill in [&"bg", &"cell", &"key", &"key_down"]:
			readable = readable and _contrast(&"line", fill) >= 3 and _contrast(&"link", fill) >= 4.5
		for fill in [&"cell", &"select", &"same", &"peer"]:
			for ink in [&"given", &"entry", &"note", &"conflict"]:
				readable = readable and _contrast(ink, fill) >= 4.5
		for fill in [&"entry", &"guess", &"mini"]:
			readable = readable and _contrast(&"bg", fill) >= 4.5
		for fill in [&"key", &"key_down", &"miss", &"same"]:
			readable = readable and _contrast(&"text", fill) >= 4.5
		readable = readable and _contrast(&"mark_text", &"hit") >= 4.5 and _contrast(&"near_text", &"near") >= 4.5
		readable = readable and _contrast(&"hit", &"near") >= 1.8 and _contrast(&"text", &"miss") >= 4.5
		_check(mode + " Sudoku, word clues and button contrast", readable)
	Style.sync()

func _contrast(ink: StringName, fill: StringName) -> float:
	var a := Style.color(ink).srgb_to_linear().get_luminance()
	var b := Style.color(fill).srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)

func _mini_core() -> void:
	var m := Mini.new()
	m.load_puzzle(0)
	_check("Tiny Crossword plays this app's deck", m.tone == Edition.TONE)
	var shape := Mini.new()
	shape.grid = "#abcd" + "efghi".repeat(3) + "jklm#"
	_check("Tiny Crossword numbers any grid shape", shape.starts == [1,5,10,15,20,1,2,3,4,5] and shape.numbers == [1,5,6,7,8,1,2,3,4,5] and shape.across == 5 and shape.cells(0) == [1,2,3,4] and shape.cells(9) == [5,10,15,20] and shape.cells(5) == [1,6,11,16,21])
	shape.letters = ".".repeat(25)
	shape.select_entry(0)
	shape.select(6)
	_check("Tiny Crossword picks the entry under a tapped cell", shape.entry == 1 and shape.cell == 6)
	shape.select(6)
	_check("Tiny Crossword switches direction on the same cell", shape.entry == 5)
	for deck in Words.DECKS:
		var path := "res://data/mini_%s.txt" % deck
		_check(deck + " grids are here exactly when it is this app's deck", FileAccess.file_exists(path) == (deck == Edition.TONE))
		if not FileAccess.file_exists(path):
			continue
		var boards := FileAccess.get_file_as_string("res://data/mini_%s.txt" % deck).split("\n",false)
		var unique := {}
		var valid := boards.size() >= 730
		for grid in boards:
			m.grid = grid
			unique[grid]=true
			var seen := {}
			var covered := {}
			for k in m.starts.size():
				var word := ""
				for i in m.cells(k):
					word += grid[i]
					covered[i] = covered.get(i, 0) + 1
				valid = valid and word.length() >= 3 and Mini.clues.has(word) and not seen.has(word)
				seen[word]=true
			valid = valid and seen.size()==m.starts.size() and covered.size()==25-grid.count("#")
			for i: int in covered:
				valid = valid and covered[i] == 2  # every letter is in one across and one down entry
		_check(deck+" grids are at least 730, unique and fully clued",valid and unique.size()==boards.size())
	Mini.save_path = _path+".mini"
	m = Mini.new()
	var other := ConfigFile.new()  # letters an older version kept for the other deck's crossword 15
	other.set_value("sick" if Edition.TONE == "tame" else "tame", "puzzle", 15)
	other.set_value("sick" if Edition.TONE == "tame" else "tame", "letters", "abcde".repeat(5))
	other.save(Mini.save_path)
	m.load_puzzle(15,2)
	_check("Tiny Crossword never shows the other deck's letters",not m.in_progress() and m.letters==".".repeat(25))
	var start := m.grid
	var first := m.starts[0]
	m.type_letter(start[first])
	m.load_puzzle(15,2)
	_check("Tiny Crossword resumes",m.letters[first]==start[first] and m.number==2)
	m.load_puzzle(16,3)
	_check("Tiny Crossword moves on to another puzzle",not m.in_progress() and m.grid!=start)
	m.load_puzzle(15,2)
	var file := FileAccess.open(Mini.save_path,FileAccess.WRITE)
	file.store_string("[%s]\npuzzle=15\ngrid=\"%s\"\nletters=\"AB\"\n" % [Edition.TONE, m.grid])
	file.close()
	m.load_puzzle(15,2)
	_check("Tiny Crossword ignores damaged letters",not m.in_progress() and m.letters==".".repeat(25))
	DirAccess.remove_absolute(Mini.save_path)
	Mini.save_path=""

func _mini_ui(size: Vector2i) -> void:
	root.size=size
	var app := await _open()
	var home: Control = app.get_node("HomeScreen")
	var mini: Control = app.get_node("MiniScreen")
	_click(home, home.button_rects()[0].get_center())
	_check("Tiny Crossword opens",mini.visible)
	_click(mini,mini.hit_rect(app.mini.cell).get_center())
	_check("Tiny Crossword direction switches",app.mini.entry>=app.mini.across)
	_click(mini,mini.hit_rect(&"new").get_center())
	_check("Tiny Crossword check",mini.checks)
	for i in 25-app.mini.grid.count("#"):
		_click(mini,mini.hit_rect(app.mini.grid[app.mini.cell]).get_center())
	_check("Tiny Crossword solved",app.mini.solved())
	var before: int = app.mini.value
	_check("Tiny Crossword offers Next once solved",mini._top_action()=="Next ›")
	_click(mini,mini.hit_rect(&"new").get_center())
	_check("Tiny Crossword Next brings up another crossword",not app.mini.solved() and not app.mini.in_progress() and app.mini.value!=before and app.mini.number==2 and mini._top_action()=="Check")
	app.queue_free()
	await process_frame


func _seed_core() -> void:
	_check("a seed is normalised", SharedSeed.normalize(" 123 456 ") == "123456")
	for invalid in ["", "G2-0000ABCD", "K7M-4QX", "k7m4qx", "0000ABCD", "hello", "12345a", "123 45", "1234567"]:
		_check("Reject invalid seed '%s'" % invalid, SharedSeed.normalize(invalid).is_empty())
	_check("a new seed is six digits, typed any way", SharedSeed.normalize("123456") == "123456" and SharedSeed.normalize(" 123 456 ") == "123456" and SharedSeed.normalize("123-456") == "123456" and SharedSeed.normalize("1 2 3-4 5 6") == "123456")
	_check("leading zeros are kept", SharedSeed.normalize("000000") == "000000" and SharedSeed.normalize("007 042") == "007042" and SharedSeed.number("007042") == 7042 and SharedSeed.number("999999") == 999999 and SharedSeed.number("000000") == 0)
	for invalid in ["12345", "1234567", "12 34", "12.3456", "123456!", "+12345", "١٢٣٤٥٦"]:
		_check("Reject invalid digit seed '%s'" % invalid, SharedSeed.normalize(invalid).is_empty())
	_check("a seed is shown in two groups", SharedSeed.display("012345") == "012 345")
	var made := {}
	for i in 30:
		var code := SharedSeed.generate()
		made[code] = true
		_check_quiet(code.length() == 6 and code.is_valid_int() and SharedSeed.normalize(code) == code)
	_check("generated seeds are six digits and vary", made.size() > 20 and _quiet_failed == 0)
	_check("a seed has a number", SharedSeed.number("012345") == 12345 and SharedSeed.number("999999") == 999999)
	_check("Sequence repeats across devices", SharedSeed.sequence(42, "mini", 1) == SharedSeed.sequence(42, "mini", 1))
	_check("Sequence advances", SharedSeed.sequence(42, "mini", 1) != SharedSeed.sequence(42, "mini", 0))
	_check("Sequence differs per game", SharedSeed.sequence(42, "tiles", 0) != SharedSeed.sequence(42, "word_guess", 0))
	# the state: first run, persistence, damaged and old files
	SeedState.save_path = _path + ".seed"
	DirAccess.remove_absolute(SeedState.save_path)
	var s := SeedState.restore()
	_check("a first run makes a seed and saves it", SharedSeed.normalize(s.code) == s.code and s.counts.is_empty() and FileAccess.file_exists(SeedState.save_path))
	_check("a restart keeps the seed", SeedState.restore().code == s.code)
	s.advance("word_guess")
	s.advance("word_guess")
	s.advance("mini")
	var back := SeedState.restore()
	_check("a restart keeps every game's counter", back.counts == {"word_guess": 2, "mini": 1} and back.count("sudoku") == 0 and back.count("word_guess") == 2)
	_check("the next puzzle follows the counter", s.value("word_guess") == SharedSeed.sequence(SharedSeed.number(s.code), "word_guess", 2) and s.value("tiles") == SharedSeed.sequence(SharedSeed.number(s.code), "tiles", 0) and s.value("word_guess") != s.value("mini"))
	_check("a seed is entered, and every counter starts over", s.set_code("001 234") and s.code == "001234" and s.counts.is_empty() and SeedState.restore().code == "001234" and SeedState.restore().counts.is_empty())
	s.advance("tiles")
	_check("a bad seed changes nothing", not s.set_code("G2-xyz") and not s.set_code("K7M-4QX") and not s.set_code("") and s.code == "001234" and s.count("tiles") == 1)
	s.generate()
	_check("a generated seed starts every counter over", SharedSeed.normalize(s.code) == s.code and s.counts.is_empty() and SeedState.restore().code == s.code)
	var junk := ["", "not a cfg [[[", "[1, 2]", char(1) + char(255) + "{", "[sequence]\nseed=7\ncounts=3\n", "[sequence]\nseed=\"G2-12\"\n", "[sequence]\nseed=[1]\ncounts=\"x\"\n"]
	for text: String in junk:
		var file := FileAccess.open(SeedState.save_path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var fresh := SeedState.restore()
		_check_quiet(SharedSeed.normalize(fresh.code) == fresh.code and fresh.counts.is_empty() and SeedState.restore().code == fresh.code)
	_check("a damaged seed file falls back to a fresh seed that is saved", _quiet_failed == 0)
	var file := FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=\"K7M-4QX\"\ncounts={\n\"word_guess\": 3\n}\n")
	file.close()
	var old := SeedState.restore()
	_check("an older letters seed is replaced by a fresh six-digit one", old.code.length() == 6 and old.code.is_valid_int() and old.counts.is_empty() and SeedState.restore().code == old.code)
	_quiet_failed = 0
	for older: String in ["123-456", " 123 456", "G2-00012345", "12345", "1234567"]:
		file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
		file.store_string("[sequence]\nseed=\"%s\"\ncounts={\n\"word_guess\": 3\n}\n" % older)
		file.close()
		var redone := SeedState.restore()
		var cfg := ConfigFile.new()
		cfg.load(SeedState.save_path)
		_check_quiet(redone.code.length() == 6 and redone.code.is_valid_int() and redone.counts.is_empty() and cfg.get_value("sequence", "seed", "") == redone.code)
	_check("a saved seed that is not exactly six digits (123-456 too) is replaced, counts cleared, and saved", _quiet_failed == 0)
	file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=123456\ncounts={\n\"word_guess\": 3\n}\n")
	file.close()
	_check("a seed saved as a six-digit number keeps its counts", SeedState.restore().code == "123456" and SeedState.restore().counts == {"word_guess": 3})
	file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=\"043981\"\ncounts={\n\"word_guess\": \"x\",\n\"nonsense\": 2,\n\"bee\": 2,\n\"tiles\": 2.5,\n\"mini\": 3\n}\n")
	file.close()
	_check("odd counters are dropped, good ones kept", SeedState.restore().counts == {"mini": 3})
	DirAccess.remove_absolute(SeedState.save_path)
	SeedState.save_path = ""
	# one seed, same puzzles: a fresh instance of each game agrees, and the next puzzle differs
	var a := SeedState.new()
	var b := SeedState.new()
	a.set_code("001234")
	b.set_code("001234")
	var next := SeedState.new()
	next.set_code("001234")
	for g in SharedSeed.GAMES:
		next.advance(g)
	for level in Puzzle.LEVELS:
		var x := Game.new()
		var y := Game.new()
		var z := Game.new()
		x.new_game(level, a.value("sudoku"))
		y.new_game(level, b.value("sudoku"))
		z.new_game(level, next.value("sudoku"))
		_check("Sudoku %s: the same seed gives the same unique puzzle, the next number another" % level, x.givens == y.givens and Puzzle.count_solutions(x.givens) == 1 and x.givens != z.givens)
	for deck in Words.TONES:
		var w := WordGuess.new()
		var w2 := WordGuess.new()
		var w3 := WordGuess.new()
		w.new_game(a.value("word_guess"))
		w2.new_game(b.value("word_guess"))
		w3.new_game(next.value("word_guess"))
		_check("Word Guess %s: same seed, same word; next number, another" % deck, w.answer == w2.answer and w.answer != w3.answer)
		var m := Mini.new()
		var m2 := Mini.new()
		var m3 := Mini.new()
		m.load_puzzle(a.value("mini"))
		m2.load_puzzle(b.value("mini"))
		m3.load_puzzle(next.value("mini"))
		_check("Tiny Crossword %s: same seed, same grid; next number, another" % deck, m.grid == m2.grid and m.grid != m3.grid)
	var t := Tiles.new()
	var u := Tiles.new()
	var v := Tiles.new()
	t.new_game("", a.value("tiles"))
	u.new_game("", b.value("tiles"))
	v.new_game("", next.value("tiles"))
	_check("2048: same seed, same start; next number, another", t.grid == u.grid and t.grid != v.grid)
	for dir in [Tiles.LEFT, Tiles.UP, Tiles.RIGHT, Tiles.DOWN, Tiles.LEFT]:
		t.move(dir)
		u.move(dir)
		_check_quiet(t.grid == u.grid)
	_check("2048: the same moves keep the same tiles", _quiet_failed == 0)
	Tiles.save_path = _path + ".seed"
	t.save()
	var restored := Tiles.restore()
	t.move(Tiles.UP)
	restored.move(Tiles.UP)
	_check("2048 resumes its random sequence", t.grid == restored.grid)
	DirAccess.remove_absolute(Tiles.save_path)
	Tiles.save_path = ""

# Puzzle `n` (1-based) of Word Guess and crossword `index` (0-based) as App deals them.
func _deal_word(w: WordGuess, code: String, n: int) -> void:
	w.new_game(SharedSeed.sequence(SharedSeed.number(code), "word_guess", n - 1), {"seed": code, "n": n})

func _deal_cross(m: Mini, number: int, index: int) -> void:
	m.load_puzzle(SharedSeed.sequence(number, "mini", index), index + 1, SharedSeed.deal(number, "mini", index, Mini.grid_count()))

var _quiet_failed := 0

# Counts a failure without printing every passing line; _check_quiet's total is read through _quiet_failed.
func _check_quiet(ok: bool) -> void:
	if not ok:
		_quiet_failed += 1

func _later() -> void:
	for i in 3:
		await process_frame

func _seed_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	_quiet_failed = 0
	var files := {}
	for name: String in ["seed", "game", "word_guess", "tiles", "mini"]:
		files[name] = OS.get_cache_dir().path_join("gamemind-%d-seeded-%s" % [OS.get_process_id(), name])
		DirAccess.remove_absolute(files[name])
	SeedState.save_path = files.seed
	Game.save_path = files.game
	WordGuess.save_path = files.word_guess
	Tiles.save_path = files.tiles
	Mini.save_path = files.mini
	var app := await _open()
	app.next_delay = 0.0
	var home: Control = app.get_node("HomeScreen")
	_check(where + "the first run has a seed and opens on the picker", _only(app, "HomeScreen") and SharedSeed.normalize(app.seeds.code) == app.seeds.code and FileAccess.file_exists(files.seed))
	# the seed screen
	var screen: Control = app.get_node("SeedScreen")
	_click(home, home.seed_rect().get_center())
	_check(where + "the picker's Seed button opens the Seed screen showing the seed", _only(app, "SeedScreen") and screen._seed.text == SharedSeed.display(app.seeds.code))
	var kept: String = app.seeds.code
	_check(where + "the empty field's button pastes", screen._go.text == "Paste")
	screen._set_paste("004217")
	_check(where + "with a seed in it, the button uses it", screen._go.text == "Use seed")
	screen._put("")
	_check(where + "four buttons: Games, Copy, New seed and the field's", screen.find_children("*", "Button", true, false).size() == 4)
	_check(where + "the seed field asks for the number pad", screen._field.virtual_keyboard_type == LineEdit.KEYBOARD_TYPE_NUMBER)
	screen._field.text = "k7m!"
	screen._field.text_changed.emit("k7m!")
	_check(where + "letters and symbols empty the field and say why", screen._field.text == "" and screen._message.text == screen.NOT_DIGITS)
	screen._field.text = "12 34\u0663"
	screen._field.text_changed.emit("12 34\u0663")
	_check(where + "a non-ASCII digit empties the field", screen._field.text == "")
	screen._field.text = "12 3-4"
	screen._field.text_changed.emit("12 3-4")
	_check(where + "the field keeps digits, spaces and dashes", screen._field.text == "12 3-4" and screen._message.text == "")
	_quiet_failed = 0
	for pasted: String in ["G2-12345ABC", "g2-0000abcd", "K7M-4QX", "Seed: 004 217"]:
		screen._set_paste(pasted)
		screen._use()
		_check_quiet(app.seeds.code == kept and screen._field.text == "" and screen._message.text != "")
	_check(where + "a pasted entry with letters is refused whole, never read as the digits left in it", _quiet_failed == 0)
	screen._set_paste("   004 - 217   ")
	_check(where + "a pasted seed is checked whole, before the field's length cuts it", screen._field.text == "004 - 217")
	screen._field.text = ""
	screen._field.text = "nope"
	screen._use()
	_check(where + "an invalid entry says so and changes nothing", app.seeds.code == kept and screen._message.text != "" and _only(app, "SeedScreen"))
	screen._field.text = " g2-0000abcd "
	screen._use()
	_check(where + "an older letters seed is refused", app.seeds.code == kept and screen._message.text != "" and _only(app, "SeedScreen"))
	screen._field.text = "004 217"
	screen._use()
	_check(where + "and the field is empty again, its button Paste", screen._field.text == "" and screen._go.text == "Paste")
	_check(where + "an entered seed becomes the seed", app.seeds.code == "004217" and screen._seed.text == "004 217" and app.seeds.counts.is_empty())
	screen._new()
	_check(where + "New seed makes another valid seed", app.seeds.code != "004217" and SharedSeed.normalize(app.seeds.code) == app.seeds.code and app.seeds.code.length() == 6 and screen._seed.text == SharedSeed.display(app.seeds.code))
	screen._copy()
	_check(where + "Copy puts the seed on the clipboard", DisplayServer.get_name() == "headless" or DisplayServer.clipboard_get() == app.seeds.code)
	_key(KEY_ESCAPE)
	_check(where + "Escape leaves the Seed screen", _only(app, "HomeScreen"))
	app._open_seed()
	screen._games.pressed.emit()
	_check(where + "so does ‹ Games", _only(app, "HomeScreen"))
	_click(home, home.seed_rect().get_center())
	# every game takes its puzzles from the seed
	app._set_seed("001234")
	var number := 1234
	var level := Game.new()
	level.new_game("Easy", SharedSeed.sequence(number, "sudoku", 0))
	var deck := WordGuess.new()
	_deal_word(deck, "001234", 1)
	var start := Tiles.new()
	start.new_game("", SharedSeed.sequence(number, "tiles", 0))
	var cross := Mini.new()
	_deal_cross(cross, number, 0)
	app._game_chosen("sudoku")
	_check(where + "Sudoku asks for a level first", _only(app, "LevelScreen"))
	app._level_chosen("Easy")
	for game: String in ["word_guess", "tiles", "mini"]:
		app._show(home)
		app._game_chosen(game)
	_check(where + "every game opens on puzzle 1 of the seed", app.game.givens == level.givens and app.word_guess.answer == deck.answer and app.tiles.grid == start.grid and app.mini.grid == cross.grid and app.mini.number == 1)
	_check(where + "each game counted one puzzle", app.seeds.counts == {"sudoku": 1, "word_guess": 1, "tiles": 1})
	# solving brings up the next puzzle of that game (the tame deck, the chosen level)
	var givens: PackedInt32Array = app.game.givens
	var solution := Puzzle.solve(givens)
	for i in 81:
		if app.game.grid[i] != solution[i]:
			app.game.place(i, solution[i])
	_check(where + "a solved Sudoku shows as solved first", app.game.solved())
	await _later()
	level.new_game("Easy", SharedSeed.sequence(number, "sudoku", 1))
	_check(where + "Sudoku brings up the next puzzle of the seed at the same level", not app.game.solved() and app.game.level == "Easy" and app.game.givens == level.givens and app.game.givens != givens and app.game.grid == app.game.givens and app.seeds.count("sudoku") == 2)
	var answer: String = app.word_guess.answer
	app.word_guess.guess(answer)
	var word: Control = app.get_node("WordGuessScreen")
	_check(where + "a solved Word Guess offers Next", app.word_guess.won() and word._top_action() == "Next ›")
	await _later()
	_deal_word(deck, "001234", 2)
	_check(where + "Word Guess brings up the next word of the seed", app.word_guess.answer == deck.answer and app.word_guess.answer != answer and app.word_guess.guesses.is_empty() and app.seeds.count("word_guess") == 2)
	app.tiles.grid.assign([2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 4, 2])
	app.tiles.changed.emit()
	_check(where + "a stuck 2048 is over", app.tiles.over())
	await _later()
	var tiles_screen: Control = app.get_node("TilesScreen")
	_check(where + "a stuck 2048 waits, offering Next", app.tiles.over() and app.seeds.count("tiles") == 1 and tiles_screen._top_action() == "Next ›")
	app._show(tiles_screen)
	_click(tiles_screen, tiles_screen.hit_rect(&"new").get_center())
	start.new_game("", SharedSeed.sequence(number, "tiles", 1))
	_check(where + "Next brings up the next start of the seed", app.tiles.grid == start.grid and app.tiles.score == 0 and not app.tiles.over() and app.seeds.count("tiles") == 2 and tiles_screen._top_action() == "New")
	app.tiles.score = 40
	app.tiles.grid[0] = 2048
	_check(where + "2048 reached offers Next without asking twice", tiles_screen._top_action() == "Next ›" and not tiles_screen._model_has_entries())
	var puzzle: int = app.mini.value
	app.mini.letters = app.mini.grid.replace("#", ".")
	app.mini.type_letter(".")
	_check(where + "a finished Tiny Crossword is solved", app.mini.solved())
	await _later()
	_deal_cross(cross, number, 1)
	_check(where + "Tiny Crossword brings up the next crossword of the seed", app.mini.value == cross.value and app.mini.value != puzzle and app.mini.grid == cross.grid and not app.mini.solved() and app.mini.number == 2 and app.seeds.count("mini") == 1)
	_check(where + "the games after solving are not left on a finished board", not app.word_guess.finished() and not app.tiles.over() and not app.game.solved() and not app.mini.solved())
	# a lost Word Guess keeps its answer until Next; Next deals now, and the pause then deals nothing more
	var lost: String = app.word_guess.answer
	var wrong := ""
	for candidate in Words.word_guess_answers():
		if candidate != lost:
			wrong = candidate
			break
	for i in WordGuess.TRIES:
		app.word_guess.guess(wrong)
	await _later()
	_check(where + "a lost Word Guess is kept on screen with Next offered", app.word_guess.lost() and app.word_guess.answer == lost and app.seeds.count("word_guess") == 2 and word._top_action() == "Next ›")
	app.word_guess.new_game(SharedSeed.sequence(number, "word_guess", 1))
	app.next_delay = 60.0
	var gone: String = app.word_guess.answer
	app.word_guess.guess(gone)
	app._show(app.get_node("WordGuessScreen"))
	_click(word, word.hit_rect(&"new").get_center())
	_deal_word(deck, "001234", 3)
	_check(where + "the Next button deals the next word at once", app.word_guess.answer == deck.answer and app.word_guess.answer != gone and app.seeds.count("word_guess") == 3)
	# a restart resumes the unsolved puzzles and moves on from the saved counters
	var sudoku_before: PackedInt32Array = app.game.givens
	app.mini.type_letter(app.mini.grid[app.mini.cell])
	app.game.save()
	app.mini.save()
	var counts: Dictionary = app.seeds.counts.duplicate()
	var seed_code: String = app.seeds.code
	var open_answer: String = app.word_guess.answer
	var mini_letters: String = app.mini.letters
	app.queue_free()
	await process_frame
	app = await _open()
	_check(where + "a restart opens on the picker with the same seed and counters", _only(app, "HomeScreen") and app.seeds.code == seed_code and app.seeds.counts == counts)
	_check(where + "a restart resumes each unsolved puzzle", app.game.givens == sudoku_before and app.word_guess.answer == open_answer and app.mini.letters == mini_letters and app.mini.value == cross.value and app.mini.number == 2)
	app._game_chosen("word_guess")
	_check(where + "opening a game in progress deals nothing", app.seeds.counts == counts and app.word_guess.answer == open_answer)
	app.next_delay = 0.0
	app.word_guess.guess(app.word_guess.answer)
	await _later()
	_deal_word(deck, "001234", 4)
	_check(where + "after a restart the next puzzle follows the saved counter", app.word_guess.answer == deck.answer and app.seeds.count("word_guess") == 4)
	# a solved game left unplayed is replaced on open, never shown dead
	app.next_delay = 60.0
	app.word_guess.guess(app.word_guess.answer)
	var done: String = app.word_guess.answer
	app._game_chosen("word_guess")
	_check(where + "opening a solved game brings up the next puzzle", app.word_guess.answer != done and not app.word_guess.finished() and app.seeds.count("word_guess") == 5)
	app.game.clear()
	app.game.new_game("Hard", SharedSeed.sequence(number, "sudoku", 9))
	for i in 81:
		if app.game.grid[i] != Puzzle.solve(app.game.givens)[i]:
			app.game.place(i, Puzzle.solve(app.game.givens)[i])
	app._game_chosen("sudoku")
	_check(where + "opening a solved Sudoku brings up the next one at its level", _only(app, "PlayScreen") and app.game.level == "Hard" and not app.game.solved())
	# a new seed restarts every game and every counter
	app._open_seed()
	var seed_screen: Control = app.get_node("SeedScreen")
	_check(where + "the Seed screen knows games are under way", seed_screen.busy)
	var old_seed: String = app.seeds.code
	seed_screen._new()
	_check(where + "changing the seed asks first while a game is under way", app.seeds.code == old_seed and seed_screen._message.text != "")
	seed_screen._new()
	_check(where + "pressing again changes it", app.seeds.code != old_seed)
	_check(where + "a new seed clears every game and counter", app.seeds.counts.is_empty() and not app.game.in_progress() and app.word_guess.answer == "" and app.tiles.grid.is_empty() and not app.mini.in_progress() and app.mini.number == 1)
	app._set_seed("001234")
	app._game_chosen("word_guess")
	_deal_word(deck, "001234", 1)
	_check(where + "entering the same seed again restarts its sequence", app.word_guess.answer == deck.answer and app.seeds.count("word_guess") == 1)
	app.queue_free()
	await process_frame
	for name: String in files:
		DirAccess.remove_absolute(files[name])
	SeedState.save_path = ""
	Game.save_path = ""
	WordGuess.save_path = ""
	Tiles.save_path = ""
	Mini.save_path = ""

# Nothing repeats until a whole list is dealt; a puzzle shows one clue per word; letters stay with their grid.
func _deal_core() -> void:
	var permuted := true
	var reopened := true
	for size: int in [1, 2, 5, 730]:
		for seed_value: int in [0, 1234, 999999]:
			var last := -1
			for lap in 4:
				var seen := {}
				for i in size:
					var got := SharedSeed.deal(seed_value, "t", lap * size + i, size)
					permuted = permuted and got >= 0 and got < size
					seen[got] = true
					if i == 0 and size > 2:
						reopened = reopened and got != last
					last = got
				permuted = permuted and seen.size() == size
	_check("deal: every lap holds every entry once", permuted)
	_check("deal: no lap opens with the entry the last one closed on", reopened)
	var run := func(seed_value: int) -> Array: return range(1500).map(func(i: int) -> int: return SharedSeed.deal(seed_value, "t", i, 730))
	_check("deal: a seed repeats its order, another has its own", run.call(1) == run.call(1) and run.call(1) != run.call(2))
	_check("deal: an empty deck deals 0", SharedSeed.deal(1, "t", 3, 0) == 0)
	var began := Time.get_ticks_msec()
	_check("deal: a counter far past any real one still deals a word, at once", WordGuess.dealt_answer("001234", 2000000000) in Words.word_guess_answers() and WordGuess.dealt_answer("001234", 0) in Words.word_guess_answers() and Time.get_ticks_msec() - began < 5000)
	# Word Guess through new_game, as App deals it. An edition may deal from more than one pool (the puzzle's roll
	# picks it): every lap of a pool holds each of its words once.
	var pools: Array = []  # the different answer lists
	for roll in 5:
		var list := Array(Words.word_guess_answers(roll))
		if list not in pools:
			pools.append(list)
	var total := Words.word_guess_answers().size()
	var w := WordGuess.new()
	var runs: Array = pools.map(func(_p: Array) -> Array: return [])  # each pool's dealt answers, in order
	var order: Array[String] = []
	for n in range(1, total + 1):
		_deal_word(w, "001234", n)
		order.append(w.answer)
		var roll := SharedSeed.pick(5, SharedSeed.random(SharedSeed.sequence(SharedSeed.number("001234"), "word_guess", n - 1)))
		runs[pools.find(Array(Words.word_guess_answers(roll)))].append(w.answer)
	var once := true
	for k in pools.size():
		var width: int = pools[k].size()
		for at in range(0, runs[k].size(), width):
			var part: Array = runs[k].slice(at, at + width)
			var met := {}
			for a: String in part:
				met[a] = true
			once = once and met.size() == part.size()
	var same := true
	for n: int in [1, 2, total / 2, total]:
		_deal_word(w, "001234", n)
		same = same and w.answer == order[n - 1] and WordGuess.dealt_answer("001234", n) == order[n - 1]
	_check("Word Guess: every answer of a pool comes once before any repeats (%d answers, %d pools)" % [total, pools.size()], once and order.size() == total and runs.all(func(r: Array) -> bool: return not r.is_empty()))
	_check("Word Guess: the same seed deals the same order", same)
	# Tiny Crossword
	var m := Mini.new()
	var grids := {}
	for i in Mini.grid_count():
		_deal_cross(m, 1234, i)
		grids[m.grid] = true
	_check("Tiny Crossword: every grid comes once before any repeats", grids.size() == Mini.grid_count() and grids.size() >= 730)
	# Clue options
	_check("clues: alternatives are split", Mini.split_line("core Apple’s center | The heart of the matter") == ["core", PackedStringArray(["Apple’s center", "The heart of the matter"])])
	_check("clues: \"!\" is dropped from any alternative", Mini.split_line("core !First | !Second") == ["core", PackedStringArray(["First", "Second"])])
	_check("clues: a plain line has one clue", Mini.split_line("core Apple’s center") == ["core", PackedStringArray(["Apple’s center"])])
	m.load_puzzle(15)
	var word := ""
	for i in m.cells(0):
		word += m.grid[i]
	var kept: PackedStringArray = Mini.options[word]
	Mini.options[word] = PackedStringArray(["one", "two", "three"])
	var shown := m.clue()
	var again := Mini.new()
	again.load_puzzle(15)
	_check("clues: a puzzle shows one of the word's clues, the same when loaded again", shown in Mini.options[word] and again.clue() == shown)
	var every := {}
	for v in 3:
		again.value = v
		every[again.clue_for(word)] = true
	_check("clues: other puzzles show the other clues", every.size() == 3)
	Mini.options[word] = kept
	# Saved letters belong to a grid.
	Mini.save_path = _path + ".deal"
	DirAccess.remove_absolute(Mini.save_path)
	m.load_puzzle(15, 1, 3)
	var first := m.starts[0]
	m.type_letter(m.grid[first])
	var typed := m.letters
	m.load_puzzle(15, 1, 3)
	_check("saved letters are restored for the same grid", m.letters == typed and m.in_progress())
	m.load_puzzle(15, 1, 4)
	_check("saved letters are dropped when the grid differs", m.letters == ".".repeat(25))
	DirAccess.remove_absolute(Mini.save_path)
	Mini.save_path = ""

# --- screen size ---

func _union(rects: Array) -> Rect2:
	var out: Rect2 = rects[0]
	for r: Rect2 in rects:
		out = out.merge(r)
	return out

func _overlaps(a: Array, b: Array) -> bool:
	for r: Rect2 in a:
		for q: Rect2 in b:
			if r.intersects(q):
				return true
	return false

# Every screen uses the window it gets: boards and pieces grow with the limiting side, nothing leaves the window or
# overlaps, and buttons keep their touch height. The window is resized after opening (App sets a desktop minimum).
func _fit_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	var app := await _open()
	root.min_size = Vector2i.ZERO
	root.size = size
	await process_frame
	var window := Rect2(Vector2.ZERO, Vector2(size)).grow(0.5)
	var short := minf(size.x, size.y)
	var touch := 2.2 * Style.px(app, &"label") - 0.5
	# Text never shrinks under 15 points, so in the smallest desktop windows (320x400 points) it takes a larger share
	# and the pieces a smaller one.
	var least := Style.unit(Vector2(size)) <= 15 * Style.scale() + 0.01 and size.x < size.y
	var home: Control = app.get_node("HomeScreen")
	var picker: Array = home.button_rects() + [home.seed_rect()]
	var all := _union(picker)
	_check(where + "the picker fits and fills the limiting side (rows %.0f, touch %.0f, %s)" % [home.button_rects()[0].size.y, touch, all], window.encloses(all) and maxf(all.size.x / size.x, all.size.y / size.y) >= 0.7 and home.button_rects()[0].size.y >= touch)
	var rows: Array = home.button_rects()
	_check(where + "the games and seed never overlap", not _overlaps(rows, [home.seed_rect()]) and not _overlaps(rows.slice(0, 2), rows.slice(2)) and not rows[0].intersects(rows[1]))
	if size.x >= 1.25 * size.y:
		_check(where + "a wide picker takes most of the width (two columns, %.0f%%)" % (100 * _union(rows).size.x / size.x), _union(rows).size.x >= 0.75 * size.x)
	var target := 44 * Style.scale() - 0.5
	_check(where + "the seed button keeps its touch height (%.0f)" % home.seed_rect().size.y, home.seed_rect().size.y >= target)
	var mark: Rect2 = home.signature_rect()
	_check(where + "SC has its own touch target clear of games and Info", window.encloses(mark) and mark.size.x >= 44 * Style.scale() and not _overlaps([mark], picker) and not mark.intersects(home.info_rect()))
	var info: Rect2 = home.info_rect()
	_check(where + "the info button fits the window, keeps most of its touch size and overlaps no game or seed button (%s)" % info, window.encloses(info) and info.size.x >= 0.75 * target and info.size.y >= 0.75 * target and not _overlaps(rows + [home.seed_rect()], [info]))
	home.asking = "word_guess"
	var dialog: Array = home.dialog_rects()
	_check(where + "the quit window fits and its buttons keep their touch height", window.encloses(dialog[0]) and dialog[0].encloses(dialog[1]) and dialog[0].encloses(dialog[2]) and dialog[1].size.y >= touch and not dialog[1].intersects(dialog[2]))
	home.asking = ""
	app._game_chosen("sudoku")
	var level: Control = app.get_node("LevelScreen")
	all = _union(level.button_rects())
	_check(where + "the level buttons fit and fill", window.encloses(all) and (all.size.y >= 0.45 * size.y or all.size.x >= 0.75 * size.x) and level.button_rects()[0].size.y >= touch)
	app._level_chosen("Easy")
	var play: Control = app.get_node("PlayScreen")
	var views: Array = []
	for name in ["TopBar", "Board", "Keypad"]:
		var v: Control = play.get_node(name)
		views.append(Rect2(v.global_position, v.size))
	var keys: Array = play.get_node("Keypad").key_rects()
	_check(where + "the Sudoku board takes most of the short side, its keys stay large", window.encloses(_union(views)) and views[1].size.x >= 0.7 * short and keys[0].size.y >= 0.75 * touch and keys[0].size.x >= 0.06 * short)
	app._show(level)
	all = _union(level.button_rects())
	var heading := Style.px(level, &"heading")
	_check(where + "with Continue, the level title sits under the bar and above the buttons", window.encloses(all) and level.title_y() - 0.5 * heading >= level.back_rect().end.y and level.title_y() + 0.5 * heading <= all.position.y and level.button_rects()[1].size.y >= 0.9 * touch)
	var ws: Control = app.get_node("WordGuessScreen")
	app._game_chosen("word_guess")
	var kb: Rect2 = ws.keyboard_rect()
	var tiles: Array = ws._tiles
	var board := _union(tiles)
	var key: Vector2 = ws.key_size(true)
	_check(where + "stacked Word Guess keys are a tenth of the window tall, or 44 points (%s)" % key, ws.wide() or key.y >= minf(minf(0.1 * size.y, 1.5 * key.x), 44 * Style.scale()) - 0.5)
	_check(where + "Word Guess tiles grow with the window, beside or above the keyboard (tile %.0f, uses %s)" % [tiles[0].size.x, board.merge(kb).size], window.encloses(board.merge(kb)) and tiles[0].size.x >= short / (14 if ws.wide() else 12) and not board.intersects(kb) and kb.position.y > ws.bar_height() and maxf(board.merge(kb).size.x / size.x, board.merge(kb).size.y / size.y) >= 0.75)
	var ts: Control = app.get_node("TilesScreen")
	app._game_chosen("tiles")
	var square: Rect2 = ts.board_rect()
	_check(where + "the 2048 board takes most of the short side (%.0f)" % square.size.x, window.encloses(square.merge(ts._score_box).merge(ts._best_box)) and square.size.x >= 0.7 * short and not _overlaps([square], [ts._score_box, ts._best_box]) and square.position.y > ts.bar_height())
	var ms: Control = app.get_node("MiniScreen")
	app._game_chosen("mini")
	kb = ms.keyboard_rect()
	var grid := Rect2(ms._origin, Vector2.ONE * ms._side)
	_check(where + "the Tiny Crossword grid grows with the window, clear of the clue and keyboard (%s, clue %s, keys %s)" % [grid, ms._clue, kb], window.encloses(grid.merge(ms._clue).merge(kb)) and grid.size.x >= (0.42 if least else 0.5 if size.x >= 1.6 * size.y else 0.55) * short and not _overlaps([grid, ms._clue], [kb]) and not grid.intersects(ms._clue) and grid.position.y > ms.bar_height())
	await _history_fit(app, where, window, touch)
	app._open_seed()
	await process_frame
	await process_frame
	var column: Control = app.get_node("SeedScreen").find_children("*", "VBoxContainer", true, false)[0]
	var games: Rect2 = app.get_node("SeedScreen")._games.get_global_rect()
	_check(where + "the Seed screen fits without scrolling, clear of ‹ Games (%s under %.0f)" % [column.get_global_rect(), games.end.y], window.encloses(column.get_global_rect()) and column.global_position.y >= games.end.y - 0.5)
	app.queue_free()
	await process_frame

# Tap to share: the seed is offered on the picker and the Seed screen only, and one that arrives waits for the player, as a typed one does.
func _tap_ui(size: Vector2i) -> void:
	var where := "tap at %dx%d: " % [size.x, size.y]
	_check(where + "off anywhere but on an iPhone", not TapShare.available() and TapShare.take() == "")
	var folder := OS.get_cache_dir().path_join("gamemind-test-tap")
	DirAccess.make_dir_recursive_absolute(folder)
	var offer := folder.path_join(TapShare.OFFER)
	var received := folder.path_join(TapShare.RECEIVED)
	var arrive := func(text: String) -> void:
		var file := FileAccess.open(received, FileAccess.WRITE)
		file.store_string(text)
		file.close()
	TapShare.folder = folder
	arrive.call("004217")
	TapShare.offer("999999")  # left behind by a killed app
	root.size = size
	var app := await _open()
	var screen: Control = app.get_node("SeedScreen")
	var kept: String = app.seeds.code
	_check(where + "a seed that opened the app waits on the Seed screen", _only(app, "SeedScreen") and screen._field.text == "004 217" and app.seeds.code == kept and not FileAccess.file_exists(received))
	_check(where + "the screen's own seed is offered, not an old one", FileAccess.get_file_as_string(offer) == kept)
	_check(where + "the Seed screen says how to tap", screen._help.text.ends_with(screen.TAP_HELP))
	screen._use()
	_check(where + "Use seed takes it, and then offers it", app.seeds.code == "004217" and FileAccess.get_file_as_string(offer) == "004217")
	app._show(app.get_node("HomeScreen"))
	_check(where + "the picker offers it too", FileAccess.get_file_as_string(offer) == "004217")
	app._game_chosen("word_guess")
	_check(where + "nothing is offered in a game", not FileAccess.file_exists(offer))
	app._show(app.get_node("LicencesScreen"))
	_check(where + "nor on the info screen", not FileAccess.file_exists(offer))
	app._show(app.get_node("WordGuessScreen"))
	app.word_guess.guess(Words.word_guess_answers()[0 if app.word_guess.answer != Words.word_guess_answers()[0] else 1])
	arrive.call("123456")
	await create_timer(0.8).timeout  # nothing tells the app: it looks
	_check(where + "a seed that comes during a game opens the Seed screen", _only(app, "SeedScreen") and screen.busy and screen._field.text == "123 456")
	screen._use()
	_check(where + "with a game under way it asks first", app.seeds.code == "004217" and screen._message.text.contains("again"))
	screen._use()
	_check(where + "and a second press takes it", app.seeds.code == "123456" and app.word_guess.answer == "")
	arrive.call("123456")
	app._take_tapped()
	_check(where + "the seed it already has changes nothing", screen._field.text == "" and screen._message.text.contains("already"))
	app._show(app.get_node("HomeScreen"))
	for bad: String in ["", "12345", "1234567", "G2-12345ABC"]:
		arrive.call(bad)
		app._take_tapped()
		_check(where + "'%s' is no seed: dropped, nothing opens" % bad, _only(app, "HomeScreen") and app.seeds.code == "123456" and not FileAccess.file_exists(received))
	app.queue_free()
	await process_frame
	TapShare.offer("")
	TapShare.folder = ""
	DirAccess.remove_absolute(folder)

# Smallest side of the smallest letter key laid out on `screen`.
func _least_key(screen: Control) -> float:
	var least := INF
	for h: Array in screen._key_hits:
		least = minf(least, minf(h[0].size.x, h[0].size.y))
	return least

# What must hold at every window size, the smallest desktop window (320x400 points) and near-square ones included:
# keys beside a board are never squeezed under the stacked keys and 48 points, the Mini clue and its arrows stay clear
# of the grid and keys, Sudoku's landscape keypad takes the spare width and shows whole labels, and the Seed screen
# fits unscrolled with a message showing.
func _edges_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	var app := await _open()
	root.min_size = Vector2i.ZERO
	root.size = size
	await process_frame
	var window := Rect2(Vector2.ZERO, Vector2(size)).grow(0.5)
	for name in ["word_guess", "mini"]:
		app._game_chosen(name)
		var screen: Control = app.get_node("WordGuessScreen" if name == "word_guess" else "MiniScreen")
		var kb: Rect2 = screen.keyboard_rect()
		var stacked: Vector2 = screen.key_size(name == "word_guess")
		var least := _least_key(screen)
		_check(where + "%s keys beside the board are as large as stacked ones or 48 points (%s, %.0f px)" % [name, "beside" if screen.wide() else "stacked", least],
			window.encloses(kb) and (not screen.wide() or least >= minf(0.9 * minf(stacked.x, stacked.y), 48 * Style.scale())))
	var ms: Control = app.get_node("MiniScreen")
	var kb: Rect2 = ms.keyboard_rect()
	var grid := Rect2(ms._origin, Vector2.ONE * ms._side)
	_check(where + "beside the keys in a desktop window, the Mini squares are no smaller than a key (%.0f, %.0f px)" % [ms._side / 5, _least_key(ms)], not ms.wide() or size.y < 600 or ms._side / 5 >= 0.95 * _least_key(ms))
	var arrows: Array = [ms._hits[-2][0], ms._hits[-1][0]]
	var keys: Array = []
	for h: Array in ms._key_hits:
		keys.append(h[0])
	_check(where + "the Mini clue and its arrows stay clear of the grid and the keys", window.encloses(grid.merge(ms._clue)) and not grid.intersects(ms._clue) and not _overlaps([ms._clue] + arrows, keys) and not ms._clue.intersects(kb) and grid.position.y > ms.bar_height())
	app._game_chosen("sudoku")
	app._level_chosen("Easy")
	var play: Control = app.get_node("PlayScreen")
	var board: Control = play.get_node("Board")
	var pad: Control = play.get_node("Keypad")
	var rects: Array = pad.key_rects()
	var whole := true
	for k in range(9, 12):
		var px: float = pad.label_px(k)
		whole = whole and Style.strong_width(pad.label(k), px) <= 0.88 * rects[k].size.x + 0.5 and px >= 0.6 * Style.px(pad, &"label")
	_check(where + "the Sudoku action keys show whole labels", whole)
	var used := Rect2(board.global_position, board.size).merge(Rect2(pad.global_position, pad.size))
	var landscape: bool = size.x >= 1.6 * size.y
	_check(where + "Sudoku's board and keypad fill the window, and a landscape keypad takes the spare width", window.encloses(used) and (used.size.x >= 0.65 * size.x or used.size.y >= 0.75 * size.y) and (not landscape or minf(rects[0].size.x, rects[0].size.y) >= 0.18 * minf(size.x, size.y)))
	app._open_seed()
	var seed_screen: Control = app.get_node("SeedScreen")
	seed_screen._say("That is not a seed. A seed is six digits, such as 123 456.")
	await process_frame
	await process_frame
	var column: Control = seed_screen.find_children("*", "VBoxContainer", true, false)[0]
	_check(where + "the Seed screen keeps clear of ‹ Games", column.global_position.y >= seed_screen._games.get_global_rect().end.y - 0.5)
	_check(where + "the Seed screen fits unscrolled with a message showing", window.encloses(Rect2(column.global_position, column.size)) and seed_screen._message.visible)
	app.queue_free()
	await process_frame

# Mid-game resizes (phone both ways, the smallest window, desktop, TV): every tap still lands on what is drawn.
func _resize_ui() -> void:
	var chain := [Vector2i(390, 844), Vector2i(1280, 800), Vector2i(844, 390), Vector2i(320, 400), Vector2i(1920, 1080),
		Vector2i(768, 1024), Vector2i(1000, 900), Vector2i(700, 500), Vector2i(2560, 1080), Vector2i(667, 375)]
	var app := await _open()
	root.min_size = Vector2i.ZERO
	var ws: Control = app.get_node("WordGuessScreen")
	var ms: Control = app.get_node("MiniScreen")
	var play: Control = app.get_node("PlayScreen")
	var landed := {"Word Guess keys": 0, "Mini squares and keys": 0, "Sudoku squares and keys": 0}
	for size: Vector2i in chain:
		root.size = size
		app._game_chosen("word_guess")
		await process_frame
		ws.typed = ""
		for c in "qazmp":
			_click(ws, ws.hit_rect(c).get_center())
		_click(ws, ws.hit_rect(&"delete").get_center())
		if ws.typed == "qazm":
			landed["Word Guess keys"] += 1
		ws.typed = ""
		app._game_chosen("mini")
		await process_frame
		var cell := -1
		for i in 25:
			if app.mini.grid[i] != "#" and i != app.mini.cell:
				cell = i
				break
		_click(ms, ms._square(cell).get_center())
		var before: String = app.mini.letters
		_click(ms, ms.hit_rect("x" if app.mini.letters[cell] != "x" else "k").get_center())
		if app.mini.letters != before:
			landed["Mini squares and keys"] += 1
		app._game_chosen("sudoku")
		app._level_chosen("Easy")
		await process_frame
		var g: Game = app.game
		var free := -1
		for i in 81:
			if g.givens[i] == 0 and g.grid[i] == 0:
				free = i
				break
		var board: Control = play.get_node("Board")
		var pad: Control = play.get_node("Keypad")
		var c := board.size.x / 9
		_click(board, Vector2((free % 9 + 0.5) * c, (free / 9 + 0.5) * c))
		_click(pad, pad.key_rects()[4].get_center())
		if g.grid[free] == 5:
			landed["Sudoku squares and keys"] += 1
		g.erase(free)
		app._show(app.get_node("HomeScreen"))
	for what: String in landed:
		_check("after %d mid-game resizes, %s still land (%d)" % [chain.size(), what, landed[what]], landed[what] == chain.size())
	app.queue_free()
	await process_frame

# --- history of solved puzzles ---

## Plays a Sudoku to the end through place(): every blank cell gets its solution digit.
func _solve_sudoku(g: Game) -> void:
	var solution := Puzzle.solve(g.givens)
	for i in 81:
		if g.grid[i] != solution[i]:
			g.place(i, solution[i])

## Plays a game of 2048 with a fixed cycle of moves until no move is left.
func _play_out(t: Tiles) -> void:
	var dirs := [Tiles.LEFT, Tiles.DOWN, Tiles.RIGHT, Tiles.UP]
	var n := 0
	while not t.over() and n < 20000:
		var moved := false
		for k in 4:
			moved = t.move(dirs[(n + k) % 4]) or moved
			if moved:
				break
		n += 1

## Types a whole crossword into `m`.
func _solve_mini(m: Mini) -> void:
	for i in 25:
		if m.grid[i] != "#":
			m.select(i)
			m.type_letter(m.grid[i])

func _history_core() -> void:
	var origin := {"seed": "123456", "n": 7}
	# Sudoku
	var g := Game.new()
	g.new_game("Easy", 11, origin)
	_check("history: a new Sudoku starts with no history", g.history.is_empty())
	var cell := g.givens.find(0)
	g.place(cell, 1)
	_check("history: a Sudoku in progress is not in history", g.history.is_empty())
	g.undo()
	_solve_sudoku(g)
	var e: Dictionary = g.history[-1] if not g.history.is_empty() else {}
	_check("history: a solved Sudoku is saved with its grid, level, state and origin", g.history.size() == 1 and e["state"] == "solved" and e["grid"] == e["solution"] and e["level"] == "Easy" and e["origin"] == origin and e["givens"] == History.digits(g.givens) and e["ended"] >= e["started"] and e["started"] > 0)
	g.undo()
	_solve_sudoku(g)
	_check("history: undoing and solving again does not add the puzzle twice", g.history.size() == 1)
	g.new_game("Medium", 12, origin)
	_check("history: dealing the next puzzle after a solved one adds nothing", g.history.size() == 1)
	var givens := g.givens
	g.place(g.givens.find(0), 1)
	g.new_game("Hard", 13, origin)
	e = g.history[-1]
	_check("history: a Sudoku dropped with entries is kept as given up, with its answer", g.history.size() == 2 and e["state"] == "gave_up" and e["level"] == "Medium" and e["givens"] == History.digits(givens) and e["solution"] == History.digits(Puzzle.solve(givens)) and e["grid"] != e["solution"])
	g.new_game("Easy", 14, origin)
	_check("history: an untouched puzzle dropped is not kept", g.history.size() == 2)
	# Word Guess
	var w := WordGuess.new()
	w.new_game(21, origin)
	var wrong := ""
	for a in Words.word_guess_answers():
		if a != w.answer:
			wrong = a
			break
	w.guess(wrong)
	_check("history: a Word Guess in progress is not in history", w.history.is_empty())
	var answer := w.answer
	w.guess(answer)
	e = w.history[-1] if not w.history.is_empty() else {}
	_check("history: a won Word Guess keeps the answer and the guesses", w.history.size() == 1 and e["state"] == "won" and e["answer"] == answer and e["guesses"] == [wrong, answer] and e["tone"] == Edition.TONE and e["origin"] == origin)
	w.new_game(22, origin)
	answer = w.answer
	for i in 6:
		w.guess(wrong if wrong != answer else Words.word_guess_answers()[0])
	_check("history: a lost Word Guess is kept as not solved", w.history.size() == 2 and w.history[-1]["state"] == "lost" and w.history[-1]["answer"] == answer and w.history[-1]["guesses"].size() == 6)
	w.new_game(23, origin)
	w.guess(Words.word_guess_answers()[0] if Words.word_guess_answers()[0] != w.answer else Words.word_guess_answers()[1])
	w.new_game(24, origin)
	_check("history: a Word Guess dropped after a guess is kept as given up", w.history.size() == 3 and w.history[-1]["state"] == "gave_up" and w.history[-1]["tone"] == Edition.TONE and w.history[-1]["guesses"].size() == 1)
	w.clear()
	_check("history: clearing an untouched Word Guess adds nothing", w.history.size() == 3)
	# 2048
	var t := Tiles.new()
	t.new_game("", 41, origin)
	_check("history: 2048 in progress is not in history", t.history.is_empty())
	_play_out(t)
	e = t.history[-1] if not t.history.is_empty() else {}
	_check("history: a finished 2048 keeps its board and score", t.over() and t.history.size() == 1 and e["state"] == "over" and e["grid"] == Array(t.grid) and e["score"] == t.score and e["top"] == t.top() and e["origin"] == origin)
	t.new_game("", 42, origin)
	t.grid.assign([2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	t.move(Tiles.LEFT)
	t.new_game("", 43, origin)
	_check("history: 2048 dropped with a score is kept as ended early", t.history.size() == 2 and t.history[-1]["state"] == "gave_up" and t.history[-1]["score"] == 4)
	t.new_game("", 44, origin)
	t.new_game("", 45, origin)
	_check("history: an untouched 2048 dropped is not kept", t.history.size() == 2)
	# Tiny Crossword
	var m := Mini.new()
	m.seed_code = "123456"
	m.load_puzzle(15, 4)
	m.type_letter(m.grid[0])
	_check("history: a Tiny Crossword in progress is not in history", m.history.is_empty())
	_solve_mini(m)
	e = m.history[-1] if not m.history.is_empty() else {}
	_check("history: a solved Tiny Crossword keeps its grid, deck and number", m.solved() and m.history.size() == 1 and e["state"] == "solved" and e["grid"] == m.grid and e["tone"] == Edition.TONE and e["origin"] == {"seed": "123456", "n": 4} and e["started"] > 0)
	m.type_letter("a")
	m.select(0)
	m.type_letter(m.grid[0])
	_check("history: typing on a solved Tiny Crossword adds nothing", m.history.size() == 1)
	_history_replay()
	_history_saves()

# A puzzle dealt again (the same seed entered again, a grid that comes round) is the one being played: its old entry,
# which holds the answer, stays out of the shown history until it ends again.
func _history_replay() -> void:
	var origin := {"seed": "123456", "n": 1}
	var g := Game.new()
	g.new_game("Medium", 31, origin)
	g.place(g.givens.find(0), 1)
	g.clear()
	_check("history: a Sudoku dropped by a seed change is kept as given up and shown", g.history.size() == 1 and g.history[-1]["state"] == "gave_up" and g.shown_history().size() == 1)
	g.new_game("Medium", 31, origin)
	_check("history: the same Sudoku dealt again hides its given-up entry while it is played", g.history.size() == 1 and g.shown_history().is_empty())
	_solve_sudoku(g)
	_check("history: once solved, both of its entries show", g.shown_history().size() == 2)
	var w := WordGuess.new()
	w.new_game(31, origin)
	var answer := w.answer
	w.guess(Words.word_guess_answers()[0] if Words.word_guess_answers()[0] != answer else Words.word_guess_answers()[1])
	w.clear()
	w.new_game(31, origin)
	_check("history: the same Word Guess dealt again hides the entry with its answer", w.answer == answer and w.history.size() == 1 and w.history[-1]["answer"] == answer and w.shown_history().is_empty())
	w.new_game(32, {"seed": "123456", "n": 2})
	_check("history: an untouched replay dropped shows the old entry again", w.shown_history().size() == 1)
	var t := Tiles.new()
	t.new_game("", 31, origin)
	t.grid.assign([2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	t.move(Tiles.LEFT)
	t.clear()
	t.new_game("", 31, origin)
	_check("history: 2048 shows every ended game (a board hides no answer)", t.shown_history().size() == 1)
	var m := Mini.new()
	m.seed_code = "123456"
	m.load_puzzle(15, 4)
	_solve_mini(m)
	m.load_puzzle(15, 9)
	_check("history: a solved crossword whose grid comes round again is hidden while that grid is played", m.history.size() == 1 and not m.solved() and m.shown_history().is_empty())
	m.load_puzzle(16, 10)
	_check("history: it shows again once another crossword is up", m.grid != m.history[-1]["grid"] and m.shown_history().size() == 1)

# Round trips through the saves, old saves, damaged history and the cap.
func _history_saves() -> void:
	var origin := {"seed": "123456", "n": 7}
	# Round trip: each model saves its history and restores it.
	Game.save_path = _path + ".hg"
	WordGuess.save_path = _path + ".hw"
	Tiles.save_path = _path + ".ht"
	Mini.save_path = _path + ".hm"
	var g := Game.new()
	g.new_game("Easy", 11, origin)
	_solve_sudoku(g)
	g.new_game("Easy", 12, origin)
	var w := WordGuess.new()
	w.new_game(21, origin)
	w.guess(w.answer)
	w.new_game(22, origin)
	var t := Tiles.new()
	t.new_game("", 41, origin)
	_play_out(t)
	var m := Mini.new()
	m.seed_code = "123456"
	m.load_puzzle(5, 3)
	_solve_mini(m)
	_check("history: every game saves its history and restores it", Game.restore().history == g.history and WordGuess.restore().history == w.history and Tiles.restore().history == t.history and _mini_history_back() == m.history and not g.history.is_empty() and not m.history.is_empty())
	var back := WordGuess.restore()
	_check("history: a restored Word Guess goes on with its puzzle and adds no copy of it", back.answer == w.answer and back.origin == origin and back.history.size() == 1 and back.started == w.started)
	var won := WordGuess.new()
	won.new_game(5, origin)
	won.guess(won.answer)
	won.save()
	var again := WordGuess.restore()
	again.guess("zzzzz")
	_check("history: a finished puzzle restored is not logged a second time", again.history.size() == 1 and WordGuess.restore().history.size() == 1)
	# Mini: a new seed wipes the letters but keeps the history.
	Mini.wipe()
	_check("history: a new seed wipes Tiny Crossword letters but keeps its history", _mini_history_back() == m.history and not FileAccess.get_file_as_string(Mini.save_path).contains("letters"))
	# Old saves carry no history and load as an empty list.
	var legacy := {
		Game.save_path: {"level": "Easy", "givens": Array(g.givens), "grid": Array(g.grid), "notes": Array(g.notes)},
		WordGuess.save_path: {"tone": Edition.TONE, "answer": "crane", "guesses": ["slate"]},
		Tiles.save_path: {"grid": [2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "score": 4, "best": 8},
	}
	for path: String in legacy:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(legacy[path]))
		file.close()
	var old_game := Game.restore()
	var old_word_guess := WordGuess.restore()
	var old_tiles := Tiles.restore()
	_check("history: old saves without history load with an empty history", old_game.history.is_empty() and not old_game.givens.is_empty() and old_word_guess.history.is_empty() and old_word_guess.answer == "crane" and old_tiles.history.is_empty() and old_tiles.score == 4)
	_check("history: an old save still has no origin or start time", old_word_guess.origin.is_empty() and old_word_guess.started == 0)
	var file := FileAccess.open(Mini.save_path, FileAccess.WRITE)
	file.store_string("[%s]\npuzzle=15\nletters=\"%s\"\n" % [Edition.TONE, ".".repeat(25)])
	file.close()
	var old_mini := Mini.new()
	old_mini.load_puzzle(15, 2)
	_check("history: an old Tiny Crossword save without history loads with an empty history", old_mini.history.is_empty())
	# Damaged history: bad entries are dropped, the live puzzle loads.
	var good := WordGuess.restore()
	good.new_game(5, origin)
	good.guess(good.answer)
	good.new_game(6, origin)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(WordGuess.save_path))
	var bad: Array = [5, "x", {"state": "won"}, {"state": "won", "ended": 1, "started": 0, "origin": {}, "tone": "tame", "answer": "toolong", "guesses": []}]
	saved["history"] = bad + saved["history"]
	file = FileAccess.open(WordGuess.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var tough := WordGuess.restore()
	_check("history: damaged history entries are dropped and the rest loads", tough.history.size() == good.history.size() and good.history.size() == 2 and tough.answer == good.answer)
	saved["history"] = "nonsense"
	file = FileAccess.open(WordGuess.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	_check("history: a history that is not a list loads as empty", WordGuess.restore().history.is_empty() and WordGuess.restore().answer == good.answer)
	# The cap: only the newest History.CAP puzzles are kept, by play and on load.
	var capped := WordGuess.new()
	var first := ""
	var last := ""
	for n in History.CAP + 5:
		capped.new_game(n, origin)
		if n == 5:
			first = capped.answer
		last = capped.answer
		capped.guess(capped.answer)
	capped.new_game(999, origin)
	_check("history: it is capped at %d, newest kept" % History.CAP, capped.history.size() == History.CAP and capped.history[-1]["answer"] == last and capped.history[0]["answer"] != "" and capped.history[0]["origin"]["n"] == 7 and capped.history[0]["guesses"].size() == 1)
	var long := []
	for n in History.CAP + 30:
		var entry := History.stamp("won", 0, origin)
		entry["tone"] = "tame"
		entry["answer"] = "crane"
		entry["guesses"] = ["crane"]
		entry["origin"] = {"seed": "123456", "n": n + 1}
		long.append(entry)
	saved["history"] = long
	file = FileAccess.open(WordGuess.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var trimmed := WordGuess.restore()
	_check("history: an over-long saved history loads as its newest %d" % History.CAP, trimmed.history.size() == History.CAP and trimmed.history[-1]["origin"]["n"] == History.CAP + 30 and trimmed.history[0]["origin"]["n"] == 31)
	for path: String in [Game.save_path, WordGuess.save_path, Tiles.save_path, Mini.save_path]:
		DirAccess.remove_absolute(path)
	Game.save_path = ""
	WordGuess.save_path = ""
	Tiles.save_path = ""
	Mini.save_path = ""

# The Tiny Crossword history as another Mini loads it from the save.
func _mini_history_back() -> Array:
	var m := Mini.new()
	m.load_puzzle(1, 1)
	return m.history

## Gives every game of `app` two history entries (a solved or finished one, then a given-up one, newest last) and a
## puzzle in progress that must never show.
func _fill_history(app: Control) -> void:
	app.next_delay = 100000.0  # no next puzzle is dealt behind the test's back
	var origin := {"seed": "123456", "n": 1}
	var g: Game = app.game
	g.new_game("Easy", 1, origin)
	_solve_sudoku(g)
	g.new_game("Medium", 2, origin)
	g.place(g.givens.find(0), 1)
	g.new_game("Hard", 3, {"seed": "123456", "n": 3})
	var w: WordGuess = app.word_guess
	w.new_game(1, origin)
	w.guess(w.answer)
	w.new_game(2, origin)
	w.guess(Words.word_guess_answers()[0] if Words.word_guess_answers()[0] != w.answer else Words.word_guess_answers()[1])
	w.new_game(3, {"seed": "123456", "n": 3})
	var t: Tiles = app.tiles
	t.new_game("", 1, origin)
	_play_out(t)
	t.new_game("", 2, origin)
	t.grid.assign([2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	t.move(Tiles.LEFT)
	t.new_game("", 3, {"seed": "123456", "n": 3})
	var m: Mini = app.mini
	m.seed_code = "123456"
	m.load_puzzle(1, 1)
	_solve_mini(m)
	m.load_puzzle(2, 2)
	_solve_mini(m)
	m.load_puzzle(3, 3)
	m.type_letter(m.grid[0])

const _SCREENS := {"sudoku": "PlayScreen", "word_guess": "WordGuessScreen", "tiles": "TilesScreen", "mini": "MiniScreen"}

## The control that opens the history from game `id`'s screen, as a point to click.
func _history_click(app: Control, id: String) -> void:
	if id == "sudoku":
		var bar: Control = app.get_node("PlayScreen/TopBar")
		_click(bar, bar.history_rect().get_center())
	else:
		var screen: Control = app.get_node(_SCREENS[id])
		_click(screen, screen.hit_rect(&"history").get_center())

func _history_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	var app := await _open()
	var history: Control = app.get_node("HistoryScreen")
	# Nothing finished yet: every game says so and steps nowhere.
	for id: String in _SCREENS:
		app._game_chosen(id)
		if id == "sudoku":
			app._level_chosen("Easy")
		_history_click(app, id)
		_check(where + "%s: the history button opens its history, which is empty at first" % id, _only(app, "HistoryScreen") and history.id == id and history.count() == 0 and history.entry().is_empty())
		_key(KEY_LEFT)
		_key(KEY_RIGHT)
		_check(where + "%s: stepping through an empty history stays put" % id, history.index == 0 and history.visible)
		_key(KEY_ESCAPE)
		_check(where + "%s: Escape returns to the current puzzle" % id, _only(app, _SCREENS[id]))
	_fill_history(app)
	var current := {"sudoku": app.game.givens, "word_guess": app.word_guess.answer, "tiles": Array(app.tiles.grid), "mini": app.mini.grid}
	for id: String in _SCREENS:
		app._game_chosen(id)
		if id == "sudoku":
			_check(where + "sudoku: the puzzle in progress is shown on its own screen", _only(app, "PlayScreen"))
		var model: Object = {"sudoku": app.game, "word_guess": app.word_guess, "tiles": app.tiles, "mini": app.mini}[id]
		var list: Array = model.history
		var before: Array = list.duplicate()
		_history_click(app, id)
		var want := list.size()
		_check(where + "%s: the history opens at the newest puzzle (%d kept)" % [id, want], _only(app, "HistoryScreen") and history.id == id and history.index == 0 and history.count() == want and want >= 1 and history.entry() == list[-1])
		var seen := [history.entry()]
		_key(KEY_LEFT)
		if want > 1:
			seen.append(history.entry())
		_check(where + "%s: Left steps to an older puzzle" % id, (want == 1 and history.index == 0) or (history.index == 1 and history.entry() == list[-2] and history.entry() != list[-1]))
		_key(KEY_RIGHT)
		_check(where + "%s: Right steps back to the newer one" % id, history.index == 0 and history.entry() == list[-1])
		_key(KEY_BRACKETLEFT)
		var older: int = history.index
		_key(KEY_BRACKETRIGHT)
		_check(where + "%s: [ and ] step the same way" % id, older == (1 if want > 1 else 0) and history.index == 0)
		_key(KEY_RIGHT)
		_check(where + "%s: Right at the newest puzzle stays put" % id, history.index == 0)
		if want > 1:
			_click(history, history.hit_rect(&"older").get_center())
			_check(where + "%s: the Previous button steps back" % id, history.index == 1)
			_click(history, history.hit_rect(&"older").get_center())
			_check(where + "%s: Previous at the oldest puzzle stays put" % id, history.index == want - 1 if want == 2 else history.index == 2)
			_click(history, history.hit_rect(&"newer").get_center())
			_check(where + "%s: the Next button steps forward" % id, history.index == (0 if want == 2 else 1))
		var leaked := false
		for e: Dictionary in list:
			match id:
				"sudoku": leaked = leaked or e["givens"] == History.digits(current["sudoku"])
				"word_guess": leaked = leaked or e["answer"] == current["word_guess"]
				"tiles": leaked = leaked or e["grid"] == current["tiles"]
				"mini": leaked = leaked or e["grid"] == current["mini"]
		_check(where + "%s: stepping changes no game and shows no puzzle in progress" % id, model.history == before and not leaked)

		_click(history, history.hit_rect(&"back").get_center())
		_check(where + "%s: the back button returns to the current puzzle" % id, _only(app, _SCREENS[id]))
		_key(KEY_BRACKETLEFT)
		_check(where + "%s: [ opens the history from the puzzle" % id, _only(app, "HistoryScreen") and history.id == id and history.index == 0)
		_key(KEY_ESCAPE)
		_check(where + "%s: Escape leaves it" % id, _only(app, _SCREENS[id]))
	# Arrow keys in the history do not move 2048 tiles or the Sudoku selection.
	app._game_chosen("tiles")
	var grid: Array = Array(app.tiles.grid)
	_history_click(app, "tiles")
	for code in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_A, KEY_W]:
		_key(code)
	_check(where + "arrow keys in the 2048 history move no tile", Array(app.tiles.grid) == grid)
	_key(KEY_ESCAPE)
	app._game_chosen("sudoku")
	var play: Control = app.get_node("PlayScreen")
	_history_click(app, "sudoku")
	_key(KEY_LEFT)
	_key(KEY_5)
	_check(where + "arrow and digit keys in the Sudoku history change no selection or entry", play.selected == -1 and app.game.grid == app.game.givens)
	_key(KEY_ESCAPE)
	_check(where + "the games go on after the history", app.word_guess.answer == current["word_guess"] and Array(app.tiles.grid) == current["tiles"] and app.mini.grid == current["mini"])
	# What it says about a puzzle.
	var info: Dictionary = history.describe("word_guess", app.word_guess.history[-2])
	var decks := func(details: Array) -> Array: return details.filter(func(d: Variant) -> bool: return String(d).ends_with(" deck"))
	_check(where + "a won Word Guess says how many tries it took, and names no deck (the app has one)", info["state"].begins_with("Solved in ") and decks.call(info["details"]).is_empty())
	var older: Dictionary = app.word_guess.history[-2].duplicate()
	older["tone"] = "sick" if Edition.TONE == "tame" else "tame"
	_check(where + "a Word Guess of the other deck, from before the apps split, names its deck", decks.call(history.describe("word_guess", older)["details"]) == [String(older["tone"]).capitalize() + " deck"])
	info = history.describe("sudoku", app.game.history[-1])
	_check(where + "a given-up Sudoku is marked as given up", info["state"] == "Gave up" and info["ink"] == &"conflict")
	# The same seed entered again deals a dropped puzzle again: its history must not give the answer away.
	app._set_seed("654321")
	app._game_chosen("word_guess")
	var answer: String = app.word_guess.answer
	var words: Array = Words.word_guess_answers()
	app.word_guess.guess(words[0] if words[0] != answer else words[1])
	app._set_seed("654321")
	app._game_chosen("word_guess")
	_history_click(app, "word_guess")
	var shows := false
	for k in history.count():
		history.index = k
		shows = shows or history.entry()["answer"] == answer
	_check(where + "the same seed entered again: the replayed Word Guess's answer is not in its history", app.word_guess.answer == answer and app.word_guess.history[-1]["answer"] == answer and history.count() == app.word_guess.history.size() - 1 and not shows)
	_key(KEY_ESCAPE)
	app.queue_free()
	await process_frame

# Fit of the history screen and of its button in the bar of every game.
func _history_fit(app: Control, where: String, window: Rect2, touch: float) -> void:
	_fill_history(app)
	for id: String in _SCREENS:
		app._game_chosen(id)
		var sudoku := id == "sudoku"
		var screen: Control = app.get_node("PlayScreen/TopBar" if sudoku else _SCREENS[id])
		var hit: Rect2 = screen.history_rect() if sudoku else screen.hit_rect(&"history")
		var back: Rect2 = screen._back_rect() if sudoku else screen.hit_rect(&"back")
		var right: Rect2 = screen.new_rect() if sudoku else screen.hit_rect(&"new")
		var h: float = screen.size.y if sudoku else screen.bar_height()
		var bar := Rect2(0, 0, screen.size.x, h)
		_check(where + id + ": History is a single centred icon", hit.get_center().is_equal_approx(bar.get_center()) and screen._get_tooltip(hit.get_center()) == "History" and not screen.has_method("_title"))
		_check(where + id + ": History stays clear of the other actions", bar.grow(0.5).encloses(hit) and not hit.intersects(back) and not hit.intersects(right))
		_check(where + id + ": History keeps a wide full-height touch target", hit.size.x >= 44 * Style.scale() - 0.5 and hit.size.y >= h - 0.5 and (sudoku or h >= touch))
	var history: Control = app.get_node("HistoryScreen")
	for id: String in _SCREENS:
		history.open(id)
		app._show(history)
		var rects: Array = [history.hit_rect(&"back"), history.hit_rect(&"older"), history.hit_rect(&"newer")]
		var meta: Rect2 = history.meta_rect()
		var body: Rect2 = history.body_rect()
		var whole := true
		for r: Rect2 in rects + [meta, body]:
			whole = whole and window.encloses(r)
		_check(where + "%s history: bar, buttons, details and picture lie inside the window (body %s)" % [id, body], whole)
		_check(where + "%s history: the buttons keep their touch height and do not overlap" % id, rects[1].size.y >= touch and rects[2].size.y >= touch and rects[0].size.y >= touch and not _overlaps([rects[1]], [rects[2]]) and rects[1].position.y >= rects[0].end.y)
		_check(where + "%s history: the details sit under the buttons and the picture under the details, with room (%.0f x %.0f)" % [id, body.size.x, body.size.y], meta.position.y >= rects[1].end.y and body.position.y >= meta.end.y and body.size.y >= 0.3 * size_of(history).y and body.size.x >= 0.6 * minf(size_of(history).x, 1.4 * size_of(history).y))
		await process_frame
	app._show(app.get_node("HomeScreen"))

func size_of(c: Control) -> Vector2:
	return c.size

# Windows the Tiny Crossword history must show every clue whole in: phones (one inside its safe area, a small one, one
# on its side), a tablet and a desktop window.
const _CLUE_SIZES := [Vector2i(393, 852), Vector2i(393, 759), Vector2i(360, 640), Vector2i(768, 1024), Vector2i(852, 393), Vector2i(1280, 800)]
# Near-square windows (one is half a 1920x1080 screen) set the grid beside a narrow list, where one long hyphenated word
# may be wider than its line: these must show every clue a puzzle shows whole too.
const _CLUE_SQUARE := [Vector2i(960, 1040), Vector2i(768, 800), Vector2i(600, 640)]
# Clues of the greatest length an edition writes (43 characters), from narrow letters to wide ones.
const _LONG_CLUES := ["Little light that tells you the oven is hot", "Fruit in a pie that wins at the county fair", "Short trip to the lake on a hot July Friday",
	"It follows “Now you see me” in a magic show", "A warm woolly jumper Grandma might knit you", "Window-washing chore someone may moan about",
	"Museum room where mammoth bones welcome you", "Wham! Mom’s new drum makes more warm thumps"]

# The history of a finished Tiny Crossword shows every clue whole. For every grid of the deck, as each puzzle shows it
# (so with every clue of its words), with each word's widest clue, and with a 43-character clue in every row (what an
# edition may add), no clue is cut, no word is split, the number and the answer sit on the clue's first line, text is
# never under the small size, and no line touches another or leaves the list, the picture or the window. Near-square
# windows are held to the first of those: the clues each puzzle shows. Pure arithmetic: the rows come from
# HistoryBoards.mini_layout, which the draw uses too.
func _history_clues() -> void:
	Mini.load_clues()
	var long_ok := true
	for clue: String in _LONG_CLUES:
		long_ok = long_ok and clue.length() == 43
	_check("history clues: the test's edition clues are 43 characters each", long_ok)
	var most := 1  # the most clues a word has: puzzles 0 to most - 1 show every clue of every word
	var widest := {}  # word -> its widest clue
	var long := {}  # word -> a 43-character clue
	for word: String in Mini.options:
		var best := ""
		for clue: String in Mini.options[word]:
			if best == "" or Style.width(clue, 20) > Style.width(best, 20):
				best = clue
		widest[word] = best
		long[word] = _LONG_CLUES[long.size() % _LONG_CLUES.size()]
		most = maxi(most, Mini.options[word].size())
	var lists := [[], [], []]  # the rows to show: as each puzzle shows a grid, each word's widest clue, 43 characters in every row
	var every := {}  # word and clue, for each one in a list
	for grid in Mini._deck():
		for pick in most:
			lists[0].append(HistoryBoards.mini_entries(grid, pick))
			for row: Array in lists[0][-1]:
				every[[row[2], row[3]]] = true
		lists[1].append(lists[0][-1].map(func(row: Array) -> Array: return [row[0], row[1], row[2], widest[row[2]]]))
		lists[2].append(lists[0][-1].map(func(row: Array) -> Array: return [row[0], row[1], row[2], long[row[2]]]))
	var in_grids := 0  # the clues of the words that are in a grid
	for word: String in Mini.options:
		if every.has([word, Mini.options[word][0]]):
			in_grids += Mini.options[word].size()
	_check("history clues: the lists hold every clue of every word in a grid (%d)" % in_grids, every.size() == in_grids and in_grids > 3000)
	var scale := Style.force_scale
	Style.force_scale = 1.0
	var memo := {}  # what mini_layout measured, kept from list to list
	var seen := {}  # rows whose widths were checked
	for size: Vector2i in _CLUE_SIZES + _CLUE_SQUARE:
		var where := "at %dx%d: " % [size.x, size.y]
		var app := await _open()
		root.min_size = Vector2i.ZERO
		root.size = size
		await process_frame
		var history: Control = app.get_node("HistoryScreen")
		history.open("mini")
		var body: Rect2 = history.body_rect()
		var px := Style.px(history, &"body")
		var small := Style.px(history, &"small")
		_check(where + "the Tiny Crossword history's picture lies inside the window (%s)" % body, Rect2(Vector2.ZERO, Vector2(size)).grow(0.5).encloses(body))
		_check(where + "the Tiny Crossword history's Previous and Next sit over the picture's two edges", absf(history.hit_rect(&"older").position.x - body.position.x) < 0.5 and absf(history.hit_rect(&"newer").end.x - body.end.x) < 0.5)
		for kind in (3 if size in _CLUE_SIZES else 1):
			var faults := []
			for rows: Array in lists[kind]:
				# the grid keeps 3/10 of the picture's height, 2/10 under ten clues of the greatest length
				var fault := _clue_fault(HistoryBoards.mini_layout(body, px, small, rows, memo), rows, body, minf(px, small), 0.2 if kind == 2 else 0.3, seen)
				if fault != "":
					faults.append(fault)
			var what: String = ["the clues each puzzle shows", "each word's widest clue", "a 43-character clue in every row"][kind]
			_check(where + "the Tiny Crossword history shows every grid whole with %s (%d lists, %d wrong%s)" % [what, lists[kind].size(), faults.size(), "" if faults.is_empty() else ", first: " + faults[0]], faults.is_empty())
		app.queue_free()
		await process_frame
	Style.force_scale = scale

## What is wrong with the list `lay` (HistoryBoards.mini_layout) of `entries` in the picture `body`; "" when every clue
## shows whole. `least` is the smallest text allowed and `share` the least share of the picture's height for the grid.
## `seen` keeps the rows whose widths were measured and found right, so a row is measured once.
func _clue_fault(lay: Dictionary, entries: Array, body: Rect2, least: float, share: float, seen: Dictionary) -> String:
	var list: Rect2 = lay["list"]
	var grid: Rect2 = lay["grid"]
	var lpx: float = lay["px"]
	var rows: Array = lay["rows"]
	if lpx < least:
		return "text of %.0f px, under the small size" % lpx
	if not body.grow(0.5).encloses(list) or not body.grow(0.5).encloses(grid) or grid.intersects(list):
		return "the grid %s or the list %s leaves the picture or they overlap" % [grid, list]
	if grid.size.x < share * body.size.y - 0.5 or absf(grid.size.x - grid.size.y) > 0.01:
		return "a grid of %.0f px" % grid.size.x
	if rows.size() != entries.size():
		return "%d rows for %d entries" % [rows.size(), entries.size()]
	var last := -INF  # centre of the line above
	for k in rows.size():
		var row: Dictionary = rows[k]
		var entry: Array = entries[k]
		if row["head"] != "%d %s" % [entry[0], entry[1][0]] or row["word"] != String(entry[2]).to_upper():
			return "row %d shows another entry" % k
		if " ".join(row["lines"]) != entry[3]:
			return "%s: clue cut or a word split: %s" % [entry[2], row["lines"]]
		var key := [row["head"], entry[2], entry[3], lpx, list.size.x]
		if not seen.has(key):
			if Style.width(row["head"], lpx) + 0.3 * lpx > row["at"] or row["at"] + Style.strong_width(row["word"], lpx) + 0.3 * lpx > row["x"]:
				return "%s: number, answer and clue run together" % entry[2]
			for line: String in row["lines"]:
				if row["x"] + Style.width(line, lpx) > list.size.x + 0.5:
					return "%s: a line runs past the list's right edge: %s" % [entry[2], line]
			seen[key] = true
		for n in row["lines"].size():
			var y: float = row["y"] + n * lay["line"]
			if y - last < 1.1 * lpx:
				return "%s: lines %.1f px apart at %.0f px text" % [entry[2], y - last, lpx]
			if y - 0.55 * lpx < list.position.y - 0.5 or y + 0.55 * lpx > list.end.y + 0.5:
				return "%s: a line leaves the list" % entry[2]
			last = y
	return ""
