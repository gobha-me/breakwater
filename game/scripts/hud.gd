extends CanvasLayer
## The campaign, turn, tide, the town, each engineer's state, the last
## message, and the ending.

const ACTION_NAMES := {
	BreakwaterMission.ACTION_READY: "ready",
	BreakwaterMission.ACTION_MOVED: "moved, may shove or pull",
	BreakwaterMission.ACTION_DONE: "done",
}

## The last enemy-phase step announced: for the input test.
var last_step := ""

var _campaign: Label
var _status: Label
var _town: Label
var _engineers: Label
var _message: Label
var _banner: Label
var _hints: Label
var _step: Label
var _step_tween: Tween


func _ready() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.12, 0.75)
	style.set_content_margin_all(12)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	panel.add_child(column)
	_campaign = _label(column, 18)
	_campaign.modulate = Color(1.0, 0.85, 0.3)
	_campaign.visible = false
	_status = _label(column, 22)
	_town = _label(column, 18)
	_engineers = _label(column, 18)
	# Hover the existing status rows for the ring legend; no focus is taken
	# from keyboard play. Dimmed action state and missing HP are distinct.
	_engineers.mouse_filter = Control.MOUSE_FILTER_PASS
	var tooltip_style := StyleBoxFlat.new()
	tooltip_style.bg_color = Color(0.05, 0.08, 0.12)
	tooltip_style.set_content_margin_all(8)
	tooltip_style.set_corner_radius_all(6)
	_engineers.theme = Theme.new()
	_engineers.theme.set_stylebox("panel", "TooltipPanel", tooltip_style)
	_engineers.theme.set_color("font_color", "TooltipLabel", Color.WHITE)
	_engineers.tooltip_text = (
		"Rings: each lit arc is 1 HP; a dark arc is lost HP."
		+ "\nA dim engineer ring means done for this turn; it brightens next turn."
		+ "\nEach engineer has its own ring colour; red rings mark crawlers, gold rings mark cottages."
	)
	_message = _label(column, 16)
	_message.modulate = Color(1, 0.8, 0.5)

	_hints = Label.new()
	_hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hints.offset_top = -64
	_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hints.add_theme_font_size_override("font_size", 16)
	_hints.add_theme_constant_override("outline_size", 6)
	_hints.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_hints.text = (
		"Click an engineer   ·   green: move   ·   orange or WASD: shove   ·   teal or Shift+WASD: pull"
		+ "\nSpace: end turn   ·   Z undo move   ·   Tab / Esc   ·   R restart   ·   N next   ·   F5 save"
		+ "   ·   C campaign   ·   M sound"
	)
	add_child(_hints)

	_step = Label.new()
	_step.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_step.offset_top = 24
	_step.add_theme_font_size_override("font_size", 36)
	_step.add_theme_constant_override("outline_size", 12)
	_step.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_step.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	_step.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_step.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_step)

	_banner = Label.new()
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_banner.add_theme_font_size_override("font_size", 64)
	_banner.add_theme_constant_override("outline_size", 16)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_banner)


## `campaign` is the campaign's status line, or "" outside a campaign.
func sync(mission: BreakwaterMission, campaign := "") -> void:
	_campaign.text = campaign
	_campaign.visible = not campaign.is_empty()
	var tide := mission.get_tide()
	var over := mission.get_outcome() != BreakwaterMission.OUTCOME_IN_PROGRESS
	_status.text = (
		"Turn %d / %d     Tide %d" % [mission.get_turn(), mission.get_turn_count(), tide]
		+ ("" if over else "  (next %d)" % (tide + 1))
	)
	# One house per cottage, a cross per razed one, and how many more the
	# town can lose before it falls.
	var razed := mission.get_razed()
	var size := mission.get_town_size()
	var spare := mission.get_town_falls_after() - razed - 1
	var town_state := "can lose %d" % spare
	if spare < 0:
		town_state = "fallen"
	elif mission.get_outcome() == BreakwaterMission.OUTCOME_WON:
		town_state = "held"
	elif spare == 0:
		town_state = "one more razed and it falls"
	_town.text = "Town   %s%s   %s" % ["⌂".repeat(size - razed), "✕".repeat(razed), town_state]
	_town.modulate = Color(1, 0.55, 0.45) if spare <= 0 and not over else Color(1, 1, 1)
	var lines: PackedStringArray = []
	for u in mission.get_units():
		if not u["engineer"]:
			continue
		var state: String = "lost"
		if u["alive"]:
			state = "standing" if over else ACTION_NAMES[int(u["action"])]
		lines.append("Engineer %d   %s   %s" % [int(u["id"]) + 1, "●".repeat(u["hp"]), state])
	_engineers.text = "\n".join(lines)
	match mission.get_outcome():
		BreakwaterMission.OUTCOME_WON:
			_banner.text = "The town holds"
			_banner.add_theme_color_override("font_color", Color(0.6, 1, 0.6))
		BreakwaterMission.OUTCOME_LOST:
			_banner.text = "The town is lost"
			_banner.add_theme_color_override("font_color", Color(1, 0.45, 0.4))
		_:
			_banner.text = ""


## Announces an enemy-phase step at the top of the screen, fading after.
func step(text: String) -> void:
	last_step = text
	_step.text = text
	_step.modulate.a = 1.0
	if _step_tween != null:
		_step_tween.kill()
	_step_tween = create_tween()
	_step_tween.tween_interval(1.2)
	_step_tween.tween_property(_step, "modulate:a", 0.0, 0.4)


func say(text: String) -> void:
	_message.text = text


func _label(parent: Control, size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	parent.add_child(label)
	return label
