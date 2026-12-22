extends RefCounted
## Code-built kit that tells the Razorback variants apart at speed.

const U := preload("ai_util.gd")


static func _metal(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.6
	m.roughness = 0.35
	return m


## A node that rides a skeleton bone, or sits at `fallback` on the stand-in.
static func _on_bone(actor: Node3D, vis: Node3D, bone: String, fallback: Vector3) -> Node3D:
	var sk: Variant = vis.get("skeleton")
	if sk is Skeleton3D and (sk as Skeleton3D).find_bone(bone) >= 0:
		var at := BoneAttachment3D.new()
		at.bone_name = bone
		(sk as Skeleton3D).add_child(at)
		# offsets below are given in model space (y up, -z front), whatever the bone's own axes are
		var holder := Node3D.new()
		var s := sk as Skeleton3D
		holder.basis = s.get_bone_global_rest(s.find_bone(bone)).basis.orthonormalized().inverse()
		at.add_child(holder)
		return holder
	var n := Node3D.new()
	n.position = fallback
	actor.add_child(n)
	return n


static func pipe(actor: Node3D, vis: Node3D) -> void:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.45, 0.9, -0.1))
	var rod := CylinderMesh.new()
	rod.top_radius = 0.035
	rod.bottom_radius = 0.035
	rod.height = 0.85
	rod.radial_segments = 8
	var mi := U.mesh_node(rod, _metal(Color("8a8f99")), hand, Vector3(0, -0.3, 0))
	U.mesh_node(U.sphere(0.07), U.glow(U.MAGENTA, 1.2), mi, Vector3(0, -0.42, 0))


static func pistol(actor: Node3D, vis: Node3D) -> void:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.35, 1.25, -0.4))
	U.mesh_node(U.box(Vector3(0.09, 0.32, 0.14)), _metal(Color("d9b24a")), hand, Vector3(0, -0.18, 0))
	var head := _on_bone(actor, vis, "head", Vector3(0, 1.72, 0))
	# gold cap: the shooter is readable from across the yard
	U.mesh_node(U.box(Vector3(0.3, 0.09, 0.3)), U.glow(U.GOLD, 0.8), head, Vector3(0, 0.22, 0))


static func can(actor: Node3D, vis: Node3D) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.3, 1.2, -0.3))
	var c := CylinderMesh.new()
	c.top_radius = 0.05
	c.bottom_radius = 0.05
	c.height = 0.22
	U.mesh_node(c, U.glow(U.MAGENTA, 0.9), hand, Vector3(0, -0.12, 0))
	return hand


static func hoverboard(actor: Node3D, vis: Node3D) -> Node3D:
	var board := Node3D.new()
	actor.add_child(board)
	U.mesh_node(U.box(Vector3(0.42, 0.07, 1.35)), _metal(Color("20121c")), board, Vector3(0, 0.16, 0))
	for x: float in [-0.23, 0.23]:
		U.mesh_node(U.box(Vector3(0.03, 0.05, 1.3)), U.glow(U.MAGENTA, 1.4), board, Vector3(x, 0.16, 0))
	for z: float in [-0.45, 0.45]:
		var ring := CylinderMesh.new()
		ring.top_radius = 0.17
		ring.bottom_radius = 0.1
		ring.height = 0.06
		U.mesh_node(ring, U.glow(Color(U.MAGENTA, 0.7), 2.0, true), board, Vector3(0, 0.08, z))
	var head := _on_bone(actor, vis, "head", Vector3(0, 1.72, 0))
	U.mesh_node(U.sphere(0.21, 12), _metal(Color("3a0f28")), head, Vector3(0, 0.12, 0))
	U.mesh_node(U.box(Vector3(0.3, 0.06, 0.08)), U.glow(U.MAGENTA, 1.2), head, Vector3(0, 0.12, -0.18))
	return board


static func brute(actor: Node3D, vis: Node3D) -> Node3D:
	var iron := _metal(Color("2a2230"))
	for side: String in ["upper_arm.L", "upper_arm.R"]:
		var sx := -0.36 if side.ends_with("L") else 0.36
		var sh := _on_bone(actor, vis, side, Vector3(sx, 1.5, 0))
		U.mesh_node(U.box(Vector3(0.3, 0.13, 0.3)), iron, sh, Vector3(0, 0.05, 0))
		U.mesh_node(U.box(Vector3(0.32, 0.04, 0.32)), U.glow(U.MAGENTA, 1.0), sh, Vector3(0, 0.13, 0))
	var shield := Node3D.new()
	shield.position = Vector3(0, 0.95, -0.62)
	actor.add_child(shield)
	U.mesh_node(U.box(Vector3(1.0, 1.35, 0.08)), iron, shield)
	for y: float in [-0.68, 0.68]:
		U.mesh_node(U.box(Vector3(1.06, 0.06, 0.1)), U.glow(U.MAGENTA, 1.0), shield, Vector3(0, y, 0))
	for x: float in [-0.5, 0.5]:
		U.mesh_node(U.box(Vector3(0.06, 1.35, 0.1)), U.glow(U.MAGENTA, 1.0), shield, Vector3(x, 0, 0))
	return shield


static func tint(vis: Node3D, color: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for g: Node in vis.find_children("*", "MeshInstance3D", true, false):
		(g as MeshInstance3D).material_overlay = m
