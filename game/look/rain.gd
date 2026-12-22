extends Node3D
## Rain that travels with the camera: three lit streak layers with gusting wind, splash rings,
## kicked-up droplets and drips off the rails and ledges nearby. freeze() holds it for Overclock.

# radius, drops, width, length, alpha, fall speed, wind share
const LAYERS: Array = [[7.0, 320, 0.007, 0.34, 0.3, 17.0, 1.3], [18.0, 1900, 0.011, 0.85, 0.42, 22.0, 1.0], [42.0, 2400, 0.022, 1.8, 0.12, 27.0, 0.65]]
const WIND := Vector3(0.15, 0.0, 0.07)
const DRIP_POINTS := 96

var _layers: Array[GPUParticles3D] = []
var _splash: GPUParticles3D
var _drops: GPUParticles3D
var _drips: GPUParticles3D
var _cover: GPUParticlesCollisionHeightField3D
var _drip_map: ImageTexture
var _drip_wait := 0.0
var _time := 0.0
var _frozen := 0.0
var _quality_ratio := 1.0
var _heavy := 1.0 ## district share: The Cut is a downpour, Chrome Heights a drizzle

func _ready() -> void:
	for l: Array in LAYERS:
		var r: float = l[0]
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(r, 3.0, r)
		pm.spread = 3.5
		pm.initial_velocity_min = l[5] * 0.8
		pm.initial_velocity_max = l[5] * 1.2
		pm.gravity = Vector3.ZERO
		pm.scale_min = 0.55
		pm.scale_max = 1.5
		pm.color = Color(0.64, 0.74, 1.0, l[4])
		pm.color_initial_ramp = _ramp(Color(1, 1, 1, 0.15), Color(1, 1, 1, 1.0))
		var p := _emitter(pm, l[1], 0.62, _streak(l[2], l[3], 3.5), r + 8.0)
		p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		p.preprocess = 0.7
		p.randomness = 1.0
		_layers.append(p)

	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sm.emission_box_extents = Vector3(10.0, 0.0, 10.0)
	sm.gravity = Vector3.ZERO
	sm.scale_min = 0.45
	sm.scale_max = 1.4
	sm.color = Color(0.65, 0.75, 1.0, 1.0)
	sm.color_ramp = _ramp(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	var ring := PlaneMesh.new()
	ring.size = Vector2(0.13, 0.13)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = load("res://look/shaders/splash.gdshader")
	ring_mat.set_shader_parameter("glow", 0.07)
	ring_mat.set_shader_parameter("thickness", 0.13)
	ring_mat.set_shader_parameter("near", Vector2(2.5, 5.0)) # at the lens a ring is a washer lying on the street
	ring_mat.set_shader_parameter("strength", 0.95)
	ring.material = ring_mat
	_splash = _emitter(sm, 1600, 0.32, ring, 18.0)

	var dm := ParticleProcessMaterial.new()
	dm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dm.emission_box_extents = Vector3(8.0, 0.0, 8.0)
	dm.direction = Vector3.UP
	dm.spread = 35.0
	dm.initial_velocity_min = 0.6
	dm.initial_velocity_max = 1.5
	dm.gravity = Vector3(0.0, -9.8, 0.0)
	dm.color = Color(0.7, 0.8, 1.0, 0.7)
	_drops = _emitter(dm, 700, 0.25, _streak(0.012, 0.075, 1.0), 14.0)
	_drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY

	var img := Image.create_empty(DRIP_POINTS, 1, false, Image.FORMAT_RGBAF)
	_drip_map = ImageTexture.create_from_image(img)
	var fm := ParticleProcessMaterial.new()
	fm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	fm.emission_point_texture = _drip_map
	fm.emission_point_count = DRIP_POINTS
	fm.direction = Vector3.DOWN
	fm.spread = 0.0
	fm.initial_velocity_min = 0.1
	fm.initial_velocity_max = 0.6
	fm.gravity = Vector3(0.0, -9.8, 0.0)
	fm.color = Color(0.75, 0.86, 1.0, 0.7)
	_drips = _emitter(fm, 90, 0.42, _streak(0.011, 0.09, 1.0), 28.0)
	_drips.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_drips.randomness = 1.0
	_drips.visible = false

	# Roofs, bridge decks and awnings: a top-down height map around the camera swallows every drop
	# and splash beneath them, while rain outside an opening still shows. It is only re-rendered
	# when the camera crosses a grid step, so it costs next to nothing.
	_cover = GPUParticlesCollisionHeightField3D.new()
	_cover.size = Vector3(72.0, 40.0, 72.0)
	_cover.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	_cover.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_cover.heightfield_mask = 0xFFFFF & ~(1 << 10) # the hero is not a roof
	add_child(_cover)
	for p: GPUParticles3D in _layers + [_splash, _drops]:
		(p.process_material as ParticleProcessMaterial).collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
		p.collision_base_size = 0.01

func apply_quality(q: int) -> void:
	var ratio: float = [0.35, 0.7, 1.0][q]
	_quality_ratio = ratio
	_drips.amount_ratio = ratio
	set_heavy(_heavy)
	_drops.visible = q > 0

func set_heavy(k: float) -> void:
	_heavy = k
	var r := clampf(_quality_ratio * k, 0.05, 1.0)
	for p in _layers:
		p.amount_ratio = r
	_splash.amount_ratio = r
	_drops.amount_ratio = r

## Keep the drops off the rider: view-space centre and radius, applied in the rain shader.
func _shield(cam: Camera3D, g: Node) -> void:
	var player: Variant = g.get("player") if g else null
	var hero := Vector4.ZERO
	if player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree():
		var at := cam.global_transform.affine_inverse() * ((player as Node3D).get_global_transform_interpolated().origin + Vector3(0.0, 0.95, 0.0))
		if at.z < -0.5:
			hero = Vector4(at.x, at.y, at.z, 0.95)
	for p in _layers:
		((p.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("hero", hero)
	VFX.shield(hero)

## 0 = falling, 1 = hanging in the air (Overclock): slow, and drawn out into long thin lines.
func freeze(k: float) -> void:
	if absf(k - _frozen) < 0.02 and not (k == 0.0 and _frozen > 0.0):
		return
	_frozen = k
	for i in _layers.size():
		_layers[i].speed_scale = lerpf(1.0, 0.07, k)
		var q := _layers[i].draw_pass_1 as QuadMesh
		q.size = Vector2(float(LAYERS[i][2]) * lerpf(1.0, 1.25, k), float(LAYERS[i][3]) * lerpf(1.0, 2.2, k))
		(q.material as ShaderMaterial).set_shader_parameter("energy", 1.0 + k * 3.5)
	for p: GPUParticles3D in [_splash, _drops, _drips]:
		p.speed_scale = lerpf(1.0, 0.07, k)

static func _streak(width: float, length: float, near_fade: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	var m := ShaderMaterial.new()
	m.shader = load("res://look/shaders/rain.gdshader")
	m.set_shader_parameter("near_fade", near_fade)
	q.material = m
	return q

static func _ramp(from: Color, to: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

func _emitter(pm: ParticleProcessMaterial, amount: int, life: float, mesh: Mesh, reach: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.amount = amount
	p.lifetime = life
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.fixed_fps = 0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-reach, -22.0, -reach), Vector3(reach * 2.0, 34.0, reach * 2.0))
	add_child(p)
	return p

## Sample the rails near the camera so water can fall from their undersides.
func _find_drips(city: Node, eye: Vector3) -> void:
	var found: PackedVector3Array = []
	for rail: Object in city.get("rails"):
		var length: float = rail.get("length")
		var mid: Vector3 = rail.call("sample", length * 0.5)
		if mid.distance_to(eye) > length * 0.5 + 24.0:
			continue
		var d := randf()
		while d < length:
			var p: Vector3 = rail.call("sample", d)
			if p.y > 0.6 and p.distance_squared_to(eye) < 500.0:
				found.append(p)
			d += 0.9
	_drips.visible = not found.is_empty()
	if found.is_empty():
		return
	_drips.global_position = eye
	var img := Image.create_empty(DRIP_POINTS, 1, false, Image.FORMAT_RGBAF)
	for i in DRIP_POINTS:
		var p := found[randi() % found.size()] - eye
		img.set_pixel(i, 0, Color(p.x, p.y - 0.06, p.z))
	_drip_map.update(img)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_time += delta
	# wind leans and gusts; new drops pick up the current direction
	var gust := 1.0 + 0.9 * maxf(0.0, sin(_time * 0.53) * sin(_time * 0.21 + 1.3)) + 0.2 * sin(_time * 2.3)
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	for i in _layers.size():
		var r: float = LAYERS[i][0]
		var share: float = LAYERS[i][6]
		var pm := _layers[i].process_material as ParticleProcessMaterial
		pm.direction = (Vector3.DOWN + WIND * gust * share).normalized()
		_layers[i].global_position = eye + ahead * r * 0.7 + Vector3(0.0, 5.0, 0.0)
	_cover.global_position = Vector3(snappedf(eye.x, 6.0), snappedf(eye.y, 4.0), snappedf(eye.z, 6.0))
	var ground := 0.0
	var g := get_node_or_null("/root/G")
	_shield(cam, g)
	var city: Variant = g.get("city") if g else null
	var has_city: bool = city is Object and is_instance_valid(city)
	if has_city and city.has_method("ground_height"):
		ground = city.call("ground_height", eye.x, eye.z)
	var at := eye + ahead * 7.5
	_splash.global_position = Vector3(at.x, ground + 0.025, at.z)
	_drops.global_position = Vector3(at.x, ground + 0.03, at.z)
	_drip_wait -= delta
	if _drip_wait <= 0.0 and has_city and city.get("rails") != null:
		_drip_wait = 0.7
		_find_drips(city, eye)
