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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if direct_mission_requested():
		get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")
		return
	show_intro()
	for arg in OS.get_cmdline_user_args():
		if arg == "--story-screen=title":
			show_title()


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
	show_page(
		"title",
		"BREAKWATER",
		"The water will rise. The town must stand.\n\nA coastal tactics story in five turns.",
		[["play", "Take the watch"], ["intro", "Read the opening"], ["quit", "Quit"]]
	)


func start_mission() -> void:
	if stage != null:
		return
	page.hide()
	stage = load("res://scenes/main.tscn").instantiate()
	add_child(stage)
	screen = "mission"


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
			start_mission()
		"quit":
			Audio.quit(get_tree(), 0)


func _input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("ui_cancel") and screen == "intro":
		_choose("skip")
		get_viewport().set_input_as_handled()
