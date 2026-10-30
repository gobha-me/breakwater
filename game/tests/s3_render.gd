extends "res://tests/s3_base.gd"
## Framebuffer assertions run on the OpenGL3 compatibility path, under Xvfb.


func _test() -> void:
	if not _check(
		RenderingServer.get_current_rendering_method() == "gl_compatibility", "actual renderer is GL compatibility"
	):
		return
	_main.board.set_process(false)
	match _case:
		"raised_move_gl3":
			await _raised_marks()
		"raised_move_variants_gl3":
			for seed in [20, 19, 21]:
				for engineer in 3:
					_main.restart(seed)
					await _frames(3)
					await _raised_marks(engineer, "seed%d-engineer%d-" % [seed, engineer])
		"water_gl3":
			await _water()
		"column_seam_gl3":
			await _seam()
		_:
			_check(false, "unknown rendering test")


func _capture(name: String) -> Image:
	await _frames(4)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	_check(not image.is_empty() and image.get_size() == Vector2i(1280, 720), "nonempty 1280x720 framebuffer")
	if not _out.is_empty():
		_check(image.save_png(_out.path_join(name + ".png")) == OK, "framebuffer saved: " + name)
	return image


func _raised_marks(engineer := 1, prefix := "") -> void:
	var visibility := preload("res://tests/s3_visibility.gd").new()
	var before := await _capture(prefix + "unselected")
	var units: Array = _main.mission.get_units()
	var unit: Dictionary = units[engineer]
	_main.input.click(Vector2i(unit["x"], unit["y"]))
	var after := await _capture(prefix + "selected")
	var tiles := 0
	for tile in _main.mission.reachable(engineer):
		var elevation: int = _main.mission.get_elevation(tile.x, tile.y)
		if elevation < 3 or elevation > 6:
			continue
		var changed := 0
		var sampled := 0
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var world: Vector3 = _main.board.top_of(tile) + Vector3(dx * 0.075, 0.04, dz * 0.075)
				if visibility.obscured(_main.units, root.get_camera_3d(), world):
					continue
				if visibility.obscured(_main.board, root.get_camera_3d(), world):
					continue
				var pixel := _pixel(world)
				var a := before.get_pixelv(pixel)
				var b := after.get_pixelv(pixel)
				if b.g - a.g > 0.04 and a.r - b.r > 0.025:
					changed += 1
				sampled += 1
		if sampled < 9:
			print("S3 unit meshes obscure most of raised top %s; not a visible mark fixture" % tile)
			continue
		_check(
			changed >= sampled * 0.25,
			"raised grass %s: visible green move mark (%d/%d pixels)" % [tile, changed, sampled]
		)
		tiles += 1
	_check(tiles >= 3, "at least three legal raised grass tiles checked in rendered pixels")


func _water() -> void:
	var opening := await _capture("opening-water")
	var blue := 0
	var samples := 0
	# Open sea away from the seawall and shoreline foam; world points remain
	# meaningful if the viewport or camera implementation changes.
	var height: float = _main.board._water.position.y
	for z in [1.0, 2.0, 3.0, 4.0]:
		for x in [-1.8, -1.4, 8.4, 8.8]:
			var color := opening.get_pixelv(_pixel(Vector3(x, height, z)))
			blue += int(_blue_water(color))
			samples += 1
	_check(blue >= samples * 0.75, "open sea is visibly blue rather than white (%d/%d samples)" % [blue, samples])
	_main._load_until(ProjectSettings.globalize_path("res://../tests/logs/win-seed20.log"), 3)
	await _frames(4)
	var flooded := await _capture("turn4-flood")
	height = _main.board._water.position.y
	blue = 0
	samples = 0
	for y in range(1, 3):
		for x in range(1, 7):
			if not _main.mission.is_flooded(x, y):
				continue
			var color := flooded.get_pixelv(_pixel(Vector3(x, height + 0.01, y)))
			blue += int(_blue_water(color))
			samples += 1
	_check(samples >= 8, "late-tide fixture contains flooded interior tiles")
	_check(blue >= samples * 0.6, "flooded tile interiors retain blue water colour (%d/%d samples)" % [blue, samples])


func _seam() -> void:
	var image := await _capture("column-seam")
	var white := 0
	var controls := 0
	var samples := 0
	var uniform := 0
	var previous := Color.BLACK
	var brightness := 0.0
	# Column indices 3/4 meet at world x=3.5. A normal dark grid gap is fine;
	# a bright stripe running down this boundary is not. Other boundaries
	# provide simultaneous controls with the same lighting and terrain bands.
	for i in range(60):
		var z := 3.0 + i * 4.0 / 60.0
		var y := mini(int(z + 0.5), 7)
		var elevation: int = mini(_main.mission.get_elevation(3, y), _main.mission.get_elevation(4, y))
		var height: float = _main.board.tile_top(elevation)
		var center := image.get_pixelv(_pixel(Vector3(3.5, height, z)))
		white += int(_near_white(center))
		brightness += minf(center.r, minf(center.g, center.b))
		var difference := Vector3(center.r - previous.r, center.g - previous.g, center.b - previous.b)
		uniform += int(i > 0 and difference.length() < 0.02)
		previous = center
		for x in [2.5, 4.5]:
			controls += int(_near_white(image.get_pixelv(_pixel(Vector3(x, height, z)))))
		samples += 1
	_check(white < samples * 0.2, "column 3/4 has no long white seam (%d/%d white)" % [white, samples])
	_check(white <= controls / 2.0 + 6, "centre boundary is no brighter than peer grid boundaries")
	_check(
		uniform < samples * 0.7 or brightness / samples < 0.25,
		(
			"centre gap has no continuous flat light stripe (%d/%d stable, brightness %.3f)"
			% [uniform, samples - 1, brightness / samples]
		)
	)


func _pixel(world: Vector3) -> Vector2i:
	var point := root.get_camera_3d().unproject_position(world)
	return Vector2i(clampi(roundi(point.x), 0, 1279), clampi(roundi(point.y), 0, 719))


func _blue_water(color: Color) -> bool:
	return color.b - color.r >= 0.06 and color.r < 0.85 and color.b > 0.2


func _near_white(color: Color) -> bool:
	return minf(color.r, minf(color.g, color.b)) > 0.88
