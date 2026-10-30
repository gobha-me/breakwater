extends SceneTree
## A separate process writes hostile legacy values; the next must repair before audio setup.

const Launch := preload("res://ui/story/launch.gd")
const Store := preload("res://ui/menu/settings_store.gd")
var failures := 0


func _initialize() -> void:
	create_timer(20.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func run() -> void:
	if OS.get_cmdline_user_args().has("--write-corrupt"):
		var cfg := ConfigFile.new()
		cfg.set_value("audio", "volume", {"bad": "type"})
		cfg.set_value("audio", "muted", "not a boolean")
		cfg.set_value("display", "fullscreen", [true])
		cfg.save(Store.PATH)
	else:
		var preferences := root.get_node("Preferences")
		check(preferences.store.values == Store.DEFAULTS, "startup repairs hostile settings to safe defaults")
		var launch := Launch.new()
		root.add_child(launch)
		launch.start_mission()
		await process_frame
		check(is_equal_approx(launch.stage.audio.volume, 0.8), "real legacy audio reads repaired numeric value")
		check(not launch.stage.audio.muted, "real legacy audio reads repaired boolean value")
		launch.queue_free()
		await process_frame
	print("preferences recovery tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)
