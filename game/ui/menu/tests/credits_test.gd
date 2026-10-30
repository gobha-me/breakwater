extends SceneTree
## Credits must match the shipping ledger, survive bad data, and preserve a paused watch.

const Launch := preload("res://ui/story/launch.gd")
const Journal := preload("res://ui/menu/journal_book.gd")
const Credits := preload("res://ui/menu/credits.tres")
var failures := 0
var launch: Launch


func _initialize() -> void:
	create_timer(40.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func frames() -> void:
	await process_frame
	await process_frame


func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames()


func joy(button: JoyButton) -> void:
	for pressed in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = 2
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames()


func click_choice(id: String) -> void:
	var button: Button
	for choice in launch.page.buttons:
		if choice.get_meta("choice") == id:
			button = choice
	check(button != null, "visible action exists: " + id)
	if button == null:
		return
	var motion := InputEventMouseMotion.new()
	motion.position = button.get_global_rect().get_center()
	Input.parse_input_event(motion)
	await frames()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = motion.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames()


func check_data() -> void:
	var repo := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	for pair in [["source", "source_sha256"], ["license_source", "license_source_sha256"]]:
		check(
			FileAccess.get_file_as_string(repo.path_join(Credits.data[pair[0]])).sha256_text() == Credits.data[pair[1]],
			"credits trace current source: " + pair[0]
		)
	var journal := Journal.new()
	check(journal.load_pages(Credits) and journal.length() == 7, "seven credit pages load")
	var inventory: Array = []
	var text := ""
	for entry in Credits.data.pages:
		text += entry.body
		inventory.append_array(entry.assets)
	for folder in ["models", "textures", "audio"]:
		for name in DirAccess.get_files_at("res://assets/" + folder):
			if name.get_extension() in ["glb", "jpg", "ogg"]:
				var path := "game/assets/%s/%s" % [folder, name]
				check(inventory.count(path) == 1, "shipping asset credited exactly once: " + path)
	for path in inventory:
		check(FileAccess.file_exists(repo.path_join(path)), "credit names a real shipping asset: " + path)
	check(inventory.size() == 34, "all 27 authored assets and seven extracted model textures credited")
	for credit in [
		"Meshy",
		"nano-banana-pro",
		"meshy-6",
		"meshy-t2",
		"Venice",
		"elevenlabs-sound-effects-v2",
		"elevenlabs-music",
		"ffmpeg",
		"BSD 3-Clause",
		"Godot Engine",
		"godot-cpp",
		"MIT",
		"Catch2",
		"BSL-1.0"
	]:
		check(credit in text, "source-derived credit appears: " + credit)
	var copy := journal.page(1)
	copy.assets.clear()
	copy.body = "changed"
	check(journal.page(1).assets.size() == 8, "nested asset inventory is isolated from page consumers")
	check(journal.page(1).body == Credits.data.pages[1].body, "credit text is isolated from consumers")
	check(journal.page(-1) == Journal.FALLBACK and journal.page(99) == Journal.FALLBACK, "invalid page fallback")
	for resource in [null, JSON.new()]:
		check(not journal.load_pages(resource), "missing or wrong resource data rejected")
		check(journal.length() == 1 and journal.page(0) == Journal.FALLBACK, "invalid data clears stale credits")
		check(journal.load_pages(Credits), "valid credits recover after failure")
	for bad in [
		{"pages": []},
		{"pages": [Credits.data.pages[0], Credits.data.pages[0]]},
		{"pages": [{"id": "empty", "title": " ", "body": "missing heading"}]},
		{"pages": [{"id": "long", "title": "Title", "body": "x".repeat(4001)}]}
	]:
		var resource := JSON.new()
		resource.data = bad
		check(not journal.load_pages(resource) and journal.page(0) == Journal.FALLBACK, "bad pages fail closed")
		journal.load_pages(Credits)


func check_navigation() -> void:
	launch.show_title()
	await frames()
	check(launch.page.body.get_content_height() <= launch.page.body.size.y + 1.0, "title text still fits")
	await click_choice("credits")
	check(launch.screen == "credits" and launch.credits_index == 0, "mouse opens credits at first page")
	launch.page.chosen.emit("credits_back")
	check(launch.credits_index == 0, "credits previous cannot underflow")
	for index in 7:
		await frames()
		check(launch.page.heading.text == Credits.data.pages[index].title, "credit heading from data")
		check(launch.page.body.text.ends_with(Credits.data.pages[index].body), "credit body from data")
		check(
			launch.page.body.get_content_height() <= launch.page.body.size.y + 1.0,
			"credit page %d readable without scrolling" % index
		)
		for button in launch.page.buttons:
			check(root.get_visible_rect().encloses(button.get_global_rect()), "credit control fits viewport")
		if index < 6:
			if index % 2 == 0:
				await key(KEY_ENTER)
			else:
				await joy(JOY_BUTTON_A)
	launch.page.chosen.emit("credits_next")
	check(launch.credits_index == 6, "credits next cannot overflow")
	await joy(JOY_BUTTON_B)
	check(launch.credits_index == 5 and launch.screen == "credits", "controller B goes back a page")
	await key(KEY_ESCAPE)
	check(launch.credits_index == 4, "Escape goes back a page")
	await click_choice("menu")
	check(launch.screen == "title" and launch.stage == null, "credits returns without starting a mission")
	await click_choice("credits")
	check(launch.credits_index == 0, "reopening credits resets to first page")
	await joy(JOY_BUTTON_B)
	check(launch.screen == "title", "controller B from first page returns to menu")
	launch.credits.load_pages(null)
	launch.show_credits()
	await frames()
	check(launch.page.heading.text == Journal.FALLBACK.title, "missing credits have a readable fallback")
	check(launch.page.buttons.size() == 1, "fallback has a single return action")
	await key(KEY_ENTER)
	check(launch.screen == "title", "keyboard can leave missing credits")
	launch.credits.load_pages(Credits)


func run() -> void:
	root.size = Vector2i(1280, 720)
	check_data()
	launch = Launch.new()
	root.add_child(launch)
	await check_navigation()
	launch.page.chosen.emit("play")
	launch.page.chosen.emit("deploy")
	var original: int = launch.stage.mission.get_state_hash()
	launch.show_pause()
	launch.page.chosen.emit("menu")
	await frames()
	check(launch.page.body.get_content_height() <= launch.page.body.size.y + 1.0, "Continue title still fits")
	await click_choice("credits")
	await key(KEY_SPACE)
	check(paused and not launch.stage.can_process(), "credits keep tactical input and playback paused")
	check(launch.stage.mission.get_state_hash() == original, "credits input preserves the real campaign")
	await click_choice("menu")
	await click_choice("resume")
	check(launch.screen == "mission" and not paused, "Continue still resumes after credits")
	check(launch.stage.mission.get_state_hash() == original, "Continue retains exact pre-credits state")
	launch.queue_free()
	await frames()
	print("credits tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
