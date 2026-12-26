extends RefCounted
## Explosions and burning fuel. One call for a blast: Blast.at(where, size); far off it is drawn as one on the
## skyline. Blast.fire() lays a pool of burning fuel on the street. Everything is made once (warm()) and reused.

const U := preload("ai_util.gd")
const Fx := preload("fx.gd")
const DIR := "res://assets/tex/vfx/"
const FAR := 45.0 ## metres from the lens beyond which it is a light on the skyline and not a thing in the street
const NEAR_POOL := 3
const FAR_POOL := 3
const FIRES := 3
const CHUNKS := 6

static var _near: Array = []
static var _far: Array = []
static var _fires: Array = []
static var _n := 0
static var _f := 0
static var _p := 0


static func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


static func _build() -> void:
	if _near.size() > 0 and is_instance_valid(_near[0]):
		return
	_near.clear()
	_far.clear()
	_fires.clear()
	for i in NEAR_POOL:
		_near.append(Boom.new(false))
		_root().add_child(_near[i])
	for i in FAR_POOL:
		_far.append(Boom.new(true))
		_root().add_child(_far[i])
	for i in FIRES:
		_fires.append(Pool.new())
		_root().add_child(_fires[i])


## Behind the loading screen: every material here is drawn once, so none of them is built in a fight.
static func warm(spot: Vector3) -> void:
	_build()
	for i in NEAR_POOL:
		(_near[i] as Boom).play(spot, 0.6)
	for i in FAR_POOL:
		(_far[i] as Boom).play(spot, 0.6)
	for i in FIRES:
		(_fires[i] as Pool).light_up(spot, 0.6, 0.5, "", true)


static func clear() -> void:
	for b: Variant in _near + _far + _fires:
		if is_instance_valid(b):
			b.call("stop")


static func at(where: Vector3, size := 1.0) -> void:
	_build()
	var cam := _root().get_camera_3d()
	var far := cam != null and cam.global_position.distance_to(where) > FAR
	var boom: Boom
	if far:
		_f = (_f + 1) % FAR_POOL
		boom = _far[_f]
	else:
		_n = (_n + 1) % NEAR_POOL
		boom = _near[_n]
		Look.impact(1.0)
		if cam:
			var d := cam.global_position.distance_to(where)
			Juice.shake(clampf(0.75 * size * (1.0 - d / 30.0), 0.0, 0.7))
	boom.play(where, size)


## A pool of burning fuel `radius` metres across the middle, for `seconds`. `burnt`: it hurts nobody any more.
static func fire(where: Vector3, radius := 1.15, seconds := 3.6, by := "", burnt := false) -> Node3D:
	_build()
	_p = (_p + 1) % FIRES
	var pool: Pool = _fires[_p]
	pool.light_up(where, radius, seconds, by, burnt)
	return pool


# ---------------------------------------------------------------- materials

static var _mats: Dictionary = {}
static var _ramps: Dictionary = {}


static func _mat(file: String, key: String, params: Dictionary = {}, priority := 0) -> ShaderMaterial:
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(DIR + file + ".gdshader")
		for k: String in params:
			var v: Variant = params[k]
			if v is String and (v as String).ends_with(".png"):
				v = load(DIR + v)
				if v == null: # a tree that was not imported: the shader then draws nothing, and this says why
					push_error("effects: %s did not load for %s (godot --headless --import)" % [params[k], key])
			m.set_shader_parameter(k, v)
		m.render_priority = priority
		_mats[key] = m
	return _mats[key]


static func _ramp(points: Array) -> CurveTexture:
	if not _ramps.has(points):
		var c := Curve.new()
		c.max_value = 4.0
		for p: Vector2 in points:
			c.add_point(p)
		var t := CurveTexture.new()
		t.curve = c
		_ramps[points] = t
	return _ramps[points]


static func _life() -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _cloud(parent: Node3D, mat: Material, amount: int, life: float, once: bool, quad := Vector2.ONE) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.color_ramp = _life()
	pm.gravity = Vector3.ZERO
	var q := QuadMesh.new()
	q.size = quad
	q.material = mat
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = amount
	p.lifetime = life
	p.one_shot = once
	p.local_coords = false
	p.fixed_fps = 0
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -6, -30), Vector3(60, 60, 60))
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	parent.add_child(p)
	return p


static func _floor_quad(parent: Node3D, what: int, size: Vector2, priority: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = _mat("ground", "ground%d" % what, {"what": what, "noise_tex": Look.texture("noise.png")}, priority)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.visible = false
	parent.add_child(mi)
	return mi


static func _lamp(parent: Node3D, color: Color, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = reach
	l.light_specular = 0.6
	l.light_volumetric_fog_energy = 0.0
	l.visible = false
	parent.add_child(l)
	return l


static func _lay(mi: MeshInstance3D, pos: Vector3, scale_: float, age := 0.0, power := 1.0, seed_ := 0.0) -> void:
	mi.visible = true
	mi.global_transform = Transform3D(Basis.from_scale(Vector3(scale_, 1.0, scale_)), pos)
	mi.set_instance_shader_parameter("age", age)
	mi.set_instance_shader_parameter("power", power)
	mi.set_instance_shader_parameter("seed", seed_)


class Boom extends Node3D:
	const BURN := 14.0 ## seconds the scorch stays
	var far := false
	var t := 99.0
	var size := 1.0
	var ground := 0.0
	var _ball: GPUParticles3D
	var _smoke: GPUParticles3D
	var _skirt: GPUParticles3D
	var _sparks: GPUParticles3D
	var _flash: MeshInstance3D
	var _ring: MeshInstance3D
	var _glow: MeshInstance3D
	var _scorch: MeshInstance3D
	var _light: OmniLight3D
	var _chunks: Array[MeshInstance3D] = []
	var _trails: Array[GPUParticles3D] = []
	var _vel: PackedVector3Array = []
	var _spin: PackedVector3Array = []
	var _smoked := false
	var _mine := 0.0

	func _init(far_: bool) -> void:
		far = far_

	func _ready() -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var Blast: GDScript = load("res://ai/blast.gd")
		var fire: ShaderMaterial = Blast.call("_mat", "fire", "ball", {"flip": "puff.png", "energy": 2.7}, 1)
		var soot: ShaderMaterial = Blast.call("_mat", "smoke", "soot", {"flip": "puff.png", "dense": 0.7, "glow": 0.55, "span": Vector2(0.03, 0.58), "thin": 1.1}, 0)
		var dust: ShaderMaterial = Blast.call("_mat", "smoke", "dust", {"flip": "puff.png", "dense": 0.5, "glow": 0.12}, -1)
		_ball = Blast.call("_cloud", self, fire, 9 if far else 13, 1.3 if far else 0.95, true)
		_ball.explosiveness = 0.9
		_smoke = Blast.call("_cloud", self, soot, 11 if far else 18, 6.0 if far else 3.4, true)
		_smoke.explosiveness = 0.55
		_light = Blast.call("_lamp", self, Color(1.0, 0.55, 0.2), 17.0)
		_flash = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		_flash.mesh = q
		_flash.material_override = Blast.call("_mat", "flash", "heart", {"mode": 1}, 3)
		_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flash)
		if not far:
			_skirt = Blast.call("_cloud", self, dust, 14, 1.3, true)
			_skirt.explosiveness = 0.95
			_sparks = VFX._chips(self, 80, 1.3, Vector3.UP, 0.95, 12.0, 1.6, -1.0)
			_sparks.one_shot = true
			_sparks.emitting = false
			_ring = Blast.call("_floor_quad", self, 2, Vector2(2, 2), 2)
			_glow = Blast.call("_floor_quad", self, 4, Vector2(2, 2), 1)
			_scorch = Blast.call("_floor_quad", self, 3, Vector2(2, 2), -3)
			var chunk := Fx.chunk_mesh()
			var trail: ShaderMaterial = Blast.call("_mat", "smoke", "trail", {"flip": "puff.png", "dense": 0.6, "glow": 0.25}, 0)
			for i in CHUNKS:
				var mi := MeshInstance3D.new()
				mi.mesh = chunk
				mi.top_level = true
				mi.visible = false
				mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				add_child(mi)
				_chunks.append(mi)
				var p: GPUParticles3D = Blast.call("_cloud", self, trail, 18, 0.55, false)
				p.top_level = true
				var pm := p.process_material as ParticleProcessMaterial
				pm.emission_sphere_radius = 0.04
				pm.initial_velocity_max = 0.25
				pm.scale_min = 0.22
				pm.scale_max = 0.42
				pm.scale_curve = Blast.call("_ramp", [Vector2(0, 0.45), Vector2(1, 1.7)])
				pm.color = Color(0.2, 0.15, 0.13)
				_trails.append(p)
		_vel.resize(CHUNKS)
		_spin.resize(CHUNKS)
		stop()

	func play(where: Vector3, size_: float) -> void:
		var Blast: GDScript = load("res://ai/blast.gd")
		global_position = where
		set_process(true)
		visible = true
		var cam := get_viewport().get_camera_3d()
		var away := cam.global_position.distance_to(where) if cam else 12.0
		# right at the lens a full one is a white screen
		size = size_ * clampf(away / 7.0, 0.55, 1.0)
		ground = U.ground_y(self, where)
		var high := where.y - ground
		t = 0.0
		_smoked = false
		_mine = Fx.Dice.r.randf()
		var s := size * (3.2 if far else 1.0)
		_shape(_ball, 0.5 * s, 0.8 * s, 4.6 * s, 4.0 * s, Vector3(0, 2.4, 0), 1.5 * s, 2.5 * s, [Vector2(0, 0.35), Vector2(0.2, 1.0), Vector2(1, 1.45)], Color.WHITE)
		_shape(_smoke, 0.75 * s, 0.6 * s, 2.8 * s, 0.9, Vector3(0.25, 1.4 if far else 1.35, 0), 1.3 * s, 2.5 * s, [Vector2(0, 0.3), Vector2(0.22, 0.95), Vector2(1, 2.0)], Color(0.34, 0.2, 0.15) if far else Color(0.22, 0.19, 0.19))
		Fx.Dice.again(_ball)
		Fx.Dice.again(_smoke)
		var calm := Look.gentle()
		_flash.visible = true
		_flash.scale = Vector3.ONE * size * (20.0 if far else 4.6)
		_flash.set_instance_shader_parameter("seed", _mine * 40.0)
		_flash.set_instance_shader_parameter("power", (0.3 if calm else 1.0) * clampf(away / 10.0, 0.3, 1.0)) # near the lens it was a white screen
		_light.visible = not far
		_light.position = Vector3(0, 0.9, 0)
		if far:
			return
		var pm := _skirt.process_material as ParticleProcessMaterial
		_skirt.global_position = Vector3(where.x, ground + 0.25, where.z)
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		pm.emission_ring_axis = Vector3.UP
		pm.emission_ring_radius = 0.7 * size
		pm.emission_ring_inner_radius = 0.3 * size
		pm.emission_ring_height = 0.1
		pm.direction = Vector3(1, 0.05, 0)
		pm.radial_velocity_min = 4.0 * size
		pm.radial_velocity_max = 8.0 * size
		pm.initial_velocity_min = 0.0
		pm.initial_velocity_max = 0.4
		pm.damping_min = 6.0
		pm.damping_max = 9.0
		pm.scale_min = 0.8 * size
		pm.scale_max = 1.5 * size
		pm.scale_curve = Blast.call("_ramp", [Vector2(0, 0.5), Vector2(1, 1.7)])
		pm.color = Color(0.14, 0.125, 0.125)
		Fx.Dice.again(_skirt)
		var sp := _sparks.process_material as ShaderMaterial
		sp.set_shader_parameter("floor_y", ground + 0.02)
		sp.set_shader_parameter("speed", 11.0 * size)
		Fx.Dice.again(_sparks)
		var grounded := high < 2.5
		_ring.visible = grounded
		_scorch.visible = grounded
		_glow.visible = grounded
		for i in CHUNKS:
			var a := TAU * (i + Fx.Dice.r.randf()) / CHUNKS
			_vel[i] = Vector3(cos(a) * Fx.Dice.r.randf_range(3.0, 7.5), Fx.Dice.r.randf_range(4.0, 9.0), sin(a) * Fx.Dice.r.randf_range(3.0, 7.5)) * sqrt(size)
			_spin[i] = Vector3(Fx.Dice.r.randf_range(-11, 11), Fx.Dice.r.randf_range(-11, 11), Fx.Dice.r.randf_range(-11, 11))
			_chunks[i].visible = true
			_chunks[i].global_transform = Transform3D(Basis.from_euler(_spin[i]).scaled(Vector3.ONE * Fx.Dice.r.randf_range(0.8, 1.5) * size), where)
			_trails[i].global_position = where
			Fx.Dice.again(_trails[i])
			_trails[i].emitting = true

	func _shape(p: GPUParticles3D, radius: float, slow: float, fast: float, drag: float, lift: Vector3, small: float, big: float, curve: Array, color: Color) -> void:
		var pm := p.process_material as ParticleProcessMaterial
		pm.emission_sphere_radius = radius
		pm.initial_velocity_min = slow
		pm.initial_velocity_max = fast
		pm.damping_min = drag
		pm.damping_max = drag * 1.6
		pm.gravity = lift
		pm.scale_min = small
		pm.scale_max = big
		pm.scale_curve = load("res://ai/blast.gd").call("_ramp", curve)
		pm.color = color

	func stop() -> void:
		t = 99.0
		for p: GPUParticles3D in [_ball, _smoke, _skirt, _sparks] + _trails:
			if p:
				p.emitting = false
		for n: Node3D in [_flash, _ring, _glow, _scorch, _light] + _chunks:
			if n:
				n.visible = false
		set_process(false)
		visible = false

	func _process(delta: float) -> void:
		t += delta
		var Blast: GDScript = load("res://ai/blast.gd")
		_flash.set_instance_shader_parameter("age", clampf(t / (0.55 if far else 0.17), 0.0, 1.0))
		_flash.visible = t < (0.55 if far else 0.17)
		var calm := Look.gentle()
		if not far:
			# white-hot for a frame or two, then the fire in the smoke lights the street from inside, guttering
			var near := 1.0 - 0.45 * Look.fight
			var e := 6.0 * exp(-t * 14.0) + 3.4 * exp(-t * 2.0) * (0.8 + 0.2 * sin(t * 41.0) * sin(t * 17.0 + _mine * 9.0))
			_light.light_energy = e * near * (0.25 if calm else 1.0) * size
			_light.position.y = 0.9 + t * 1.6
			_light.light_color = Color(1.0, 0.72, 0.4).lerp(Color(1.0, 0.36, 0.08), clampf(t * 2.5, 0.0, 1.0))
			_light.visible = t < 2.4
			var floor_at := Vector3(global_position.x, ground, global_position.z)
			if _ring.visible:
				Blast.call("_lay", _ring, floor_at + Vector3.UP * 0.035, 7.5 * size, clampf(t / 0.75, 0.0, 1.0), 1.0, _mine)
				_ring.visible = t < 0.75
			if _glow.visible:
				Blast.call("_lay", _glow, floor_at + Vector3.UP * 0.02, 4.5 * size, clampf(t / 0.9, 0.0, 1.0), near * (0.3 if calm else 1.1), _mine)
				_glow.visible = t < 0.9
			if _scorch.visible:
				Blast.call("_lay", _scorch, floor_at + Vector3.UP * 0.012, 2.3 * size, clampf(t / BURN, 0.0, 1.0), 1.0, _mine)
			for i in CHUNKS:
				var c := _chunks[i]
				if not c.visible:
					continue
				var v := _vel[i]
				v.y -= 15.0 * delta
				var at := c.global_position + v * delta
				if at.y < ground + 0.07:
					at.y = ground + 0.07
					v = Vector3(v.x * 0.45, -v.y * 0.3, v.z * 0.45)
					_spin[i] *= 0.4
					_trails[i].emitting = false
					if v.length() < 1.2:
						v = Vector3.ZERO
						_spin[i] = Vector3.ZERO
				_vel[i] = v
				var b := c.global_basis
				if _spin[i].length_squared() > 0.01:
					b = Basis(_spin[i].normalized(), _spin[i].length() * delta) * b
				c.global_transform = Transform3D(b, at)
				if _trails[i].emitting:
					_trails[i].global_position = at
				if t > 1.0:
					_trails[i].emitting = false
				if t > 2.6:
					c.visible = false
		if t > (6.5 if far else BURN):
			stop()


class Pool extends Node3D:
	var t := 99.0
	var radius := 1.15
	var seconds := 3.6
	var by := ""
	var burnt := false
	var _flames: GPUParticles3D
	var _core: GPUParticles3D
	var _smoke: GPUParticles3D
	var _embers: GPUParticles3D
	var _fuel: MeshInstance3D
	var _mirror: MeshInstance3D
	var _light: OmniLight3D
	var _mine := 0.0

	func _ready() -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var Blast: GDScript = load("res://ai/blast.gd")
		var tongue: ShaderMaterial = Blast.call("_mat", "flame", "tongue", {"flip": "flame.png", "energy": 1.55}, 2)
		var soot: ShaderMaterial = Blast.call("_mat", "smoke", "fuelsoot", {"flip": "puff.png", "dense": 0.75, "glow": 0.25}, 0)
		_flames = Blast.call("_cloud", self, tongue, 24, 0.75, false, Vector2(0.62, 0.8))
		_core = Blast.call("_cloud", self, tongue, 7, 0.65, false, Vector2(1.05, 1.5))
		_smoke = Blast.call("_cloud", self, soot, 9, 1.9, false)
		for p: GPUParticles3D in [_flames, _core]:
			var pm := p.process_material as ParticleProcessMaterial
			pm.initial_velocity_min = 0.0
			pm.initial_velocity_max = 0.25
			pm.gravity = Vector3(0, 0.7, 0)
			pm.scale_min = 0.25
			pm.scale_max = 1.35
			pm.scale_curve = Blast.call("_ramp", [Vector2(0, 0.25), Vector2(0.35, 1.0), Vector2(1, 0.3)])
			p.randomness = 0.6
		var sm := _smoke.process_material as ParticleProcessMaterial
		sm.initial_velocity_min = 0.3
		sm.initial_velocity_max = 0.8
		sm.spread = 20.0
		sm.gravity = Vector3(0.25, 0.9, 0)
		sm.scale_min = 0.6
		sm.scale_max = 1.2
		sm.scale_curve = Blast.call("_ramp", [Vector2(0, 0.3), Vector2(1, 1.9)])
		sm.color = Color(0.13, 0.1, 0.095)
		_embers = VFX._chips(self, 24, 1.1, Vector3.UP, 0.5, 3.2, 1.0, -0.6)
		_embers.one_shot = false
		_embers.explosiveness = 0.0
		_embers.emitting = false
		_fuel = Blast.call("_floor_quad", self, 0, Vector2(2, 2), -2)
		_mirror = Blast.call("_floor_quad", self, 1, Vector2(2, 2), -1)
		_light = Blast.call("_lamp", self, Color(1.0, 0.48, 0.14), 8.0)
		stop()

	func light_up(where: Vector3, radius_: float, seconds_: float, by_: String, burnt_: bool) -> void:
		var floor_at := Vector3(where.x, U.ground_y(self, where), where.z)
		global_position = floor_at
		radius = radius_
		seconds = seconds_
		by = by_
		burnt = burnt_
		t = 0.0
		_mine = Fx.Dice.r.randf()
		for p: GPUParticles3D in [_flames, _core, _smoke, _embers]:
			p.position = Vector3(0, 0.02 if p != _smoke else 0.8, 0)
			Fx.Dice.again(p)
			p.emitting = true
		(_embers.process_material as ShaderMaterial).set_shader_parameter("floor_y", floor_at.y + 0.02)
		_light.visible = true
		_light.position = Vector3(0, 0.6, 0)
		set_process(true)
		visible = true
		_process(0.0)

	func stop() -> void:
		t = 99.0
		for p: GPUParticles3D in [_flames, _core, _smoke, _embers]:
			p.emitting = false
		for n: Node3D in [_fuel, _mirror, _light]:
			n.visible = false
		set_process(false)
		visible = false

	func burning() -> bool:
		return t < seconds * 0.72

	func _process(delta: float) -> void:
		t += delta
		var Blast: GDScript = load("res://ai/blast.gd")
		var k := clampf(t / seconds, 0.0, 1.0)
		var grow := 1.0 - pow(1.0 - clampf(t / 0.4, 0.0, 1.0), 3.0)
		var strength := grow * (1.0 - smoothstep(0.55, 0.96, k))
		for p: GPUParticles3D in [_flames, _core]:
			var pm := p.process_material as ParticleProcessMaterial
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			pm.emission_ring_axis = Vector3.UP
			pm.emission_ring_height = 0.02
			pm.emission_ring_radius = radius * grow * (0.85 if p == _flames else 0.35) * (1.0 - 0.4 * smoothstep(0.55, 1.0, k))
			pm.emission_ring_inner_radius = 0.0
			p.amount_ratio = clampf(strength * 1.3, 0.08, 1.0)
		_flames.emitting = k < 0.88
		_core.emitting = k < 0.8
		_embers.emitting = k < 0.8
		_smoke.emitting = k < 0.92
		var flicker := 0.82 + 0.18 * sin(t * 33.0 + _mine * 7.0) * sin(t * 12.7)
		_light.light_energy = 3.4 * strength * flicker * (0.35 if Look.gentle() else 1.0)
		var floor_at := global_position
		Blast.call("_lay", _fuel, floor_at + Vector3.UP * 0.016, radius * 1.15, k, 1.0, _mine)
		var cam := get_viewport().get_camera_3d()
		if cam:
			# the reflection runs from under the flames toward the eye, as a mirror on the ground shows it
			var to := cam.global_position - floor_at
			to.y = 0.0
			to = to.normalized() if to.length_squared() > 0.01 else Vector3.BACK
			var basis_ := Basis(to.cross(Vector3.UP).normalized() * -radius * 1.0, Vector3.UP, to * radius * 2.3)
			_mirror.visible = true
			_mirror.global_transform = Transform3D(basis_, floor_at + to * radius * 1.95 + Vector3.UP * 0.028)
			_mirror.set_instance_shader_parameter("power", 0.5 * strength * flicker)
			_mirror.set_instance_shader_parameter("seed", _mine)
		# the line the fuel draws round itself (ground.gdshader) is where it bites
		if burning() and not burnt and t > 0.15:
			var p := U.player_pos()
			if Vector2(p.x - floor_at.x, p.z - floor_at.z).length() < radius * grow and absf(p.y - floor_at.y) < 0.5:
				burnt = U.hurt(3.0, floor_at, "light", by)
		if k >= 1.0 and t > seconds + 1.6:
			stop()
