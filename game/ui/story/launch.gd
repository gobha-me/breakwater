extends Node
## Owns only the story/menu flow. The existing mission scene remains untouched.

const Page := preload("res://ui/story/story_page.gd")
const Audio := preload("res://scripts/audio.gd")
const INTRO := [
	[
		"The wall remembers.",
		(
			"For sixty winters, the seawall kept the harbour in and the deep water out. "
			+ "Tonight the spring tide has met a storm surge. The old mortar is giving way.\n\n"
			+ "Beyond the breach, shells scrape stone. The crawlers have followed the flood inland."
		)
	],
	[
		"Three orange coats.",
		(
			"Mara knows every joint in the wall. Ivo keeps the harbour winches turning. "
			+ "Ren was apprenticed here last spring. They are engineers, not soldiers.\n\n"
			+ "They have push-poles, harpoon lines, and five turns to keep the town standing. "
			+ "Give ground to the sea. Give the crawlers nothing."
		)
	],
]

var page: Page
var stage: Node
var screen := ""
var intro_index := 0
var settings_return := "title"
var preferences: Node
var fullscreen: bool:
	get:
		return bool(preferences.store.values.fullscreen)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	preferences = get_node("/root/Preferences")
	if direct_mission_requested():
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		return
	var menu_buttons := {"ui_accept": JOY_BUTTON_A, "ui_cancel": JOY_BUTTON_B}
	for action in menu_buttons:
		var button := InputEventJoypadButton.new()
		button.device = -1
		button.button_index = menu_buttons[action]
		if not InputMap.action_has_event(action, button):
			InputMap.action_add_event(action, button)
	if not InputMap.has_action("pause_menu"):
		InputMap.add_action("pause_menu")
		var start := InputEventJoypadButton.new()
		start.device = -1
		start.button_index = JOY_BUTTON_START
		InputMap.action_add_event("pause_menu", start)
	show_intro()
	for arg in OS.get_cmdline_user_args():
		if arg == "--story-screen=title":
			show_title()
		elif arg == "--story-screen=settings":
			show_settings()


static func direct_mission_requested() -> bool:
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if arg.begins_with("--story-screen="):
			return false
	for arg in args:
		for key in ["seed", "campaign", "log", "autoplay", "capture"]:
			if arg.begins_with("--%s=" % key):
				return true
	return false


func show_page(id: String, title: String, text: String, choices: Array) -> void:
	if stage != null:
		get_tree().paused = true
	screen = id
	if page == null:
		var overlay := CanvasLayer.new()
		overlay.layer = 100
		add_child(overlay)
		page = Page.new()
		overlay.add_child(page)
		page.chosen.connect(_choose)
	page.show()
	page.present(title, text, choices)


func show_intro() -> void:
	show_page("intro", INTRO[intro_index][0], INTRO[intro_index][1], [["advance", "Continue"], ["skip", "Skip intro"]])


func show_title() -> void:
	var choices := [["play", "New game"], ["settings", "Settings"], ["intro", "Read the opening"], ["quit", "Quit"]]
	if stage != null and stage.campaign.active() and not stage.campaign.over:
		choices.insert(1, ["resume", "Continue campaign (this session)"])
	show_page(
		"title",
		"BREAKWATER",
		"The water will rise. The town must stand.\n\nA coastal tactics story in five turns.",
		choices
	)


func start_mission() -> void:
	if stage != null:
		return
	stage = load("res://scenes/main.tscn").instantiate()
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(stage)
	stage.start_campaign(0)
	preferences.bind_audio(stage.audio)
	resume_mission()


func resume_mission() -> void:
	if stage == null:
		return
	page.hide()
	screen = "mission"
	get_tree().paused = false


func show_pause() -> void:
	if stage == null:
		return
	show_page(
		"pause",
		"The watch can wait.",
		"Take a breath. The tide waits for your next order.",
		[["resume", "Resume"], ["settings", "Settings"], ["menu", "Quit to menu"], ["quit", "Quit game"]]
	)


func show_settings(focus: String = "fullscreen") -> void:
	if screen != "settings":
		settings_return = "pause" if screen == "pause" else "title"
	show_page(
		"settings",
		"Settings",
		"Left / Right: adjust volume. Enter / A: toggle or cycle.\n" + preferences.feedback(),
		[
			["fullscreen", "Fullscreen: " + ("On" if fullscreen else "Off")],
			["vsync", "VSync: " + ("On" if preferences.store.values.vsync else "Off")],
			["master", "Master volume: %d%%" % roundi(preferences.store.values.master * 100.0)],
			["music", "Music volume: %d%%" % roundi(preferences.store.values.music * 100.0)],
			["sfx", "Effects volume: %d%%" % roundi(preferences.store.values.sfx * 100.0)],
			["back", "Back"]
		]
	)
	page.focus_choice.call_deferred(focus)


func clear_stage() -> void:
	get_tree().paused = false
	if stage != null:
		stage.audio.silence()
		remove_child(stage)
		stage.queue_free()
		stage = null


func _exit_tree() -> void:
	if stage != null:
		stage.audio.silence()
	get_tree().paused = false


func _choose(id: String) -> void:
	match id:
		"advance":
			intro_index += 1
			if intro_index < INTRO.size():
				show_intro()
			else:
				intro_index = 0
				show_title()
		"skip":
			intro_index = 0
			show_title()
		"intro":
			intro_index = 0
			show_intro()
		"play":
			clear_stage()
			start_mission()
		"resume":
			resume_mission()
		"settings":
			show_settings()
		"fullscreen":
			preferences.set_preference("fullscreen", not fullscreen)
			show_settings()
		"vsync":
			preferences.set_preference("vsync", not preferences.store.values.vsync)
			show_settings("vsync")
		"master", "music", "sfx":
			var current: float = preferences.store.values[id]
			preferences.set_preference(id, 0.0 if current >= 1.0 else snappedf(current + 0.1, 0.1))
			show_settings(id)
		"back":
			if settings_return == "pause":
				show_pause()
			else:
				show_title()
		"menu":
			show_title()
		"quit":
			Audio.quit(get_tree(), 0)


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if screen == "settings" and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and focus.get_meta("choice", "") in ["master", "music", "sfx"]:
			var key: String = focus.get_meta("choice")
			var delta := 0.1 if event.is_action_pressed("ui_right") else -0.1
			preferences.set_preference(key, snappedf(float(preferences.store.values[key]) + delta, 0.1))
			show_settings(key)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_menu"):
		match screen:
			"intro":
				_choose("skip")
			"mission":
				show_pause()
			"pause":
				resume_mission()
			"settings":
				_choose("back")
		get_viewport().set_input_as_handled()
