## Palette, type and panels.
class_name Style

static var _dark := false
static var _palette := {}
## Source Sans 3. Measure and draw with the same static faces on every platform.
static var _body: Font = preload("res://fonts/body.ttf")
static var _strong: Font = preload("res://fonts/strong.ttf")
static var _head: Font = preload("res://fonts/title.ttf")
static var force_scale := 0.0  ## tests: display scale to lay out for (0: the screen's)
static var force_dark := -1  ## tests: 0 light, 1 dark (-1: the system's)

static func sync() -> void:
	if force_dark >= 0:
		set_dark(force_dark == 1)
		return
	var dark := DisplayServer.is_dark_mode()
	if OS.has_feature("web"):
		dark = bool(JavaScriptBridge.eval("matchMedia('(prefers-color-scheme: dark)').matches"))
	set_dark(dark)

static func set_dark(dark: bool) -> void:
	if _dark == dark and not _palette.is_empty():
		return
	_dark = dark
	var roles: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://palette/palette.json"))["roles"]
	for key in roles:
		_palette[StringName(key)] = Color(roles[key]["dark" if dark else "light"])

## The font a `face` names: false body text, true strong (pieces, bold labels), &"head" screen headings,
## &"brand" the app's name.
static func font(face: Variant = false) -> Font:
	match face:
		true: return _strong
		&"head": return _head
		&"brand": return _head
	return _body

static func color(role: StringName) -> Color:
	if _palette.is_empty():
		sync()
	return _palette[role]

static func width(s: String, px: float) -> float:
	return _body.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, roundi(px)).x

## Centred vertically by font ascent+descent so digits do not jump.
static func text(item: CanvasItem, center: Vector2, s: String, px: float, c: Color) -> void:
	var size := roundi(px)
	var base := center + Vector2(-width(s, px) / 2, (_body.get_ascent(size) - _body.get_descent(size)) / 2)
	item.draw_string(_body, base, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, c)

## The least width of an outline on a curve, in pixels of the screen: a thinner anti-aliased line breaks into
## steps on a rounded corner. A window pixel is a screen pixel here (stretch off, hidpi on).
const RING := 2.0

## A drawn line's width: w, but never under RING.
static func stroke(w: float) -> float:
	return maxf(RING, w)

## The rounded-corner check (tests/round.gd): a list that takes every rounded shape as it is drawn, and no shadows,
## which the meter would read as a soft edge. Never set by the app.
static var rounds: Variant = null
static var shots := false

static func _round(item: CanvasItem, r: Rect2, radius: float, stroke_px: float, stroke_color: Color, shadow := 0.0) -> void:
	if rounds is Array:
		rounds.append({"item": item, "rect": r, "r": radius, "stroke": stroke_px, "stroke_color": stroke_color, "shadow": shadow, "stack": get_stack()})

## Where item's drawing lands in its window: Godot draws a Control from a whole pixel, wherever its layout put it.
static func origin(item: CanvasItem) -> Transform2D:
	var t := item.get_global_transform_with_canvas()
	if item is Control and item.get_viewport().gui_snap_controls_to_pixels:
		t.origin = t.origin.round()
	return t

## r with its edges on whole pixels of the screen when item draws upright and unscaled, so an outline lies on whole
## rows and columns instead of being spread thin over the two beside each edge.
static func snap(item: CanvasItem, r: Rect2) -> Rect2:
	if not item.is_inside_tree():
		return r
	var t := origin(item)
	if not (is_equal_approx(t.x.x, 1.0) and is_equal_approx(t.y.y, 1.0) and is_zero_approx(t.x.y) and is_zero_approx(t.y.x)):
		return r
	var a := (r.position + t.origin).round() - t.origin
	var b := (r.end + t.origin).round() - t.origin
	return Rect2(a, b - a)

## What an outline `border_px` wide drawn on r by box() leaves inside it. Square fills and lines kept in here end
## under the outline's curve; drawn to r's own corners they would show outside it.
static func within(item: CanvasItem, r: Rect2, border_px: float) -> Rect2:
	return snap(item, r).grow(-ceilf(maxf(border_px, RING)))

## Anti-aliased rounded rect, optional inner border: at least RING wide on rounded corners, on whole pixels.
static func box(item: CanvasItem, r: Rect2, c: Color, radius: float, border: Color = Color.TRANSPARENT, border_px: float = 0) -> void:
	r = snap(item, r)
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.border_color = border
	sb.set_corner_radius_all(roundi(minf(radius, 0.5 * minf(r.size.x, r.size.y))))
	sb.corner_detail = clampi(ceili(radius / 2.0), 8, 20)
	if border.a > 0 and border_px > 0 and radius > 0:
		border_px = maxf(border_px, RING)
	sb.set_border_width_all(ceili(border_px) if border.a > 0 else 0)  # a border nobody sees would leave the fill a hard edge
	item.draw_style_box(sb, r)
	_round(item, r, sb.corner_radius_top_left, sb.border_width_left if border.a > 0 else 0, border)

## A filled circle with a smooth edge.
static func disc(item: CanvasItem, center: Vector2, radius: float, c: Color) -> void:
	item.draw_circle(center, radius, c, true, -1.0, true)
	_round(item, Rect2(center - Vector2.ONE * radius, Vector2.ONE * 2 * radius), radius, 0, Color.TRANSPARENT)

static func title(item: CanvasItem, at: Vector2, label: String, px: float, ink: Color, limit := INF, face: Variant = true) -> void:
	var f := font(face)
	var n := maxi(1, roundi(px))
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x
	if w > limit:
		n = maxi(1, floori(n * limit / w))
		w = f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x
	var base := at + Vector2(-w / 2, (f.get_ascent(n) - f.get_descent(n)) / 2)
	item.draw_string(f, base, label, HORIZONTAL_ALIGNMENT_LEFT, -1, n, ink)

const CAP := 0.66  ## cap height of Source Sans 3 as a share of its size

## Cap height of text drawn at `px`.
static func cap_height(px: float) -> float:
	return CAP * roundi(px)

## One bold letter size for a box `box` px high and `wide` px wide: cap height fills `fill` of the height, and the
## widest capital (W) still fits `fill_w` of the width, so every letter shares the size.
static func letter_px(box: float, wide: float, fill: float, fill_w: float) -> float:
	var w := _strong.get_string_size("W", HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0
	return minf(fill * box / CAP, fill_w * wide / maxf(0.1, w))

## Bold capital centred on its cap height (not the line box), so tall and short letters sit optically centred.
static func letter(item: CanvasItem, at: Vector2, label: String, px: float, ink: Color) -> void:
	var n := maxi(1, roundi(px))
	var w := _strong.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, n).x
	var base := at + Vector2(-w / 2, CAP * n / 2)
	item.draw_string(_strong, base, label, HORIZONTAL_ALIGNMENT_LEFT, -1, n, ink)

## Word Guess shape mark, so a mark never rests on colour alone: a bar along the foot of a right-place (HIT) tile or key,
## a dot in the top right corner of a right-letter-elsewhere (NEAR) one. `mark` is WordGuess.HIT / NEAR; others draw nothing.
## A `tile`'s dot is nearer its corner, above the top of the letter.
static func mark(item: CanvasItem, r: Rect2, mark: int, tile := false) -> void:
	var s := minf(r.size.x, r.size.y)
	if mark == WordGuess.HIT:
		var h := maxf(2.0, 0.05 * s)  # a short bar along the foot, under the letter
		item.draw_rect(Rect2(r.get_center().x - 0.17 * s, r.end.y - 0.05 * s - h, 0.34 * s, h), color(&"mark_text"))
	elif mark == WordGuess.NEAR:
		var at := 0.095 if tile else 0.12
		disc(item, Vector2(r.end.x - at * s, r.position.y + at * s), maxf(2.0, 0.045 * s), color(&"near_text"))

## Controls have a soft, downwards shadow. Puzzle markings keep their own edges.
static func panel(item: CanvasItem, r: Rect2, fill: Color, radius: float, edge: Color = Color.TRANSPARENT) -> void:
	r = snap(item, r)
	var surface := StyleBoxFlat.new()
	surface.bg_color = fill
	surface.set_corner_radius_all(roundi(minf(radius, minf(r.size.x, r.size.y) / 2)))
	surface.corner_detail = clampi(ceili(radius / 2), 8, 24)
	if edge.a > 0:
		surface.set_border_width_all(ceili(RING))  # 2 pixels on every screen: 1 breaks up on the curve
		surface.border_color = edge
	var depth := clampf(minf(r.size.x, r.size.y) * 0.09, 2, 12 * scale())
	if not shots:
		surface.shadow_color = Color(color(&"shadow"), 0.26 if _dark else 0.12)
		surface.shadow_size = ceili(depth)
		surface.shadow_offset = Vector2.DOWN * depth * 0.42
	item.draw_style_box(surface, r)
	_round(item, r, surface.corner_radius_top_left, surface.border_width_left if edge.a > 0 else 0, edge, 0.0 if shots else depth)

## Type scale: every string a screen draws (bars, buttons, labels, hints, messages, scores) takes one role. Its size is
## the role's share of unit(), which comes from the window, so all screens agree and text grows from phone to TV.
## Glyphs that fill a game piece (tiles, cells, keys, hexagons) size to their piece with letter_px() instead.
const TYPE := {
	&"small": 1.0,  ## captions and hints: game blurbs, deck note, Score/Best, word count
	&"body": 1.2,  ## status lines, messages, clues, found words, questions
	&"label": 1.35,  ## top bars and buttons
	&"heading": 1.9,  ## screen titles
	&"display": 2.5,  ## the app name and the seed
}
const WORD_GUESS := 1.3  ## Word Guess draws its messages this much larger than body

const LEAST_POINTS := 320.0  ## short side of the smallest window laid out for

## Points to pixels: the screen's display scale (2 on Retina). A browser that enlarges its pages (a phone set to bigger
## text) gives the game fewer points on the same screen; the window's short side always counts as LEAST_POINTS or more,
## so the least text sizes do not grow there and take the room of the board and keys.
static func scale() -> float:
	var s := force_scale if force_scale > 0 else DisplayServer.screen_get_scale()
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		s = minf(s, minf(tree.root.size.x, tree.root.size.y) / LEAST_POINTS)
	return maxf(s, 0.1)

## One type unit for a window of `area`: a 24th of its width or a 40th of its height, never under 15 points.
static func unit(area: Vector2) -> float:
	return maxf(15.0 * scale(), minf(area.x / 24.0, area.y / 40.0))

## Pixel size of `role` in the window `item` is drawn in.
static func px(item: CanvasItem, role: StringName) -> float:
	return roundf(TYPE[role] * unit(item.get_viewport_rect().size))

static func strong_width(s: String, px: float, face: Variant = true) -> float:
	return font(face).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(1, roundi(px))).x

static func _width(s: String, px: float, bold: Variant) -> float:
	return width(s, px) if bold is bool and not bold else strong_width(s, px, bold)

## `s` cut at the end with … so it fits `limit`.
static func clip(s: String, px: float, limit: float, bold: Variant = false) -> String:
	if _width(s, px, bold) <= limit:
		return s
	var n := s.length()
	while n > 1 and _width(s.substr(0, n).strip_edges() + "…", px, bold) > limit:
		n -= 1
	return s.substr(0, n).strip_edges() + "…"

## Words of `s` in lines no wider than `limit` (a single long word keeps its own line).
static func wrap_lines(s: String, px: float, limit: float, bold: Variant = false) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" ", false):
		var next := word if line == "" else line + " " + word
		if line != "" and _width(next, px, bold) > limit:
			out.append(line)
			line = word
		else:
			line = next
	if line != "":
		out.append(line)
	return out

## Size `s` is drawn at by say(): `px`, shrunk to fit `most` lines of `limit`, never under the small role.
static func say_px(item: CanvasItem, s: String, px: float, limit: float, most := 1, bold: Variant = false) -> float:
	var least := minf(px, Style.px(item, &"small"))
	var n := px
	while n > least and wrap_lines(s, n, limit, bold).size() > most:
		n = maxf(least, n * 0.94)
	return n

## Interface text centred on `center`: wraps to at most `most` lines of `limit`, shrinks no smaller than the small
## role, then cuts the last line with …, so nothing overflows or turns tiny.
static func say(item: CanvasItem, center: Vector2, s: String, px: float, c: Color, limit: float, most := 1, bold: Variant = false) -> void:
	var n := say_px(item, s, px, limit, most, bold)
	var lines := wrap_lines(s, n, limit, bold)
	if lines.size() > most:
		var rest := " ".join(lines.slice(most - 1))
		lines = lines.slice(0, most - 1)
		lines.append(rest)
	var step := 1.25 * n
	var y: float = center.y - step * (lines.size() - 1) / 2
	for line in lines:
		line = clip(line, n, limit, bold)
		if not (bold is bool and not bold):
			title(item, Vector2(center.x, y), line, n, c, INF, bold)
		else:
			text(item, Vector2(center.x, y), line, n, c)
		y += step

## say() with the left edge at `left` instead of centred.
static func say_left(item: CanvasItem, left: float, y: float, s: String, px: float, c: Color, limit: float, bold: Variant = false) -> void:
	var n := say_px(item, s, px, limit, 1, bold)
	var line := clip(s, n, limit, bold)
	say(item, Vector2(left + _width(line, n, bold) / 2, y), line, n, c, limit, 1, bold)

const PILL_PAD := 1.6

## Use the same history control on every game, with a full-height hit area.
static func history_rect(bar: Vector2, px: float) -> Rect2:
	var width := maxf(2.2 * px, 44.0 * scale())
	return Rect2((bar.x - width) / 2, 0, width, bar.y)

static func history_icon(item: CanvasItem, hit: Rect2) -> void:
	var c := hit.get_center()
	var rad := minf(0.49 * px(item, &"label"), 0.32 * hit.size.y)
	var ink := color(&"link")
	var line := stroke(rad * 0.19)
	# Open clock with a return arrow. Rounded hand ends keep the icon crisp at small sizes.
	item.draw_arc(c, rad, -PI, 0.79 * PI, 48, ink, line, true)
	var tip := c + Vector2.LEFT * rad
	var arm := 0.42 * rad
	item.draw_polyline(PackedVector2Array([tip + Vector2(-arm, -arm), tip, tip + Vector2(arm, -arm)]), ink, line, true)
	for hand: Vector2 in [Vector2(0, -0.55), Vector2(0.42, 0.24)]:
		var end := c + hand * rad
		item.draw_line(c, end, ink, line, true)
		item.draw_circle(end, line / 2, ink, true, -1, true)
	item.draw_circle(c, line / 2, ink, true, -1, true)

## The first of `labels` whose button (text and 1.2 em of padding) fits `room`; the last when none does.
static func fit_label(labels: Array, px: float, room: float) -> String:
	for label: String in labels:
		if width(label, px) + PILL_PAD * px <= room:
			return label
	return labels[-1]

## Buttons on the history screen. `live` false dims it.
static func pill(item: CanvasItem, r: Rect2, label: String, px: float, live := true) -> void:
	panel(item, r, color(&"key"), 0.5 * r.size.y)
	text(item, r.get_center(), label, px, color(&"link" if live else &"dim"))
