extends RefCounted
## Code-built kit: the weapon or prop in their hands and the rider's hover-board. The sculpts carry
## their own gang colours. Every prop returns its root node so it can be knocked loose.

const Plain := preload("res://look/plain.gd")
const U := preload("ai_util.gd")
const GUARD := preload("shaders/guard.gdshader")


static var _metals: Dictionary = {}
static var _guard_mesh: ArrayMesh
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
	_metals[key] = Plain.tidy(m)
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


## From the wrist to the middle of the closed right hand, as he stands at rest: what he holds goes through there.
static func _palm(vis: Node3D) -> Vector3:
	var sk: Variant = vis.get("skeleton")
	if not sk is Skeleton3D or (sk as Skeleton3D).find_bone("forearm.R") < 0:
		return Vector3.ZERO
	var s := sk as Skeleton3D
	var hand := s.get_bone_global_rest(s.find_bone("hand.R")).origin
	return (hand - s.get_bone_global_rest(s.find_bone("forearm.R")).origin).normalized() * 0.085


static func pipe(actor: Node3D, vis: Node3D, color: Color) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.45, 0.9, -0.1))
	var mi := U.mesh_node(_rod(0.028, 1.0), _metal(Color("aab0bc")), hand, Vector3(0, -0.34, 0) + _palm(vis))
	U.mesh_node(_rod(0.055, 0.24), _metal(Color("5c616e")), mi, Vector3(0, -0.4, 0))
	return mi


## Slide with a gold spine, barrel, raked dark grip, guard and sight. It points along the arm.
static func pistol(actor: Node3D, vis: Node3D, color: Color) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.35, 1.25, -0.4))
	var steel := _metal(Color("5c616e"))
	var dark := _metal(Color("1a1820"), 0.38)
	var slide := U.mesh_node(U.box(Vector3(0.05, 0.27, 0.06)), steel, hand, Vector3(0, -0.21, -0.04))
	U.mesh_node(U.box(Vector3(0.022, 0.25, 0.012)), _metal(Color("8c7436")), slide, Vector3(0, 0, -0.033))
	U.mesh_node(_rod(0.016, 0.07), dark, slide, Vector3(0, -0.16, -0.008))
	U.mesh_node(U.box(Vector3(0.044, 0.2, 0.035)), dark, slide, Vector3(0, 0.02, 0.045))
	U.mesh_node(U.box(Vector3(0.046, 0.062, 0.14)), dark, slide, Vector3(0, 0.105, 0.11)).rotation.x = 0.28
	U.mesh_node(U.box(Vector3(0.012, 0.075, 0.01)), dark, slide, Vector3(0, 0.03, 0.095))
	U.mesh_node(U.box(Vector3(0.01, 0.012, 0.014)), U.glow(color, 1.1), slide, Vector3(0, -0.12, -0.044))
	return slide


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
		q.size = Vector2(0.01, 0.07)
		q.material = Look.light("streak", {"energy": 0.5, "near_fade": 2.4})
		_wake_mesh = q
	p.process_material = _wake_mat
	p.draw_pass_1 = _wake_mesh
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	return p


static func helmet(actor: Node3D, vis: Node3D, color: Color) -> void:
	var head := _on_bone(actor, vis, "head", Vector3(0, 1.72, 0))
	U.mesh_node(U.sphere(0.165, 16), _metal(Color("1c1620")), head, Vector3(0, 0.075, 0.015))
	accent(head, color, Vector3(0.22, 0.028, 0.03), Vector3(0, 0.06, -0.15))


## --- the brute's shield: a bowed steel door with a slit, a rolled frame, ribs, gang paint and a lamp strip

const BOW := 0.15 ## how far the middle stands in front of the edges
static var _shield_mesh: ArrayMesh


## A point on the shield's face: u and v from -1 to 1, `lift` in front of the plate.
static func _on_plate(u: float, v: float, lift: float) -> Vector3:
	var narrow := 1.0 - 0.2 * smoothstep(0.78, 1.0, absf(v)) # the corners are cut off
	var out := Vector3(u * 0.55, 0, -1.0).normalized()
	return Vector3(u * 0.46 * narrow, v * 0.7, -BOW * (1.0 - u * u)) + out * lift


## A raised piece that follows the bow of the plate: face, bevel all round. `skew` leans it over.
static func _piece(st: SurfaceTool, u0: float, u1: float, v0: float, v1: float, lift: float, base: float, skew: float = 0.0, bevel: float = 0.012) -> void:
	var nu := maxi(1, ceili((u1 - u0) / 0.2))
	var nv := maxi(1, ceili((v1 - v0) / 0.25))
	var bu := bevel / 0.46
	var bv := bevel / 0.7
	var at := func(u: float, v: float, h: float) -> Vector3:
		return _on_plate(clampf(u + skew * (v - v0), -1.0, 1.0), v, h)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, uc: Vector2) -> void:
		var n := (b - a).cross(c - a).normalized()
		for q: Array in [[a, ua], [c, uc], [b, Vector2(uc.x, ua.y)], [a, ua], [d, Vector2(ua.x, uc.y)], [c, uc]]:
			st.set_normal(n)
			st.set_uv(q[1])
			st.add_vertex(q[0])
	for i in nu:
		for j in nv:
			var a := lerpf(u0 + bu, u1 - bu, float(i) / nu)
			var b := lerpf(u0 + bu, u1 - bu, float(i + 1) / nu)
			var c := lerpf(v0 + bv, v1 - bv, float(j) / nv)
			var d := lerpf(v0 + bv, v1 - bv, float(j + 1) / nv)
			quad.call(at.call(a, d, lift), at.call(b, d, lift), at.call(b, c, lift), at.call(a, c, lift), Vector2(a, -d) * 0.5 + Vector2(0.5, 0.5), Vector2(b, -c) * 0.5 + Vector2(0.5, 0.5))
	for i in nu:
		var a := float(i) / nu
		var b := float(i + 1) / nu
		var ia := lerpf(u0 + bu, u1 - bu, a)
		var ib := lerpf(u0 + bu, u1 - bu, b)
		var oa := lerpf(u0, u1, a)
		var ob := lerpf(u0, u1, b)
		quad.call(at.call(oa, v1, base), at.call(ob, v1, base), at.call(ib, v1 - bv, lift), at.call(ia, v1 - bv, lift), Vector2.ZERO, Vector2.ONE)
		quad.call(at.call(ia, v0 + bv, lift), at.call(ib, v0 + bv, lift), at.call(ob, v0, base), at.call(oa, v0, base), Vector2.ZERO, Vector2.ONE)
	for j in nv:
		var a := float(j) / nv
		var b := float(j + 1) / nv
		var ia := lerpf(v0 + bv, v1 - bv, a)
		var ib := lerpf(v0 + bv, v1 - bv, b)
		var oa := lerpf(v0, v1, a)
		var ob := lerpf(v0, v1, b)
		quad.call(at.call(u0, ob, base), at.call(u0 + bu, ib, lift), at.call(u0 + bu, ia, lift), at.call(u0, oa, base), Vector2.ZERO, Vector2.ONE)
		quad.call(at.call(u1 - bu, ib, lift), at.call(u1, ob, base), at.call(u1, oa, base), at.call(u1 - bu, ia, lift), Vector2.ZERO, Vector2.ONE)


static func _build_shield() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var layer := func(mat: Material, pieces: Array) -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for p: Array in pieces:
			_piece(st, p[0], p[1], p[2], p[3], p[4], p[5], p[6] if p.size() > 6 else 0.0, p[7] if p.size() > 7 else 0.012)
		st.generate_tangents()
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	# plate, and its back a hand's breadth behind
	layer.call(_metal(Color("55535f"), 0.5), [[-1.0, 1.0, -1.0, 1.0, 0.0, -0.045]])
	# rolled frame, a cross rib under the slit and one at the knees, bolts
	layer.call(_metal(Color("8f8b97"), 0.42), [[-1.0, 1.0, 0.92, 1.0, 0.028, -0.05], [-1.0, 1.0, -1.0, -0.9, 0.034, -0.05],
		[-1.0, -0.88, -0.93, 0.95, 0.028, -0.05], [0.88, 1.0, -0.93, 0.95, 0.028, -0.05],
		[-0.86, 0.86, 0.36, 0.42, 0.03, 0.0], [-0.86, 0.86, -0.62, -0.56, 0.03, 0.0],
		[-0.42, 0.42, 0.7, 0.745, 0.035, 0.0],
		[-0.78, -0.7, 0.8, 0.86, 0.02, 0.0], [0.7, 0.78, 0.8, 0.86, 0.02, 0.0], [-0.78, -0.7, -0.84, -0.78, 0.02, 0.0], [0.7, 0.78, -0.84, -0.78, 0.02, 0.0]])
	# gang paint: three claw marks from the right shoulder down to the left
	layer.call(_metal(Color("c42a6b"), 0.68), [[-0.72, -0.56, -0.5, 0.3, 0.004, 0.0, 0.55, 0.003], [-0.38, -0.18, -0.52, 0.32, 0.004, 0.0, 0.55, 0.003],
		[0.0, 0.14, -0.46, 0.26, 0.004, 0.0, 0.55, 0.003]])
	# the slit he looks through
	layer.call(_metal(Color("0b0c12"), 0.15), [[-0.4, 0.4, 0.55, 0.69, 0.008, 0.0]])
	return mesh


## Shield with a Grip for his left hand and the flare that runs over it when it is struck.
static func brute(actor: Node3D, color: Color) -> Node3D:
	if _shield_mesh == null:
		_shield_mesh = _build_shield()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_piece(st, -1.0, 1.0, -1.0, 1.0, 0.05, 0.03)
		_guard_mesh = st.commit()
		_guard_mat = ShaderMaterial.new()
		_guard_mat.shader = GUARD
	var shield := Node3D.new()
	shield.position = Vector3(0, 1.0, -0.7)
	actor.add_child(shield)
	var plate := MeshInstance3D.new()
	plate.mesh = _shield_mesh
	shield.add_child(plate)
	for x: float in [-0.24, 0.24]:
		accent(shield, color, Vector3(0.2, 0.018, 0.02), _on_plate(x / 0.46, 0.8, 0.012))
	# strap and bar on the inside
	U.mesh_node(_rod(0.02, 0.3), _metal(Color("8b8791")), shield, Vector3(-0.1, 0.1, 0.1))
	for y: float in [-0.04, 0.24]:
		U.mesh_node(U.box(Vector3(0.05, 0.04, 0.22)), _metal(Color("4b4a55")), shield, Vector3(-0.1, y, 0.0))
	var grip := Node3D.new()
	grip.name = "Grip"
	grip.position = Vector3(-0.1, 0.1, 0.13)
	shield.add_child(grip)
	var mi := U.mesh_node(_guard_mesh, _guard_mat, shield)
	mi.name = "Guard"
	mi.visible = false
	return shield
