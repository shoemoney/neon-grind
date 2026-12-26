class_name Flood
extends Node3D
## The storm drain filling up behind the player: a wall of brown-teal water running north through The Cut.

const Plain := preload("res://look/plain.gd")
const WIDTH := 28.0 ## bank to bank at the crest
const CX := -125.0
const FLOOR := -5.0
const HEIGHT := 4.2
const TAIL := 70.0
const CRUISE := 9.8 ## m/s, a little faster than he rolls when he just pushes
const SLOW := 8.95 ## with the foam at his heels: a clean line just holds it off, a detour or a fall does not. Touchy: at 8.8 one first try in nine is lost, at 9.0 seven in twelve
const RUSH := 12.5 ## far behind it comes on like a train
const FALLEN := 0.5 ## share of its pace while he lies there
const CLOSE := 7.0 ## metres: from here on it is at his back
const LEASH := 24.0 ## never further behind than this, so it stays a threat
const BANK_FLAT := 9.0 ## The Cut (world/parks/cut.gd): half its flat floor ...
const BANK_R := 5.0 ## ... and the radius of the curved bank that stands up from it

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 spot;
varying float low_;
void vertex() {
	spot = VERTEX;
	float wild = COLOR.r;
	float swell = sin(VERTEX.x * 0.9 + TIME * 4.0) * 0.22 + sin(VERTEX.x * 2.3 - TIME * 6.5) * 0.12;
	VERTEX.z += swell * wild;
	VERTEX.y += swell * 0.7 * wild * step(0.01, VERTEX.y);
	// never over the lens: water that has got as far as the camera runs under it
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float near = 1.0 - smoothstep(CAMERA_POSITION_WORLD.z + 1.5, CAMERA_POSITION_WORLD.z + 5.0, at.z);
	float eye = CAMERA_POSITION_WORLD.y - (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).y;
	// knee deep and boiling, never up to the lens
	float chop = sin(at.x * 2.1 + TIME * 9.0) * sin(at.z * 1.7 - TIME * 11.0) * 0.14;
	float most = clamp(eye * 0.5 + chop, 0.05, max(eye - 0.6, 0.05));
	low_ = near * step(0.01, VERTEX.y);
	VERTEX.y = mix(VERTEX.y, min(VERTEX.y, most), near);
}
void fragment() {
	float up = clamp(spot.y / 4.2, 0.0, 1.0);
	float x = spot.x * 0.1;
	// long streaks pulled up the face and over the lip; the surface behind streams the same way
	float run = up * 0.10 + spot.z * 0.02 - TIME * 0.22;
	float wide = texture(grain, vec2(x * 0.7, run)).r;
	float thin = texture(grain, vec2(x * 2.6 + wide * 0.15, run * 1.7)).r;
	float lace = texture(grain, vec2(x * 3.5, up * 1.1 + spot.z * 0.12 - TIME * 0.7)).r;
	float crest = smoothstep(0.62, 1.0, up) * COLOR.r;
	float toe = smoothstep(0.30, 0.0, up) * step(spot.z, 1.2);
	float streak = smoothstep(0.52, 0.72, thin) * 0.55;
	// where it runs up the banks it breaks white
	float edge = COLOR.g * smoothstep(0.35, 0.6, lace + thin * 0.3);
	float foam = clamp(smoothstep(0.42, 0.66, lace * 0.55 + wide * 0.25 + (crest + toe) * 0.30) * (0.25 + 0.9 * max(crest, toe)) + streak * (0.35 + 0.4 * up) + edge + low_ * smoothstep(0.46, 0.66, lace * 0.6 + thin * 0.4) * 0.6, 0.0, 1.0);
	vec3 water = mix(vec3(0.018, 0.055, 0.060), vec3(0.045, 0.17, 0.165), up * 0.7 + wide * 0.3);
	ALBEDO = mix(water, vec3(0.50, 0.56, 0.56), foam);
	ROUGHNESS = mix(0.16, 0.8, foam);
	SPECULAR = 0.5;
	EMISSION = water * 0.35 + vec3(0.01, 0.10, 0.095) * smoothstep(0.5, 0.9, up) * (1.0 - foam) * COLOR.r;
	float bump = texture(grain, vec2(x * 0.7 + 0.02, run)).r - wide;
	NORMAL = normalize(NORMAL + vec3(bump * 3.0, 0.0, 0.0));
}
"""

static var _mesh: ArrayMesh
static var _material: ShaderMaterial
static var _water: AudioStream

var front := 0.0 ## z of the wall; it runs toward -z
var grace := 1.5
var ease := 1.0 ## below 1 for somebody it has already caught
var _spray: GPUParticles3D
var _drops: GPUParticles3D ## thrown ahead of it, over his shoulders
var _roar: Array[AudioStreamPlayer3D] = []
var _splash_t := 0.0

func _init() -> void:
	var body := MeshInstance3D.new()
	body.mesh = _build()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	_spray = _mist()
	add_child(_spray)
	_drops = _mist(true)
	add_child(_drops)
	for side: float in [-1.0, 1.0]: # the drain is wide: water on both sides, and it is behind him
		var p := AudioStreamPlayer3D.new()
		p.stream = _noise()
		p.pitch_scale = 0.42 if side < 0.0 else 0.5
		p.position = Vector3(side * 7.0, 1.5, 0.0)
		p.unit_size = 14.0
		p.max_distance = 90.0
		p.attenuation_filter_cutoff_hz = 2600.0
		p.bus = &"Sfx" if AudioServer.get_bus_index(&"Sfx") >= 0 else &"Master"
		p.volume_db = -30.0
		add_child(p)
		_roar.append(p)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func place(z: float) -> void:
	front = z
	position = Vector3(CX, FLOOR, front)

## Metres of dry concrete left behind the player.
func gap(pos: Vector3) -> float:
	return front - pos.z

## How fast it runs with that much room left: it hunts, but it does not win by itself.
static func pace(room: float) -> float:
	if room < 10.0:
		return lerpf(SLOW, CRUISE, clampf((room - 3.0) / 7.0, 0.0, 1.0))
	return lerpf(CRUISE, RUSH, clampf((room - 10.0) / 8.0, 0.0, 1.0))

func tick(pos: Vector3, delta: float, fallen := false) -> bool:
	grace -= delta
	var run := pace(gap(pos))
	if grace > -3.0: # let him get going before it does
		run = minf(run, CRUISE)
	run *= ease * (1.0 if grace <= 0.0 else 0.4) * (FALLEN if fallen else 1.0)
	place(minf(front - run * delta, pos.z + LEASH))
	var close := clampf(1.0 - gap(pos) / 18.0, 0.0, 1.0)
	if close > 0.0:
		Juice.shake(close * delta * 1.4)
	_drops.amount_ratio = clampf(close * 1.6 - 0.35, 0.0, 1.0)
	_drops.emitting = _drops.amount_ratio > 0.0
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	_spray.visible = cam == null or front - cam.global_position.z > 2.5 or cam.global_position.z - front > 6.0
	for p in _roar:
		if not p.playing and p.is_inside_tree():
			p.play(randf() * 2.0)
		p.volume_db = lerpf(p.volume_db, lerpf(-13.0, 5.0, close), minf(1.0, delta * 4.0))
	_splash_t -= delta
	if _splash_t <= 0.0 and gap(pos) < CLOSE + 2.0:
		_splash_t = randf_range(0.22, 0.5)
		var sfx := get_node_or_null(^"/root/Sfx")
		if sfx:
			sfx.call("play_at", "splash", Vector3(pos.x + randf_range(-4.0, 4.0), pos.y + 0.5, front - 0.5), 2.0, 0.7)
	return gap(pos) < 0.6 and pos.y < FLOOR + HEIGHT - 0.6

## How far from the drain's middle its concrete is, at this height over the floor.
static func bank(y: float) -> float:
	var up := clampf(y, 0.0, BANK_R)
	return BANK_FLAT + sqrt(BANK_R * BANK_R - (BANK_R - up) * (BANK_R - up))

## Profile from the toe of the wave over the curl and back along the surface, as wide at every height as the drain is
## there, with a side down to the floor at both ends. COLOR.r is how wild it is, COLOR.g how close to a bank.
static func _build() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var profile: Array[Vector3] = [Vector3(-1.6, 0.0, 0.7), Vector3(-0.5, 0.5, 0.9), Vector3(0.1, 1.5, 1.0), Vector3(0.0, 2.6, 1.0),
		Vector3(-0.7, 3.6, 1.0), Vector3(-0.9, HEIGHT, 1.0), Vector3(0.2, HEIGHT + 0.1, 0.9), Vector3(2.5, 3.5, 0.7), Vector3(5.0, 3.2, 0.5), Vector3(8.0, 3.0, 0.4), Vector3(22.0, 2.9, 0.2), Vector3(TAIL, 2.8, 0.1)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 66
	for i in cols:
		for k in profile.size() - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u := float(i + corner.x) / cols
				_wave_vertex(st, u, k + corner.y, profile[k + corner.y])
	for u: float in [0.0, 1.0]:
		for k in profile.size() - 1:
			var order: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]
			for corner: Vector2i in order: # x: along the profile, y: 1 on the floor
				_wave_vertex(st, u, k + corner.x, profile[k + corner.x], corner.y == 1)
	st.index()
	st.generate_normals()
	_mesh = st.commit()
	_mesh.surface_set_material(0, _mat())
	return _mesh

static func _wave_vertex(st: SurfaceTool, u: float, k: int, p: Vector3, floored := false) -> void:
	# the crest is ragged and the sides drag on the banks
	var side := absf(u * 2.0 - 1.0)
	var drag := pow(side, 3.0) * 2.4
	var y := p.y + (sin(u * 31.0) * 0.14 + sin(u * 74.0) * 0.07) * p.z * p.y / HEIGHT
	st.set_uv(Vector2(u * 4.0, k / 5.0))
	st.set_color(Color(p.z, smoothstep(0.82, 1.0, side), 0))
	st.set_smooth_group(0)
	# a little into the concrete, so that no slit of dry wall shows beside it
	st.add_vertex(Vector3((u * 2.0 - 1.0) * (bank(y) + 0.25), 0.0 if floored else y, p.x + drag))

static func _mat() -> ShaderMaterial:
	if _material == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.03
		noise.fractal_gain = 0.6
		noise.fractal_octaves = 4
		var tex := NoiseTexture2D.new()
		tex.width = 512
		tex.height = 512
		tex.seamless = true
		tex.noise = noise
		var shader := Shader.new()
		shader.code = SHADER
		_material = ShaderMaterial.new()
		_material.shader = shader
		_material.set_shader_parameter("grain", tex)
	return _material

## Rain, played at under half its speed, is a river.
static func _noise() -> AudioStream:
	if _water == null:
		var wav := load("res://assets/sfx/rain.wav") as AudioStreamWAV
		if wav:
			_water = wav.duplicate()
			(_water as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
			(_water as AudioStreamWAV).loop_end = int(wav.get_length() * wav.mix_rate)
	return _water

## The crest's own mist, or with `ahead` the heavy drops it throws ten metres in front of itself.
static func _mist(ahead := false) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(WIDTH * 0.45, 0.4, 0.4)
	pm.direction = Vector3(0, 0.8, -1)
	pm.spread = 28.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, -9.0, 0)
	pm.scale_min = 0.3
	pm.scale_max = 1.8
	var fade := Gradient.new()
	fade.set_color(0, Color(0.42, 0.5, 0.52, 0.16))
	fade.set_color(1, Color(0.3, 0.4, 0.42, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var blob := GradientTexture2D.new()
	blob.fill = GradientTexture2D.FILL_RADIAL
	blob.fill_from = Vector2(0.5, 0.5)
	blob.fill_to = Vector2(0.5, 0.0)
	var soft := Gradient.new()
	soft.set_color(0, Color.WHITE)
	soft.set_color(1, Color(1, 1, 1, 0))
	blob.gradient = soft
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = blob
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	q.material = Plain.tidy(mat, true)
	var out := GPUParticles3D.new()
	out.process_material = pm
	out.draw_pass_1 = q
	out.amount = 420
	out.lifetime = 0.9
	out.position = Vector3(0, HEIGHT - 0.4, -0.6)
	out.visibility_aabb = AABB(Vector3(-16, -5, -10), Vector3(32, 12, 20))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if ahead:
		pm.direction = Vector3(0, 0.55, -1)
		pm.spread = 16.0
		pm.initial_velocity_min = 10.0
		pm.initial_velocity_max = 21.0
		pm.scale_min = 0.1
		pm.scale_max = 0.9
		pm.color = Color(1.6, 1.8, 1.8, 2.4) # white water, not mist
		out.amount = 360
		out.lifetime = 1.1
		out.emitting = false
		out.visibility_aabb = AABB(Vector3(-16, -5, -20), Vector3(32, 12, 26))
	return out
