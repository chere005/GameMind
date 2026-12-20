## Headless checks for the rules, the session and a smoke test of the UI driven through the engine.
## Run: Godot --headless --path . -s tests/test.gd   (exit code 0 only if every check passes)
## Never touches the real save or start.cfg (save_path/start_path emptied or sent to the cache folder).
extends SceneTree

const App := preload("res://ui/app.gd")

var _failed := 0
var _frames := 0
var _path := OS.get_cache_dir().path_join("gamemind-test.json")

func _initialize() -> void:
	SeedState.save_path = ""
	Game.save_path = ""
	Wordle.save_path = ""
	Bee.save_path = ""
	Mini.save_path = ""
	Tiles.save_path = ""
	App.start_path = ""
	_seed_core()
	_mini_core()
	_palette()
	_puzzle()
	_game()
	_words()
	_wordle()
	_bee()
	_tiles_core()
	_history_core()
	_type_scale()
	for size in [Vector2i(393, 852), Vector2i(1920, 1080)]:
		await _ui(size)
		await _seed_ui(size)
		await _word_ui(size)
		await _mini_ui(size)
		await _tiles_ui(size)
		await _quit_ui(size)
		await _history_ui(size)
		await _damaged_ui(size)
	# [pixels, display scale]: phones in points (both ways up, and inside the safe area), tablets, desktop windows
	# down to the smallest (320x400 points: 640x800 pixels on a Retina screen, 320x400 at 1x), TVs.
	var sizes := [[Vector2i(393, 852), 1.0], [Vector2i(390, 844), 1.0], [Vector2i(390, 763), 1.0], [Vector2i(844, 390), 1.0], [Vector2i(750, 369), 1.0],
		[Vector2i(667, 375), 1.0], [Vector2i(852, 393), 1.0], [Vector2i(768, 1024), 1.0], [Vector2i(960, 800), 1.0],
		[Vector2i(1100, 800), 1.0], [Vector2i(1024, 600), 1.0], [Vector2i(1280, 800), 1.0], [Vector2i(1920, 1080), 1.0],
		[Vector2i(2560, 1080), 1.0], [Vector2i(2560, 1440), 1.0], [Vector2i(640, 800), 2.0], [Vector2i(320, 400), 1.0],
		[Vector2i(640, 800), 1.0]]
	for spec: Array in sizes:
		Style.force_scale = spec[1]
		await _fit_ui(spec[0])
		await _edges_ui(spec[0])
	Style.force_scale = 0.0
	await _resize_ui()
	print("%d failed" % _failed)
	quit(1 if _failed else 0)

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
		var u := Style.unit(area)
		var grows := u >= 15.0
		for k in range(1, order.size()):
			grows = grows and Style.TYPE[order[k]] > Style.TYPE[order[k - 1]]
		_check("type scale at %s: roles grow, small at least 15 px" % area, grows)
	_check("Word Guess messages are larger than body text", Style.WORDLE > 1.2)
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
	_check(where + "no save: opens on the game picker", home.visible and not level_screen.visible and not play.visible)
	_click(home, home.button_rects()[0].get_center())
	_check(where + "Sudoku opens the level screen with no Continue", level_screen.visible and not home.visible and level_screen.button_rects().size() == Puzzle.LEVELS.size())
	_click(level_screen, Vector2(2, 2))
	_check(where + "the Games button returns to the picker", home.visible and not level_screen.visible)
	_key(KEY_1)
	_check(where + "key 1 opens Sudoku", level_screen.visible and not home.visible)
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
	_click(app.get_node("HomeScreen"), app.get_node("HomeScreen").button_rects()[0].get_center())
	_check(where + "Sudoku from the picker continues that puzzle", app.get_node("PlayScreen").visible and app.game.givens == g.givens)
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(_path)
	Game.save_path = ""
	Wordle.save_path = _path + ".w"
	var w := Wordle.new()
	w.new_game()
	w.guess(Words.wordle_answers()[0] if w.answer != Words.wordle_answers()[0] else Words.wordle_answers()[1])
	app = await _open()
	_check(where + "a Word Guess in progress opens on the picker and Word Guess continues it", app.get_node("HomeScreen").visible and app.wordle.answer == w.answer and app.wordle.guesses == w.guesses)
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(Wordle.save_path)
	Wordle.save_path = ""
	Bee.save_path = _path + ".b"
	var b := Bee.new()
	b.new_game()
	app = await _open()
	_check(where + "a Word Hive in progress opens on the picker with the same puzzle kept", app.get_node("HomeScreen").visible and app.bee.center == b.center and app.bee.outer == b.outer and app.bee.tone == Edition.TONE)
	app.queue_free()
	await process_frame
	DirAccess.remove_absolute(Bee.save_path)
	Bee.save_path = ""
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
	app._game_chosen("wordle")
	_check(where + "a deck saved by an older version is ignored: Word Guess deals this app's deck", app.wordle.tone == Edition.TONE and app.wordle.answer in Words.wordle_answers())
	app._game_chosen("mini")
	_check(where + "and so does Mini Crossword", app.mini.tone == Edition.TONE)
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
	for name: String in ["game", "wordle", "bee", "tiles", "mini", "start", "seed"]:
		files[name] = OS.get_cache_dir().path_join("gamemind-%d-damaged-%s" % [OS.get_process_id(), name])
	Game.save_path = files.game
	Wordle.save_path = files.wordle
	Bee.save_path = files.bee
	Tiles.save_path = files.tiles
	Mini.save_path = files.mini
	App.start_path = files.start
	SeedState.save_path = files.seed
	var junk := {
		"empty": "",
		"text": "not a save [[[",
		"a list": "[1, 2]",
		"null": "null",
		"binary": char(0) + char(255) + "{",
		"wrong kinds": JSON.stringify({"level": 5, "givens": "x", "grid": {}, "notes": 3, "tone": [1], "answer": 4, "guesses": 7, "center": 9, "outer": "z", "found": 2, "score": "a", "best": null}),
	}
	var screens := {"sudoku": "LevelScreen", "wordle": "WordleScreen", "bee": "BeeScreen", "tiles": "TilesScreen", "mini": "MiniScreen"}
	for label: String in junk:
		for name: String in files:
			var file := FileAccess.open(files[name], FileAccess.WRITE)
			file.store_string(junk[label])
			file.close()
		var app := await _open()
		_check(where + "%s saves and settings open on the picker only" % label, _only(app, "HomeScreen") and not app.game.in_progress() and not app.wordle.in_progress() and not app.bee.in_progress() and not app.tiles.in_progress())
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
		app.queue_free()
		await process_frame
	for name: String in files:
		DirAccess.remove_absolute(files[name])
	Game.save_path = ""
	Wordle.save_path = ""
	Bee.save_path = ""
	Tiles.save_path = ""
	Mini.save_path = ""
	App.start_path = ""
	SeedState.save_path = ""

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
	# The edition's pools drive both word games; each roll draws a part of the whole deck.
	var all := Words.wordle_answers()
	var hives := Words.bee_seeds()
	_check("the word games draw from the edition's lists", all == Words._list(Edition.wordle_pool(-1)) and hives == Words._list(Edition.bee_pool(-1)))
	for roll in 5:
		var guess := Words.wordle_answers(roll)
		var hive := Words.bee_seeds(roll)
		var inside := not guess.is_empty() and not hive.is_empty()
		for w in guess:
			inside = inside and w in all
		for w in hive:
			inside = inside and w in hives
		_check("roll %d draws its answers and hives from the deck" % roll, inside)
	var ok := all.size() >= 100
	var seen := {}
	for w in all:
		ok = ok and w.length() == 5 and Words.valid(w) and not seen.has(w)
		seen[w] = true
	_check("%s: Word Guess answers (%d) are five letters, valid and unique" % [Edition.TONE, all.size()], ok)
	ok = hives.size() >= 20
	for w in hives:
		ok = ok and Words.valid(w) and Bee.is_pangram(w)
	_check("%s: Word Hive seeds (%d) are valid pangrams" % [Edition.TONE, hives.size()], ok)
	_check("a nonsense word is refused", not Words.valid("qzxqz"))
	_check("the dictionary holds every word, 4 to 15 letters", Words.words().size() > 50000 and Words.valid("puzzle") and not Words.valid("abc"))

func _wordle() -> void:
	var m := Wordle.marks("crane", "crane")
	_check("a right guess is all hits", m == [2, 2, 2, 2, 2])
	m = Wordle.marks("eerie", "there")  # t h e r e
	_check("repeated letters are marked no more often than the answer has them", m == [1, 0, 1, 0, 2])
	m = Wordle.marks("sassy", "glass")
	_check("a letter twice in the guess, once in the answer: one mark", m == [1, 1, 0, 2, 0])
	var w := Wordle.new()
	w.new_game()
	_check("a new game has an answer of this app's deck and no guesses", w.tone == Edition.TONE and w.answer in Words.wordle_answers() and Words.valid(w.answer) and w.guesses.is_empty() and w.in_progress() and not w.has_entries())
	_check("a short guess is refused", w.guess("cat") != "" and w.guesses.is_empty())
	_check("a nonsense guess is refused", w.guess("qzxqz") != "" and w.guesses.is_empty())
	var other := ""
	for a in Words.wordle_answers():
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
	Wordle.save_path = _path + ".w"
	w.save()
	var r := Wordle.restore()
	_check("save and restore round trip", r.answer == w.answer and r.guesses == w.guesses and r.tone == Edition.TONE)
	var file := FileAccess.open(Wordle.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"tone": "sick", "answer": "toolong", "guesses": []}))
	file.close()
	_check("a bad save is refused", Wordle.restore().answer == "")
	# A game of the other deck, saved before the apps split: not restored, its history kept.
	var other_deck := "sick" if Edition.TONE == "tame" else "tame"
	var old := {"state": "won", "ended": 1700000000, "started": 1699999000, "origin": {}, "tone": other_deck, "answer": "crane", "guesses": ["crane"]}
	file = FileAccess.open(Wordle.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"tone": other_deck, "answer": "slate", "guesses": ["crane"], "history": [old]}))
	file.close()
	r = Wordle.restore()
	_check("a game of the other deck is not restored, its history is", r.answer == "" and not r.in_progress() and r.history.size() == 1 and r.history[0]["tone"] == other_deck)
	r.new_game()
	_check("the next game is of this app's deck", r.tone == Edition.TONE and r.answer in Words.wordle_answers())
	DirAccess.remove_absolute(Wordle.save_path)
	Wordle.save_path = ""

func _bee() -> void:
	_check("a four-letter word scores 1, a longer one its length", Bee.points("tool") == 1 and Bee.points("tools") == 5)
	_check("a pangram scores 7 more", Bee.points("chapter") == 7 + 7 and Bee.is_pangram("chapter") and not Bee.is_pangram("pangram"))
	for tone in Words.TONES:
		var b := Bee.new()
		b.new_game()
		_check("%s: a puzzle has 7 distinct letters, enough words and enough points" % tone, b.outer.size() == 6 and not (b.center in b.outer) and b.possible.size() >= Bee.MIN_WORDS and b.total >= Bee.MIN_POINTS)
		var pangrams := 0
		var fits := true
		for w in b.possible:
			pangrams += 1 if Bee.is_pangram(w) else 0
			fits = fits and b.center in w and w.length() >= 4 and Words.valid(w)
		_check("%s: every word of the puzzle uses the middle letter and is valid; at least one pangram" % tone, fits and pangrams >= 1)
		var word: String = b.possible[0]
		_check("%s: a word is taken once" % tone, b.submit(word)["ok"] and b.score() == Bee.points(word) and not b.submit(word)["ok"] and b.found == [word])
		_check("%s: a short word is refused" % tone, not b.submit("abc")["ok"])
		var no_centre := ""
		for l: String in b.outer:
			no_centre += l
		_check("%s: a word without the middle letter is refused" % tone, not b.submit(no_centre + no_centre)["ok"])
		var outside := ""
		for c in "abcdefghijklmnopqrstuvwxyz":
			if c != b.center and c not in b.outer:
				outside = c
				break
		_check("%s: a word with a letter outside the hive is refused" % tone, b.submit(b.center + b.center + b.center + outside)["message"] == "Bad letters.")
		for w in b.possible:
			b.submit(w)
		_check("%s: finding every word completes it" % tone, b.score() == b.total and b.rank() == "Complete" and not b.in_progress())
	var tame := Bee.new()
	tame.new_game()
	var outside := false
	for w in tame.possible:
		outside = outside or not Words.valid(w)
	_check("a puzzle's words all come from the app's dictionary", not outside)
	_check("a new Word Hive is of this app's deck, from its seed words", tame.tone == Edition.TONE)
	Bee.save_path = _path + ".b"
	tame.found = []
	tame.submit(tame.possible[1])
	tame.save()
	var r := Bee.restore()
	_check("save and restore round trip", r.center == tame.center and r.outer == tame.outer and r.found == tame.found and r.possible == tame.possible and r.tone == Edition.TONE)
	DirAccess.remove_absolute(Bee.save_path)
	Bee.save_path = ""
	var letters := tame.outer.duplicate()
	letters.sort()
	tame.shuffle()
	var after := tame.outer.duplicate()
	after.sort()
	_check("shuffle keeps the six letters", after == letters)

func _word_ui(size: Vector2i) -> void:
	var where := "at %dx%d: " % [size.x, size.y]
	root.size = size
	var window := Rect2(Vector2.ZERO, Vector2(size))
	var app := await _open()
	var home: Control = app.get_node("HomeScreen")
	var ws: Control = app.get_node("WordleScreen")
	var bs: Control = app.get_node("BeeScreen")
	var rects: Array[Rect2] = home.button_rects()
	var fits := true
	for r in rects:
		fits = fits and window.encloses(r)
	for k in rects.size() - 1:
		fits = fits and not rects[k].intersects(rects[k + 1])
	_check(where + "the picker's five buttons fit and do not overlap", fits and rects.size() == 5)
	_check(where + "the picker has no deck switch", not home.has_method("switch_rects") and not home.has_signal("tone_chosen") and not "tone" in home and not "tone" in app)
	_key(KEY_S)
	_key(KEY_T)
	_check(where + "S and T choose nothing on the picker", home.visible and not ws.visible and not bs.visible)
	_click(home, home.button_rects()[1].get_center())
	_check(where + "Word Guess starts a game of this app's deck", ws.visible and app.wordle.in_progress() and app.wordle.tone == Edition.TONE and app.wordle.answer in Words.wordle_answers())
	_check(where + "the Word Guess bar shows no deck tag", ws.title_shown() == "Word Guess" and not ws.has_method("_tone"))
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
	_check(where + "Word Guess key letters scale with the key", Style.cap_height(ws.key_letter_px(kr)) >= 0.4 * kr.size.y and Style.width("W", ws.key_letter_px(kr)) <= 0.9 * kr.size.x)
	for c in "ab":
		_click(ws, ws.hit_rect(c).get_center())
	_check(where + "key taps type letters", ws.typed == "ab")
	_click(ws, ws.hit_rect(&"delete").get_center())
	_check(where + "Delete removes one", ws.typed == "a")
	_click(ws, ws.hit_rect(&"enter").get_center())
	_check(where + "Enter on a short word refuses with a message", ws.message == "Not enough letters." and app.wordle.guesses.is_empty())
	var next := ""
	for a in Words.wordle_answers():
		if a != app.wordle.answer:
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
	_check(where + "Enter takes a real word", app.wordle.guesses == [next] and ws.typed == "")
	for c in "qzxqz":
		_key(char(c.unicode_at(0) - 32).unicode_at(0) as Key)
	_check(where + "physical keys type", ws.typed == "qzxqz")
	_key(KEY_ENTER)
	_check(where + "a physical Enter refuses a nonsense word", ws.message == "Not in the word list." and app.wordle.guesses.size() == 1)
	_click(ws, ws.hit_rect(&"new").get_center())
	_check(where + "New asks first while guesses stand", ws._sure and app.wordle.guesses.size() == 1)
	var old: String = app.wordle.answer
	_click(ws, ws.hit_rect(&"new").get_center())
	_check(where + "the second New starts a new game", app.wordle.guesses.is_empty() and ws.typed == "" and not ws._sure)
	_click(ws, ws.hit_rect(&"back").get_center())
	_check(where + "‹ Games returns to the picker, the game stays", home.visible and not ws.visible and app.wordle.in_progress())
	_click(home, home.button_rects()[1].get_center())
	_check(where + "the picker continues a game in progress", ws.visible and app.wordle.guesses.is_empty())
	_click(home, Vector2(-5, -5))
	_click(ws, ws.hit_rect(&"back").get_center())
	_click(home, home.button_rects()[2].get_center())
	_check(where + "Word Hive starts a game of this app's deck", bs.visible and app.bee.in_progress() and app.bee.tone == Edition.TONE)
	ok = true
	all = []
	for a in [app.bee.center] + app.bee.outer + [&"delete", &"shuffle", &"enter", &"new", &"back"]:
		var r: Rect2 = bs.hit_rect(a)
		ok = ok and window.encloses(r) and r.size.x > 20 and r.size.y > 20
		for o: Rect2 in all:
			ok = ok and not o.intersects(r)
		all.append(r)
	_check(where + "Word Hive has Delete left of Enter", bs.hit_rect(&"delete").end.x < bs.hit_rect(&"enter").position.x)
	_check(where + "Word Hive hexagons and buttons fit, are tappable and do not overlap", ok)
	var bee: Bee = app.bee
	var word: String = bee.possible[0]
	for c in word:
		_click(bs, bs.hit_rect(c).get_center())
	_check(where + "taps type the word", bs.typed == word)
	_click(bs, bs.hit_rect(&"enter").get_center())
	_check(where + "Enter scores it", bee.found == [word] and bee.score() == Bee.points(word) and bs.typed == "" and bs.message.begins_with("+") or bs.message.begins_with("Pangram"))
	for c in word:
		_click(bs, bs.hit_rect(c).get_center())
	_click(bs, bs.hit_rect(&"enter").get_center())
	_check(where + "the same word again is refused", bs.message == "Already found." and bee.found.size() == 1)
	var outside := ""
	for c in "abcdefghijklmnopqrstuvwxyz":
		if c != bee.center and c not in bee.outer:
			outside = c
			break
	_key(outside.to_upper().unicode_at(0) as Key)
	_check(where + "a letter outside the hive is refused", bs.typed == "" and bs.message == "Not a letter of the hive.")
	var before := bee.outer.duplicate()
	var changed := false
	for i in 10:
		_click(bs, bs.hit_rect(&"shuffle").get_center())
		changed = changed or bee.outer != before
	_check(where + "Shuffle reorders the outer letters", changed and bee.center != "")
	_click(bs, bs.hit_rect(&"new").get_center())
	_check(where + "New asks first while words are found", bs._sure and bee.found.size() == 1)
	_click(bs, bs.hit_rect(&"new").get_center())
	_check(where + "the second New deals a new puzzle", bee.found.is_empty() and not bs._sure)
	_click(bs, bs.hit_rect(&"back").get_center())
	_check(where + "‹ Games returns to the picker from Word Hive", home.visible)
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
	_check(where + "the picker's five buttons fit and do not overlap", fits and rects.size() == 5)
	_click(home, home.button_rects()[3].get_center())
	_check(where + "2048 starts a game", ts.visible and app.tiles.in_progress() and app.tiles.score == 0)
	var board: Rect2 = ts.board_rect()
	var ok: bool = window.encloses(board) and absf(board.size.x - board.size.y) < 1.0 and board.position.y > ts.bar_height() and board.size.x > 150
	for a in [&"new", &"back"]:
		ok = ok and window.encloses(ts.hit_rect(a))
	_check(where + "the board is a square inside the window below the bar", ok)
	var c := board.get_center()
	for dir in [[Vector2(-board.size.x / 3, 0), Tiles.LEFT], [Vector2(0, -board.size.y / 3), Tiles.UP], [Vector2(board.size.x / 3, 0), Tiles.RIGHT], [Vector2(0, board.size.y / 3), Tiles.DOWN]]:
		app.tiles.grid.assign([0, 0, 0, 0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
		_drag(ts, c, c + dir[0])
		var want: int = {Tiles.LEFT: 4, Tiles.UP: 1, Tiles.RIGHT: 7, Tiles.DOWN: 13}[dir[1]]
		_check(where + "a swipe %s slides the tile to the edge" % str(dir[1]), app.tiles.grid[want] == 2)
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
	app.wordle.new_game()
	app.bee.new_game()
	app.tiles.new_game()
	await process_frame
	var rects: Array[Rect2] = []
	ok = true
	for k in 4:
		var q: Rect2 = home.quit_rect(k)
		ok = ok and window.encloses(q) and q.size.x > 40 and home.button_rects()[k].encloses(q)
		rects.append(q)
	_check(where + "each game in progress has a Quit area inside its button", ok)
	_click(home, rects[1].get_center())
	var dialog: Array[Rect2] = home.dialog_rects()
	_check(where + "Quit opens the window and quits nothing yet", home.asking == "wordle" and app.wordle.in_progress() and window.encloses(dialog[0]) and dialog[0].encloses(dialog[1]) and dialog[0].encloses(dialog[2]) and not dialog[1].intersects(dialog[2]) and home.visible)
	_click(home, home.button_rects()[3].get_center())
	_check(where + "while asking, other presses do nothing", home.asking == "wordle" and home.visible and app.tiles.in_progress())
	_click(home, dialog[1].get_center())
	_check(where + "Keep playing closes the window and keeps the game", home.asking == "" and app.wordle.in_progress())
	_click(home, rects[1].get_center())
	_key(KEY_ESCAPE)
	_check(where + "Escape keeps the game", home.asking == "" and app.wordle.in_progress())
	_click(home, rects[1].get_center())
	_click(home, dialog[2].get_center())
	_check(where + "Quit in the window quits that game only", home.asking == "" and not app.wordle.in_progress() and app.game.in_progress() and app.bee.in_progress() and app.tiles.in_progress() and home.quit_rect(1) == Rect2())
	for k in [0, 2, 3]:
		_click(home, home.quit_rect(k).get_center())
		_click(home, dialog[2].get_center())
	_check(where + "Sudoku, Word Hive and 2048 quit the same way", not app.game.in_progress() and not app.bee.in_progress() and not app.tiles.in_progress() and app.tiles.best >= 0)
	_click(home, home.button_rects()[1].get_center())
	_check(where + "a quit game starts afresh from the picker", app.get_node("WordleScreen").visible and app.wordle.in_progress() and app.wordle.guesses.is_empty())
	app.queue_free()
	await process_frame
	var g := Game.new()
	g.new_game("Easy")
	g.clear()
	var w := Wordle.new()
	w.new_game()
	w.clear()
	var b := Bee.new()
	b.new_game()
	b.clear()
	var t := Tiles.new()
	t.new_game()
	t.move(Tiles.LEFT)
	t.move(Tiles.UP)
	var best := t.best
	t.clear()
	_check("clear() leaves nothing in progress", not g.in_progress() and not w.in_progress() and not b.in_progress() and not t.in_progress() and t.best == best)

func _palette() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://palette/palette.json"))
	for dark in [true, false]:
		Style.set_dark(dark)
		var mode := "dark" if dark else "light"
		var ok := true
		for role in data.roles:
			ok = ok and Style.color(role) == Color(data.roles[role][mode])
		_check(mode + " palette roles", ok)
		for i in 13:
			ok = ok and _contrast(&"deep" if i < 4 else &"mark_text", "tile%d" % i) >= 7.0
		_check(mode + " tile contrast", ok)
		var readable := true
		for fill in [&"cell", &"select", &"same", &"peer"]:
			for ink in [&"given", &"entry", &"note", &"conflict"]:
				readable = readable and _contrast(ink, fill) >= 4.5
		for fill in [&"entry", &"guess", &"hive"]:
			readable = readable and _contrast(&"bg", fill) >= 4.5
		for fill in [&"key", &"key_down", &"miss", &"same"]:
			readable = readable and _contrast(&"text", fill) >= 4.5
		for fill in [&"hit", &"near"]:
			readable = readable and _contrast(&"mark_text", fill) >= 4.5
		_check(mode + " Sudoku, word clues and button contrast", readable)
	Style.sync()

func _contrast(ink: StringName, fill: StringName) -> float:
	var a := Style.color(ink).srgb_to_linear().get_luminance()
	var b := Style.color(fill).srgb_to_linear().get_luminance()
	return (maxf(a, b) + 0.05) / (minf(a, b) + 0.05)

func _mini_core() -> void:
	var m := Mini.new()
	m.load_puzzle(0)
	_check("Mini Crossword plays this app's deck", m.tone == Edition.TONE)
	var shape := Mini.new()
	shape.grid = "#abcd" + "efghi".repeat(3) + "jklm#"
	_check("Mini Crossword numbers any grid shape", shape.starts == [1,5,10,15,20,1,2,3,4,5] and shape.numbers == [1,5,6,7,8,1,2,3,4,5] and shape.across == 5 and shape.cells(0) == [1,2,3,4] and shape.cells(9) == [5,10,15,20] and shape.cells(5) == [1,6,11,16,21])
	shape.letters = ".".repeat(25)
	shape.select_entry(0)
	shape.select(6)
	_check("Mini Crossword picks the entry under a tapped cell", shape.entry == 1 and shape.cell == 6)
	shape.select(6)
	_check("Mini Crossword switches direction on the same cell", shape.entry == 5)
	for deck in Words.DECKS:
		var path := "res://data/mini_%s.txt" % deck
		_check(deck + " grids are here exactly when it is this app's deck", FileAccess.file_exists(path) == (deck == Edition.TONE))
		if not FileAccess.file_exists(path):
			continue
		var boards := FileAccess.get_file_as_string("res://data/mini_%s.txt" % deck).split("\n",false)
		var unique := {}
		var valid := boards.size() == 730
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
		_check(deck+" grids are unique and fully clued",valid and unique.size()==730)
	Mini.save_path = _path+".mini"
	m = Mini.new()
	var other := ConfigFile.new()  # letters an older version kept for the other deck's crossword 15
	other.set_value("sick" if Edition.TONE == "tame" else "tame", "puzzle", 15)
	other.set_value("sick" if Edition.TONE == "tame" else "tame", "letters", "abcde".repeat(5))
	other.save(Mini.save_path)
	m.load_puzzle(15,2)
	_check("Mini Crossword never shows the other deck's letters",not m.in_progress() and m.letters==".".repeat(25))
	var start := m.grid
	var first := m.starts[0]
	m.type_letter(start[first])
	m.load_puzzle(15,2)
	_check("Mini Crossword resumes",m.letters[first]==start[first] and m.number==2)
	m.load_puzzle(16,3)
	_check("Mini Crossword moves on to another puzzle",not m.in_progress() and m.grid!=start)
	m.load_puzzle(15,2)
	var file := FileAccess.open(Mini.save_path,FileAccess.WRITE)
	file.store_string("[%s]\npuzzle=15\nletters=\"AB\"\n" % Edition.TONE)
	file.close()
	m.load_puzzle(15,2)
	_check("Mini Crossword ignores damaged letters",not m.in_progress() and m.letters==".".repeat(25))
	DirAccess.remove_absolute(Mini.save_path)
	Mini.save_path=""

func _mini_ui(size: Vector2i) -> void:
	root.size=size
	var app := await _open()
	var home: Control = app.get_node("HomeScreen")
	var mini: Control = app.get_node("MiniScreen")
	_click(home,home.button_rects()[4].get_center())
	_check("Mini Crossword opens",mini.visible)
	_click(mini,mini.hit_rect(app.mini.cell).get_center())
	_check("Mini Crossword direction switches",app.mini.entry>=app.mini.across)
	_click(mini,mini.hit_rect(&"new").get_center())
	_check("Mini Crossword check",mini.checks)
	for i in 25-app.mini.grid.count("#"):
		_click(mini,mini.hit_rect(app.mini.grid[app.mini.cell]).get_center())
	_check("Mini Crossword solved",app.mini.solved())
	var before: int = app.mini.value
	_check("Mini Crossword offers Next once solved",mini._top_action()=="Next ›")
	_click(mini,mini.hit_rect(&"new").get_center())
	_check("Mini Crossword Next brings up another crossword",not app.mini.solved() and not app.mini.in_progress() and app.mini.value!=before and app.mini.number==2 and mini._top_action()=="Check")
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
	_check("Sequence differs per game", SharedSeed.sequence(42, "bee", 0) != SharedSeed.sequence(42, "wordle", 0))
	# the state: first run, persistence, damaged and old files
	SeedState.save_path = _path + ".seed"
	DirAccess.remove_absolute(SeedState.save_path)
	var s := SeedState.restore()
	_check("a first run makes a seed and saves it", SharedSeed.normalize(s.code) == s.code and s.counts.is_empty() and FileAccess.file_exists(SeedState.save_path))
	_check("a restart keeps the seed", SeedState.restore().code == s.code)
	s.advance("wordle")
	s.advance("wordle")
	s.advance("bee")
	var back := SeedState.restore()
	_check("a restart keeps every game's counter", back.counts == {"wordle": 2, "bee": 1} and back.count("sudoku") == 0 and back.count("wordle") == 2)
	_check("the next puzzle follows the counter", s.value("wordle") == SharedSeed.sequence(SharedSeed.number(s.code), "wordle", 2) and s.value("tiles") == SharedSeed.sequence(SharedSeed.number(s.code), "tiles", 0) and s.value("wordle") != s.value("bee"))
	_check("a seed is entered, and every counter starts over", s.set_code("001 234") and s.code == "001234" and s.counts.is_empty() and SeedState.restore().code == "001234" and SeedState.restore().counts.is_empty())
	s.advance("tiles")
	_check("a bad seed changes nothing", not s.set_code("G2-xyz") and not s.set_code("K7M-4QX") and not s.set_code("") and s.code == "001234" and s.count("tiles") == 1)
	s.generate()
	_check("a generated seed starts every counter over", SharedSeed.normalize(s.code) == s.code and s.counts.is_empty() and SeedState.restore().code == s.code)
	var junk := ["", "not a cfg [[[", "[1, 2]", char(0) + char(255) + "{", "[sequence]\nseed=7\ncounts=3\n", "[sequence]\nseed=\"G2-12\"\n", "[sequence]\nseed=[1]\ncounts=\"x\"\n"]
	for text: String in junk:
		var file := FileAccess.open(SeedState.save_path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var fresh := SeedState.restore()
		_check_quiet(SharedSeed.normalize(fresh.code) == fresh.code and fresh.counts.is_empty() and SeedState.restore().code == fresh.code)
	_check("a damaged seed file falls back to a fresh seed that is saved", _quiet_failed == 0)
	var file := FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=\"K7M-4QX\"\ncounts={\n\"wordle\": 3\n}\n")
	file.close()
	var old := SeedState.restore()
	_check("an older letters seed is replaced by a fresh six-digit one", old.code.length() == 6 and old.code.is_valid_int() and old.counts.is_empty() and SeedState.restore().code == old.code)
	_quiet_failed = 0
	for older: String in ["123-456", " 123 456", "G2-00012345", "12345", "1234567"]:
		file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
		file.store_string("[sequence]\nseed=\"%s\"\ncounts={\n\"wordle\": 3\n}\n" % older)
		file.close()
		var redone := SeedState.restore()
		var cfg := ConfigFile.new()
		cfg.load(SeedState.save_path)
		_check_quiet(redone.code.length() == 6 and redone.code.is_valid_int() and redone.counts.is_empty() and cfg.get_value("sequence", "seed", "") == redone.code)
	_check("a saved seed that is not exactly six digits (123-456 too) is replaced, counts cleared, and saved", _quiet_failed == 0)
	file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=123456\ncounts={\n\"wordle\": 3\n}\n")
	file.close()
	_check("a seed saved as a six-digit number keeps its counts", SeedState.restore().code == "123456" and SeedState.restore().counts == {"wordle": 3})
	file = FileAccess.open(SeedState.save_path, FileAccess.WRITE)
	file.store_string("[sequence]\nseed=\"043981\"\ncounts={\n\"wordle\": \"x\",\n\"nonsense\": 2,\n\"bee\": -1,\n\"tiles\": 2.5,\n\"mini\": 3\n}\n")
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
		var w := Wordle.new()
		var w2 := Wordle.new()
		var w3 := Wordle.new()
		w.new_game(a.value("wordle"))
		w2.new_game(b.value("wordle"))
		w3.new_game(next.value("wordle"))
		_check("Word Guess %s: same seed, same word; next number, another" % deck, w.answer == w2.answer and w.answer != w3.answer)
		var h := Bee.new()
		var h2 := Bee.new()
		var h3 := Bee.new()
		h.new_game(a.value("bee"))
		h2.new_game(b.value("bee"))
		h3.new_game(next.value("bee"))
		_check("Word Hive %s: same seed, same hive; next number, another" % deck, h.center == h2.center and h.outer == h2.outer and (h.center != h3.center or h.outer != h3.outer))
		var m := Mini.new()
		var m2 := Mini.new()
		var m3 := Mini.new()
		m.load_puzzle(a.value("mini"))
		m2.load_puzzle(b.value("mini"))
		m3.load_puzzle(next.value("mini"))
		_check("Mini Crossword %s: same seed, same grid; next number, another" % deck, m.grid == m2.grid and m.grid != m3.grid)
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
	for name: String in ["seed", "game", "wordle", "bee", "tiles", "mini"]:
		files[name] = OS.get_cache_dir().path_join("gamemind-%d-seeded-%s" % [OS.get_process_id(), name])
		DirAccess.remove_absolute(files[name])
	SeedState.save_path = files.seed
	Game.save_path = files.game
	Wordle.save_path = files.wordle
	Bee.save_path = files.bee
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
	_check(where + "an entered seed becomes the seed", app.seeds.code == "004217" and screen._seed.text == "004 217" and app.seeds.counts.is_empty())
	screen._new()
	_check(where + "New seed makes another valid seed", app.seeds.code != "004217" and SharedSeed.normalize(app.seeds.code) == app.seeds.code and app.seeds.code.length() == 6 and screen._seed.text == SharedSeed.display(app.seeds.code))
	screen._copy()
	_check(where + "Copy puts the seed on the clipboard", DisplayServer.get_name() == "headless" or DisplayServer.clipboard_get() == app.seeds.code)
	_key(KEY_ESCAPE)
	_check(where + "Escape leaves the Seed screen", _only(app, "HomeScreen"))
	_click(home, home.seed_rect().get_center())
	# every game takes its puzzles from the seed
	app._set_seed("001234")
	var number := 1234
	var level := Game.new()
	level.new_game("Easy", SharedSeed.sequence(number, "sudoku", 0))
	var deck := Wordle.new()
	deck.new_game(SharedSeed.sequence(number, "wordle", 0))
	var hive := Bee.new()
	hive.new_game(SharedSeed.sequence(number, "bee", 0))
	var start := Tiles.new()
	start.new_game("", SharedSeed.sequence(number, "tiles", 0))
	var cross := Mini.new()
	cross.load_puzzle(SharedSeed.sequence(number, "mini", 0))
	app._game_chosen("sudoku")
	_check(where + "Sudoku asks for a level first", _only(app, "LevelScreen"))
	app._level_chosen("Easy")
	for game: String in ["wordle", "bee", "tiles", "mini"]:
		app._show(home)
		app._game_chosen(game)
	_check(where + "every game opens on puzzle 1 of the seed", app.game.givens == level.givens and app.wordle.answer == deck.answer and app.bee.center == hive.center and app.bee.outer == hive.outer and app.tiles.grid == start.grid and app.mini.grid == cross.grid and app.mini.number == 1)
	_check(where + "each game counted one puzzle", app.seeds.counts == {"sudoku": 1, "wordle": 1, "bee": 1, "tiles": 1})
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
	var answer: String = app.wordle.answer
	app.wordle.guess(answer)
	var word: Control = app.get_node("WordleScreen")
	_check(where + "a solved Word Guess offers Next", app.wordle.won() and word._top_action() == "Next ›")
	await _later()
	deck.new_game(SharedSeed.sequence(number, "wordle", 1))
	_check(where + "Word Guess brings up the next word of the seed", app.wordle.answer == deck.answer and app.wordle.answer != answer and app.wordle.guesses.is_empty() and app.seeds.count("wordle") == 2)
	for w: String in app.bee.possible.duplicate():
		app.bee.submit(w)
	_check(where + "a completed Word Hive is finished", app.bee.finished() and not app.bee.in_progress())
	await _later()
	hive.new_game(SharedSeed.sequence(number, "bee", 1))
	_check(where + "Word Hive brings up the next hive of the seed", app.bee.center == hive.center and app.bee.outer == hive.outer and app.bee.found.is_empty() and app.seeds.count("bee") == 2)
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
	_check(where + "a finished Mini Crossword is solved", app.mini.solved())
	await _later()
	cross.load_puzzle(SharedSeed.sequence(number, "mini", 1))
	_check(where + "Mini Crossword brings up the next crossword of the seed", app.mini.value == cross.value and app.mini.value != puzzle and app.mini.grid == cross.grid and not app.mini.solved() and app.mini.number == 2 and app.seeds.count("mini") == 1)
	_check(where + "the games after solving are not left on a finished board", not app.wordle.finished() and not app.bee.finished() and not app.tiles.over() and not app.game.solved() and not app.mini.solved())
	# a lost Word Guess keeps its answer until Next; Next deals now, and the pause then deals nothing more
	var lost: String = app.wordle.answer
	var wrong := ""
	for candidate in Words.wordle_answers():
		if candidate != lost:
			wrong = candidate
			break
	for i in Wordle.TRIES:
		app.wordle.guess(wrong)
	await _later()
	_check(where + "a lost Word Guess is kept on screen with Next offered", app.wordle.lost() and app.wordle.answer == lost and app.seeds.count("wordle") == 2 and word._top_action() == "Next ›")
	app.wordle.new_game(SharedSeed.sequence(number, "wordle", 1))
	app.next_delay = 60.0
	var gone: String = app.wordle.answer
	app.wordle.guess(gone)
	app._show(app.get_node("WordleScreen"))
	_click(word, word.hit_rect(&"new").get_center())
	deck.new_game(SharedSeed.sequence(number, "wordle", 2))
	_check(where + "the Next button deals the next word at once", app.wordle.answer == deck.answer and app.wordle.answer != gone and app.seeds.count("wordle") == 3)
	# a restart resumes the unsolved puzzles and moves on from the saved counters
	var sudoku_before: PackedInt32Array = app.game.givens
	var hive_found: Array[String] = [app.bee.possible[0]]
	app.bee.submit(hive_found[0])
	app.mini.type_letter(app.mini.grid[app.mini.cell])
	app.game.save()
	app.mini.save()
	var counts: Dictionary = app.seeds.counts.duplicate()
	var seed_code: String = app.seeds.code
	var open_answer: String = app.wordle.answer
	var mini_letters: String = app.mini.letters
	app.queue_free()
	await process_frame
	app = await _open()
	_check(where + "a restart opens on the picker with the same seed and counters", _only(app, "HomeScreen") and app.seeds.code == seed_code and app.seeds.counts == counts)
	_check(where + "a restart resumes each unsolved puzzle", app.game.givens == sudoku_before and app.wordle.answer == open_answer and app.bee.found == hive_found and app.mini.letters == mini_letters and app.mini.value == cross.value and app.mini.number == 2)
	app._game_chosen("wordle")
	app._game_chosen("bee")
	_check(where + "opening a game in progress deals nothing", app.seeds.counts == counts and app.wordle.answer == open_answer)
	app.next_delay = 0.0
	app.wordle.guess(app.wordle.answer)
	await _later()
	deck.new_game(SharedSeed.sequence(number, "wordle", 3))
	_check(where + "after a restart the next puzzle follows the saved counter", app.wordle.answer == deck.answer and app.seeds.count("wordle") == 4)
	# a solved game left unplayed is replaced on open, never shown dead
	app.next_delay = 60.0
	app.wordle.guess(app.wordle.answer)
	var done: String = app.wordle.answer
	app._game_chosen("wordle")
	_check(where + "opening a solved game brings up the next puzzle", app.wordle.answer != done and not app.wordle.finished() and app.seeds.count("wordle") == 5)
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
	_check(where + "a new seed clears every game and counter", app.seeds.counts.is_empty() and not app.game.in_progress() and app.wordle.answer == "" and app.bee.center == "" and app.tiles.grid.is_empty() and not app.mini.in_progress() and app.mini.number == 1)
	app._set_seed("001234")
	app._game_chosen("wordle")
	deck.new_game(SharedSeed.sequence(number, "wordle", 0))
	_check(where + "entering the same seed again restarts its sequence", app.wordle.answer == deck.answer and app.seeds.count("wordle") == 1)
	app.queue_free()
	await process_frame
	for name: String in files:
		DirAccess.remove_absolute(files[name])
	SeedState.save_path = ""
	Game.save_path = ""
	Wordle.save_path = ""
	Bee.save_path = ""
	Tiles.save_path = ""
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
	home.asking = "wordle"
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
	var ws: Control = app.get_node("WordleScreen")
	app._game_chosen("wordle")
	var kb: Rect2 = ws.keyboard_rect()
	var tiles: Array = ws._tiles
	var board := _union(tiles)
	var key: Vector2 = ws.key_size(true)
	_check(where + "stacked Word Guess keys are a tenth of the window tall, or 44 points (%s)" % key, ws.wide() or key.y >= minf(minf(0.1 * size.y, 1.5 * key.x), 44 * Style.scale()) - 0.5)
	_check(where + "Word Guess tiles grow with the window, beside or above the keyboard (tile %.0f, uses %s)" % [tiles[0].size.x, board.merge(kb).size], window.encloses(board.merge(kb)) and tiles[0].size.x >= short / (14 if ws.wide() else 12) and not board.intersects(kb) and kb.position.y > ws.bar_height() and maxf(board.merge(kb).size.x / size.x, board.merge(kb).size.y / size.y) >= 0.75)
	var bs: Control = app.get_node("BeeScreen")
	app._game_chosen("bee")
	bs._layout()
	var hits: Array = []
	for h: Array in bs._hits.slice(2):
		hits.append(h[0])
	var comb := hits.slice(0, 7)
	var buttons := hits.slice(7)
	_check(where + "the Word Hive grows with the window and keeps its buttons tall (radius %.0f, buttons %s)" % [bs._radius, buttons[0]], window.encloses(_union(hits).merge(bs._list)) and bs._radius >= short / (15 if least else 12) and buttons[0].size.y >= touch and not _overlaps(comb, buttons) and not _overlaps(comb + buttons, [bs._list, bs._bar]))
	var whole := true
	for k in 3:
		var b: Rect2 = buttons[k]
		whole = whole and Style.strong_width(["Delete", "Shuffle", "Enter"][k], minf(Style.px(bs, &"label"), 0.5 * b.size.y)) <= 0.86 * b.size.x
	_check(where + "the Word Hive buttons show whole labels", whole)
	var lines: Array = bs.rules_lines()
	var ranked := lines.filter(func(l: Array) -> bool: return l[2] != "")
	var inside_list := lines.all(func(l: Array) -> bool: return l[1] + 0.7 * l[3] <= bs._list.end.y and Style.width(l[0], l[3]) <= bs._list.size.x + 0.5)
	_check(where + "a fresh Word Hive shows the rules where the found words go", app.bee.found.is_empty() and not lines.is_empty() and inside_list and (size.x < 1.2 * size.y or " ".join(lines.slice(0, lines.size() - ranked.size()).map(func(l: Array) -> String: return l[0])) == " ".join(bs.RULES)))
	if size.x >= 1.2 * size.y and size.y >= 600:
		_check(where + "a fresh wide Word Hive also lists the points each rank needs (%d ranks, to y %.0f of %.0f)" % [ranked.size(), lines[-1][1], bs._list.end.y], ranked.size() == Bee.RANKS.size() - 1 and ranked[-1][2] == str(app.bee.total))
	var said := true
	for text in ["Not a letter of the hive.", "Missing the middle letter.", "Not in the word list.", "Already found.", "Pangram! +14"]:
		said = said and Style.width(text, Style.px(bs, &"body")) <= bs._say_w
	_check(where + "every Word Hive message fits whole", said)
	for w: String in app.bee.possible:
		app.bee.submit(w)
	var shown: Dictionary = bs.found_places()
	var inside := true
	for place: Array in shown["words"]:
		inside = inside and bs._list.grow(0.5).encloses(Rect2(place[1], place[2] - 0.5 * Style.px(bs, &"body"), Style.width(place[0], Style.px(bs, &"body")), Style.px(bs, &"body")))
	var hidden: int = app.bee.found.size() - shown["words"].size()
	var more_end: float = shown["more_at"].x + Style.width(shown["more"], Style.px(bs, &"small"))
	_check(where + "every found word is shown or counted in +N more (%d shown, %s)" % [shown["words"].size(), shown["more"]], inside and not shown["words"].is_empty() and (shown["more"] == ("+%d more" % hidden if hidden > 0 else "")) and more_end <= bs._list.end.x + 0.5)
	app.bee.clear()
	var ts: Control = app.get_node("TilesScreen")
	app._game_chosen("tiles")
	var square: Rect2 = ts.board_rect()
	_check(where + "the 2048 board takes most of the short side (%.0f)" % square.size.x, window.encloses(square.merge(ts._score_box).merge(ts._best_box)) and square.size.x >= 0.7 * short and not _overlaps([square], [ts._score_box, ts._best_box]) and square.position.y > ts.bar_height())
	var ms: Control = app.get_node("MiniScreen")
	app._game_chosen("mini")
	kb = ms.keyboard_rect()
	var grid := Rect2(ms._origin, Vector2.ONE * ms._side)
	_check(where + "the Mini Crossword grid grows with the window, clear of the clue and keyboard (%s, clue %s, keys %s)" % [grid, ms._clue, kb], window.encloses(grid.merge(ms._clue).merge(kb)) and grid.size.x >= (0.42 if least else 0.5 if size.x >= 1.6 * size.y else 0.55) * short and not _overlaps([grid, ms._clue], [kb]) and not grid.intersects(ms._clue) and grid.position.y > ms.bar_height())
	await _history_fit(app, where, window, touch)
	app._open_seed()
	await process_frame
	await process_frame
	var column: Control = app.get_node("SeedScreen").find_children("*", "VBoxContainer", true, false)[0]
	_check(where + "the Seed screen fits without scrolling", window.encloses(Rect2(column.global_position, column.size)))
	app.queue_free()
	await process_frame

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
	for name in ["wordle", "mini"]:
		app._game_chosen(name)
		var screen: Control = app.get_node("WordleScreen" if name == "wordle" else "MiniScreen")
		var kb: Rect2 = screen.keyboard_rect()
		var stacked: Vector2 = screen.key_size(name == "wordle")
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
	_check(where + "the Seed screen fits unscrolled with a message showing", window.encloses(Rect2(column.global_position, column.size)) and seed_screen._message.visible)
	app.queue_free()
	await process_frame

# Mid-game resizes (phone both ways, the smallest window, desktop, TV): every tap still lands on what is drawn.
func _resize_ui() -> void:
	var chain := [Vector2i(390, 844), Vector2i(1280, 800), Vector2i(844, 390), Vector2i(320, 400), Vector2i(1920, 1080),
		Vector2i(768, 1024), Vector2i(1000, 900), Vector2i(700, 500), Vector2i(2560, 1080), Vector2i(667, 375)]
	var app := await _open()
	root.min_size = Vector2i.ZERO
	var ws: Control = app.get_node("WordleScreen")
	var bs: Control = app.get_node("BeeScreen")
	var ms: Control = app.get_node("MiniScreen")
	var play: Control = app.get_node("PlayScreen")
	var landed := {"Word Guess keys": 0, "Word Hive letters and Delete": 0, "Mini squares and keys": 0, "Sudoku squares and keys": 0}
	for size: Vector2i in chain:
		root.size = size
		app._game_chosen("wordle")
		await process_frame
		ws.typed = ""
		for c in "qazmp":
			_click(ws, ws.hit_rect(c).get_center())
		_click(ws, ws.hit_rect(&"delete").get_center())
		if ws.typed == "qazm":
			landed["Word Guess keys"] += 1
		ws.typed = ""
		app._game_chosen("bee")
		await process_frame
		bs.typed = ""
		var first: String = app.bee.center
		var second: String = app.bee.outer[2]
		_click(bs, bs.hit_rect(first).get_center())
		_click(bs, bs.hit_rect(second).get_center())
		_click(bs, bs.hit_rect(&"delete").get_center())
		if bs.typed == first:
			landed["Word Hive letters and Delete"] += 1
		bs.typed = ""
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
	var w := Wordle.new()
	w.new_game(21, origin)
	var wrong := ""
	for a in Words.wordle_answers():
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
		w.guess(wrong if wrong != answer else Words.wordle_answers()[0])
	_check("history: a lost Word Guess is kept as not solved", w.history.size() == 2 and w.history[-1]["state"] == "lost" and w.history[-1]["answer"] == answer and w.history[-1]["guesses"].size() == 6)
	w.new_game(23, origin)
	w.guess(Words.wordle_answers()[0] if Words.wordle_answers()[0] != w.answer else Words.wordle_answers()[1])
	w.new_game(24, origin)
	_check("history: a Word Guess dropped after a guess is kept as given up", w.history.size() == 3 and w.history[-1]["state"] == "gave_up" and w.history[-1]["tone"] == Edition.TONE and w.history[-1]["guesses"].size() == 1)
	w.clear()
	_check("history: clearing an untouched Word Guess adds nothing", w.history.size() == 3)
	# Word Hive
	var b := Bee.new()
	b.new_game(31, origin)
	b.submit(b.possible[0])
	_check("history: a Word Hive in progress is not in history", b.history.is_empty())
	for word in b.possible:
		b.submit(word)
	e = b.history[-1] if not b.history.is_empty() else {}
	_check("history: a complete Word Hive keeps its letters, found words and full list", b.history.size() == 1 and e["state"] == "solved" and e["found"] == e["possible"] and e["center"] == b.center and e["outer"] == Array(b.outer) and e["score"] == b.total and e["total"] == b.total and e["rank"] == "Complete")
	var list := b.possible.duplicate()
	b.new_game(32, origin)
	b.submit(b.possible[2])
	var puzzle := b.possible.duplicate()
	b.new_game(33, origin)
	e = b.history[-1]
	_check("history: a Word Hive dropped with words found is kept as given up with the full list", b.history.size() == 2 and e["state"] == "gave_up" and e["found"].size() == 1 and e["possible"] == Array(puzzle) and e["score"] < e["total"] and list.size() > 0)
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
	# Mini Crossword
	var m := Mini.new()
	m.seed_code = "123456"
	m.load_puzzle(15, 4)
	m.type_letter(m.grid[0])
	_check("history: a Mini Crossword in progress is not in history", m.history.is_empty())
	_solve_mini(m)
	e = m.history[-1] if not m.history.is_empty() else {}
	_check("history: a solved Mini Crossword keeps its grid, deck and number", m.solved() and m.history.size() == 1 and e["state"] == "solved" and e["grid"] == m.grid and e["tone"] == Edition.TONE and e["origin"] == {"seed": "123456", "n": 4} and e["started"] > 0)
	m.type_letter("a")
	m.select(0)
	m.type_letter(m.grid[0])
	_check("history: typing on a solved Mini Crossword adds nothing", m.history.size() == 1)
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
	var w := Wordle.new()
	w.new_game(31, origin)
	var answer := w.answer
	w.guess(Words.wordle_answers()[0] if Words.wordle_answers()[0] != answer else Words.wordle_answers()[1])
	w.clear()
	w.new_game(31, origin)
	_check("history: the same Word Guess dealt again hides the entry with its answer", w.answer == answer and w.history.size() == 1 and w.history[-1]["answer"] == answer and w.shown_history().is_empty())
	w.new_game(32, origin)
	_check("history: an untouched replay dropped shows the old entry again", w.shown_history().size() == 1)
	var b := Bee.new()
	b.new_game(31, origin)
	var hive := b.center + "".join(b.outer)
	b.submit(b.possible[0])
	b.clear()
	b.new_game(31, origin)
	_check("history: the same Word Hive dealt again hides the entry with its word list", b.center + "".join(b.outer) == hive and b.history.size() == 1 and b.shown_history().is_empty())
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
	Wordle.save_path = _path + ".hw"
	Bee.save_path = _path + ".hb"
	Tiles.save_path = _path + ".ht"
	Mini.save_path = _path + ".hm"
	var g := Game.new()
	g.new_game("Easy", 11, origin)
	_solve_sudoku(g)
	g.new_game("Easy", 12, origin)
	var w := Wordle.new()
	w.new_game(21, origin)
	w.guess(w.answer)
	w.new_game(22, origin)
	var b := Bee.new()
	b.new_game(31, origin)
	for word in b.possible:
		b.submit(word)
	var t := Tiles.new()
	t.new_game("", 41, origin)
	_play_out(t)
	var m := Mini.new()
	m.seed_code = "123456"
	m.load_puzzle(5, 3)
	_solve_mini(m)
	_check("history: every game saves its history and restores it", Game.restore().history == g.history and Wordle.restore().history == w.history and Bee.restore().history == b.history and Tiles.restore().history == t.history and _mini_history_back() == m.history and not g.history.is_empty() and not m.history.is_empty())
	var back := Wordle.restore()
	_check("history: a restored Word Guess goes on with its puzzle and adds no copy of it", back.answer == w.answer and back.origin == origin and back.history.size() == 1 and back.started == w.started)
	var won := Wordle.new()
	won.new_game(5, origin)
	won.guess(won.answer)
	won.save()
	var again := Wordle.restore()
	again.guess("zzzzz")
	_check("history: a finished puzzle restored is not logged a second time", again.history.size() == 1 and Wordle.restore().history.size() == 1)
	# Mini: a new seed wipes the letters but keeps the history.
	Mini.wipe()
	_check("history: a new seed wipes Mini Crossword letters but keeps its history", _mini_history_back() == m.history and not FileAccess.get_file_as_string(Mini.save_path).contains("letters"))
	# Old saves carry no history and load as an empty list.
	var legacy := {
		Game.save_path: {"level": "Easy", "givens": Array(g.givens), "grid": Array(g.grid), "notes": Array(g.notes)},
		Wordle.save_path: {"tone": Edition.TONE, "answer": "crane", "guesses": ["slate"]},
		Bee.save_path: {"tone": Edition.TONE, "center": b.center, "outer": Array(b.outer), "found": []},
		Tiles.save_path: {"grid": [2, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0], "score": 4, "best": 8},
	}
	for path: String in legacy:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(legacy[path]))
		file.close()
	var old_game := Game.restore()
	var old_wordle := Wordle.restore()
	var old_bee := Bee.restore()
	var old_tiles := Tiles.restore()
	_check("history: old saves without history load with an empty history", old_game.history.is_empty() and not old_game.givens.is_empty() and old_wordle.history.is_empty() and old_wordle.answer == "crane" and old_bee.history.is_empty() and old_bee.center == b.center and old_tiles.history.is_empty() and old_tiles.score == 4)
	_check("history: an old save still has no origin or start time", old_wordle.origin.is_empty() and old_wordle.started == 0)
	var file := FileAccess.open(Mini.save_path, FileAccess.WRITE)
	file.store_string("[%s]\npuzzle=15\nletters=\"%s\"\n" % [Edition.TONE, ".".repeat(25)])
	file.close()
	var old_mini := Mini.new()
	old_mini.load_puzzle(15, 2)
	_check("history: an old Mini Crossword save without history loads with an empty history", old_mini.history.is_empty())
	# Damaged history: bad entries are dropped, the live puzzle loads.
	var good := Wordle.restore()
	good.new_game(5, origin)
	good.guess(good.answer)
	good.new_game(6, origin)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Wordle.save_path))
	var bad: Array = [5, "x", {"state": "won"}, {"state": "won", "ended": 1, "started": 0, "origin": {}, "tone": "tame", "answer": "toolong", "guesses": []}]
	saved["history"] = bad + saved["history"]
	file = FileAccess.open(Wordle.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var tough := Wordle.restore()
	_check("history: damaged history entries are dropped and the rest loads", tough.history.size() == good.history.size() and good.history.size() == 2 and tough.answer == good.answer)
	saved["history"] = "nonsense"
	file = FileAccess.open(Wordle.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	_check("history: a history that is not a list loads as empty", Wordle.restore().history.is_empty() and Wordle.restore().answer == good.answer)
	# The cap: only the newest History.CAP puzzles are kept, by play and on load.
	var capped := Wordle.new()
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
	file = FileAccess.open(Wordle.save_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(saved))
	file.close()
	var trimmed := Wordle.restore()
	_check("history: an over-long saved history loads as its newest %d" % History.CAP, trimmed.history.size() == History.CAP and trimmed.history[-1]["origin"]["n"] == History.CAP + 30 and trimmed.history[0]["origin"]["n"] == 31)
	for path: String in [Game.save_path, Wordle.save_path, Bee.save_path, Tiles.save_path, Mini.save_path]:
		DirAccess.remove_absolute(path)
	Game.save_path = ""
	Wordle.save_path = ""
	Bee.save_path = ""
	Tiles.save_path = ""
	Mini.save_path = ""

# The Mini Crossword history as another Mini loads it from the save.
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
	var w: Wordle = app.wordle
	w.new_game(1, origin)
	w.guess(w.answer)
	w.new_game(2, origin)
	w.guess(Words.wordle_answers()[0] if Words.wordle_answers()[0] != w.answer else Words.wordle_answers()[1])
	w.new_game(3, {"seed": "123456", "n": 3})
	var b: Bee = app.bee
	b.new_game(1, origin)
	for word in b.possible:
		b.submit(word)
	b.new_game(2, origin)
	b.submit(b.possible[0])
	b.new_game(3, {"seed": "123456", "n": 3})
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

const _SCREENS := {"sudoku": "PlayScreen", "wordle": "WordleScreen", "bee": "BeeScreen", "tiles": "TilesScreen", "mini": "MiniScreen"}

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
	var current := {"sudoku": app.game.givens, "wordle": app.wordle.answer, "bee": Array(app.bee.possible), "tiles": Array(app.tiles.grid), "mini": app.mini.grid}
	for id: String in _SCREENS:
		app._game_chosen(id)
		if id == "sudoku":
			_check(where + "sudoku: the puzzle in progress is shown on its own screen", _only(app, "PlayScreen"))
		var model: Object = {"sudoku": app.game, "wordle": app.wordle, "bee": app.bee, "tiles": app.tiles, "mini": app.mini}[id]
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
				"wordle": leaked = leaked or e["answer"] == current["wordle"]
				"bee": leaked = leaked or e["possible"] == current["bee"]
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
	_check(where + "the games go on after the history", app.wordle.answer == current["wordle"] and Array(app.bee.possible) == current["bee"] and Array(app.tiles.grid) == current["tiles"] and app.mini.grid == current["mini"])
	# What it says about a puzzle.
	var info: Dictionary = history.describe("wordle", app.wordle.history[-2])
	var decks := func(details: Array) -> Array: return details.filter(func(d: Variant) -> bool: return String(d).ends_with(" deck"))
	_check(where + "a won Word Guess says how many tries it took, and names no deck (the app has one)", info["state"].begins_with("Solved in ") and decks.call(info["details"]).is_empty())
	var older: Dictionary = app.wordle.history[-2].duplicate()
	older["tone"] = "sick" if Edition.TONE == "tame" else "tame"
	_check(where + "a Word Guess of the other deck, from before the apps split, names its deck", decks.call(history.describe("wordle", older)["details"]) == [String(older["tone"]).capitalize() + " deck"])
	info = history.describe("sudoku", app.game.history[-1])
	_check(where + "a given-up Sudoku is marked as given up", info["state"] == "Gave up" and info["ink"] == &"conflict")
	# The same seed entered again deals a dropped puzzle again: its history must not give the answer away.
	app._set_seed("654321")
	app._game_chosen("wordle")
	var answer: String = app.wordle.answer
	var words: Array = Words.wordle_answers()
	app.wordle.guess(words[0] if words[0] != answer else words[1])
	app._set_seed("654321")
	app._game_chosen("wordle")
	_history_click(app, "wordle")
	var shows := false
	for k in history.count():
		history.index = k
		shows = shows or history.entry()["answer"] == answer
	_check(where + "the same seed entered again: the replayed Word Guess's answer is not in its history", app.wordle.answer == answer and app.wordle.history[-1]["answer"] == answer and history.count() == app.wordle.history.size() - 1 and not shows)
	_key(KEY_ESCAPE)
	app.queue_free()
	await process_frame

# Fit of the history screen and of its button in the bar of every game.
func _history_fit(app: Control, where: String, window: Rect2, touch: float) -> void:
	_fill_history(app)
	for id: String in _SCREENS:
		app._game_chosen(id)
		if id == "sudoku":
			var bar: Control = app.get_node("PlayScreen/TopBar")
			var pill: Rect2 = bar.history_rect()
			var back: Rect2 = bar._back_rect()
			var bar_px: float = bar._px()
			var widest := "Solved"
			for level: String in Puzzle.LEVELS:
				widest = level if Style.width(level, bar_px) > Style.width(widest, bar_px) else widest
			var gap: Rect2 = bar.name_gap(widest)
			var level_at := Rect2(pill.position.x - 0.45 * bar_px - Style.width(widest, bar_px), 0, Style.width(widest, bar_px), bar.size.y)
			_check(where + "sudoku: the history button is at the right end of the bar, clear of Levels, the name and the level (%s, %s)" % [pill, bar.history_label()], Rect2(Vector2.ZERO, bar.size).grow(0.5).encloses(pill) and absf(pill.end.x - bar.size.x) <= 0.5 and pill.position.x >= 0.5 * bar.size.x and not _overlaps([pill], [back, gap, level_at]) and not gap.intersects(level_at) and pill.size.x >= minf(2.2 * bar_px, 44 * Style.scale()) - 0.5 and pill.size.y >= bar.size.y - 0.5)
			if window.size.x / maxf(1.0, Style.force_scale) >= 375:  # a phone or wider shows the name whole
				_check(where + "sudoku: the name keeps its full size beside the history button (%s)" % bar.history_label(), gap.size.x >= Style.strong_width("Sudoku", bar_px) - 0.5)
		else:
			var screen: Control = app.get_node(_SCREENS[id])
			var pill: Rect2 = screen.hit_rect(&"history")
			var back: Rect2 = screen.hit_rect(&"back")
			var new: Rect2 = screen.hit_rect(&"new")
			var title: Rect2 = screen.title_rect()
			var w: float = size_of(screen).x
			var bar_rect := Rect2(0, 0, w, screen.bar_height())
			_check(where + "%s: the history button is at the right end, just left of New, clear of Games and the title (%s, %s, title %s)" % [id, pill, screen._history, title], bar_rect.grow(0.5).encloses(pill) and pill.position.x >= 0.5 * w and absf(pill.end.x - new.position.x) <= 0.5 and not _overlaps([pill], [back, new, title]) and not _overlaps([title], [back, new]) and pill.size.x >= 2.2 * Style.px(screen, &"label") - 0.5 and pill.size.y >= touch)
			var px := Style.px(screen, &"label")
			# Before 1.8.0 the button sat left with at least the `‹` pill; the title's room is never smaller than that.
			var before: float = w - back.size.x - Style.history_width("‹", px) - new.size.x - 0.6 * px
			_check(where + "%s: the title is not cut more than before (%s, room %.0f, was %.0f)" % [id, screen.title_shown(), screen._title_room(px), before], screen.title_shown() == screen._title() or screen._title_room(px) >= before - 0.5)
			if w / maxf(1.0, Style.force_scale) >= 375:  # a phone or wider still shows the game's name beside the button
				var room: float = screen._title_room(px)
				var whole: float = Style.strong_width(screen._title(), px)
				var tpx := px if whole <= room else maxf(Style.px(screen, &"small"), px * room / whole)
				_check(where + "%s: the game's name still shows (cut at worst) beside the history button (%s)" % [id, screen._history], room >= 3.0 * tpx and screen.title_shown() != "")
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
