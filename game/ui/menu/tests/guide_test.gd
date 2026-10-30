extends SceneTree
## All rules pages must be reachable, readable, source-traceable, and safe at boundaries.

const Launch := preload("res://ui/story/launch.gd")
const Journal := preload("res://ui/menu/journal_book.gd")
const Rules := preload("res://ui/menu/rules.tres")
var failures := 0


func _initialize() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func settle() -> void:
	await process_frame
	await process_frame


func key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await settle()


func run() -> void:
	root.size = Vector2i(1280, 720)
	var source := ProjectSettings.globalize_path("res://").path_join("../docs/RULES.md").simplify_path()
	check(
		FileAccess.get_file_as_string(source).sha256_text() == Rules.data.source_sha256,
		"guide tracks current rules source"
	)
	var journal := Journal.new()
	check(journal.load_pages(Rules) and journal.length() == 6, "six shipping guide pages load")
	check(
		journal.page(-1) == Journal.FALLBACK and journal.page(6) == Journal.FALLBACK,
		"invalid indices have safe fallback"
	)
	var invalid: Array = [null, JSON.new()]
	for value in [{}, {"pages": []}, {"pages": ["bad"]}, {"pages": [{"id": "x", "title": "x", "body": ""}]}]:
		var resource := JSON.new()
		resource.data = value
		invalid.append(resource)
	var duplicate := JSON.new()
	duplicate.data = {"pages": [Rules.data.pages[0], Rules.data.pages[0]]}
	invalid.append(duplicate)
	for resource in invalid:
		check(not journal.load_pages(resource), "malformed guide rejected")
		check(journal.length() == 1 and journal.page(0) == Journal.FALLBACK, "bad data clears stale pages")
	var launch := Launch.new()
	root.add_child(launch)
	launch.show_title()
	var guide_button: Button
	for button in launch.page.buttons:
		if button.get_meta("choice") == "rules":
			guide_button = button
	check(guide_button != null, "main menu exposes How to play")
	guide_button.pressed.emit()
	await settle()
	check(launch.screen == "rules" and launch.rules_index == 0, "guide opens at first page")
	launch.page.chosen.emit("rules_back")
	check(launch.rules_index == 0, "back cannot underflow")
	var all_text := ""
	for index in 6:
		await settle()
		check(launch.page.heading.text == Rules.data.pages[index].title, "page heading comes from data")
		check(
			launch.page.body.get_content_height() <= launch.page.body.size.y + 1.0,
			"page %d readable without scrolling" % index
		)
		all_text += launch.page.body.text
		if index < 5:
			await key(KEY_ENTER)
	check("five turns" in all_text and "two cottages" in all_text, "guide explains win/loss goal")
	check(
		"Harpoon" in all_text and "1 damage" in all_text and "2 damage" in all_text, "guide explains tools and damage"
	)
	check(
		"strikes resolve, tide rises" in all_text and "elevation" in all_text, "guide explains phase order and flooding"
	)
	check("F5" in all_text and "5 per engineer HP" in all_text, "guide includes controls and exact scoring")
	launch.page.chosen.emit("rules_next")
	check(launch.rules_index == 5, "next cannot overflow")
	await key(KEY_ESCAPE)
	check(launch.rules_index == 4 and launch.screen == "rules", "Escape goes back one page")
	launch.page.chosen.emit("menu")
	check(launch.screen == "title" and launch.stage == null, "guide returns to menu without starting a game")
	launch.rules.load_pages(null)
	launch.show_rules()
	await settle()
	check(launch.page.heading.text == Journal.FALLBACK.title, "unreadable guide still presents return control")
	launch.page.chosen.emit("menu")
	launch.queue_free()
	await settle()
	print("guide tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
