extends SceneTree
## Render test: an opaque prop hides a reachable tile from the camera.
## Legal markers must remain readable through it, without changing rules.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var tiles: Array = main.mission.reachable(0)
	var target: Vector2i = tiles[0]
	for tile in tiles:
		if main.mission.get_elevation(tile.x, tile.y) >= 3:
			target = tile
			break
	var cover := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.9, 0.9)
	cover.mesh = plane
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.6, 0.0, 0.6)
	cover.material_override = material
	cover.position = main.board.top_of(target) + Vector3(0, 0.18, 0)
	main.add_child(cover)
	var tip: Vector3 = main.board.top_of(target) + Vector3(0, 0.08, 0)
	main.units.add_child(main.units._arrow(tip + Vector3(0, 0, 1), tip))
	var camera := root.get_camera_3d()
	var pixel: Vector2i = camera.unproject_position(main.board.top_of(target))
	var strike_pixel: Vector2i = camera.unproject_position(tip + Vector3(0, 0, 0.22))
	await process_frame
	await RenderingServer.frame_post_draw
	var before := root.get_texture().get_image().get_pixelv(pixel)
	var hash_before: int = main.mission.get_state_hash()
	main.input.click(main._engineer_tile(0))
	await process_frame
	await RenderingServer.frame_post_draw
	var after := root.get_texture().get_image().get_pixelv(pixel)
	var strike := root.get_texture().get_image().get_pixelv(strike_pixel)
	var passed: bool = (
		after.g > before.g + 0.15 and hash_before == main.mission.get_state_hash() and strike.r > strike.g + 0.3
	)
	print("raised marks strike priority: ", strike, " at ", strike_pixel)
	print(
		(
			"raised marks: %s tile %s pixel %s, before %s after %s"
			% ["PASS" if passed else "FAIL", target, pixel, before, after]
		)
	)
	main.queue_free()
	await process_frame
	quit(0 if passed else 1)
