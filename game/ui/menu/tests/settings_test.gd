extends SceneTree
## Adversarial tests use the real ConfigFile, filesystem, display, and audio buses.

const Store := preload("res://ui/menu/settings_store.gd")
const TEST_PATH := "user://s1-settings-test.cfg"
var failures := 0


func _initialize() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func() -> void: quit(2))
	run.call_deferred()


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func run() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	var store := Store.new()
	check(store.load_settings(TEST_PATH) == ERR_FILE_NOT_FOUND, "missing config is reported")
	check(store.values == Store.DEFAULTS, "missing config uses safe defaults")
	var file := FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("[broken\nnot a config")
	file.close()
	print("Expected corrupt-config parser diagnostic follows:")
	check(store.load_settings(TEST_PATH) != OK, "corrupt config is rejected")
	check(store.values == Store.DEFAULTS, "corrupt config resets all settings")
	var cfg := ConfigFile.new()
	cfg.set_value("display", "fullscreen", "true")
	cfg.set_value("display", "vsync", [false])
	cfg.set_value("audio", "volume", "loud")
	cfg.set_value("audio", "music", NAN)
	cfg.set_value("audio", "sfx", 20.0)
	cfg.set_value("audio", "muted", "no")
	cfg.set_value("hints", "select", true)
	cfg.save(TEST_PATH)
	check(store.load_settings(TEST_PATH) == OK, "syntactically valid config loads")
	check(not store.values.fullscreen and store.values.vsync, "wrong boolean types use defaults")
	check(is_equal_approx(store.values.master, 0.8), "text volume uses default")
	check(is_equal_approx(store.values.music, 1.0), "NaN volume uses default")
	check(is_equal_approx(store.values.sfx, 1.0), "high volume is clamped")
	check(not store.values.muted, "wrong mute type cannot silence the game")
	cfg.set_value("audio", "volume", -9.0)
	cfg.set_value("audio", "music", INF)
	cfg.save(TEST_PATH)
	store.load_settings(TEST_PATH)
	check(store.values.master == 0.0 and store.values.music == 1.0, "negative and infinite volumes sanitized")
	check(store.set_value("master", 0.35) == OK, "valid master setting accepted")
	check(store.set_value("music", 0.45) == OK and store.set_value("sfx", 0.55) == OK, "separate audio levels accepted")
	check(store.set_value("master", NAN) != OK and store.values.master == 0.35, "NaN update rejected without mutation")
	check(store.set_value("fullscreen", 1) != OK, "numeric boolean update rejected")
	check(store.set_value("unknown", true) != OK, "unknown setting rejected")
	check(store.set_value("vsync", false) == OK, "vsync accepted")
	check(store.set_value("fullscreen", true) == OK, "fullscreen accepted")
	check(store.save() == OK, "settings save to real filesystem")
	var restored := Store.new()
	check(
		restored.load_settings(TEST_PATH) == OK and restored.values == store.values, "new store restores every setting"
	)
	cfg.load(TEST_PATH)
	check(cfg.get_value("hints", "select", false), "unrelated hint settings preserved")
	check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "atomic save leaves no temporary file")
	store.apply()
	for pair in [["Master", 0.35], ["BW Music", 0.45], ["BW SFX", 0.55]]:
		var index := AudioServer.get_bus_index(pair[0])
		check(
			index >= 0 and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(index)), pair[1]),
			"audio bus " + pair[0]
		)
	store.set_value("sfx", 0.0)
	store.apply()
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("BW SFX")), "zero effects level is silent")
	var audio := Node.new()
	root.add_child(audio)
	var music := AudioStreamPlayer.new()
	music.stream = load("res://assets/audio/music.ogg")
	audio.add_child(music)
	var effect := AudioStreamPlayer.new()
	effect.stream = load("res://assets/audio/step.ogg")
	audio.add_child(effect)
	store.route_audio(audio)
	check(music.bus == "BW Music" and effect.bus == "BW SFX", "actual music and effect players routed independently")
	audio.queue_free()
	file = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string("x".repeat(Store.MAX_BYTES + 1))
	file.close()
	check(
		store.load_settings(TEST_PATH) == ERR_INVALID_DATA and store.values == Store.DEFAULTS,
		"oversized config bounded and rejected"
	)
	store.path = "user://s1-nonexistent-parent/settings.cfg"
	check(store.save() != OK, "unwritable path reports save failure")
	var directory := ProjectSettings.globalize_path("user://s1-settings-directory")
	DirAccess.make_dir_absolute(directory)
	store.path = directory
	check(store.save() != OK, "rename failure is reported")
	check(DirAccess.dir_exists_absolute(directory), "failed save preserves original destination")
	check(not FileAccess.file_exists(directory + ".tmp"), "failed rename cleans temporary file")
	DirAccess.remove_absolute(directory)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH))
	await process_frame
	print("settings tests: ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
