extends SceneTree
## Real campaign witnesses traverse every story boundary without changing rules or score.

const Launch := preload("res://ui/story/launch.gd")
var failures := 0
var launch: Launch


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func frames() -> void:
	await process_frame
	await process_frame


func play(commands: Array) -> bool:
	for command in commands:
		var error: String
		match command.verb:
			"move":
				error = launch.stage.mission.move(command.engineer, command.x, command.y)
			"shove":
				error = launch.stage.mission.shove(command.engineer, command.dir)
			"pull":
				error = launch.stage.mission.pull(command.engineer, command.dir)
			_:
				error = launch.stage.mission.end_turn()
		check(error.is_empty(), "real witness command accepted: " + error)
	launch.stage.play_events()
	check(launch.stage.playing, "real playback starts before story transition")
	var seed_before: int = launch.stage.mission.get_seed()
	var index_before: int = launch.stage.campaign.index
	var banked_before: int = launch.stage.campaign.banked
	var next := InputEventKey.new()
	next.keycode = KEY_N
	next.pressed = true
	Input.parse_input_event(next)
	await frames()
	check(launch.stage.mission.get_seed() == seed_before, "campaign navigation cannot interrupt playback")
	check(
		launch.stage.campaign.index == index_before and launch.stage.campaign.banked == banked_before,
		"playback navigation cannot bank or advance"
	)
	if launch.stage.campaign.index != index_before or launch.stage.campaign.banked != banked_before:
		return false
	next = next.duplicate()
	next.pressed = false
	Input.parse_input_event(next)
	launch.show_pause()
	launch.page.chosen.emit("menu")
	launch.page.chosen.emit("resume")
	check(launch.screen == "mission" and not paused, "continue resumes pending final playback before debrief")
	if launch.stage.playing:
		await launch.stage.playback_finished
	await frames()
	return true


func run() -> void:
	root.size = Vector2i(1280, 720)
	launch = Launch.new()
	root.add_child(launch)
	launch.page.chosen.emit("play")
	check(launch.screen == "briefing" and paused, "new campaign starts with a frozen briefing")
	var original: int = launch.stage.mission.get_state_hash()
	launch.page.chosen.emit("advance_watch")
	check(
		launch.stage.campaign.index == 0 and launch.stage.mission.get_state_hash() == original,
		"cannot advance unfinished watch"
	)
	launch.page.chosen.emit("menu")
	launch.page.chosen.emit("resume")
	check(launch.screen == "briefing" and paused, "continue returns to unread briefing")
	var path := (
		ProjectSettings.globalize_path("res://").path_join("../tests/logs/campaigns/campaign-0.log").simplify_path()
	)
	var campaign := BreakwaterMission.parse_campaign_log(FileAccess.get_file_as_string(path))
	check(campaign.error.is_empty() and campaign.missions.size() == 5, "real five-watch fixture parses")
	Engine.time_scale = 100.0
	for index in campaign.missions.size():
		check(launch.screen == "briefing", "watch %d opens a briefing" % index)
		check(launch.stage.campaign.index == index, "core campaign index matches briefing")
		check(launch.page.heading.text == launch.book.chapter(index).title, "heading comes from data")
		check(launch.book.objective() in launch.page.body.text, "briefing includes story-framed objective")
		launch.page.chosen.emit("deploy")
		check(launch.screen == "mission" and not paused, "deploy releases mission")
		if not await play(campaign.missions[index].commands):
			launch.queue_free()
			await frames()
			Engine.time_scale = 1.0
			quit(1)
			return
		check(launch.screen == "debrief" and paused, "won watch opens debrief after playback")
		check(launch.book.chapter(index).debrief in launch.page.body.text, "debrief text comes from data")
		var score: int = launch.stage.campaign.score(launch.stage.mission)
		launch.show_debrief()
		check(launch.stage.campaign.score(launch.stage.mission) == score, "reopening debrief cannot bank twice")
		if index < 4:
			launch.page.chosen.emit("menu")
			launch.page.chosen.emit("resume")
			check(launch.screen == "debrief", "continue returns to pending report")
			launch.page.chosen.emit("advance_watch")
			var next_seed: int = launch.stage.mission.get_seed()
			launch.page.chosen.emit("advance_watch")
			check(launch.stage.mission.get_seed() == next_seed, "double advance cannot skip a watch")
	check(
		launch.stage.campaign.score(launch.stage.mission) == 1210, "all five real witnesses retain committed score 1210"
	)
	launch.page.chosen.emit("advance_watch")
	check(launch.stage.campaign.index == 4, "last watch cannot advance past campaign")
	launch.queue_free()
	await frames()
	Engine.time_scale = 1.0
	print("campaign story tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
