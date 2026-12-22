extends Node3D
## Rain that travels with the camera: three streak layers, splash rings and kicked-up droplets.

# radius, drops, width, length, alpha
const LAYERS: Array = [[7.0, 450, 0.007, 0.45, 0.28], [18.0, 2200, 0.013, 0.85, 0.32], [42.0, 2600, 0.032, 1.7, 0.18]]
const FALL := Vector3(0.09, -1.0, 0.04)

var _layers: Array[GPUParticles3D] = []
var _splash: GPUParticles3D
var _drops: GPUParticles3D

func _ready() -> void:
	for l: Array in LAYERS:
		var r: float = l[0]
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(r, 3.0, r)
		pm.direction = FALL.normalized()
		pm.spread = 1.0
		pm.initial_velocity_min = 19.0
		pm.initial_velocity_max = 25.0
		pm.gravity = Vector3.ZERO
		var p := _emitter(pm, l[1], 0.62, _streak(l[2], l[3], 1.0, 3.5), r + 6.0)
		pm.color = Color(0.62, 0.74, 1.0, l[4])
		p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		p.preprocess = 0.7
		_layers.append(p)

	var sm := ParticleProcessMaterial.new()
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sm.emission_box_extents = Vector3(13.0, 0.0, 13.0)
	sm.gravity = Vector3.ZERO
	sm.scale_min = 0.45
	sm.scale_max = 1.4
	sm.color = Color(0.65, 0.75, 1.0, 1.0)
	sm.color_ramp = _fade()
	var ring := PlaneMesh.new()
	ring.size = Vector2(0.075, 0.075)
	var ring_mat := ShaderMaterial.new()
	ring_mat.shader = load("res://look/shaders/splash.gdshader")
	ring.material = ring_mat
	_splash = _emitter(sm, 800, 0.3, ring, 18.0)

	var dm := ParticleProcessMaterial.new()
	dm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dm.emission_box_extents = Vector3(9.0, 0.0, 9.0)
	dm.direction = Vector3.UP
	dm.spread = 35.0
	dm.initial_velocity_min = 0.6
	dm.initial_velocity_max = 1.5
	dm.gravity = Vector3(0.0, -9.8, 0.0)
	dm.color = Color(0.7, 0.8, 1.0, 0.3)
	_drops = _emitter(dm, 350, 0.25, _streak(0.012, 0.07, 1.0, 1.0), 14.0)
	_drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY

func apply_quality(q: int) -> void:
	var ratio: float = [0.35, 0.7, 1.0][q]
	for p in _layers:
		p.amount_ratio = ratio
	_splash.amount_ratio = ratio
	_drops.amount_ratio = ratio
	_drops.visible = q > 0

static func _streak(width: float, length: float, energy: float, near_fade: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	var m := ShaderMaterial.new()
	m.shader = load("res://look/shaders/streak.gdshader")
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("near_fade", near_fade)
	q.material = m
	return q

static func _fade() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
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
	p.visibility_aabb = AABB(Vector3(-reach, -22.0, -reach), Vector3(reach * 2.0, 30.0, reach * 2.0))
	add_child(p)
	return p

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	for i in _layers.size():
		var r: float = LAYERS[i][0]
		_layers[i].global_position = eye + ahead * r * 0.7 + Vector3(0.0, 5.0, 0.0)
	var ground := 0.0
	var g := get_node_or_null("/root/G")
	var city: Variant = g.get("city") if g else null
	if city is Object and is_instance_valid(city) and city.has_method("ground_height"):
		ground = city.call("ground_height", eye.x, eye.z)
	var at := eye + ahead * 9.0
	_splash.global_position = Vector3(at.x, ground + 0.025, at.z)
	_drops.global_position = Vector3(at.x, ground + 0.03, at.z)
