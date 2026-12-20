## Screen: the licence notices (Notices.text(): Godot's, its components', the fonts'), read-only, in a scrolling list.
## Built the first time it is shown (the text is long). Scrolls by touch drag, wheel, Up/Down, PageUp/PageDown, Home/End.
## Emits back_pressed (button or Escape).
extends Control

signal back_pressed

const _BACK := "‹ Games"
const _CHUNK := 60  ## lines per Label

var _scroll := ScrollContainer.new()
var _column := VBoxContainer.new()
var _labels: Array[Label] = []
var _built := false
var _styled := Color.TRANSPARENT

func _ready() -> void:
	add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var margin := MarginContainer.new()
	margin.name = "Margin"
	_scroll.add_child(margin)
	margin.add_child(_column)
	_column.add_theme_constant_override("separation", 0)
	resized.connect(_layout)
	_layout()
	if visible:
		_build()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready() and visible:
		_build()
		_scroll.scroll_vertical = 0

func _build() -> void:
	if _built:
		return
	_built = true
	var lines := reflow(Notices.text()).split("\n")
	for start in range(0, lines.size(), _CHUNK):
		var label := Label.new()
		label.text = "\n".join(lines.slice(start, start + _CHUNK))
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_column.add_child(label)
		_labels.append(label)
	_styled = Color.TRANSPARENT
	_layout()
	queue_redraw()

## The notices with their hard-wrapped sentences joined, so the label wraps them to the window: a line joins the one
## before when it continues a sentence (starts in lower case, or follows a comma or a dangling OR/AND/OF/...).
static func reflow(text: String) -> String:
	var out := PackedStringArray()
	for line in text.split("\n"):
		var t := line.strip_edges()
		if not out.is_empty() and t != "" and out[-1] != "" and _continues(out[-1], t):
			out[-1] += " " + t
		else:
			out.append(t)
	return "\n".join(out)

static func _continues(prev: String, line: String) -> bool:
	if line.begins_with("==") or line.begins_with("Copyright") or line.begins_with("License:"):
		return false
	var first := line.unicode_at(0)
	if first >= 97 and first <= 122:
		return true
	if prev.ends_with(","):
		return true
	for w in [" OR", " AND", " OF", " THE", " IN", " FOR", " NO", " TO", " ANY", " A", " BY", " ON"]:
		if prev.ends_with(w):
			return true
	return false

func back_rect() -> Rect2:
	var px := Style.px(self, &"label")
	var h := maxf(minf(0.07 * size.y, 0.14 * size.x), 2.2 * px)
	return Rect2(0, 0, Style.width(_BACK, px) + 1.2 * px, h)

## The area under the bar that scrolls.
func body_rect() -> Rect2:
	var top := back_rect().size.y
	return Rect2(0, top, size.x, maxf(0.0, size.y - top))

func _layout() -> void:
	var body := body_rect()
	_scroll.position = body.position
	_scroll.size = body.size
	var pad := Style.px(self, &"small")
	var margin: MarginContainer = _scroll.get_node("Margin")
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, roundi(pad))
	var width := maxf(1.0, body.size.x - 2 * pad - 12)  # 12: room for the scroll bar
	var font := roundi(Style.px(self, &"small"))
	for label in _labels:
		label.custom_minimum_size.x = width
		label.add_theme_font_size_override("font_size", font)
		label.add_theme_font_override("font", Style.font(false))

## How far the list is scrolled, in pixels.
func scrolled() -> int:
	return _scroll.scroll_vertical

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.color(&"bg"))
	var bar := back_rect().size.y
	var px := Style.px(self, &"label")
	Style.text(self, Vector2(0.6 * px + Style.width(_BACK, px) / 2, bar / 2), _BACK, px, Style.color(&"link"))
	var room := size.x - 2 * back_rect().size.x
	Style.say(self, Vector2(size.x / 2, bar / 2), "Licences", Style.px(self, &"heading"), Style.color(&"heading-1"), maxf(room, 0.3 * size.x), 1, &"head")
	draw_line(Vector2(0, bar), Vector2(size.x, bar), Style.color(&"line"))
	var ink := Style.color(&"text").lerp(Style.color(&"bg"), 0.15)
	if _styled != ink:
		_styled = ink
		for label in _labels:
			label.add_theme_color_override("font_color", ink)

func _gui_input(event: InputEvent) -> void:
	var b := event as InputEventMouseButton
	if b != null and b.pressed and b.button_index == MOUSE_BUTTON_LEFT and back_rect().has_point(b.position):
		back_pressed.emit()

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not is_visible_in_tree() or not k.pressed or k.alt_pressed or k.is_command_or_control_pressed():
		return
	var line := roundi(1.25 * Style.px(self, &"small"))
	var page := roundi(0.9 * _scroll.size.y)
	match k.keycode:
		KEY_ESCAPE:
			if not k.echo:
				back_pressed.emit()
		KEY_DOWN: _scroll.scroll_vertical += line
		KEY_UP: _scroll.scroll_vertical -= line
		KEY_PAGEDOWN: _scroll.scroll_vertical += page
		KEY_PAGEUP: _scroll.scroll_vertical -= page
		KEY_HOME: _scroll.scroll_vertical = 0
		KEY_END: _scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
