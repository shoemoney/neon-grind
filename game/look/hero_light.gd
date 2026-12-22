extends Node3D
## Character lighting that follows the camera: soft neutral key from camera-left-above, warm bounce
## from below, a cyan back light, a painted rim, and a soft pool on the ground so dark legs stand on a
## lighter floor. All but the pool is limited to the hero's meshes.

const LAYER := 1 << 10 ## render layer only the hero's meshes carry

var _key: OmniLight3D
var _bounce: OmniLight3D
var _rim: OmniLight3D
var _edge: ShaderMaterial
var _pool: SpotLight3D
var _scan := 0.0

func _ready() -> void:
	top_level = true
	_key = _make(Color(1.0, 0.91, 0.82), 1.95, 6.0)
	_bounce = _make(Color(1.0, 0.56, 0.3), 0.9, 3.5)
	_rim = _make(Color(0.35, 0.72, 1.0), 3.4, 4.5)
	_edge = ShaderMaterial.new()
	_edge.shader = load("res://look/shaders/hero_edge.gdshader")
	_edge.set_shader_parameter("color", Color(0.45, 0.8, 1.0))
	_edge.set_shader_parameter("strength", 0.62)
	_edge.set_shader_parameter("fill", 0.024)
	_pool = SpotLight3D.new()
	_pool.light_color = Color(0.82, 0.9, 1.0)
	_pool.light_energy = 1.6
	_pool.spot_range = 7.0
	_pool.spot_angle = 34.0
	_pool.spot_angle_attenuation = 1.6
	_pool.spot_attenuation = 0.6
	_pool.light_specular = 0.0
	_pool.light_volumetric_fog_energy = 0.0
	_pool.light_cull_mask = 1
	_pool.rotation_degrees.x = -90.0
	add_child(_pool)

var _over := 0.0
var _kick := 0.0

## Overclock lives on him, not on the city: a bright blue-white rim and more back light.
func set_overclock(k: float, kick: float) -> void:
	_over = k
	_kick = kick
	_edge.set_shader_parameter("color", Color(0.45, 0.8, 1.0).lerp(Color(0.2, 0.75, 1.0), k))
	_rim.light_energy = 3.4 * (1.0 + 0.6 * k + kick)

## Harder rim when the background is on fire.
func set_heat(k: float) -> void:
	_edge.set_shader_parameter("fill", lerpf(0.024, 0.008, k)) # dark cloth against flame reads by its edge
	_edge.set_shader_parameter("strength", lerpf(0.62, 0.95, k) + 0.75 * _over + 0.8 * _kick)

## The counter rim takes the district's colour, so he belongs to the place he is lit against.
func set_accent(color: Color) -> void:
	_edge.set_shader_parameter("counter", color.lerp(Color(1.0, 0.5, 0.3), 0.4))

func _make(color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 0.8
	l.light_cull_mask = LAYER
	l.light_volumetric_fog_energy = 0.0
	l.light_specular = 0.06 # leather and skin take the light without a plastic sheen
	add_child(l)
	return l

## Meshes can arrive after this node (boards get rebuilt, models load late), so look again now and then.
func _tag(node: Node) -> void:
	var mesh := node as MeshInstance3D
	if mesh:
		mesh.layers = LAYER # only this layer, so ground decals skip the hero
		if mesh.material_overlay == null:
			mesh.material_overlay = _edge
	for child in node.get_children():
		if child != self:
			_tag(child)

func _process(delta: float) -> void:
	var target := get_parent() as Node3D
	if target == null:
		return
	_scan -= delta
	if _scan <= 0.0:
		_scan = 1.0
		_tag(target)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var base := target.get_global_transform_interpolated().origin
	var to_cam := cam.global_position - base
	to_cam.y = 0.0
	to_cam = to_cam.normalized()
	var right := cam.global_basis.x
	_key.global_position = base + to_cam * 1.6 - right * 1.5 + Vector3(0.0, 2.6, 0.0)
	_bounce.global_position = base + to_cam * 1.0 + right * 0.9 + Vector3(0.0, 0.25, 0.0)
	_pool.global_position = base - to_cam * 0.5 + Vector3(0.0, 4.6, 0.0)
	_rim.global_position = base - to_cam * 1.3 + right * 0.8 + Vector3(0.0, 2.0, 0.0)
