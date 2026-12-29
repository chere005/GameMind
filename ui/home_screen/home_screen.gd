## Screen: pick a game; a quit window for games in progress. The app has one deck (Edition.TONE), so no deck choice.
## Emits game_chosen/quit_chosen/seed_chosen/licences_chosen (the small ⓘ at the bottom right); never changes the games.
extends Control

const Art := preload("res://ui/art.gd")

const SIGNATURE := preload("res://ui/home_screen/signature.svg")
const CREDIT := "Made with love by Sean Cheren"

signal game_chosen(name: String)
signal quit_chosen(name: String)
signal seed_chosen
signal licences_chosen

## [id, title, rules]
const GAMES: Array = [
	["mini", "Tiny Crossword", "Solve a 5 × 5 crossword."],
	["word_guess", "Word Guess", "Five letters, six tries."],
	["sudoku", "Sudoku", "Complete the 9 × 9 grid."],
	["tiles", "2048", "Slide and merge tiles."],
]

var game: Game
var word_guess: WordGuess
var tiles: Tiles
var mini: Mini
var seeds: SeedState
var _credit: SceneTreeTimer
var asking := ""  ## game id in the quit window, "" if closed

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		_credit = null
		asking = ""  # never outlives the screen

func _draw() -> void:
	var rows := button_rects()
	var h := rows[0].size.y
	var mid := Vector2(size.x / 2, seed_rect().position.y - 0.45 * h)
	Art.mark(self, mid + Vector2(-1.4 * h, 0), 0.53 * h)
	Style.say(self, mid + Vector2(0.36 * h, 0), Edition.NAME, minf(Style.px(self, &"display"), 0.5 * h), Style.color(&"heading-1"), minf(0.9 * size.x - 0.72 * h, 3.4 * h), 1, &"brand")
	for k in rows.size():
		_game_row(k, rows[k])
	var seed := seed_rect()
	Style.panel(self, seed, Style.color(&"key"), seed.size.y * 0.5)
	Style.say(self, seed.get_center(), "Seed " + SharedSeed.display(seeds.code), minf(Style.px(self, &"label"), 0.5 * seed.size.y), Style.color(&"link"), seed.size.x * 0.9, 1, true)
	_draw_info()
	_draw_signature()
	if asking != "":
		_draw_window()

## Keep the small signature on the same baseline as Info, with a full touch target.
func signature_rect() -> Rect2:
	var touch := 44.0 * Style.scale()
	return Rect2((size.x - touch) / 2, size.y - touch - 0.25 * Style.px(self, &"small"), touch, touch)

func _draw_signature() -> void:
	var center := signature_rect().get_center()
	var px := Style.px(self, &"small")
	if _credit != null:
		var room := 2 * (info_rect().position.x - center.x) - px
		Style.say(self, center, CREDIT, px, Style.color(&"text"), room)
	else:
		var w := minf(1.65 * px, 32.0 * Style.scale())
		var extent := Vector2(w, w * 0.875)
		draw_texture_rect(SIGNATURE, Rect2(center - extent / 2, extent), false, Style.color(&"link"))

func _toggle_credit() -> void:
	if _credit == null:
		var timer := get_tree().create_timer(3.0)
		_credit = timer
		timer.timeout.connect(func() -> void:
			if _credit == timer:
				_credit = null
				queue_redraw())
	else:
		_credit = null
	queue_redraw()

## The ⓘ: a thin circle with a lowercase i, 1.1 small-text sizes across, in the dim colour; its touch target is info_rect().
func _draw_info() -> void:
	var c := info_rect().get_center()
	var px := Style.px(self, &"small")
	var ink := Style.color(&"dim")
	draw_arc(c, 0.55 * px, 0, TAU, 32, ink, Style.stroke(0.09 * px), true)
	Style.text(self, c, "i", 0.85 * px, ink)

## Touch target of the ⓘ button: a touch-size square in the bottom right corner, inset a little. In a window so
## short that the rows reach the corner it is cut back to the free space beside or below them (never under 3/4 of a touch size).
func info_rect() -> Rect2:
	var touch := 44 * Style.scale()
	var inset := 0.25 * Style.px(self, &"small")
	var r := Rect2(size.x - touch - inset, size.y - touch - inset, touch, touch)
	var blocks := button_rects()
	blocks.append(seed_rect())
	for block in blocks:
		if r.intersects(block):
			var below := Rect2(r.position.x, block.end.y, r.size.x, r.end.y - block.end.y)
			var beside := Rect2(block.end.x, r.position.y, r.end.x - block.end.x, r.size.y)
			r = below if below.size.y >= beside.size.x else beside
	return r

func _game_row(k: int, r: Rect2) -> void:
	var live := _in_progress(k)
	var id: String = GAMES[k][0]
	var accent := Style.color(Art.ACCENTS[id])
	var ink := Style.color(Art.INKS[id])
	var h := r.size.y
	var fill := Style.color(&"key").lerp(accent, 0.055)
	var mid := r.get_center()
	Style.panel(self, r, fill, h * 0.32)
	Art.icon(self, id, Vector2(r.position.x + 0.62 * h, mid.y), h * 0.82)
	var left := r.position.x + 1.21 * h
	var right := quit_rect(k).position.x if live else r.end.x - 0.46 * h
	var width := right - left
	var name: String = GAMES[k][1]
	Style.say_left(self, left, mid.y - h * 0.15, name, minf(Style.px(self, &"label"), 0.3 * h), Style.color(&"text"), width, true)
	var line: String = "Continue" if live else GAMES[k][2]
	if GAMES[k][0] == "mini" and mini.solved():
		line = "Solved"
	Style.say_left(self, left, mid.y + h * 0.19, line, minf(Style.px(self, &"small"), 0.23 * h), ink if live else Style.color(&"dim"), width)
	if live:
		var quit := quit_rect(k)
		Style.say(self, quit.get_center(), "Quit", minf(Style.px(self, &"body"), 0.3 * h), Style.color(&"conflict"), 0.9 * quit.size.x)
	else:
		var tip := Vector2(r.end.x - h * 0.22, mid.y)
		draw_polyline(PackedVector2Array([tip - Vector2(0.065, 0.075) * h, tip, tip + Vector2(-0.065, 0.075) * h]), ink, maxf(2, h * 0.027), true)

## The seed button between the title and the games: at least a touch target tall.
func seed_rect() -> Rect2:
	var first := button_rects()[0]
	var h: float = _fit()["seed"]
	var w := 4.6 * h
	return Rect2((size.x - w) / 2, first.position.y - 0.15 * first.size.y - h, w, h)

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b == null or not b.pressed or b.button_index != MOUSE_BUTTON_LEFT:
		return
	if asking == "" and signature_rect().has_point(b.position):
		_toggle_credit()
		return
	if _credit != null:
		_credit = null
		queue_redraw()
	if asking == "" and seed_rect().has_point(b.position):
		seed_chosen.emit()
		return
	if asking == "" and info_rect().has_point(b.position):
		licences_chosen.emit()
		return
	if asking != "":
		var dialog := dialog_rects()
		if dialog[2].has_point(b.position):
			quit_chosen.emit(asking)
		if dialog[1].has_point(b.position) or dialog[2].has_point(b.position):
			asking = ""
			queue_redraw()
		return
	var rects := button_rects()
	for k in rects.size():
		if quit_rect(k).has_point(b.position):
			asking = GAMES[k][0]
			queue_redraw()
			return
		if rects[k].has_point(b.position):
			game_chosen.emit(GAMES[k][0])
			return

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.echo or k.alt_pressed or k.is_command_or_control_pressed():
		return
	if asking != "":
		if k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			asking = ""
			queue_redraw()
	else:
		var n := k.unicode - KEY_0
		if n >= 1 and n <= GAMES.size():
			game_chosen.emit(GAMES[n - 1][0])

## One column of games, or two when they make the rows at least about as tall: the window's
## height limits both, and two columns use its width.
func button_rects() -> Array[Rect2]:
	var fit := _fit()
	var cols: int = fit["cols"]
	var h: float = fit["h"]
	var w := minf(6.2 * h, size.x * (0.91 if cols == 1 else 0.45))
	var gap := 0.25 * h
	var left := (size.x - cols * w - (cols - 1) * gap) / 2
	var out: Array[Rect2] = []
	for k in GAMES.size():
		var x := left + (k % cols) * (w + gap)
		if cols == 2 and k == GAMES.size() - 1 and GAMES.size() % 2 == 1:
			x = (size.x - w) / 2
		out.append(Rect2(x, fit["top"] + floori(k / float(cols)) * (1 + fit["gap"]) * h, w, h))
	return out

## Row height, row gap (in rows), top of the first row and the seed height (at least a touch target). Above the games:
## the title band (0.85 rows) and the seed. A short window first closes the gaps between rows, then shrinks the rows.
func _fit() -> Dictionary:
	var touch := 44 * Style.scale()
	var footer := touch + 0.5 * Style.px(self, &"small")
	var room := size.y - footer - 0.015 * size.y
	var best := {}
	for cols in [1, 2]:
		var rows := ceili(GAMES.size() / float(cols))
		var h := _row_height(cols)
		var gap := 0.14
		var seed := maxf(0.55 * h, touch)
		var total := (0.85 + rows + (rows - 1) * gap) * h + seed
		if total > room and rows > 1:
			gap = maxf(0.03, gap - (total - room) / ((rows - 1) * h))
			total = (0.85 + rows + (rows - 1) * gap) * h + seed
		if total > room:
			h = maxf(0.0, (room - touch) / (0.85 + rows + (rows - 1) * gap))
			seed = maxf(0.55 * h, touch)
			total = (0.85 + rows + (rows - 1) * gap) * h + seed
		var top := minf((size.y - total) / 2, size.y - footer - total)
		var fit := {"cols": cols, "h": h, "gap": gap, "seed": seed, "top": top + 0.85 * h + seed}
		if best.is_empty() or h >= 0.75 * best["h"]:
			best = fit
	return best

## Row height that fills the window in `cols` columns.
func _row_height(cols: int) -> float:
	if cols == 1:
		return minf(size.y / (GAMES.size() + 3.8), size.x / 4.6)
	return minf(size.y / (ceili(GAMES.size() / 2.0) + 3.6), 0.45 * size.x / 5.4)

## Right end of button k; empty unless in progress.
func quit_rect(k: int) -> Rect2:
	if not _in_progress(k):
		return Rect2()
	var r := button_rects()[k]
	var w := 0.92 * r.size.y
	return Rect2(r.end.x - w, r.position.y, w, r.size.y)

## [window, "Keep playing", "Quit"]; the buttons keep their touch height.
func dialog_rects() -> Array[Rect2]:
	var h := maxf(maxf(0.45 * button_rects()[0].size.y, 44 * Style.scale()) * 1.15, 2.2 * Style.px(self, &"label"))
	var w := minf(0.86 * size.x, 8 * h)
	var box := Rect2((size.x - w) / 2, (size.y - 3.6 * h) / 2, w, 3.6 * h)
	var gap := 0.3 * h
	var bw := (w - 3 * gap) / 2
	var y := box.end.y - gap - h
	return [box, Rect2(box.position.x + gap, y, bw, h), Rect2(box.position.x + 2 * gap + bw, y, bw, h)]

func _draw_window() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Style.color(&"bg"), 0.85))
	var rects := dialog_rects()
	var h := rects[1].size.y
	Style.panel(self, rects[0], Style.color(&"key"), 0.42 * h)
	var title := "Quit %s?" % _game_title(asking)
	var w := 0.9 * rects[0].size.x
	Style.say(self, rects[0].position + Vector2(rects[0].size.x / 2, 0.8 * h), title, minf(Style.px(self, &"heading"), 0.6 * h), Style.color(&"text"), w, 1, true)
	Style.say(self, rects[0].position + Vector2(rects[0].size.x / 2, 1.6 * h), "You’ll lose your progress.", minf(Style.px(self, &"body"), 0.4 * h), Style.color(&"dim"), w)
	Style.box(self, rects[1], Style.color(&"entry"), 0.2 * h)
	Style.say(self, rects[1].get_center(), "Keep playing", minf(Style.px(self, &"label"), 0.45 * h), Style.color(&"bg"), 0.9 * rects[1].size.x)
	Style.box(self, rects[2], Style.color(&"cell"), 0.2 * h, Style.color(&"conflict"), 1)
	Style.say(self, rects[2].get_center(), "Quit", minf(Style.px(self, &"label"), 0.45 * h), Style.color(&"conflict"), 0.9 * rects[2].size.x)

func _game_title(id: String) -> String:
	for g: Array in GAMES:
		if g[0] == id:
			return g[1]
	return ""

func _in_progress(k: int) -> bool:
	match GAMES[k][0]:
		"sudoku": return game.in_progress()
		"word_guess": return word_guess.in_progress()
		"mini": return mini.in_progress()
		_: return tiles.in_progress()
