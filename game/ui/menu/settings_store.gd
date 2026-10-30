extends RefCounted
## Validated settings; preserves unrelated sections used by hints and legacy audio.

const PATH := "user://settings.cfg"
const MAX_BYTES := 65536
const DEFAULTS := {"fullscreen": false, "vsync": true, "master": 0.8, "music": 1.0, "sfx": 1.0, "muted": false}
const KEYS := {
	"fullscreen": ["display", "fullscreen"],
	"vsync": ["display", "vsync"],
	"master": ["audio", "volume"],
	"music": ["audio", "music"],
	"sfx": ["audio", "sfx"],
	"muted": ["audio", "muted"],
}
const BUSES := {"music": "BW Music", "sfx": "BW SFX"}

var values: Dictionary = DEFAULTS.duplicate()
var path := PATH
var load_error := OK
var save_error := OK


func load_settings(from_path: String = PATH) -> Error:
	path = from_path
	values = DEFAULTS.duplicate()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		load_error = FileAccess.get_open_error()
		return load_error
	var too_large := file.get_length() > MAX_BYTES
	file.close()
	if too_large:
		load_error = ERR_INVALID_DATA
		return load_error
	var cfg := ConfigFile.new()
	load_error = cfg.load(path)
	if load_error == OK:
		for key in KEYS:
			var raw: Variant = cfg.get_value(KEYS[key][0], KEYS[key][1], DEFAULTS[key])
			if typeof(DEFAULTS[key]) == TYPE_BOOL:
				values[key] = raw if typeof(raw) == TYPE_BOOL else DEFAULTS[key]
			else:
				values[key] = _number(raw, DEFAULTS[key])
	return load_error


func set_value(key: String, value: Variant) -> Error:
	if not DEFAULTS.has(key):
		return ERR_INVALID_PARAMETER
	if typeof(DEFAULTS[key]) == TYPE_BOOL:
		if typeof(value) != TYPE_BOOL:
			return ERR_INVALID_PARAMETER
		values[key] = value
	else:
		if typeof(value) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value)):
			return ERR_INVALID_PARAMETER
		values[key] = clampf(float(value), 0.0, 1.0)
	return OK


func save() -> Error:
	var cfg := ConfigFile.new()
	# Reload before writing so a hint dismissal or M / +/- is never overwritten.
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file != null:
			var readable := file.get_length() <= MAX_BYTES
			file.close()
			if readable:
				cfg.load(path)
	for key in KEYS:
		cfg.set_value(KEYS[key][0], KEYS[key][1], values[key])
	var temporary := path + ".tmp"
	save_error = cfg.save(temporary)
	if save_error != OK:
		return save_error
	save_error = DirAccess.rename_absolute(
		ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(path)
	)
	if save_error != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))
	return save_error


func apply(display: bool = true) -> void:
	if display and DisplayServer.get_name() != "headless":
		var window := (Engine.get_main_loop() as SceneTree).root
		window.mode = Window.MODE_FULLSCREEN if values.fullscreen else Window.MODE_WINDOWED
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if values.vsync else DisplayServer.VSYNC_DISABLED
		)
	_apply_bus("Master", values.master, values.muted)
	for key in BUSES:
		if AudioServer.get_bus_index(BUSES[key]) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, BUSES[key])
			AudioServer.set_bus_send(index, "Master")
		_apply_bus(BUSES[key], values[key], false)


func route_audio(audio: Node) -> void:
	for child in audio.get_children():
		if child is AudioStreamPlayer and child.stream != null:
			child.bus = BUSES.music if child.stream.resource_path.get_file() == "music.ogg" else BUSES.sfx


static func _number(raw: Variant, fallback: float) -> float:
	if typeof(raw) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(raw)):
		return fallback
	return clampf(float(raw), 0.0, 1.0)


static func _apply_bus(name: String, volume: float, muted: bool) -> void:
	var index := AudioServer.get_bus_index(name)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(index, muted or volume <= 0.0)
