## Screen: Word Hive. Owns typed letters and layout; reads Bee read-only, changes it only via submit() and shuffle().
extends "res://ui/game_screen/game_screen.gd"

const Art := preload("res://ui/art.gd")

var game: Bee
var typed := ""  ## not yet submitted
var _column := Rect2()  ## rank, score bar and found words: centred above the hive, or left of it when wide
var _list := Rect2()
var _input_at := Vector2.ZERO
var _message_at := Vector2.ZERO
var _cells: Array[Vector2] = []  ## hexagon centres: middle first, then outer six
var _radius := 0.0
var _bar := Rect2()
var _say_w := 0.0  ## room for the typed word and the message

func _title() -> String:
	return "Word Hive"

func _model_has_entries() -> bool:
	return game.has_entries()

func _finished() -> bool:
	return game.finished()

func _clear() -> void:
	typed = ""

func _layout_body() -> void:
	if game.center.is_empty():
		return
	var bh := bar_height()
	var spacing := 1.0 + 0.06
	var tall := 2 * spacing * sqrt(3.0) + 2.0  # comb height in radii
	var across := 2 * spacing * sqrt(3.0) + sqrt(3.0)  # comb width in radii
	var play: Rect2  # input, message, comb and buttons
	var comb_top: float
	var button_h: float
	var buttons_top: float
	if size.x >= 1.2 * size.y:  # wide: score, bar and found words left; the hive right
		var m := 0.03 * size.y
		var body := Style.px(self, &"body")
		var heading := Style.px(self, &"heading")
		_input_at.y = bh + m + 0.6 * heading
		_message_at.y = _input_at.y + 0.9 * heading
		comb_top = _message_at.y + 0.9 * body
		button_h = maxf(0.08 * size.y, 2.2 * Style.px(self, &"label"))
		buttons_top = size.y - m - button_h
		var r := (buttons_top - 0.5 * m - comb_top) / tall
		var labels := 3 * Style.strong_width("Shuffle", Style.px(self, &"label")) / 0.8  # three buttons with whole labels
		var pw := minf(maxf(maxf(1.15 * across * r, 0.35 * size.x), labels), 0.58 * size.x)
		var iw := minf(size.x - pw - 3 * m, maxf(pw, 0.4 * size.x))
		var x := (size.x - iw - m - pw) / 2
		play = Rect2(x + iw + m, comb_top, pw, buttons_top - 0.5 * m - comb_top)
		var rank_y := bh + m + 0.6 * body
		_column = Rect2(x, rank_y, iw, 0)
		_bar = Rect2(x, rank_y + body, iw, maxf(6.0, 0.012 * size.y))
		_list = Rect2(x, _bar.end.y + 0.8 * body, iw, size.y - m - _bar.end.y - 0.8 * body)
		_input_at.x = play.get_center().x
		_message_at.x = play.get_center().x
		_say_w = pw
	else:
		var cw := minf(size.x * 0.90, size.y * 0.72)
		var x := (size.x - cw) / 2
		var rank_y := bh + 0.045 * size.y
		_bar = Rect2(x, bh + 0.08 * size.y, cw, maxf(6.0, 0.012 * size.y))
		_list = Rect2(x, _bar.end.y + 0.02 * size.y, cw, 0.17 * size.y)
		_input_at = Vector2(size.x / 2, _list.end.y + 0.05 * size.y)
		_message_at = Vector2(size.x / 2, _input_at.y + 0.045 * size.y)
		_column = Rect2(x, rank_y, cw, 0)
		button_h = maxf(minf(0.065 * size.y, size.x * 0.14), 2.2 * Style.px(self, &"label"))
		buttons_top = size.y * 0.97 - button_h
		comb_top = _message_at.y + 0.03 * size.y
		play = Rect2(x, comb_top, cw, buttons_top - 0.02 * size.y - comb_top)
		_say_w = 0.95 * size.x
	_radius = minf(play.size.y / tall, play.size.x / across)
	var step := spacing * sqrt(3.0) * _radius
	var centre := play.get_center()
	_cells = [centre]
	for k in 6:
		_cells.append(centre + Vector2.from_angle(deg_to_rad(60.0 * k)) * step)
	var half := 0.7 * _radius
	for k in 7:
		var letter: String = game.center if k == 0 else game.outer[k - 1]
		_hits.append([Rect2(_cells[k] - Vector2(half, half), Vector2(2 * half, 2 * half)), letter])
	var gap := 0.03 * play.size.x
	var bw := (play.size.x - 2 * gap) / 3
	for k in 3:
		_hits.append([Rect2(play.position.x + k * (bw + gap), buttons_top, bw, button_h), [&"delete", &"shuffle", &"enter"][k]])

func _typed_width(px: float) -> float:
	var total := 0.0
	for c in typed:
		total += Style.width(c.to_upper(), px)
	return total

func _body() -> void:
	if game.center.is_empty():
		return
	var x := _column.position.x
	var px := Style.px(self, &"body")
	var points := "%d points" % game.score()
	Style.say_left(self, x, _column.position.y, game.rank(), px, Style.color(&"hive"), 0.6 * _column.size.x, true)
	Style.text(self, Vector2(_column.end.x - Style.width(points, px) / 2, _column.position.y), points, px, Style.color(&"text"))
	Style.box(self, _bar, Style.color(&"line"), _bar.size.y / 2)
	var share := clampf(float(game.score()) / maxf(1.0, game.total), 0.0, 1.0)
	Style.box(self, Rect2(_bar.position, Vector2(maxf(_bar.size.y, share * _bar.size.x), _bar.size.y)), Style.color(&"hive"), _bar.size.y / 2)
	for r: Array in Bee.RANKS.slice(1):
		if r[1] < 0.15:
			continue  # first ranks too close to mark
		draw_circle(Vector2(_bar.position.x + r[1] * _bar.size.x, _bar.get_center().y), _bar.size.y * 0.7, Style.color(&"hive" if share >= r[1] else &"dim"))
	_draw_found()
	var letters_px := Style.px(self, &"heading")
	if typed.is_empty():
		Style.say(self, _input_at, "Use the center letter", px, Style.color(&"dim"), _say_w)
	else:
		var total := _typed_width(letters_px)
		if total > _say_w:
			letters_px = floorf(letters_px * _say_w / total)
			total = _typed_width(letters_px)
		var at := _input_at.x - total / 2
		for c in typed:
			var w := Style.width(c.to_upper(), letters_px)
			Style.text(self, Vector2(at + w / 2, _input_at.y), c.to_upper(), letters_px, Style.color(&"hive" if c == game.center else &"text"))
			at += w
	Style.say(self, _message_at, message, px, Style.color(&"hive" if message_good else &"conflict"), _say_w)
	for k in 7:
		var letter: String = game.center if k == 0 else game.outer[k - 1]
		var fill := Style.color(&"hive" if k == 0 else &"key")
		var rim := fill.darkened(0.26) if k == 0 else Style.color(&"line")
		Art.hexagon(self, _cells[k] + Vector2.DOWN * 0.05 * _radius, _radius, rim)
		Art.hexagon(self, _cells[k], _radius - 1.5, fill)
		Style.title(self, _cells[k], letter.to_upper(), 0.73 * _radius, Style.color(&"bg" if k == 0 else &"text"))
	for h: Array in _hits.slice(9):
		var label := {&"delete": "Delete", &"shuffle": "Shuffle", &"enter": "Enter"}[h[1]] as String
		var enter: bool = h[1] == &"enter"
		_button(h[0], label, Style.color(&"hive" if enter else &"key"), Style.color(&"bg" if enter else &"text"), Style.color(&"line"))

const RULES := ["Words have 4 or more letters; letters can repeat.", "A word with all 7 letters scores 7 extra."]

# Found words, newest first, wrapped in `_list`; what does not fit ends in "+N more". Before the first word, the rules
# and the points each rank needs.
func _draw_found() -> void:
	var px := Style.px(self, &"body")
	var small := Style.px(self, &"small")
	var head := "%d words" % game.found.size() if game.found.size() != 1 else "1 word"
	Style.text(self, Vector2(_list.position.x + Style.width(head, small) / 2, _list.position.y + small * 0.5), head, small, Style.color(&"dim"))
	if game.found.is_empty():
		var lines := rules_lines()
		for line: Array in lines:
			var ink := Style.color(&"text" if line[2] != "" else &"dim")
			Style.text(self, Vector2(_list.position.x + Style.width(line[0], line[3]) / 2, line[1]), line[0], line[3], ink)
			if line[2] != "":
				var right := _list.position.x + _ranks_width()
				Style.text(self, Vector2(right - Style.width(line[2], line[3]) / 2, line[1]), line[2], line[3], Style.color(&"dim"))
		return
	var shown := found_places()
	for place: Array in shown["words"]:
		var w: String = place[0]
		Style.text(self, Vector2(place[1] + Style.width(w, px) / 2, place[2]), w, px, Style.color(&"hive" if Bee.is_pangram(w) else &"text"))
	if shown["more"] != "":
		var at: Vector2 = shown["more_at"]
		Style.text(self, at + Vector2(Style.width(shown["more"], small) / 2, 0), shown["more"], small, Style.color(&"dim"))

## Width of the rank table: names left, points right.
func _ranks_width() -> float:
	return minf(_list.size.x, 13 * Style.px(self, &"body"))

## Before the first word, what fills `_list` under its head, as [text, centre y, points ("" for a rule), px]: the
## rules, then (where whole) a rank and the points it needs per line. Body type where the list is tall (wide
## windows), small type otherwise; a sentence that does not fit whole is left out, and the ranks come all or none.
func rules_lines() -> Array:
	var px := Style.px(self, &"body") if _list.size.y >= 12 * Style.px(self, &"body") else Style.px(self, &"small")
	var step := 1.35 * px
	var out := []
	var y := _list.position.y + Style.px(self, &"small") * 0.9 + step
	for sentence: String in RULES:
		var lines := Style.wrap_lines(sentence, px, _list.size.x)
		if y + step * (lines.size() - 1) + 0.7 * px > _list.end.y:
			return out
		for line in lines:
			out.append([line, y, "", px])
			y += step
	var ranks: Array = Bee.RANKS.slice(1)
	y += 0.5 * step
	if y + step * (ranks.size() - 1) + 0.7 * px > _list.end.y or _ranks_width() < 9 * px:
		return out
	for r: Array in ranks:
		out.append([r[0], y, str(ceili(r[1] * game.total)), px])
		y += step
	return out

## Found words that fit `_list`, newest first, as [word, left x, centre y]; "more" says how many are left out
## ("+N more", "" if none) and `more_at` is its left end and centre.
func found_places() -> Dictionary:
	var px := Style.px(self, &"body")
	var small := Style.px(self, &"small")
	var line := px * 1.4
	var x := _list.position.x
	var y := _list.position.y + line * 1.1
	var words := []
	for k in range(game.found.size() - 1, -1, -1):
		var w: String = game.found[k]
		var width := Style.width(w, px)
		if x + width > _list.end.x:
			x = _list.position.x
			y += line
		if y + line / 2 > _list.end.y:
			break
		words.append([w, x, y])
		x += width + 0.8 * px
	var hidden := game.found.size() - words.size()
	var more := ""
	var at := Vector2(_list.position.x, _list.position.y + line * 1.1)
	while hidden > 0:
		more = "+%d more" % hidden
		if words.is_empty():
			break
		var last: Array = words.back()
		at = Vector2(last[1] + Style.width(last[0], px) + 0.8 * px, last[2])
		if at.x + Style.width(more, small) <= _list.end.x:
			break
		words.pop_back()
		hidden += 1
	return {"words": words, "more": more, "more_at": at}

func _act(action: Variant) -> void:
	message = ""
	if action is String:
		if action != game.center and action not in game.outer:
			message = "Not a letter of the hive."
			message_good = false
		elif typed.length() < 24:
			typed += action
	elif action == &"delete":
		typed = typed.substr(0, typed.length() - 1)
	elif action == &"shuffle":
		game.shuffle()
	elif action == &"enter":
		var result := game.submit(typed)
		message = result["message"]
		message_good = result["ok"]
		typed = ""
