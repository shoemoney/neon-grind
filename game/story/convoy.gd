extends Node3D
## What a mission vehicle looks like: one of the traffic's car bodies, lengthened between the axles to the size of its
## solid box, painted so it cannot be taken for traffic, with wheels that turn, brake lamps, spray and a bar to hang on.

const Cars := preload("res://ai/car.gd")
const U := preload("res://ai/ai_util.gd")

const LENGTH := 7.0 ## the solid box of a mission vehicle: the body ends where the box ends, so his hand meets it
const HALF := LENGTH * 0.5

## model, scale, axles (model metres), split, wheel radius and hub (model metres), glass band, roof for what sits on it
const LOOKS := {
	"limo": {"tail": 0.5, "model": "car_lux", "scale": Vector3(0.93, 0.94, 1.0), "axles": [-2.24, 1.62], "split": -0.3, "wheel": 0.38, "hubx": 1.08,
		"belt": 1.12, "top": 1.62, "stripe_y": 0.86, "paint": Color("a8987a"), "stripe": Color("ffc23c"), "window": Color("ffc980"), "lit": 0.9},
	"convoy": {"tail": 0.7, "model": "car_cop", "scale": Vector3(0.9, 0.92, 1.0), "axles": [-1.46, 1.61], "split": 0.0, "wheel": 0.42, "hubx": 1.09,
		"belt": 0.98, "top": 1.5, "stripe_y": 0.62, "paint": Color("56616e"), "stripe": Color("ff9a1f"), "window": Color("7fa8ff"), "lit": 0.25},
	"courier": {"tail": 0.7, "model": "car_van", "scale": Vector3(0.785, 0.72, 0.72), "axles": [-1.68, 1.66], "split": 0.3, "wheel": 0.52, "hubx": 1.2,
		"belt": 1.7, "top": 2.5, "stripe_y": 1.15, "paint": Color("6d7a8c"), "stripe": Color("ff2e88"), "window": Color("ffc980"), "lit": 0.5},
}

const PAINT := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D base : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 paint : source_color;
uniform vec3 stripe : source_color;
uniform vec3 window_light : source_color;
uniform float stretch;
uniform float split;
uniform float belt;
uniform float top;
uniform float stripe_y;
uniform float lit;
varying vec3 spot;
varying vec3 face;
void vertex() {
	spot = VERTEX;
	face = NORMAL;
	VERTEX.z += VERTEX.z > split ? stretch * 0.5 : -stretch * 0.5;
}
void fragment() {
	vec3 c = texture(base, UV).rgb;
	float l = dot(c, vec3(0.3, 0.6, 0.1));
	float dark = 1.0 - smoothstep(0.008, 0.025, l); // tyres and glass stay as they are
	float glass = dark * step(belt, spot.y) * step(spot.y, top) * step(abs(face.y), 0.75);
	float band = (1.0 - smoothstep(0.022, 0.035, abs(spot.y - stripe_y))) * step(0.6, abs(face.x)) * (1.0 - dark);
	ALBEDO = mix(paint * clamp(0.6 + l * 2.5, 0.0, 1.15), c, dark);
	EMISSION = window_light * glass * lit + stripe * band * 1.8 + paint * 0.05 * (1.0 - dark);
	ROUGHNESS = mix(0.32, 0.12, dark);
	METALLIC = 0.3;
}
"""

const FLAG := """
shader_type spatial;
render_mode cull_disabled, unshaded;
void vertex() {
	float out_ = UV.x;
	VERTEX.x += sin(out_ * 7.0 - TIME * 11.0) * 0.09 * out_;
}
void fragment() {
	float mid = abs(UV.x - 0.42) * 1.6 + abs(UV.y - 0.5);
	ALBEDO = mid < 0.3 ? vec3(1.6, 1.05, 0.25) : vec3(0.75, 0.02, 0.09);
}
"""

static var _paints: Dictionary = {}
static var _rims: Dictionary = {}
static var _flag: ShaderMaterial
static var _spray_mesh: QuadMesh

var look := "limo"
var _wheels: Array[Node3D] = []
var _brake: StandardMaterial3D
var _bar: Array[MeshInstance3D] = []
var _spray: GPUParticles3D
var _was := 0.0
var _braking := 0.0
var _t := 0.0

func _init(kind: String) -> void:
	look = kind
	var d: Dictionary = LOOKS[kind]
	var scale_: Vector3 = d["scale"]
	var model := Cars._model(String(d["model"]))
	model.name = "Body"
	model.scale = scale_
	add_child(model)
	var long := 0.0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var box := mi.mesh.get_aabb()
		long = LENGTH / scale_.z - box.size.z
		var was := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if was == null or was.albedo_texture == null:
			continue
		mi.material_override = _paint(kind, was.albedo_texture, long)
		mi.custom_aabb = box.grow(long)
	_lamps(d)
	_grab_bar()
	_turning_wheels(d, long, scale_)
	_spray = _wet()
	add_child(_spray)
	match kind:
		"limo":
			_pennant()
		"convoy":
			_light_bar(float(d["top"]) * scale_.y, 6, Color("ff9a1f"), Color("ff4a10"))
		"courier":
			_light_bar(2.52 * scale_.y + 0.06, 2, Color("ff9a1f"), Color("ffe27a"))

## Called by its owner every frame with how fast it goes.
func roll(speed: float, delta: float) -> void:
	_t += delta
	var radius := float(LOOKS[look]["wheel"])
	for w in _wheels:
		w.rotate_x(-speed / radius * delta)
	_braking = 0.5 if speed < _was - delta * 0.5 or speed < 0.5 else maxf(0.0, _braking - delta)
	_was = speed
	_brake.albedo_color = Color(2.6, 0.05, 0.04) if _braking > 0.0 else Color(0.95, 0.01, 0.02)
	_spray.emitting = speed > 3.0
	for i in _bar.size():
		_bar[i].visible = fmod(_t * 2.6 + (0.5 if i * 2 >= _bar.size() else 0.0), 1.0) < 0.55

func _lamps(d: Dictionary) -> void:
	_brake = StandardMaterial3D.new()
	_brake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_brake.albedo_color = Color(0.95, 0.01, 0.02)
	for s: float in [-1.0, 1.0]:
		_tube(_brake, 0.055, 0.42, Vector3(s * float(d["tail"]), 0.92, HALF + 0.02), true)
		_tube(U.glow(Color(0.85, 0.93, 1.0), 1.6), 0.045, 0.34, Vector3(s * 0.68, 0.62, -HALF - 0.01), true)
		var cone := MeshInstance3D.new()
		cone.mesh = Cars._cone()
		cone.material_override = Cars._cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.position = Vector3(s * 0.68, 0.62, -HALF)
		cone.visibility_range_end = 70.0
		add_child(cone)
	# a thin line under the tail in the vehicle's own colour: it says where the back of it is from a long way off
	_tube(U.glow(d["stripe"], 1.5), 0.022, float(d["tail"]) * 2.4, Vector3(0, 0.42, HALF + 0.01), true)

## Where to hang on: a bright bar stood off the tail, two grips on it.
func _grab_bar() -> void:
	var chrome := U.glow(Color(0.75, 0.82, 0.9), 1.0)
	var grip := U.glow(Color("#19D8FF"), 0.7) # brighter than this it reads as headlights on the wrong end
	_tube(chrome, 0.028, 1.2, Vector3(0, 0.74, HALF + 0.12), true)
	for s: float in [-1.0, 1.0]:
		_tube(grip, 0.048, 0.28, Vector3(s * 0.34, 0.74, HALF + 0.12), true)
		var post := _tube(chrome, 0.022, 0.16, Vector3(s * 0.6, 0.74, HALF + 0.05), false)
		post.rotation.x = PI * 0.5

func _tube(mat: Material, radius: float, length: float, at: Vector3, across: bool) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 8
	c.rings = 0
	var mi := U.mesh_node(c, mat, self, at)
	if across:
		mi.rotation.z = PI * 0.5
	return mi

## The body is one piece, so its wheels cannot turn. A rim with five spokes on each of them does.
func _turning_wheels(d: Dictionary, long: float, scale_: Vector3) -> void:
	var radius := float(d["wheel"])
	for i in 2:
		var z: float = (float(d["axles"][i]) + (long * 0.5 if float(d["axles"][i]) > float(d["split"]) else -long * 0.5)) * scale_.z
		for s: float in [-1.0, 1.0]:
			var hub := Node3D.new()
			hub.position = Vector3(s * (float(d["hubx"]) * scale_.x + 0.035), radius * scale_.y, z)
			add_child(hub)
			var rim := U.mesh_node(_rim(radius * scale_.y), U.glow(Color(0.62, 0.68, 0.76), 1.0), hub)
			rim.visibility_range_end = 60.0
			_wheels.append(hub)

static func _rim(radius: float) -> ArrayMesh:
	var key := snappedf(radius, 0.01)
	if not _rims.has(key):
		var st := SurfaceTool.new()
		var ring := TorusMesh.new()
		ring.inner_radius = radius * 0.56
		ring.outer_radius = radius * 0.64
		ring.rings = 20
		ring.ring_segments = 6
		st.append_from(ring, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3.ZERO))
		var spoke := CylinderMesh.new()
		spoke.top_radius = radius * 0.035
		spoke.bottom_radius = radius * 0.08
		spoke.height = radius * 0.6
		spoke.radial_segments = 6
		spoke.rings = 0
		for k in 5:
			var turn := Basis(Vector3.RIGHT, TAU * k / 5.0)
			st.append_from(spoke, 0, Transform3D(turn, turn * Vector3(0, radius * 0.3, 0)))
		_rims[key] = st.commit()
	return _rims[key]

## Amber lamps across the roof, the halves taking turns.
func _light_bar(height: float, lamps: int, a: Color, b: Color) -> void:
	_tube(U.glow(Color(0.12, 0.13, 0.15), 1.0), 0.05, 0.26 * lamps + 0.1, Vector3(0, height + 0.03, 0.2), true)
	for i in lamps:
		var x := (i - (lamps - 1) * 0.5) * 0.26
		_bar.append(_tube(U.glow(a if i % 2 == 0 else b, 2.8), 0.085, 0.2, Vector3(x, height + 0.08, 0.2), true))

## A small flag on each front wing.
func _pennant() -> void:
	if _flag == null:
		var sh := Shader.new()
		sh.code = FLAG
		_flag = ShaderMaterial.new()
		_flag.shader = sh
	for s: float in [-1.0, 1.0]:
		var x := s * 0.82
		_tube(U.glow(Color(0.75, 0.82, 0.9), 1.0), 0.022, 1.45, Vector3(x, 1.58, -HALF + 0.75), false)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var cols := 8
		for i in cols:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u := float(i + corner.x) / cols
				st.set_uv(Vector2(u, corner.y))
				st.add_vertex(Vector3(0, 0.2 - corner.y * 0.4 * (1.0 - u * 0.35) - u * 0.02, u * 0.7))
		var cloth := U.mesh_node(st.commit(), _flag, self, Vector3(x, 2.13, -HALF + 0.76))
		cloth.rotation.y = s * 0.75 # turned out, or from behind him it is a line
		cloth.name = "Flag"

static func _paint(kind: String, base: Texture2D, long: float) -> ShaderMaterial:
	if not _paints.has(kind):
		var sh := Shader.new()
		sh.code = PAINT
		var m := ShaderMaterial.new()
		m.shader = sh
		var d: Dictionary = LOOKS[kind]
		m.set_shader_parameter("base", base)
		m.set_shader_parameter("stretch", long)
		for k: String in ["split", "belt", "top", "stripe_y", "paint", "stripe", "lit"]:
			m.set_shader_parameter(k, d[k])
		m.set_shader_parameter("window_light", d["window"])
		_paints[kind] = m
	return _paints[kind]

## Water off the back wheels.
static func _wet() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.95, 0.04, 0.15)
	pm.direction = Vector3(0, 0.45, 1)
	pm.spread = 16.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.0
	pm.gravity = Vector3(0, -7.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.6
	if _spray_mesh == null:
		var blob := GradientTexture2D.new()
		blob.fill = GradientTexture2D.FILL_RADIAL
		blob.fill_from = Vector2(0.5, 0.5)
		blob.fill_to = Vector2(0.5, 0.0)
		var soft := Gradient.new()
		soft.set_color(0, Color.WHITE)
		soft.set_color(1, Color(1, 1, 1, 0))
		blob.gradient = soft
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.albedo_texture = blob
		mat.albedo_color = Color(0.55, 0.66, 0.75, 0.16)
		_spray_mesh = QuadMesh.new()
		_spray_mesh.size = Vector2(0.34, 0.34)
		_spray_mesh.material = mat
	var out := GPUParticles3D.new()
	out.process_material = pm
	out.draw_pass_1 = _spray_mesh
	out.amount = 40
	out.lifetime = 0.45
	out.local_coords = false
	out.position = Vector3(0, 0.18, HALF - 0.55)
	out.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 3, 8))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out
