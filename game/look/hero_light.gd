extends Node3D
## Character lighting that follows the camera: soft neutral key from camera-left-above, warm bounce
## from below, a cyan back light, a painted rim, and a soft pool on the ground so dark legs stand on a
## lighter floor. All but the pool is limited to the hero's meshes.

const Cinema := preload("res://look/cinema.gd")
const KEY := 1.65 ## a soft neutral base; the rest comes from the neon beside him
const BOUNCE := 0.35
const NEON := 1.35
const BACK := 1.5 ## his cyan back light: a line on shoulder and jaw, not a wash over the jacket
const FACE := 0.36 ## a small soft lamp of his own close to the lens side of his face: it opens eyes and cheeks that the key leaves dark
const POOL := 1.5
const LAYER := 1 << 10 ## render layer only the hero's meshes carry

var _key: SpotLight3D
var _bounce: OmniLight3D
var _rim: OmniLight3D
var _face: OmniLight3D
var _edge: ShaderMaterial
var _pool: SpotLight3D
var _scan := 0.0

var _share := 1.0
var _face_k := 1.0 ## how much stronger a stage wants the face lamp, and where it hangs: see set_face()
var _face_at := Vector2(0.35, 0.10) ## sideways of the lens line, metres over the head
var _neon: OmniLight3D ## the strongest sign round him, brought near
var _sign: Array = [Color.WHITE, Vector3.UP, 0.0]
var _sign_wait := 0.0

## The title hangs his own small lamp low, under his brow, and turns it up: it is for his eyes, not for more light.
func set_face(k: float = 1.0, at: Vector2 = Vector2(0.35, 0.10)) -> void:
	_face_k = k
	_face_at = at
	_face.light_energy = FACE * k * _share

## A film scene brings its own lamps: how much of these stays, 0..1.
func set_share(k: float) -> void:
	_share = k
	_key.light_energy = KEY * k
	_bounce.light_energy = BOUNCE * k
	_pool.light_energy = POOL * k
	_face.light_energy = FACE * _face_k * k
	for l: Light3D in [_key, _bounce, _pool, _rim, _neon, _face]:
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
	_key.shadow_blur = 2.4
	_key.shadow_opacity = 0.62 # his brow does not black out his eyes
	add_child(_key)
	_bounce = _make(Color(1.0, 0.72, 0.52), BOUNCE, 3.5)
	_rim = _make(Color(0.45, 0.76, 1.0), BACK, 4.5)
	_face = _make(Color(1.0, 0.95, 0.9), FACE, 1.15) # reaches head and collar, no further; casts nothing
	_face.omni_attenuation = 0.6
	_face.light_specular = 0.0 # it lay as a grey film over his irises
	_neon = _make(Color.WHITE, 0.0, 4.5)
	_neon.light_specular = 0.3 # a sign glints on wet leather
	_edge = Look.light("hero_edge", {"color": Color(0.45, 0.8, 1.0), "strength": 0.5, "fill": 0.012})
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

const EDGE := Color(0.45, 0.8, 1.0)
const APART := Color(1.0, 0.93, 0.82)
var _pieces: Array[AABB] = [] ## his own blue graffiti in the drain, as wide as his jacket is blue
var _apart := 0.0 ## 1 while he rides in front of one: his rim goes warm white, so he does not sink into it
var _over := 0.0
var _kick := 0.0

func set_pieces(list: Array[AABB]) -> void:
	_pieces = list

## True when the line from the lens through his chest runs on into one of the pieces.
static func before_piece(eye: Vector3, chest: Vector3, pieces: Array[AABB]) -> bool:
	if pieces.is_empty() or eye.is_equal_approx(chest):
		return false
	var end := chest + (chest - eye).normalized() * 16.0
	for box in pieces:
		if box.intersects_segment(chest, end):
			return true
	return false

func _set_apart(real: float, eye: Vector3, chest: Vector3) -> void:
	_apart = move_toward(_apart, 1.0 if before_piece(eye, chest, _pieces) else 0.0, real / 0.3)

## Overclock has its own colours.
func _apart_now() -> float:
	return smoothstep(0.0, 1.0, _apart) * (1.0 - clampf(maxf(_over, _kick), 0.0, 1.0))

## Overclock lives on him, not on the city: a bright blue-white rim and more back light.
func set_overclock(k: float, kick: float) -> void:
	_over = k
	_kick = kick
	_edge.set_shader_parameter("color", EDGE.lerp(Color(0.2, 0.75, 1.0), k).lerp(APART, _apart_now()))
	_edge.set_shader_parameter("around", maxf(k, kick))
	_rim.light_energy = BACK * (1.0 + 0.5 * k + kick) * _share

## Harder rim when the background is on fire.
func set_heat(k: float) -> void:
	_key.light_energy = KEY * (1.0 + 0.1 * k) * _share
	_pool.light_energy = POOL * (1.0 + 1.6 * k) * _share # the arena floor is black: he carries his own patch of light
	_edge.set_shader_parameter("fill", lerpf(0.012, 0.006, k)) # dark cloth against flame reads by its edge
	_edge.set_shader_parameter("strength", lerpf(lerpf(0.5, 0.8, k), 0.9, _apart_now()) + 0.75 * _over + 0.8 * _kick)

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

## The city's colour on him: a side light in the hue of the nearest signs, from where they are. As he rides past them
## it moves round him and changes. Never straight behind the lens: there it would iron him flat.
func _light_by_signs(real: float, base: Vector3, right: Vector3, to_cam: Vector3) -> void:
	_sign_wait -= real
	var look := get_tree().get_first_node_in_group("look_mirror")
	if look and _sign_wait <= 0.0:
		_sign_wait = 0.1
		var now: Array = look.call("around", base + Vector3.UP)
		var k := 0.25
		var hue: Color = now[0]
		hue.s = minf(hue.s, 0.8)
		_sign = [(_sign[0] as Color).lerp(hue, k), (_sign[1] as Vector3).lerp(now[1], k), lerpf(_sign[2], now[2], k)]
	var way := _sign[1] as Vector3
	way.y = 0.0
	way = way.normalized() if way.length() > 0.05 else right
	var facing := way.dot(to_cam)
	if facing > 0.5: # slide it round to the side it leans to
		way = (way - to_cam * (facing - 0.5) + right * (0.4 if way.dot(right) >= 0.0 else -0.4)).normalized()
	_neon.global_position = base + way * 1.7 + Vector3(0.0, 1.5, 0.0)
	_neon.light_color = _sign[0]
	_neon.light_energy = NEON * float(_sign[2]) * _share

## Meshes can arrive after this node (boards get rebuilt, models load late), so look again now and then.
func _tag(node: Node) -> void:
	var mesh := node as MeshInstance3D
	if mesh:
		Look.set_layers(mesh, LAYER | (mesh.layers & Cinema.LAYER)) # only this layer, so ground decals skip the hero
		if mesh.material_overlay == null and mesh.name != &"Stubble": # a lit edge on each hair of his beard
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
	_set_apart(delta / maxf(Engine.time_scale, 0.01), cam.global_position, base + Vector3(0.0, 1.2, 0.0))
	_key.look_at_from_position(base + to_cam * 1.5 - right * 2.5 + Vector3(0.0, 3.0, 0.0), base + Vector3(0.0, 0.95, 0.0), Vector3.UP)
	_light_by_signs(delta / maxf(Engine.time_scale, 0.01), base, right, to_cam)
	_bounce.global_position = base + to_cam * 1.0 + right * 0.9 + Vector3(0.0, 0.25, 0.0)
	_pool.global_position = base - to_cam * 0.5 + Vector3(0.0, 4.6, 0.0)
	_rim.global_position = base - to_cam * 1.7 + right * 0.7 + Vector3(0.0, 2.0, 0.0)
	var head := Face.star if Face.star.is_finite() and Face.star.distance_squared_to(base) < 9.0 else base + Vector3(0.0, 1.62, 0.0)
	_face.global_position = head + ((cam.get_camera_transform().origin - head).normalized() + right * _face_at.x).normalized() * 0.75 + Vector3(0.0, _face_at.y, 0.0)
