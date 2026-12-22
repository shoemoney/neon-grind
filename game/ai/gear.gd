extends RefCounted
## Code-built kit that tells the Razorback roles apart: the weapon or prop in their hands, plus one
## small magenta accent. The character models keep their authored textures.

const U := preload("ai_util.gd")


static func _metal(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.7
	m.roughness = 0.38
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


static func _rod(radius: float, length: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 8
	return c


## The one emissive accent: a thin strip.
static func accent(at: Node3D, color: Color, size: Vector3, pos: Vector3) -> void:
	U.mesh_node(U.box(size), U.glow(color, 1.1), at, pos)


static func pipe(actor: Node3D, vis: Node3D, color: Color) -> void:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.45, 0.9, -0.1))
	var mi := U.mesh_node(_rod(0.04, 1.05), _metal(Color("aab0bc")), hand, Vector3(0, -0.36, 0))
	U.mesh_node(_rod(0.06, 0.26), _metal(Color("5c616e")), mi, Vector3(0, -0.42, 0))
	# hem stripe
	accent(_on_bone(actor, vis, "hips", Vector3(0, 0.95, 0)), color, Vector3(0.24, 0.025, 0.02), Vector3(0, 0.04, -0.15))


static func pistol(actor: Node3D, vis: Node3D, color: Color) -> void:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.35, 1.25, -0.4))
	U.mesh_node(U.box(Vector3(0.1, 0.36, 0.16)), _metal(Color("8c7436")), hand, Vector3(0, -0.2, 0))
	U.mesh_node(U.box(Vector3(0.09, 0.14, 0.09)), _metal(Color("1a1820")), hand, Vector3(0, -0.04, 0.1))
	# shoulder pip
	accent(_on_bone(actor, vis, "upper_arm.L", Vector3(-0.26, 1.5, 0)), color, Vector3(0.1, 0.035, 0.1), Vector3(-0.02, 0.07, 0))


static func can(actor: Node3D, vis: Node3D) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.3, 1.2, -0.3))
	U.mesh_node(_rod(0.045, 0.2), _metal(Color("8a2a62")), hand, Vector3(0, -0.12, 0))
	return hand


static func hoverboard(actor: Node3D, color: Color) -> Node3D:
	var board := Node3D.new()
	actor.add_child(board)
	U.mesh_node(U.box(Vector3(0.46, 0.07, 1.5)), _metal(Color("17121c")), board, Vector3(0, 0.16, 0))
	for x: float in [-0.235, 0.235]:
		U.mesh_node(U.box(Vector3(0.015, 0.02, 1.44)), U.glow(color, 1.1), board, Vector3(x, 0.165, 0))
	for z: float in [-0.45, 0.45]:
		U.mesh_node(_rod(0.14, 0.05), _metal(Color("2c2533")), board, Vector3(0, 0.1, z))
	return board


static func helmet(actor: Node3D, vis: Node3D, color: Color) -> void:
	var head := _on_bone(actor, vis, "head", Vector3(0, 1.72, 0))
	U.mesh_node(U.sphere(0.165, 16), _metal(Color("1c1620")), head, Vector3(0, 0.075, 0.015))
	accent(head, color, Vector3(0.22, 0.028, 0.03), Vector3(0, 0.06, -0.15))


static func brute(actor: Node3D, color: Color) -> Node3D:
	var iron := _metal(Color("2a2630"))
	var shield := Node3D.new()
	shield.position = Vector3(0, 1.0, -0.7)
	actor.add_child(shield)
	U.mesh_node(U.box(Vector3(0.95, 1.3, 0.07)), iron, shield)
	for x: float in [-0.3, 0.3]:
		U.mesh_node(U.box(Vector3(0.09, 1.3, 0.09)), _metal(Color("454050")), shield, Vector3(x, 0, 0))
	accent(shield, color, Vector3(0.9, 0.025, 0.08), Vector3(0, 0.58, 0))
	return shield
