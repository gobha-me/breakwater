extends Node
## Menu-owned startup wiring. Scripted runs retain their existing isolated behavior.

const Store := preload("res://ui/menu/settings_store.gd")
var store := Store.new()
var active := false
var _audio: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument in OS.get_cmdline_user_args():
		if (
			argument == "--no-hints"
			or argument.begins_with("--capture=")
			or argument.begins_with("--log=")
			or argument.begins_with("--autoplay=")
		):
			set_process(false)
			return
	store.load_settings()
	# Repair invalid audio values before the legacy audio node reads them.
	store.save()
	store.apply(false)
	active = true
	_apply_startup_display()


func _apply_startup_display() -> void:
	# The initial root-window setup can overwrite modes set during autoload ready.
	await get_tree().process_frame
	store.apply()


func bind_audio(audio: Node) -> void:
	_audio = audio
	_audio.volume = store.values.master
	_audio.muted = store.values.muted
	store.route_audio(audio)
	store.apply(false)


func set_preference(key: String, value: Variant) -> Error:
	var error := store.set_value(key, value)
	if error != OK:
		return error
	if is_instance_valid(_audio):
		_audio.volume = store.values.master
		_audio.muted = store.values.muted
	store.apply(key in ["fullscreen", "vsync"])
	return store.save()


func feedback() -> String:
	if store.save_error != OK:
		return "Could not save settings. Your changes still apply for this session."
	return "Changes apply immediately and save automatically."


func _process(_delta: float) -> void:
	var players := get_tree().get_nodes_in_group("audio")
	if players.is_empty():
		_audio = null
		return
	if not is_instance_valid(_audio) or players[0] != _audio:
		bind_audio(players[0])
	elif _audio.volume != store.values.master or _audio.muted != store.values.muted:
		# Keep the mission's existing audio shortcuts and the menu in sync.
		store.set_value("master", _audio.volume)
		store.set_value("muted", _audio.muted)
		store.apply(false)
		store.save()
