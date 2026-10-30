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
	var launch := Launch.new()
	root.add_child(launch)
	await process_frame
	check(launch.screen == "intro", "boot opens the story")
	check(launch.page.buttons.size() == 2, "intro has advance and skip")
	launch.page.buttons[0].pressed.emit()
	check(launch.intro_index == 1, "continue advances the actual opening")
	launch.page.buttons[0].pressed.emit()
	check(launch.screen == "title", "last page reaches title")
	launch.page.chosen.emit("intro")
	check(launch.intro_index == 0 and launch.screen == "intro", "revisit resets intro")
	launch.page.chosen.emit("advance")
	check(launch.intro_index == 1, "skip is tested from the second page")
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	Input.parse_input_event(cancel)
	await process_frame
	check(launch.screen == "title", "cancel skips intro")
	check(launch.intro_index == 0, "skip resets the story for replay")
	check(launch.stage == null, "skip never starts a mission")
	launch.queue_free()
	await process_frame
	print("intro tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
