extends "res://ui/game_screen/game_screen.gd"

const _ROWS := ["qwertyuiop", "asdfghjkl", "zxcvbnm"]

var _key_hits := []

var _wide := false  ## set by the last layout: board left, keyboard right

## Whether the last layout put the board left and the keyboard right (wide_keys()); otherwise they are stacked.
func wide() -> bool:
	return _wide

## Room for the keyboard beside a board `board_w` wide: what the window leaves, at most half of it, 1.3 boards wide
## or room for 48-point keys (whichever is most), below the bar. Callers centre the pair and set the x.
func wide_keys(board_w: float) -> Rect2:
	var m := 0.03 * size.y
	var w := minf(size.x - board_w - 3 * m, maxf(maxf(1.3 * board_w, 0.5 * size.x), keys_width(48)))
	return Rect2(0, bar_height() + m, w, size.y - bar_height() - 2 * m)

## Side by side only when the window is wide and the keys in `area` stay large: about as large as stacked ones (9 in
## 10 of their smaller side), or at least 48 points. Just past 1.2 wide a keyboard squeezed beside the board would
## shrink its keys under the touch size, so such windows stay stacked.
func side_by_side(area: Rect2, tall := false) -> bool:
	if size.x < 1.2 * size.y or area.size.x <= 0:
		return false
	var beside := key_size(tall, area)
	var stacked := key_size(tall)
	var least := minf(beside.x, beside.y)
	return least >= 0.9 * minf(stacked.x, stacked.y) or least >= 48 * Style.scale()

## Keyboard width that makes letter keys `points` wide.
func keys_width(points: float) -> float:
	return points * Style.scale() * 10 / 0.91

## Width and height of a letter key: across the bottom, or in `area` when given.
func key_size(tall := false, area := Rect2()) -> Vector2:
	var kbw := area.size.x if area.has_area() else minf(size.x * 0.99, size.y * 1.2)
	var kw := (kbw - 9 * 0.01 * kbw) / 10
	if area.has_area():
		return Vector2(kw, minf((1.5 if tall else 1.45) * kw, (area.size.y - 0.02 * kbw) / 3))
	# Stacked Word Guess keys take 9% of the height, up to 10% where that keeps them at 44 points.
	var tall_h := maxf(0.09 * size.y, minf(0.1 * size.y, 44 * Style.scale()))
	return Vector2(kw, minf(1.5 * kw, tall_h) if tall else minf(1.45 * kw, 0.085 * size.y))

## Lays out the keyboard and returns its top: across the bottom, or centred in `area` when given (wide windows);
## `tall` keys (Word Guess) take more of the height.
func _keys(tall := false, area := Rect2()) -> float:
	var start := _hits.size()
	var kbw := area.size.x if area.has_area() else minf(size.x * 0.99, size.y * 1.2)
	var kg := 0.01 * kbw
	var k := key_size(tall, area)
	var kw := k.x
	var kh := k.y
	var kb_top := size.y * 0.985 - (3 * kh + 2 * kg)
	var x0 := (size.x - kbw) / 2
	if area.has_area():
		kb_top = area.position.y + (area.size.y - (3 * kh + 2 * kg)) / 2
		x0 = area.position.x
	for r in 3:
		var letters: String = _ROWS[r]
		var y := kb_top + r * (kh + kg)
		var count := letters.length() + (2 if r == 2 else 0)
		var wide := 1.5 if r == 2 else 1.0
		var row_w := (letters.length() + (2 * wide if r == 2 else 0.0)) * kw + (count - 1) * kg
		var x := x0 + (kbw - row_w) / 2
		if r == 2:
			_hits.append([Rect2(x, y, wide * kw, kh), &"enter"])
			x += wide * kw + kg
		for c in letters:
			_hits.append([Rect2(x, y, kw, kh), c])
			x += kw + kg
		if r == 2:
			_hits.append([Rect2(x, y, wide * kw, kh), &"delete"])
	_key_hits = _hits.slice(start)
	return kb_top

## Bounds of the keys laid out by _keys().
func keyboard_rect() -> Rect2:
	_layout()
	var out := Rect2()
	for h: Array in _key_hits:
		out = h[0] if not out.has_area() else out.merge(h[0])
	return out

func _draw_keys(marks := {}) -> void:
	for h: Array in _key_hits:
		var r: Rect2 = h[0]
		var a: Variant = h[1]
		var fill := Style.color(&"key")
		var ink := Style.color(&"text")
		var label := ""
		if a is String:
			label = a.to_upper()
			if marks.has(a):
				fill = Style.color([&"miss", &"near", &"hit"][marks[a]])
				ink = Style.color(&"text" if marks[a] == WordGuess.MISS else &"near_text" if marks[a] == WordGuess.NEAR else &"mark_text")
		elif a == &"enter":
			label = "Enter"
			fill = Style.color(&"guess_fill")
			ink = Style.color(&"deep")
		var edge := Style.color(&"line") if fill == Style.color(&"key") else Color.TRANSPARENT
		if a is String:
			Style.panel(self, r, fill, 0.21 * minf(r.size.x, r.size.y), edge)
			Style.letter(self, r.get_center(), label, key_letter_px(r), ink)
			if marks.has(a):
				Style.mark(self, r, marks[a])
		else:  # Enter shares the letters' size where it fits, else fills its key
			Style.panel(self, r, fill, 0.21 * minf(r.size.x, r.size.y), edge)
			if label != "":
				Style.title(self, r.get_center(), label, 0.75 * key_letter_px(r), ink, 0.86 * r.size.x)
		if a == &"delete":
			_backspace(r, ink)

## Letter size of a key: cap height about 56% of it, the widest capital inside the sides.
static func key_letter_px(r: Rect2) -> float:
	return Style.letter_px(r.size.y, r.size.x, 0.56, 0.86)

func _backspace(r: Rect2, ink: Color) -> void:
	var scale_factor := minf(r.size.x, r.size.y) / 40
	draw_set_transform(r.get_center(), 0, Vector2.ONE * scale_factor)
	var outline := PackedVector2Array([
		Vector2(-12, 0), Vector2(-5, -8), Vector2(11, -8),
		Vector2(11, 8), Vector2(-5, 8), Vector2(-12, 0)
	])
	draw_polyline(outline, ink, 2, true)
	draw_line(Vector2(-1, -3), Vector2(5, 3), ink, 2, true)
	draw_line(Vector2(-1, 3), Vector2(5, -3), ink, 2, true)
	draw_set_transform(Vector2.ZERO)
