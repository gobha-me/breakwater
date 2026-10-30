extends SceneTree
## Run twice with the same isolated user data: --write, then without it.

var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	await process_frame
	await process_frame
	var preferences := root.get_node("Preferences")
	check(preferences.active, "startup preferences active for interactive launches")
	if OS.get_cmdline_user_args().has("--write"):
		for pair in [
			["master", 0.31], ["music", 0.42], ["sfx", 0.53], ["vsync", false], ["muted", false], ["fullscreen", true]
		]:
			check(preferences.set_preference(pair[0], pair[1]) == OK, "persist " + pair[0])
	else:
		check(is_equal_approx(preferences.store.values.master, 0.31), "master survives process restart")
		check(is_equal_approx(preferences.store.values.music, 0.42), "music survives process restart")
		check(is_equal_approx(preferences.store.values.sfx, 0.53), "effects survive process restart")
		check(not preferences.store.values.vsync, "vsync survives process restart")
		check(preferences.store.values.fullscreen, "fullscreen survives process restart")
		if DisplayServer.get_name() != "headless":
			check(
				DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN,
				"startup applies native fullscreen"
			)
		check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.31), "startup applies master level")
		check(
			is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("BW Music"))), 0.42),
			"startup applies music level"
		)
		var launch: Node = load("res://ui/story/launch.gd").new()
		root.add_child(launch)
		launch.start_mission()
		await process_frame
		launch.stage.audio.step_volume(1)
		await process_frame
		await process_frame
		check(
			is_equal_approx(preferences.store.values.master, launch.stage.audio.volume),
			"legacy shortcut updates menu store"
		)
		launch.stage.audio.toggle_mute()
		await process_frame
		await process_frame
		check(preferences.store.values.muted, "legacy mute updates menu store")
		launch.queue_free()
		await process_frame
	print("preferences boot tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
