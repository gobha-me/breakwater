extends "res://tests/s3_base.gd"
## Uses real input events without the existing input test's settling/aim correction.


func _test() -> void:
	match _case:
		"raised_pick":
			await _raised_pick()
		"same_frame_keys":
			await _same_frame_keys()
		"animation_key":
			await _animation_key()
		"animation_action", "same_frame_action":
			await _animation_action()
		"enemy_phase_key":
			await _enemy_phase_key()
		"enemy_phase_action":
			await _enemy_phase_action()
		"blocked_shove":
			await _blocked_shove()
		"ring_explanation":
			await _ring_explanation()
		_:
			_check(false, "unknown gameplay test")


func _raised_pick() -> void:
	var tested := 0
	var visibility := preload("res://tests/s3_visibility.gd").new()
	for seed in [20, 19, 21]:
		_main.restart(seed)
		await _frames(3)
		for y in range(3, 7):
			for x in 8:
				var tile := Vector2i(x, y)
				if _occupied(tile) or _main.mission.get_building_hp(x, y) > 0:
					continue
				var world: Vector3 = _main.board.top_of(tile) + Vector3(0, 0.001, 0)
				var camera := root.get_camera_3d()
				if visibility.obscured(_main.units, camera, world):
					print("S3 actual mesh obscures centre of %s; not a visible ground fixture" % tile)
					continue
				var point: Vector2 = camera.unproject_position(world)
				var hovered: Vector2i = _main.input.pick(point)
				var clicked: Vector2i = _main.input.pick_for_click(point)
				_check(
					hovered == tile, "seed %d visible raised top %s hovers as itself, got %s" % [seed, tile, hovered]
				)
				_check(clicked == tile, "seed %d same point clicks %s, got %s" % [seed, tile, clicked])
				tested += 1
	_check(tested >= 60, "at least 60 unobstructed raised tile centres exercised")
	_main.restart(20)
	await _frames(3)
	_main.input.click(_at(1))
	var target: Vector2i = _main.mission.reachable(1)[0]
	var screen: Vector2 = root.get_camera_3d().unproject_position(_main.board.top_of(target))
	await _click_screen(screen)
	await _settle()
	_check(_at(1) == target, "clicking raised reachable top moves engineer to the hovered coordinate")


func _same_frame_keys() -> void:
	_main.input.click(_at(0))
	# Both complete press/release pairs arrive before the next process frame.
	_key_now(KEY_TAB)
	_key_now(KEY_TAB)
	await _frames(3)
	_check(_main.input.selected == 2, "two same-frame Tab presses cycle exactly twice")
	_key_now(KEY_Z)
	_key_now(KEY_TAB)
	await _frames(3)
	_check(_main.input.selected == 0, "distinct Z then Tab in one frame retain their ordering")


func _animation_key() -> void:
	_main.input.click(_at(0))
	var target: Vector2i = _main.mission.reachable(0)[0]
	_main.input.click(target)
	if not _check(_main.playing, "real move animation is active when key arrives"):
		return
	_key_now(KEY_TAB)
	await _settle()
	await _frames(3)
	_check(_main.input.selected == 1, "Tab received during move playback selects next engineer after playback")
	_check(_at(0) == target, "queued selection does not undo the move")


func _enemy_phase_key() -> void:
	_main.input.end_turn()
	if not _check(_main.playing, "real enemy phase is active when key arrives"):
		return
	_key_now(KEY_TAB)
	await _settle()
	await _frames(3)
	_check(_main.mission.get_turn() == 2, "one enemy phase completed")
	_check(_main.input.selected == 0, "Tab during enemy phase is applied when player control returns")
	var before: String = _main.mission.get_state_hash_hex()
	_key_now(KEY_SPACE)
	_key_now(KEY_SPACE)
	await _settle()
	_check(_main.mission.get_turn() == 3, "second Space skips playback without ending an extra turn")
	_check(_main.mission.get_state_hash_hex() != before, "Space still ends a turn after queued selection")


func _animation_action() -> void:
	var reference := BreakwaterMission.new()
	reference.generate(20)
	_check(reference.move(0, 1, 3).is_empty(), "committed log's opening move is legal")
	_check(reference.shove(0, BreakwaterMission.DIR_WEST).is_empty(), "committed log's following shove is legal")
	_main.input.click(_at(0))
	var point: Vector2 = root.get_camera_3d().unproject_position(_main.board.top_of(Vector2i(1, 3)))
	var frame := Engine.get_process_frames()
	if _case == "same_frame_action":
		for down in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = point
			event.pressed = down
			Input.parse_input_event(event)
	else:
		await _click_screen(point)
		await _frames(3)
	if _case != "same_frame_action":
		_check(_main.playing, "move animation remains active before the shove key")
	_key_now(KEY_A)
	if _case == "same_frame_action":
		_check(Engine.get_process_frames() == frame, "move and shove events are injected in the same process frame")
	await _settle()
	await _frames(4)
	await _settle()
	_check(_main.mission.get_log() == reference.get_log(), "move then shove key are recorded exactly once, in order")
	_check(
		_main.mission.get_state_hash_hex() == reference.get_state_hash_hex(),
		"queued shove reaches the independently replayed state"
	)


func _enemy_phase_action() -> void:
	var reference := BreakwaterMission.new()
	reference.generate(20)
	reference.end_turn()
	var actor := -1
	var direction := -1
	for engineer in 3:
		for dir in 4:
			if actor < 0 and reference.preview_shove(engineer, dir)["error"].is_empty():
				actor = engineer
				direction = dir
	if not _check(actor >= 0, "next player phase has a legal keyboard shove"):
		return
	_check(reference.shove(actor, direction).is_empty(), "reference applies that shove after the enemy phase")
	_main.input.end_turn()
	_check(_main.playing, "enemy animation is active before the action keys")
	for i in actor + 1:
		_key_now(KEY_TAB)
	_key_now([KEY_W, KEY_D, KEY_S, KEY_A][direction])
	await _settle()
	await _frames(4)
	await _settle()
	_check(_main.mission.get_log() == reference.get_log(), "enemy-phase selection and shove keys are retained in order")
	_check(
		_main.mission.get_state_hash_hex() == reference.get_state_hash_hex(),
		"queued enemy-phase action matches independent replay"
	)


func _blocked_shove() -> void:
	# Discover a real stationary collision through the production preview;
	# do not inject events or substitute a mission implementation.
	for seed in range(100):
		_main.restart(seed)
		await _frames(2)
		for engineer in 3:
			for dir in 4:
				var preview: Dictionary = _main.mission.preview_shove(engineer, dir)
				if not preview["error"].is_empty():
					continue
				for event in preview["events"]:
					if event["kind"] != BreakwaterMission.EVENT_UNIT_SHOVED or event["from"] != event["to"]:
						continue
					print("S3 blocked fixture seed=%d engineer=%d dir=%d" % [_main.mission.get_seed(), engineer, dir])
					await _observe_collision(engineer, dir, event)
					return
	_check(false, "a blocked shove fixture exists among offered missions")


func _observe_collision(engineer: int, dir: int, event: Dictionary) -> void:
	_main.input.click(_at(engineer))
	var victim: Node3D = _main.units.root_of(event["unit"])
	var home := victim.position
	var recoil := 0.0
	var message := ""
	var before: String = _main.mission.get_state_hash_hex()
	_main.input.shove_toward(dir)
	while _main.playing:
		message += _text(_main).to_lower()
		if is_instance_valid(victim):
			var delta := victim.position - home
			recoil = maxf(recoil, Vector2(delta.x, delta.z).length())
		await process_frame
	await _frames(2)
	message += _text(_main).to_lower()
	var explains := "block" in message or "bump" in message or "collision" in message
	_check(_main.mission.get_state_hash_hex() != before, "blocked shove was actually applied")
	_check(_at(event["unit"]) == event["from"], "blocked victim stays in its tile")
	_check(explains or recoil >= 0.025, "blocked shove gives an explanatory message or visible recoil")


func _ring_explanation() -> void:
	_main.hints.setup(true, false)
	_main.update_hints()
	var shown := _text(_main).to_lower()
	for i in 8:
		await _key(KEY_H)
		shown += _text(_main).to_lower()
	# Also enter the spent state with real commands, so a contextual ring
	# explanation that appears only after an engineer acts is exercised.
	_main.input.click(_at(0))
	_main.input.click(Vector2i(1, 3))
	await _settle()
	shown += _text(_main).to_lower()
	_main.input.shove_toward(BreakwaterMission.DIR_WEST)
	await _settle()
	shown += _text(_main).to_lower()
	_check(
		_main.mission.get_units()[0]["action"] == BreakwaterMission.ACTION_DONE,
		"real engineer enters the acted-ring state"
	)
	for i in 8:
		await _key(KEY_H)
		shown += _text(_main).to_lower()
	if _button("help|controls|how to play") != null:
		await _press("help|controls|how to play")
		shown += _text(_main).to_lower()
	# A state name elsewhere in the HUD does not explain the visual mark.
	var visual := "(ring|halo|circle)"
	var state := "(acted|spent|done|stun|exhaust|used|finished)"
	var link := RegEx.create_from_string(
		visual + "[^\\n.!?]{0,160}" + state + "|" + state + "[^\\n.!?]{0,160}" + visual
	)
	_check(link.search(shown) != null, "in-game help ties the ring/halo to acted, spent, done or stunned state")


func _at(id: int) -> Vector2i:
	var unit: Dictionary = _main.mission.get_units()[id]
	return Vector2i(unit["x"], unit["y"])


func _occupied(tile: Vector2i) -> bool:
	for unit in _main.mission.get_units():
		if unit["alive"] and Vector2i(unit["x"], unit["y"]) == tile:
			return true
	return false
