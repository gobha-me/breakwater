extends SceneTree
## Headless input test. Loads the main scene and:
##   1. checks picking against the camera's own projection, for every tile
##      and every unit;
##   2. plays whole missions with synthetic mouse clicks and key presses,
##      through the same _unhandled_input path a player uses, then saves each
##      game with F5 so tools/godot_smoke.sh can replay it with bw_replay.
##
##   3. plays given logs (e.g. a solver witness) by input events only: click the
##      engineer, click the tile or press WASD to shove, Space to end the turn.
##
##   godot --headless --path game --script res://tests/input_test.gd -- \
##       --save-dir=<dir> --seeds=19,20 --play-logs=/abs/win.log \
##       --play-campaign=/abs/campaign.log

const DIRS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

var _failures := 0
var _main: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and "=" in arg:
			args[arg.substr(2, arg.find("=") - 2)] = arg.substr(arg.find("=") + 1)
	# Headless windows default to 64x64, which garbles injected mouse
	# positions; use the game's real window size.
	root.size = Vector2i(1280, 720)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)
	_main.save_dir = args.get("save-dir", "user://test-logs")
	await _frames(3)

	_check_picking()
	_failures += await preload("res://tests/blocked_feedback.gd").check(_main)
	await _check_preview()
	await _check_undo()
	await _check_strike_hover()
	await _check_enemy_phase()
	await _check_audio()
	await _check_hints()
	_main.restart(289)
	_check(_main.mission.get_seed() == 290, "a rejected seed is never played: 289 starts mission 290")
	await _key(KEY_N)
	_check(_main.mission.get_seed() == 291, "N moves to the next offered seed")
	for s in str(args.get("seeds", "20")).split(","):
		await _play_by_clicks(int(s))
	for path in str(args.get("play-logs", "")).split(",", false):
		await _play_log_by_input(path)
	if args.has("play-campaign"):
		await _play_campaign_by_input(args["play-campaign"])
	print("input: %s (%d failure(s))" % ["PASS" if _failures == 0 else "FAIL", _failures])
	quit(1 if _failures > 0 else 0)


func _check_picking() -> void:
	var camera := root.get_viewport().get_camera_3d()
	var mission: BreakwaterMission = _main.mission
	var occupied := {}
	for u in mission.get_units():
		if u["alive"]:
			occupied[Vector2i(u["x"], u["y"])] = true
	var exact := 0
	var tiles := 0
	for y in mission.get_size():
		for x in mission.get_size():
			var c := Vector2i(x, y)
			tiles += 1
			var picked: Vector2i = _main.input.pick(camera.unproject_position(_main.board.top_of(c)))
			# A tall unit standing in front may legitimately cover a tile.
			if picked == c:
				exact += 1
			elif not occupied.has(picked):
				_check(false, "tile %s picked as %s" % [c, picked])
	_check(
		exact >= tiles - occupied.size() * 2, "picking: %d of %d tiles exact, rest covered by units" % [exact, tiles]
	)
	for c in occupied:
		var body: Vector3 = _main.board.top_of(c) + Vector3(0, 0.3, 0)
		var picked: Vector2i = _main.input.pick(camera.unproject_position(body))
		# A unit standing in front, nearer the camera, may cover one behind it;
		# WASD shoves reach the covered one.
		var covered: bool = picked != c and occupied.has(picked) and picked.y > c.y
		_check(
			picked == c or covered,
			"unit at %s picked by its body%s" % [c, " (covered by %s)" % picked if covered else ""]
		)


## Hovering a shove target with an engineer selected shows the core's
## predicted outcome, and moving away clears it.
func _check_preview() -> void:
	_main.restart(20)
	await _frames(2)
	var mission: BreakwaterMission = _main.mission
	var units: Array = mission.get_units()
	var e0 := Vector2i(units[0]["x"], units[0]["y"])
	var target := Vector2i(units[2]["x"], units[2]["y"])  # Engineer 2 stands east of engineer 0 at seed 20.
	_check(target - e0 == Vector2i(1, 0), "seed 20 opens with a shove target east of engineer 0")
	await _click(e0)
	var before := mission.get_state_hash()
	await _move_mouse(target)
	var expected: Dictionary = mission.preview_shove(0, BreakwaterMission.DIR_EAST)
	_check(
		not _main.input.preview.shown.is_empty() and _main.input.preview.get_child_count() > 0,
		"hovering a shove target shows a preview"
	)
	_check(
		expected["error"].is_empty() and not expected["events"].is_empty(),
		"the bridge's preview has the shove's events"
	)
	_check(mission.get_state_hash() == before and mission.take_events().is_empty(), "previewing changes nothing")
	await _move_mouse(Vector2i(7, 7))
	_check(_main.input.preview.shown.is_empty(), "moving off the target clears the preview")
	await _key(KEY_ESCAPE)


## Z takes back a move made by clicking, restoring the exact state.
func _check_undo() -> void:
	_main.restart(20)
	await _frames(2)
	var mission: BreakwaterMission = _main.mission
	var before := mission.get_state_hash()
	var u: Dictionary = mission.get_units()[1]
	await _click(Vector2i(u["x"], u["y"]))
	var to: Vector2i = mission.reachable(1)[0]
	await _click(to)
	_check(mission.get_state_hash() != before, "a clicked move changed the state")
	await _key(KEY_Z)
	_check(mission.get_state_hash() == before, "Z restores the exact state before the move")
	await _key(KEY_Z)
	_check(mission.get_state_hash() == before, "Z with nothing to undo changes nothing")


## Hovering a crawler highlights its own strike; moving off clears it.
## Crawlers telegraph only a strike in reach, so the seed is the first offered
## one from 20 whose opening has one.
func _check_strike_hover() -> void:
	var pick := 20
	var crawler := -1
	var at := Vector2i(-1, -1)
	for _attempt in 50:
		_main.restart(pick)
		await _frames(2)
		for u in _main.mission.get_units():
			if not u["engineer"] and int(u["intent"]) >= 0:
				crawler = int(u["id"])
				at = Vector2i(u["x"], u["y"])
		if crawler >= 0:
			break
		pick = BreakwaterMission.next_offered(pick)
	_check(crawler >= 0, "seed %d opens with a telegraphing crawler" % pick)
	await _move_mouse(at)
	_check(_main.units.highlighted_strike() == crawler, "hovering a crawler highlights its strike")
	await _move_mouse(Vector2i(7, 7))
	_check(_main.units.highlighted_strike() == -1, "moving off clears the highlight")


## The enemy phase names its steps and actors, and Space skips it to the
## same synced state.
func _check_enemy_phase() -> void:
	_main.restart(20)
	await _frames(2)
	var speed := Engine.time_scale
	var marked: int = _main.units.actors_marked
	for pressed in [true, false]:
		var end := InputEventKey.new()
		end.keycode = KEY_SPACE
		end.pressed = pressed
		Input.parse_input_event(end)
		await _frames(1)
	_check(_main.playing, "ending the turn starts the enemy phase playback")
	await _frames(5)
	await _key(KEY_SPACE)  # Skip; _key waits for playback to settle.
	_check(not _main.playing and Engine.time_scale == speed, "Space skips the playback and restores its speed")
	_check(not _main.hud.last_step.is_empty(), "the enemy phase announced a step (%s)" % _main.hud.last_step)
	_check(_main.units.actors_marked > marked, "the acting crawler was marked")
	var in_sync := true
	for u in _main.mission.get_units():
		if u["alive"]:
			var root: Node3D = _main.units.root_of(int(u["id"]))
			in_sync = (
				in_sync and root != null and root.position.is_equal_approx(_main.board.top_of(Vector2i(u["x"], u["y"])))
			)
	_check(in_sync, "after skipping, every unit stands where the mission says")


## Every animated event kind has a sound, an enemy phase plays them (even
## while skipped, when they are recorded but hushed), and M and -/= work
## without writing the player's settings.
func _check_audio() -> void:
	var audio: Node = _main.audio
	var kinds := {
		"moved": BreakwaterMission.EVENT_UNIT_MOVED,
		"shoved": BreakwaterMission.EVENT_UNIT_SHOVED,
		"damaged": BreakwaterMission.EVENT_UNIT_DAMAGED,
		"died": BreakwaterMission.EVENT_UNIT_DIED,
		"drowned": BreakwaterMission.EVENT_UNIT_DROWNED,
		"building": BreakwaterMission.EVENT_BUILDING_DAMAGED,
		"turn": BreakwaterMission.EVENT_TURN_STARTED,
		"attack": BreakwaterMission.EVENT_ATTACK_RESOLVED,
		"tide": BreakwaterMission.EVENT_TIDE_ROSE,
		"spawn": BreakwaterMission.EVENT_UNIT_SPAWNED,
		"ended": BreakwaterMission.EVENT_MISSION_ENDED,
	}
	var missing: PackedStringArray = []
	for name in kinds:
		for value in [0, 1]:
			var sound: String = audio.effect_for({"kind": kinds[name], "value": value}, value == 1, "")
			if sound.is_empty() or not ResourceLoader.exists("res://assets/audio/%s.ogg" % sound):
				missing.append("%s/%d" % [name, value])
	_check(missing.is_empty(), "every animated event kind has a sound file (missing: %s)" % ", ".join(missing))
	_check(
		audio.effect_for({"kind": BreakwaterMission.EVENT_INTENT_DECLARED, "value": 0}, false, "").is_empty(),
		"declaring an intent is silent, by design"
	)
	_check(
		audio.effect_for({"kind": BreakwaterMission.EVENT_UNIT_SHOVED, "value": 0}, false, "pull") == "pull",
		"a pull sounds like a harpoon, not a shove"
	)
	var before: int = audio.played.size()
	_main.restart(20)
	await _frames(2)
	await _key(KEY_SPACE)
	await _frames(3)
	await _key(KEY_SPACE)
	var heard: PackedStringArray = audio.played.slice(before)
	_check("tide" in heard and "turn" in heard, "the enemy phase played its sounds (%s)" % ", ".join(heard))
	_check(not audio.hushed, "sound comes back after a skip")
	var volume: float = audio.volume
	var settings_before := _read_settings()
	await _key(KEY_M)
	var bus := AudioServer.get_bus_index("Master")
	_check(audio.muted and AudioServer.is_bus_mute(bus), "M mutes")
	await _key(KEY_M)
	_check(not audio.muted and not AudioServer.is_bus_mute(bus), "M again unmutes")
	await _key(KEY_MINUS)
	_check(audio.volume < volume, "- turns the volume down")
	await _key(KEY_EQUAL)
	_check(is_equal_approx(audio.volume, volume), "= turns it back up")
	_check(_read_settings() == settings_before, "a scripted run leaves the player's settings alone")


## Hints follow the first mission: each appears when relevant and retires
## once the player does what it teaches. Run without persistence.
func _check_hints() -> void:
	_main.hints.setup(true, false)
	_main.restart(20)
	await _frames(2)
	_check(_main.hints.showing == "select", "first hint: select an engineer (showing %s)" % _main.hints.showing)
	var u: Dictionary = _main.mission.get_units()[1]
	await _click(Vector2i(u["x"], u["y"]))
	_check(
		_main.hints.showing == "act", "after selecting: what green and orange mean (showing %s)" % _main.hints.showing
	)
	await _click(_main.mission.reachable(1)[0])
	_check(_main.hints.showing == "strikes", "after moving: what red arrows mean")
	await _key(KEY_H)
	_check(_main.hints.showing == "tide", "H retires a hint: next, the tide (showing %s)" % _main.hints.showing)
	await _key(KEY_SPACE)
	await _settle()
	_check(_main.hints.showing == "goal", "on turn 2: the goal")
	var shift_h := InputEventKey.new()
	shift_h.keycode = KEY_H
	shift_h.shift_pressed = true
	shift_h.pressed = true
	Input.parse_input_event(shift_h)
	await _frames(2)
	_check(_main.hints.showing.is_empty() and not _main.hints.enabled, "Shift+H turns hints off")
	_main.hints.setup(false, false)


func _move_mouse(c: Vector2i) -> void:
	var camera := root.get_viewport().get_camera_3d()
	var event := InputEventMouseMotion.new()
	event.position = camera.unproject_position(_main.board.top_of(c) + Vector3(0, 0.3, 0))
	event.global_position = event.position
	Input.parse_input_event(event)
	await _frames(2)


## A simple scripted player that only acts through input events: each turn,
## every engineer that can shove a crawler off toward the sea does so;
## otherwise it walks to its most inland reachable tile. Then Space.
func _play_by_clicks(seed: int) -> void:
	_main.restart(seed)
	await _frames(2)
	var mission: BreakwaterMission = _main.mission
	var clicks := 0
	var shoves := 0
	var guard := 0
	while mission.get_outcome() == BreakwaterMission.OUTCOME_IN_PROGRESS and guard < 200:
		guard += 1
		for u in mission.get_units():
			if not u["engineer"] or not u["alive"]:
				continue
			var id: int = u["id"]
			await _click(Vector2i(u["x"], u["y"]))
			clicks += 1
			if _main.input.selected != id:
				continue
			var crawler := _shovable_crawler(mission, id)
			if crawler.x < 0:
				var tiles: Array = mission.reachable(id)
				if not tiles.is_empty():
					tiles.sort_custom(
						func(a: Vector2i, b: Vector2i) -> bool: return a.y > b.y or (a.y == b.y and a.x < b.x)
					)
					await _click(tiles[0])
					clicks += 1
					crawler = _shovable_crawler(mission, id)
			if crawler.x >= 0 and mission.get_outcome() == BreakwaterMission.OUTCOME_IN_PROGRESS:
				# Alternate the two ways to shove: click the unit, or press W.
				if shoves % 2 == 0:
					await _click(crawler)
				else:
					await _key(KEY_W)
				clicks += 1
				shoves += 1
		if mission.get_outcome() == BreakwaterMission.OUTCOME_IN_PROGRESS:
			await _key(KEY_SPACE)
	_check(
		mission.get_outcome() != BreakwaterMission.OUTCOME_IN_PROGRESS,
		"seed %d played to an ending by input alone" % seed
	)
	var outcome: String = "won" if mission.get_outcome() == BreakwaterMission.OUTCOME_WON else "lost"
	var saved: String = _main.save_log()
	_check(not saved.is_empty(), "seed %d saved with F5's handler" % seed)
	print(
		(
			"played: seed %d, %s, %d clicks, %d shoves, hash %s, log %s"
			% [seed, outcome, clicks, shoves, mission.get_state_hash_hex(), saved]
		)
	)


## Enters every command of a log as mouse clicks and key presses, then saves
## the game. The log's commands are known legal, so any refusal is an input bug.
func _play_log_by_input(path: String) -> void:
	var parsed := BreakwaterMission.parse_log(FileAccess.get_file_as_string(path))
	_check(parsed["error"].is_empty(), "%s parses" % path)
	_main.restart(parsed["seed"])
	await _frames(2)
	var pulls := {"click": 0, "key": 0}
	var entered: int = await _enter_by_input(parsed["commands"], path, pulls)
	if entered < 0:
		return
	var mission: BreakwaterMission = _main.mission
	var outcome: String = {BreakwaterMission.OUTCOME_WON: "won", BreakwaterMission.OUTCOME_LOST: "lost"}.get(
		mission.get_outcome(), "in-progress"
	)
	_check(
		entered == parsed["commands"].size(),
		(
			"%s: all %d commands entered by input (pulls: %d by click, %d by Shift+key)"
			% [path, entered, pulls["click"], pulls["key"]]
		)
	)
	var saved: String = _main.save_log()
	print(
		(
			"played: seed %d, %s, %d commands by input, hash %s, log %s"
			% [mission.get_seed(), outcome, entered, mission.get_state_hash_hex(), saved]
		)
	)


## Starts a campaign with C and plays its first two missions from a campaign
## log by input, moving on with N, then saves it with F5 for the smoke script
## to replay. Checks the campaign's rules as the player meets them.
func _play_campaign_by_input(path: String) -> void:
	var run := BreakwaterMission.parse_campaign_log(FileAccess.get_file_as_string(path))
	_check(run["error"].is_empty(), "%s parses" % path)
	var k := int(run["campaign"])
	var seeds := BreakwaterMission.campaign_seeds(k)
	_main.restart(seeds[0])
	await _frames(2)
	await _key(KEY_C)
	_check(_main.campaign.active() and _main.campaign.number == k, "C starts campaign %d" % k)
	_check(_main.hud._campaign.visible, "the HUD shows the campaign: %s" % _main.hud._campaign.text)
	await _key(KEY_N)
	_check(_main.mission.get_seed() == seeds[0], "N does nothing until the mission is over")
	var played := 0
	for m in run["missions"].slice(0, 2):
		if played > 0:
			await _key(KEY_N)
		_check(_main.mission.get_seed() == int(m["seed"]), "campaign mission %d is seed %d" % [played + 1, m["seed"]])
		if await _enter_by_input(m["commands"], "%s mission %d" % [path, played + 1], {"click": 0, "key": 0}) < 0:
			return
		_check(
			_main.mission.get_outcome() == BreakwaterMission.OUTCOME_WON,
			"campaign mission %d won by input, score %d" % [played + 1, _main.mission.get_score()]
		)
		played += 1
	var score: int = _main.campaign.score(_main.mission)
	var saved: String = _main.save_log()
	print("played-campaign: campaign %d, %d missions by input, score %d, log %s" % [k, played, score, saved])
	await _key(KEY_C, true)
	_check(not _main.campaign.active(), "Shift+C leaves the campaign")


## Enters `commands` as clicks and keys: click the engineer, click the tile or
## press WASD to shove, hover then click or Shift+key to pull, Space to end
## the turn. Returns how many were entered, or -1 after a failed check.
func _enter_by_input(commands: Array, label: String, pulls: Dictionary) -> int:
	var mission: BreakwaterMission = _main.mission
	var keys := [KEY_W, KEY_D, KEY_S, KEY_A]
	var entered := 0
	for c in commands:
		var before := mission.get_log()
		match c["verb"]:
			"move", "shove", "pull":
				var e: Dictionary = mission.get_units()[c["engineer"]]
				var at := Vector2i(e["x"], e["y"])
				if _main.input.selected != int(c["engineer"]):
					await _click(at)
				if c["verb"] == "move":
					await _click(Vector2i(c["x"], c["y"]))
				elif c["verb"] == "shove":
					await _key(keys[int(c["dir"])])
				else:
					# A pull: preview it by hovering, then click a crawler or
					# Shift+key an engineer (a plain click would select it).
					var target: Vector2i = at + DIRS[int(c["dir"])] * 2
					_main.input.hover(target)
					_check(
						_main.input.preview.shown.begins_with("pull"), "hovering pull target %s previews it" % target
					)
					if _has_engineer(target):
						await _key(keys[int(c["dir"])], true)
						pulls["key"] += 1
					else:
						await _click(target)
						pulls["click"] += 1
			_:
				await _key(KEY_SPACE)
		if mission.get_log() == before:
			_check(false, "%s: command %d was not entered by input (%s)" % [label, entered + 1, c])
			return -1
		entered += 1
	return entered


## A crawler next to engineer `id` that a shove would push north, toward the
## sea, or (-1, -1).
func _shovable_crawler(mission: BreakwaterMission, id: int) -> Vector2i:
	var e: Dictionary = mission.get_units()[id]
	var at := Vector2i(e["x"], e["y"]) + Vector2i(0, -1)
	for u in mission.get_units():
		if u["alive"] and not u["engineer"] and Vector2i(u["x"], u["y"]) == at:
			return at
	return Vector2i(-1, -1)


## Clicks tile `c` where a player would: its centre if that picks it, else
## the first visible part of its top, as when a unit in front hides the
## centre. A tile with no clickable part fails the test.
func _click(c: Vector2i) -> void:
	var camera := root.get_viewport().get_camera_3d()
	var height := 0.3 if _has_unit(c) else 0.0
	var screen := camera.unproject_position(_main.board.top_of(c) + Vector3(0, height, 0))
	if _main.input.pick_for_click(screen) != c:
		var aimed := false
		for offset in [
			Vector3(-0.4, 0, 0), Vector3(0.4, 0, 0), Vector3(0, 0, -0.4), Vector3(-0.4, 0, -0.4), Vector3(0.4, 0, -0.4)
		]:
			var point := camera.unproject_position(_main.board.top_of(c) + offset)
			if _main.input.pick_for_click(point) == c:
				screen = point
				aimed = true
				break
		_check(aimed or _has_unit(c), "tile %s has a clickable part" % c)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = screen
		event.global_position = screen
		Input.parse_input_event(event)
		await _frames(1)
	await _settle()


func _key(keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.shift_pressed = shift
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(1)
	await _settle()


func _read_settings() -> String:
	return FileAccess.get_file_as_string("user://settings.cfg") if FileAccess.file_exists("user://settings.cfg") else ""


func _has_engineer(c: Vector2i) -> bool:
	for u in _main.mission.get_units():
		if u["alive"] and u["engineer"] and Vector2i(u["x"], u["y"]) == c:
			return true
	return false


func _has_unit(c: Vector2i) -> bool:
	for u in _main.mission.get_units():
		if u["alive"] and Vector2i(u["x"], u["y"]) == c:
			return true
	return false


func _settle() -> void:
	while _main.playing:
		await process_frame


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _check(condition: bool, label: String) -> void:
	if condition:
		print("  ok   ", label)
	else:
		print("  FAIL ", label)
		_failures += 1
