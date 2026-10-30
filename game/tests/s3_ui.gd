extends "res://tests/s3_base.gd"
## Finds visible player-facing controls by caption, independent of node names.


func _scene_path() -> String:
	return ProjectSettings.get_setting("application/run/main_scene")


func _test() -> void:
	match _case:
		"intro_skip":
			await _intro()
		"main_menu":
			await _menu()
		"pause_resume":
			await _pause()
		"quit_menu":
			await _quit_control()
		"fullscreen_setting", "settings_reload", "corrupt_settings":
			await _settings()
		"settings_verify":
			_verify_settings()
		_:
			_check(false, "unknown UI test")


func _intro() -> void:
	var text := _text(_main)
	_check("breakwater" in text.to_lower(), "startup visibly identifies Breakwater")
	_check(_button("skip|continue|begin|start|play") != null, "intro/title/story has a visible way forward")
	if not await _press("skip|continue|begin|start|play"):
		return
	# Skipping must leave a playable mission or a menu offering one, not quit
	# or silently spend a turn in the background.
	_check(is_instance_valid(current_scene), "skipping keeps the application running")
	_check(_text(_main) != text, "skip/start control actually leaves the intro frame")
	var game := _gameplay()
	var mission = game.get("mission") if game != null else null
	_check(mission != null or _button("start|play|new game") != null, "skip reaches a mission or main menu")
	if mission != null:
		_check(mission.get_turn() == 1, "skip does not spend a gameplay turn")


func _dismiss_intro() -> void:
	if _button("skip|continue") != null:
		await _press("skip|continue")


func _menu() -> void:
	await _dismiss_intro()
	_check(_button("start|play|new game") != null, "main menu offers a playable game")
	_check(_button("settings|options") != null, "main menu offers settings")
	_check(_button("quit|exit") != null, "main menu offers quit")
	if await _press("start|play|new game"):
		_check(_gameplay() != null, "Start reaches a real mission")
		_check(_button("start|play|new game") == null, "Start dismisses the main menu")


func _enter_game() -> bool:
	await _dismiss_intro()
	if _button("start|play|new game") != null:
		await _press("start|play|new game")
	return _check(_gameplay() != null, "real gameplay mission is available")


func _pause() -> void:
	if not await _enter_game():
		return
	var mission = _gameplay().get("mission")
	var before: String = mission.get_state_hash_hex()
	var selection: int = _gameplay().get("input").selected
	await _key(KEY_ESCAPE)
	_check(_button("resume|continue") != null, "Escape opens a pause menu with Resume")
	_key_now(KEY_SPACE)
	_key_now(KEY_TAB)
	await _frames(8)
	_check(mission.get_state_hash_hex() == before, "paused Space and Tab do not alter gameplay")
	_check(_gameplay().get("input").selected == selection, "paused Tab does not change the selected engineer")
	if await _press("resume|continue"):
		_check(mission.get_state_hash_hex() == before, "Resume does not replay commands pressed while paused")
		_check(_gameplay().get("input").selected == selection, "Resume discards selection keys pressed while paused")
		await _key(KEY_SPACE)
		await _settle()
		_check(mission.get_state_hash_hex() != before, "Resume restores gameplay input")


func _quit_control() -> void:
	await _dismiss_intro()
	var button := _button("quit|exit")
	if not _check(button != null, "visible Quit/Exit control exists"):
		return
	if _failures > 0:
		return
	# The Python parent must observe the actual process exit. This marker is
	# deliberately not a success verdict; a disconnected button times out.
	print("S3 QUIT ARMED")
	await _click_screen(button.get_global_rect().get_center())
	await create_timer(2.0, true, false, true).timeout
	_check(false, "Quit must terminate the application")


func _settings() -> void:
	await _dismiss_intro()
	if not await _press("settings|options"):
		return
	var toggle := _button("full.?screen")
	if not _check(toggle != null, "settings expose a fullscreen toggle"):
		return
	var old_mode := DisplayServer.window_get_mode()
	var old_full := old_mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	await _click_screen(toggle.get_global_rect().get_center())
	await _frames(5)
	var mode := DisplayServer.window_get_mode()
	var full := mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	if _button("apply|save") != null:
		await _press("apply|save")
		mode = DisplayServer.window_get_mode()
		full = mode in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	_check(mode != old_mode, "fullscreen control changes the real window mode")
	_check(full != old_full, "toggle changes the real fullscreen state, including leaving fullscreen")
	var cfg := ConfigFile.new()
	_check(cfg.load("user://settings.cfg") == OK, "settings produce a readable persistent config")
	if _case == "settings_reload":
		# Parent starts another fresh process with this exact user directory.
		print("S3 SETTINGS SAVED fullscreen=%s" % full)
	elif _case == "corrupt_settings":
		_check(is_instance_valid(current_scene), "corrupt config falls back to a usable settings menu")


func _verify_settings() -> void:
	var expected := OS.get_cmdline_user_args().has("--s3-fullscreen=true")
	var full := (
		DisplayServer.window_get_mode()
		in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	)
	_check(full == expected, "fresh process restores the saved fullscreen mode")
