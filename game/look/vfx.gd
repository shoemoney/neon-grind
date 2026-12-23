class_name VFX
extends RefCounted
## Particle effects. sparks() and trail() return nodes the caller keeps; burst() cleans itself up.

const Plain := preload("res://look/plain.gd")
const BLUE := Color("19b5ff")

static var _meshes: Dictionary = {}
static var _smoke_mats: Dictionary = {} ## density -> material
static var _fire_mats: Dictionary = {} ## shared, so Look can keep the rider clear of every fireball
static var _kept: Dictionary = {} ## kind -> resources of its first burst
const STRIKES := 6
static var _strikes: Array = []
static var _strike_i := 0


## Grind sparks thrown back (+Z) and up from the node. Starts off: set .emitting while grinding.
static func sparks(parent: Node3D, color: Color) -> GPUParticles3D:
	var p := Sparks.new()
	p.setup(color)
	parent.add_child(p)
	return p

## Water thrown off a wheel toward the node's +Z. Starts off: set .emitting while rolling.
static func spray_emitter(parent: Node3D, amount: int, life: float, spread: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.14, 0.01, 0.06)
	pm.direction = Vector3(0.0, 0.55, 1.0).normalized()
	pm.spread = spread * 60.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 3.4
	pm.gravity = Vector3(0.0, -10.0, 0.0)
	pm.color = Color(0.6, 0.72, 0.95, 0.4)
	pm.color_ramp = _life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(0.007, 0.06) # fine droplets, not confetti
	q.material = _shader("streak", {"energy": 0.6, "near_fade": 2.4})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.fixed_fps = 0
	p.emitting = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 8, 12))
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
	n.add_to_group("look_fx")
	host.add_child(n)
	n.global_position = pos
	var life := 1.2
	match kind:
		"land":
			# water and dust kicked out in a low ring
			_ring(n, Color(0.6, 0.72, 0.95, 1.0), 2.2, 0.26, 0.3, 0.09)
			_splash_crown(n, 80, 0.38, 3.6)
			_puffs(n, 10, 0.42, Color(0.36, 0.37, 0.42, 0.26), 3.8, 85.0, 0.34, 0.18)
		"shockwave":
			life = 0.7
			_ring(n, Color(0.55, 0.82, 1.0, 1.0), 4.4, 0.3, 0.42, 0.045)
			_ring(n, Color(0.6, 0.72, 0.95, 1.0), 2.6, 0.22, 0.3, 0.1)
			_splash_crown(n, 130, 0.45, 5.4)
			_puffs(n, 14, 0.5, Color(0.36, 0.37, 0.42, 0.3), 5.0, 85.0, 0.4, 0.2)
		"boost":
			# kicked off the tail: ring behind the wheels, streaks and a wink of blue
			life = 0.5
			_ring(n, Color(0.3, 0.78, 1.0, 1.0), 2.4, 0.22, 0.5, 0.06)
			_streaks(n, 22, 0.24, Color(0.35, 0.8, 1.0, 1.0), 7.0, 70.0, 0.012, 0.3, 2.2)
			_flash(n, Color(0.2, 0.7, 1.0), 1.4, 4.0, 0.2)
		"overclock":
			life = 0.8
			_ring(n, Color(0.3, 0.8, 1.0, 1.0), 9.0, 0.5, 0.55, 0.03)
			_ring(n, Color(0.8, 0.95, 1.0, 1.0), 4.0, 0.3, 0.45, 0.05)
			_streaks(n, 40, 0.45, Color(0.3, 0.8, 1.0, 1.0), 9.0, 28.0, 0.014, 0.5, 2.4)
			_flash(n, Color(0.2, 0.72, 1.0), 3.0, 8.0, 0.35)
		"bail_dust":
			_splash_crown(n, 40, 0.55, 3.0)
			_smoke(n, 10, 0.7, 2.6, 0.5, Color(0.28, 0.27, 0.28, 0.4), 0.22, 0.5)
		"coin":
			life = 1.0
			_tumble(n, 4, 0, 2.6)
			_streaks(n, 8, 0.25, Color(1.0, 0.78, 0.38, 0.8), 2.6, 180.0, 0.008, 0.06, 1.2)
		"cash":
			life = 2.6
			_tumble(n, 3, 14, 3.8)
			_flash(n, Color(0.6, 1.0, 0.65), 0.7, 3.0, 0.25)
		"explosion":
			life = 2.0
			Look.impact(1.0)
			_fire(n, 15, 0.55, 4.4, 1.5, 1.0, Color(0.05, 0.035, 0.04, 1.0), 0.55, 3.0)
			_smoke(n, 14, 0.8, 3.6, 1.0, Color(0.16, 0.15, 0.18, 0.55), 0.5, 1.8)
			_chips(n, 70, 1.3, Vector3(0.0, 0.8, 0.0), 0.95, 11.0, 1.8, -1.0)
			_streaks(n, 24, 0.4, Color(1.0, 0.65, 0.2, 1.0), 16.0, 180.0, 0.03, 0.6, 3.0)
			_quads(n, 16, 1.3, 0.13, 10.0, 80.0, _debris_mesh())
			_ring(n, Color(1.0, 0.7, 0.4, 1.0), 12.0, 0.35)
			var near := 1.0 - 0.5 * Look.fight # with enemies about the floor carries their warnings: no orange wash over them
			_flash(n, Color(1.0, 0.62, 0.3), 7.0 * near, 14.0 * near, 0.35)
			_flash(n, Color(1.0, 0.52, 0.24), 3.0 * near, 9.0 * near, 1.5) # the fire inside lights the smoke from below while it climbs
		"hit":
			Look.impact(0.3)
			life = 0.7
			_star(n, 0.45, 0.05)
			_chips(n, 22, 0.55, Vector3.UP * 0.6, 0.9, 6.0, 1.0, -1.2)
			_smoke(n, 4, 0.45, 1.2, 0.3, Color(0.3, 0.3, 0.34, 0.32), 0.08, 0.5)
			_flash(n, Color(1.0, 0.9, 0.76), 1.8, 3.4, 0.12)
		"smash": # something big and hard is struck: a mast, the throne
			Look.impact(0.5)
			life = 1.5
			_star(n, 1.7, 0.09)
			_chips(n, 70, 1.0, Vector3.UP * 0.7, 0.95, 11.0, 2.4, -1.6)
			_streaks(n, 22, 0.32, Color(1.0, 0.86, 0.62, 1.0), 16.0, 180.0, 0.035, 0.7, 2.8)
			_quads(n, 8, 0.9, 0.07, 7.5, 80.0, _debris_mesh())
			_smoke(n, 11, 0.75, 2.4, 0.75, Color(0.36, 0.38, 0.48, 0.55), 0.2, 0.8)
			_flash(n, Color(1.0, 0.92, 0.78), 7.0, 9.0, 0.2) # white: gold and red on the floor are warnings
		"ricochet":
			_star(n, 0.55, 0.06)
			_chips(n, 18, 0.45, Vector3.UP * 0.5, 0.9, 7.0, 1.0, -1.2)
			_flash(n, Color(1.0, 0.7, 0.3), 1.2, 3.0, 0.12)
		"spray":
			_puffs(n, 10, 0.7, Color(0.1, 0.6, 0.95, 0.45), 1.4, 35.0, 0.3, 0.05)
			_streaks(n, 18, 0.3, Color(0.3, 0.75, 1.0, 0.8), 3.0, 40.0, 0.01, 0.03, 1.2)
		_:
			push_warning("VFX.burst: unknown kind " + kind)
	_keep(kind, n)
	tree.create_timer(life + 0.3, false).timeout.connect(n.queue_free)

## A blow that lands: hot chips thrown along it that fall, bounce and cool, a wink of light on both men and the
## floor, and a breath of dust that takes that light. Warm white whoever is hit: blue is the skater's own, red the
## warning. From a pool, so a brawl builds nothing.
static func strike(pos: Vector3, dir: Vector3, size := 1.0) -> void:
	if _strikes.size() > 0 and not is_instance_valid(_strikes[0]):
		_strikes.clear()
	if _strikes.size() < STRIKES:
		var fresh := Strike.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(fresh)
		_strikes.append(fresh)
	_strike_i = (_strike_i + 1) % _strikes.size()
	(_strikes[_strike_i] as Strike).play(pos, dir, size)

## Holds on to the first burst's materials. A particle or surface shader is thrown away with its last
## material, so without this every explosion after a quiet spell would compile from scratch and hitch.
static func _keep(kind: String, n: Node3D) -> void:
	if _kept.has(kind):
		return
	var held: Array[Resource] = []
	for child in n.get_children():
		if child is GPUParticles3D:
			held.append(child.process_material)
			held.append(child.draw_pass_1)
		elif child is MeshInstance3D:
			held.append(child.material_override)
	_kept[kind] = held

## View-space centre and radius of the rider, fed by the rain every frame; `behind`: the same for Voss, whom no smoke hides.
static func shield(hero: Vector4, behind := Vector4.ZERO) -> void:
	for m: ShaderMaterial in _smoke_mats.values():
		m.set_shader_parameter("clear_of", behind)
	for m: ShaderMaterial in _fire_mats.values():
		m.set_shader_parameter("hero", hero)

## Every burst kind, for the warm-up.
const KINDS: PackedStringArray = ["land", "shockwave", "boost", "overclock", "bail_dust", "coin", "cash", "explosion", "hit", "ricochet", "spray", "smash"]

## Drops every burst still in the air: warm-up smoke must not hang in front of the first frame of play.
static func clear() -> void:
	for n in (Engine.get_main_loop() as SceneTree).get_nodes_in_group("look_fx"):
		n.queue_free()


# ---------------------------------------------------------------- pieces

static func _shader(name: String, params: Dictionary = {}) -> ShaderMaterial:
	if Look.LIGHTS.has(name):
		return Look.light(name, params)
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

static func _one_shot(n: Node3D, pm: Material, mesh: Mesh, amount: int, life: float) -> GPUParticles3D:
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
	if fire <= 0.0: # smoke alone is the lit kind, for everybody who asks
		_smoke(n, ceili(amount * 0.7), minf(life, 1.1), speed * 0.8, size * 0.55, Color(color.r, color.g, color.b, 0.5), radius * 0.7, rise)
		return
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
	if not _fire_mats.has(fire):
		_fire_mats[fire] = _shader("fire", {"noise_tex": Look.texture("noise.png"), "fire": fire, "energy": 2.0, "density": 1.0 if fire > 0.0 else 0.22})
	q.material = _fire_mats[fire]
	if fire > 0.0:
		(_fire_mats[fire] as ShaderMaterial).set_shader_parameter("energy", 0.8 if Look.gentle() else 2.0)
	_one_shot(n, pm, q, amount, life)

## Smoke with a lit and a dark side, coloured by whatever burns or shines next to it.
static func _smoke(n: Node3D, amount: int, life: float, speed: float, size: float, color: Color, radius: float, rise: float) -> GPUParticles3D:
	var pm := _base(speed, 180.0, rise)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.damping_min = speed * 1.1
	pm.damping_max = speed * 1.7
	pm.scale_min = 0.55
	pm.scale_max = 1.3
	pm.scale_curve = _ramp([Vector2(0, 0.3), Vector2(0.3, 1.0), Vector2(1, 1.7)])
	pm.color = Color(color, 1.0) # its alpha is the life that is left; how dense it is stands in the material
	pm.color_ramp = _life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	if not _smoke_mats.has(color.a):
		var m := _shader("puff", {"noise_tex": Look.texture("noise.png"), "glow": 0.03, "volume": 1.0, "dense": color.a})
		m.render_priority = -4 # under every warning on the floor and every sign in the air
		_smoke_mats[color.a] = m
	q.material = _smoke_mats[color.a]
	var p := _one_shot(n, pm, q, amount, life)
	on_the_clock(p)
	return p

static func pace() -> float:
	return 1.0 / maxf(Engine.time_scale, 0.1)

## Smoke clears by the clock on the wall: a blow slows the game down, and slowed smoke hung in front of the fight.
static func on_the_clock(p: GPUParticles3D) -> void:
	var tick := func(_k: float) -> void: p.speed_scale = pace()
	p.create_tween().set_ignore_time_scale(true).tween_method(tick, 0.0, 1.0, p.lifetime + 0.1)

## Hot metal thrown out: it arcs, bounces on the ground `drop` metres under it and cools. `wide`: how thick.
static func _chips(n: Node3D, amount: int, life: float, dir: Vector3, spread: float, speed: float, wide: float, drop: float) -> GPUParticles3D:
	var pm := _shader("spark", {"hot": Color(1.0, 0.93, 0.78), "tint": Color(1.0, 0.6, 0.2), "ember": Color(0.6, 0.12, 0.03), "direction": dir, "spread": spread, "speed": speed,
		"floor_y": n.global_position.y + drop})
	var q := QuadMesh.new()
	q.size = Vector2(0.011 * wide, 1.0) # the particle shader sets the length from its speed
	q.material = _shader("streak", {"energy": 2.6, "near_fade": 2.6})
	var p := _one_shot(n, pm, q, amount, life)
	p.randomness = 1.0
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	return p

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
	q.material = _shader("puff", {"noise_tex": Look.texture("noise.png")})
	_one_shot(n, pm, q, amount, life)

static func _streaks(n: Node3D, amount: int, life: float, color: Color, speed: float, spread: float, width: float, length: float, energy: float) -> void:
	var pm := _base(speed, spread, -12.0)
	pm.color = color
	pm.color_ramp = _life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	q.material = _shader("streak", {"energy": energy, "near_fade": 2.2})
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

static func _ring(n: Node3D, color: Color, size: float, life: float, strength := 0.22, thickness := 0.22) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3.ZERO
	pm.color = color
	pm.color_ramp = _life_ramp()
	var q := PlaneMesh.new()
	q.size = Vector2(size, size)
	q.center_offset = Vector3(0, 0.04, 0)
	q.material = _shader("splash", {"strength": strength, "thickness": thickness})
	_one_shot(n, pm, q, 1, life)

static func _flash(n: Node3D, color: Color, energy: float, reach: float, seconds: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	var calm := Look.gentle()
	l.light_energy = energy * (0.2 if calm else 1.0)
	l.omni_range = reach
	l.position.y = 0.4
	l.light_specular = 0.5 if seconds < 1.4 else 0.0 # a glow inside smoke leaves no lamp in the puddle
	n.add_child(l)
	l.create_tween().set_ignore_time_scale(true).tween_property(l, "light_energy", 0.0, seconds * (2.5 if calm else 1.0)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

static func _splash_crown(n: Node3D, amount: int, life: float, speed: float) -> void:
	var pm := _base(speed, 180.0, -11.0)
	pm.direction = Vector3(0, 0.6, 0)
	pm.flatness = 0.62
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.color = Color(0.72, 0.84, 1.0, 0.75)
	pm.color_ramp = _life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(0.011, 0.13)
	q.material = _shader("streak", {"energy": 1.2, "near_fade": 0.6})
	var p := _one_shot(n, pm, q, amount, life)
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY

## Two-frame white star on an impact.
static func _star(n: Node3D, size: float, seconds: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	mi.mesh = q
	var m := _shader("star", {"roll": randf() * TAU, "fade": 0.2 if Look.gentle() else 1.0})
	mi.material_override = m
	mi.scale = Vector3.ONE * size
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	var t := mi.create_tween().set_ignore_time_scale(true) # a hit-stop must not hold the flash on screen
	t.tween_property(mi, "scale", Vector3.ONE * size * 1.35, seconds)
	t.tween_callback(mi.hide)

static func _tumble(n: Node3D, coins: int, bills: int, speed: float) -> void:
	var t := Tumble.new()
	t.floor_y = -1.1
	n.add_child(t)
	for i in coins:
		t.add(_coin(), speed, false)
	for i in bills:
		var b := MeshInstance3D.new()
		b.mesh = _bill_mesh()
		t.add(b, speed, true)

## A gold disc with the logo on both faces.
static func _coin() -> Node3D:
	if not _meshes.has("coin"):
		var disc := CylinderMesh.new()
		disc.top_radius = 0.075
		disc.bottom_radius = 0.075
		disc.height = 0.018
		disc.radial_segments = 20
		disc.rings = 0
		var gold := StandardMaterial3D.new()
		gold.albedo_color = Color(0.8, 0.66, 0.36)
		gold.metallic = 0.55
		gold.roughness = 0.28
		gold.emission_enabled = true
		gold.emission = Color(0.55, 0.42, 0.18)
		gold.emission_energy_multiplier = 0.2
		disc.material = Plain.tidy(gold)
		var face := QuadMesh.new()
		face.size = Vector2(0.108, 0.108)
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/tex/logo.png")
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.albedo_color = Color(0.75, 0.75, 0.75)
		m.disable_fog = true # never far away, and it shares a shader with the big logo this way
		face.material = Plain.tidy(m, true)
		_meshes["coin"] = disc
		_meshes["coin_face"] = face
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _meshes["coin"]
	body.rotation.x = PI * 0.5
	root.add_child(body)
	for side: float in [-1.0, 1.0]:
		var f := MeshInstance3D.new()
		f.mesh = _meshes["coin_face"]
		f.position.z = side * 0.0105
		f.rotation.y = 0.0 if side > 0.0 else PI
		root.add_child(f)
	return root

static func _bill_mesh() -> Mesh:
	if not _meshes.has("bill"):
		var q := QuadMesh.new()
		q.size = Vector2(0.3, 0.14)
		var m := StandardMaterial3D.new()
		m.albedo_texture = Look.texture("bill.png")
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.85, 0.85, 0.85)
		m.vertex_color_use_as_albedo = true # a quad has none: shares the shader of painted lamps
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = Plain.tidy(m)
		_meshes["bill"] = q
	return _meshes["bill"]

static func _debris_mesh() -> Mesh:
	if not _meshes.has("debris"):
		var b := PrismMesh.new() # torn sheet: a black brick was all one saw of the box
		b.left_to_right = 0.2
		b.size = Vector3(1.0, 0.8, 0.14)
		b.material = Look.mat("rail_metal")
		_meshes["debris"] = b
	return _meshes["debris"]


class Strike extends Node3D:
	var _sparks: GPUParticles3D
	var _dust: GPUParticles3D
	var _light: OmniLight3D
	var _tween: Tween

	func _ready() -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_sparks = VFX._chips(self, 26, 0.5, Vector3.FORWARD, 0.5, 8.0, 1.0, -1.2)
		_dust = VFX._smoke(self, 5, 0.5, 1.1, 0.32, Color(0.3, 0.3, 0.34, 0.32), 0.08, 0.5)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.88, 0.72)
		_light.omni_range = 3.6
		_light.light_specular = 0.4
		_light.light_volumetric_fog_energy = 0.0
		_light.visible = false
		add_child(_light)

	func play(pos: Vector3, dir: Vector3, size: float) -> void:
		global_position = pos
		var way := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
		var pm := _sparks.process_material as ShaderMaterial
		pm.set_shader_parameter("direction", (way + Vector3.UP * 0.35).normalized())
		pm.set_shader_parameter("speed", 5.0 + 4.0 * size)
		pm.set_shader_parameter("floor_y", pos.y - 1.15)
		_sparks.amount_ratio = clampf(0.35 + 0.65 * size, 0.2, 1.0)
		_sparks.restart()
		_dust.amount_ratio = clampf(size, 0.2, 1.0)
		_dust.restart()
		VFX.on_the_clock(_dust)
		if _tween:
			_tween.kill()
		_light.position = -way * 0.25 + Vector3.UP * 0.15 # on the near side, so it lights the man who is hit
		_light.visible = true
		_light.light_energy = (0.35 if Look.gentle() else 1.3) * clampf(size, 0.3, 1.0) # three men at once stand in three of these
		_tween = _light.create_tween().set_ignore_time_scale(true)
		_tween.tween_property(_light, "light_energy", 0.0, 0.3 if Look.gentle() else 0.13).set_ease(Tween.EASE_OUT)
		_tween.tween_callback(_light.hide)


## Coins that spin and bounce, bills that flutter down.
class Tumble extends Node3D:
	var floor_y := -1.0
	var _items: Array[Dictionary] = []
	var _age := 0.0

	func add(item: Node3D, speed: float, flutter: bool) -> void:
		add_child(item)
		# small things: they fade by their own size and centre, not a person's
		item.add_to_group("look_fade")
		item.set_meta("fade_wide", 0.18)
		item.set_meta("fade_lift", 0.0)
		var side := Vector2.from_angle(randf() * TAU) * randf_range(0.3, 1.0) * speed * 0.5
		_items.append({"node": item, "v": Vector3(side.x, randf_range(0.6, 1.0) * speed, side.y), "flutter": flutter,
			"axis": Vector3(randf_range(-0.3, 0.3), 1.0, randf_range(-0.3, 0.3)).normalized(), "spin": randf_range(7.0, 13.0), "phase": randf() * TAU})

	func _process(delta: float) -> void:
		_age += delta
		var cam := get_viewport().get_camera_3d()
		for it in _items:
			var node: Node3D = it.node
			var v: Vector3 = it.v
			var flutter: bool = it.flutter
			v.y -= (6.0 if flutter else 12.0) * delta
			if flutter:
				v = v.lerp(Vector3(sin(_age * 6.0 + float(it.phase)) * 0.6, -0.7, cos(_age * 5.0 + float(it.phase)) * 0.6), 1.0 - exp(-2.2 * delta))
				node.rotation = Vector3(sin(_age * 9.0 + float(it.phase)) * 1.1, float(it.phase) + _age * 2.0, sin(_age * 6.0 + float(it.phase)) * 0.6)
			else:
				node.rotate(it.axis, float(it.spin) * delta)
			node.position += v * delta
			if node.position.y < floor_y:
				node.position.y = floor_y
				v = Vector3(v.x * 0.6, absf(v.y) * 0.4, v.z * 0.6)
			it.v = v
			# shrink out rather than ever filling the frame when a burst happens near the camera
			var near := clampf((node.global_position.distance_to(cam.global_position) - 1.6) / 3.0, 0.0, 1.0) if cam else 1.0
			node.scale = Vector3.ONE * maxf(0.001, near * clampf((2.4 if flutter else 0.95) - _age, 0.0, 0.25) * 4.0)


class Sparks extends GPUParticles3D:
	var _light: OmniLight3D
	var _core: MeshInstance3D
	var _mat: ShaderMaterial

	func setup(color: Color) -> void:
		_mat = VFX._shader("spark", {"tint": color})
		process_material = _mat
		var q := QuadMesh.new()
		q.size = Vector2(0.0085, 1.0) # the particle shader sets the length from its speed
		q.material = VFX._shader("streak", {"energy": 3.2, "near_fade": 0.6})
		draw_pass_1 = q
		amount = 300
		lifetime = 0.6
		randomness = 1.0
		local_coords = false
		fixed_fps = 0
		emitting = false
		transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visibility_aabb = AABB(Vector3(-8, -6, -8), Vector3(16, 12, 16))
		# the small white-hot point where metal meets metal
		_core = MeshInstance3D.new()
		var dot := QuadMesh.new()
		dot.size = Vector2.ONE
		_core.mesh = dot
		_core.material_override = VFX._shader("star", {"color": Color(1.0, 0.62, 0.24), "fade": 0.3})
		_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_core.visible = false
		add_child(_core)
		_light = OmniLight3D.new()
		_light.light_color = color
		_light.omni_range = 2.6
		_light.omni_attenuation = 1.6
		_light.light_specular = 0.15
		_light.light_cull_mask = 0xFFFFF & ~(1 << 10) # it lights the rail; at this distance it burnt his shoe to a blot
		_light.position = Vector3(0.0, 0.18, 0.15)
		_light.visible = false
		add_child(_light)

	func _process(_delta: float) -> void:
		_light.visible = emitting
		_core.visible = emitting
		if emitting:
			_light.light_energy = 0.2 if Look.gentle() else randf_range(0.12, 0.32)
			_core.scale = Vector3.ONE * randf_range(0.045, 0.08)
			(_core.material_override as ShaderMaterial).set_shader_parameter("roll", randf() * TAU)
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
		# by the real clock: Overclock slows the world and not him, and the ribbon grew three times as long
		var real := delta / maxf(Engine.time_scale, 0.05)
		for i in _ages.size():
			_ages[i] += real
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
