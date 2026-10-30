extends SceneTree

const Launch := preload("res://ui/story/launch.gd")
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	root.size = Vector2i(1280, 720)
	var launch := Launch.new()
	root.add_child(launch)
	await process_frame
	await process_frame
	check(launch.screen == "intro", "boot opens the story")
	check(launch.page.buttons.size() == 2, "intro has advance and skip")
	check(root.gui_get_focus_owner() == launch.page.buttons[0], "opening receives keyboard focus")
	check("storm surge" in launch.page.body.text, "opening explains the flood")
	launch.page.chosen.emit("unknown")
	check(launch.screen == "intro" and launch.intro_index == 0, "unknown choices cannot advance")
	launch.page.buttons[0].pressed.emit()
	check(launch.intro_index == 1, "continue advances the actual opening")
	check("Mara" in launch.page.body.text and "engineers" in launch.page.body.text, "meet the engineers")
	launch.page.buttons[0].pressed.emit()
	check(launch.screen == "title", "last page reaches title")
	launch.page.chosen.emit("intro")
	check(launch.intro_index == 0 and launch.screen == "intro", "revisit resets intro")
	launch.page.chosen.emit("advance")
	check(launch.intro_index == 1, "skip is tested from the second page")
	var repeat := InputEventKey.new()
	repeat.keycode = KEY_ESCAPE
	repeat.pressed = true
	repeat.echo = true
	Input.parse_input_event(repeat)
	await process_frame
	check(launch.screen == "intro", "held-key repeats do not skip the opening")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	await process_frame
	cancel.pressed = false
	Input.parse_input_event(cancel)
	check(launch.screen == "title", "cancel skips intro")
	check(launch.intro_index == 0, "skip resets the story for replay")
	check(launch.stage == null, "skip never starts a mission")
	launch.page.chosen.emit("skip")
	check(launch.screen == "title" and launch.stage == null, "repeated skip remains safe")
	launch.queue_free()
	await process_frame
	print("intro tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
