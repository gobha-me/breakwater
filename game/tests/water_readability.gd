extends SceneTree
## Check real rendered water pixels at the opening and two later tides.
## Run with a display and --rendering-method gl_compatibility or forward_plus.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	var failures := 0
	var log_path := ProjectSettings.globalize_path("res://").path_join("../tests/logs/win-seed20.log")
	for turn in [0, 3, 5]:
		main._load_until(log_path, turn)
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		var sea := image.get_pixel(100, 350)
		var target := Vector2i(-1, -1)
		for y in main.mission.get_size():
			for x in main.mission.get_size():
				var tile := Vector2i(x, y)
				if main.mission.is_flooded(x, y) and main.input._unit_at(tile).is_empty() and target.x < 0:
					target = tile
		var point: Vector3 = main.board.top_of(target)
		point.y = main.board._water.position.y
		var pixel: Vector2i = root.get_camera_3d().unproject_position(point)
		var flooded := image.get_pixelv(pixel)
		var passed := _blue(sea) and target.x >= 0 and _blue(flooded)
		print(
			(
				"water readability: %s turn %d sea %s flooded %s at %s"
				% ["PASS" if passed else "FAIL", turn, sea, flooded, target]
			)
		)
		if not passed:
			failures += 1
	main.queue_free()
	await process_frame
	quit(1 if failures else 0)


func _blue(color: Color) -> bool:
	return color.r < 0.8 and color.b > color.r + 0.08
