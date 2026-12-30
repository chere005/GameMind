## Root: owns the games, the seed, background, safe area and visible screen; always opens on HomeScreen.
## The word games play this app's one deck (Edition.TONE); nothing chooses it.
## Deals every new puzzle from the seed (`_deal`) and the next one soon after a puzzle ends. Saves on focus-out/pause/close and writes start_path (read next launch before the window exists: no flash).
extends Control

const LevelScreen := preload("res://ui/level_screen/level_screen.gd")
const PlayScreen := preload("res://ui/play_screen/play_screen.gd")
const HomeScreen := preload("res://ui/home_screen/home_screen.gd")
const WordGuessScreen := preload("res://ui/word_guess_screen/word_guess_screen.gd")
const MiniScreen := preload("res://ui/mini_screen/mini_screen.gd")
const TilesScreen := preload("res://ui/tiles_screen/tiles_screen.gd")
const HistoryScreen := preload("res://ui/history_screen/history_screen.gd")

## Boot settings read next launch (project_settings_override); "" disables (tests).
static var start_path := "user://start.cfg"
static var place_window := true  ## tests that draw in a window of their own turn this off: the app then leaves its size and place alone

var game: Game
var word_guess: WordGuess
var tiles: Tiles
var mini := Mini.new()
var seeds: SeedState
var next_delay := 2.5  ## seconds a finished puzzle stays before the next one is dealt
var _due := {}  ## game id -> its next puzzle is waiting for the pause to end
var _boot_bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")
var _history_from: Control  ## the screen the history screen goes back to

@onready var _seed_screen = $SeedScreen
@onready var _history: HistoryScreen = $HistoryScreen
@onready var _licences: Control = $LicencesScreen
@onready var _home: HomeScreen = $HomeScreen
@onready var _word_guess: WordGuessScreen = $WordGuessScreen
@onready var _mini: MiniScreen = $MiniScreen
@onready var _tiles: TilesScreen = $TilesScreen
@onready var _level: LevelScreen = $LevelScreen
@onready var _play: PlayScreen = $PlayScreen
@onready var _updater: Control = $Updater

func _ready() -> void:
	seeds = SeedState.restore()
	_home.seeds = seeds
	_seed_screen.seeds = seeds
	_seed_screen.tap = TapShare.available()
	_restore_games()
	_load_mini()
	_home.seed_chosen.connect(_open_seed)
	_home.licences_chosen.connect(_show.bind(_licences))
	_licences.back_pressed.connect(_show.bind(_home))
	_licences.updater = _updater
	_seed_screen.back_pressed.connect(_show.bind(_home))
	_history.back_pressed.connect(func() -> void: _show(_history_from))
	_seed_screen.new_seed_pressed.connect(_set_seed.bind(""))
	_seed_screen.seed_entered.connect(_set_seed)
	_home.game_chosen.connect(_game_chosen)
	_home.quit_chosen.connect(_quit_chosen)
	_level.back_pressed.connect(_show.bind(_home))
	_updater.quit_requested.connect(_quit_for_update)
	for screen: Control in [_word_guess, _tiles, _mini]:
		screen.back_pressed.connect(_show.bind(_home))
	_word_guess.new_pressed.connect(_deal.bind("word_guess"))
	_mini.new_pressed.connect(func() -> void:
		if mini.solved():
			_deal("mini")
		else:
			_mini.checks = not _mini.checks)
	_tiles.new_pressed.connect(_deal.bind("tiles"))
	for pair: Array in [[_word_guess, "word_guess"], [_tiles, "tiles"], [_mini, "mini"], [_play, "sudoku"]]:
		pair[0].history_pressed.connect(_open_history.bind(pair[1], pair[0]))
	_level.level_chosen.connect(_level_chosen)
	_level.continue_pressed.connect(_show.bind(_play))
	_play.new_pressed.connect(_deal.bind("sudoku"))
	_play.back_pressed.connect(_show.bind(_level))
	if place_window and not (OS.has_feature("mobile") or OS.has_feature("web")):
		var w := get_window()  # pixels at the largest display scale
		w.min_size = Vector2i(Vector2(320, 400) * DisplayServer.screen_get_max_scale())
		_fit_window(w)
	_layout()
	_show(_home)
	_take_tapped()
	if TapShare.available():  # iOS says nothing when a link reaches the app in front, so look for one
		var look := Timer.new()
		look.wait_time = 0.5
		look.autostart = true
		look.timeout.connect(_take_tapped)
		add_child(look)
	_wake()

func _restore_games() -> void:
	game = Game.restore()
	word_guess = WordGuess.restore()
	tiles = Tiles.restore()
	mini = Mini.new()
	game.changed.connect(_on_changed)
	word_guess.changed.connect(_on_model_changed.bind("word_guess"))
	tiles.changed.connect(_on_model_changed.bind("tiles"))
	mini.changed.connect(_on_model_changed.bind("mini"))
	_level.game = game
	_play.game = game
	_word_guess.game = word_guess
	_tiles.game = tiles
	_mini.game = mini
	_home.game = game
	_home.word_guess = word_guess
	_home.tiles = tiles
	_home.mini = mini
	_history.models = {"sudoku": game, "word_guess": word_guess, "tiles": tiles, "mini": mini}

## The solved puzzles of game `which`, opened from its screen `from` (where Back returns).
func _open_history(which: String, from: Control) -> void:
	_history_from = from
	_history.open(which)
	_show(_history)

## A seed that came by tap opens the Seed screen, where the player decides.
func _take_tapped() -> void:
	var code := TapShare.take()
	if not code.is_empty():
		_open_seed()
		_seed_screen.receive(code)

func _open_seed() -> void:
	_seed_screen.busy = (game.in_progress() and game.has_entries()) or word_guess.has_entries() or tiles.has_entries() or mini.in_progress()
	_seed_screen.show_seed()
	_show(_seed_screen)

## "" makes a new seed. Every game starts over from the first puzzle of the seed.
func _set_seed(code: String) -> void:
	if code.is_empty():
		seeds.generate()
	elif not seeds.set_code(code):
		return
	for model: Object in [game, word_guess, tiles]:
		model.clear()
	Mini.wipe()
	_due.clear()
	_load_mini()
	for screen: Control in [_play, _word_guess, _tiles, _mini]:
		screen.reset()
	_seed_screen.busy = false
	_seed_screen.show_seed("New seed. Every game starts at its first puzzle.")
	_offer_seed()
	refresh()

func _notification(what: int) -> void:
	if not is_node_ready():
		return  # macOS sends focus/resize before _ready()
	match what:
		NOTIFICATION_RESIZED:
			_layout()
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST:
			_save_all()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			refresh()  # picks up system theme change
			_wake()
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if not go_back():
				_save_all()
				get_tree().quit()

## Android's Back: leaves a screen the way its own Back button or Escape does. False on the picker, where it closes the app.
func go_back() -> bool:
	if _home.visible and _home.asking == "":
		return false
	if _play.visible:  # Escape only clears the selection there
		_show(_level)
		return true
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	get_viewport().push_input(escape)
	return true

## The update is verified and its installer is about to run: save, then leave.
func _quit_for_update() -> void:
	_save_all()
	get_tree().quit()

func _save_all() -> void:
	game.save()
	word_guess.save()
	tiles.save()
	_remember()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.color(&"bg"))

## Draws every frame briefly, then only on change (low_processor_mode).
## Without it launch/resume can sit on black until first touch (iOS keeps the launch screen up).
func _wake() -> void:
	OS.low_processor_usage_mode = false
	get_tree().create_timer(1.5).timeout.connect(func() -> void: OS.low_processor_usage_mode = true)

func refresh() -> void:
	Style.sync()
	if Style.color(&"bg") != _boot_bg:
		_remember()
	queue_redraw()
	for screen: Control in [_home, _level, _word_guess, _tiles, _mini, _seed_screen, _history, _licences]:
		screen.queue_redraw()
	_play.refresh()
	_updater.refresh()

func _on_changed() -> void:
	_play.game_changed()
	refresh()
	_ended("sudoku")

func _on_model_changed(id: String) -> void:
	refresh()
	_ended(id)

func _level_chosen(level: String) -> void:
	_deal("sudoku", level)
	_show(_play)

## The puzzle of `id` is solved. A lost Word Guess or a full 2048 board waits for `Next ›` (the answer stays readable); 2048 goes on past 2048.
func _solved(id: String) -> bool:
	match id:
		"sudoku": return game.solved()
		"word_guess": return word_guess.won()
		"mini": return mini.solved()
		_: return false

## A solved puzzle stays for `next_delay`, then the next one is dealt: no game is left on a solved board.
func _ended(id: String) -> void:
	if _solved(id) and not _due.has(id):
		_due[id] = true
		get_tree().create_timer(next_delay).timeout.connect(func() -> void:
			if _due.erase(id) and _solved(id):
				_deal(id))

## Starts the next puzzle of `id` from the seed, with the level (Sudoku; default the current one).
func _deal(id: String, level := "") -> void:
	var from := {"seed": seeds.code, "n": seeds.count(id) + 1}
	match id:
		"sudoku":
			game.new_game(level if Puzzle.LEVELS.has(level) else game.level, seeds.value(id), from)
			_play.reset()
		"word_guess":
			word_guess.new_game(seeds.value(id), from)
			_word_guess.reset()
		"tiles":
			tiles.new_game("", seeds.value(id), from)
			_tiles.reset()
		_:
			_load_mini(true)
			_mini.reset()
			return
	seeds.advance(id)  # after the game saved: a kill in between repeats a puzzle, never skips one

## The crossword of the current puzzle number (`next`: the number after it).
func _load_mini(next := false) -> void:
	if next:
		seeds.advance("mini")
	mini.seed_code = seeds.code
	var pick := SharedSeed.deal(SharedSeed.number(seeds.code), "mini", seeds.count("mini"), Mini.grid_count())
	mini.load_puzzle(seeds.value("mini"), seeds.count("mini") + 1, pick)

func _game_chosen(which: String) -> void:
	match which:
		"sudoku":
			if game.solved():
				_deal("sudoku")
			_show(_play if game.in_progress() else _level)
		"word_guess":
			if not word_guess.in_progress():
				_deal("word_guess")
			_show(_word_guess)
		"mini":
			if mini.solved():
				_deal("mini")
			else:
				_mini.reset()
			_show(_mini)
		_:
			if not tiles.in_progress():
				_deal("tiles")
			_show(_tiles)

func _quit_chosen(which: String) -> void:
	var games := {"sudoku": game, "word_guess": word_guess, "tiles": tiles, "mini": mini}
	games[which].clear()
	refresh()

func _show(screen: Control) -> void:
	for s: Control in [_home, _level, _play, _word_guess, _tiles, _mini, _seed_screen, _history, _licences]:
		s.visible = s == screen
	_offer_seed()
	refresh()

## The seed can be taken by tap from the two screens that show it: the picker and the Seed screen.
func _offer_seed() -> void:
	TapShare.offer(seeds.code if _home.visible or _seed_screen.visible else "")

## Writes start_path (boot settings); keeps the old window rect while fullscreen/minimised. A deck choice saved by an
## older version is left there and never read.
func _remember() -> void:
	if start_path.is_empty() or OS.has_feature("web"):
		return
	var c := ConfigFile.new()
	c.load(start_path)
	_boot_bg = Style.color(&"bg")
	c.set_value("application", "boot_splash/bg_color", _boot_bg)
	c.set_value("rendering", "environment/defaults/default_clear_color", _boot_bg)
	var w := get_window()
	if not OS.has_feature("mobile") and w.mode == Window.MODE_WINDOWED:
		var tag := "." + OS.get_name().to_lower()  # beats project.godot's tagged first-launch size
		c.set_value("display", "window/size/window_width_override" + tag, w.size.x)
		c.set_value("display", "window/size/window_height_override" + tag, w.size.y)
		c.set_value("display", "window/size/initial_position_type", 0)
		c.set_value("display", "window/size/initial_position", w.position)
	c.save(start_path)

## Moves an off-screen window (its screen is gone) to the primary screen, shrunk to fit.
func _fit_window(w: Window) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var outer := Rect2i(w.position, w.get_size_with_decorations())
	for s in DisplayServer.get_screen_count():
		if DisplayServer.screen_get_usable_rect(s).encloses(outer):
			return
	var room := DisplayServer.screen_get_usable_rect(DisplayServer.get_primary_screen()).size - (outer.size - w.size)
	w.size = Vector2i(mini(w.size.x, room.x), mini(w.size.y, room.y))
	w.move_to_center()

## Same rect for every screen: window minus mobile safe-area insets.
func _layout() -> void:
	var area := Rect2(Vector2.ZERO, size)
	if OS.has_feature("mobile"):
		area = area.intersection(Rect2(DisplayServer.get_display_safe_area()))
	for screen: Control in [_home, _level, _play, _word_guess, _tiles, _mini, _seed_screen, _history, _licences]:
		screen.position = area.position
		screen.size = area.size
