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

static var _warmed := false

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


## What a brawler and a rider hit with, each its own cut-out: a freight hook, and a lance with a crescent blade. The
## grip, the length and the part that hits (0.66 m from the hand) are those of the plain pipe.
static func pipe(actor: Node3D, vis: Node3D, color: Color) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.45, 0.9, -0.1))
	var rider := str(vis.get("kind")) == "rider"
	var mi := U.mesh_node(_weapon_mesh("lance" if rider else "hook", color), null, hand, Vector3(0, -0.34, 0) + _palm(vis))
	kit(vis)
	return mi


static var _arms: Dictionary = {}


## Meshes about the middle of what is held: +y runs back past the hand, -y to the end that hits.
static func _weapon_mesh(which: String, color: Color) -> ArrayMesh:
	var key := which + color.to_html()
	if _arms.has(key):
		return _arms[key]
	var m := Outfit.Maker.new()
	var steel := Color("8d929e")
	var dark := Color("2a2730")
	var line := func(mat: int, c: Color, points: Array, r: float, end: float = -1.0) -> void:
		m.tube(mat, c, PackedVector3Array(points), r, end, 8)
	match which:
		"hook": # a butcher's freight hook: nothing else on the street is a J
			line.call(1, steel, [Vector3(0, 0.45, 0), Vector3(0, -0.42, 0)], 0.028)
			line.call(0, dark, [Vector3(0, 0.46, 0), Vector3(0, 0.22, 0)], 0.043)
			var bend: Array = []
			for i in 11:
				var u := PI * 1.15 * i / 10.0
				bend.append(Vector3(0, -0.42 - sin(u) * 0.15, -0.15 + cos(u) * 0.15))
			line.call(1, Color("b4b8c2"), bend, 0.038, 0.006)
		"lance":
			line.call(1, dark, [Vector3(0, 0.55, 0), Vector3(0, -0.5, 0)], 0.024)
			var rows: Array = [PackedVector3Array(), PackedVector3Array()]
			var edge := PackedVector3Array()
			for i in 13:
				var u := lerpf(-1.25, 1.25, i / 12.0)
				var out := Vector3(0, -0.34 - cos(u) * 0.3, sin(u) * 0.24)
				rows[0].append(out)
				rows[1].append(Vector3(0, -0.34 - cos(u) * 0.14, sin(u) * 0.14))
				edge.append(out)
			m.loft(1, steel, rows)
			m.tube(2, color.darkened(0.15), edge, 0.014)
			line.call(1, dark, [Vector3(0, 0.55, 0), Vector3(0, 0.95, 0)], 0.02)
			m.loft(0, PINK.darkened(0.2), [PackedVector3Array([Vector3(0, 0.95, 0), Vector3(0, 0.62, 0)]), PackedVector3Array([Vector3(0, 0.8, 0.36), Vector3(0, 0.76, 0.36)])]) # the crew's pennant
		"rivet": # the sniper's long rivet gun: barrel as long as her leg, drum under it, stock behind
			line.call(1, dark, [Vector3(0, 0.02, 0), Vector3(0, -0.62, 0)], 0.022)
			line.call(1, steel, [Vector3(0, -0.56, 0), Vector3(0, -0.66, 0)], 0.038)
			m.pillow(1, Color("4c505c"), Vector3(0, -0.04, -0.01), Vector3(0.06, 0.26, 0.085))
			line.call(1, dark, [Vector3(-0.045, -0.1, 0.055), Vector3(0.045, -0.1, 0.055)], 0.062)
			m.pillow(0, Color("3c261a"), Vector3(0, 0.2, 0.07), Vector3(0.045, 0.24, 0.1), Basis(Vector3.RIGHT, 0.45))
			line.call(1, dark, [Vector3(0, 0.02, -0.075), Vector3(0, -0.2, -0.075)], 0.022)
			m.tube(2, color, PackedVector3Array([Vector3(0, -0.2, -0.075), Vector3(0, -0.215, -0.075)]), 0.019)
	_arms[key] = m.done()
	return _arms[key]


## A long rivet gun. It points along the arm.
static func pistol(actor: Node3D, vis: Node3D, color: Color) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.35, 1.25, -0.4))
	var gun := U.mesh_node(_weapon_mesh("rivet", color), null, hand, Vector3(0, -0.21, -0.04))
	kit(vis)
	return gun


static func can(actor: Node3D, vis: Node3D) -> Node3D:
	var hand := _on_bone(actor, vis, "hand.R", Vector3(0.3, 1.2, -0.3))
	U.mesh_node(_rod(0.045, 0.2), _metal(Color("8a2a62")), hand, Vector3(0, -0.12, 0))
	return hand


## The rider's board: deck, twin thrusters, tail fins, underglow and a wake of dust and spray.
static func hoverboard(actor: Node3D, color: Color) -> Node3D:
	var board := Node3D.new()
	board.position.y = 0.2
	actor.add_child(board)
	U.mesh_node(_board(), null, board)
	for x: float in [-0.17, 0.17]:
		var flame := U.mesh_node(_rod(0.05, 0.4, 0.004), U.glow(Color(color, 0.55), 1.6, true), board, Vector3(x, -0.065, 0.9))
		flame.rotation.x = PI * 0.5
		flame.name = "Flame%d" % int(x > 0.0)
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


## --- the gang's iron, modelled and painted by tools/rig_cast.py (gang_gear): the shield, plates, straps, pads and board

const IRON := "res://assets/models/gang_gear.glb"
const IRON_SHADER := preload("res://assets/tex/gang/gang_gear.gdshader")
static var _parts: Dictionary = {} ## name -> surface arrays, in the man's model space
static var _irons: Dictionary = {} ## sheet -> the one material that wears it
static var _board_mesh: ArrayMesh


static func _part(title: String) -> Array:
	if _parts.is_empty():
		var scene := (load(IRON) as PackedScene).instantiate()
		for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_parts[String(mi.name)] = mi.mesh.surface_get_arrays(0)
		scene.free()
	return _parts[title]


static func _iron(sheet: String) -> ShaderMaterial:
	if not _irons.has(sheet):
		var m := ShaderMaterial.new()
		m.resource_name = "gang_" + sheet
		m.shader = IRON_SHADER
		for map: String in ["albedo", "normal", "orm"]:
			m.set_shader_parameter(map + "_tex", load("res://assets/tex/gang/%s_%s.png" % [sheet, map]))
		_irons[sheet] = m
	return _irons[sheet]


static func _surface(mesh: ArrayMesh, arrays: Array, sheet: String) -> void:
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, _iron(sheet))


static func _board() -> ArrayMesh:
	if _board_mesh == null:
		_board_mesh = ArrayMesh.new()
		_surface(_board_mesh, _part("board"), "trim")
	return _board_mesh


## --- the brute's shield: a torched-off slab of car door, bowed and dented, the gang's boar on it and two tusks at its brow

const BOW := 0.15 ## how far the middle stands in front of the edges
static var _shield_mesh: ArrayMesh
static var _riot: ArrayMesh
static var _glass: StandardMaterial3D
static var _riot_pane: ArrayMesh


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


## Shield with a Grip for his left hand and the flare that runs over it when it is struck.
static func brute(actor: Node3D, color: Color) -> Node3D:
	if _shield_mesh == null:
		_shield_mesh = ArrayMesh.new()
		_surface(_shield_mesh, _part("shield_face"), "shield")
		_surface(_shield_mesh, _part("shield_iron"), "trim")
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_piece(st, -1.0, 1.0, -0.95, 0.66, 0.05, 0.03)
		_guard_mesh = st.commit()
		_guard_mat = ShaderMaterial.new()
		_guard_mat.shader = GUARD
	var shield := Node3D.new()
	shield.position = Vector3(0, 1.0, -0.7)
	actor.add_child(shield)
	var plate := MeshInstance3D.new()
	plate.mesh = _shield_mesh
	shield.add_child(plate)
	var v: Variant = actor.get("vis")
	if v is Node3D:
		kit(v)
		_on_bone(actor, v, "hand.L", Vector3.ZERO) # something is in that hand: the fingers close round the grip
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


## Whoever carries the shield is the heavy one: he trades the bought guard's body for the old blue armour. Done here because the
## shield is what says so, and it is handed out after he has his body.
static func _heavy(actor: Node3D) -> void:
	var was := actor.get("vis") as Humanoid
	People.heavy = true
	var now := Humanoid.create("enforcer")
	People.heavy = false
	now.transform = was.transform
	actor.add_child(now)
	actor.set("vis", now)
	actor.remove_child(was)
	was.queue_free()
	if actor.has_method("_outline"):
		actor.call("_outline")


## The police shield of Nova Security: from the knees to the chin, gently curved, its upper third a clear tinted pane that
## his shoulders show through, the force's name across it, the paint gone at the edges.
static func riot(actor: Node3D, man: int = -1, holder: Node3D = null) -> Node3D:
	if holder == null and actor.get("vis") is Humanoid and People.is_fighter((actor.get("vis") as Humanoid).model_kind):
		_heavy(actor)
	if _riot == null:
		_build_riot()
	var shield := Node3D.new()
	var who: Variant = actor.get("vis")
	var k := posmod(man if man >= 0 else ((who as Humanoid)._seed if who is Humanoid else 1), 6)
	shield.scale = Vector3([0.94, 1.0, 1.06][k % 3], [1.0, 0.97][k / 3], 1.0) # not one mould for the whole squad
	shield.position = Vector3(-0.24, 1.08, -0.43)
	actor.add_child(shield)
	U.mesh_node(_riot, null, shield)
	# it rides on his left side, and his left hand is on it
	var grip := Node3D.new()
	grip.name = "Grip"
	grip.position = Vector3(0.04, 0.02, 0.11)
	shield.add_child(grip)
	var vis: Variant = holder if holder else who
	if vis is Humanoid:
		var arm: SkeletonModifier3D = (load("res://ai/recoil.gd") as GDScript).call("on", vis)
		if arm:
			arm.set("hold", grip)
			arm.active = true
	# a part of its own: what is seen through fades by itself (look/characters.gd)
	U.mesh_node(_riot_pane, null, shield).name = "Pane"
	return shield


static func _bow(x: float, y: float, lift: float) -> Vector3:
	return Vector3(x, y, -0.1 * (1.0 - x * x / 0.112) - lift)


static func _build_riot() -> void:
	var m := Outfit.Maker.new()
	var slab := func(into: Outfit.Maker, c: Color, x0: float, x1: float, y0: float, y1: float, lift: float) -> void:
		var rows: Array = [PackedVector3Array(), PackedVector3Array()]
		for i in 11:
			var x := lerpf(x0, x1, i / 10.0)
			rows[0].append(_bow(x, y0, lift))
			rows[1].append(_bow(x, y1, lift))
		into.loft(1, c, rows)
	var rail := func(c: Color, a: Vector2, b: Vector2, r: float) -> void:
		var path := PackedVector3Array()
		for i in 11:
			var p := a.lerp(b, i / 10.0)
			path.append(_bow(p.x, p.y, 0.006))
		m.tube(1, c, path, r, -1.0, 8)
	var blue := Color("24345c")
	var steel := Color("8b95ac")
	slab.call(m, blue, -0.335, 0.335, -0.6, 0.2, 0.0)
	for y: float in [-0.6, 0.2, 0.6]:
		rail.call(steel, Vector2(-0.335, y), Vector2(0.335, y), 0.02)
	for x: float in [-0.335, 0.335]:
		rail.call(steel, Vector2(x, -0.6), Vector2(x, 0.6), 0.02)
	slab.call(m, U.AMBER.darkened(0.1), -0.31, 0.31, 0.135, 0.17, 0.005)
	var dice := RandomNumberGenerator.new() # the same wear every time
	dice.seed = 5
	var flake := func(c: Color, at: Vector2, way: Vector2, wide: float) -> void:
		var side := way.orthogonal().normalized() * wide
		var to := (at + way).clamp(Vector2(-0.33, -0.595), Vector2(0.33, 0.19))
		m.loft(1, c, [PackedVector3Array([_bow(at.x, at.y, 0.004), _bow(to.x, to.y, 0.004)]),
			PackedVector3Array([_bow(at.x + side.x, at.y + side.y, 0.004), _bow(to.x + side.x * 0.3, to.y + side.y * 0.3, 0.004)])])
	for n in 30: # scratches
		flake.call(blue.lerp(Color("c4ccdd"), dice.randf_range(0.25, 0.7)), Vector2(dice.randf_range(-0.3, 0.3), dice.randf_range(-0.56, 0.1)),
			Vector2.from_angle(dice.randf_range(0.5, 1.3)) * dice.randf_range(0.02, 0.08), dice.randf_range(0.002, 0.004))
	for n in 70: # paint worn off along the edges, to the primer and the steel
		var along := dice.randf()
		var low := n % 3 == 0
		var at := Vector2(lerpf(-0.31, 0.31, along), -0.595 + dice.randf() * 0.03) if low else Vector2((0.318 - dice.randf() * 0.03) * (1.0 if n % 2 else -1.0), lerpf(-0.58, 0.16, along))
		flake.call(Color("6a6660").lerp(Color("b9bcc4"), dice.randf()), at, (Vector2.RIGHT if low else Vector2.UP) * dice.randf_range(0.012, 0.06), dice.randf_range(0.006, 0.02))
	for x: float in [-0.29, 0.29]: # bolts
		for y: float in [-0.54, 0.08]:
			m.pillow(1, steel, _bow(x, y, 0.006), Vector3(0.03, 0.03, 0.018))
	# the handle he has it by, standing off the back on two struts
	var dark := Color("15161d")
	m.tube(1, dark, PackedVector3Array([Vector3(0.04, -0.08, 0.11), Vector3(0.04, 0.12, 0.11)]), 0.02, -1.0, 8)
	for y: float in [-0.08, 0.12]:
		m.tube(1, dark, PackedVector3Array([_bow(0.04, y, -0.004), Vector3(0.04, y, 0.11)]), 0.016, -1.0, 6)
	_riot = m.done()
	# the name, bent round with the plate
	var letters := PackedVector3Array()
	var normals := PackedVector3Array()
	for line: Array in [["NOVA", 0.23, -0.12], ["SECURITY", 0.096, -0.29]]:
		var text := TextMesh.new()
		text.text = line[0]
		text.font = load("res://assets/fonts/BlackOpsOne-Regular.ttf")
		text.font_size = 64
		text.pixel_size = float(line[1]) / 64.0
		text.depth = 0.0
		text.curve_step = 2.0
		var arrays := text.get_mesh_arrays()
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in arrays[Mesh.ARRAY_INDEX] as PackedInt32Array:
			letters.append(_bow(-points[i].x, points[i].y + float(line[2]), 0.012))
			normals.append(Vector3.FORWARD)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = letters
	arrays[Mesh.ARRAY_NORMAL] = normals
	_riot.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color("c9cfda")
	white.roughness = 0.6
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	_riot.surface_set_material(_riot.get_surface_count() - 1, Plain.tidy(white))
	var p := Outfit.Maker.new()
	slab.call(p, Color.WHITE, -0.325, 0.325, 0.21, 0.59, 0.0)
	_riot_pane = p.done()
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.5, 0.72, 1.0, 0.16)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_riot_pane.surface_set_material(0, Plain.tidy(glass))


## --- what tells the roles apart: one skinned piece of clothing to a man, built in the space of his skeleton

const ROLE := {"brawler": "fists", "thug": "fists", "gunner": "guns", "rider": "wheels", "brute": "walls", "enforcer": "riot"}
const BONES: PackedStringArray = ["head", "chest", "spine", "hips", "thigh.L", "thigh.R", "shin.L", "shin.R", "upper_arm.L", "upper_arm.R", "forearm.L", "forearm.R", "hand.L", "hand.R"]
enum { HEAD, CHEST, SPINE, HIPS, THIGH_L, THIGH_R, SHIN_L, SHIN_R, UPPER_L, UPPER_R, FORE_L, FORE_R, HAND_L, HAND_R }
const CLOTH := 0
const STEEL := 1
const LAMP := 2
const BONE := Color("d9cfb4")
const PINK := Color("ff2e88")
static var _kits: Dictionary = {}
static var _kit_skins: Dictionary = {}
static var _kit_paint: Array[StandardMaterial3D] = []


## Outfit's shape maker with the weights said by hand: all of a piece on one bone (`on`), or cloth that hangs from the
## waist (`hips` set): each side of it goes with its own leg, thigh first and below the knee half with the shin.
class Cut extends Outfit.Maker:
	var on := HEAD
	var hips := 0.0 ## height of the hip joints; 0: not hanging cloth
	var knee := 0.0
	var chest := 9.0
	var visor: ArrayMesh ## a part that is seen through, made with the rest
	var follow := 1.0 ## share of the thigh's swing the cloth takes; less trails behind a running man
	var shins := 0.55 ## and of the shin's, below the knee

	func grip(p: Vector3) -> PackedFloat32Array:
		var w := PackedFloat32Array()
		w.resize(BONES.size())
		if hips <= 0.0:
			w[on] = 1.0
			return w
		var leg := smoothstep(hips + 0.08, hips - 0.12, p.y) * follow
		var up := smoothstep(chest - 0.1, chest + 0.05, p.y)
		var spine := smoothstep(hips + 0.05, hips + 0.3, p.y) * (1.0 - up)
		w[CHEST] = up
		w[SPINE] = spine
		w[HIPS] = maxf(0.0, 1.0 - up - spine - leg)
		# down the middle the two halves part: no web between the legs of a running man
		var right := clampf(0.5 + p.x / lerpf(0.2, 0.02, leg), 0.0, 1.0)
		var shin := shins * smoothstep(knee + 0.1, knee - 0.1, p.y)
		w[THIGH_L] = leg * (1.0 - shin) * (1.0 - right)
		w[THIGH_R] = leg * (1.0 - shin) * right
		w[SHIN_L] = leg * shin * (1.0 - right)
		w[SHIN_R] = leg * shin * right
		return w

	func hang(at: Callable) -> void:
		hips = (at.call("thigh.L") as Vector3).y
		knee = (at.call("shin.L") as Vector3).y
		chest = (at.call("chest") as Vector3).y


## Crew things the iron takes the place of: pipe stacks, scrap on one arm, glow sticks.
const NOT_WORN := {"walls": ["Worn_stacks", "Worn_spikes"], "wheels": ["Worn_batons"]}
static var _nothing: ArrayMesh


## One surface of no size, of the gang's iron: nothing to see, and it still goes dot by dot with its man.
static func _blank() -> ArrayMesh:
	if _nothing == null:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP]) # the iron's shader asks for both
		arrays[Mesh.ARRAY_TANGENT] = PackedFloat32Array([1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1])
		arrays[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
		arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
		_nothing = ArrayMesh.new()
		_surface(_nothing, arrays, "trim")
	return _nothing


## The node stays, with nothing in it: whoever shows it again by distance shows nothing.
static func _unwear(h: Variant) -> void:
	if not is_instance_valid(h):
		return
	for mi: MeshInstance3D in (h as Humanoid).skeleton.find_children("Worn_*", "MeshInstance3D", true, false):
		if String(mi.name) in NOT_WORN.get(ROLE.get((h as Humanoid).kind, ""), []):
			mi.mesh = _blank()


## Dress a gang member or a policeman for his role, once. Anybody else is left alone.
static func kit(h: Node3D) -> void:
	if not h is Humanoid or h.has_meta("kit"):
		return
	var man := h as Humanoid
	var role: String = ROLE.get(man.kind, "")
	var sk := man.skeleton
	if role == "" or sk == null:
		return
	var body := man.model_kind
	var made: Dictionary = man.outfit.get("crew", {})
	var head: String = made.get("head", body)
	if Outfit.fit(body).is_empty() or Outfit.fit(head).is_empty():
		return
	for bone in BONES:
		if sk.find_bone(bone) < 0:
			return
	h.set_meta("kit", true)
	if NOT_WORN.has(role):
		_unwear.call_deferred(h) # they are put on after this (Humanoid._wear)
	var i: int = man.outfit.get("top", man._seed) if not made.is_empty() else man._seed
	var hooded := (made.get("wears", []) as Array).has("hood")
	var key := "%s/%s/%s/%d/%s" % [role, body, head, posmod(i, 6), hooded]
	if not _kits.has(key):
		_kits[key] = _cut(role, sk, man._mesh, body, head, posmod(i, 3), posmod(i / 3, 2), hooded)
	if not _kit_skins.has(body):
		var skin := Skin.new()
		for bone in BONES:
			skin.add_named_bind(bone, sk.get_bone_global_rest(sk.find_bone(bone)).affine_inverse())
		_kit_skins[body] = skin
	var mi := MeshInstance3D.new()
	mi.name = "Worn_kit" # as all that is worn: nobody takes it for the body
	mi.mesh = _kits[key]
	mi.skin = _kit_skins[body]
	mi.visibility_range_end = 70.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the body's shadow carries it
	sk.add_child(mi)
	mi.skeleton = mi.get_path_to(sk)
	if mi.mesh.has_meta("visor"):
		var pane := MeshInstance3D.new()
		pane.name = "Worn_visor"
		pane.mesh = mi.mesh.get_meta("visor")
		pane.skin = mi.skin
		pane.visibility_range_end = 40.0
		pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sk.add_child(pane)
		pane.skeleton = pane.get_path_to(sk)


## Every kit of every look, built ahead: one costs 15 to 35 ms, too much for the frame a man walks in. For the loading screen.
static func warm(breathe := Callable()) -> void:
	if _warmed:
		return
	_warmed = true
	for kind: String in ROLE:
		for i in (Crew.size(kind) if Crew.has(kind) else (People.NOVA.size() if kind == "enforcer" else 6)):
			var h := Humanoid.create(kind, i)
			kit(h)
			h.free()
			if breathe.is_valid():
				await breathe.call()
	People.heavy = true # the armour of the heavy ones, or the first shield would stall the frame
	for i in 6:
		var h := Humanoid.create("enforcer", i)
		kit(h)
		h.free()
	People.heavy = false


## Cloth, steel and lamps of the kit: as Outfit's, with an edge of light on cloth and steel so a black coat keeps its
## outline against a black street.
static func _paint_of(which: int) -> StandardMaterial3D:
	if _kit_paint.is_empty():
		var art := _wear_art()
		for i in 3:
			var m := Outfit.paint(i).duplicate() as StandardMaterial3D
			if i != LAMP:
				m.albedo_texture = art
				m.roughness = [0.68, 0.34][i]
				m.rim_enabled = true
				m.rim = [0.55, 0.7][i]
				m.rim_tint = 0.4
			_kit_paint.append(m)
	return _kit_paint[which]


static func _cut(role: String, sk: Skeleton3D, mesh_of: MeshInstance3D, body: String, head: String, a: int, b: int, hooded: bool) -> ArrayMesh:
	var m := Cut.new()
	m.fit = {"by_hand": true}
	var f := Outfit.fit(body)
	var hf := Outfit.fit(head)
	var at := func(bone: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone(bone)).origin
	var seat := Crew.seat(body, head) if head != body else Transform3D.IDENTITY
	var brow: Dictionary = hf.brow
	var d := {"head": head, "sk": sk, "mesh": mesh_of, "hooded": hooded, "w": clampf(float(brow.w), 0.085, 0.12), "eye": float(hf.eye.y), "top": float(hf.top), "front": float(brow.front),
		"back": minf(float(brow.back), float(brow.front) + 0.26), "seat": seat, "h": float(f.height), "at": at, "f": f}
	var whole := People.is_fighter(body) # photographed in hoods, masks, vests and helmets: nothing of ours goes over them
	match "" if whole and role in ["fists", "guns"] else ("baton" if whole and role == "riot" else role):
		"baton":
			_baton(m, d)
		"fists":
			_fists(m, d, a, b)
		"guns":
			_guns(m, d, a, b)
		"walls":
			_walls(m, d, a, b)
		"wheels":
			_wheels(m, d, a, b)
		"riot":
			_police(m, d, a)
	var made := m.done()
	var mesh := ArrayMesh.new()
	var n := 0
	for which: int in m.tools:
		var arrays := made.surface_get_arrays(n)
		var uv := PackedVector2Array()
		for p: Vector3 in arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			uv.append(Vector2(p.x + p.z, p.y) * 3.0)
		arrays[Mesh.ARRAY_TEX_UV] = uv
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(n, _paint_of(which))
		n += 1
	if role == "walls" or role == "wheels":
		_add_iron(mesh, d, role, a, b)
	if m.visor:
		mesh.set_meta("visor", m.visor)
	return mesh


## Weave, creases and rubbed patches, as shades of grey that the vertex colour is multiplied with.
static func _wear_art() -> ImageTexture:
	var img := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var patch := FastNoiseLite.new()
	patch.seed = 7
	patch.frequency = 0.025
	var blot := patch.get_seamless_image(256, 256)
	patch.frequency = 0.22
	var fine := patch.get_seamless_image(256, 256)
	for y in 256:
		for x in 256:
			var v := 0.5 + blot.get_pixel(x, y).r * 0.55 + (fine.get_pixel(x, y).r - 0.5) * 0.3 + (0.04 if (x / 2 + y / 2) % 2 == 0 else -0.04)
			v = clampf(v, 0.45, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## A shell over the skull from rows front to back; the face stays open. `point` pulls its back up and out into a peak.
static func _shell(m: Cut, d: Dictionary, color: Color, wide: float, high: float, point: float, open: float) -> void:
	if d.hooded: # he has a hood up already (player/outfit.gd)
		return
	var y: float = d.eye
	var rows: Array = []
	var fore: float = float(d.front) - 0.025
	var deep: float = float(d.back) + 0.05 - fore
	for i in 8:
		var k := i / 7.0
		var full := sqrt(maxf(0.02, 1.0 - pow(maxf(0.0, (k - 0.35) / 0.65), 2.0)))
		var row := PackedVector3Array()
		for c in 17:
			var u := lerpf(-open, open, c / 16.0)
			var peak := point * pow(k, 2.0) * maxf(0.0, cos(u))
			row.append(d.seat * Vector3(sin(u) * (float(d.w) + wide) * full,
				y + cos(u) * (float(d.top) - y + high) * (full if cos(u) > 0.0 else 1.0) + peak,
				fore + deep * k + peak * 0.9 + (1.0 - cos(u)) * 0.02 * (1.0 - k)))
		rows.append(row)
	m.on = HEAD
	m.loft(CLOTH, color, rows)
	m.tube(CLOTH, color.lightened(0.12), rows[0], 0.012, -1.0, 6, false)


## A soft hood: round over the crown, falling to a point that droops behind, its sides running down into folds at the neck.
## Gives back the line over the crown, front to back, for whatever is sewn along it.
static func _hood(m: Cut, d: Dictionary, color: Color, wide: float, high: float, peak: float, open: float) -> PackedVector3Array:
	var y: float = d.eye
	var w: float = float(d.w) + wide
	var up: float = float(d.top) - y + high
	var fore: float = float(d.front) - 0.02
	var deep: float = float(d.back) + 0.055 - fore
	var rows: Array = []
	var crown := PackedVector3Array()
	for i in 19:
		var k := pow(i / 18.0, 1.35) # more rows at the brim, where it turns
		# an egg, not a box: narrow at the brim, fullest over the ears, closed to a point behind
		var full := sqrt(maxf(0.0016, 1.0 - pow((k - 0.36) / 0.64, 2.0))) if k > 0.36 else 1.0 - 0.17 * pow(1.0 - k / 0.36, 2.0)
		var sink := 0.085 * smoothstep(0.45, 1.0, k)
		var row := PackedVector3Array()
		for c in 29:
			var u := lerpf(-1.0, 1.0, c / 28.0) * lerpf(open, PI, smoothstep(0.6, 0.95, k)) # behind, it closes under the nape
			var low := smoothstep(1.4, open, absf(u)) # the cloth under the ears
			# creases that run up from the neck, and the belly of the cloth over the ears
			var fold := 1.0 + 0.085 * sin(u * 5.0 + k * 9.0) * (0.3 + low) * smoothstep(0.05, 0.4, k) + 0.05 * sin(k * 15.0 + u * 2.0) * low + 0.09 * sin(PI * clampf((absf(u) - 0.9) / 1.4, 0.0, 1.0)) * sin(PI * k)
			var across := sin(u) * w * full * fold * (1.0 - 0.1 * low * (1.0 - k))
			var rise := cos(u) * (up if cos(u) > 0.0 else (y - float(d.top) + 0.3) * 0.85) * full * fold
			var tip := peak * pow(k, 2.5) * maxf(0.0, cos(u * 0.8))
			# the brim is no flat cut: out over the brow, drawn back past the cheek, in again under the chin
			var brim := pow(1.0 - k, 4.0)
			var rim := (0.075 * pow(sin(clampf(absf(u), 0.0, PI)), 2.0) + 0.02 * low) * pow(1.0 - k, 2.0) + 0.04 * pow(maxf(0.0, cos(u)), 2.0) * brim
			rise *= 1.0 - 0.13 * brim # the front edge rolls down: no corner where it meets the crown
			row.append(d.seat * Vector3(across, y + rise - sink + tip * 0.25 - absf(tip) * 0.35 * k, fore + deep * k + absf(tip) + rim))
		rows.append(row)
		crown.append(row[14])
	m.on = HEAD
	m.loft(CLOTH, color, rows)
	m.tube(CLOTH, color.lightened(0.12), rows[0], 0.012, -1.0, 6, false)
	_cowl(m, d, color, 0.0)
	return crown


## What a hood falls into: a soft roll round his neck and a rounded pouch lying on his back, `heap` more of it when it is
## down. Both rest on the measured surface of the body, so no edge of it is cut off where it would dive into the clothes.
static func _cowl(m: Cut, d: Dictionary, color: Color, heap: float) -> void:
	var f: Dictionary = d.f
	var neck: Vector3 = d.at.call("neck")
	m.on = CHEST
	var rows: Array = []
	for i in 4:
		var k := i / 3.0
		var row := PackedVector3Array()
		for c in 25:
			var u := TAU * c / 24.0
			var behind := maxf(0.0, -cos(u))
			var r := 0.082 + 0.04 * k + 0.008 * sin(u * 7.0 + k * 5.0) * k + heap * 0.03 * behind * sin(PI * k)
			var x := sin(u) * r * 1.15
			var z := neck.z - cos(u) * r + 0.015
			var y := neck.y + 0.015 - 0.065 * k - 0.04 * maxf(0.0, cos(u)) * k + heap * 0.04 * behind * (1.0 - k)
			row.append(Vector3(x, maxf(y, Outfit._body(f, "over", x, z) + 0.01 - 0.02 * maxf(0.0, cos(u))), z))
		rows.append(row)
	m.loft(CLOTH, color.darkened(0.08), rows)
	m.tube(CLOTH, color.lightened(0.06), rows[0], 0.012, -1.0, 7, false)
	m.tube(CLOTH, color.darkened(0.15), rows[3], 0.014, -1.0, 7, false)
	rows = []
	for i in 11:
		var k := i / 10.0
		var half := (0.115 + 0.035 * heap) * sqrt(maxf(0.0, 1.0 - k * k * k)) + 0.003
		var row := PackedVector3Array()
		for c in 13:
			var x := lerpf(-1.0, 1.0, c / 12.0)
			var y := neck.y - 0.015 - (0.17 + 0.1 * heap) * k + 0.035 * x * x * k
			var full := (0.012 + (0.035 + 0.05 * heap) * sin(PI * minf(1.0, k * 1.2)) * (1.0 - x * x)) * (1.0 + 0.25 * sin(x * 8.0 + k * 4.0))
			row.append(Vector3(x * half, y, maxf(Outfit._body(f, "back", x * half, y), neck.z + 0.07) + 0.008 + full))
		rows.append(row)
	m.loft(CLOTH, color.darkened(0.14), rows)
	var hem := PackedVector3Array()
	for row: PackedVector3Array in rows:
		hem.append(row[0])
	for i in range(rows.size() - 1, -1, -1):
		hem.append(rows[i][12])
	m.tube(CLOTH, color.darkened(0.25), hem, 0.009, -1.0, 6, false)


## A curved horn or tusk in head space.
static func _horn(m: Cut, d: Dictionary, mat: int, color: Color, points: Array, radius: float) -> void:
	m.on = HEAD
	m.tube(mat, color, d.seat * PackedVector3Array(points), radius, 0.004, 8)


## Cloth hung round the waist: from `top` down to `bottom`, the front left open over `gap` radians to either side, split
## behind, `flare` wider at the hem to the sides. Behind, it draws in toward the legs so that it lies down with them.
static func _tails(m: Cut, d: Dictionary, color: Color, top: float, bottom: float, gap: float, flare: float, cut: float = 0.0) -> void:
	var f: Dictionary = d.f
	var low: Dictionary = f.torso.low
	m.hang(d.at)
	var mid := (float(low.front) + float(low.back)) * 0.5
	var deep := (float(low.back) - float(low.front)) * 0.5 + 0.015
	var width: float = float(low.w) + 0.02
	for half: float in [1.0, -1.0]:
		var rows: Array = []
		var lapel := [PackedVector3Array(), PackedVector3Array()]
		for i in 14:
			var k := i / 13.0
			var row := PackedVector3Array()
			# `cut`: below the hips the front falls away to the side, and the back splits, so that no panel goes round a leg
			var from := lerpf(gap, maxf(gap, cut), smoothstep(0.0, 0.45, k))
			var to := PI - 0.06 - (0.2 * k if cut > 0.0 else 0.0)
			for c in 15:
				var u := half * lerpf(from, to, c / 14.0)
				var fold := 1.0 + 0.07 * k * sin(u * 9.0)
				var behind := maxf(0.0, -cos(u))
				var z := mid - cos(u) * lerpf(deep, minf(deep, 0.15), smoothstep(0.0, 0.5, k) * behind) * fold
				row.append(Vector3(sin(u) * width * (1.0 + flare * k) * fold, lerpf(top, bottom, k), z))
			rows.append(row)
			lapel[0].append(row[0])
			lapel[1].append(row[14])
		m.loft(CLOTH, color, rows)
		m.tube(CLOTH, color.lightened(0.14), rows[13], 0.008, -1.0, 5, false)
		for edge: PackedVector3Array in lapel:
			m.tube(CLOTH, color.lightened(0.14), edge, 0.01, -1.0, 5, false)
	m.hips = 0.0


static func _ball(m: Cut, color: Color, mat: int, at: Vector3, size: Vector3, turn: Basis = Basis.IDENTITY, square: float = 0.8) -> void:
	m.pillow(mat, color, at, size, turn, square)


## Where the vertices of a man's own hand are, in the space of his skeleton: the wrist, the way to the finger tips, and the points.
static func _hand(mesh: MeshInstance3D, sk: Skeleton3D, side: String) -> Dictionary:
	var wrist := sk.find_bone("hand." + side)
	var skin := mesh.skin
	var fore := sk.find_bone("forearm." + side)
	var move := {} ## bind -> from the mesh's space into the skeleton's, at rest
	for b in skin.get_bind_count():
		var title := skin.get_bind_name(b)
		var bone := sk.find_bone(title) if title != &"" else skin.get_bind_bone(b)
		var up := bone
		while up >= 0 and up != wrist:
			up = sk.get_bone_parent(up)
		if up == wrist or bone == fore:
			move[b] = sk.get_bone_global_rest(bone) * skin.get_bind_pose(b)
	var at := sk.get_bone_global_rest(wrist).origin
	var points := PackedVector3Array()
	var sum := Vector3.ZERO
	for surface in mesh.mesh.get_surface_count():
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := joints.size() / maxi(verts.size(), 1)
		for v in verts.size():
			var held := 0.0
			var by := -1
			for k in per:
				if move.has(joints[v * per + k]):
					held += weights[v * per + k]
					by = joints[v * per + k]
			if held > 0.55:
				var p: Vector3 = (move[by] as Transform3D) * verts[v]
				points.append(p)
				if skin.get_bind_name(by) != &"forearm." + side and skin.get_bind_bone(by) != fore:
					sum += p - at
	var way := sum.normalized()
	var length := 0.0
	for p in points:
		length = maxf(length, (p - at).dot(way))
	return {"wrist": at, "way": way, "length": clampf(length, 0.1, 0.24), "points": points}


## A turn of tape, snug round whatever is there `along` metres from the wrist, `half` wide either way.
static func _band(m: Cut, color: Color, h: Dictionary, along: float, half: float, lean: float) -> PackedVector3Array:
	var way: Vector3 = h.way
	var x := way.cross(Vector3.FORWARD).normalized()
	var y := way.cross(x)
	var near := PackedVector2Array()
	for p: Vector3 in h.points as PackedVector3Array:
		var r: Vector3 = p - (h.wrist as Vector3)
		if absf(r.dot(way) - along) < 0.016:
			near.append(Vector2(r.dot(x), r.dot(y)))
	var mid := Vector2.ZERO
	var reach := PackedFloat32Array()
	reach.resize(14)
	reach.fill(0.026)
	if not near.is_empty():
		var box := Rect2(near[0], Vector2.ZERO)
		for q in near:
			box = box.expand(q)
		mid = box.get_center()
		for i in 14:
			var out := Vector2.from_angle(TAU * i / 14.0)
			var far := 0.012
			for q in near:
				far = maxf(far, (q - mid).dot(out))
			reach[i] = minf(far, 0.075)
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for i in 15:
		var u := TAU * (i % 14) / 14.0
		var r := reach[i % 14] + 0.004
		var p: Vector3 = (h.wrist as Vector3) + x * (mid.x + cos(u) * r) + y * (mid.y + sin(u) * r) + way * (along + sin(u) * lean)
		low.append(p - way * half)
		high.append(p + way * half)
	m.loft(CLOTH, color, [low, high])
	return high


## Six hoods, one to each of six men, no two of one cloth or cut: peaked, boar ears, round, wide and drooping, one ear torn
## off under a stripe, and a low cowl with a cloth over his mouth.
static func _fists(m: Cut, d: Dictionary, a: int, b: int) -> void:
	var k := b * 3 + a
	var cloth: Color = [Color("2a2c36"), Color("43352a"), Color("233128"), Color("55565e"), Color("4a2228"), Color("1c2b40")][k]
	var top: float = d.top
	var w: float = d.w
	if d.head == "ped13": # no hood goes over that hair: his lies on his shoulders
		_cowl(m, d, cloth, 1.0)
	elif not d.hooded:
		var crown := _hood(m, d, cloth, [0.035, 0.035, 0.05, 0.07, 0.035, 0.03][k], [0.04, 0.035, 0.05, 0.028, 0.035, 0.036][k] + (0.075 if d.head == "thug" else 0.0), # over a mohawk too
			
			[0.075, 0.02, 0.0, 0.035, 0.012, 0.05][k], [2.45, 2.5, 2.6, 2.2, 2.45, 2.7][k])
		if k == 4: # a pink seam over the crown, sewn flat to it
			var seam := PackedVector3Array()
			for p in crown:
				seam.append(p + Vector3(0, 0.004, 0))
			m.on = HEAD
			m.tube(CLOTH, PINK.darkened(0.35), seam, 0.009, -1.0, 6, false)
		if k == 1 or k == 4: # boar's ears
			for s: float in ([-1.0, 1.0] if k == 1 else [-1.0]):
				_horn(m, d, CLOTH, cloth.lightened(0.08), [Vector3(s * w * 0.7, top - 0.015, -0.02), Vector3(s * (w + 0.045), top + 0.065, -0.025), Vector3(s * (w + 0.085), top + 0.135, -0.055)], 0.048)
		if k == 5:
			m.on = HEAD
			var rows: Array = []
			for i in 3:
				var row := PackedVector3Array()
				for c in 9:
					var u := lerpf(-1.5, 1.5, c / 8.0)
					row.append(d.seat * Vector3(sin(u) * (w + 0.012), float(d.eye) - 0.04 - 0.055 * i, float(d.front) - 0.012 + (1.0 - cos(u)) * 0.09 - 0.008 * i))
				rows.append(row)
			m.loft(CLOTH, PINK.darkened(0.5), rows)
	m.on = CHEST
	for s: int in 2:
		var side: String = ["L", "R"][s]
		var h := _hand(d.mesh, d.sk, side)
		var long: float = h.length
		var way: Vector3 = h.way
		var rag: Color = [Color("5e5447"), Color("4d463d"), Color("665844")][a]
		m.on = FORE_L + s
		for i in 4: # turns up the wrist, none square to the next, over whatever the sculpt wears there
			_band(m, rag.darkened(0.14 * (i % 2)), h, -0.13 + 0.037 * i, 0.022, 0.008 * (1 - 2 * (i % 2)))
		m.on = HAND_L + s
		for i in 2:
			_band(m, rag.darkened(0.1 * (1 - i)), h, long * (0.12 + 0.2 * i), 0.021, 0.012 * (1 - 2 * i))
		var over := _band(m, rag.lightened(0.04), h, long * 0.54, 0.014, 0.004) # over the knuckles, the fingers out past it
		_band(m, PINK.darkened(0.5), h, long * 0.54, 0.004, 0.004)
		# two loose ends, off the knuckles and off the wrist
		var x := way.cross(Vector3.FORWARD).normalized()
		for end: Array in [[over[(3 + 7 * b) % 14], 0.085, HAND_L + s], [(h.wrist as Vector3) - way * 0.06 + x * (0.042 if s else -0.042), 0.12 + 0.03 * a, FORE_L + s]]:
			m.on = end[2]
			var from: Vector3 = end[0]
			var tail := from + Vector3(0, -float(end[1]), 0.035)
			m.loft(CLOTH, rag.darkened(0.15), [PackedVector3Array([from - way * 0.012, from + way * 0.012]), PackedVector3Array([tail - way * 0.006, tail + way * 0.01])])
	if b == 1:
		_tails(m, d, cloth, float(d.f.torso.low.y) + 0.02, float(d.f.torso.low.y) - 0.19, 0.55, 0.06)


## Gunner: thin, a long open coat, and one glowing scope standing off a shoulder.
static func _guns(m: Cut, d: Dictionary, a: int, b: int) -> void:
	var coat: Color = [Color("22242e"), Color("4a3a2a"), Color("2b3238")][a]
	var h: float = d.h
	var mid: Dictionary = d.f.torso.mid
	var high: Dictionary = d.f.torso.high
	m.follow = 0.7
	m.shins = 0.3
	_tails(m, d, coat, float(mid.y) - 0.02, h * [0.13, 0.22, 0.29][a], 0.75, [0.55, 0.45, 0.7][a], 1.75)
	var neck: Vector3 = d.at.call("neck")
	m.on = CHEST
	if a != 2: # a collar that stands up behind her ears
		var rows: Array = []
		for i in 3:
			var row := PackedVector3Array()
			for c in 13:
				var u := lerpf(0.9, TAU - 0.9, c / 12.0)
				var r := 0.11 + 0.05 * i
				row.append(Vector3(sin(u) * r, neck.y - 0.06 + i * [0.08, 0.055, 0.0][a] * (1.0 - 0.4 * maxf(0.0, cos(u))), neck.z - cos(u) * r * 0.9 + 0.02))
			rows.append(row)
		m.loft(CLOTH, coat.lightened(0.06), rows)
	var joint: Vector3 = d.at.call("upper_arm.R")
	var x := joint.x + 0.07
	var y := joint.y + 0.24
	m.tube(STEEL, Color("3a3d48"), PackedVector3Array([Vector3(joint.x, joint.y, 0.06), Vector3(x, y, 0.04)]), 0.022)
	var lenses: Array = [[0.0, 0.0, 0.1]] if b == 0 else [[-0.02, -0.01, 0.078], [0.09, 0.07, 0.062]]
	for lens: Array in lenses:
		var c := Vector3(x + float(lens[0]), y + float(lens[1]), 0.0)
		var r: float = lens[2]
		m.tube(STEEL, Color("4c505c"), PackedVector3Array([c + Vector3(0, 0, 0.14), c + Vector3(0, 0, -0.13)]), r * 0.8, r, 14)
		m.tube(LAMP, PINK, PackedVector3Array([c + Vector3(0, 0, -0.132), c + Vector3(0, 0, -0.145)]), r * 0.72, -1.0, 14)
		m.tube(LAMP, PINK, PackedVector3Array([c + Vector3(0, 0, -0.06), c + Vector3(0, 0, -0.085)]), r * 1.04, -1.0, 14, false)
	if a == 2:
		m.tube(STEEL, Color("23252c"), PackedVector3Array([Vector3(x, y + 0.05, 0.08), Vector3(x + 0.05, y + 0.42, 0.12)]), 0.009, 0.005, 6)
	m.tube(CLOTH, PINK.darkened(0.45), PackedVector3Array([Vector3(-float(high.w) * 0.7, float(high.y), float(high.front) - 0.02), Vector3(float(mid.w) * 0.55, float(mid.y) - 0.04, float(mid.front) - 0.025)]), 0.018, -1.0, 6)


## Which bones carry a part of the gang's iron. An empty list: it goes by its height, as a belt on a trunk does.
const CARRIES := {
	"walls_cap_L": {"chest": 0.45, "upper_arm.L": 0.55}, "walls_cap_R": {"chest": 0.45, "upper_arm.R": 0.55},
	"walls_low_L": {"upper_arm.L": 1.0}, "walls_low_R": {"upper_arm.R": 1.0}, "walls_guard": {"forearm.R": 1.0},
	"walls_back": {"chest": 1.0}, "walls_jaw": {"head": 1.0}, "walls_strap": {}, "walls_belt": {},
	"wheels_pad_L": {"chest": 0.3, "upper_arm.L": 0.7}, "wheels_pad_R": {"chest": 0.3, "upper_arm.R": 0.7},
	"wheels_knee_L": {"shin.L": 1.0}, "wheels_knee_R": {"shin.R": 1.0}, "wheels_pack": {},
}


## Brute: plates on his shoulders, a strap, a war belt, the boar on an iron back and bolts on his machine arm; whoever
## wears another man's head gets the muzzle too. What he looks at is his own face.
static func _walls(m: Cut, d: Dictionary, _a: int, _b: int) -> void:
	var back: float = float((d.f as Dictionary).torso.high.back)
	m.on = CHEST
	m.tube(LAMP, Color("ff2e5e"), PackedVector3Array([Vector3(-0.09, float(d.at.call("chest").y) - 0.04, back + 0.09), Vector3(0.09, float(d.at.call("chest").y) - 0.04, back + 0.09)]), 0.012, -1.0, 6)


## Rider: a lamp on the board's cell. Pads, knee cops and the cell itself are iron (_add_iron).
static func _wheels(m: Cut, d: Dictionary, _a: int, _b: int) -> void:
	var high: Dictionary = (d.f as Dictionary).torso.high
	m.on = CHEST
	m.tube(LAMP, PINK, PackedVector3Array([Vector3(-0.05, float(d.at.call("chest").y) + 0.215, float(high.back) + 0.05), Vector3(0.05, float(d.at.call("chest").y) + 0.215, float(high.back) + 0.05)]), 0.01, -1.0, 6)


## The role's parts as one more surface of the kit. No two men's iron has quite the same tone, and not all carry all of it.
static func _add_iron(mesh: ArrayMesh, d: Dictionary, role: String, a: int, b: int) -> void:
	var tone: Color = [Color.WHITE, Color(1.0, 0.86, 0.74), Color(0.8, 0.86, 1.0)][a]
	var at: Callable = d.at
	var chest: float = (at.call("chest") as Vector3).y
	var hips: float = (at.call("hips") as Vector3).y
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var index := PackedInt32Array()
	for title: String in CARRIES:
		if not title.begins_with(role):
			continue
		if title == "walls_jaw" and d.head == "brute" or title == "walls_strap" and b == 1:
			continue
		var from := _part(title)
		var move := Transform3D.IDENTITY
		if title == "walls_jaw": # made about the point between the eyes: seated on whatever head he has
			move = (d.seat as Transform3D) * Transform3D(Basis.from_scale(Vector3(float(d.w) / 0.098, 1, 1)), Vector3(0, float(d.eye), float(d.front) + 0.012))
		var base := verts.size()
		var turn := move.basis.orthonormalized()
		var t: PackedFloat32Array = from[Mesh.ARRAY_TANGENT]
		var carried: Dictionary = CARRIES[title]
		for n in (from[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			var p := move * (from[Mesh.ARRAY_VERTEX] as PackedVector3Array)[n]
			verts.append(p)
			normals.append(turn * (from[Mesh.ARRAY_NORMAL] as PackedVector3Array)[n])
			var tan := turn * Vector3(t[n * 4], t[n * 4 + 1], t[n * 4 + 2])
			tangents.append_array([tan.x, tan.y, tan.z, t[n * 4 + 3]])
			colors.append(tone)
			var w := carried
			if w.is_empty():
				var up := smoothstep(chest - 0.1, chest + 0.05, p.y)
				var spine := smoothstep(hips + 0.02, hips + 0.25, p.y) * (1.0 - up)
				w = {"chest": up, "spine": spine, "hips": 1.0 - up - spine}
			var ids := PackedInt32Array([0, 0, 0, 0])
			var share := PackedFloat32Array([0, 0, 0, 0])
			var k := 0
			for bone: String in w:
				ids[k] = BONES.find(bone)
				share[k] = w[bone]
				k += 1
			bones.append_array(ids)
			weights.append_array(share)
		uvs.append_array(from[Mesh.ARRAY_TEX_UV])
		for n: int in from[Mesh.ARRAY_INDEX] as PackedInt32Array:
			index.append(base + n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = index
	_surface(mesh, arrays, "trim")


## Where the vertices that `bones` move lie, in the space of the skeleton at rest.
static func _flesh(mesh: MeshInstance3D, sk: Skeleton3D, bones: PackedStringArray) -> PackedVector3Array:
	var skin := mesh.skin
	var move := {}
	for b in skin.get_bind_count():
		var title := skin.get_bind_name(b)
		var bone := sk.find_bone(title) if title != &"" else skin.get_bind_bone(b)
		if sk.get_bone_name(bone) in bones:
			move[b] = sk.get_bone_global_rest(bone) * skin.get_bind_pose(b)
	var points := PackedVector3Array()
	for surface in mesh.mesh.get_surface_count():
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := joints.size() / maxi(verts.size(), 1)
		for v in verts.size():
			var held := 0.0
			var by := -1
			for k in per:
				if move.has(joints[v * per + k]):
					held += weights[v * per + k]
					by = joints[v * per + k]
			if held > 0.55:
				points.append((move[by] as Transform3D) * verts[v])
	return points


## Narrow plates lapped down a limb, from `a` to `b`: each curves round it on the side `out`, `lift` off what is there,
## its edges bevelled. `plates` are [where along the limb, half its length in metres, lift].
static func _lames(m: Cut, color: Color, flesh: PackedVector3Array, a: Vector3, b: Vector3, out: Vector3, arc: float, most: float, plates: Array) -> void:
	var way := (b - a).normalized()
	var x := (out - way * out.dot(way)).normalized()
	var y := way.cross(x)
	var long := a.distance_to(b)
	for plate: Array in plates:
		var at: float = float(plate[0]) * long
		var half: float = plate[1]
		var reach := PackedFloat32Array()
		for c in 13:
			var u := lerpf(-arc, arc, c / 12.0)
			var side := x * cos(u) + y * sin(u)
			var far := 0.035
			for p in flesh:
				var r := p - a
				if absf(r.dot(way) - at) < half + 0.01:
					var flat := r - way * r.dot(way)
					var on := flat.dot(side)
					if on > far and on > flat.length() * 0.9:
						far = on
			reach.append(minf(far, most))
		var rows: Array = []
		for step: Array in [[-half, -0.008], [-half + 0.009, 0.0], [half - 0.009, 0.002], [half, -0.007]]:
			var row := PackedVector3Array()
			for c in 13:
				var u := lerpf(-arc, arc, c / 12.0)
				var r := (reach[maxi(c - 1, 0)] + 2.0 * reach[c] + reach[mini(c + 1, 12)]) * 0.25 + float(plate[2]) + float(step[1])
				# the corners are drawn in: a plate, not a sleeve cut off square
				var along: float = at + float(step[0]) * (1.0 - 0.35 * pow(absf(c / 6.0 - 1.0), 4.0))
				row.append(a + way * along + (x * cos(u) + y * sin(u)) * r)
			rows.append(row)
		m.loft(STEEL, color, rows)
		m.tube(STEEL, color.darkened(0.45), rows[3], 0.004, -1.0, 5, false)


## Police: a tactical helmet close to the skull with a short visor edge, a neck guard and a glass visor with the amber line
## glowing behind it; lapped plates on shoulders and thighs; a baton and a blue-white light on the shoulder.
static func _police(m: Cut, d: Dictionary, a: int) -> void:
	var blue: Color = [Color("33426b"), Color("3b4c78"), Color("2b385c")][a]
	var mesh: MeshInstance3D = d.mesh
	var sk: Skeleton3D = d.sk
	var eye: float = float(d.eye)
	var head := _flesh(mesh, sk, ["head"])
	var low := Vector3(INF, INF, INF)
	var high := -low
	for p in head:
		if p.y > eye - 0.03:
			low = low.min(p)
			high = high.max(p)
	var mid := Vector3(0.0, eye, (low.z + high.z) * 0.5)
	var rx := clampf((high.x - low.x) * 0.5, 0.085, 0.125) + 0.012
	var rz := clampf((high.z - low.z) * 0.5, 0.1, 0.15) + 0.012
	var ry := high.y - eye + 0.016
	var on := func(u: float, y: float, off: float) -> Vector3: # u: 0 is straight ahead
		var k := clampf((y - eye) / (ry + off), 0.0, 1.0)
		var r := sqrt(maxf(0.0016, 1.0 - k * k))
		return mid + Vector3(sin(u) * (rx + off) * r, y - eye, -cos(u) * (rz + off) * r)
	var rim := func(u: float) -> float: # high over the brow, down over the ears, lower behind
		var side := smoothstep(0.95, 1.5, absf(u))
		return eye + lerpf(0.042, lerpf(-0.04, -0.07, smoothstep(1.9, 2.7, absf(u))), side)
	m.on = HEAD
	var rows: Array = []
	for i in 9:
		var row := PackedVector3Array()
		for c in 33:
			var u := lerpf(-PI, PI, c / 32.0)
			var from: float = rim.call(u)
			row.append(on.call(u, lerpf(from, eye + ry, sin(i / 8.0 * PI * 0.5)), 0.0))
		rows.append(row)
	m.loft(STEEL, blue, rows)
	m.tube(STEEL, blue.darkened(0.45), rows[0], 0.006, -1.0, 6, false)
	var edge: Array = [PackedVector3Array(), PackedVector3Array()]
	for c in 13:
		var u := lerpf(-1.05, 1.05, c / 12.0)
		edge[0].append(on.call(u, rim.call(u) + 0.006, 0.0))
		edge[1].append(on.call(u, rim.call(u) - 0.002, 0.026 * cos(u * 1.3)))
	m.loft(STEEL, blue.darkened(0.25), edge)
	var guard: Array = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for c in 15:
		var u := lerpf(1.75, TAU - 1.75, c / 14.0)
		var from: float = rim.call(wrapf(u, -PI, PI))
		guard[0].append(on.call(u, from + 0.004, 0.0))
		guard[1].append(on.call(u, from - 0.028, 0.008))
		guard[2].append(on.call(u, from - 0.05, 0.028))
	m.loft(STEEL, blue.darkened(0.15), guard)
	var line := PackedVector3Array()
	for c in 11:
		line.append(on.call(lerpf(-0.85, 0.85, c / 10.0), eye - 0.004, 0.006))
	m.tube(LAMP, U.AMBER, line, 0.0065, -1.0, 6)
	for s: float in [-1.0, 1.0]:
		var ear: Vector3 = on.call(s * PI * 0.5, eye + 0.012, 0.004)
		m.pillow(STEEL, blue.darkened(0.35), ear, Vector3(0.022, 0.055, 0.055), Basis.IDENTITY, 0.8)
		if s < 0.0:
			m.tube(STEEL, Color("1b1d26"), PackedVector3Array([ear + Vector3(-0.008, 0.01, 0.0), ear + Vector3(-0.02, 0.12, 0.02)]), 0.006, 0.003, 6)
	# the visor: a part of its own, seen through (kit())
	var pane: Array = []
	for i in 6:
		var row := PackedVector3Array()
		for c in 17:
			var u := lerpf(-1.3, 1.3, c / 16.0)
			var y := lerpf(rim.call(u) + 0.004, eye - 0.062 + 0.02 * u * u, i / 5.0)
			row.append(mid + Vector3(sin(u) * (rx + 0.015 - 0.004 * i / 5.0), y - eye, -cos(u) * (rz + 0.02 - 0.006 * i / 5.0)))
		pane.append(row)
	var held := Cut.new()
	held.fit = {"by_hand": true}
	held.loft(0, Color.WHITE, pane)
	m.visor = held.done()
	m.visor.surface_set_material(0, _visor_paint())
	for s: int in 2:
		var side := -1.0 if s == 0 else 1.0
		var tag: String = ["L", "R"][s]
		var joint: Vector3 = d.at.call("upper_arm." + tag)
		var elbow: Vector3 = d.at.call("forearm." + tag)
		m.on = UPPER_L + s
		var arm := _flesh(mesh, sk, ["upper_arm." + tag])
		_lames(m, blue, arm, joint, elbow, Vector3(side, 0.8, 0.0), 1.75, 0.105, [[0.56, 0.035, 0.012], [0.33, 0.038, 0.022], [0.08, 0.045, 0.032]])
		if s == 0:
			var top := joint + Vector3(side * 0.065, 0.085, -0.03)
			m.pillow(LAMP, Color("9fd0ff"), top, Vector3(0.035, 0.022, 0.05), Basis.IDENTITY, 0.6)
		m.on = THIGH_L + s
		var thigh := _flesh(mesh, sk, ["thigh." + tag])
		_lames(m, blue.darkened(0.1), thigh, d.at.call("thigh." + tag), d.at.call("shin." + tag), Vector3(side * 0.55, 0.0, -1.0), 1.25, 0.12,
			[[0.66, 0.042, 0.01], [0.47, 0.046, 0.017], [0.27, 0.05, 0.024]])
	_baton(m, d)


## A side-handled baton in his right hand.
static func _baton(m: Cut, d: Dictionary) -> void:
	var hand: Vector3 = d.at.call("hand.R")
	var way := (hand - (d.at.call("forearm.R") as Vector3)).normalized()
	var grip := hand + way * 0.08
	var run := (way + Vector3(0.4, 0.0, -0.3)).normalized()
	m.on = HAND_R
	m.tube(STEEL, Color("15161d"), PackedVector3Array([grip - run * 0.12, grip + run * 0.52]), 0.019, -1.0, 8)
	m.tube(STEEL, Color("8b95ac"), PackedVector3Array([grip + run * 0.47, grip + run * 0.52]), 0.023, -1.0, 8)
	m.tube(STEEL, Color("15161d"), PackedVector3Array([grip + run * 0.02, grip + run * 0.02 + Vector3(0, 0, -0.11)]), 0.014, -1.0, 6)


static func _visor_paint() -> StandardMaterial3D:
	if _glass == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.32, 0.52, 0.85, 0.34)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.04
		m.metallic = 0.4
		m.metallic_specular = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_glass = Plain.tidy(m)
	return _glass
