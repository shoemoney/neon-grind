extends RefCounted
## Code-built kit: the weapon or prop in their hands and the rider's hover-board. The sculpts carry
## their own gang colours. Every prop returns its root node so it can be knocked loose.

const U := preload("ai_util.gd")
const GUARD := preload("shaders/guard.gdshader")


static var _metals: Dictionary = {}
static var _guard_mesh: QuadMesh
static var _guard_mat: ShaderMaterial
static var _wake_mesh: QuadMesh
static var _wake_mat: ParticleProcessMaterial


static func _metal(color: Color, rough: float = 0.38) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(), rough]
	if _metals.has(key):
		return _metals[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.7
	m.roughness = rough
	# decks and fins are open shells: seen from both sides
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_metals[key] = m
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


static var _rods: Dictionary = {}


static func _rod(radius: float, length: float, top: float = -1.0) -> CylinderMesh:
	var key := Vector3(radius, length, top)
	if _rods.has(key):
		return _rods[key]
	var c := CylinderMesh.new()
	c.top_radius = radius if top < 0.0 else top
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 10
	c.rings = 0
	_rods[key] = c
	return c


## The one emissive accent: a thin strip.
static func accent(at: Node3D, color: Color, size: Vector3, pos: Vector3) -> void:
	U.mesh_node(U.box(size), U.glow(color, 1.1), at, pos)


static func pipe(actor: Node3D, vis: Node3D, color: Color) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.45, 0.9, -0.1))
	var mi := U.mesh_node(_rod(0.035, 1.0), _metal(Color("aab0bc")), hand, Vector3(0, -0.34, 0))
	U.mesh_node(_rod(0.055, 0.24), _metal(Color("5c616e")), mi, Vector3(0, -0.4, 0))
	return mi


static func pistol(actor: Node3D, vis: Node3D, color: Color) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.35, 1.25, -0.4))
	var frame := U.mesh_node(U.box(Vector3(0.08, 0.3, 0.13)), _metal(Color("8c7436")), hand, Vector3(0, -0.18, 0))
	U.mesh_node(U.box(Vector3(0.075, 0.13, 0.08)), _metal(Color("1a1820")), frame, Vector3(0, 0.15, 0.08))
	return frame


static func can(actor: Node3D, vis: Node3D) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.3, 1.2, -0.3))
	U.mesh_node(_rod(0.045, 0.2), _metal(Color("8a2a62")), hand, Vector3(0, -0.12, 0))
	return hand


static var _deck_mesh: ArrayMesh


## Tapered deck with a pointed, kicked nose and tail, lofted from cross sections.
static func _deck() -> ArrayMesh:
	if _deck_mesh:
		return _deck_mesh
	# z, half width, lift
	var st_: Array = [[-0.92, 0.02, 0.14], [-0.78, 0.13, 0.08], [-0.55, 0.21, 0.01], [-0.15, 0.24, 0.0], [0.3, 0.23, 0.0], [0.6, 0.19, 0.02], [0.8, 0.12, 0.1]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := func(s: Array) -> Array:
		var z: float = s[0]
		var w: float = s[1]
		var y: float = s[2]
		return [Vector3(-w, y + 0.025, z), Vector3(w, y + 0.025, z), Vector3(w * 0.72, y - 0.04, z), Vector3(-w * 0.72, y - 0.04, z)]
	for i in st_.size() - 1:
		var a: Array = ring.call(st_[i])
		var b: Array = ring.call(st_[i + 1])
		for e in 4:
			var j := (e + 1) % 4
			for v: Vector3 in [a[e], b[e], b[j], a[e], b[j], a[j]]:
				st.add_vertex(v)
	for cap: Array in [[0, false], [st_.size() - 1, true]]:
		var r: Array = ring.call(st_[cap[0]])
		var order: Array = [0, 1, 2, 0, 2, 3] if not cap[1] else [0, 2, 1, 0, 3, 2]
		for k: int in order:
			st.add_vertex(r[k])
	st.generate_normals()
	_deck_mesh = st.commit()
	return _deck_mesh


## The rider's board: deck, twin thrusters, tail fins, underglow and a wake of dust and spray.
static func hoverboard(actor: Node3D, color: Color) -> Node3D:
	var board := Node3D.new()
	board.position.y = 0.2
	actor.add_child(board)
	var shell := _metal(Color("1b1622"), 0.28)
	U.mesh_node(_deck(), shell, board)
	U.mesh_node(U.box(Vector3(0.26, 0.012, 0.8)), _metal(Color("0c0a10"), 0.9), board, Vector3(0, 0.03, 0.02))
	for x: float in [-0.17, 0.17]:
		var pod := U.mesh_node(_rod(0.085, 0.34, 0.065), _metal(Color("3a3346")), board, Vector3(x, -0.06, 0.5))
		pod.rotation.x = -PI * 0.5
		var flame := U.mesh_node(_rod(0.05, 0.4, 0.004), U.glow(Color(color, 0.55), 1.6, true), board, Vector3(x, -0.06, 0.87))
		flame.rotation.x = PI * 0.5
		flame.name = "Flame%d" % int(x > 0.0)
		var fin := U.mesh_node(U.box(Vector3(0.015, 0.17, 0.22)), shell, board, Vector3(x * 1.25, 0.08, 0.66))
		fin.rotation = Vector3(-0.5, 0, -signf(x) * 0.3)
		U.mesh_node(U.box(Vector3(0.012, 0.012, 1.05)), U.glow(color, 1.1), board, Vector3(x * 1.3, -0.035, -0.05))
	U.mesh_node(U.box(Vector3(0.22, 0.008, 1.0)), U.glow(Color(color, 0.3), 1.2, true), board, Vector3(0, -0.06, -0.05))
	board.add_child(_wake())
	return board


static func _wake() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Wake"
	p.amount = 24
	p.lifetime = 0.55
	p.local_coords = false
	p.emitting = false
	p.position = Vector3(0, -0.12, 0.75)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _wake_mesh == null:
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3(0, 0.35, 1)
		pm.spread = 28.0
		pm.initial_velocity_min = 0.8
		pm.initial_velocity_max = 2.6
		pm.gravity = Vector3(0, -5, 0)
		pm.scale_min = 0.4
		pm.scale_max = 1.3
		var fade := Gradient.new()
		fade.set_color(0, Color(0.75, 0.82, 1.0, 0.5))
		fade.set_color(1, Color(0.75, 0.82, 1.0, 0.0))
		var ramp := GradientTexture1D.new()
		ramp.gradient = fade
		pm.color_ramp = ramp
		_wake_mat = pm
		var q := QuadMesh.new()
		q.size = Vector2(0.07, 0.07)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		q.material = m
		_wake_mesh = q
	p.process_material = _wake_mat
	p.draw_pass_1 = _wake_mesh
	return p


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
	if _guard_mesh == null:
		_guard_mesh = QuadMesh.new()
		_guard_mesh.size = Vector2(1.1, 1.45)
		_guard_mat = ShaderMaterial.new()
		_guard_mat.shader = GUARD
	var mi := U.mesh_node(_guard_mesh, _guard_mat, shield, Vector3(0, 0, -0.12))
	mi.name = "Guard"
	return shield
