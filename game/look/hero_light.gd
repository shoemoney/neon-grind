extends Node3D
## Character lighting that follows the camera: soft neutral key from camera-left-above, warm bounce
## from below, a cyan back light, a painted rim, and a soft pool on the ground so dark legs stand on a
## lighter floor. All but the pool is limited to the hero's meshes.

const Cinema := preload("res://look/cinema.gd")
const KEY := 2.3
const BOUNCE := 0.35
const POOL := 1.5
const LAYER := 1 << 10 ## render layer only the hero's meshes carry

var _key: SpotLight3D
var _bounce: OmniLight3D
var _rim: OmniLight3D
var _edge: ShaderMaterial
var _pool: SpotLight3D
var _scan := 0.0

var _share := 1.0

## A film scene brings its own lamps: how much of these stays, 0..1.
func set_share(k: float) -> void:
	_share = k
	_key.light_energy = KEY * k
	_bounce.light_energy = BOUNCE * k
	_pool.light_energy = POOL * k
	for l: Light3D in [_key, _bounce, _pool, _rim]:
		l.visible = k > 0.01
	set_overclock(_over, _kick)

func _ready() -> void:
	top_level = true
	process_priority = 50 # after the camera
	# the key comes from well to the side and casts his own shadow on him: nose, chin, collar and folds
	# model the form, where a lamp at the lens would iron it flat
	_key = SpotLight3D.new()
	_key.light_color = Color(0.98, 0.95, 0.92) # skin carries its own warmth
	_key.light_energy = KEY
	_key.spot_range = 7.0
	_key.spot_angle = 26.0
	_key.spot_angle_attenuation = 0.4
	_key.spot_attenuation = 0.5
	_key.light_size = 0.22
	_key.light_specular = 0.35
	_key.light_cull_mask = LAYER
	_key.light_volumetric_fog_energy = 0.0
	_key.shadow_enabled = true
	_key.shadow_caster_mask = LAYER
	_key.shadow_bias = 0.03
	_key.shadow_normal_bias = 0.6
	_key.shadow_blur = 1.6
	_key.shadow_opacity = 0.85
	add_child(_key)
	_bounce = _make(Color(1.0, 0.72, 0.52), BOUNCE, 3.5)
	_rim = _make(Color(0.35, 0.72, 1.0), 2.6, 4.5)
	_edge = ShaderMaterial.new()
	_edge.shader = load("res://look/shaders/hero_edge.gdshader")
	_edge.set_shader_parameter("color", Color(0.45, 0.8, 1.0))
	_edge.set_shader_parameter("strength", 0.5)
	_edge.set_shader_parameter("fill", 0.012)
	_pool = SpotLight3D.new()
	_pool.light_color = Color(0.82, 0.9, 1.0)
	_pool.light_energy = POOL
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
	_edge.set_shader_parameter("around", maxf(k, kick))
	_rim.light_energy = 2.6 * (1.0 + 0.6 * k + kick) * _share

## Harder rim when the background is on fire.
func set_heat(k: float) -> void:
	_key.light_energy = KEY * (1.0 + 0.3 * k) * _share
	_pool.light_energy = POOL * (1.0 + 1.6 * k) * _share # the arena floor is black: he carries his own patch of light
	_edge.set_shader_parameter("fill", lerpf(0.012, 0.006, k)) # dark cloth against flame reads by its edge
	_edge.set_shader_parameter("strength", lerpf(0.5, 0.8, k) + 0.75 * _over + 0.8 * _kick)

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
		mesh.layers = LAYER | (mesh.layers & Cinema.LAYER) # only this layer, so ground decals skip the hero
		if mesh.material_overlay == null:
			mesh.material_overlay = _edge
		# the board's own lights must not outshine his face
		for i in mesh.mesh.get_surface_count() if mesh.mesh else 0:
			var m := mesh.get_active_material(i) as BaseMaterial3D
			if m and m.emission_enabled and m.emission_energy_multiplier > 1.4:
				m.emission_energy_multiplier = 1.4
	var lamp := node as Light3D
	if lamp: # the underglow sits centimetres from the deck: let it light the ground, not burn out the board
		lamp.light_cull_mask &= ~LAYER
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
	_key.look_at_from_position(base + to_cam * 1.5 - right * 2.5 + Vector3(0.0, 3.0, 0.0), base + Vector3(0.0, 0.95, 0.0), Vector3.UP)
	_bounce.global_position = base + to_cam * 1.0 + right * 0.9 + Vector3(0.0, 0.25, 0.0)
	_pool.global_position = base - to_cam * 0.5 + Vector3(0.0, 4.6, 0.0)
	_rim.global_position = base - to_cam * 1.3 + right * 0.8 + Vector3(0.0, 2.0, 0.0)
