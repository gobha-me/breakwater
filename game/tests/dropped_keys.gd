extends RefCounted
## Real event delivery, including key taps made before playback can finish.


static func check(main: Node3D) -> int:
	var failures := 0
	main.restart(20)
	await main.get_tree().process_frame
	_press(KEY_TAB)
	failures += _expect(main.input.selected == 0, "Tab reaches gameplay without a focused control")
	_press(KEY_TAB, true)
	failures += _expect(main.input.selected == 0, "key repeat does not cycle twice")
	_press(KEY_TAB)
	_press(KEY_TAB)
	_press(KEY_TAB)
	failures += _expect(main.input.selected == 0, "three quick taps each cycle exactly once")
	main.input.click(main._engineer_tile(0))
	var before: int = main.mission.get_state_hash()
	main.input.click(main.mission.reachable(0)[0])
	failures += _expect(main.playing, "a real move animation is in progress")
	_press(KEY_Z)
	await _settle(main)
	failures += _expect(main.mission.get_state_hash() == before, "a quick Z during a move restores the prior state")

	main.restart(20)
	await main.get_tree().process_frame
	main.input.click(main._engineer_tile(0))
	main.input.click(main.mission.reachable(0)[0])
	_press(KEY_TAB)
	_press(KEY_N)
	await _settle(main)
	failures += _expect(main.input.selected == 1, "queued Tab runs once after the player animation")
	failures += _expect(main.mission.get_seed() == 20, "a second queued command cannot replace the first")

	main.restart(20)
	await main.get_tree().process_frame
	main.input.click(main._engineer_tile(0))
	var victim: Dictionary = main.input._unit_at(Vector2i(0, 3))
	failures += _expect(not victim.is_empty(), "seed 20 has a crawler two tiles west of the move destination")
	main.input.click(Vector2i(2, 3))
	_press(KEY_A, false, true)
	await _settle(main)
	if not victim.is_empty():
		var after: Dictionary = main.mission.get_units()[int(victim["id"])]
		failures += _expect(after["x"] == 1 and after["y"] == 3, "a queued Shift+direction keeps its pull modifier")

	main.restart(20)
	await main.get_tree().process_frame
	main.input.end_turn()
	_press(KEY_TAB)
	_press(KEY_N)
	_press(KEY_SPACE)
	await _settle(main)
	failures += _expect(main.input.selected == -1, "enemy-phase Tab is not applied to the following turn")
	failures += _expect(
		main.mission.get_seed() == 20 and main.mission.get_turn() == 2, "enemy input cannot restart or end twice"
	)

	var field := LineEdit.new()
	main.hud.add_child(field)
	field.grab_focus()
	failures += _expect(main.get_viewport().gui_get_focus_owner() == field, "the test field really owns keyboard focus")
	_press(KEY_N)
	failures += _expect(main.mission.get_seed() == 20, "a focused text field keeps its keyboard events")
	field.release_focus()
	main.input.click(main._engineer_tile(0))
	main.input.click(main.mission.reachable(0)[0])
	_press(KEY_N)
	field.grab_focus()
	await _settle(main)
	failures += _expect(main.mission.get_seed() == 20, "gaining GUI focus cancels a pending gameplay command")
	field.release_focus()
	field.queue_free()
	_press(KEY_N)
	failures += _expect(main.mission.get_seed() == 21, "gameplay keys resume after focus is released")
	main.restart(20)
	return failures


static func _press(code: Key, echo := false, shift := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.shift_pressed = shift
		event.pressed = pressed
		event.echo = echo and pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


static func _settle(main: Node3D) -> void:
	while main.playing:
		await main.get_tree().process_frame
	await main.get_tree().process_frame


static func _expect(condition: bool, label: String) -> int:
	print("  %s dropped keys: %s" % ["ok  " if condition else "FAIL", label])
	return 0 if condition else 1
