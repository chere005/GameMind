## Screen: the one seed every game takes its puzzles from. On top the seed with Copy and New seed; under it a field for
## another one, whose one button is Paste while the field is empty and Use seed once it is not.
## Emits back_pressed/new_seed_pressed/seed_entered; reads SeedState, never changes it or the games (App does).
extends Control

signal back_pressed
signal new_seed_pressed
signal seed_entered(code: String)

var seeds: SeedState  ## set by App
var tap := false  ## set by App: an iPhone held next to this one can take the seed
var busy := false  ## a game is under way: changing the seed restarts it, so ask first
var message := ""
var _sure := false
var _seed := Label.new()
var _field := LineEdit.new()
var _message := Label.new()
var _copy_new: Array[Button] = []
var _go := Button.new()  ## Paste or Use seed
var _games := Button.new()  ## ‹ Games, top left as on every screen
var _scroll := ScrollContainer.new()
var _gap := Control.new()  ## between the seed and the field for another one
var _title: Label
var _help: Label
var _styled := Color.TRANSPARENT
var _short := false  ## window too short for the roomy column
var _clipboard_callback: Variant
var _copy_callback: Variant

const HELP := "The same seed gives the same puzzles on any device."
const TAP_HELP := " To send it, hold the tops of two iPhones together."
const NOT_DIGITS := "Not a seed. It is six digits, such as 123 456; older seeds with letters no longer work."

func _ready() -> void:
	add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(center)
	var column := VBoxContainer.new()
	center.add_child(column)
	_title = Label.new()
	_title.text = "Seed"
	_help = Label.new()
	for label: Label in [_title, _seed, _help]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
	_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var mine := _row(column)
	for pair: Array in [["Copy", _copy], ["New seed", _new]]:
		var button := Button.new()
		button.text = pair[0]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(pair[1])
		mine.add_child(button)
		_copy_new.append(button)
	column.add_child(_gap)
	var other := _row(column)
	_field.placeholder_text = "Enter a seed"
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER  # phones open the number pad (the web build too)
	_field.max_length = 12
	_field.select_all_on_focus = true
	_field.text_changed.connect(_edited)
	_field.text_submitted.connect(func(_text: String) -> void: _use())
	other.add_child(_field)
	_go.pressed.connect(func() -> void:
		if _field.text.is_empty():
			_paste()
		else:
			_use())
	other.add_child(_go)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_message)
	_games.text = "‹ Games"
	_games.pressed.connect(_back)
	add_child(_games)
	resized.connect(_resize.bind(column))
	_resize(column)
	_put("")
	_show_seed()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		_sure = false  # never outlives the screen
		_put("")
		if visible:
			_show_seed()

## Called by App when the screen opens and after it changed the seed.
func show_seed(text := "") -> void:
	_sure = false
	message = text
	_put("")
	_show_seed()

## A seed from an iPhone held next to this one: put in the field, where Use seed checks and asks as for a typed one.
func receive(code: String) -> void:
	if code == seeds.code:
		show_seed("This iPhone already has that seed.")
		return
	show_seed("Seed received. Press Use seed to play it.")
	_put(SharedSeed.display(code))

func _show_seed() -> void:
	_seed.text = SharedSeed.display(seeds.code) if seeds != null else ""
	_say(message)

func _row(column: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	return row

## The field's text, and with it what its button does.
func _put(text: String) -> void:
	if _field.text != text:
		_field.text = text
		_field.caret_column = text.length()
	_go.text = "Paste" if text.is_empty() else "Use seed"
	_restyle()

func _restyle() -> void:
	_styled = Color.TRANSPARENT
	queue_redraw()

func _resize(column: VBoxContainer) -> void:
	var unit := Style.unit(get_viewport_rect().size)
	var label := Style.px(self, &"label")
	# The bar of the other screens: ‹ Games at its left, the rest under it.
	var bar := maxf(minf(0.07 * size.y, 0.14 * size.x), 2.2 * label)
	_games.position = Vector2.ZERO
	_games.size = Vector2(Style.width(_games.text, label) + 1.2 * label, bar)
	_scroll.offset_top = bar
	# A short window (phone on its side, the smallest desktop window) widens the column so the help takes fewer lines,
	# sets the help as a caption, packs it tighter and lets a message take the help's place, so it all fits unscrolled.
	_short = size.y < 32 * unit
	column.custom_minimum_size.x = minf(size.x * 0.9, (32 if _short else 20) * unit)
	var gap := roundi((0.25 if _short else 0.6) * unit)
	column.add_theme_constant_override("separation", gap)
	_gap.custom_minimum_size.y = 0.0 if _short else 1.2 * unit
	_fit_message()
	for child: Control in column.find_children("*", "Control", true, false) + [_games]:
		if child is BoxContainer:
			child.add_theme_constant_override("separation", gap)
			continue
		var role := &"display" if child == _seed else &"heading" if child == _title else &"label" if child is Button else &"small" if child == _help and _short else &"body"
		child.add_theme_font_size_override("font_size", roundi(Style.px(self, role)))
		child.add_theme_font_override("font", Style.font(&"head" if child == _title else false))
		if child is Button and child != _games or child == _field:
			child.custom_minimum_size.y = 2.4 * label
	_go.custom_minimum_size.x = Style.width("Use seed", label) + 2 * label  # as wide for Paste, so nothing moves
	_restyle()

func _say(text: String) -> void:
	message = text
	_message.text = text
	_fit_message()

# A short window keeps no empty line for the message, and a message there takes the help's place.
func _fit_message() -> void:
	_help.text = HELP + (TAP_HELP if tap else "")
	_message.visible = not _short or message != ""
	_help.visible = not _short or message == ""

func _edited(text: String) -> void:
	_sure = false
	_take(text)

# Digits, spaces and dashes only. Anything else empties the field and is refused whole: what is left of an
# older letters seed (G2-12345ABC leaves 2-12345) could read as a different six-digit seed.
func _take(text: String) -> void:
	for c in text:
		if c not in "0123456789 -":
			_put("")
			_say(NOT_DIGITS)
			return
	_put(text)
	_say("")

# Changing the seed restarts every game: with one under way the player presses twice.
func _confirmed() -> bool:
	if busy and not _sure:
		_sure = true
		_say("Games in progress start over. Press again to confirm.")
		return false
	return true

func _new() -> void:
	if _confirmed():
		_field.release_focus()
		new_seed_pressed.emit()

func _use() -> void:
	var code := SharedSeed.normalize(_field.text)
	if code.is_empty():
		_sure = false
		_say("Not a seed. It is six digits, such as 123 456.")
	elif _confirmed():
		_field.release_focus()
		seed_entered.emit(code)

func _copy() -> void:
	if OS.has_feature("web"):
		if _copy_callback == null:
			_copy_callback = JavaScriptBridge.create_callback(_web_copy)
			JavaScriptBridge.get_interface("window").gameMindCopy = _copy_callback
		JavaScriptBridge.eval("if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(%s).then(() => window.gameMindCopy(true)).catch(() => window.gameMindCopy(false)); else window.gameMindCopy(false)" % JSON.stringify(seeds.code))
		return
	DisplayServer.clipboard_set(seeds.code)
	_say("Seed copied")

func _web_copy(args: Array) -> void:
	if not args.is_empty() and args[0]:
		_say("Seed copied")
	else:
		_put(seeds.code)  # the browser refused the clipboard: let the player select it
		_field.grab_focus()
		_field.select_all()
		_say("Copy the selected seed")

func _paste() -> void:
	if OS.has_feature("web"):
		if _clipboard_callback == null:
			_clipboard_callback = JavaScriptBridge.create_callback(_web_paste)
			JavaScriptBridge.get_interface("window").gameMindPaste = _clipboard_callback
		JavaScriptBridge.eval("if (navigator.clipboard && navigator.clipboard.readText) navigator.clipboard.readText().then(t => window.gameMindPaste(t)).catch(() => window.gameMindPaste('')); else window.gameMindPaste('')")
		return
	_set_paste(DisplayServer.clipboard_get())

func _web_paste(args: Array) -> void:
	_set_paste(str(args[0]) if not args.is_empty() else "")

func _set_paste(text: String) -> void:
	if text.strip_edges().is_empty():
		_say("Nothing to paste")
		return
	_sure = false
	_take(text.strip_edges())  # checked whole, before the field's max_length can cut it

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and is_visible_in_tree() and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		_back()

func _back() -> void:
	_field.release_focus()
	back_pressed.emit()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Style.color(&"bg"))
	if _styled == Style.color(&"bg"):
		return
	_styled = Style.color(&"bg")
	var ink := Style.color(&"text")
	for button: Button in _copy_new:
		_paint(button, Style.color(&"key"), Style.color(&"key_down"), ink)
	# The next step stands out: with a seed in the field, its button is the bright one.
	if _field.text.is_empty():
		_paint(_go, Style.color(&"key"), Style.color(&"key_down"), ink)
	else:
		_paint(_go, Style.color(&"entry"), Style.color(&"entry").lerp(ink, 0.15), Style.color(&"bg"))
	_paint(_games, Color.TRANSPARENT, Color.TRANSPARENT, Style.color(&"link"))
	_field.add_theme_color_override("font_color", ink)
	_field.add_theme_color_override("font_placeholder_color", Style.color(&"dim"))
	_field.add_theme_stylebox_override("normal", _pill(_field, Style.color(&"cell")))
	_field.add_theme_stylebox_override("focus", _ring(_field))
	for label in find_children("*", "Label", true, false):
		label.add_theme_color_override("font_color", ink)
	_seed.add_theme_color_override("font_color", Style.color(&"heading-1"))
	_help.add_theme_color_override("font_color", Style.color(&"dim"))

func _paint(button: Button, fill: Color, down: Color, ink: Color) -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, ink)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		button.add_theme_stylebox_override(state, _pill(button, fill if state == "normal" else down))
	button.add_theme_stylebox_override("focus", _ring(button))

func _pill(control: Control, fill: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(floori(maxf(control.custom_minimum_size.y, control.size.y) / 2))
	box.corner_detail = 20
	box.content_margin_left = 0.6 * Style.px(self, &"label")
	box.content_margin_right = box.content_margin_left
	return box

# Keyboard focus, and the field being typed in.
func _ring(control: Control) -> StyleBoxFlat:
	var box := _pill(control, Color.TRANSPARENT)
	box.draw_center = false
	box.border_color = Style.color(&"link")
	box.set_border_width_all(ceili(Style.stroke(Style.RING)))
	return box
