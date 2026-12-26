extends Node3D
## What the fight itself brings onto the terrace besides what can be skated: the cables that feed him, and the crowd
## barrier at the leash ring, so that what throws the skater back can be seen. His limo goes through it and it stays down.

const Park := preload("res://world/parks/arena.gd")
const Plain := preload("res://look/plain.gd")
const U := preload("ai_util.gd")
const CABLE := preload("shaders/cable.gdshader")
const RING := 17.45 ## the barrier: just outside where the skater is turned back
const PIECE := 2.3 ## one length of it
## Ways in, degrees: the steps to the south and the four corner ramps.
const GAPS: PackedFloat32Array = [90.0, -42.0, -138.0, 34.0, 146.0]
const GAP := 9.0

var _center := Vector3.ZERO
var _cables: Array = [] ## one list of meshes per coupling
var _fence: MultiMesh
var _fence_at: Array[Transform3D] = []
var _down: PackedFloat32Array = [] ## per piece: 0 standing, over that falling and then flat
var _falling := 0

static var _cable_mat: ShaderMaterial
static var _fence_mesh: ArrayMesh


func build(center: Vector3, couplings: PackedVector3Array) -> void:
	_center = center
	for i in couplings.size():
		var meshes: Array[MeshInstance3D] = []
		var end := couplings[i] - center
		end.y = 0.0
		# the two nearest junctions feed it
		var feeds: Array = Array(Park.FEEDS)
		feeds.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_squared_to(end) < b.distance_squared_to(end))
		for f in 2 if i < 2 else 1:
			var from: Vector3 = feeds[f]
			if i == 1:
				from = Park.FEEDS[2 + f] # the southern rail: one from each side
			meshes.append(_cable(_way(from, end, 1.0 if f == 0 else -1.0)))
		_cables.append(meshes)
	_build_fence()


## Along the floor from a junction to a coupling, in an easy snake.
func _way(from: Vector3, to: Vector3, hand: float) -> PackedVector3Array:
	var mid := from.lerp(to, 0.5)
	mid = (mid * (1.0 + 0.16 * hand)).limit_length(16.6)
	var pts := PackedVector3Array()
	var start := from * (1.0 - 0.55 / maxf(from.length(), 1.0))
	for i in 25:
		var t := i / 24.0
		var p := start.bezier_interpolate(start.lerp(mid, 0.8), to.lerp(mid, 0.8), to, t)
		var along := (to - start).normalized()
		p += along.cross(Vector3.UP) * sin(t * PI * 4.0) * 0.28 * sin(t * PI) * hand
		pts.append(_center + p + Vector3.UP * 0.02)
	return pts


func _cable(pts: PackedVector3Array) -> MeshInstance3D:
	if _cable_mat == null:
		_cable_mat = ShaderMaterial.new()
		_cable_mat.shader = CABLE
	const WIDE := 0.13
	const SIDES := 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var run := 0.0
	var rows: Array = []
	for i in pts.size():
		var d := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var side := d.cross(Vector3.UP).normalized()
		if i > 0:
			run += pts[i].distance_to(pts[i - 1])
		var row: Array = []
		for k in SIDES + 1:
			var a := PI * k / SIDES # half a tube: the rest is under the floor
			var n := side * cos(a) + Vector3.UP * sin(a)
			row.append([pts[i] + side * cos(a) * WIDE + Vector3.UP * sin(a) * WIDE * 0.85, n, Vector2(run, float(k) / SIDES)])
		rows.append(row)
	for i in rows.size() - 1:
		for k in SIDES:
			for v: Array in [rows[i][k], rows[i + 1][k + 1], rows[i + 1][k], rows[i][k], rows[i][k + 1], rows[i + 1][k + 1]]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	var mi := U.mesh_node(st.commit(), _cable_mat, self)
	mi.top_level = true
	return mi


## The coupling is cut (or all of them are): its cables go dead.
func dead(i: int, spit: bool = true) -> void:
	if i >= _cables.size():
		return
	for m: MeshInstance3D in _cables[i]:
		m.set_instance_shader_parameter("live", 0.0)
		if spit:
			U.burst(m.mesh.get_aabb().get_center() + Vector3.UP * 0.2, "ricochet")


# --- the barrier ----------------------------------------------------------------

func _build_fence() -> void:
	if _fence_mesh == null:
		_fence_mesh = _piece()
	var count := int(TAU * RING / PIECE)
	for i in count:
		var deg := rad_to_deg(TAU * i / count)
		if Array(GAPS).any(func(g: float) -> bool: return absf(wrapf(deg - g, -180.0, 180.0)) < GAP):
			continue
		var a := deg_to_rad(deg)
		var out := Vector3(cos(a), 0, sin(a))
		_fence_at.append(Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), _center + out * RING))
	_fence = MultiMesh.new()
	_fence.transform_format = MultiMesh.TRANSFORM_3D
	_fence.mesh = _fence_mesh
	_fence.instance_count = _fence_at.size()
	_down.resize(_fence_at.size())
	for i in _fence_at.size():
		_fence.set_instance_transform(i, _fence_at[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _fence
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	add_child(mi)


## A steel crowd barrier: two rails of tube would pass for something to grind, so flat bar, uprights, splayed feet
## and a cloth of his wine colour with a thin gold hem. Local +Z is outward.
static func _piece() -> ArrayMesh:
	var steel := SurfaceTool.new()
	var cloth := SurfaceTool.new()
	var gold := SurfaceTool.new()
	var bar := func(to: SurfaceTool, at: Vector3, size: Vector3) -> void:
		to.append_from(U.box(size), 0, Transform3D(Basis.IDENTITY, at))
	var half := PIECE * 0.5 - 0.07
	for y: float in [0.22, 1.06]:
		bar.call(steel, Vector3(0, y, 0), Vector3(half * 2.0, 0.06, 0.05))
	for i in 11:
		var x := lerpf(-half, half, i / 10.0)
		bar.call(steel, Vector3(x, 0.64, 0), Vector3(0.05 if i % 10 == 0 else 0.028, 0.86, 0.04))
	for x: float in [-half + 0.1, half - 0.1]:
		bar.call(steel, Vector3(x, 0.03, 0), Vector3(0.07, 0.06, 0.66))
		bar.call(steel, Vector3(x, 0.13, 0), Vector3(0.05, 0.2, 0.05))
	bar.call(cloth, Vector3(0, 0.74, -0.04), Vector3(half * 1.84, 0.46, 0.012))
	bar.call(gold, Vector3(0, 0.99, -0.05), Vector3(half * 1.84, 0.03, 0.012))
	bar.call(gold, Vector3(0, 0.5, -0.05), Vector3(half * 1.84, 0.02, 0.012))
	for s: float in [-1.0, 1.0]: # his initial
		var arm := U.box(Vector3(0.055, 0.34, 0.012))
		gold.append_from(arm, 0, Transform3D(Basis(Vector3.BACK, -s * 0.42), Vector3(s * 0.075, 0.74, -0.052)))
	var mesh := ArrayMesh.new()
	for part: Array in [[steel, Color(0.2, 0.22, 0.26), 0.8, 0.42], [cloth, Color(0.13, 0.008, 0.03), 0.0, 0.85], [gold, Color(0.6, 0.42, 0.12), 0.75, 0.34]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = part[1]
		m.metallic = part[2]
		m.roughness = part[3]
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER # near the lens it gives way: the skater is behind it
		m.distance_fade_min_distance = 7.5
		m.distance_fade_max_distance = 11.0
		if part[2] == 0.75: # the gold hem and his initial hold their own against the night: the edge of the ring reads
			m.emission_enabled = true
			m.emission = Color(0.6, 0.38, 0.08)
			m.emission_energy_multiplier = 0.55
		(part[0] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, Plain.tidy(m))
	return mesh


## Something heavy at `at` going `way`: the lengths it touches go over, and stay there.
func smash(at: Vector3, way: Vector3, reach: float = 2.2) -> void:
	for i in _fence_at.size():
		if _down[i] == 0.0 and Vector2(_fence_at[i].origin.x - at.x, _fence_at[i].origin.z - at.z).length() < reach:
			_down[i] = 0.001 if _fence_at[i].basis.z.dot(way) > 0.0 else -0.001
			_falling += 1
			U.burst(_fence_at[i].origin + Vector3.UP * 0.6, "smash")
			U.sfx_at("break_metal", _fence_at[i].origin, -2.0, 1.2)


func _process(delta: float) -> void:
	if _falling == 0:
		return
	for i in _down.size():
		var k := absf(_down[i])
		if k == 0.0 or k >= 1.0:
			continue
		k = minf(1.0, k + delta * 2.6)
		var hand := signf(_down[i])
		_down[i] = k * hand
		var lie := _fence_at[i]
		lie.basis = lie.basis * Basis(Vector3.RIGHT, hand * 1.45 * k * k)
		lie.origin += _fence_at[i].basis.z * hand * 0.35 * k
		_fence.set_instance_transform(i, lie)
		if k >= 1.0:
			_falling -= 1
