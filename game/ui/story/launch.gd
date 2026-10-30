extends Node
## Owns only the story/menu flow. The existing mission scene remains untouched.

const Page := preload("res://ui/story/story_page.gd")
const Audio := preload("res://scripts/audio.gd")
const Book := preload("res://ui/story/story_book.gd")
const Journal := preload("res://ui/menu/journal_book.gd")
const Rules := preload("res://ui/menu/rules.tres")
const Credits := preload("res://ui/menu/credits.tres")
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
var book := Book.new()
var briefed_seed := -1
var rules := Journal.new()
var rules_index := 0
var credits := Journal.new()
var credits_index := 0
var fullscreen: bool:
	get:
		return bool(preferences.store.values.fullscreen)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	preferences = get_node("/root/Preferences")
	if direct_mission_requested() and scripted_mission_requested():
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		return
	book.load_book()
	rules.load_pages(Rules)
	credits.load_pages(Credits)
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
	if direct_mission_requested():
		_create_stage()
		resume_mission()
		return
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


static func scripted_mission_requested() -> bool:
	for argument in OS.get_cmdline_user_args():
		for key in ["log", "autoplay", "capture"]:
			if argument.begins_with("--%s=" % key):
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
	var choices := [
		["play", "New game"],
		["settings", "Settings"],
		["rules", "How to play"],
		["credits", "Credits"],
		["intro", "Read the opening"],
		["quit", "Quit"]
	]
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
	_create_stage()
	stage.start_campaign(0)
	resume_mission()


func _create_stage() -> void:
	stage = load("res://scenes/main.tscn").instantiate()
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(stage)
	# Music and effect tails continue while the journal freezes tactical playback.
	stage.audio.process_mode = Node.PROCESS_MODE_ALWAYS
	preferences.bind_audio(stage.audio)


func resume_mission() -> void:
	if stage == null:
		return
	if not stage.playing and stage.mission.get_outcome() == BreakwaterMission.OUTCOME_LOST:
		show_epilogue()
		return
	if stage.campaign.active() and not stage.playing:
		if stage.mission.get_outcome() == BreakwaterMission.OUTCOME_WON:
			show_debrief()
			return
		if briefed_seed != stage.mission.get_seed():
			show_briefing()
			return
	if page != null:
		page.hide()
	screen = "mission"
	get_tree().paused = false


func show_briefing() -> void:
	if stage == null or not stage.campaign.active():
		return
	var entry: Dictionary = book.chapter(stage.campaign.index)
	show_page(
		"briefing",
		entry.title,
		(
			"WATCH %d / %d\n\n%s\n\n%s"
			% [stage.campaign.index + 1, stage.campaign.length(), entry.briefing, book.objective()]
		),
		[["deploy", "Take this watch"], ["menu", "Main menu"]]
	)


func show_debrief() -> void:
	if stage == null or stage.mission.get_outcome() != BreakwaterMission.OUTCOME_WON:
		return
	var entry: Dictionary = book.chapter(stage.campaign.index)
	var choices := [["menu", "Main menu"]]
	if stage.campaign.index + 1 < stage.campaign.length():
		choices.push_front(["advance_watch", "Take the next watch"])
	else:
		choices = [["epilogue", "Read the dawn report"]]
	show_page(
		"debrief",
		"Watch %d held." % (stage.campaign.index + 1),
		(
			"%s\n\nWatch score: %d    Campaign score: %d"
			% [entry.debrief, stage.mission.get_score(), stage.campaign.score(stage.mission)]
		),
		choices
	)


func advance_watch() -> void:
	if stage == null or stage.playing or stage.mission.get_outcome() != BreakwaterMission.OUTCOME_WON:
		return
	if not stage.campaign.active() or stage.campaign.index + 1 >= stage.campaign.length():
		return
	stage.next_mission()
	briefed_seed = -1
	show_briefing()


func show_epilogue() -> void:
	if stage == null or stage.playing:
		return
	var outcome: int = stage.mission.get_outcome()
	var won: bool = (
		outcome == BreakwaterMission.OUTCOME_WON
		and stage.campaign.active()
		and stage.campaign.index + 1 == stage.campaign.length()
	)
	if not won and outcome != BreakwaterMission.OUTCOME_LOST:
		return
	var entry := book.ending(won)
	var score: int = stage.campaign.score(stage.mission) if stage.campaign.active() else stage.mission.get_score()
	var choices := [["menu", "Main menu"]]
	if not won:
		choices.push_front(["retry", "Try this watch again"])
	show_page(
		"epilogue_win" if won else "epilogue_lose",
		entry.title,
		"%s\n\n%s score: %d" % [entry.body, "Campaign" if stage.campaign.active() else "Watch", score],
		choices
	)


func _process(_delta: float) -> void:
	_observe_story()


func _observe_story() -> void:
	if stage == null or screen != "mission" or stage.playing:
		return
	if stage.mission.get_outcome() == BreakwaterMission.OUTCOME_LOST:
		show_epilogue()
	elif not stage.campaign.active():
		return
	elif stage.mission.get_outcome() == BreakwaterMission.OUTCOME_WON:
		show_debrief()
	elif (
		stage.mission.get_outcome() == BreakwaterMission.OUTCOME_IN_PROGRESS
		and briefed_seed != stage.mission.get_seed()
	):
		show_briefing()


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


func show_rules() -> void:
	rules_index = clampi(rules_index, 0, rules.length() - 1)
	var entry: Dictionary = rules.page(rules_index)
	var choices := [["rules_back", "Previous page"], ["menu", "Main menu"]]
	if rules_index + 1 < rules.length():
		choices.push_front(["rules_next", "Next page"])
	if rules_index == 0:
		choices.erase(["rules_back", "Previous page"])
	show_page(
		"rules", entry.title, "FIELD GUIDE %d / %d\n\n%s" % [rules_index + 1, rules.length(), entry.body], choices
	)
	page.body.add_theme_font_size_override("normal_font_size", 18)


func show_credits() -> void:
	credits_index = clampi(credits_index, 0, credits.length() - 1)
	var entry: Dictionary = credits.page(credits_index)
	var choices := [["credits_back", "Previous page"], ["menu", "Main menu"]]
	if credits_index + 1 < credits.length():
		choices.push_front(["credits_next", "Next page"])
	if credits_index == 0:
		choices.erase(["credits_back", "Previous page"])
	show_page(
		"credits", entry.title, "CREDITS %d / %d\n\n%s" % [credits_index + 1, credits.length(), entry.body], choices
	)
	page.body.add_theme_font_size_override("normal_font_size", 18)


func clear_stage() -> void:
	get_tree().paused = false
	briefed_seed = -1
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
		"deploy":
			if stage != null and stage.mission.get_outcome() == BreakwaterMission.OUTCOME_IN_PROGRESS:
				briefed_seed = stage.mission.get_seed()
				resume_mission()
		"advance_watch":
			advance_watch()
		"epilogue":
			show_epilogue()
		"retry":
			if stage != null and not stage.playing and stage.mission.get_outcome() == BreakwaterMission.OUTCOME_LOST:
				stage.restart(stage.mission.get_seed())
				briefed_seed = -1
				resume_mission()
		"settings":
			show_settings()
		"rules":
			rules_index = 0
			show_rules()
		"rules_next":
			rules_index += 1
			show_rules()
		"rules_back":
			rules_index -= 1
			show_rules()
		"credits":
			credits_index = 0
			show_credits()
		"credits_next":
			credits_index += 1
			show_credits()
		"credits_back":
			credits_index -= 1
			show_credits()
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
			if screen == "debrief" and stage != null and stage.campaign.over:
				show_epilogue()
			else:
				if screen.begins_with("epilogue"):
					clear_stage()
				show_title()
		"quit":
			Audio.quit(get_tree(), 0)


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if (
		screen == "mission"
		and stage != null
		and stage.playing
		and stage.campaign.active()
		and event is InputEventKey
		and event.pressed
		and event.keycode == KEY_N
	):
		# Campaign navigation waits for playback, just like the watch-report button.
		get_viewport().set_input_as_handled()
		return
	if screen == "mission":
		_observe_story()
		if screen != "mission":
			get_viewport().set_input_as_handled()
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
			"briefing", "debrief":
				_choose("menu")
			"epilogue_win", "epilogue_lose":
				_choose("menu")
			"rules":
				if rules_index > 0:
					_choose("rules_back")
				else:
					show_title()
			"credits":
				if credits_index > 0:
					_choose("credits_back")
				else:
					show_title()
		get_viewport().set_input_as_handled()
