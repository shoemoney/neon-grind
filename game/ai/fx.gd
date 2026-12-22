extends RefCounted
## Razorback-coloured effects: pooled one-shot particles, the alert glyph.

const FONT := "res://assets/fonts/BlackOpsOne-Regular.ttf"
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


## The hit: a star at the contact point, a slash laid along the blow, debris in the victim's colour.
static func impact(pos: Vector3, dir: Vector3, color: Color, size: float = 1.0) -> void:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	var angle := 0.0
	if cam:
		var local := cam.global_basis.inverse() * dir
		angle = atan2(-local.y, local.x) if Vector2(local.x, local.y).length() > 0.1 else -0.4
	_quad(color, 0, Vector2(1.9, 1.9) * size, pos, randf() * TAU, 0.16)
	_quad(color, 1, Vector2(3.4, 3.4) * size, pos, angle, 0.2)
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


## Floating damage / score numerals.
static func number(pos: Vector3, text: String, color: Color, size: float = 1.0) -> void:
	var host := (Engine.get_main_loop() as SceneTree).root
	if _nums.size() > 0 and not is_instance_valid(_nums[0]):
		_nums.clear()
	if _nums.size() < 12:
		var l := glyph(host, "", color, 0.0)
		l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		l.no_depth_test = true
		l.pixel_size = 0.0035
		l.outline_size = 36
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
