## Screen: the puzzles one game has finished or given up, newest first, read-only. The same screen for every game: a
## top bar with the way back to the current puzzle, `‹ Previous` / `Next ›` buttons that step through the list, a few
## lines about the puzzle (state, date, seed, time, score) and its picture (history_boards.gd). It reads the models'
## `shown_history()` lists only, which leave out the puzzle being played, so nothing in progress is shown.
extends Control

signal back_pressed

const Boards := preload("res://ui/history_screen/history_boards.gd")
const NAMES := {"sudoku": "Sudoku", "wordle": "Word Guess", "bee": "Word Hive", "tiles": "2048", "mini": "Mini Crossword"}
const _BACK := ["‹ Current puzzle", "‹ Current", "‹ Back"]
const _OLDER := "‹ Previous"
const _NEWER := "Next ›"

var models := {}  ## game id -> model with `shown_history()`; set by App
var id := "wordle"  ## the game shown
var index := 0  ## 0 is the newest
var scroll := 0  ## first line of Word Hive's word list
var _hits: Array = []  ## [Rect2, action]
var _body := Rect2()
var _meta := Rect2()
var _max_scroll := 0

## Shows game `game` from its newest puzzle.
func open(game: String) -> void:
	id = game
	index = 0
	scroll = 0
	queue_redraw()

func _list() -> Array:
	return models[id].shown_history() if models.has(id) else []

func count() -> int:
	return _list().size()

## The shown puzzle's entry; {} when the list is empty.
func entry() -> Dictionary:
	var list := _list()
	index = clampi(index, 0, maxi(0, list.size() - 1))
	return list[list.size() - 1 - index] if not list.is_empty() else {}

## One step toward older (+1) or newer (-1) puzzles; stays put at either end.
func step(by: int) -> void:
	var to := clampi(index + by, 0, maxi(0, count() - 1))
	if to != index:
		index = to
		scroll = 0
		queue_redraw()

func bar_height() -> float:
	return maxf(minf(0.07 * size.y, 0.14 * size.x), 2.2 * Style.px(self, &"label"))

## Rect of the button doing `action` (&"back", &"older", &"newer"); empty if none.
func hit_rect(action: StringName) -> Rect2:
	_layout()
	for h: Array in _hits:
		if h[1] == action:
			return h[0]
	return Rect2()

func body_rect() -> Rect2:
	_layout()
	return _body

func meta_rect() -> Rect2:
	_layout()
	return _meta

func _layout() -> void:
	var px := Style.px(self, &"label")
	var bh := bar_height()
	var m := 0.03 * minf(size.x, size.y)
	var back := Style.fit_label(_BACK, px, 0.6 * size.x)
	_hits = [[Rect2(0, 0, Style.width(back, px) + 0.3 * px + Style.PILL_PAD * px, bh), &"back"]]
	var col_w := minf(size.x - 2 * m, 1.4 * size.y)
	var x := (size.x - col_w) / 2
	var nav_h := maxf(2.2 * px, 0.055 * size.y)
	var y := bh + m
	var button_w := minf(0.4 * col_w, maxf(Style.width(_OLDER, px), Style.width(_NEWER, px)) + 2.4 * px)
	_hits.append([Rect2(x, y, button_w, nav_h), &"older"])
	_hits.append([Rect2(x + col_w - button_w, y, button_w, nav_h), &"newer"])
	var body := Style.px(self, &"body")
	y += nav_h + 0.5 * m
	_meta = Rect2(x, y, col_w, 3.9 * body)
	y = _meta.end.y + 0.3 * m
	_body = Rect2(x, y, col_w, maxf(0.0, size.y - y - m))

func _draw() -> void:
	_layout()
	var px := Style.px(self, &"label")
	var bh := bar_height()
	var back := Style.fit_label(_BACK, px, 0.6 * size.x)
	var hit: Rect2 = _hits[0][0]
	Style.pill(self, Rect2(hit.position.x + 0.3 * px, 0.16 * bh, hit.size.x - 0.3 * px - 0.15 * px, 0.68 * bh), back, px)
	var left := hit.end.x + 0.6 * px
	var title_room := size.x - 0.6 * px - left
	var title := "%s history" % NAMES[id]
	if Style.strong_width(title, px) > title_room:
		title = NAMES[id]
	Style.say(self, Vector2((left + size.x - 0.6 * px) / 2, bh / 2), title, px, Style.color(&"heading-1"), title_room, 1, true)
	draw_line(Vector2(0, bh), Vector2(size.x, bh), Style.color(&"line"))
	var total := count()
	var e := entry()
	for h: Array in _hits.slice(1):
		var older: bool = h[1] == &"older"
		var live := index < total - 1 if older else index > 0
		Style.pill(self, h[0], _OLDER if older else _NEWER, px, live)
	var mid := Vector2(size.x / 2, (_hits[1][0] as Rect2).get_center().y)
	var room: float = _hits[2][0].position.x - _hits[1][0].end.x - 0.6 * px
	if e.is_empty():
		Style.say(self, _body.get_center() - Vector2(0, 0.1 * _body.size.y), "No solved puzzles yet", Style.px(self, &"heading"), Style.color(&"text"), _body.size.x, 2, true)
		Style.say(self, _body.get_center() + Vector2(0, 0.1 * Style.px(self, &"heading")), "Puzzles you solve or give up in %s show here, newest first." % NAMES[id], Style.px(self, &"body"), Style.color(&"dim"), 0.9 * _body.size.x, 3)
		return
	Style.say(self, mid, "%d of %d" % [index + 1, total], px, Style.color(&"text"), room, 1, true)
	_draw_meta(e)
	_max_scroll = Boards.draw(self, id, _body, e, scroll)
	scroll = clampi(scroll, 0, _max_scroll)

# State and date on the first line, the details under it.
func _draw_meta(e: Dictionary) -> void:
	var body := Style.px(self, &"body")
	var info := describe(id, e)
	var head: String = info["state"]
	Style.say(self, _meta.position + Vector2(_meta.size.x / 2, 0.7 * body), "%s · %s" % [head, History.date_text(int(e["ended"]))], body, Style.color(info["ink"]), _meta.size.x, 1, true)
	Style.say(self, _meta.position + Vector2(_meta.size.x / 2, 2.55 * body), " · ".join(info["details"]), Style.px(self, &"small") if info["details"].size() > 3 else body, Style.color(&"dim"), _meta.size.x, 2)

## A word game's deck is named only when it is not this app's (history kept from before the apps split).
static func _deck(details: Array, e: Dictionary) -> void:
	if e["tone"] != Edition.TONE:
		details.append("%s deck" % String(e["tone"]).capitalize())

## What the first line says and the details under it, as {"state", "ink" (a palette role), "details"}.
static func describe(game: String, e: Dictionary) -> Dictionary:
	var state := "Solved"
	var ink := &"entry"
	var details := []
	match e["state"]:
		History.GAVE_UP:
			state = "Gave up" if game != "tiles" else "Ended early"
			ink = &"conflict"
		"lost":
			state = "Not solved"
			ink = &"conflict"
		"over":
			state = "No moves left"
			ink = &"text"
	match game:
		"sudoku":
			details.append(String(e["level"]))
		"wordle":
			_deck(details, e)
			details.append("%d of %d guesses" % [e["guesses"].size(), Wordle.TRIES])
			if e["state"] == "won":
				state = "Solved in %d" % e["guesses"].size()
		"bee":
			state = "Complete" if e["state"] == History.SOLVED else state
			_deck(details, e)
			details.append("%s" % e["rank"])
			details.append("%d of %d points" % [int(e["score"]), int(e["total"])])
		"tiles":
			details.append("Score %d" % int(e["score"]))
			details.append("Top tile %d" % int(e["top"]))
			if int(e["top"]) >= Tiles.GOAL:
				state = "Reached %d" % Tiles.GOAL
				ink = &"entry"
		"mini":
			_deck(details, e)
	var origin := History.origin_text(e)
	if origin != "":
		details.append(origin)
	var secs := History.seconds(e)
	if secs >= 0:
		details.append("Time %s" % History.clock(secs))
	return {"state": state, "ink": ink, "details": details}

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b == null or not b.pressed:
		return
	if b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_scroll(1)
	elif b.button_index == MOUSE_BUTTON_WHEEL_UP:
		_scroll(-1)
	elif b.button_index == MOUSE_BUTTON_LEFT:
		_layout()
		for h: Array in _hits:
			if h[0].has_point(b.position):
				_press(h[1])
				return

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.alt_pressed or k.is_command_or_control_pressed():
		return
	if k.keycode not in [KEY_ESCAPE, KEY_LEFT, KEY_RIGHT, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_UP, KEY_DOWN, KEY_HOME, KEY_END]:
		return
	get_viewport().set_input_as_handled()  # leaving this screen must not press the same key on the one it shows
	match k.keycode:
		KEY_ESCAPE: _press(&"back")
		KEY_LEFT, KEY_BRACKETLEFT: _press(&"older")
		KEY_RIGHT, KEY_BRACKETRIGHT: _press(&"newer")
		KEY_UP: _scroll(-1)
		KEY_DOWN: _scroll(1)
		KEY_HOME: step(-count())
		KEY_END: step(count())

func _press(action: StringName) -> void:
	match action:
		&"back": back_pressed.emit()
		&"older": step(1)
		&"newer": step(-1)

func _scroll(by: int) -> void:
	scroll = clampi(scroll + by, 0, _max_scroll)
	queue_redraw()
