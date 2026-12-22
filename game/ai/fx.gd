extends RefCounted
## Razorback-coloured effects: pooled one-shot particles, the alert glyph.

const FONT := "res://assets/fonts/ChakraPetch-Bold.ttf"
const PER_COLOR := 10

static var _pools: Dictionary = {}
static var _next: Dictionary = {}


## Short spray of glowing chips. size scales count speed; colour is the faction's.
static func pop(pos: Vector3, color: Color, size: float = 1.0) -> void:
	var key := "%s_%.1f" % [color.to_html(), size]
	var pool: Array = _pools.get(key, [])
	var host := (Engine.get_main_loop() as SceneTree).root
	if pool.size() > 0 and not is_instance_valid(pool[0]):
		pool.clear()
	if pool.size() < PER_COLOR:
		var p := _make(color, size)
		host.add_child(p)
		pool.append(p)
		_pools[key] = pool
	var i := int(_next.get(key, 0)) % pool.size()
	_next[key] = i + 1
	var n: GPUParticles3D = pool[i]
	n.global_position = pos
	n.restart()
	n.emitting = true


static func _make(color: Color, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int(18 * size)
	p.lifetime = 0.45
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 2.0 * size
	pm.initial_velocity_max = 6.0 * size
	pm.gravity = Vector3(0, -12, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0)
	q.material = m
	p.draw_pass_1 = q
	return p


static func glyph(parent: Node, text: String, color: Color, height: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	if ResourceLoader.exists(FONT):
		l.font = load(FONT)
	l.font_size = 120
	l.pixel_size = 0.006
	l.outline_size = 28
	l.modulate = color
	l.outline_modulate = Color(0.05, 0.0, 0.03)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = height
	l.visible = false
	parent.add_child(l)
	return l


const IMPACT := preload("shaders/impact.gdshader")
const IMPACT_POOL := 24

static var _stars: Array = []
static var _star_i := 0
static var _nums: Array = []
static var _num_i := 0
static var _impact_mats: Dictionary = {}


static func _impact_mat(color: Color, mode: int) -> ShaderMaterial:
	var key := "%s%d" % [color.to_html(), mode]
	if not _impact_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = IMPACT
		m.set_shader_parameter("tint", color)
		m.set_shader_parameter("mode", mode)
		m.render_priority = 4
		_impact_mats[key] = m
	return _impact_mats[key]


static func _quad(color: Color, mode: int, size: Vector2, pos: Vector3, angle: float, life: float) -> void:
	var host := (Engine.get_main_loop() as SceneTree).root
	if _stars.size() > 0 and not is_instance_valid(_stars[0]):
		_stars.clear()
	if _stars.size() < IMPACT_POOL:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		mi.mesh = q
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		host.add_child(mi)
		_stars.append(mi)
	_star_i = (_star_i + 1) % _stars.size()
	var n: MeshInstance3D = _stars[_star_i]
	n.material_override = _impact_mat(color, mode)
	(n.mesh as QuadMesh).size = size
	n.global_position = pos
	n.visible = true
	n.set_instance_shader_parameter("angle", angle)
	n.set_instance_shader_parameter("age", 0.0)
	var old: Variant = n.get_meta("tween") if n.has_meta("tween") else null
	if old is Tween:
		(old as Tween).kill()
	var t := n.create_tween().set_ignore_time_scale(true)
	t.tween_method(func(v: float) -> void: n.set_instance_shader_parameter("age", v), 0.0, 1.0, life)
	t.tween_callback(n.hide)
	n.set_meta("tween", t)


## The hit: a burst thrown along the blow, a shock ring for the heavy ones, debris in the victim's colour.
static func impact(pos: Vector3, dir: Vector3, color: Color, size: float = 1.0) -> void:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	var angle := 0.0
	var heavy := size > 0.7
	if cam:
		# against the lens a full-size burst would cover the fight
		size *= clampf(cam.global_position.distance_to(pos) / 6.0, 0.35, 1.0)
		var local := cam.global_basis.inverse() * dir
		angle = atan2(-local.y, local.x) if Vector2(local.x, local.y).length() > 0.1 else -0.4
	_quad(color, 0, Vector2(1.9, 1.9) * size, pos, angle, 0.17)
	if heavy:
		_quad(color, 1, Vector2(2.3, 2.3) * size, pos, angle, 0.24)
	debris(pos, dir, color)


static func debris(pos: Vector3, dir: Vector3, color: Color) -> void:
	var key := "debris" + color.to_html()
	var pool: Array = _pools.get(key, [])
	if pool.size() > 0 and not is_instance_valid(pool[0]):
		pool.clear()
	if pool.size() < 5:
		var p := _make(color, 1.0)
		p.amount = 14
		p.lifetime = 0.55
		var box := BoxMesh.new()
		box.size = Vector3(0.035, 0.018, 0.06)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		box.material = m
		p.draw_pass_1 = box
		var pm: ParticleProcessMaterial = p.process_material
		pm.spread = 38.0
		pm.initial_velocity_min = 5.0
		pm.initial_velocity_max = 11.0
		pm.angle_min = -180.0
		pm.angle_max = 180.0
		(Engine.get_main_loop() as SceneTree).root.add_child(p)
		pool.append(p)
		_pools[key] = pool
	var i := int(_next.get(key, 0)) % pool.size()
	_next[key] = i + 1
	var n: GPUParticles3D = pool[i]
	n.global_position = pos
	(n.process_material as ParticleProcessMaterial).direction = (dir.normalized() + Vector3.UP * 0.45).normalized()
	n.restart()
	n.emitting = true


const SWING := preload("shaders/swing.gdshader")
static var _swings: Array = []
static var _swing_i := 0
static var _swing_mat: ShaderMaterial


## The skater's own strike, drawn where it travels: a flat sweep for light and heavy blows, an overhead
## chop for air ones. `flip` alternates the side it comes from.
static func swing(owner: Node3D, facing: Vector3, kind: String, flip: bool) -> void:
	var host := (Engine.get_main_loop() as SceneTree).root
	if _swings.size() > 0 and not is_instance_valid(_swings[0]):
		_swings.clear()
	if _swings.size() < 4:
		if _swing_mat == null:
			_swing_mat = ShaderMaterial.new()
			_swing_mat.shader = SWING
		var mi := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(2, 2)
		mi.mesh = plane
		mi.material_override = _swing_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		host.add_child(mi)
		_swings.append(mi)
	_swing_i = (_swing_i + 1) % _swings.size()
	var n: MeshInstance3D = _swings[_swing_i]
	var reach := 2.7 if kind == "heavy" else (2.4 if kind == "air" else 1.9)
	var basis := Basis.looking_at(facing, Vector3.UP)
	if kind == "air":
		basis = basis * Basis(Vector3.BACK, PI * 0.5)
	else:
		basis = basis * Basis(Vector3.BACK, 0.22 if flip else -0.22)
	basis = basis.scaled_local(Vector3((-reach if flip else reach), 1.0, reach))
	n.set_instance_shader_parameter("tint", Color(0.1, 0.71, 1.0) if kind != "heavy" else Color(0.75, 0.93, 1.0))
	n.set_instance_shader_parameter("thick", 0.34 if kind == "heavy" else (0.26 if kind == "air" else 0.17))
	n.visible = true
	var old: Variant = n.get_meta("tween") if n.has_meta("tween") else null
	if old is Tween:
		(old as Tween).kill()
	var t := n.create_tween()
	# by id: the one swinging may be freed before the sweep is over
	var who := owner.get_instance_id()
	t.tween_method(func(v: float) -> void:
		n.set_instance_shader_parameter("age", v)
		var by := instance_from_id(who) as Node3D
		if by and by.is_inside_tree():
			n.global_transform = Transform3D(basis, by.get_global_transform_interpolated().origin + Vector3.UP * 1.05), 0.0, 1.0, 0.34 if kind == "heavy" else 0.24)
	t.tween_callback(n.hide)
	n.set_meta("tween", t)


## Floating damage / score numerals.
static func number(pos: Vector3, text: String, color: Color, size: float = 1.0) -> void:
	var host := (Engine.get_main_loop() as SceneTree).root
	if _nums.size() > 0 and not is_instance_valid(_nums[0]):
		_nums.clear()
	if _nums.size() < 12:
		var l := glyph(host, "", color, 0.0)
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		l.no_depth_test = true
		l.pixel_size = 0.0022
		l.outline_size = 14
		_nums.append(l)
	_num_i = (_num_i + 1) % _nums.size()
	var n: Label3D = _nums[_num_i]
	n.text = text
	n.modulate = color
	n.scale = Vector3.ONE * size
	n.global_position = pos
	n.visible = true
	var old: Variant = n.get_meta("tween") if n.has_meta("tween") else null
	if old is Tween:
		(old as Tween).kill()
	var t := n.create_tween().set_ignore_time_scale(true)
	t.tween_property(n, "global_position", pos + Vector3(randf_range(-0.3, 0.3), 1.1, 0), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	t.tween_callback(n.hide)
	n.set_meta("tween", t)
