extends RefCounted
## Independent fixture oracle: actual rendered triangles, never the picker's boxes.

var _triangles := {}


func obscured(node: Node, camera: Camera3D, point: Vector3) -> bool:
	if node is Node3D and not node.is_visible_in_tree():
		return false
	if node is MeshInstance3D and node.mesh != null:
		if not _triangles.has(node.mesh):
			_triangles[node.mesh] = node.mesh.generate_triangle_mesh()
		var triangles: TriangleMesh = _triangles[node.mesh]
		var inverse: Transform3D = node.global_transform.affine_inverse()
		if (
			triangles != null
			and not triangles.intersect_segment(inverse * camera.global_position, inverse * point).is_empty()
		):
			return true
	for child in node.get_children():
		if obscured(child, camera, point):
			return true
	return false
