extends RefCounted
## What makes a parked shell a car: its baked wheels cut out and real ones put in, somebody behind the glass, spray off
## the back tyres and headlights that show the rain. Everything is built once per type and shared.

const Plain := preload("res://look/plain.gd")

## x of the tyre's middle, z of the front and rear axle (front is -z), radius, width
const WHEELS := {"car_muscle": [0.905, -1.33, 1.36, 0.365, 0.3], "car_van": [0.96, -1.67, 1.65, 0.515, 0.5], "car_cop": [0.975, -1.45, 1.6, 0.43, 0.3],
	"car_lux": [0.855, -2.24, 1.62, 0.36, 0.23]}
## Windscreen [half width, bottom, top] and side window [front z, rear z, bottom, top] of each model
const GLASS := {"car_muscle": [[0.62, 0.99, 1.17], [-0.2, 0.55, 0.99, 1.17]], "car_van": [[0.8, 1.57, 1.95], [-1.62, -0.92, 1.58, 1.92]],
	"car_cop": [[0.6, 1.17, 1.44], [-0.6, 0.15, 1.2, 1.38]], "car_lux": [[0.64, 1.3, 1.55], [-0.66, 0.08, 1.24, 1.5]]}

static var _cache: Dictionary = {}

## The model's mesh without the wheels baked into it; the same resource for every car of a type.
static func strip(t: String, mi: MeshInstance3D, to_car: Transform3D) -> void:
	var key := "body" + t
	if not _cache.has(key):
		var w: Array = WHEELS[t]
		var out := ImporterMesh.new()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var gone := PackedByteArray()
			gone.resize(v.size())
			for i in v.size():
				var p := to_car * v[i]
				if absf(absf(p.x) - float(w[0])) < float(w[4]) * 0.5 + 0.05:
					var r: float = float(w[3]) + 0.02
					for z: float in [w[1], w[2]]:
						if Vector2(p.z - z, p.y - float(w[3])).length() < r:
							gone[i] = 1
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var keep := PackedInt32Array()
			for i in range(0, idx.size(), 3):
				if not (gone[idx[i]] and gone[idx[i + 1]] and gone[idx[i + 2]]):
					keep.append(idx[i])
					keep.append(idx[i + 1])
					keep.append(idx[i + 2])
			arr[Mesh.ARRAY_INDEX] = keep
			out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mi.mesh.surface_get_material(s))
		out.generate_lods(25.0, 60.0, [])
		_cache[key] = out.get_mesh()
	mi.mesh = _cache[key]

static func _shader(id: String, code: String) -> ShaderMaterial:
	if not _cache.has(id):
		var sh := Shader.new()
		sh.code = code
		var m := ShaderMaterial.new()
		m.shader = sh
		_cache[id] = m
	return _cache[id]

# ------------------------------------------------------------------ wheels

static func _put(st: SurfaceTool, mesh: PrimitiveMesh, xf: Transform3D, color: Color) -> void:
	var arr := mesh.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	st.set_color(color)
	for k: int in arr[Mesh.ARRAY_INDEX] as PackedInt32Array:
		st.set_normal((xf.basis * n[k]).normalized())
		st.add_vertex(xf * v[k])

static func _disc(radius: float, width: float, segments := 14) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = width
	c.radial_segments = segments
	c.rings = 0
	return c

## One wheel, its axle along x: tyre, rim, five spokes and a hub, so that it can be seen to turn.
static func wheel(t: String) -> ArrayMesh:
	var key := "wheel" + t
	if not _cache.has(key):
		var w: Array = WHEELS[t]
		var r: float = w[3]
		var wide: float = w[4]
		var lie := Basis(Vector3.BACK, PI * 0.5)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_put(st, _disc(r, wide, 18), Transform3D(lie, Vector3.ZERO), Color(0.012, 0.012, 0.016))
		_put(st, _disc(r * 0.66, wide + 0.012), Transform3D(lie, Vector3.ZERO), Color(0.32, 0.34, 0.38))
		_put(st, _disc(r * 0.52, wide + 0.02), Transform3D(lie, Vector3.ZERO), Color(0.02, 0.022, 0.03))
		var bar := BoxMesh.new()
		bar.size = Vector3(wide + 0.04, r * 0.6, r * 0.13)
		for i in 5:
			var turn := Basis(Vector3.RIGHT, TAU * i / 5.0)
			_put(st, bar, Transform3D(turn, turn * Vector3(0, r * 0.3, 0)), Color(0.62, 0.65, 0.72))
		_put(st, _disc(r * 0.17, wide + 0.06, 8), Transform3D(lie, Vector3.ZERO), Color(0.75, 0.78, 0.84))
		var mesh := st.commit()
		var paint := _shader("wheelpaint", "shader_type spatial;\nvoid fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.32; METALLIC = 0.45; EMISSION = COLOR.rgb * 0.05; }")
		mesh.surface_set_material(0, paint)
		if t == "car_cop": # Nova's cruisers ride on lit rings
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var ring := TorusMesh.new()
			ring.inner_radius = r * 0.7
			ring.outer_radius = r * 0.78
			ring.rings = 20
			ring.ring_segments = 4
			for side: float in [-1.0, 1.0]:
				_put(st, ring, Transform3D(lie, Vector3(side * (wide * 0.5 + 0.012), 0, 0)), Color.WHITE)
			st.commit(mesh)
			var lit := StandardMaterial3D.new()
			lit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lit.albedo_color = Color(1.6, 1.8, 2.4)
			mesh.surface_set_material(1, Plain.tidy(lit))
		_cache[key] = mesh
	return _cache[key]

# ------------------------------------------------------------------ the driver

const SILHOUETTE := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec2 pane = vec2(1.0, 0.3);
uniform float seat = 0.3; // where along the pane the driver sits
varying float who;
void vertex() { who = fract(MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.11); }
void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y) * pane;
	float h = pane.y;
	float sway = sin(TIME * 1.3 + who * 20.0) * 0.012;
	vec2 head = vec2(pane.x * seat + sway, h * 0.62);
	float d = length((p - head) * vec2(1.2, 1.0)) - h * 0.3;
	float body = length((p - vec2(head.x - sway * 0.5, -h * 0.02)) * vec2(0.42, 1.0)) - h * 0.42;
	// his hands and the wheel in front of him
	float rim_ = abs(length((p - vec2(head.x, -h * 0.12)) * vec2(0.62, 1.0)) - h * 0.36) - h * 0.035;
	body = min(body, rim_);
	float man = 1.0 - smoothstep(-0.008, 0.008, min(d, body));
	float rim = man * smoothstep(-0.05, 0.0, min(d, body));
	// the light of the dash from below, a sheen across the glass
	vec3 cab = mix(vec3(0.028, 0.072, 0.085), vec3(0.003, 0.006, 0.012), smoothstep(0.0, 0.9, p.y / h));
	cab += vec3(0.022, 0.028, 0.045) * smoothstep(0.06, 0.0, abs(fract((p.x + p.y * 1.4) / 0.9) - 0.5) - 0.04);
	ALBEDO = mix(cab, vec3(0.001), man) + vec3(0.012, 0.045, 0.055) * rim;
	vec2 e = min(UV, 1.0 - UV) * pane;
	ALPHA = smoothstep(0.0, 0.03, min(e.x, e.y)) * 0.94;
}
"""

## A grid laid on the model's surface, seen from `from` (a unit axis), so the glass it stands for keeps its slope.
static func _drape(tris: PackedVector3Array, a: Vector3, du: Vector3, dv: Vector3, from: Vector3) -> ArrayMesh:
	const NU := 8
	const NV := 4
	var box := AABB(a, Vector3.ZERO).expand(a + du).expand(a + dv).expand(a + du + dv).grow(0.05)
	var near := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		var tb := AABB(tris[i], Vector3.ZERO).expand(tris[i + 1]).expand(tris[i + 2])
		var side := from.abs()
		var flat := Vector3.ONE - side
		if (tb.position * flat).x <= (box.end * flat).x and (tb.end * flat).x >= (box.position * flat).x and (tb.position * flat).y <= (box.end * flat).y \
				and (tb.end * flat).y >= (box.position * flat).y and (tb.position * flat).z <= (box.end * flat).z and (tb.end * flat).z >= (box.position * flat).z:
			near.append_array(tris.slice(i, i + 3))
	var at: Array[Vector3] = []
	for j in NV + 1:
		for i in NU + 1:
			var p := a + du * (float(i) / NU) + dv * (float(j) / NV)
			var best := -INF
			for k in range(0, near.size(), 3):
				var hit: Variant = Geometry3D.segment_intersects_triangle(p + from * 5.0, p - from * 5.0, near[k], near[k + 1], near[k + 2])
				if hit != null:
					best = maxf(best, ((hit as Vector3) - p).dot(from))
			at.append(p + from * ((best if best > -INF else 0.0) + 0.018))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in NV:
		for i in NU:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				st.set_uv(Vector2(float(i + c.x) / NU, 1.0 - float(j + c.y) / NV))
				st.add_vertex(at[(j + c.y) * (NU + 1) + i + c.x])
	return st.commit()

## The windscreen and both side windows with the cab lit and a head in it. tris: the model's triangles, in car space.
static func glass(t: String, tris: PackedVector3Array) -> Array:
	var key := "glass" + t
	if not _cache.has(key):
		var g: Array = GLASS[t]
		var f: Array = g[0]
		var s: Array = g[1]
		var out: Array = []
		var front := _drape(tris, Vector3(-f[0], f[1], -0.4), Vector3(float(f[0]) * 2.0, 0, 0), Vector3(0, float(f[2]) - float(f[1]), 0), Vector3(0, 0, -1))
		out.append([front, _pane(t + "f", Vector2(float(f[0]) * 2.0, float(f[2]) - float(f[1])), 0.73)])
		for side: float in [-1.0, 1.0]:
			# seen from outside, left to right runs rear to front on the left of the car and front to rear on the right
			var z0: float = s[1] if side < 0.0 else s[0]
			var z1: float = s[0] if side < 0.0 else s[1]
			var mesh := _drape(tris, Vector3(0, s[2], z0), Vector3(0, 0, z1 - z0), Vector3(0, float(s[3]) - float(s[2]), 0), Vector3(side, 0, 0))
			out.append([mesh, _pane(t + "s%d" % int(side), Vector2(absf(z1 - z0), float(s[3]) - float(s[2])), 0.66 if side < 0.0 else 0.34)])
		_cache[key] = out
	return _cache[key]

static func _pane(id: String, size: Vector2, seat: float) -> ShaderMaterial:
	var m := _shader("cab", SILHOUETTE).duplicate() as ShaderMaterial
	m.set_shader_parameter("pane", size)
	m.set_shader_parameter("seat", seat)
	_cache["pane" + id] = m
	return m

# ------------------------------------------------------------------ rain

const SPRAY := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	// UV.x runs back from the tyre, UV.y up
	vec2 p = vec2(UV.x * 6.0 - TIME * 14.0, UV.y * 9.0 - UV.x * 3.0);
	float a = n(p) * 0.65 + n(p * 2.7) * 0.35;
	float top = 0.15 + 0.85 * sqrt(UV.x);
	float shape = smoothstep(0.0, 0.12, UV.x) * (1.0 - UV.x) * (1.0 - smoothstep(top * 0.5, top, UV.y));
	ALBEDO = vec3(0.5, 0.62, 0.8);
	ALPHA = clamp(smoothstep(0.38, 0.82, a) * shape * 1.2 + shape * 0.1, 0.0, 0.55) * smoothstep(0.8, 3.0, length(VERTEX));
}
"""

## Fans of water off both rear tyres, 2.6 m long: the node is scaled by how fast he drives.
static func spray(t: String) -> ArrayMesh:
	var key := "spray" + t
	if not _cache.has(key):
		var w: Array = WHEELS[t]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: float in [-1.0, 1.0]:
			for lean: float in [-0.12, 0.3, 0.75]:
				for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
					st.set_uv(c)
					st.add_vertex(Vector3(side * (float(w[0]) + c.x * 0.35 + lean * c.y * c.x), 0.04 + c.y * 0.95 * (1.0 - lean * 0.4), c.x * 2.6))
		var mesh := st.commit()
		mesh.surface_set_material(0, _shader("spraymat", SPRAY))
		_cache[key] = mesh
	return _cache[key]

const BEAM := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void fragment() {
	// UV.x round the cone, UV.y out from the lamp
	vec2 cell = floor(vec2(UV.x * 70.0, UV.y * 9.0 + UV.x * 31.0 - TIME * 11.0));
	float drop = step(0.93, h(cell)) * (1.0 - fract(UV.y * 9.0 + UV.x * 31.0 - TIME * 11.0));
	float fall = (1.0 - UV.y) * (1.0 - UV.y);
	float side = abs(dot(NORMAL, VIEW));
	ALBEDO = vec3(0.55, 0.72, 1.0);
	ALPHA = fall * (0.13 * side + drop * 0.7) * smoothstep(1.5, 6.0, length(VERTEX));
}
"""
const POOL := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;
uniform vec4 tint : source_color;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = 1.0 - smoothstep(0.0, 1.0, length(p));
	ALBEDO = tint.rgb;
	ALPHA = a * a * tint.a;
}
"""

## A headlight's cone: `at` the lamp, 7 m forward and dipping to the road.
static func beam() -> ArrayMesh:
	if not _cache.has("beam"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 14
		for i in n:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var a := TAU * (i + c.x) / n
				var ring := Vector3(cos(a) * 0.14, sin(a) * 0.07, 0) if c.y == 0 else Vector3(cos(a) * 1.25, sin(a) * 0.55 - 0.3, -7.0)
				st.set_uv(Vector2(float(i + c.x) / n, c.y))
				st.set_normal(Vector3(cos(a), sin(a) * 2.0, 0).normalized())
				st.add_vertex(ring)
		var mesh := st.commit()
		mesh.surface_set_material(0, _shader("beammat", BEAM))
		_cache["beam"] = mesh
	return _cache["beam"]

## A patch of coloured light lying on the wet road.
static func pool(size: Vector2, color: Color) -> MeshInstance3D:
	var key := "pool%s%s" % [size, color.to_html()]
	if not _cache.has(key):
		var q := PlaneMesh.new()
		q.size = size
		var m := _shader("poolmat", POOL).duplicate() as ShaderMaterial
		m.set_shader_parameter("tint", color)
		q.material = m
		_cache[key] = q
	var mi := MeshInstance3D.new()
	mi.mesh = _cache[key]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60.0
	return mi
