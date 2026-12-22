extends "actor.gd"
## Baron Voss, three phases in the arena circle.
## 1: hover throne + gold revolver + thug waves, shield chipped by coins or broken by a 5000 combo.
## 2: on foot: ground slam (ollie it), dash charge (sidestep it), stunned (bash him).
## 3: faster, limo rams and a sweeping laser.

signal boss_defeated

enum { INTRO, THRONE, IDLE, SLAM_WARN, SLAM, DASH_WARN, DASH, STUNNED, LASER, SWIPE }

const ArenaT := preload("arena.gd")
const HEX := preload("shaders/hex.gdshader")

const TITLE := "BARON VOSS"
const ARENA := 15.0
const SIZE := 1.5 ## Voss himself
const REACH := 6.0 ## metres ahead of the skater, along the lens
## Short unvoiced warnings only: Missions plays the voiced taunts.
const WARNINGS := {2: "Jump the shockwave. Hit him when he is stunned.", 3: "Lasers and the limo. Keep moving."}

var phase := 1
var center := Vector3.ZERO
var mode := INTRO
var mode_t := 0.0
var attack_i := 0
var shot_t := 2.0
var wave_t := 1.0
var dash_dir := Vector3.FORWARD
var dash_len := 0.0
var ring_r := 0.0
var sweep := 0.0
var limo_t := 3.0
var limo: Node3D
var limo_dir := Vector3.FORWARD
var limo_from := Vector3.ZERO
var limo_p := -1.0
var _throne: Node3D
var _shield_fx: MeshInstance3D
var _shimmer := 0.0
var arena: Node3D
var _kick_t := 9.0
var _idle_total := 0.0
var _swipe_cd := 1.0
var _swiped := false
var _gesture_t := 2.0
var _ahead := Vector3.FORWARD
var _bulk := 1.0
var _swipe_ring: MeshInstance3D
var _ring: MeshInstance3D
var _strip: Node3D
var _limo_strip: Node3D
var _ring2: MeshInstance3D
var _sight: MeshInstance3D
var _posts: Array[MeshInstance3D] = []
var _lasers: Array[MeshInstance3D] = []
var _laser_mark: Array[MeshInstance3D] = []
var _stun_star: MeshInstance3D
var _slam_hit := false
var _dash_hit := false
var _limo_hit := false
var _beam_cool := 0.0


func _init() -> void:
	super()
	hostile = true
	kind = "boss"
	hp = 600.0
	max_hp = 600.0
	height = 2.2
	radius = 0.55


func _ready() -> void:
	super()
	if center == Vector3.ZERO:
		center = global_position
	vis.scale = Vector3.ONE * SIZE
	_throne = Node3D.new()
	add_child(_throne)
	var disc := CylinderMesh.new()
	disc.top_radius = 0.8
	disc.bottom_radius = 0.45
	disc.height = 0.3
	disc.radial_segments = 16
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("7a5a18")
	metal.metallic = 0.9
	metal.roughness = 0.25
	U.mesh_node(disc, metal, _throne, Vector3(0, -0.25, 0))
	U.mesh_node(U.box(Vector3(0.8, 2.0, 0.12)), metal, _throne, Vector3(0, 1.0, 0.55))
	var under := U.ring(_throne, U.CRIMSON, 0.72, 0.05, 0.9)
	under.top_level = false
	under.position.y = -0.5
	var trim := U.glow(U.GOLD, 1.3)
	var rim_ring := U.ring(_throne, U.GOLD, 0.85, 0.05, 1.0)
	rim_ring.top_level = false
	rim_ring.position.y = -0.02
	for x: float in [-1.0, 1.0]:
		# swept blades behind him give a silhouette without out-shouting the man
		for i in 3:
			var tall := 1.9 - i * 0.4
			var wing := U.mesh_node(U.box(Vector3(0.07, tall, 0.06)), metal, _throne, Vector3(x * (0.55 + i * 0.2), 1.35 - i * 0.2, 0.65))
			wing.rotation.z = -x * (0.22 + i * 0.18)
			U.mesh_node(U.box(Vector3(0.09, 0.07, 0.08)), trim, wing, Vector3(0, tall * 0.5, 0))
		U.mesh_node(U.box(Vector3(0.04, 2.0, 0.14)), trim, _throne, Vector3(x * 0.42, 1.0, 0.55))
	U.mesh_node(U.box(Vector3(0.9, 0.06, 0.16)), trim, _throne, Vector3(0, 2.02, 0.55))
	# soft key on face and coat from the skater's side, a low crimson rim behind
	for l: Array in [[Color(1.0, 0.9, 0.8), Vector3(0.9, 2.6, -2.0), 1.8], [Color(1.0, 0.08, 0.16), Vector3(-0.7, 2.6, 1.6), 2.5]]:
		var lamp := OmniLight3D.new()
		lamp.light_color = l[0]
		lamp.position = l[1]
		lamp.light_energy = l[2]
		lamp.omni_range = 5.0
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 70.0
		add_child(lamp)
	# dramatic under-light: a hot column off the throne's belly and a lamp throwing it up at him
	var jet := CylinderMesh.new()
	jet.top_radius = 0.35
	jet.bottom_radius = 0.08
	jet.height = 0.9
	jet.cap_top = false
	jet.cap_bottom = false
	U.mesh_node(jet, U.glow(Color(U.CRIMSON, 0.09), 1.2, true), _throne, Vector3(0, -0.65, 0))
	var under_lamp := OmniLight3D.new()
	under_lamp.light_color = Color(1.0, 0.25, 0.08)
	under_lamp.light_energy = 1.5
	under_lamp.omni_range = 4.0
	under_lamp.position = Vector3(0, -1.0, -0.9)
	_throne.add_child(under_lamp)
	var hex := ShaderMaterial.new()
	hex.shader = HEX
	_shield_fx = U.mesh_node(U.sphere(1.7, 32), hex, self, Vector3(0, 1.4, 0))
	_shield_fx.visible = false
	_swipe_ring = U.arc(self, U.CRIMSON, 3.3)
	arena = ArenaT.new()
	add_child(arena)
	arena.build(center)
	_ring = U.ring(self, U.CRIMSON, 1.0, 0.04, 1.1)
	_ring.visible = false
	_ring2 = U.ring(self, U.GOLD, 1.0, 0.02, 1.3)
	_ring2.visible = false
	for i in 24:
		var post := U.mesh_node(U.box(Vector3(0.12, 0.7, 0.12)), U.glow(U.GOLD if i % 2 == 0 else U.CRIMSON, 1.5), self)
		post.top_level = true
		post.visible = false
		_posts.append(post)
	_sight = U.beam(self, U.GOLD, 0.018)
	for i in 6:
		_lasers.append(U.beam(self, U.CRIMSON, 0.035, 1.3))
	_stun_star = U.ring(self, U.GOLD, 0.45, 0.1)
	_stun_star.top_level = false
	_stun_star.position.y = 2.7
	_stun_star.visible = false
	global_position = center + Vector3(0, 5.0, -ARENA * 0.8)
	reset_physics_interpolation()
	G.boss_hp.emit(TITLE, 1.0)
	U.sfx("heat_up")


func aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.3


func _warn() -> void:
	G.subtitle.emit(TITLE, WARNINGS[phase], 2.5)


func _set_mode(m: int) -> void:
	if mode == STUNNED and m != STUNNED and vis:
		recover()
		vis.scale = Vector3.ONE * SIZE
	mode = m
	mode_t = 0.0
	_stun_star.visible = m == STUNNED
	_swipe_ring.visible = m == SWIPE
	_ring.visible = false
	_ring2.visible = false
	for post in _posts:
		post.visible = false
	for l in _lasers:
		l.visible = false
	_sight.visible = false
	if _strip:
		_strip.queue_free()
		_strip = null


func _speed_up() -> float:
	return 0.7 if phase == 3 else 1.0


func _next_attack() -> void:
	_idle_total = 0.0
	attack_i += 1
	var order: Array[int] = [SLAM_WARN, DASH_WARN]
	if phase == 3:
		order = [SLAM_WARN, DASH_WARN, LASER]
	var m: int = order[attack_i % order.size()]
	_set_mode(m)
	var p := U.player_pos()
	if m == DASH_WARN:
		var to := p - global_position
		to.y = 0.0
		dash_dir = to.normalized() if to.length() > 0.1 else Vector3.FORWARD
		dash_len = clampf(to.length() + 6.0, 8.0, ARENA * 1.8)
		_strip = U.lane(self, U.CRIMSON, global_position, global_position + dash_dir * dash_len, 2.2)
		U.sfx_at("siren_blip", global_position, 0.0, 0.6)
	elif m == SLAM_WARN:
		_ring.visible = true
		_ring.scale = Vector3(3.0, 0.3, 3.0)
		U.place(_ring, global_position + Vector3.UP * 0.1)
		anim("taunt")
		U.sfx_at("heat_up", global_position)
	elif m == LASER:
		sweep = atan2(p.z - global_position.z, p.x - global_position.x) - 1.6


func winding() -> bool:
	return alive and (mode == SWIPE and not _swiped or mode == DASH_WARN or mode == SLAM_WARN)


func urgency() -> float:
	return clampf(mode_t / 0.8, 0.0, 1.0)


func think(_dt: float) -> void:
	pass


func step(delta: float) -> void:
	mode_t += delta
	var p := U.player_pos()
	var to := p - global_position
	_shimmer = maxf(0.0, _shimmer - delta * 2.5)
	_shield_fx.visible = _shimmer > 0.0
	_shield_fx.set_instance_shader_parameter("hit", _shimmer)
	if arena == null:
		return
	arena.leash(delta)
	_kick_t = 0.0 if arena.near_kicker(p) else _kick_t + delta
	_swipe_cd -= delta
	face(dash_dir if mode == DASH or mode == DASH_WARN else to, delta, 6.0)
	if phase == 1:
		_throne_phase(delta, p)
		return
	match mode:
		INTRO:
			# drop from the throne to the floor
			var floor_p := Vector3(global_position.x, center.y, global_position.z).move_toward(center, 6.0 * delta)
			global_position = Vector3(floor_p.x, move_toward(global_position.y, center.y, 7.0 * delta), floor_p.z)
			if mode_t > 1.6 and absf(global_position.y - center.y) < 0.05:
				_set_mode(IDLE)
		IDLE:
			var flat := Vector3(to.x, 0, to.z)
			var d := flat.length()
			var dir := flat / d if d > 0.05 else Vector3.FORWARD
			var pace := 6.5 if phase == 3 else 5.0
			# stay in his face: close in, then circle at blade's reach
			var v := dir * pace if d > 3.0 else Vector3(-dir.z, 0, dir.x) * 2.6
			if U.player_down_now():
				v = -dir * 3.0 if d < 6.0 else Vector3.ZERO
				_swipe_cd = 0.8
			else:
				_idle_total += delta
			_walk(v, delta)
			pose_move(v.length(), delta)
			if d < 3.4 and _swipe_cd <= 0.0 and absf(to.y) < 1.5:
				_set_mode(SWIPE)
				_swiped = false
				anim("taunt")
				U.sfx_at("pickup", global_position, 0.0, 0.5)
			elif _idle_total > 1.5 * _speed_up():
				_next_attack()
		SWIPE:
			var wind := 0.55 * _speed_up()
			var k := clampf(mode_t / wind, 0.0, 1.0)
			U.set_arc(_swipe_ring, global_position, k)
			pose_move(0.0, delta)
			if not _swiped and k >= 1.0:
				_swiped = true
				anim("punch")
				U.sfx_at("bash", global_position, 2.0, 0.6)
				Fx.impact(global_position + Vector3.UP * 1.1 - global_basis.z * 1.6, -global_basis.z, U.CRIMSON, 1.6)
				_swipe_ring.visible = false
				var combat := get_tree().get_first_node_in_group("combat")
				if Vector2(to.x, to.z).length() < 3.4 and absf(to.y) < 1.2 and not (combat and combat.call("try_matador", self)):
					U.hurt(12.0, global_position, "melee")
			if mode_t > wind + 0.7:
				_swipe_cd = 1.4 * _speed_up()
				_set_mode(IDLE)
		SLAM_WARN:
			var k := clampf(mode_t / (0.9 * _speed_up()), 0.0, 1.0)
			_ring.scale = Vector3(lerpf(3.5, 1.2, k), 0.3, lerpf(3.5, 1.2, k))
			vis.position.y = sin(k * PI) * 1.6
			if k >= 1.0:
				_set_mode(SLAM)
				_ring.visible = true
				ring_r = 1.0
				_slam_hit = false
				vis.position.y = 0.0
				Juice.shake(0.6)
				U.sfx_at("explosion", global_position)
				U.burst(global_position, "land")
		SLAM:
			_ring.visible = true
			ring_r += 14.0 * delta * (1.25 if phase == 3 else 1.0)
			_ring.scale = Vector3(ring_r, 0.6, ring_r)
			_ring2.visible = true
			_ring2.scale = Vector3(ring_r * 0.86, 0.5, ring_r * 0.86)
			U.place(_ring2, _ring.global_position)
			for i in _posts.size():
				var ang := TAU * i / _posts.size()
				_posts[i].visible = true
				U.place(_posts[i], _ring.global_position + Vector3(cos(ang) * ring_r, 0.25 * absf(sin(ring_r * 1.3 + i)), sin(ang) * ring_r))
			var d := Vector2(to.x, to.z).length()
			if not _slam_hit and absf(d - ring_r) < 0.7 and p.y - center.y < 0.55:
				_slam_hit = true
				_shove(to.normalized() * 8.0 + Vector3.UP * 5.0, "slam")
				U.hurt(18.0, global_position)
			if not _slam_hit and absf(d - ring_r) < 0.7 and p.y - center.y >= 0.55:
				_slam_hit = true
				U.trick("Matador", 800)
				G.toast.emit("MATADOR", "good")
			if ring_r > ARENA:
				_next_after_attack()
		DASH_WARN:
			if mode_t > 0.8 * _speed_up():
				_set_mode(DASH)
				_dash_hit = false
				U.sfx_at("boost", global_position)
		DASH:
			var speed := 26.0 if phase == 3 else 22.0
			_walk(dash_dir * speed, delta)
			pose_move(speed, delta)
			if not _dash_hit and Vector2(to.x, to.z).length() < 1.5 and absf(to.y) < 1.8:
				_dash_hit = true
				_shove(dash_dir * 10.0 + Vector3.UP * 5.0, "charge")
				U.hurt(20.0, global_position)
			if mode_t * speed >= dash_len or Vector2(global_position.x - center.x, global_position.z - center.z).length() > ARENA - 0.5:
				_set_mode(STUNNED)
				anim("cower")
				U.sfx_at("land_hard", global_position)
		STUNNED:
			pose_move(0.0, delta)
			_stun_star.rotation.y += delta * 8.0
			if mode_t > 2.5 * _speed_up():
				_next_after_attack()
		LASER:
			_laser_sweep(delta, p)
	if phase == 3:
		_limo_step(delta, p)


func _next_after_attack() -> void:
	_set_mode(IDLE)


func _walk(v: Vector3, delta: float) -> void:
	var np := global_position + v * delta
	var off := Vector2(np.x - center.x, np.z - center.z)
	if off.length() > ARENA:
		off = off.normalized() * ARENA
		np.x = center.x + off.x
		np.z = center.z + off.y
	global_position = Vector3(np.x, center.y, np.z)


func _shove(vel: Vector3, reason: String) -> void:
	if not is_instance_valid(G.player) or not U.can_hurt():
		return
	if G.player.has_method("launch"):
		G.player.call("launch", vel)
	elif G.player.has_method("force_bail"):
		G.player.call("force_bail", reason)


func _throne_phase(delta: float, p: Vector3) -> void:
	var a := Time.get_ticks_msec() * 0.00025
	var cam := get_viewport().get_camera_3d()
	var look := -cam.global_basis.z if cam else Vector3.FORWARD
	look.y = 0.0
	look = look.normalized()
	# nine metres ahead of the lens, leading the skater so he never falls behind the screen
	# smooth the lens direction, then hang him a fixed reach ahead of the skater: he can never lag
	_ahead = _ahead.slerp(look, 1.0 - exp(-5.0 * delta)).normalized()
	var flat := p + _ahead * REACH + Vector3(-_ahead.z, 0, _ahead.x) * sin(a * 3.0) * 0.7
	var y := lerpf(global_position.y, center.y + 2.4 + sin(a * 4.0) * 0.25, 1.0 - exp(-3.0 * delta))
	var want := Vector3(flat.x, y, flat.z)
	# no wall between him and the lens: come closer until the line is clear
	if cam:
		var ray := PhysicsRayQueryParameters3D.create(cam.global_position, want + Vector3.UP * 1.8, 1)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			want = Vector3(p.x + _ahead.x * 4.0, maxf(y, p.y + 3.0), p.z + _ahead.z * 4.0)
	global_position = global_position.lerp(want, 1.0 - exp(-12.0 * delta))
	# a lens that widens with speed shrinks him: grow to hold his size on screen
	var wide := clampf(tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(36.0)), 1.0, 1.35) if cam else 1.0
	_bulk = lerpf(_bulk, wide, 1.0 - exp(-4.0 * delta))
	vis.scale = Vector3.ONE * SIZE * _bulk
	_throne.scale = Vector3.ONE * _bulk
	_throne.rotation = Vector3(sin(a * 5.0) * 0.03, 0, sin(a * 3.3) * 0.05)
	_gesture_t -= delta
	if _gesture_t <= 0.0 and shot_t > 1.0:
		_gesture_t = 2.6
		anim(["voss_point", "voss_beckon", "voss_laugh"][randi() % 3])
	elif vis.has_method("current_action") and vis.call("current_action") == "":
		anim("voss_idle")
	shot_t -= delta
	if shot_t < 0.8 and shot_t + delta >= 0.8:
		mode = THRONE
		anim("voss_aim")
	var muzzle := aim_point() - global_transform.basis.z * 0.8
	if shot_t < 0.8:
		if shot_t > 0.25:
			dash_dir = p + Vector3.UP * 0.9
		U.aim_beam(_sight, muzzle, dash_dir)
		# keep facing the skater, not the point stored for the shot
		face(p - global_position, delta, 10.0)
	if shot_t <= 0.0:
		shot_t = 2.4
		_sight.visible = false
		if crowd:
			crowd.call("enemy_shot", muzzle, dash_dir, 12.0, 34.0, U.GOLD)
	if U.player_down_now():
		shot_t = maxf(shot_t, 1.2)
	wave_t -= delta
	if wave_t <= 0.0:
		wave_t = 4.0
		if crowd and int(crowd.call("count", "boss_wave")) == 0:
			crowd.call("spawn_wave", "thug", 4, center, ARENA * 0.6, "boss_wave")


func _laser_sweep(delta: float, p: Vector3) -> void:
	_beam_cool -= delta
	var warm := 0.8
	if mode_t > warm:
		sweep += delta * 1.5
	var y := center.y + 0.45
	var origin := Vector3(global_position.x, y, global_position.z)
	for i in _lasers.size():
		# two arms of three blades each
		var ang := sweep + (i / 3) * PI + (i % 3 - 1) * 0.17
		var dir := Vector3(cos(ang), 0, sin(ang))
		U.aim_beam(_lasers[i], origin + dir * 0.9, origin + dir * ARENA * 1.6)
		# thin and blinking while warming up
		_lasers[i].transparency = 0.0 if mode_t > warm else (0.6 if fmod(mode_t, 0.16) < 0.08 else 0.95)
		if mode_t > warm and p.y - center.y < 0.45:
			var rel := Vector2(p.x - origin.x, p.z - origin.z)
			var fwd := Vector2(dir.x, dir.z)
			if rel.dot(fwd) > 0.8 and absf(rel.cross(fwd)) < 0.35 and _beam_cool <= 0.0:
				_beam_cool = 1.0
				U.hurt(14.0, global_position)
	if mode_t > 4.6:
		_next_after_attack()


func _limo_step(delta: float, p: Vector3) -> void:
	if limo_p < 0.0:
		limo_t -= delta
		if limo_t > 0.0:
			return
		limo_dir = Vector3(p.x - center.x, 0, p.z - center.z)
		var side := randf() * TAU
		limo_from = center + Vector3(cos(side), 0, sin(side)) * (ARENA + 8.0)
		limo_dir = Vector3(p.x - limo_from.x, 0, p.z - limo_from.z).normalized()
		limo_p = 0.0
		_limo_hit = false
		_limo_strip = U.lane(self, U.GOLD, limo_from, limo_from + limo_dir * (ARENA * 2.0 + 16.0), 2.8)
		var path := "res://assets/models/cars/car_lux.glb"
		limo = (load(path) as PackedScene).instantiate() if ResourceLoader.exists(path) else Node3D.new()
		limo.top_level = true
		add_child(limo)
		_dress_limo(limo)
		limo.global_transform = Transform3D(Basis.looking_at(limo_dir), limo_from)
		limo.reset_physics_interpolation()
		limo.visible = false
		U.sfx_at("horn", limo_from)
		return
	limo_p += delta
	if limo_p < 1.1:
		return
	limo.visible = true
	var travel := (limo_p - 1.1) * 30.0
	limo.global_position = limo_from + limo_dir * travel
	var rel := p - limo.global_position
	if not _limo_hit and absf(rel.dot(limo_dir)) < 3.3 and absf(rel.dot(Vector3(-limo_dir.z, 0, limo_dir.x))) < 1.5 and rel.y < 1.5:
		_limo_hit = true
		_shove(limo_dir * 12.0 + Vector3.UP * 6.0, "limo")
		U.hurt(20.0, limo.global_position)
	if travel > ARENA * 2.0 + 16.0:
		_end_limo()


## Headlights that cut through the rain: hot lamps, long cones and two real spots.
func _dress_limo(car: Node3D) -> void:
	for x: float in [-0.75, 0.75]:
		U.mesh_node(U.box(Vector3(0.36, 0.14, 0.08)), U.glow(Color(1.0, 0.95, 0.8), 3.0), car, Vector3(x, 0.7, -3.12))
		var beam := U.mesh_node(Car._cone(), Car._cone_mat, car, Vector3(x, 0.7, -3.1))
		beam.scale = Vector3(1.3, 1.3, 2.6)
		var spot := SpotLight3D.new()
		spot.light_color = Color(1.0, 0.92, 0.75)
		spot.light_energy = 8.0
		spot.spot_range = 22.0
		spot.spot_angle = 22.0
		spot.position = Vector3(x, 0.75, -3.2)
		car.add_child(spot)
		U.mesh_node(U.box(Vector3(0.4, 0.1, 0.08)), U.glow(U.CRIMSON, 2.5), car, Vector3(x, 0.8, 3.12))


func _end_limo() -> void:
	limo_p = -1.0
	limo_t = 6.0
	if limo:
		limo.queue_free()
		limo = null
	if _limo_strip:
		_limo_strip.queue_free()
		_limo_strip = null


## A banked 5000+ combo tears the shield down.
func on_combo(total: int) -> void:
	if alive and phase == 1 and total >= 5000:
		G.toast.emit("SHIELD BROKEN", "good")
		_apply(hp - max_hp * 2.0 / 3.0)


func take_hit(damage: float, impulse: Vector3, source: String) -> void:
	if not alive:
		return
	# riding one of the ring ramps into him hits three times as hard
	var boosted := source == "bash" and U.player_state() == 1 and _kick_t < 1.8
	if boosted:
		G.toast.emit("RAMP STRIKE x3", "good")
		U.trick("Ramp Strike", 1200)
	if phase == 1:
		if source != "coin" and not boosted:
			return
		_shimmer = 1.0
		if boosted:
			damage = 70.0 * 3.0
		_apply(minf(damage, hp - max_hp * 2.0 / 3.0))
		return
	if source == "bash":
		damage = minf(damage, 70.0) * (3.0 if boosted else 1.0)
	# open when stunned, and while he is following through after a swipe
	if mode != STUNNED and not (mode == SWIPE and _swiped) and not boosted:
		_shimmer = 1.0
		damage *= 0.25
		U.burst(aim_point(), "ricochet")
	_apply(damage)
	if alive:
		knock = impulse * 0.05


func _apply(damage: float) -> void:
	Fx.number(aim_point() + Vector3.UP * 1.0, str(roundi(minf(damage, hp))), U.GOLD, 1.1)
	Fx.impact(aim_point() - global_basis.z * 0.5, global_basis.z, U.GOLD, 0.8)
	hp = maxf(0.0, hp - damage)
	U.sfx_at("coin_hit", global_position)
	U.burst(aim_point(), "ricochet")
	G.boss_hp.emit(TITLE, hp / max_hp)
	if phase == 1 and hp <= max_hp * 2.0 / 3.0 + 0.01:
		phase = 2
		_set_mode(INTRO)
		_throne.visible = false
		U.burst(global_position, "explosion")
		U.sfx_at("glass", global_position)
		if crowd:
			crowd.call("clear", "boss_wave")
		_warn()
	elif phase == 2 and hp <= max_hp / 3.0 + 0.01:
		phase = 3
		_set_mode(IDLE)
		limo_t = 2.0
		_warn()
		U.sfx("heat_up")
	if hp <= 0.0:
		die(Vector3.UP * 9.0 - global_transform.basis.z * -8.0, "boss")


func _on_death(_source: String) -> void:
	_set_mode(IDLE)
	_end_limo()
	_shield_fx.visible = false
	if arena:
		arena.queue_free()
		arena = null
	_stun_star.visible = false
	G.boss_hp.emit(TITLE, -1.0)
	G.add_money(2000)
	U.burst(aim_point(), "coin")
	Juice.shake(0.8)
	boss_defeated.emit()


## Cleared or freed mid-fight: the boss bar and boss mood must go with him.
func _exit_tree() -> void:
	G.boss_hp.emit(TITLE, -1.0)
