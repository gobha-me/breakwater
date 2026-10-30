extends SceneTree
## Shared harness only; every unit under test is a real production scene.

var _main: Node
var _case := ""
var _out := ""
var _failures := 0
var _checks := 0


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--s3-case="):
			_case = arg.trim_prefix("--s3-case=")
		if arg.begins_with("--s3-out="):
			_out = arg.trim_prefix("--s3-out=")
	_run.call_deferred()


func _run() -> void:
	create_timer(40.0, true, false, true).timeout.connect(
		func() -> void:
			printerr("S3 INFRASTRUCTURE watchdog expired")
			quit(2)
	)
	root.size = Vector2i(1280, 720)
	_main = load(_scene_path()).instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(5)
	await _test()
	await _settle()
	print(
		"S3 %s %s checks=%d failures=%d" % ["PASS" if _failures == 0 else "ASSERTION FAILED", _case, _checks, _failures]
	)
	if is_instance_valid(current_scene):
		current_scene.queue_free()
	await _frames(3)
	quit(0 if _failures == 0 and _checks > 0 else 1)


func _scene_path() -> String:
	return "res://scenes/main.tscn"


func _test() -> void:
	_check(false, "test case must be implemented")


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
	print("S3 %s %s" % ["ok" if condition else "FAIL", message])
	return condition


func _frames(count: int) -> void:
	for i in count:
		await process_frame
		if is_instance_valid(current_scene):
			_main = current_scene


func _settle() -> void:
	# Input dispatch and a queued command can start playback on the next frame.
	# Require stable idle frames rather than observing a gap between animations.
	var idle := 0
	while idle < 3:
		await process_frame
		var game := _gameplay()
		idle = 0 if is_instance_valid(game) and bool(game.get("playing")) else idle + 1


func _gameplay(node: Node = null) -> Node:
	if node == null:
		node = current_scene
	if not is_instance_valid(node):
		return null
	if node.get("mission") is BreakwaterMission:
		return node
	for child in node.get_children():
		var found := _gameplay(child)
		if found != null:
			return found
	return null


func _key_now(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.shift_pressed = shift
		event.pressed = down
		Input.parse_input_event(event)


func _key(code: Key) -> void:
	_key_now(code)
	await _frames(2)


func _click_screen(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(1)


func _text(node: Node) -> String:
	var result := ""
	if node is Control and not node.is_visible_in_tree():
		return result
	if node is Label or node is RichTextLabel or node is BaseButton:
		result += str(node.get("text")) + "\n"
	for child in node.get_children():
		result += _text(child)
	return result


func _button(pattern: String, node: Node = null) -> BaseButton:
	if node == null:
		node = _main
	var regex := RegEx.create_from_string("(?i)\\b(" + pattern + ")\\b")
	if node is BaseButton and node.is_visible_in_tree() and regex.search(str(node.get("text"))) != null:
		return node
	for child in node.get_children():
		var found := _button(pattern, child)
		if found != null:
			return found
	return null


func _press(pattern: String) -> bool:
	var button := _button(pattern)
	if not _check(button != null, "visible button matching '%s' exists" % pattern):
		return false
	await _click_screen(button.get_global_rect().get_center())
	await _frames(3)
	return true
