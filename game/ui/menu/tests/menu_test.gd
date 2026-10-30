extends SceneTree
## Exercises the real UI, the real mission, and native keyboard/mouse/joypad events.

const Launch := preload("res://ui/story/launch.gd")
var failures := 0
var launch: Launch


func _initialize() -> void:
	create_timer(45.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func frames(count: int = 2) -> void:
	for i in count:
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


func click(button: Button) -> void:
	var position := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = position
	Input.parse_input_event(motion)
	await frames()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames()


func run() -> void:
	root.size = Vector2i(1280, 720)
	launch = Launch.new()
	root.add_child(launch)
	await frames()
	await key(KEY_ESCAPE)
	check(launch.screen == "title", "keyboard skips opening")
	check(
		launch.page.buttons.all(func(button: Button) -> bool: return button.get_meta("choice") != "resume"),
		"no unsupported continue before a campaign exists"
	)
	await key(KEY_DOWN)
	check(root.gui_get_focus_owner() == launch.page.buttons[1], "arrows move native focus")
	await key(KEY_ENTER)
	check(launch.screen == "settings", "Enter opens settings")
	var before: bool = launch.fullscreen
	await joy(JOY_BUTTON_A)
	check(launch.fullscreen != before, "controller A toggles fullscreen")
	if DisplayServer.get_name() != "headless":
		check(
			DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, "native window enters fullscreen"
		)
	await joy(JOY_BUTTON_A)
	check(launch.fullscreen == before, "fullscreen toggle is reversible")
	var music_before: float = launch.preferences.store.values.music
	launch.page.focus_choice("music")
	await key(KEY_LEFT)
	check(
		is_equal_approx(launch.preferences.store.values.music, music_before - 0.1), "left reduces focused music volume"
	)
	check(root.gui_get_focus_owner().get_meta("choice") == "music", "adjustment preserves focus")
	await joy(JOY_BUTTON_DPAD_RIGHT)
	check(is_equal_approx(launch.preferences.store.values.music, music_before), "controller right restores volume")
	await joy(JOY_BUTTON_B)
	check(launch.screen == "title", "controller B returns to menu")
	await click(launch.page.buttons[0])
	check(launch.screen == "briefing" and paused, "new game frames the first watch before play")
	await click(launch.page.buttons[0])
	check(launch.screen == "mission" and launch.stage.campaign.active(), "mouse starts a real campaign")
	var original: int = launch.stage.mission.get_state_hash()
	await joy(JOY_BUTTON_START)
	check(launch.screen == "pause" and paused, "controller Start pauses")
	check(not launch.stage.can_process(), "mission subtree stops while menus remain active")
	await key(KEY_N)
	check(launch.stage.mission.get_state_hash() == original, "paused input cannot end a turn")
	await joy(JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner() == launch.page.buttons[1], "controller D-pad navigates pause menu")
	await joy(JOY_BUTTON_A)
	check(launch.screen == "settings" and paused, "settings retains mission pause")
	await key(KEY_ESCAPE)
	check(launch.screen == "pause" and paused, "settings back restores pause menu")
	await click(launch.page.buttons[2])
	check(launch.screen == "title" and paused, "quit to menu preserves a paused campaign")
	check(launch.page.buttons[1].get_meta("choice") == "resume", "supported continue appears")
	await click(launch.page.buttons[1])
	check(launch.screen == "mission" and not paused, "continue resumes")
	check(launch.stage.mission.get_state_hash() == original, "continue preserves exact campaign state")
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check(launch.screen == "mission" and not paused, "Escape pause and resume is reversible")
	launch.show_title()
	launch.page.chosen.emit("unknown")
	check(launch.screen == "title" and paused, "unknown action leaves campaign safely paused")
	launch.page.chosen.emit("play")
	launch.page.chosen.emit("deploy")
	check(launch.screen == "mission" and not paused, "new game replaces an existing campaign")
	check(launch.stage.campaign.index == 0, "new campaign starts at first watch")
	launch.clear_stage()
	launch.show_pause()
	check(launch.stage == null and not paused, "pause without a stage is harmless")
	launch.queue_free()
	await frames()
	print("menu tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
