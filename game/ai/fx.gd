extends RefCounted
## Razorback-coloured effects: pooled one-shot particles, the alert glyph.

const FONT := "res://assets/fonts/ChakraPetch-Bold.ttf"
const PER_COLOR := 10
const U := preload("ai_util.gd")
const VFXDIR := "res://assets/tex/vfx/"
const HITS := 6
const FLASHES := 8
const SPARKLES := 6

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


enum { LIGHT, HEAVY, KNOCKOUT }


## The hit, thrown along the blow: sparks and water, no cloud. size says which it is (0.7 and up is heavy, and knocks a
## ring of dust off the floor).
static func impact(pos: Vector3, dir: Vector3, color: Color, size: float = 1.0) -> void:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	var tier := HEAVY if size >= 0.7 else LIGHT
	var steel := _steel(pos)
	var shrink := 1.0
	if cam:
		# against the lens a full-size burst would cover the fight
		shrink = clampf(cam.global_position.distance_to(pos) / 4.0, 0.45, 1.0)
	_hit(pos, dir, tier, steel, shrink)
	if color == U.GOLD and size <= 0.5: # a coin that found somebody: it comes off him and stays a moment
		_drop_coin(pos, -dir)
	if size > 1.0: # something far bigger than a man: the throne, a mast, a car
		var now: int = load("res://ai/ai_util.gd").now_ms()
		if now - _ring_ms > 500:
			_ring_ms = now
			_quad(color, 1, Vector2(1.5, 1.5) * size * shrink, pos, 0.0, 0.2)
		if steel:
			ricochet(pos, -dir)


## Light running over the weapon as the blow is about to come: now.
static func glint(pos: Vector3, color: Color) -> void:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	var far := cam.global_position.distance_to(pos) if cam else 6.0
	if far > 1.8:
		_quad(color, 2, Vector2.ONE * clampf(far * 0.12, 0.45, 1.3), pos, 0.35, 0.24)


## Something solid is struck or breaks: grit and water off it, sparks only off steel or a floor being pounded.
## None right at the lens.
static func debris(pos: Vector3, dir: Vector3, _color: Color, size: float = 0.55) -> void:
	var cam := (Engine.get_main_loop() as SceneTree).root.get_camera_3d()
	if load("res://ai/ai_util.gd").call("warning_near", pos, 2.6):
		size *= 0.3 # not over something he has to read
	if cam != null and cam.global_position.distance_to(pos) <= 2.2:
		return
	if _steel(pos):
		VFX.strike(pos, dir, size)
	else:
		_hit(pos, dir, LIGHT, false, clampf(size * 1.6, 0.4, 1.3))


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
	var chest := victim.global_position + Vector3.UP * height * 0.65
	var away := Vector3.UP
	if is_instance_valid(G.player):
		away = chest - G.player.global_position - Vector3.UP
		away.y = 0.0
		away = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
	_hit(chest, away, KNOCKOUT, _steel(chest), 1.0)
	if not Look.gentle():
		_quad(Color(1.0, 0.72, 0.42), 0, Vector2(0.75, 0.75), chest - away * 0.25, atan2(away.y, away.x), 0.09)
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
		# off the line from the skater to the man: out on the far side of him, as the camera sees it
		if is_instance_valid(G.player):
			var right := cam.global_basis.x
			var side := -1.0 if (victim.global_position - G.player.global_position).dot(right) < 0.0 else 1.0
			at += right * side * 1.1 * _ko.scale.x / 0.7 + Vector3.UP * 0.3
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


# ---------------------------------------------------------------- blows, shots and what they leave behind

## The effects' own dice: the game's are for what happens, and a fight must fall out the same with or without them.
class Dice:
	static var r := RandomNumberGenerator.new()

	static func again(p: GPUParticles3D) -> void:
		p.use_fixed_seed = true # or every restart draws on the game's dice
		p.seed = r.randi()
		p.restart()


## Made when this script is, long before the first blow: nothing is built in a fight.
static func _static_init() -> void:
	_build.call_deferred()


static var _hits: Array = []
static var _hit_i := 0
static var _flashes: Array = []
static var _flash_i := 0
static var _spots: Array = []
static var _spot_i := 0
static var _litter: Dictionary = {} ## casing | coin | chip | hole | glass -> Litter
static var _kit: Dictionary = {} ## meshes and materials made once


static func _root() -> Window:
	return (Engine.get_main_loop() as SceneTree).root


static func _build() -> void:
	if _hits.size() > 0 and is_instance_valid(_hits[0]):
		return
	_hits.clear()
	_flashes.clear()
	_spots.clear()
	_litter.clear()
	for i in HITS:
		_hits.append(Hit.new())
		_root().add_child(_hits[i])
	for i in FLASHES:
		_flashes.append(Muzzle.new())
		_root().add_child(_flashes[i])
	for i in SPARKLES:
		_spots.append(Spot.new())
		_root().add_child(_spots[i])
	# mesh, how many, gravity, bounce, seconds, whether it lies down flat
	for row: Array in [["casing", _casing_mesh(), 28, 13.0, 0.4, 4.0, true], ["coin", _coin_mesh(), 20, 13.0, 0.5, 3.2, true],
			["chip", chunk_mesh(), 56, 15.0, 0.25, 2.2, false], ["glass", _glass_mesh(), 30, 14.0, 0.2, 3.0, true], ["hole", _hole_mesh(), 32, 0.0, 0.0, 12.0, false]]:
		var l := Litter.new()
		l.setup(row[1], row[2], row[3], row[4], row[5], row[6])
		l.name = "Fx_" + str(row[0])
		_root().add_child(l)
		_litter[row[0]] = l
	(load("res://ai/blast.gd") as GDScript).call("_build") # and the blasts with them, or the first one builds its own in mid-fight
	VFX.stock()


## Behind the loading screen: every effect once, so that no material is made in a fight.
static func warm(spot: Vector3) -> void:
	_build()
	(load("res://ai/blast.gd") as GDScript).call("warm", spot)
	for i in HITS:
		(_hits[i] as Hit).play(spot, Vector3.FORWARD, KNOCKOUT, true, 1.0)
	for i in FLASHES: # each colour of muzzle fire there is, so that its material is made here
		(_flashes[i] as Muzzle).play(spot, Vector3.FORWARD, [U.MAGENTA, U.AMBER, U.GOLD][i % 3], i % 3 == 2)
	for i in SPARKLES:
		(_spots[i] as Spot).play(spot, Vector3.BACK, Vector3.FORWARD, true)
	for k: String in _litter:
		(_litter[k] as Litter).drop(spot, Vector3.UP, spot.y - 1.0, Basis.IDENTITY)


static func clear() -> void:
	for l: Variant in _litter.values():
		if is_instance_valid(l):
			(l as Litter).clear()
	for m: Variant in _flashes:
		if is_instance_valid(m):
			(m as Muzzle).stop()
	(load("res://ai/blast.gd") as GDScript).call("clear")


static func _steel(pos: Vector3) -> bool:
	var combat := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("combat")
	var crowd: Variant = combat.get("crowd") if combat else null
	if not is_instance_valid(crowd):
		return false
	for a: Node3D in (crowd as Node).get("actors"):
		if is_instance_valid(a) and Vector2(a.global_position.x - pos.x, a.global_position.z - pos.z).length() < 1.3 and absf(pos.y - a.global_position.y - 1.0) < 2.5:
			var kind := str(a.get("kind"))
			if kind == "boss" or kind == "drone" or str(a.get("variant")) == "brute":
				return true
	return false


static func _hit(pos: Vector3, dir: Vector3, tier: int, steel: bool, size: float) -> void:
	_build()
	_hit_i = (_hit_i + 1) % _hits.size()
	(_hits[_hit_i] as Hit).play(pos, dir, tier, steel, size)


## Muzzle fire at `pos` down `dir`: the flame, its light on whatever is near, a wisp, and a casing thrown out.
## `ours`: the coin blaster, gold and with no casing.
static func muzzle(pos: Vector3, dir: Vector3, color: Color, ours := false) -> void:
	_build()
	_flash_i = (_flash_i + 1) % _flashes.size()
	(_flashes[_flash_i] as Muzzle).play(pos, dir, color, ours)
	if ours:
		return
	var right := dir.cross(Vector3.UP)
	right = right.normalized() if right.length_squared() > 0.01 else Vector3.RIGHT
	var floor_y: float = U.ground_y(_litter.casing as Node3D, pos) + 0.015
	(_litter.casing as Litter).drop(pos - dir * 0.18, right * Dice.r.randf_range(1.4, 2.6) + Vector3.UP * Dice.r.randf_range(1.6, 2.8) - dir * Dice.r.randf_range(0.0, 0.7), floor_y,
		Basis.from_euler(Vector3(Dice.r.randf() * TAU, Dice.r.randf() * TAU, 0.0)))


## A shot that struck a wall or the ground: a hole that stays, chips of concrete, dust and a spit of sparks.
static func wall_hit(pos: Vector3, normal: Vector3) -> void:
	_build()
	var n := normal.normalized()
	var side := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var face := Basis(side, n.cross(side), n).rotated(n, Dice.r.randf() * TAU)
	(_litter.hole as Litter).drop(pos + n * 0.012, Vector3.ZERO, -1000.0, face.scaled_local(Vector3.ONE * Dice.r.randf_range(0.8, 1.25)))
	_chips_off(pos, n, 6)
	_spot(pos, -n, n, false)


## A coin (or anything of metal) glancing off: sparks, a wink of light, and the coin itself dancing away.
static func ricochet(pos: Vector3, normal: Vector3, came := Vector3.ZERO) -> void:
	_build()
	var n := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	var off := came.normalized().bounce(n) if came.length_squared() > 0.01 else n
	_spot(pos, off, n, true)
	_drop_coin(pos + n * 0.05, off)
	_chips_off(pos, n, 3)


static func _spot(pos: Vector3, way: Vector3, normal: Vector3, hot: bool) -> void:
	_spot_i = (_spot_i + 1) % _spots.size()
	(_spots[_spot_i] as Spot).play(pos, way, normal, hot)


static func _chips_off(pos: Vector3, n: Vector3, many: int) -> void:
	var floor_y: float = U.ground_y(_litter.chip as Node3D, pos + n * 0.2) + 0.02
	for i in many:
		var v := (n + Vector3(Dice.r.randf_range(-0.8, 0.8), Dice.r.randf_range(-0.2, 1.0), Dice.r.randf_range(-0.8, 0.8))) * Dice.r.randf_range(1.2, 3.6)
		(_litter.chip as Litter).drop(pos + n * 0.05, v, floor_y, Basis.from_euler(Vector3(Dice.r.randf() * TAU, Dice.r.randf() * TAU, Dice.r.randf() * TAU)).scaled(Vector3.ONE * Dice.r.randf_range(0.18, 0.34)))


static func _drop_coin(pos: Vector3, way: Vector3) -> void:
	_build()
	var v := way.normalized() * Dice.r.randf_range(1.5, 3.5) + Vector3(Dice.r.randf_range(-1, 1), Dice.r.randf_range(2.0, 3.8), Dice.r.randf_range(-1, 1))
	(_litter.coin as Litter).drop(pos, v, U.ground_y(_litter.coin as Node3D, pos) + 0.015, Basis.from_euler(Vector3(Dice.r.randf() * TAU, Dice.r.randf() * TAU, 0.0)))


## Glass thrown out of a bottle that burst.
static func shatter(pos: Vector3) -> void:
	_build()
	var floor_y: float = U.ground_y(_litter.glass as Node3D, pos) + 0.012
	for i in 14:
		var a := Dice.r.randf() * TAU
		(_litter.glass as Litter).drop(pos + Vector3.UP * 0.1, Vector3(cos(a), 0, sin(a)) * Dice.r.randf_range(1.0, 4.2) + Vector3.UP * Dice.r.randf_range(1.0, 3.6), floor_y,
			Basis.from_euler(Vector3(Dice.r.randf() * TAU, Dice.r.randf() * TAU, Dice.r.randf() * TAU)).scaled(Vector3.ONE * Dice.r.randf_range(0.6, 1.3)))


## The coin in flight (combat.gd): lit gold, his mark on both faces, and a short hot trail behind it.
static func coin_visual() -> Node3D:
	var root := Node3D.new()
	var coin := Node3D.new()
	coin.name = "Coin"
	root.add_child(coin)
	var body: Node3D = VFX._coin()
	body.scale = Vector3.ONE * 1.5
	coin.add_child(body)
	coin.add_to_group("look_fade")
	coin.set_meta("fade_wide", 0.35)
	coin.set_meta("fade_lift", 0.0)
	var tail := MeshInstance3D.new()
	tail.mesh = _trail_mesh()
	tail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tail)
	return root


## A round in flight: a bead and a tail that thins away behind it. Two children; combat.gd gives them their colour.
static func tracer_visual(color: Color) -> Node3D:
	var root := Node3D.new()
	if not _kit.has("bead"):
		var bead := CapsuleMesh.new()
		bead.radius = 0.045
		bead.height = 0.55
		bead.radial_segments = 8
		bead.rings = 2
		var tail := CylinderMesh.new()
		tail.top_radius = 0.0
		tail.bottom_radius = 0.045
		tail.height = 3.4
		tail.radial_segments = 6
		tail.rings = 0
		tail.cap_bottom = false
		_kit.bead = bead
		_kit.tail = tail
	var a: MeshInstance3D = U.mesh_node(_kit.bead, U.glow(Color(color.lerp(Color.WHITE, 0.55)), 3.2), root)
	a.rotation.x = PI * 0.5
	var b: MeshInstance3D = U.mesh_node(_kit.tail, U.glow(Color(color, 0.6), 2.2, true), root, Vector3(0, 0, 1.9))
	b.rotation.x = PI * 0.5 # its point is behind
	return root


static func _trail_mesh() -> ArrayMesh:
	if not _kit.has("trail"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: Vector3 in [Vector3.RIGHT, Vector3.UP]:
			# from the coin back 1.1 m, narrowing: along UV.y, as the streak shader reads it
			var rows := [[0.0, 0.06, 0.5], [1.1, 0.008, 1.0]]
			for c: Array in [[0, -1], [0, 1], [1, 1], [0, -1], [1, 1], [1, -1]]:
				var row: Array = rows[c[0]]
				st.set_color(Color(1.0, 0.62, 0.16, 1.0 - 0.9 * c[0]))
				st.set_uv(Vector2(0.5 + 0.5 * c[1], row[2]))
				st.add_vertex(side * float(c[1]) * float(row[1]) + Vector3(0, 0, row[0]))
		var m := st.commit()
		m.surface_set_material(0, Look.light("streak", {"energy": 2.6, "near_fade": 2.6}))
		_kit.trail = m
	return _kit.trail


static func _matte(color: Color, metal: float, rough: float, glow := Color.BLACK) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	if glow != Color.BLACK:
		m.emission_enabled = true
		m.emission = glow
	return load("res://look/plain.gd").call("tidy", m)


static func _casing_mesh() -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.022
	c.bottom_radius = 0.025
	c.height = 0.09
	c.radial_segments = 8
	c.rings = 0
	c.material = _matte(Color(0.86, 0.62, 0.24), 0.85, 0.22, Color(0.16, 0.09, 0.02))
	return c


static func _coin_mesh() -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.085
	c.bottom_radius = 0.085
	c.height = 0.018
	c.radial_segments = 16
	c.rings = 0
	c.material = _matte(Color(0.92, 0.72, 0.3), 0.7, 0.24, Color(0.22, 0.14, 0.03))
	return c


## A broken lump of paving, not a die: a box with its corners knocked about.
static func chunk_mesh() -> Mesh:
	if not _kit.has("chunk"):
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var corners: Array[Vector3] = []
		for i in 8:
			corners.append(Vector3(1.0 if i & 1 else -1.0, 0.62 if i & 2 else -0.62, 0.8 if i & 4 else -0.8) * 0.085
				+ Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.028)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for f: Array in [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]:
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(corners[f[k]])
		st.generate_normals()
		var m := st.commit()
		m.surface_set_material(0, _matte(Color(0.17, 0.16, 0.17), 0.0, 0.7, Color(0.05, 0.018, 0.006)))
		_kit.chunk = m
	return _kit.chunk


static func _glass_mesh() -> Mesh:
	var p := PrismMesh.new()
	p.size = Vector3(0.05, 0.07, 0.006)
	p.left_to_right = 0.8
	p.material = _matte(Color(0.2, 0.55, 0.32), 0.4, 0.06, Color(0.03, 0.14, 0.07))
	return p


static func _hole_mesh() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(0.22, 0.22)
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(VFXDIR + "hole.png")
	if m.albedo_texture == null:
		m.albedo_color.a = 0.0 # no hole rather than a white square
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.roughness = 0.75
	m.emission_enabled = true # read at night against a wet wall
	m.emission_texture = m.albedo_texture
	m.emission_energy_multiplier = 0.05
	q.material = load("res://look/plain.gd").call("tidy", m)
	return q


## Small things that fly, bounce and lie a while. One draw for all of one kind; the oldest is reused.
class Litter extends MultiMeshInstance3D:
	var most := 0
	var _g := 13.0
	var _bounce := 0.4
	var _life := 3.0
	var _flat := false
	var _next := 0
	var _live := 0
	var _left: PackedFloat32Array = []
	var _at: PackedVector3Array = []
	var _v: PackedVector3Array = []
	var _floor: PackedFloat32Array = []
	var _basis: Array[Basis] = []
	var _spin: PackedVector3Array = []

	func setup(mesh: Mesh, count: int, gravity: float, bounce: float, life: float, flat: bool) -> void:
		most = count
		_g = gravity
		_bounce = bounce
		_life = life
		_flat = flat
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = count
		multimesh = mm
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		custom_aabb = AABB(Vector3(-600, -60, -600), Vector3(1200, 200, 1200))
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_left.resize(count)
		_at.resize(count)
		_v.resize(count)
		_floor.resize(count)
		_spin.resize(count)
		_basis.resize(count)
		clear()

	func clear() -> void:
		var none := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)
		for i in most:
			multimesh.set_instance_transform(i, none)
			_left[i] = 0.0
		_live = 0
		set_process(false)
		visible = false

	func drop(at: Vector3, v: Vector3, floor_y: float, basis_: Basis) -> void:
		var i := _next
		_next = (_next + 1) % most
		if _left[i] <= 0.0:
			_live += 1
		_left[i] = _life
		_at[i] = at
		_v[i] = v
		_floor[i] = floor_y
		_basis[i] = basis_
		_spin[i] = Vector3.ZERO if v == Vector3.ZERO else Vector3(Dice.r.randf_range(-18, 18), Dice.r.randf_range(-18, 18), Dice.r.randf_range(-18, 18))
		multimesh.set_instance_transform(i, Transform3D(basis_, at))
		set_process(true)
		visible = true

	func _process(delta: float) -> void:
		for i in most:
			if _left[i] <= 0.0:
				continue
			_left[i] -= delta
			if _left[i] <= 0.0:
				_live -= 1
				multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
				continue
			var v := _v[i]
			var going := v != Vector3.ZERO
			if going:
				v.y -= _g * delta
				var at := _at[i] + v * delta
				var b := _basis[i]
				if _spin[i] != Vector3.ZERO:
					b = Basis(_spin[i].normalized(), _spin[i].length() * delta) * b
				if at.y <= _floor[i]:
					at.y = _floor[i]
					v = Vector3(v.x * 0.55, -v.y * _bounce, v.z * 0.55)
					_spin[i] *= 0.5
					if v.y < 0.7:
						v = Vector3.ZERO
						if _flat: # it comes to rest on its flat side
							var s := b.get_scale()
							b = Basis(Vector3.UP, Dice.r.randf() * TAU).scaled_local(s)
				_at[i] = at
				_v[i] = v
				_basis[i] = b
			if going or _left[i] < 0.4:
				multimesh.set_instance_transform(i, Transform3D(_basis[i].scaled_local(Vector3.ONE * clampf(_left[i] / 0.4, 0.0, 1.0)), _at[i]))
		if _live <= 0:
			set_process(false)
			visible = false


## One blow, all made once. A light one is a short spray of sparks and water along it and no cloud. A heavy one adds a
## thin ring of dust on the floor. A finisher throws more, flashes, and leaves a few thin puffs low round the feet.
## Nothing of it stands between the lens and a body for longer than a spark.
class Hit extends Node3D:
	const DUST_LIFE := 0.32
	const RING := [0.0, 2.0, 3.0] ## metres across, by tier
	var _dust: GPUParticles3D
	var _water: GPUParticles3D
	var _sparks: GPUParticles3D
	var _ring: MeshInstance3D
	var _light: OmniLight3D
	var _tween: Tween
	var _spread: Tween

	func _ready() -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var Blast: GDScript = load("res://ai/blast.gd")
		var cloth: ShaderMaterial = Blast.call("_mat", "smoke", "cloth", {"flip": "puff.png", "dense": 0.28, "glow": 0.06, "span": Vector2(0.05, 0.7), "thin": 1.2}, -4)
		_dust = Blast.call("_cloud", self, cloth, 7, DUST_LIFE, true)
		_dust.explosiveness = 0.97
		var d := _dust.process_material as ParticleProcessMaterial
		d.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		d.emission_ring_axis = Vector3.UP
		d.emission_ring_radius = 0.45
		d.emission_ring_inner_radius = 0.3
		d.emission_ring_height = 0.05
		d.direction = Vector3(1, 0.1, 0)
		d.spread = 180.0
		d.flatness = 0.9
		d.initial_velocity_min = 1.0
		d.initial_velocity_max = 2.4
		d.damping_min = 5.0
		d.damping_max = 8.0
		d.gravity = Vector3.ZERO
		d.scale_min = 0.3
		d.scale_max = 0.55
		d.scale_curve = Blast.call("_ramp", [Vector2(0, 0.6), Vector2(1, 1.3)])
		d.color = Color(0.46, 0.41, 0.38)
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.gravity = Vector3(0, -11, 0)
		pm.color_ramp = Blast.call("_life")
		pm.color = Color(0.7, 0.84, 1.0, 0.85)
		pm.scale_min = 0.5
		pm.scale_max = 1.4
		var q := QuadMesh.new()
		q.size = Vector2(0.014, 0.12)
		q.material = Look.light("streak", {"energy": 1.5, "near_fade": 1.4})
		_water = GPUParticles3D.new()
		_water.process_material = pm
		_water.draw_pass_1 = q
		_water.amount = 48
		_water.lifetime = 0.26
		_water.one_shot = true
		_water.explosiveness = 0.95
		_water.randomness = 0.6
		_water.local_coords = false
		_water.fixed_fps = 0
		_water.emitting = false
		_water.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_water.visibility_aabb = AABB(Vector3(-5, -3, -5), Vector3(10, 8, 10))
		add_child(_water)
		_sparks = VFX._chips(self, 34, 0.3, Vector3.FORWARD, 0.4, 8.0, 2.6, -1.2)
		_sparks.emitting = false
		var flat := PlaneMesh.new()
		flat.size = Vector2.ONE
		var dust_ring := ShaderMaterial.new()
		dust_ring.shader = preload("res://look/shaders/puff_ring.gdshader")
		dust_ring.set_shader_parameter("noise_tex", Look.texture("noise.png"))
		dust_ring.render_priority = -5 # under every warning on the floor
		_ring = MeshInstance3D.new()
		_ring.mesh = flat
		_ring.material_override = dust_ring
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ring.top_level = true
		_ring.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_ring.visible = false
		add_child(_ring)
		_light = OmniLight3D.new()
		_light.omni_range = 3.4
		_light.light_specular = 0.6
		_light.light_volumetric_fog_energy = 0.0
		_light.visible = false
		add_child(_light)

	func play(pos: Vector3, dir: Vector3, tier: int, steel: bool, size: float) -> void:
		global_position = pos
		var way := dir.normalized() if dir.length_squared() > 0.0001 else Vector3.UP
		var out := (way + Vector3.UP * 0.25).normalized()
		var floor_y := U.ground_y(self, pos)
		var low := pos.y - floor_y < 2.5 # struck in mid air there is no street to knock dust off
		#       light        heavy        knock-out
		var w := _water.process_material as ParticleProcessMaterial
		w.direction = out
		w.spread = [20.0, 34.0, 60.0][tier]
		w.initial_velocity_min = [2.0, 2.5, 3.0][tier]
		w.initial_velocity_max = [4.5, 6.5, 8.0][tier] * maxf(size, 0.6)
		_water.amount_ratio = [0.2, 0.5, 1.0][tier]
		Dice.again(_water)
		VFX.on_the_clock(_water)
		var sp := _sparks.process_material as ShaderMaterial
		sp.set_shader_parameter("direction", out)
		sp.set_shader_parameter("spread", [0.25, 0.45, 0.85][tier])
		sp.set_shader_parameter("speed", [6.5, 8.0, 9.5][tier] * maxf(size, 0.85))
		sp.set_shader_parameter("floor_y", floor_y + 0.02)
		_sparks.amount_ratio = [0.55, 0.7, 1.0][tier]
		Dice.again(_sparks)
		VFX.on_the_clock(_sparks)
		var ground := Vector3(pos.x, floor_y, pos.z)
		if _spread:
			_spread.kill()
		_ring.visible = tier != LIGHT and low
		if _ring.visible:
			var across: float = RING[tier] * size
			_ring.global_transform = Transform3D(Basis.from_scale(Vector3(across, 1.0, across)), ground + Vector3.UP * 0.04)
			_ring.set_instance_shader_parameter("seed", Dice.r.randf() * 7.0)
			_ring.set_instance_shader_parameter("power", 0.45 if tier == HEAVY else 0.6)
			_ring.set_instance_shader_parameter("age", 0.0)
			_spread = _ring.create_tween().set_ignore_time_scale(true)
			_spread.tween_method(func(v: float) -> void: _ring.set_instance_shader_parameter("age", v), 0.0, 1.0, 0.26 if tier == HEAVY else 0.34)
			_spread.tween_callback(_ring.hide)
		_dust.visible = tier == KNOCKOUT and low
		if _dust.visible:
			_dust.global_position = ground + Vector3.UP * 0.12
			Dice.again(_dust)
			VFX.on_the_clock(_dust)
		else:
			_dust.emitting = false
		if _tween:
			_tween.kill()
		_light.position = -way * 0.45 + Vector3.UP * 0.35 # on the near side, so it lights the man who is hit
		_light.light_color = Color(1.0, 0.62, 0.3) if steel else (Color(0.75, 0.84, 1.0) if tier == LIGHT else Color(1.0, 0.8, 0.58))
		_light.light_energy = [0.35, 0.9, 1.4][tier] * (0.3 if Look.gentle() else 1.0)
		_light.visible = true
		_tween = _light.create_tween().set_ignore_time_scale(true)
		_tween.tween_property(_light, "light_energy", 0.0, 0.09 if tier == LIGHT else 0.14).set_ease(Tween.EASE_OUT)
		_tween.tween_callback(_light.hide)


## Fire at the mouth of a gun: two or three frames of flame, a lamp that lights the wall, a wisp of smoke.
class Muzzle extends Node3D:
	var _flame: MeshInstance3D
	var _wisp: GPUParticles3D
	var _light: OmniLight3D
	var _t := 9.0
	var _dir := Vector3.FORWARD

	func _ready() -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var Blast: GDScript = load("res://ai/blast.gd")
		_flame = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		_flame.mesh = q
		_flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_flame)
		var mat: ShaderMaterial = Blast.call("_mat", "smoke", "wisp", {"flip": "puff.png", "dense": 0.32, "glow": 0.1}, 0)
		_wisp = Blast.call("_cloud", self, mat, 4, 0.7, true)
		var pm := _wisp.process_material as ParticleProcessMaterial
		pm.emission_sphere_radius = 0.02
		pm.spread = 18.0
		pm.initial_velocity_min = 0.3
		pm.initial_velocity_max = 1.6
		pm.damping_min = 2.0
		pm.damping_max = 3.0
		pm.gravity = Vector3(0, 0.6, 0)
		pm.scale_min = 0.18
		pm.scale_max = 0.34
		pm.scale_curve = Blast.call("_ramp", [Vector2(0, 0.4), Vector2(1, 1.9)])
		pm.color = Color(0.42, 0.4, 0.42)
		_light = OmniLight3D.new()
		_light.omni_range = 6.5
		_light.light_specular = 0.7
		_light.light_volumetric_fog_energy = 0.0
		_light.visible = false
		add_child(_light)
		set_process(false)

	func play(pos: Vector3, dir: Vector3, color: Color, ours: bool) -> void:
		var Blast: GDScript = load("res://ai/blast.gd")
		global_position = pos
		_dir = dir.normalized()
		var tint := color if ours else color.lerp(Color(1.0, 0.6, 0.18), 0.7) # burning powder, with a touch of whose it is
		_flame.material_override = Blast.call("_mat", "flash", "muzzle" + tint.to_html(), {"mode": 0, "tint": tint}, 3)
		var cam := get_viewport().get_camera_3d()
		var shrink := clampf(cam.global_position.distance_to(pos) / 4.0, 0.3, 1.0) if cam else 1.0
		_flame.scale = Vector3.ONE * (0.9 if ours else 1.6) * shrink * Dice.r.randf_range(0.85, 1.15)
		_flame.visible = true
		_flame.set_instance_shader_parameter("seed", Dice.r.randf() * 30.0)
		_flame.set_instance_shader_parameter("power", 0.35 if Look.gentle() else 1.0)
		_light.light_color = tint
		_light.position = _dir * 0.3
		_light.visible = true
		(_wisp.process_material as ParticleProcessMaterial).direction = _dir
		Dice.again(_wisp)
		_t = 0.0
		set_process(true)
		_process(0.0)

	func stop() -> void:
		_flame.visible = false
		_light.visible = false
		_wisp.emitting = false
		set_process(false)

	func _process(delta: float) -> void:
		_t += delta / maxf(Engine.time_scale, 0.3)
		var cam := get_viewport().get_camera_3d()
		if cam:
			var local := cam.global_basis.inverse() * _dir
			_flame.set_instance_shader_parameter("angle", atan2(local.y, local.x))
		_flame.set_instance_shader_parameter("age", clampf(_t / 0.09, 0.0, 1.0))
		_flame.visible = _t < 0.09
		_light.light_energy = (0.6 if Look.gentle() else 3.2) * maxf(0.0, 1.0 - _t / 0.1)
		_light.visible = _t < 0.1
		if _t > 0.1:
			set_process(false)


## Where a round or a coin strikes something hard: sparks off it, a wink of light and a breath of grit.
class Spot extends Node3D:
	var _sparks: GPUParticles3D
	var _dust: GPUParticles3D
	var _light: OmniLight3D
	var _tween: Tween

	func _ready() -> void:
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		var Blast: GDScript = load("res://ai/blast.gd")
		_sparks = VFX._chips(self, 22, 0.55, Vector3.FORWARD, 0.6, 7.0, 1.3, -1.6)
		_sparks.emitting = false
		var mat: ShaderMaterial = Blast.call("_mat", "smoke", "grit", {"flip": "puff.png", "dense": 0.35, "glow": 0.1}, -4)
		_dust = Blast.call("_cloud", self, mat, 5, 0.32, true)
		_dust.explosiveness = 0.95
		var pm := _dust.process_material as ParticleProcessMaterial
		pm.emission_sphere_radius = 0.03
		pm.spread = 34.0
		pm.initial_velocity_min = 0.3
		pm.initial_velocity_max = 2.0
		pm.damping_min = 3.0
		pm.damping_max = 5.0
		pm.gravity = Vector3(0, -0.5, 0)
		pm.scale_min = 0.16
		pm.scale_max = 0.36
		pm.scale_curve = Blast.call("_ramp", [Vector2(0, 0.45), Vector2(1, 1.8)])
		pm.color = Color(0.55, 0.52, 0.5)
		_light = OmniLight3D.new()
		_light.light_color = Color(1.0, 0.7, 0.3)
		_light.omni_range = 2.8
		_light.light_volumetric_fog_energy = 0.0
		_light.visible = false
		add_child(_light)

	func play(pos: Vector3, way: Vector3, normal: Vector3, hot: bool) -> void:
		global_position = pos + normal * 0.06
		var sp := _sparks.process_material as ShaderMaterial
		sp.set_shader_parameter("direction", (way + normal * 0.6).normalized())
		sp.set_shader_parameter("speed", 7.5 if hot else 5.0)
		sp.set_shader_parameter("floor_y", U.ground_y(self, pos + normal * 0.2) + 0.02)
		_sparks.amount_ratio = 1.0 if hot else 0.4
		Dice.again(_sparks)
		(_dust.process_material as ParticleProcessMaterial).direction = normal
		Dice.again(_dust)
		if _tween:
			_tween.kill()
		_light.position = normal * 0.2
		_light.light_energy = (0.3 if Look.gentle() else 1.0) * (1.4 if hot else 0.8)
		_light.visible = true
		_tween = _light.create_tween().set_ignore_time_scale(true)
		_tween.tween_property(_light, "light_energy", 0.0, 0.14)
		_tween.tween_callback(_light.hide)
