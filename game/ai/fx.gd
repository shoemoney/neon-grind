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
	q.size = Vector2(0.012, 0.11) * size
	q.material = Look.light("streak", {"energy": 1.6, "near_fade": 2.6})
	pm.color = color
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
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
static var _ring_ms := -1000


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
	var blow := size <= 1.0 # on a man: a small one, where the fist is, and nothing over the two of them
	_quad(color, 0, Vector2(1.35, 1.35) * size * (0.5 if blow else 1.0), pos, angle, 0.09 if blow else 0.15)
	# one shock ring at a time: three men bowled over in a frame are one blow, not three targets
	var now: int = load("res://ai/ai_util.gd").now_ms()
	if heavy and not blow and now - _ring_ms > 500:
		_ring_ms = now
		_quad(color, 1, Vector2(1.5, 1.5) * size, pos, angle, 0.2)
	debris(pos, dir, color, clampf(size * (0.6 if blow else 1.0), 0.3, 1.4))


## Light running over the weapon as the blow is about to come: now.
static func glint(pos: Vector3, color: Color) -> void:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	var far := cam.global_position.distance_to(pos) if cam else 6.0
	if far > 1.8:
		_quad(color, 2, Vector2.ONE * clampf(far * 0.12, 0.45, 1.3), pos, 0.35, 0.24)


## Hot chips off something solid: they bounce, cool and light the dust (look/vfx.gd). None right at the lens.
static func debris(pos: Vector3, dir: Vector3, _color: Color, size: float = 0.55) -> void:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	if load("res://ai/ai_util.gd").call("warning_near", pos, 2.6):
		size *= 0.3 # not over something he has to read
	if cam == null or cam.global_position.distance_to(pos) > 2.2:
		VFX.strike(pos, dir, size)


const SWING := preload("shaders/swing.gdshader")
static var _swings: Array = []
static var _swing_i := 0
static var _swing_mat: ShaderMaterial


## A blow at the air: a hairline where the board went, gone in a tenth of a second. A blow that lands has none: there the
## burst and the body say it. `flip` alternates the side it comes from.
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
	var reach := 1.45 if kind == "heavy" else 1.25
	var basis := Basis.looking_at(facing, Vector3.UP)
	if kind == "air":
		basis = basis * Basis(Vector3.BACK, PI * 0.5)
	else:
		basis = basis * Basis(Vector3.BACK, 0.22 if flip else -0.22)
	basis = basis.scaled_local(Vector3((-reach if flip else reach), 1.0, reach))
	n.set_instance_shader_parameter("tint", Color(0.1, 0.71, 1.0) if kind != "heavy" else Color(0.75, 0.93, 1.0))
	n.set_instance_shader_parameter("thick", 0.045 if kind == "heavy" else 0.032)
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
			n.global_transform = Transform3D(basis, by.get_global_transform_interpolated().origin + Vector3.UP * 1.05), 0.0, 1.0, 0.15)
	t.tween_callback(n.hide)
	n.set_meta("tween", t)


## The blow has landed: whatever hairline is still in the air goes.
static func no_trail() -> void:
	for n: Variant in _swings:
		if is_instance_valid(n):
			(n as Node3D).hide()


const NUMS := 4 ## most damage figures up at once
const APART := 0.75 ## metres between two figures, seen from the lens
static var _ko: Label3D
static var _ko_n := 0
static var _ko_ms := -10000


static func _figure() -> Label3D:
	var l := glyph((Engine.get_main_loop() as SceneTree).root, "", Color.WHITE, 0.0)
	l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	l.no_depth_test = true
	l.pixel_size = 0.0019
	l.outline_size = 14
	return l


## Rise a little, hold, fade: a figure is read in the first quarter second or not at all.
static func _float(n: Label3D, pos: Vector3, rise: float, life: float) -> void:
	n.global_position = pos
	n.visible = true
	n.modulate.a = 1.0
	n.outline_modulate.a = 1.0
	var old: Variant = n.get_meta("tween") if n.has_meta("tween") else null
	if old is Tween:
		(old as Tween).kill()
	var t := n.create_tween().set_ignore_time_scale(true)
	t.tween_property(n, "global_position", pos + Vector3.UP * rise, life).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUART)
	t.parallel().tween_property(n, "modulate:a", 0.0, life * 0.35).set_delay(life * 0.65)
	t.parallel().tween_property(n, "outline_modulate:a", 0.0, life * 0.35).set_delay(life * 0.65)
	t.tween_callback(n.hide)
	n.set_meta("tween", t)


## Damage figures. One per victim: a second blow adds to the figure already up. Two victims side by side
## never print on one spot: the newer figure goes above the older.
static func number(pos: Vector3, amount: float, color: Color, size: float = 1.0, victim: int = 0) -> void:
	if amount < 5.0:
		return # a scratch: the spark says it
	if _nums.size() > 0 and not is_instance_valid(_nums[0]):
		_nums.clear()
	var n: Label3D = null
	for l: Label3D in _nums:
		if victim != 0 and l.visible and int(l.get_meta("victim", 0)) == victim:
			n = l
			amount += float(l.get_meta("sum", 0.0))
	if n == null:
		if _nums.size() < NUMS:
			_nums.append(_figure())
		_num_i = (_num_i + 1) % _nums.size()
		n = _nums[_num_i]
	n.set_meta("victim", victim)
	n.set_meta("sum", amount)
	n.text = str(roundi(amount))
	n.modulate = color
	var lens := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	n.scale = Vector3.ONE * size * (clampf(lens.global_position.distance_to(pos) / 5.0, 0.25, 1.0) if lens else 1.0)
	if lens and is_instance_valid(G.player):
		# beside whoever took it, away from the skater: seen from here it may not lie over his back
		var right := lens.global_basis.x
		var hero := (G.player.global_position + Vector3.UP - lens.global_position)
		var at := pos - lens.global_position
		if absf(at.dot(right) / maxf(1.0, at.length()) - hero.dot(right) / maxf(1.0, hero.length())) < 0.16:
			pos += right * (0.8 if at.dot(right) >= hero.dot(right) else -0.8) * clampf(at.length() / 5.0, 0.4, 1.6)
	for tries in 3:
		for l: Label3D in _nums + ([_ko] if is_instance_valid(_ko) else []):
			if l != n and l.visible and _seen_gap(l.global_position, pos) < APART:
				pos.y = maxf(pos.y, l.global_position.y) + APART
	_float(n, pos, 0.35, 0.55)


## A takedown. There is one label for all of them: men who go down together share the first one's.
static func ko(victim: Node3D, height: float) -> void:
	for l: Variant in _nums:
		if is_instance_valid(l) and int((l as Label3D).get_meta("victim", 0)) == victim.get_instance_id():
			(l as Label3D).visible = false
	if not is_instance_valid(_ko):
		_ko = _figure()
	var now: int = load("res://ai/ai_util.gd").now_ms() # play time
	_ko_n = _ko_n + 1 if now - _ko_ms < 450 else 1
	_ko_ms = now
	# never a count: the combo line at the bottom keeps the score
	_ko.text = "KO"
	if _ko_n > 1:
		return # the label already up says it for all of them
	_ko.modulate = Color.WHITE
	_ko.scale = Vector3.ONE * 0.7
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	# over his own head. Where the skater is in front of him in the picture it goes higher, never onto the skater
	var at := victim.global_position + Vector3.UP * (height + 0.35)
	if cam:
		# right at the lens it would fill the picture
		_ko.scale *= clampf(cam.global_position.distance_to(victim.global_position) / 5.0, 0.25, 1.0)
		if is_instance_valid(G.player) and _seen_gap(at, G.player.global_position + Vector3.UP * 1.2) < 1.1:
			at.y = maxf(at.y, G.player.global_position.y + 2.5)
	_float(_ko, at, 0.25, 0.7)


## How far apart two points look, in metres at their own distance.
static func _seen_gap(a: Vector3, b: Vector3) -> float:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	if cam == null:
		return a.distance_to(b)
	var d := a - b
	return Vector2(d.dot(cam.global_basis.x), d.dot(cam.global_basis.y)).length()
