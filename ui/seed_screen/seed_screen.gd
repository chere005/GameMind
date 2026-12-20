## Screen: the one seed every game takes its puzzles from. Shows it; New seed, Copy, Paste and a field to enter one.
## Emits back_pressed/new_seed_pressed/seed_entered; reads SeedState, never changes it or the games (App does).
extends Control

signal back_pressed
signal new_seed_pressed
signal seed_entered(code: String)

var seeds: SeedState  ## set by App
var busy := false  ## a game is under way: changing the seed restarts it, so ask first
var message := ""
var _sure := false
var _seed := Label.new()
var _field := LineEdit.new()
var _message := Label.new()
var _buttons: Array[Button] = []
var _title: Label
var _help: Label
var _styled := Color.TRANSPARENT
var _short := false  ## window too short for the roomy column
var _clipboard_callback: Variant
var _copy_callback: Variant

const NOT_DIGITS := "Not a seed. It is six digits, such as 123 456; older seeds with letters no longer work."

func _ready() -> void:
	var scroll := ScrollContainer.new()
	add_child(scroll)
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var column := VBoxContainer.new()
	center.add_child(column)
	_title = Label.new()
	var title := _title
	title.text = "Seed"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	_help = Label.new()
	var help := _help
	help.text = "Every game takes its puzzles from this seed. Use the same seed on two devices to get the same puzzles."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(help)
	_seed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_seed)
	var top := _row(column)
	_add_button(top, "New seed", _new)
	_add_button(top, "Copy", _copy)
	_field.placeholder_text = "Seed, such as 123 456"
	_field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER  # phones open the number pad (the web build too)
	_field.max_length = 12
	_field.select_all_on_focus = true
	_field.text_changed.connect(_edited)
	_field.text_submitted.connect(func(_text: String) -> void: _use())
	column.add_child(_field)
	var bottom := _row(column)
	_add_button(bottom, "Paste", _paste)
	_add_button(bottom, "Use seed", _use)
	_add_button(column, "‹ Games", _back)
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_message)
	resized.connect(_resize.bind(column))
	_resize(column)
	_show_seed()

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		_sure = false  # never outlives the screen
		_field.text = ""
		if visible:
			_show_seed()

## Called by App when the screen opens and after it changed the seed.
func show_seed(text := "") -> void:
	_sure = false
	message = text
	_field.text = ""
	_show_seed()

func _show_seed() -> void:
	_seed.text = SharedSeed.display(seeds.code) if seeds != null else ""
	_say(message)

func _row(column: VBoxContainer) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	return row

func _add_button(column: BoxContainer, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size.y = 44
	button.pressed.connect(action)
	column.add_child(button)
	_buttons.append(button)

func _resize(column: VBoxContainer) -> void:
	var unit := Style.unit(get_viewport_rect().size)
	# A short window (phone on its side, the smallest desktop window) widens the column so the help takes fewer lines,
	# sets the help as a caption, packs it tighter and lets a message take the help's place, so it all fits unscrolled.
	_short = size.y < 32 * unit
	column.custom_minimum_size.x = minf(size.x * 0.9, (32 if _short else 20) * unit)
	var gap := roundi((0.25 if _short else 0.4) * unit)
	column.add_theme_constant_override("separation", gap)
	_fit_message()
	for child in column.find_children("*", "Control", true, false):
		if child is BoxContainer:
			child.add_theme_constant_override("separation", gap)
			continue
		var role := &"display" if child == _seed else &"heading" if child == _title else &"label" if child is Button else &"small" if child == _help and _short else &"body"
		child.add_theme_font_size_override("font_size", roundi(Style.px(self, role)))
		child.add_theme_font_override("font", Style.font(&"head" if child == _title else false))
		if child is Button:
			child.custom_minimum_size.y = 2.2 * Style.px(self, &"label")

func _say(text: String) -> void:
	message = text
	_message.text = text
	_fit_message()

# A short window keeps no empty line for the message, and a message there takes the help's place.
func _fit_message() -> void:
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
			_field.text = ""
			_say(NOT_DIGITS)
			return
	if _field.text != text:
		_field.text = text
		_field.caret_column = text.length()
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
		_field.text = seeds.code  # the browser refused the clipboard: let the player select it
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
	var ink := Style.color(&"text")
	if _styled == Style.color(&"bg"):
		return
	_styled = Style.color(&"bg")
	for button in _buttons:
		button.add_theme_color_override("font_color", ink)
		button.add_theme_color_override("font_hover_color", ink)
		button.add_theme_color_override("font_pressed_color", ink)
		button.add_theme_color_override("font_disabled_color", Style.color(&"dim"))
		for state in ["normal", "hover", "pressed", "disabled"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Style.color(&"key" if state == "normal" else &"key_down")
			box.set_corner_radius_all(10)
			button.add_theme_stylebox_override(state, box)
	_field.add_theme_color_override("font_color", ink)
	_field.add_theme_color_override("font_placeholder_color", Style.color(&"dim"))
	var field := StyleBoxFlat.new()
	field.bg_color = Style.color(&"cell")
	field.set_corner_radius_all(10)
	field.set_content_margin_all(10)
	_field.add_theme_stylebox_override("normal", field)
	for label in find_children("*", "Label", true, false):
		label.add_theme_color_override("font_color", ink)
	_seed.add_theme_color_override("font_color", Style.color(&"heading-1"))
