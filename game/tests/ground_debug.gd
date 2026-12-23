extends RefCounted
## Stand-in floors for the skate-park blocks, only for renders taken before skate_parks.gd exists.

static func add(parent: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.09, 0.1, 0.13)
	mat.roughness = 0.6
	for r: Rect2 in [Rect2(-48, -48, 96, 96), Rect2(-48, 72, 96, 88), Rect2(72, 72, 88, 88), Rect2(72, -160, 88, 88)]:
		var mesh := PlaneMesh.new()
		mesh.size = r.size
		mesh.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3(r.get_center().x, 0.149, r.get_center().y)
		parent.add_child(mi)
