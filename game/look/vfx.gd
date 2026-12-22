class_name VFX
extends RefCounted
## Particle effects. sparks() and trail() return nodes the caller keeps; burst() cleans itself up.

const BLUE := Color("19b5ff")

static var _meshes: Dictionary = {}


## Grind sparks thrown back (+Z) and up from the node. Starts off: set .emitting while grinding.
static func sparks(parent: Node3D, color: Color) -> GPUParticles3D:
	var p := Sparks.new()
	p.setup(color)
	parent.add_child(p)
	return p

## Ribbon that follows target (child of it, drawn in world space). Set .active to start/stop laying it.
static func trail(target: Node3D, color: Color, width: float, seconds: float) -> Node3D:
	var r := Ribbon.new()
	r.color = color
	r.width = width
	r.seconds = seconds
	target.add_child(r)
	return r

static func burst(pos: Vector3, kind: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var host: Node = tree.current_scene if tree.current_scene else tree.root
	var n := Node3D.new()
	n.name = "Fx_" + kind
	host.add_child(n)
	n.global_position = pos
	var life := 1.2
	match kind:
		"land":
			_puffs(n, 22, 0.75, Color(0.32, 0.36, 0.48, 0.7), 4.5, 85.0, 0.55, 0.08)
			_streaks(n, 36, 0.45, Color(0.65, 0.8, 1.0, 0.7), 4.0, 70.0, 0.016, 0.14, 1.2)
			_ring(n, Color(0.55, 0.75, 1.0, 1.0), 4.0, 0.4)
		"bail_dust":
			_puffs(n, 30, 1.3, Color(0.3, 0.3, 0.38, 0.8), 3.5, 80.0, 1.0, 0.2)
			_streaks(n, 30, 0.6, Color(0.6, 0.75, 1.0, 0.6), 4.0, 70.0, 0.016, 0.14, 1.0)
		"coin":
			_quads(n, 9, 1.0, 0.3, 4.5, 35.0, _logo_mesh())
			_streaks(n, 24, 0.5, Color(1.0, 0.8, 0.3, 1.0), 4.5, 180.0, 0.02, 0.16, 4.0)
			_flash(n, Color(1.0, 0.75, 0.25), 2.5, 5.0, 0.35)
		"cash":
			life = 2.2
			_quads(n, 22, 1.8, 0.24, 5.5, 40.0, _bill_mesh())
			_quads(n, 6, 1.2, 0.26, 4.5, 30.0, _logo_mesh())
			_flash(n, Color(0.5, 1.0, 0.6), 1.8, 5.0, 0.4)
		"explosion":
			life = 3.5
			_fire(n, 22, 0.75, 4.0, 1.9, 1.0, Color(0.05, 0.035, 0.04, 1.0), 0.7, 3.0)
			_fire(n, 20, 2.6, 2.6, 2.6, 0.0, Color(0.035, 0.035, 0.05, 0.85), 1.0, 1.2)
			_streaks(n, 90, 1.0, Color(1.0, 0.65, 0.2, 1.0), 14.0, 180.0, 0.035, 0.45, 5.0)
			_quads(n, 24, 1.6, 0.16, 10.0, 80.0, _debris_mesh())
			_ring(n, Color(1.0, 0.7, 0.4, 1.0), 12.0, 0.35)
			_flash(n, Color(1.0, 0.55, 0.2), 10.0, 18.0, 0.7)
		"hit":
			_fire(n, 4, 0.18, 0.6, 0.55, 1.0, Color(0.1, 0.4, 1.0, 1.0), 0.1, 3.0)
			_streaks(n, 26, 0.35, Color(0.7, 0.9, 1.0, 1.0), 7.0, 180.0, 0.02, 0.25, 4.0)
			_flash(n, BLUE, 3.0, 5.0, 0.2)
		"ricochet":
			_streaks(n, 16, 0.3, Color(1.0, 0.8, 0.4, 1.0), 9.0, 120.0, 0.014, 0.28, 4.0)
			_flash(n, Color(1.0, 0.7, 0.3), 1.6, 3.0, 0.12)
		"spray":
			_puffs(n, 16, 0.9, Color(0.1, 0.7, 1.0, 0.75), 1.6, 40.0, 0.4, 0.05)
			_streaks(n, 20, 0.35, Color(0.2, 0.75, 1.0, 0.9), 3.0, 45.0, 0.012, 0.03, 1.5)
		_:
			push_warning("VFX.burst: unknown kind " + kind)
	tree.create_timer(life + 0.3).timeout.connect(n.queue_free)


# ---------------------------------------------------------------- pieces

static func _shader(name: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://look/shaders/" + name + ".gdshader")
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

static func _ramp(points: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 4.0
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t

static func _life_ramp() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

static func _one_shot(n: Node3D, pm: ParticleProcessMaterial, mesh: Mesh, amount: int, life: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.local_coords = false
	p.fixed_fps = 0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-12, -8, -12), Vector3(24, 20, 24))
	n.add_child(p)
	p.emitting = true
	return p

static func _base(speed: float, spread: float, gravity: float) -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = spread
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, gravity, 0)
	return pm

static func _fire(n: Node3D, amount: int, life: float, speed: float, size: float, fire: float, color: Color, radius: float, rise: float) -> void:
	var pm := _base(speed, 180.0, rise)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.damping_min = speed * 1.2
	pm.damping_max = speed * 1.8
	pm.scale_min = 0.7
	pm.scale_max = 1.25
	pm.scale_curve = _ramp([Vector2(0, 0.35), Vector2(0.25, 1.0), Vector2(1, 1.5)])
	pm.color = color
	pm.color_ramp = _life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _shader("fire", {"noise_tex": Look.texture("noise.png"), "fire": fire, "energy": 2.4})
	_one_shot(n, pm, q, amount, life)

static func _puffs(n: Node3D, amount: int, life: float, color: Color, speed: float, spread: float, size: float, radius: float) -> void:
	var pm := _base(speed, spread, 0.3)
	pm.direction = Vector3(0, 0.12, 0)
	pm.spread = 180.0 if spread > 60.0 else spread
	pm.flatness = 0.88 if spread > 60.0 else 0.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.damping_min = speed * 1.5
	pm.damping_max = speed * 2.2
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.scale_curve = _ramp([Vector2(0, 0.4), Vector2(1, 1.8)])
	pm.color = color
	pm.color_ramp = _life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = _shader("fire", {"noise_tex": Look.texture("noise.png"), "fire": 0.0, "softness": 0.9})
	_one_shot(n, pm, q, amount, life)

static func _streaks(n: Node3D, amount: int, life: float, color: Color, speed: float, spread: float, width: float, length: float, energy: float) -> void:
	var pm := _base(speed, spread, -12.0)
	pm.color = color
	pm.color_ramp = _life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	q.material = _shader("streak", {"energy": energy, "near_fade": 0.6})
	var p := _one_shot(n, pm, q, amount, life)
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY

static func _quads(n: Node3D, amount: int, life: float, size: float, speed: float, spread: float, mesh: Mesh) -> void:
	var pm := _base(speed, spread, -10.0)
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -360.0
	pm.angular_velocity_max = 360.0
	pm.particle_flag_rotate_y = true
	pm.scale_min = size * 0.7
	pm.scale_max = size * 1.2
	pm.scale_curve = _ramp([Vector2(0, 1.0), Vector2(0.8, 1.0), Vector2(1, 0.0)])
	_one_shot(n, pm, mesh, amount, life)

static func _ring(n: Node3D, color: Color, size: float, life: float) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3.ZERO
	pm.color = color
	pm.color_ramp = _life_ramp()
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	q.center_offset = Vector3(0, 0.04, 0)
	q.material = _shader("splash")
	_one_shot(n, pm, q, 1, life)

static func _flash(n: Node3D, color: Color, energy: float, reach: float, seconds: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.position.y = 0.4
	n.add_child(l)
	l.create_tween().tween_property(l, "light_energy", 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

static func _logo_mesh() -> Mesh:
	if not _meshes.has("logo"):
		var q := QuadMesh.new()
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/tex/logo.png")
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(1.6, 1.6, 1.6)
		q.material = m
		_meshes["logo"] = q
	return _meshes["logo"]

static func _bill_mesh() -> Mesh:
	if not _meshes.has("bill"):
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 0.45)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.2, 0.75, 0.35)
		m.emission_enabled = true
		m.emission = Color(0.1, 0.6, 0.25)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = m
		_meshes["bill"] = q
	return _meshes["bill"]

static func _debris_mesh() -> Mesh:
	if not _meshes.has("debris"):
		var b := BoxMesh.new()
		b.size = Vector3(1.0, 0.45, 0.7)
		b.material = Look.mat("metal_dark")
		_meshes["debris"] = b
	return _meshes["debris"]


class Sparks extends GPUParticles3D:
	var _light: OmniLight3D
	var _mat: ShaderMaterial

	func setup(color: Color) -> void:
		_mat = VFX._shader("spark", {"tint": color, "hot": color.lerp(Color.WHITE, 0.75)})
		process_material = _mat
		var q := QuadMesh.new()
		q.size = Vector2(0.018, 0.22)
		q.material = VFX._shader("streak", {"energy": 7.0, "near_fade": 0.6})
		draw_pass_1 = q
		amount = 110
		lifetime = 0.65
		randomness = 1.0
		local_coords = false
		fixed_fps = 0
		emitting = false
		transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visibility_aabb = AABB(Vector3(-8, -6, -8), Vector3(16, 12, 16))
		_light = OmniLight3D.new()
		_light.light_color = color
		_light.omni_range = 4.0
		_light.position.y = 0.25
		_light.visible = false
		add_child(_light)

	func _process(_delta: float) -> void:
		_light.visible = emitting
		if emitting:
			_light.light_energy = randf_range(0.8, 2.4)
			_mat.set_shader_parameter("floor_y", global_position.y - 0.9)


class Ribbon extends MeshInstance3D:
	var color := Color.WHITE
	var width := 0.1
	var seconds := 0.4
	var active := true
	var _points: PackedVector3Array = []
	var _ages: PackedFloat32Array = []
	var _mesh := ImmediateMesh.new()

	func _ready() -> void:
		top_level = true
		global_transform = Transform3D.IDENTITY
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		mesh = _mesh
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		material_override = VFX._shader("ribbon")

	func _process(delta: float) -> void:
		var head := (get_parent() as Node3D).get_global_transform_interpolated().origin
		for i in _ages.size():
			_ages[i] += delta
		while _ages.size() > 0 and _ages[0] > seconds:
			_ages.remove_at(0)
			_points.remove_at(0)
		if active and (_points.is_empty() or _points[-1].distance_squared_to(head) > 0.0025):
			# a teleport must not stretch a ribbon across the map
			if not _points.is_empty() and _points[-1].distance_squared_to(head) > 64.0:
				_points.clear()
				_ages.clear()
			_points.append(head)
			_ages.append(0.0)
		_mesh.clear_surfaces()
		var cam := get_viewport().get_camera_3d()
		if _points.size() < 2 or cam == null:
			return
		var eye := cam.global_position
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in _points.size():
			var at := _points[i]
			var along := _points[mini(i + 1, _points.size() - 1)] - _points[maxi(i - 1, 0)]
			var side := along.cross(eye - at).normalized()
			var fade := 1.0 - _ages[i] / seconds
			_mesh.surface_set_color(Color(color.r, color.g, color.b, color.a * fade))
			for v in 2:
				_mesh.surface_set_uv(Vector2(fade, float(v)))
				_mesh.surface_add_vertex(at + side * width * (0.3 + 0.7 * fade) * (float(v) - 0.5))
		_mesh.surface_end()
