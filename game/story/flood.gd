class_name Flood
extends Node3D
## The storm drain filling up behind the player: a wall of brown-teal water running north through The Cut.

const WIDTH := 33.0 ## runs into both banks
const CX := -125.0
const FLOOR := -5.0
const HEIGHT := 4.2
const TAIL := 70.0
const PACE := 8.2 ## m/s: slower than a clean push, faster than a sloppy one
const LEASH := 42.0 ## never further behind than this, so it stays a threat

const SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 spot;
void vertex() {
	spot = VERTEX;
	float wild = COLOR.r;
	float swell = sin(VERTEX.x * 0.9 + TIME * 4.0) * 0.22 + sin(VERTEX.x * 2.3 - TIME * 6.5) * 0.12;
	VERTEX.z += swell * wild;
	VERTEX.y += swell * 0.7 * wild;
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
	float foam = clamp(smoothstep(0.42, 0.66, lace * 0.55 + wide * 0.25 + (crest + toe) * 0.30) * (0.25 + 0.9 * max(crest, toe)) + streak * (0.35 + 0.4 * up), 0.0, 1.0);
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

var front := 0.0 ## z of the wall; it runs toward -z
var grace := 1.5
var _spray: GPUParticles3D

func _init() -> void:
	var body := MeshInstance3D.new()
	body.mesh = _build()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(body)
	_spray = _mist()
	add_child(_spray)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func place(z: float) -> void:
	front = z
	position = Vector3(CX, FLOOR, front)

## Metres of dry concrete left behind the player.
func gap(pos: Vector3) -> float:
	return front - pos.z

func tick(pos: Vector3, delta: float) -> bool:
	grace -= delta
	var pace := PACE if grace <= 0.0 else PACE * 0.4
	place(minf(front - pace * delta, pos.z + LEASH))
	var close := clampf(1.0 - gap(pos) / 18.0, 0.0, 1.0)
	if close > 0.0:
		Juice.shake(close * delta * 1.4)
	return gap(pos) < 0.6 and pos.y < FLOOR + HEIGHT - 0.6

## Profile from the toe of the wave over the curl and back along the surface. COLOR.r is how wild it is.
static func _build() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	var profile: Array[Vector3] = [Vector3(-1.6, 0.0, 0.7), Vector3(-0.5, 0.5, 0.9), Vector3(0.1, 1.5, 1.0), Vector3(0.0, 2.6, 1.0),
		Vector3(-0.7, 3.6, 1.0), Vector3(-0.9, HEIGHT, 1.0), Vector3(0.2, HEIGHT + 0.1, 0.9), Vector3(2.5, 3.5, 0.7), Vector3(8.0, 3.0, 0.4), Vector3(22.0, 2.9, 0.2), Vector3(TAIL, 2.8, 0.1)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 66
	for i in cols:
		for k in profile.size() - 1:
			for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var u := float(i + corner.x) / cols
				var p := profile[k + corner.y]
				# the crest is ragged and the sides drag on the banks
				var drag := pow(absf(u * 2.0 - 1.0), 3.0) * 2.4
				st.set_uv(Vector2(u * 4.0, (k + corner.y) / 5.0))
				st.set_color(Color(p.z, 0, 0))
				st.set_smooth_group(0)
				st.add_vertex(Vector3((u - 0.5) * WIDTH, p.y + (sin(u * 31.0) * 0.14 + sin(u * 74.0) * 0.07) * p.z * p.y / HEIGHT, p.x + drag))
	st.index()
	st.generate_normals()
	_mesh = st.commit()
	_mesh.surface_set_material(0, _mat())
	return _mesh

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

static func _mist() -> GPUParticles3D:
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
	q.material = mat
	var out := GPUParticles3D.new()
	out.process_material = pm
	out.draw_pass_1 = q
	out.amount = 420
	out.lifetime = 0.9
	out.position = Vector3(0, HEIGHT - 0.4, -0.6)
	out.visibility_aabb = AABB(Vector3(-16, -5, -10), Vector3(32, 12, 20))
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return out
