extends Control
## Shared full-screen story/menu page. Every action is a native focusable button.

signal chosen(id: String)

const Coast := preload("res://ui/story/coast.gd")

var actions: VBoxContainer
var body: RichTextLabel
var heading: Label
var buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var coast := Coast.new()
	coast.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(coast)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 64)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var columns := HBoxContainer.new()
	margin.add_child(columns)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_stretch_ratio = 0.62
	content.add_theme_constant_override("separation", 12)
	columns.add_child(content)
	var space := Control.new()
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.size_flags_stretch_ratio = 0.38
	columns.add_child(space)
	var label := Label.new()
	label.text = "BREAKWATER    /    COASTAL FIELD JOURNAL"
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_color", Color("efb95b"))
	content.add_child(label)
	heading = Label.new()
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.add_theme_font_size_override("font_size", 52)
	heading.add_theme_color_override("font_color", Color("f2e5cd"))
	content.add_child(heading)
	body = RichTextLabel.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("normal_font_size", 21)
	body.add_theme_color_override("default_color", Color("c8d8d7"))
	body.focus_mode = Control.FOCUS_NONE
	body.selection_enabled = true
	content.add_child(body)
	actions = VBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)
	var footer := Label.new()
	footer.text = "Arrows / D-pad: navigate    Enter / A: choose    Esc / B: back"
	footer.add_theme_font_size_override("font_size", 14)
	footer.add_theme_color_override("font_color", Color("9ab6b9"))
	content.add_child(footer)


func present(title: String, text: String, choices: Array) -> void:
	body.add_theme_font_size_override("normal_font_size", 21)
	heading.text = title
	body.text = text
	body.scroll_to_line(0)
	for button in buttons:
		actions.remove_child(button)
		button.queue_free()
	buttons.clear()
	for choice in choices:
		var button := Button.new()
		button.text = choice[1]
		button.set_meta("choice", choice[0])
		button.custom_minimum_size = Vector2(0, 42)
		button.add_theme_font_size_override("font_size", 20)
		button.add_theme_color_override("font_color", Color("f2e5cd"))
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("29434d") if state == "normal" else Color("3c5960")
			style.set_border_width_all(2 if state == "focus" else 1)
			style.border_color = Color("efb95b") if state == "focus" else Color("58767c")
			style.set_corner_radius_all(4)
			button.add_theme_stylebox_override(state, style)
		button.pressed.connect(func() -> void: chosen.emit(str(button.get_meta("choice"))))
		button.mouse_entered.connect(button.grab_focus)
		actions.add_child(button)
		buttons.append(button)
	for i in buttons.size():
		buttons[i].focus_neighbor_top = buttons[posmod(i - 1, buttons.size())].get_path()
		buttons[i].focus_neighbor_bottom = buttons[(i + 1) % buttons.size()].get_path()
	focus_first.call_deferred()


func focus_first() -> void:
	if not buttons.is_empty():
		buttons[0].grab_focus()


func focus_choice(id: String) -> void:
	for button in buttons:
		if button.get_meta("choice") == id:
			button.grab_focus()
			return
