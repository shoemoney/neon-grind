class_name StreetLife
extends Node3D
## Ten small scenes, two to a district, beside the routes: a cook, a stall being packed, a busker, a courier drone,
## welders, a fire in a drum, a parcel drone and its doorman, a sweeping robot, washing and cats, an angler.
## Nothing here is in a line he rides. Only what stands near the camera moves; everybody is built with the city.

const Plain := preload("res://look/plain.gd")

const SEEN := 55.0 ## metres: beyond this a scene is not drawn
const LIVE := 40.0 ## and beyond this it holds still
const STEP := 1.0 / 30.0
const CLEAR := 0.9 ## as near as he ever gets to anybody (ai/ped.gd _keep_clear): they are pushed out of his way
const BACK := 1.6 ## once he is this far off they drift back to their places
## [scene, place on the pavement, the way it faces (the route it is seen from)]
const SCENES: Array = [
	["food", Vector3(-8.0, 0.15, -99.0), Vector3.RIGHT],
	["stall", Vector3(8.0, 0.15, -115.0), Vector3.LEFT],
	["busker", Vector3(-31.0, 0.3, 43.0), Vector3.BACK],
	["courier", Vector3(43.0, 0.15, 28.0), Vector3.RIGHT],
	["weld", Vector3(73.0, 0.15, 20.0), Vector3.LEFT],
	["fire", Vector3(75.0, 0.15, 68.0), Vector3.LEFT],
	["parcel", Vector3(72.8, 0.15, -20.0), Vector3.LEFT],
	["sweeper", Vector3(72.0, 0.15, -71.0), Vector3.LEFT],
	["washing", Vector3(-115.0, 0.15, -52.0), Vector3.RIGHT],
	["angler", Vector3(-111.0, 0.15, 15.0), Vector3.RIGHT],
]

var scenes: Array[Dictionary] = [] ## id, node, t, tick (Callable(s, t, dt)), people (to build), cast (built), live

var _life: CityLife
var _t := 0.0
var _owed := 0.0
var _rider := Vector3.INF ## where he was last physics step
var _game: Node

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}

func _init(life: CityLife) -> void:
	name = "StreetLife"
	_life = life

## Call before CityLife makes its steam and birds: the scenes add to both.
func build() -> void:
	for row: Array in SCENES:
		var node := Node3D.new()
		node.name = str(row[0])
		var face: Vector3 = row[2]
		node.transform = Transform3D(Basis(Vector3.UP, atan2(face.x, face.z)), row[1])
		add_child(node)
		var s := {"id": row[0], "node": node, "tick": Callable(), "people": [], "cast": [], "live": false,
			"solid": SurfaceTool.new(), "lit": SurfaceTool.new(), "n": [0, 0], "aside": [], "held": {}}
		s.solid.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.lit.begin(Mesh.PRIMITIVE_TRIANGLES)
		call("_" + str(row[0]), s)
		_bake(s)
		node.visible = false
		scenes.append(s)

# ------------------------------------------------------------------ running

func _physics_process(delta: float) -> void:
	if _game == null:
		_game = get_node_or_null("/root/G")
	var hero: Node3D = _game.get("player") if _game != null else null
	if not is_instance_valid(hero):
		return
	var at := hero.global_position
	var vel := (at - _rider) / maxf(delta, 0.001) if _rider.is_finite() else Vector3.ZERO
	_rider = at
	give_way(at, vel if vel.length() < 60.0 else Vector3.ZERO, delta) # faster than that was a restart

## Nobody in a scene is ever skated through: whoever he reaches steps out of his path, staggers, and goes back afterwards.
func give_way(at: Vector3, vel: Vector3, delta: float) -> void:
	vel.y = 0.0
	for s in scenes:
		var node: Node3D = s.node
		if node.global_position.distance_squared_to(at) > 64.0:
			continue
		for man: Dictionary in s.aside:
			var holder: Node3D = man.node
			var body: Node3D = man.body
			var off := body.global_position - at
			if absf(off.y) > 1.6:
				continue
			off.y = 0.0
			var d := off.length()
			man.shock = maxf(0.0, float(man.shock) - delta)
			if d < CLEAR:
				var out := off / d if d > 0.05 else node.global_basis.x
				# out of his path rather than along it
				if vel.length() > 1.0:
					var along := vel.normalized()
					var across := out - along * out.dot(along)
					out = across.normalized() if across.length() > 0.1 else Vector3(-along.z, 0, along.x)
					if vel.length() > 3.0 and float(man.shock) <= 0.0:
						man.shock = 0.9
				holder.position += node.global_basis.inverse() * (out * (CLEAR - d))
			elif d > BACK:
				holder.position = holder.position.move_toward(Vector3.ZERO, delta * 1.2)

## A holder round somebody, so that giving way moves them whatever their own scene is doing with them.
func _stands(s: Dictionary, body: Node3D) -> Dictionary:
	var holder := Node3D.new()
	(s.node as Node3D).add_child(holder)
	body.reparent(holder, false)
	var man := {"node": holder, "body": body, "shock": 0.0}
	(s.aside as Array).append(man)
	return man

func _process(delta: float) -> void:
	_t += delta
	_owed += delta
	var cam := get_viewport().get_camera_3d()
	if cam == null or _owed < STEP:
		return
	var dt := _owed
	_owed = 0.0
	var eye := cam.global_position
	for s in scenes:
		var node: Node3D = s.node
		var far := node.global_position.distance_squared_to(eye)
		node.visible = far < SEEN * SEEN
		s.live = node.visible and far < LIVE * LIVE
		if not node.visible:
			continue
		if s.live and (s.tick as Callable).is_valid():
			# behind the lens there is nobody to move
			if cam.global_basis.z.dot(node.global_position - eye) < 4.0:
				(s.tick as Callable).call(s, _t, dt)

func cast_all() -> void:
	for s in scenes:
		while not (s.people as Array).is_empty():
			_cast_one(s)

## Run one scene by hand: tests and stills.
func play(id: String, t: float) -> void:
	for s in scenes:
		if s.id == id:
			(s.node as Node3D).visible = true
			if (s.tick as Callable).is_valid():
				(s.tick as Callable).call(s, t, STEP)

func _cast_one(s: Dictionary) -> void:
	var want: Array = (s.people as Array).pop_front()
	var h := Humanoid.create(Humanoid.STREET[int(want[0]) % Humanoid.STREET.size()], int(want[0]))
	h.manual = true
	h.position = want[1]
	h.rotation.y = want[2]
	(s.node as Node3D).add_child(h)
	h.set_detail(1)
	var up: Brolly = h.get("_brolly")
	if up != null: # nobody works under an umbrella held in the hand the work needs
		(h.get("_worn") as Array).erase(up.body())
		up.queue_free() # the shaft, and the canopy with it
		h.set("_brolly", null)
	var man := {"h": h, "pose": want[3], "way": _stands(s, h)}
	for tool: Node3D in (s.held as Dictionary).get((s.cast as Array).size(), []):
		tool.reparent((man.way as Dictionary).node, false) # what is in his hands goes where he goes
	(s.cast as Array).append(man)
	_pose(man, STEP)
	h.snap()
	_pose(man, STEP)

## Things in the hands of the nth person of a scene (in the order _person was called).
func _holds(s: Dictionary, nth: int, things: Array) -> void:
	(s.held as Dictionary)[nth] = things

## Somebody in the scene: at (local), yaw 0 facing the route, pose(h) sets him up each step.
func _person(s: Dictionary, who: int, at: Vector3, yaw: float, pose: Callable) -> void:
	(s.people as Array).append([who, at, yaw + PI, pose])

func _pose(man: Dictionary, dt: float) -> void:
	var h: Humanoid = man.h
	h.clear_target()
	h.add_pose(Poses.IDLE, 1.0)
	(man.pose as Callable).call(h, _t)
	var shock: float = (man.way as Dictionary).shock
	if shock > 0.0: # jolted: back from him, arms out
		var k := sin(shock / 0.9 * PI)
		h.add_rotation(1, Vector3(16.0 * k, 0, 0))
		h.add_rotation(4, Vector3(10.0 * k, 0, 0))
		for side: int in [-1, 1]:
			_hand(h, side, Vector3(side * 0.62, 1.0 + 0.35 * k, -0.15))
	h.solve(dt)

func _pose_all(s: Dictionary, dt: float) -> void:
	for man: Dictionary in s.cast:
		_pose(man, dt)

## A hand to a place in the person's own space (-z ahead, +x his right). side -1 left, 1 right.
static func _hand(h: Humanoid, side: int, at: Vector3, elbow := Vector3.ZERO) -> void:
	h.set_ik(Humanoid.ARM_L if side < 0 else Humanoid.ARM_R, at, elbow if elbow != Vector3.ZERO else Vector3(side, -0.8, 0.5), 1.0)

## Sit or crouch: the hips come down and the feet stay where they are put.
static func _low(h: Humanoid, hips: float, back: float, feet_z: float, spread := 0.17) -> void:
	h.add_hips(Vector3(0, -hips, back))
	for side: int in [-1, 1]:
		h.set_ik(Humanoid.LEG_L if side < 0 else Humanoid.LEG_R, Vector3(side * spread, 0.09, feet_z), Vector3(side * 0.4, 0.3, -1), 1.0)

# ------------------------------------------------------------------ building

static func _paint(energy := 0.0) -> Material:
	var key := "lit%.1f" % energy if energy > 0.0 else "solid"
	if not _mats.has(key):
		var sh := Shader.new()
		if energy > 0.0:
			sh.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nuniform float energy;\nvoid fragment() { ALBEDO = pow(COLOR.rgb, vec3(2.2)) * energy; }"
		else:
			sh.code = "shader_type spatial;\nvoid fragment() { ALBEDO = pow(COLOR.rgb, vec3(2.2)); ROUGHNESS = 0.55; METALLIC = 0.15; }"
		var m := ShaderMaterial.new()
		m.shader = sh
		if energy > 0.0:
			m.set_shader_parameter("energy", energy)
		_mats[key] = m
	return _mats[key]

static func _shape(kind: String) -> Array:
	if not _meshes.has(kind):
		var p: PrimitiveMesh
		match kind:
			"box": p = BoxMesh.new()
			"cyl":
				var c := CylinderMesh.new()
				c.top_radius = 0.5
				c.bottom_radius = 0.5
				c.height = 1.0
				c.radial_segments = 10
				c.rings = 0
				p = c
			"ball":
				var b := SphereMesh.new()
				b.radius = 0.5
				b.height = 1.0
				b.radial_segments = 10
				b.rings = 5
				p = b
		_meshes[kind] = p.get_mesh_arrays()
	return _meshes[kind]

static func _add(st: SurfaceTool, count: Array, i: int, kind: String, xf: Transform3D, size: Vector3, color: Color) -> void:
	var arr := _shape(kind)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var full := xf * Transform3D(Basis.from_scale(size), Vector3.ZERO)
	var turn := full.basis.inverse().transposed()
	st.set_color(color)
	for k: int in arr[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.set_normal((turn * n[k]).normalized())
		st.add_vertex(full * v[k])
	count[i] += 1

## Static parts of a scene, one surface for what is lit by the street and one for what shines.
func _box(s: Dictionary, size: Vector3, at: Vector3, color: Color, kind := "box", turn := Basis.IDENTITY) -> void:
	_add(s.solid, s.n, 0, kind, Transform3D(turn, at), size, color)

func _lit(s: Dictionary, size: Vector3, at: Vector3, color: Color, kind := "box", turn := Basis.IDENTITY) -> void:
	_add(s.lit, s.n, 1, kind, Transform3D(turn, at), size, color)

func _rod(s: Dictionary, a: Vector3, b: Vector3, thick: float, color: Color) -> void:
	var d := b - a
	var y := d.normalized()
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	_add(s.solid, s.n, 0, "cyl", Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5), Vector3(thick, d.length(), thick), color)

func _mesh_of(st: SurfaceTool, mat: Material, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.visibility_range_end = SEEN + 5.0
	parent.add_child(mi)
	return mi

func _bake(s: Dictionary) -> void:
	if s.n[0] > 0:
		_mesh_of(s.solid, _paint(), s.node)
	if s.n[1] > 0:
		_mesh_of(s.lit, _paint(2.6), s.node).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.erase("solid")
	s.erase("lit")

## A moving part: its own little mesh from [kind, size, at, colour] rows, on a node the scene's tick pushes about.
func _part(parent: Node3D, rows: Array, glow := 0.0) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := [0]
	for r: Array in rows:
		_add(st, n, 0, r[0], Transform3D(r[4] if r.size() > 4 else Basis.IDENTITY, r[2]), r[1], r[3])
	var holder := Node3D.new()
	parent.add_child(holder)
	_mesh_of(st, _paint(glow), holder).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder

func _lamp(s: Dictionary, at: Vector3, color: Color, reach := 5.0, energy := 1.4) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.omni_range = reach
	l.light_energy = energy
	l.distance_fade_enabled = true
	l.distance_fade_begin = 32.0
	l.distance_fade_length = 10.0
	(s.node as Node3D).add_child(l)
	return l

func _solid(s: Dictionary, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)
	(s.node as Node3D).add_child(body)

func _world(s: Dictionary, p: Vector3) -> Vector3:
	return (s.node as Node3D).transform * p

func _birds(s: Dictionary, at: Vector3) -> void:
	_life.flock(_world(s, at))

# ------------------------------------------------------------------ the scenes

const STEEL := Color("4a505a")
const DARK := Color("1c1f26")
const WOOD := Color("7a5434")
const RUST := Color("8a4a2a")

## Neon Row: a cart with a striped hood, lanterns, a griddle that steams and a cook who works it; one waits.
func _food(s: Dictionary) -> void:
	_box(s, Vector3(1.9, 0.75, 0.75), Vector3(0, 0.72, 0.1), Color("9a2a1c"))
	_box(s, Vector3(2.05, 0.07, 0.9), Vector3(0, 1.13, 0.1), STEEL)
	_box(s, Vector3(0.9, 0.05, 0.5), Vector3(0.3, 1.18, 0.05), DARK)
	_lit(s, Vector3(1.6, 0.06, 0.03), Vector3(0, 0.5, 0.49), Color("ffb020"))
	for x: float in [-0.75, 0.75]:
		_box(s, Vector3(0.45, 0.45, 0.14), Vector3(x, 0.24, 0.5), DARK, "cyl", Basis(Vector3.RIGHT, PI / 2))
		_rod(s, Vector3(x * 1.25, 1.15, -0.28), Vector3(x * 1.25, 2.25, -0.28), 0.05, STEEL)
		_lit(s, Vector3(0.24, 0.3, 0.24), Vector3(x * 1.22, 1.92, 0.42), Color("ff5a30"), "ball")
		_rod(s, Vector3(x * 1.22, 2.05, 0.42), Vector3(x * 1.22, 2.3, 0.42), 0.015, DARK)
	for i in 8:
		_box(s, Vector3(0.28, 0.06, 1.35), Vector3(-0.98 + i * 0.28, 2.33, 0.12), Color("c8342a") if i % 2 == 0 else Color("e8dcc0"), "box", Basis(Vector3.RIGHT, 0.14))
	_lit(s, Vector3(1.5, 0.3, 0.04), Vector3(0, 2.55, -0.25), Color("301008"))
	for i in 5: # its name, in blocks of light
		_lit(s, Vector3(0.18, 0.17, 0.02), Vector3(-0.56 + i * 0.28, 2.55, -0.22), Color("ffd080"))
	for i in 4:
		_box(s, Vector3(0.14, 0.11, 0.14), Vector3(-0.75 + i * 0.17, 1.22, 0.32), Color("e8e0c8"), "cyl")
	_solid(s, Vector3(2.0, 1.15, 0.85), Vector3(0, 0.58, 0.1))
	_life.steam(_world(s, Vector3(0.62, 1.2, 0.05)), 0.55, 1.9, Color(1.0, 0.86, 0.7, 0.3))
	_lamp(s, Vector3(0, 2.0, 0.5), Color("ffa860"), 5.5, 1.8)
	_person(s, 3, Vector3(0.15, 0, -0.62), 0.0, func(h: Humanoid, t: float) -> void:
		var a := t * 5.0
		h.add_rotation(2, Vector3(-9, 6.0 * sin(t * 2.5), 0))
		h.add_rotation(4, Vector3(-18, 0, 0))
		_hand(h, 1, Vector3(0.2 + 0.13 * cos(a), 1.3 + 0.05 * maxf(0.0, sin(a * 0.5)), -0.5 + 0.1 * sin(a)))
		_hand(h, -1, Vector3(-0.3, 1.2, -0.38)))
	_person(s, 8, Vector3(-1.45, 0, 0.55), PI * 0.62, func(h: Humanoid, t: float) -> void:
		h.add_rotation(4, Vector3(4.0 * sin(t * 1.3), 14.0 * sin(t * 0.4), 0))
		h.add_hips(Vector3(0.05 * sin(t * 0.8), 0, 0))
		_hand(h, 1, Vector3(0.14, 1.25 + 0.14 * maxf(0.0, sin(t * 0.9)), -0.25)))
	var spat := _part(s.node, [["box", Vector3(0.11, 0.012, 0.15), Vector3(0, 0, -0.12), Color("c8ccd4")], ["cyl", Vector3(0.025, 0.22, 0.025), Vector3(0, 0.0, 0.05), WOOD, Basis(Vector3.RIGHT, PI / 2)]])
	_holds(s, 0, [spat])
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		var a := t * 5.0
		spat.position = Vector3(0.0 - 0.13 * cos(a), 1.25, -0.02 - 0.1 * sin(a))
	_birds(s, Vector3(-2.6, 0, 1.0))

## Neon Row: a stall being packed for the night, crate by crate, from the table to the handcart.
func _stall(s: Dictionary) -> void:
	_box(s, Vector3(1.5, 0.08, 0.75), Vector3(-0.55, 0.85, 0), WOOD)
	for x: float in [-1.2, 0.1]:
		for z: float in [-0.3, 0.3]:
			_rod(s, Vector3(x, 0, z), Vector3(x, 0.85, z), 0.06, DARK)
		_rod(s, Vector3(x, 0.85, -0.34), Vector3(x, 2.15, -0.34), 0.05, STEEL)
	for i in 6:
		_box(s, Vector3(0.27, 0.05, 0.95), Vector3(-1.22 + i * 0.27, 2.16, -0.05), Color("1c6a58") if i % 2 == 0 else Color("d8c8a8"), "box", Basis(Vector3.RIGHT, 0.2))
	_lit(s, Vector3(1.4, 0.04, 0.06), Vector3(-0.55, 2.08, -0.2), Color("ffd9a8"))
	for i in 7: # what has not been packed yet
		_box(s, Vector3(0.16, 0.14, 0.16), Vector3(-1.15 + i * 0.17, 0.96, -0.14 + 0.1 * (i % 2)), Color(["d8b040", "4a8a4a", "b83a30", "3a6aa8"][i % 4]), "ball")
	# the handcart, two crates on it already
	_box(s, Vector3(0.8, 0.08, 0.6), Vector3(0.95, 0.36, 0), STEEL)
	for x: float in [0.62, 1.28]:
		_box(s, Vector3(0.34, 0.34, 0.08), Vector3(x, 0.18, 0.34), DARK, "cyl", Basis(Vector3.RIGHT, PI / 2))
	_rod(s, Vector3(1.33, 0.4, -0.22), Vector3(1.55, 1.05, -0.22), 0.04, STEEL)
	for y: float in [0.56, 0.88]:
		_box(s, Vector3(0.55, 0.3, 0.42), Vector3(0.95, y, 0), Color("8a6a44"))
	_solid(s, Vector3(2.3, 0.85, 0.75), Vector3(0.05, 0.43, 0))
	_lamp(s, Vector3(-0.3, 1.9, 0.3), Color("ffd9a8"), 4.5)
	var crate := _part(s.node, [["box", Vector3(0.48, 0.3, 0.38), Vector3.ZERO, Color("b08850")], ["box", Vector3(0.5, 0.06, 0.4), Vector3(0, 0.02, 0), Color("5a3a20")]])
	var cycle := func(t: float) -> Array: # [where he stands, how he faces, how far bent]
		var u := fposmod(t / 4.5, 1.0)
		var carry := smoothstep(0.18, 0.45, u) - smoothstep(0.68, 0.95, u)
		var bend := maxf(1.0 - absf(u - 0.1) * 8.0, 1.0 - absf(u - 0.56) * 8.0)
		return [Vector3(lerpf(-0.35, 0.95, carry), 0, -0.75), 0.0, clampf(bend, 0.0, 1.0), u]
	_person(s, 5, Vector3(-0.35, 0, -0.75), 0.0, func(h: Humanoid, t: float) -> void:
		var c: Array = cycle.call(t)
		var bend: float = c[2]
		h.position = c[0]
		h.add_rotation(1, Vector3(-30.0 * bend, 0, 0))
		h.add_hips(Vector3(0, -0.1 * bend, 0))
		var full: bool = float(c[3]) > 0.1 and float(c[3]) < 0.58
		var at := Vector3(0, 1.08 - 0.08 * bend, -0.38 - 0.16 * bend) if full else Vector3(0, 1.0 - 0.05 * bend, -0.25 - 0.3 * bend)
		for side: int in [-1, 1]:
			_hand(h, side, at + Vector3(side * 0.22, 0, 0)))
	_holds(s, 0, [crate])
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		var at: Array = cycle.call(t)
		var u: float = at[3]
		var stand: Vector3 = at[0]
		if u < 0.1:
			crate.position = Vector3(-0.35, 1.04, -0.12)
		elif u > 0.58:
			crate.position = Vector3(0.95, 1.18, 0)
			crate.visible = u < 0.9
			return
		else:
			crate.position = stand + Vector3(0, 1.08 - 0.1 * float(at[2]), 0.42)
		crate.visible = true

## Diamond Plaza: a busker with a lit guitar, a little amp that thumps, notes going up and one who stopped to hear.
func _busker(s: Dictionary) -> void:
	_box(s, Vector3(0.55, 0.45, 0.35), Vector3(0.85, 0.23, 0), DARK)
	_lit(s, Vector3(0.05, 0.05, 0.02), Vector3(1.04, 0.4, 0.19), Color("2effd0"))
	_box(s, Vector3(0.85, 0.06, 0.34), Vector3(-0.1, 0.04, 0.75), Color("6a2a20")) # his case, open
	_box(s, Vector3(0.85, 0.3, 0.05), Vector3(-0.1, 0.17, 0.95), Color("6a2a20"), "box", Basis(Vector3.RIGHT, 0.35))
	for i in 7:
		_lit(s, Vector3(0.05, 0.012, 0.05), Vector3(-0.4 + i * 0.1, 0.08, 0.7 + 0.06 * (i % 3)), Color("c8942a"), "cyl")
	_rod(s, Vector3(-0.85, 0, -0.25), Vector3(-0.85, 2.3, -0.25), 0.04, DARK)
	_lit(s, Vector3(0.2, 0.1, 0.2), Vector3(-0.85, 2.3, -0.2), Color("ff70c0"), "ball")
	_solid(s, Vector3(0.6, 0.5, 0.4), Vector3(0.85, 0.25, 0))
	_solid(s, Vector3(0.88, 0.34, 0.34), Vector3(-0.1, 0.17, 0.85)) # his open case
	_solid(s, Vector3(0.1, 2.3, 0.1), Vector3(-0.85, 1.15, -0.25))
	_lamp(s, Vector3(-0.3, 2.2, 0.6), Color("ff70c0"), 4.5, 1.6)
	var speaker := _part(s.node, [["cyl", Vector3(0.26, 0.05, 0.26), Vector3.ZERO, Color("6a7078"), Basis(Vector3.RIGHT, PI / 2)], ["cyl", Vector3(0.09, 0.07, 0.09), Vector3.ZERO, Color("c8ccd4"), Basis(Vector3.RIGHT, PI / 2)]])
	speaker.position = Vector3(0.85, 0.22, 0.19)
	var guitar := _part(s.node, [["ball", Vector3(0.36, 0.42, 0.12), Vector3(0, 0, 0), Color("c8782a")], ["ball", Vector3(0.28, 0.28, 0.12), Vector3(0.0, 0.22, 0), Color("c8782a")],
		["cyl", Vector3(0.11, 0.13, 0.11), Vector3(0, 0.04, 0.01), DARK, Basis(Vector3.RIGHT, PI / 2)], ["box", Vector3(0.055, 0.62, 0.04), Vector3(0, 0.58, 0.02), WOOD], ["box", Vector3(0.09, 0.14, 0.05), Vector3(0, 0.93, 0.02), DARK]])
	guitar.position = Vector3(0.06, 1.06, 0.2)
	guitar.rotation.z = -1.15 # neck to the player's left
	_person(s, 1, Vector3(0, 0, 0), 0.0, func(h: Humanoid, t: float) -> void:
		var beat := sin(t * TAU * 1.9)
		h.add_rotation(4, Vector3(-8 + 7.0 * beat, 9.0 * sin(t * 1.1), 6.0 * sin(t * 0.7)))
		h.add_rotation(2, Vector3(0, 5.0 * sin(t * 1.9), 3.0 * beat))
		h.add_hips(Vector3(0.04 * sin(t * TAU * 0.95), -0.015 * maxf(0.0, beat), 0))
		_hand(h, 1, Vector3(0.02, 1.08 + 0.13 * sin(t * TAU * 3.8), -0.28), Vector3(1, -0.3, 0.4))
		_hand(h, -1, Vector3(-0.5 - 0.06 * sin(t * 1.4), 1.3, -0.24)))
	_person(s, 9, Vector3(1.55, 0, 1.0), -PI * 0.72, func(h: Humanoid, t: float) -> void:
		h.add_rotation(4, Vector3(6.0 * sin(t * TAU * 0.95), 0, 4))
		h.add_hips(Vector3(0.03 * sin(t * TAU * 0.95), 0, 0)))
	var notes: Array[Node3D] = []
	for i in 4:
		notes.append(_part(s.node, [["ball", Vector3(0.11, 0.085, 0.05), Vector3.ZERO, Color(["ff70c0", "2effd0", "ffd060", "19b5ff"][i])],
			["box", Vector3(0.02, 0.24, 0.02), Vector3(0.05, 0.12, 0), Color("ffffff")], ["box", Vector3(0.09, 0.05, 0.02), Vector3(0.09, 0.22, 0), Color("ffffff")]], 2.2))
	_holds(s, 0, [guitar])
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		speaker.scale = Vector3.ONE * (1.0 + 0.16 * maxf(0.0, sin(t * TAU * 1.9)))
		for i in notes.size():
			var u := fposmod(t * 0.42 + i * 0.25, 1.0)
			notes[i].position = Vector3(0.45 + 0.5 * u + 0.12 * sin(t * 3.0 + i), 1.5 + 1.5 * u, 0.1)
			notes[i].scale = Vector3.ONE * sin(u * PI)
	_birds(s, Vector3(-2.4, 0, 1.6))

## A courier drone: four rotors, a lit belly and, when it has one, a parcel on two lines.
func _drone(parent: Node3D, tone: Color) -> Dictionary:
	var rows: Array = [["box", Vector3(0.62, 0.22, 0.42), Vector3.ZERO, Color("e8e8ee")], ["box", Vector3(0.64, 0.07, 0.44), Vector3(0, -0.02, 0), tone]]
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.34, 0.34]:
			rows.append(["box", Vector3(0.3, 0.035, 0.035), Vector3(x * 0.66, 0.06, z * 0.8), DARK, Basis(Vector3.UP, -atan2(z, x))])
			rows.append(["cyl", Vector3(0.08, 0.1, 0.08), Vector3(x, 0.08, z), DARK])
	var body := _part(parent, rows)
	_part(body, [["box", Vector3(0.14, 0.05, 0.02), Vector3(0, 0.02, 0.22), tone], ["ball", Vector3(0.09, 0.06, 0.09), Vector3(0, -0.13, 0), Color("ffffff")]], 3.0)
	var rotors: Array[Node3D] = []
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.34, 0.34]:
			var r := _part(body, [["box", Vector3(0.44, 0.008, 0.045), Vector3.ZERO, Color("9aa0ac")]])
			r.position = Vector3(x, 0.15, z)
			rotors.append(r)
	var box := _part(body, [["box", Vector3(0.34, 0.24, 0.3), Vector3(0, -0.38, 0), Color("b08850")], ["box", Vector3(0.36, 0.05, 0.08), Vector3(0, -0.36, 0), Color("19b5ff")],
		["box", Vector3(0.01, 0.16, 0.01), Vector3(-0.13, -0.18, 0), DARK], ["box", Vector3(0.01, 0.16, 0.01), Vector3(0.13, -0.18, 0), DARK]])
	return {"body": body, "rotors": rotors, "box": box}

static func _spin(d: Dictionary, t: float) -> void:
	for i in (d.rotors as Array).size():
		(d.rotors[i] as Node3D).rotation.y = t * 31.0 + i * 1.7

## Diamond Plaza: a drone picks parcels off a pickup locker and takes them up and away, over and over.
func _courier(s: Dictionary) -> void:
	_box(s, Vector3(1.5, 1.5, 0.55), Vector3(0, 0.75, -0.2), Color("19384a"))
	for i in 3:
		for j in 3:
			_box(s, Vector3(0.42, 0.4, 0.02), Vector3(-0.46 + i * 0.46, 0.28 + j * 0.45, 0.09), Color("2a5a70"))
			_lit(s, Vector3(0.05, 0.05, 0.02), Vector3(-0.32 + i * 0.46, 0.4 + j * 0.45, 0.11), Color("7cff8a") if (i + j) % 3 else Color("ff5040"))
	_lit(s, Vector3(1.5, 0.05, 0.58), Vector3(0, 1.53, -0.2), Color("19b5ff"))
	_solid(s, Vector3(1.5, 1.55, 0.55), Vector3(0, 0.78, -0.2))
	_lamp(s, Vector3(0, 2.1, 0.5), Color("60c0ff"), 4.0)
	var d := _drone(s.node, Color("19b5ff"))
	s.tick = func(_c: Dictionary, t: float, _dt: float) -> void:
		var u := fposmod(t / 7.0, 1.0)
		var high := smoothstep(0.0, 0.3, absf(u - 0.5) - 0.1)
		var side := smoothstep(0.55, 1.0, u) - (1.0 - smoothstep(0.0, 0.45, u))
		(d.body as Node3D).position = Vector3(side * 3.6, 2.12 + high * 2.8 + 0.05 * sin(t * 5.0), -0.15)
		(d.body as Node3D).rotation = Vector3(0, 0, -side * 0.22)
		(d.box as Node3D).visible = u > 0.5
		_spin(d, t)
	_birds(s, Vector3(2.6, 0, 1.2))

## Razorback Yard: one crouched with a torch over a stripped hover frame, sparks everywhere; one swinging a hammer.
func _weld(s: Dictionary) -> void:
	for x: float in [-0.55, 0.55]:
		_box(s, Vector3(0.12, 0.5, 0.6), Vector3(x, 0.25, 0.15), DARK)
	_box(s, Vector3(1.7, 0.14, 0.14), Vector3(0, 0.58, 0.35), RUST)
	_box(s, Vector3(1.7, 0.14, 0.14), Vector3(0, 0.58, -0.05), RUST)
	for x: float in [-0.6, 0.0, 0.6]:
		_box(s, Vector3(0.1, 0.1, 0.55), Vector3(x, 0.6, 0.15), STEEL)
	_box(s, Vector3(0.5, 0.3, 0.45), Vector3(-0.45, 0.8, 0.15), Color("c86a20"))
	for x: float in [1.25, 1.55]:
		_box(s, Vector3(0.24, 0.95, 0.24), Vector3(x, 0.48, -0.55), Color("2a4a3a") if x < 1.4 else Color("8a2a20"), "cyl")
	_box(s, Vector3(0.45, 0.55, 0.4), Vector3(-1.55, 0.6, -0.1), DARK) # anvil on a stump
	_box(s, Vector3(0.62, 0.16, 0.24), Vector3(-1.55, 0.95, -0.1), STEEL)
	_lit(s, Vector3(0.3, 0.05, 0.1), Vector3(-1.55, 1.05, -0.1), Color("ff6a10"))
	_solid(s, Vector3(1.8, 0.7, 0.7), Vector3(0, 0.35, 0.15))
	_solid(s, Vector3(0.56, 0.95, 0.28), Vector3(1.4, 0.48, -0.55)) # the gas bottles
	_solid(s, Vector3(0.62, 1.03, 0.4), Vector3(-1.55, 0.52, -0.1)) # the anvil on its stump
	var arc := _lamp(s, Vector3(0.45, 1.0, 0.6), Color("a8d8ff"), 7.0, 3.0)
	var sparks := CPUParticles3D.new()
	sparks.amount = 46
	sparks.lifetime = 0.7
	sparks.explosiveness = 0.15
	sparks.position = Vector3(0.45, 0.68, 0.4)
	sparks.direction = Vector3(0, 0.6, 1)
	sparks.spread = 70.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 4.2
	sparks.gravity = Vector3(0, -9.8, 0)
	var bit := BoxMesh.new()
	bit.size = Vector3(0.018, 0.018, 0.09)
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(6.0, 3.6, 1.2)
	bit.material = Plain.tidy(hot)
	sparks.mesh = bit
	sparks.particle_flag_align_y = false
	sparks.visibility_range_end = 45.0
	(s.node as Node3D).add_child(sparks)
	var flare := _part(s.node, [["ball", Vector3(0.14, 0.14, 0.14), Vector3.ZERO, Color("e8f6ff")]], 7.0)
	flare.position = sparks.position
	_person(s, 4, Vector3(0.45, 0, -0.5), 0.0, func(h: Humanoid, t: float) -> void:
		_low(h, 0.42, 0.06, -0.16, 0.2)
		h.add_rotation(1, Vector3(-24, 0, 0))
		h.add_rotation(4, Vector3(-20, 0, 0))
		_hand(h, 1, Vector3(0.06 + 0.05 * sin(t * 1.7), 0.8, -0.66))
		_hand(h, -1, Vector3(-0.3, 0.68, -0.55)))
	var swing := func(t: float) -> float:
		var u := fposmod(t / 1.1, 1.0)
		return smoothstep(0.0, 0.7, u) * (1.0 - smoothstep(0.78, 0.9, u))
	_person(s, 6, Vector3(-1.55, 0, -0.75), 0.0, func(h: Humanoid, t: float) -> void:
		var up: float = swing.call(t)
		h.add_rotation(2, Vector3(-10.0 + 16.0 * up, -12.0 * up, 0))
		h.add_rotation(4, Vector3(-16, 0, 0))
		_hand(h, 1, Vector3(0.22, lerpf(1.12, 1.95, up), lerpf(-0.55, -0.1, up)), Vector3(1, -0.2, 0.3))
		_hand(h, -1, Vector3(-0.1, 1.05, -0.45)))
	var hammer := _part(s.node, [["cyl", Vector3(0.04, 0.42, 0.04), Vector3(0, 0.18, 0), WOOD], ["box", Vector3(0.11, 0.12, 0.24), Vector3(0, 0.4, 0), Color("9aa0ac")]])
	_holds(s, 1, [hammer])
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		var on := fposmod(t, 3.2) < 2.3
		sparks.emitting = on
		var flick := (0.6 + 0.4 * sin(t * 71.0) * sin(t * 23.0)) if on else 0.0
		arc.light_energy = 3.4 * flick
		flare.visible = flick > 0.2
		flare.scale = Vector3.ONE * (0.6 + flick)
		var up: float = swing.call(t)
		hammer.position = Vector3(-1.77, lerpf(1.12, 1.95, up), lerpf(-0.2, -0.65, up))
		hammer.rotation.x = lerpf(1.5, -0.6, up)

## Razorback Yard: a fire in an oil drum and two warming their hands at it.
func _fire(s: Dictionary) -> void:
	_box(s, Vector3(0.65, 0.9, 0.65), Vector3(0, 0.45, 0), RUST, "cyl")
	for y: float in [0.15, 0.6, 0.9]:
		_box(s, Vector3(0.69, 0.04, 0.69), Vector3(0, y, 0), DARK, "cyl")
	for i in 6:
		var a := TAU * i / 6.0
		_lit(s, Vector3(0.07, 0.14, 0.02), Vector3(sin(a) * 0.33, 0.38, cos(a) * 0.33), Color("ff7010"), "box", Basis(Vector3.UP, a))
	_box(s, Vector3(0.5, 0.35, 0.4), Vector3(1.6, 0.18, -0.4), WOOD)
	_solid(s, Vector3(0.65, 0.9, 0.65), Vector3(0, 0.45, 0))
	_solid(s, Vector3(0.5, 0.35, 0.4), Vector3(1.6, 0.18, -0.4))
	var glow := _lamp(s, Vector3(0, 1.5, 0), Color("ff8a30"), 6.5, 2.4)
	var flames: Array[Node3D] = []
	for i in 7:
		var f := _part(s.node, [["ball", Vector3(0.17, 0.5, 0.17), Vector3(0, 0.18, 0), Color("ff6a10") if i < 4 else Color("ffc030")]], 2.4)
		var a := TAU * i / 4.0
		f.position = Vector3(sin(a) * (0.16 if i < 4 else 0.07), 0.9, cos(a) * (0.16 if i < 4 else 0.07))
		flames.append(f)
	for k in 2:
		var side := -1.0 if k == 0 else 1.0
		_person(s, 2 + k * 9, Vector3(side * 0.85, 0, -0.1), -side * PI * 0.5, func(h: Humanoid, t: float) -> void:
			var rub := 0.05 * sin(t * 7.0 + side)
			h.add_rotation(1, Vector3(-10, 0, 0))
			h.add_rotation(4, Vector3(-6, 16.0 * sin(t * 0.6 + side * 2.0), 0))
			h.add_hips(Vector3(0.03 * sin(t * 1.3 + side), 0, 0))
			_hand(h, -1, Vector3(-0.1, 1.08 + rub, -0.46))
			_hand(h, 1, Vector3(0.1, 1.08 - rub, -0.46)))
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		for i in flames.size():
			var w := sin(t * (9.0 + i * 1.7) + i * 2.0)
			flames[i].scale = Vector3(1.0 - 0.15 * w, 0.8 + 0.45 * w + 0.2 * sin(t * 17.0 + i), 1.0 - 0.15 * w)
			flames[i].rotation.z = 0.22 * sin(t * 6.0 + i)
		glow.light_energy = 2.2 + 0.7 * sin(t * 11.0) * sin(t * 6.3)

## Chrome Heights: a lit doorstep, a doorman, and a gold drone that brings him a parcel.
func _parcel(s: Dictionary) -> void:
	_box(s, Vector3(1.9, 0.1, 0.9), Vector3(0, 0.05, -0.2), Color("24242c"))
	for x: float in [-0.95, 0.95]:
		_box(s, Vector3(0.12, 2.5, 0.12), Vector3(x, 1.25, -0.6), Color("d8a040"))
		_lit(s, Vector3(0.03, 2.2, 0.03), Vector3(x * 0.92, 1.2, -0.52), Color("ffdfa0"))
	_box(s, Vector3(2.15, 0.12, 0.7), Vector3(0, 2.55, -0.4), Color("16161c"))
	_lit(s, Vector3(1.7, 0.03, 0.4), Vector3(0, 2.48, -0.4), Color("ffe8c0"))
	_box(s, Vector3(0.34, 0.95, 0.3), Vector3(1.45, 0.48, 0), Color("24242c"))
	_lit(s, Vector3(0.36, 0.04, 0.32), Vector3(1.45, 0.97, 0), Color("ffc24a"))
	for x: float in [-0.95, 0.95]:
		_solid(s, Vector3(0.12, 2.5, 0.12), Vector3(x, 1.25, -0.6))
	_solid(s, Vector3(0.34, 0.97, 0.3), Vector3(1.45, 0.49, 0))
	_lamp(s, Vector3(0, 2.2, 0.2), Color("ffdca0"), 4.5, 1.6)
	var d := _drone(s.node, Color("ffc24a"))
	var held := _part(s.node, [["box", Vector3(0.34, 0.24, 0.3), Vector3.ZERO, Color("b08850")], ["box", Vector3(0.36, 0.05, 0.08), Vector3(0, 0.02, 0), Color("19b5ff")]])
	var reach := func(t: float) -> float:
		var u := fposmod(t / 8.0, 1.0)
		return smoothstep(0.25, 0.42, u) * (1.0 - smoothstep(0.75, 0.9, u))
	_person(s, 7, Vector3(0, 0.1, -0.25), 0.0, func(h: Humanoid, t: float) -> void:
		var r: float = reach.call(t)
		var u := fposmod(t / 8.0, 1.0)
		var up := r * (1.0 - smoothstep(0.55, 0.68, u))
		h.add_rotation(4, Vector3(18.0 * up, 0, 0))
		for side: int in [-1, 1]:
			_hand(h, side, Vector3(side * 0.2, lerpf(0.95, 1.75, up), lerpf(-0.08 if r < 0.05 else -0.34, -0.42, up))))
	_holds(s, 0, [held])
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		var u := fposmod(t / 8.0, 1.0)
		var away := 1.0 - smoothstep(0.0, 0.36, u) + smoothstep(0.55, 0.95, u)
		(d.body as Node3D).position = Vector3(away * 3.5, 2.2 + away * 2.4 + 0.05 * sin(t * 5.0), 0.2)
		(d.body as Node3D).rotation = Vector3(0, 0, (u - 0.45) * away * 0.4)
		(d.box as Node3D).visible = u < 0.42
		held.visible = u >= 0.42 and u < 0.92
		var down := smoothstep(0.55, 0.68, u)
		held.position = Vector3(0, lerpf(1.82, 1.05, down), lerpf(0.2, 0.1, down))
		_spin(d, t)

## Chrome Heights: a squat robot sweeping its round, brushes turning, an amber lamp winking.
func _sweeper(s: Dictionary) -> void:
	for x: float in [-1.7, 1.7]:
		_box(s, Vector3(0.22, 0.34, 0.22), Vector3(x, 0.17, -0.5), Color("d87010"), "cyl")
		_lit(s, Vector3(0.24, 0.05, 0.24), Vector3(x, 0.28, -0.5), Color("ffffff"), "cyl")
		_solid(s, Vector3(0.24, 0.34, 0.24), Vector3(x, 0.17, -0.5))
	_lamp(s, Vector3(0, 1.3, 0.4), Color("ffb040"), 3.5, 1.0)
	var bot := _part(s.node, [["cyl", Vector3(0.75, 0.34, 0.75), Vector3(0, 0.32, 0), Color("e8e8ee")], ["ball", Vector3(0.55, 0.4, 0.55), Vector3(0, 0.5, 0), Color("d87010")],
		["cyl", Vector3(0.78, 0.07, 0.78), Vector3(0, 0.2, 0), DARK], ["cyl", Vector3(0.04, 0.55, 0.04), Vector3(-0.18, 0.85, -0.1), DARK]])
	_stands(s, bot)
	_part(bot, [["box", Vector3(0.34, 0.07, 0.03), Vector3(0, 0.55, 0.27), Color("2effd0")]], 2.6)
	var wink := _part(bot, [["ball", Vector3(0.14, 0.11, 0.14), Vector3(-0.18, 1.14, -0.1), Color("ffa020")]], 4.0)
	var brushes: Array[Node3D] = []
	for x: float in [-0.34, 0.34]:
		var rows: Array = []
		for i in 6:
			rows.append(["box", Vector3(0.22, 0.04, 0.05), Vector3(cos(TAU * i / 6.0) * 0.12, 0, sin(TAU * i / 6.0) * 0.12), Color("5a9a4a"), Basis(Vector3.UP, -TAU * i / 6.0)])
		var b := _part(bot, rows)
		b.position = Vector3(x, 0.05, 0.3)
		brushes.append(b)
	s.tick = func(_c: Dictionary, t: float, _dt: float) -> void:
		var a := t * 0.7
		bot.position = Vector3(sin(a) * 1.15, 0, cos(a) * 0.35)
		bot.rotation.y = atan2(cos(a) * 1.15, -sin(a) * 0.35)
		for i in brushes.size():
			brushes[i].rotation.y = t * (12.0 if i == 0 else -12.0)
		wink.visible = fposmod(t, 0.8) < 0.4
	_birds(s, Vector3(2.8, 0, 0.8))

## A sitting cat, head and tail on nodes of their own: it watches him go by.
func _cat(parent: Node3D, at: Vector3, yaw: float, tone: Color) -> Dictionary:
	var cat := _part(parent, [["ball", Vector3(0.24, 0.3, 0.34), Vector3(0, 0.15, -0.02), tone], ["ball", Vector3(0.18, 0.24, 0.18), Vector3(0, 0.22, 0.08), tone],
		["cyl", Vector3(0.055, 0.22, 0.055), Vector3(-0.055, 0.11, 0.13), tone], ["cyl", Vector3(0.055, 0.22, 0.055), Vector3(0.055, 0.11, 0.13), tone]])
	cat.position = at
	cat.rotation.y = yaw
	cat.scale = Vector3.ONE * 1.35
	var head := _part(cat, [["ball", Vector3(0.19, 0.17, 0.17), Vector3.ZERO, tone], ["box", Vector3(0.055, 0.09, 0.03), Vector3(-0.055, 0.095, 0), tone, Basis(Vector3.BACK, 0.35)],
		["box", Vector3(0.055, 0.09, 0.03), Vector3(0.055, 0.095, 0), tone, Basis(Vector3.BACK, -0.35)]])
	_part(head, [["ball", Vector3(0.035, 0.028, 0.02), Vector3(-0.04, 0.01, 0.082), Color("c8ff60")], ["ball", Vector3(0.035, 0.028, 0.02), Vector3(0.04, 0.01, 0.082), Color("c8ff60")]], 2.2)
	head.position = Vector3(0, 0.39, 0.12)
	var tail: Array[Node3D] = []
	var from: Node3D = cat
	for i in 4:
		var link := _part(from, [["ball", Vector3(0.055, 0.055, 0.17), Vector3(0, 0, -0.065), tone]])
		link.position = Vector3(0, 0.08, -0.15) if i == 0 else Vector3(0, 0, -0.12)
		tail.append(link)
		from = link
	return {"root": cat, "head": head, "tail": tail}

func _stir_cat(cat: Dictionary, t: float, seed_: float) -> void:
	for i in 4:
		var link: Node3D = cat.tail[i]
		link.rotation = Vector3(0.12 * i, 0.45 * sin(t * 2.4 + seed_ - i * 0.8), 0)
	var head: Node3D = cat.head
	var cam := get_viewport().get_camera_3d()
	if cam:
		var to: Vector3 = (cat.root as Node3D).to_local(cam.global_position)
		head.rotation.y = lerp_angle(head.rotation.y, clampf(atan2(to.x, to.z), -1.3, 1.3), 0.12)

## The Cut: two lines of washing on poles (it answers the wind he makes), a tub, a woman pegging out, two cats.
func _washing(s: Dictionary) -> void:
	for x: float in [-1.7, 1.7]:
		_rod(s, Vector3(x, 0, -0.2), Vector3(x, 2.55, -0.2), 0.07, STEEL)
		_box(s, Vector3(0.5, 0.05, 0.05), Vector3(x, 2.5, -0.2), STEEL, "box", Basis(Vector3.UP, PI / 2))
	for z: float in [-0.42, 0.02]:
		_rod(s, Vector3(-1.7, 2.5, z), Vector3(1.7, 2.5, z), 0.012, Color("c8c8c0"))
	_box(s, Vector3(0.6, 0.3, 0.6), Vector3(0.95, 0.15, 0.45), Color("3a6aa8"), "cyl")
	_box(s, Vector3(0.45, 0.14, 0.45), Vector3(0.95, 0.33, 0.45), Color("e8dcc0"), "ball")
	_box(s, Vector3(0.6, 0.6, 0.55), Vector3(-1.2, 0.3, 0.45), WOOD)
	_solid(s, Vector3(0.6, 0.6, 0.55), Vector3(-1.2, 0.3, 0.45))
	_solid(s, Vector3(0.6, 0.4, 0.6), Vector3(0.95, 0.2, 0.45)) # the tub
	for x: float in [-1.7, 1.7]:
		_solid(s, Vector3(0.1, 2.55, 0.1), Vector3(x, 1.28, -0.2))
	_lit(s, Vector3(3.2, 0.025, 0.025), Vector3(0, 2.62, -0.2), Color("8dffc4"))
	_lamp(s, Vector3(0, 2.4, 0.7), Color("b8ffe0"), 4.5, 1.3)
	var cloth := MultiMesh.new()
	cloth.transform_format = MultiMesh.TRANSFORM_3D
	cloth.use_colors = true
	cloth.mesh = _sheet()
	# [x, z, garment, colour]: shirts with their sleeves out, trousers by the waist, towels and a sheet
	var rows: Array = []
	for g: Array in [[-1.35, -0.42, "shirt", "d8d4c4"], [-0.6, -0.42, "legs", "4a6a9a"], [0.25, -0.42, "shirt", "a8342a"], [1.15, -0.42, "sheet", "c8d0c0"],
			[-1.15, 0.02, "towel", "2a8a7a"], [-0.35, 0.02, "shirt", "e0b040"]]:
		var tone := Color(g[3] as String)
		var at := Vector3(g[0], 2.49, g[1])
		match str(g[2]):
			"shirt":
				rows.append([at, 0.4, 0.66, tone])
				for side: float in [-1.0, 1.0]:
					rows.append([at + Vector3(side * 0.28, 0, 0.001), 0.17, 0.3, tone.darkened(0.12)])
			"legs":
				rows.append([at, 0.42, 0.22, tone])
				for side: float in [-1.0, 1.0]:
					rows.append([at + Vector3(side * 0.12, -0.19, 0.001), 0.18, 0.76, tone])
			"sheet":
				rows.append([at, 0.82, 1.15, tone])
			_:
				rows.append([at, 0.34, 0.62, tone])
				rows.append([at + Vector3(0, -0.44, 0.004), 0.34, 0.08, Color("e8e0c8")])
	cloth.instance_count = rows.size()
	for i in rows.size():
		var r: Array = rows[i]
		cloth.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(r[1], r[2], 1.0)), r[0]))
		cloth.set_instance_color(i, r[3])
	var line := MultiMeshInstance3D.new()
	line.name = "Washing"
	line.multimesh = cloth
	line.material_override = _life._signs.material("vcloth")
	line.visibility_range_end = SEEN
	(s.node as Node3D).add_child(line)
	var cats := [_cat(s.node, Vector3(-1.2, 0.6, 0.5), 0.15, Color("c8782a")), _cat(s.node, Vector3(1.7, 0.0, 0.55), -0.6, Color("d8d4cc"))]
	for c: Dictionary in cats:
		_stands(s, c.root)
	_person(s, 10, Vector3(0.45, 0, 0.3), PI * 0.92, func(h: Humanoid, t: float) -> void:
		var up := smoothstep(0.1, 0.35, fposmod(t / 4.0, 1.0)) * (1.0 - smoothstep(0.65, 0.9, fposmod(t / 4.0, 1.0)))
		h.add_rotation(1, Vector3(lerpf(-28.0, 4.0, up), 0, 0))
		h.add_rotation(4, Vector3(14.0 * up, 0, 0))
		for side: int in [-1, 1]:
			_hand(h, side, Vector3(side * 0.2, lerpf(0.75, 1.92, up), lerpf(-0.45, -0.38, up))))
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		for i in cats.size():
			_stir_cat(cats[i], t, i * 2.3)
	_birds(s, Vector3(-2.8, 0, 1.4))

## A hanging cloth, a metre by a metre, hung from its top edge: the flutter shader's UV.y is 0 there.
func _sheet() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for j in 4:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(Vector2(c.x, (j + c.y) / 4.0))
			st.add_vertex(Vector3(c.x - 0.5, -(j + c.y) / 4.0, 0))
	return st.commit()

## The Cut: somebody fishing down an open drain hatch from a crate, the rod nodding, and a cat that has seen this before.
func _angler(s: Dictionary) -> void:
	_box(s, Vector3(0.55, 0.45, 0.5), Vector3(0, 0.23, -0.1), WOOD)
	_box(s, Vector3(0.34, 0.32, 0.34), Vector3(-0.8, 0.16, 0.15), Color("5a6a70"), "cyl")
	for i in 3:
		_box(s, Vector3(0.07, 0.07, 0.22), Vector3(-0.86 + i * 0.06, 0.34, 0.15), Color("a8c8d8"), "ball", Basis(Vector3.UP, i * 0.9))
	_box(s, Vector3(0.18, 0.26, 0.18), Vector3(0.75, 0.13, -0.3), DARK, "cyl")
	_lit(s, Vector3(0.14, 0.17, 0.14), Vector3(0.75, 0.34, -0.3), Color("ffc060"), "cyl")
	_solid(s, Vector3(0.55, 0.45, 0.5), Vector3(0, 0.23, -0.1))
	_solid(s, Vector3(0.36, 0.36, 0.36), Vector3(-0.8, 0.18, 0.15)) # the bucket
	_solid(s, Vector3(0.2, 0.45, 0.2), Vector3(0.75, 0.22, -0.3)) # the lantern on its tin
	_lamp(s, Vector3(0.75, 0.8, -0.1), Color("ffc060"), 4.0, 1.6)
	# the hatch: its rim, the green water down there, the lid laid aside
	for side: float in [-1.0, 1.0]:
		_box(s, Vector3(1.0, 0.07, 0.09), Vector3(0.1, 0.035, 1.46 + side * 0.45), Color("b89020"))
		_box(s, Vector3(0.09, 0.07, 0.82), Vector3(0.1 + side * 0.455, 0.035, 1.46), Color("b89020"))
	_lit(s, Vector3(0.82, 0.015, 0.82), Vector3(0.1, 0.012, 1.46), Color("0e4a3c"))
	_box(s, Vector3(0.82, 0.05, 0.82), Vector3(1.15, 0.03, 1.2), STEEL, "box", Basis(Vector3.UP, 0.3))
	var rod := _part(s.node, [["cyl", Vector3(0.03, 1.4, 0.03), Vector3(0, 0.7, 0), Color("c8a060")]])
	rod.position = Vector3(0.1, 0.9, 0.25)
	var cord := _part(s.node, [["cyl", Vector3(0.008, 1.0, 0.008), Vector3(0, -0.5, 0), Color("e8e8e0")]], 1.0)
	var float_ := _part(s.node, [["ball", Vector3(0.11, 0.14, 0.11), Vector3.ZERO, Color("ff3030")]], 1.6)
	var cat := _cat(s.node, Vector3(-0.6, 0, 0.55), 0.5, Color("2a2a30"))
	_stands(s, cat.root)
	_person(s, 12, Vector3(0, 0, -0.15), 0.0, func(h: Humanoid, t: float) -> void:
		_low(h, 0.44, 0.1, -0.4, 0.2)
		var tug := maxf(0.0, sin(t * 0.9)) * sin(t * 9.0) * 0.04
		h.add_rotation(1, Vector3(-6, 0, 0))
		h.add_rotation(4, Vector3(-6, 18.0 * sin(t * 0.35), 0))
		_hand(h, 1, Vector3(0.12, 0.96 + tug, -0.42))
		_hand(h, -1, Vector3(-0.02, 0.86, -0.3)))
	_holds(s, 0, [rod, cord, float_])
	s.tick = func(c: Dictionary, t: float, dt: float) -> void:
		_pose_all(c, dt)
		var tug := maxf(0.0, sin(t * 0.9)) * sin(t * 9.0)
		rod.rotation.x = 1.05 + 0.08 * sin(t * 1.3) - 0.1 * tug
		var tip := rod.position + rod.basis.y * 1.4
		float_.position = Vector3(tip.x, 0.09 + 0.04 * sin(t * 2.6) + 0.1 * maxf(0.0, tug), tip.z)
		cord.position = tip
		cord.scale.y = tip.y - float_.position.y
		_stir_cat(cat, t, 1.0)
