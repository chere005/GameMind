## The rounded-corner check's scenes: every screen drawn with the real renderer at each display scale and window
## size, in dark and light, each saved as a PNG beside a list of its rounded shapes (AgentSuite's
## tools/round-check/godot/round_check.gd), which tools/round-check.sh then measures. It fails when an outline on
## a curve is under 2 pixels of the screen, a curve has hard steps or a bitmap is stretched.
## Scenes: the picker and its quit window, the levels, Sudoku with entries and a chosen cell, Word Guess with
## guesses, 2048 after some moves, the crossword with letters and checks, the seed screen, the history of each game
## (and an empty one) and the info screen (a focused row, an update found, the licence notices).
## Run through tools/round-check.sh, which keeps the window off-screen and unfocusable. Saves nothing: every
## save path is "", as in tests/test.gd.
extends SceneTree

const App := preload("res://ui/app.gd")

var _rc: Script
var _tag := ""
var _shots := 0
var _seen := {}

func _initialize() -> void:
	_rc = load(OS.get_environment("ROUND_CHECK_GD"))
	if _rc == null:
		push_error("ROUND_CHECK_GD is not set: run tools/round-check.sh")
		quit(1)
		return
	SeedState.save_path = ""
	Game.save_path = ""
	WordGuess.save_path = ""
	Mini.save_path = ""
	Tiles.save_path = ""
	App.start_path = ""
	App.place_window = false
	await _rc.hide_window(self)
	Style.rounds = []
	Style.shots = true
	for run: Dictionary in _rc.matrix():
		Style.force_scale = run["scale"]
		_rc.resize(self, run["px"])
		for dark: int in [1, 0]:
			Style.force_dark = dark
			Style.sync()
			_tag = "%s-%s" % [run["label"], "dark" if dark else "light"]
			seed(20261222)  # the same puzzles every run: a failure is there again on the next
			var app: Control = load("res://main.tscn").instantiate()
			app.get_node("Updater").os_name = "round-check"  # no update check: nothing here reads the network
			app.get_node("Updater").automatic = false
			root.add_child(app)
			await process_frame
			await _scenes(app)
			app.queue_free()
			await process_frame
	print("round check: %d shots, %d drawing lines seen" % [_shots, _seen.size()])
	quit()

func _scenes(app: Control) -> void:
	var home: Control = app.get_node("HomeScreen")
	await _shot(app, "home")
	app._set_seed("654321")
	app._game_chosen("sudoku")
	await _shot(app, "levels")
	app._level_chosen("Easy")
	var play: Control = app.get_node("PlayScreen")
	var placed := 0
	for i in 81:
		if placed < 6 and app.game.givens[i] == 0:
			app.game.place(i, 1 + (i + placed) % 9)  # some right, some in conflict
			placed += 1
			play.selected = i
	play.get_node("Board")._hover = 80  # the pointer's ring, in the board's own corner
	await _shot(app, "sudoku")
	play.selected = 0  # the chosen cell in the corner
	play.get_node("Board")._hover = -1
	await _shot(app, "sudoku-corner")
	app._deal("sudoku", "Easy")  # the one dropped goes to the history
	app._open_history("sudoku", play)
	await _shot(app, "sudoku-history")
	app._game_chosen("word_guess")
	var tried := 0
	for word: String in Words.word_guess_answers():
		if tried < 3 and word != app.word_guess.answer and app.word_guess.guess(word) == "":
			tried += 1
	await _shot(app, "word-guess")
	app._deal("word_guess")
	app._open_history("word_guess", app.get_node("WordGuessScreen"))
	await _shot(app, "word-guess-history")
	app._game_chosen("tiles")
	for k in 14:
		app.tiles.move([Vector2i.LEFT, Vector2i.DOWN, Vector2i.RIGHT, Vector2i.DOWN][k % 4])
	await _shot(app, "tiles")
	app._deal("tiles")
	app._open_history("tiles", app.get_node("TilesScreen"))
	await _shot(app, "tiles-history")
	app._game_chosen("mini")
	for letter: String in ["A", "E", "S"]:
		app.mini.type_letter(letter)
	app.get_node("MiniScreen").checks = true
	await _shot(app, "mini")
	app._open_history("mini", app.get_node("MiniScreen"))
	await _shot(app, "history-empty")
	app.mini.letters = app.mini.grid
	var solved := History.stamp(History.SOLVED, 0, {})
	solved.merge({"tone": app.mini.tone, "grid": app.mini.grid})
	app.mini.history.append(solved)
	await _shot(app, "mini-history")
	app._open_seed()
	await _shot(app, "seed")
	app.get_node("SeedScreen").receive("123456")  # its button is the bright one now
	app.get_node("SeedScreen")._field.grab_focus()
	await _shot(app, "seed-received")
	await _info(app, app.get_node("LicencesScreen"), app.get_node("Updater"))
	app._show(home)
	home.asking = "word_guess"
	await _shot(app, "home-quit")
	home.asking = ""

# The info screen behind the ⓘ as the Mac and Windows apps show it: Check for updates first, a button under the
# pointer, an update found (its bar at the bottom), and the licence notices. Nothing is fetched.
func _info(app: Control, screen: Control, updater: Control) -> void:
	updater.os_name = "macOS"
	app._show(screen)
	screen._focus = 0
	await _shot(app, "info")
	updater.offer = {"version": "99.0.0"}
	updater.refresh()
	screen._focus = -1
	await _shot(app, "info-update")
	updater.offer = {}
	updater.refresh()
	screen._set_reading(true)
	await _shot(app, "info-notices")
	updater.os_name = "round-check"

func _shot(app: Control, scene: String) -> void:
	app.refresh()
	for k in 3:
		await process_frame
	var found: Dictionary = await _rc.shoot(self, "%s-%s" % [_tag, scene], Style.rounds, ["res://ui/style.gd"])
	_seen.merge(found["sites"])
	_shots += 1
