class_name CityLife
extends Node3D
## What moves when you ride past: cloth, litter, steam and puddles answer the rider's wake, pigeons take off ahead of him.
## The people and machines at work beside the routes are street_life.gd.
## Everything but the birds is moved in shaders from one short trail of where he has been, so it costs a few uniforms a frame.

const SignKit := preload("res://world/signs.gd")
const StreetLifeT := preload("res://world/street_life.gd")
const TRAIL := 10 ## must match WAKE in signs.gd
const STEP := 0.18 ## seconds between trail points
const FLOCK := 9
const BIRD := 1.35 ## size: at riding speed a life-size pigeon was a speck
const SCARE := 9.0 ## metres
const AWAY := 6.5 ## seconds in the air

var _signs: SignKit
var _rng := RandomNumberGenerator.new()
var _game: Node
var _trail: Array[Vector4] = []
var _since := 0.0
var _forced := 0 ## frames a test has steered the rider for
var _pos := Vector3(0, -99, 0)
var _vel := Vector3.ZERO
var _papers: Array[Transform3D] = []
var _paper_tint: PackedColorArray = []
var _columns: Array[Transform3D] = []
var _column_tint: PackedColorArray = []
var flocks: Array[Dictionary] = [] ## home, t (< 0 on the ground), from, seeds
var _birds: MultiMesh
var street: Node3D ## the ten scenes
var _time := 0.0

func _init(signs: SignKit) -> void:
	_signs = signs
	name = "CityLife"
	_rng.seed = 404
	for i in TRAIL:
		_trail.append(Vector4(0, -99, 0, 0))

# ------------------------------------------------------------------ building

## Litter around p, along dir.
func litter(p: Vector3, dir: Vector3, n: int, wide := 0.7, long := 2.5) -> void:
	var side := dir.cross(Vector3.UP)
	for i in n:
		var at := p + dir * _rng.randfn(0.0, long * 0.5) + side * _rng.randf_range(-wide, wide)
		var size := _rng.randf_range(0.12, 0.23)
		_papers.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(Vector3(size, 1.0, size * _rng.randf_range(0.6, 1.4))), at + Vector3(0, 0.02, 0)))
		_paper_tint.append(Color(["d8d4c4", "b8b4a4", "c8a878", "9ab0b8", "c07a5a", "8a8880"][_rng.randi() % 6]))

## A column of steam standing at p.
func steam(p: Vector3, wide := 1.7, tall := 3.4, tint := Color(0.55, 0.62, 0.72, 0.36)) -> void:
	_columns.append(Transform3D(Basis.from_scale(Vector3(wide, tall, wide)), p))
	_column_tint.append(tint)

func flock(home: Vector3) -> void:
	var seeds: Array[Vector3] = []
	for i in FLOCK:
		seeds.append(Vector3(_rng.randfn(0.0, 1.5), _rng.randf(), _rng.randfn(0.0, 1.1)))
	flocks.append({"home": home, "t": -1.0, "away": Vector3.FORWARD, "seeds": seeds})

func commit() -> void:
	street = StreetLifeT.new(self) # first: the scenes add their steam and their birds
	street.build()
	add_child(street)
	street.cast_all() # behind the loading screen: nothing new is made under the city once play or the film runs
	_many(_papers, _paper_tint, _sheet(), "paper", "Litter")
	_many(_columns, _column_tint, _column(), "steam", "Steam")
	_papers.clear()
	_columns.clear()
	_birds = MultiMesh.new()
	_birds.transform_format = MultiMesh.TRANSFORM_3D
	_birds.use_custom_data = true
	_birds.mesh = _bird()
	_birds.instance_count = flocks.size() * FLOCK
	var node := MultiMeshInstance3D.new()
	node.name = "Birds"
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # they move every frame, not every physics step
	node.multimesh = _birds
	node.material_override = _signs.material("bird")
	node.custom_aabb = AABB(Vector3(-170, -8, -170), Vector3(340, 60, 340))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	for i in flocks.size():
		_place(i)

func _many(list: Array[Transform3D], tint: PackedColorArray, mesh: Mesh, id: String, label: String) -> void:
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i])
		mm.set_instance_color(i, tint[i])
	var node := MultiMeshInstance3D.new()
	node.name = label
	node.multimesh = mm
	node.material_override = _signs.material(id)
	node.custom_aabb = AABB(Vector3(-170, -8, -170), Vector3(340, 40, 340))
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _mesh(v: PackedVector3Array, uv: PackedVector2Array) -> ArrayMesh:
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	var n := PackedVector3Array()
	n.resize(v.size())
	n.fill(Vector3.UP)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Two halves with a crease, so it flutters like paper.
func _sheet() -> Mesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for half: float in [-0.5, 0.0]:
		for c: Vector2 in [Vector2(0, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(0, -0.5), Vector2(0.5, 0.5), Vector2(0, 0.5)]:
			v.append(Vector3(half + c.x, 0, c.y))
			uv.append(Vector2(half + c.x + 0.5, c.y + 0.5))
	return _mesh(v, uv)

func _column() -> Mesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in 4:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			v.append(Vector3(c.x - 0.5, (i + c.y) / 4.0, 0))
			uv.append(Vector2(c.x, 1.0 - (i + c.y) / 4.0))
	return _mesh(v, uv)

## A bird of ten triangles: x is the span, -z the beak. UV.x is how far out on the wing a point is.
func _bird() -> Mesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	for s: float in [-1.0, 1.0]:
		var side: Array[Vector3] = [Vector3(0, 0.05, -0.2), Vector3(s * 0.07, 0, -0.04), Vector3(0, 0.03, 0.2), Vector3(0, -0.05, 0.0)]
		for t: Array in [[0, 1, 2], [0, 3, 1], [1, 3, 2]]:
			for k: int in t:
				v.append(side[k])
				uv.append(Vector2.ZERO)
		for t: Array in [[Vector3(s * 0.05, 0.02, -0.08), Vector3(s * 0.24, 0.02, -0.11), Vector3(s * 0.05, 0.02, 0.09)], [Vector3(s * 0.24, 0.02, -0.11), Vector3(s * 0.42, 0.02, 0.05), Vector3(s * 0.05, 0.02, 0.09)]]:
			for q: Vector3 in t:
				v.append(q)
				uv.append(Vector2(absf(q.x) / 0.42, 0.0))
	return _mesh(v, uv)

# ------------------------------------------------------------------ running

## Lets a test or a camera flight stand in for the rider.
func rider_at(p: Vector3, v: Vector3) -> void:
	_forced = 3
	_pos = p
	_vel = v

func _process(delta: float) -> void:
	_time += delta
	if _forced > 0:
		_forced -= 1
	else:
		if _game == null:
			_game = get_node_or_null("/root/G")
		var hero: Node3D = _game.get("player") if _game != null else null
		if is_instance_valid(hero):
			_vel = (hero.global_position - _pos) / maxf(delta, 0.001)
			_pos = hero.global_position
			if _vel.length() > 60.0:
				_vel = Vector3.ZERO # moved by a restart, not by riding
	_push_trail(delta)
	for i in flocks.size():
		_fly(i, delta)

func _push_trail(delta: float) -> void:
	_since += delta
	if _since >= STEP:
		_since = fmod(_since, STEP)
		_trail.pop_back()
		_trail.push_front(Vector4(_pos.x, _pos.y, _pos.z, 0))
	var force := clampf(_vel.length() / 11.0, 0.0, 1.3)
	_trail[0] = Vector4(_pos.x, _pos.y, _pos.z, force)
	var wake := PackedVector4Array()
	for i in TRAIL:
		var w := _trail[i]
		if i > 0:
			w.w = maxf(0.0, w.w - delta * 0.55)
			_trail[i] = w
		if i == 1 and w.w == 0.0:
			w.w = force
			_trail[1] = w
		wake.append(w)
	for id: String in ["vcloth", "paper", "steam", "puddle"]:
		var m := _signs.material(id) as ShaderMaterial
		m.set_shader_parameter("wake", wake)

func _fly(i: int, delta: float) -> void:
	var f := flocks[i]
	var home: Vector3 = f.home
	var t: float = f.t
	if t < 0.0:
		var ahead := _pos + _vel * 0.25
		if home.distance_squared_to(ahead) > SCARE * SCARE or _vel.length_squared() < 4.0:
			return
		t = 0.0
		var away := (home - _pos) * Vector3(1, 0, 1)
		f.away = (away.normalized() + _vel.normalized() * 0.9).normalized()
	else:
		t += delta
		# they come down again once he has gone
		if t > AWAY and home.distance_squared_to(_pos) < 900.0:
			t = AWAY
		if t > AWAY * 2.0:
			t = -1.0
	f.t = t
	_place(i)

func _place(i: int) -> void:
	var f := flocks[i]
	var t: float = f.t
	var home: Vector3 = f.home
	var away: Vector3 = f.away
	var side := away.cross(Vector3.UP)
	for k in FLOCK:
		var s: Vector3 = (f.seeds as Array)[k]
		var rest := home + Vector3(s.x, 0.09, s.z)
		var xf := Transform3D(Basis(Vector3.UP, s.y * TAU), rest)
		var flap := 0.0
		var late := t - s.y * 0.28
		if t >= 0.0 and late > 0.0:
			var now := _path(rest, away, side, s, late)
			var soon := _path(rest, away, side, s, late + 0.05)
			var way := soon - now
			xf = Transform3D(Basis.looking_at(way.normalized() if way.length() > 0.001 else away, Vector3.UP), now)
			flap = 1.0 if late < 1.6 or fmod(late + s.y, 1.4) < 0.8 else 0.25
		_birds.set_instance_transform(i * FLOCK + k, xf.scaled_local(Vector3.ONE * BIRD))
		_birds.set_instance_custom_data(i * FLOCK + k, Color(flap, s.y, 0, 0))

## Up and out, one wide turn over the roofs, and home on the way back.
func _path(rest: Vector3, away: Vector3, side: Vector3, s: Vector3, t: float) -> Vector3:
	var u := minf(t, AWAY * 2.0 - t - 0.28)
	u = maxf(u, 0.0)
	var out := 22.0 * (1.0 - exp(-u * 0.55))
	var bend := signf(s.x) * (4.0 + s.y * 7.0) * smoothstep(0.4, 5.0, u)
	var up := 15.0 * smoothstep(0.0, 4.5, u) + minf(u, 0.7) * 1.6
	return rest + away * out + side * (bend + s.x * minf(u, 2.0)) + Vector3(0, up + sin(t * 3.0 + s.y * 9.0) * 0.25 * minf(u, 1.0), 0)
