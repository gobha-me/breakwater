extends SceneTree
## Core outcomes, not menu flags, decide which epilogue is allowed.

const Launch := preload("res://ui/story/launch.gd")
const Witness := preload("res://ui/story/tests/witness.gd")
var failures := 0
var launch: Launch


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func settle() -> void:
	await process_frame
	await process_frame


func play(commands: Array) -> void:
	check(Witness.apply(launch.stage.mission, commands).is_empty(), "real witness accepted")
	await launch.stage.play_events()
	await settle()


func lose(name: String) -> void:
	launch.clear_stage()
	launch.start_mission()
	launch.page.chosen.emit("deploy")
	launch.stage.leave_campaign()
	var path := ProjectSettings.globalize_path("res://").path_join("../tests/logs/" + name).simplify_path()
	var parsed := BreakwaterMission.parse_log(FileAccess.get_file_as_string(path))
	check(parsed.error.is_empty(), "real loss fixture parses")
	launch.stage.restart(parsed.seed)
	Engine.time_scale = 100.0
	await play(parsed.commands)
	check(launch.stage.mission.get_outcome() == BreakwaterMission.OUTCOME_LOST, "fixture reaches actual loss")
	check(launch.screen == "epilogue_lose" and paused, "loss wraps bare outcome after playback")
	check(launch.page.heading.text == launch.book.ending(false).title, "loss heading comes from data")
	check(launch.book.ending(false).body in launch.page.body.text, "loss story comes from data")
	var hash_before: int = launch.stage.mission.get_state_hash()
	launch.page.chosen.emit("advance_watch")
	check(launch.stage.mission.get_state_hash() == hash_before, "loss cannot advance campaign")
	check(not launch.stage.mission.end_turn().is_empty(), "core rejects actions after loss")
	check(launch.stage.mission.get_state_hash() == hash_before, "epilogue never changes lost state")
	launch.page.chosen.emit("retry")
	check(launch.screen == "mission" and not paused, "free-play retry releases a fresh watch")
	check(launch.stage.mission.get_seed() == parsed.seed, "retry keeps the exact offered seed")
	check(launch.stage.mission.get_outcome() == BreakwaterMission.OUTCOME_IN_PROGRESS, "retry uses core restart")
	check(launch.stage.mission.get_score() == 0, "retry clears failed attempt score")


func run() -> void:
	root.size = Vector2i(1280, 720)
	launch = Launch.new()
	root.add_child(launch)
	launch.show_epilogue()
	check(launch.screen == "intro" and launch.stage == null, "no epilogue without a mission")
	launch.start_mission()
	launch.show_epilogue()
	check(launch.screen == "briefing", "no epilogue for unfinished watch")
	var campaign := Witness.campaign_zero()
	Engine.time_scale = 100.0
	for index in campaign.missions.size():
		launch.page.chosen.emit("deploy")
		await play(campaign.missions[index].commands)
		if index == 0:
			launch.show_epilogue()
			check(launch.screen == "debrief", "one victory cannot claim a campaign ending")
		if index < 4:
			launch.page.chosen.emit("advance_watch")
	check(launch.stage.campaign.over, "real fifth victory ends campaign")
	launch.page.buttons[0].pressed.emit()
	check(launch.screen == "epilogue_win" and paused, "final report opens campaign epilogue")
	check(launch.page.heading.text == launch.book.ending(true).title, "win heading comes from data")
	check(launch.book.ending(true).body in launch.page.body.text, "win prose comes from data")
	check("1210" in launch.page.body.text, "epilogue displays actual campaign score")
	var final_hash: int = launch.stage.mission.get_state_hash()
	launch.page.chosen.emit("retry")
	check(launch.stage.mission.get_state_hash() == final_hash, "win epilogue cannot retry a lost watch")
	launch.page.buttons[0].pressed.emit()
	check(launch.screen == "title" and launch.stage == null and not paused, "epilogue returns to clean menu")
	await lose("loss-town-seed19.log")
	await lose("loss-engineers-seed39.log")
	launch.clear_stage()
	launch.start_mission()
	launch.page.chosen.emit("deploy")
	Engine.time_scale = 100.0
	while launch.stage.mission.get_outcome() == BreakwaterMission.OUTCOME_IN_PROGRESS:
		launch.stage.mission.end_turn()
	await launch.stage.play_events()
	await settle()
	check(launch.screen == "epilogue_lose" and launch.stage.campaign.over, "real campaign loss opens ending")
	launch.page.chosen.emit("retry")
	check(
		launch.screen == "briefing" and not launch.stage.campaign.over,
		"campaign retry restores briefing and clears over flag"
	)
	launch.queue_free()
	await settle()
	Engine.time_scale = 1.0
	print("ending tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
