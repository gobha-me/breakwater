extends SceneTree
## Interactive CLI entry keeps its requested mission and the menu shell.

const Launch := preload("res://ui/story/launch.gd")
var failures := 0


func _initialize() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	root.size = Vector2i(1280, 720)
	var launch := Launch.new()
	root.add_child(launch)
	var campaign := OS.get_cmdline_user_args().has("--campaign=0")
	check(launch.stage != null, "interactive CLI keeps shell-owned stage")
	if campaign:
		check(
			launch.stage.campaign.number == 0 and launch.screen == "briefing",
			"CLI campaign keeps requested campaign and briefing"
		)
		launch.page.chosen.emit("deploy")
	else:
		check(
			launch.stage.mission.get_seed() == 20 and not launch.stage.campaign.active(),
			"CLI seed keeps requested free-play mission"
		)
	check(launch.screen == "mission", "CLI reaches interactive mission")
	await process_frame
	await process_frame
	for pressed in [true, false]:
		var cancel := InputEventKey.new()
		cancel.keycode = KEY_ESCAPE
		cancel.pressed = pressed
		Input.parse_input_event(cancel)
		await process_frame
		await process_frame
	check(launch.screen == "pause" and paused, "CLI mission has a working pause menu")
	if launch.page != null:
		launch.page.chosen.emit("resume")
	check(launch.screen == "mission" and not paused, "CLI pause resumes")
	launch.queue_free()
	await process_frame
	print("CLI launch tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
