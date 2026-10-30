extends RefCounted
## Compare input hits with the rendered tile meshes, including narrow gaps
## next to taller neighbours. Unit hits are tested separately by input_test.


static func check(main: Node3D) -> int:
	var failures := 0
	var camera := main.get_viewport().get_camera_3d()
	var boxes: Array[AABB] = []
	for child in main.board.get_children():
		if child is MeshInstance3D and child.mesh is BoxMesh and child.material_override is ShaderMaterial:
			boxes.append(child.transform * child.mesh.get_aabb())
	var checked := 0
	for y in 8:
		for x in 8:
			for dx in [-0.49, -0.47, 0.0, 0.47, 0.49]:
				for dz in [-0.49, -0.47, 0.0, 0.47, 0.49]:
					var point: Vector3 = main.board.top_of(Vector2i(x, y)) + Vector3(dx, 0, dz)
					var screen := camera.unproject_position(point)
					var origin := camera.project_ray_origin(screen)
					var direction := camera.project_ray_normal(screen)
					var nearest := INF
					var expected := Vector2i(-1, -1)
					for box in boxes:
						var intersection: Variant = box.intersects_ray(origin, direction)
						if intersection == null:
							continue
						var distance := origin.distance_to(intersection)
						if distance < nearest:
							nearest = distance
							expected = Vector2i(roundi(box.get_center().x), roundi(box.get_center().z))
					var actual := Vector2i(-1, -1)
					for hit in main.input._hits(screen):
						if not hit["unit"]:
							actual = hit["tile"]
							break
					checked += 1
					if actual != expected:
						failures += 1
						if failures <= 5:
							print("FAIL raised surface ", point, " expected ", expected, " picked ", actual)
	print("raised picking: ", checked, " rays, ", failures, " failures")
	return failures
