extends "actor.gd"
## Baron Voss, three phases in the arena circle.
## 1: hover throne + gold revolver + thug waves, shield chipped by coins or broken by a 5000 combo.
## 2: on foot: ground slam (ollie it), dash charge (sidestep it), stunned (bash him).
## 3: faster, limo rams and a sweeping laser.

signal boss_defeated

enum { INTRO, THRONE, IDLE, SLAM_WARN, SLAM, DASH_WARN, DASH, STUNNED, LASER }

const TITLE := "BARON VOSS"
const ARENA := 15.0
const TAUNTS := {
	1: ["You skate on my streets? I own the concrete.", "Razorbacks! Break his board, then break him."],
	2: ["Fine. I will crush you myself.", "Jump, little man. Jump!"],
	3: ["Bring the car around!", "Nobody takes Dallas from Voss!"],
}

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
var _bubble: MeshInstance3D
var _ring: MeshInstance3D
var _strip: MeshInstance3D
var _limo_strip: MeshInstance3D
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
	vis.scale = Vector3.ONE * 1.18
	_throne = Node3D.new()
	add_child(_throne)
	var disc := CylinderMesh.new()
	disc.top_radius = 1.5
	disc.bottom_radius = 0.9
	disc.height = 0.45
	disc.radial_segments = 16
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("7a5a18")
	metal.metallic = 0.9
	metal.roughness = 0.25
	U.mesh_node(disc, metal, _throne, Vector3(0, -0.25, 0))
	U.mesh_node(U.box(Vector3(1.3, 1.9, 0.2)), metal, _throne, Vector3(0, 0.95, 0.65))
	var under := U.ring(_throne, U.CRIMSON, 1.35, 0.3)
	under.top_level = false
	under.position.y = -0.5
	_bubble = U.mesh_node(U.sphere(1.7, 24), U.glow(Color(U.GOLD, 0.13), 1.2, true), self, Vector3(0, 1.1, 0))
	_ring = U.ring(self, U.CRIMSON, 1.0, 0.04, 1.1)
	_ring.visible = false
	for i in 2:
		_lasers.append(U.beam(self, U.CRIMSON, 0.1, 1.8))
	_stun_star = U.ring(self, U.GOLD, 0.45, 0.1)
	_stun_star.top_level = false
	_stun_star.position.y = 2.7
	_stun_star.visible = false
	global_position = center + Vector3(0, 5.0, -ARENA * 0.8)
	reset_physics_interpolation()
	G.boss_hp.emit(TITLE, 1.0)
	_taunt()
	U.sfx("heat_up")


func aim_point() -> Vector3:
	return global_position + Vector3.UP * 1.3


func _taunt() -> void:
	var lines: Array = TAUNTS[phase]
	G.subtitle.emit(TITLE, lines.pick_random(), 3.5)


func _set_mode(m: int) -> void:
	if mode == STUNNED and m != STUNNED and vis:
		recover()
		vis.scale = Vector3.ONE * 1.18
	mode = m
	mode_t = 0.0
	_stun_star.visible = m == STUNNED
	_ring.visible = false
	for l in _lasers:
		l.visible = false
	if _strip:
		_strip.queue_free()
		_strip = null


func _speed_up() -> float:
	return 0.7 if phase == 3 else 1.0


func _next_attack() -> void:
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
		_strip = U.strip(self, U.CRIMSON, global_position, global_position + dash_dir * dash_len, 2.2)
		U.sfx_at("siren_blip", global_position, 0.0, 0.6)
	elif m == SLAM_WARN:
		_ring.visible = true
		_ring.scale = Vector3(3.0, 0.3, 3.0)
		U.place(_ring, global_position + Vector3.UP * 0.1)
		anim("taunt")
		U.sfx_at("heat_up", global_position)
	elif m == LASER:
		sweep = atan2(p.z - global_position.z, p.x - global_position.x) - 1.6


func think(_dt: float) -> void:
	pass


func step(delta: float) -> void:
	mode_t += delta
	var p := U.player_pos()
	var to := p - global_position
	_bubble.visible = phase == 1
	_bubble.scale = Vector3.ONE * (1.0 + sin(Time.get_ticks_msec() * 0.006) * 0.03)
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
			if flat.length() > 4.0:
				_walk(flat.normalized() * (4.5 if phase == 3 else 3.0), delta)
				pose_move(3.0, delta)
			else:
				pose_move(0.0, delta)
			if mode_t > 1.6 * _speed_up():
				_next_attack()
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
			var d := Vector2(to.x, to.z).length()
			if not _slam_hit and absf(d - ring_r) < 0.7 and p.y - center.y < 0.55:
				_slam_hit = true
				_shove(to.normalized() * 8.0 + Vector3.UP * 5.0, "slam")
				G.damage_player(18.0, global_position)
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
				G.damage_player(20.0, global_position)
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
	if not is_instance_valid(G.player):
		return
	if G.player.has_method("launch"):
		G.player.call("launch", vel)
	elif G.player.has_method("force_bail"):
		G.player.call("force_bail", reason)


func _throne_phase(delta: float, p: Vector3) -> void:
	var a := Time.get_ticks_msec() * 0.00025
	var want := center + Vector3(sin(a) * ARENA * 0.55, 5.0 + sin(a * 4.0) * 0.4, -ARENA * 0.75)
	global_position = global_position.lerp(want, 1.0 - exp(-2.0 * delta))
	shot_t -= delta
	if shot_t < 0.8 and shot_t + delta >= 0.8:
		mode = THRONE
	var muzzle := aim_point() - global_transform.basis.z * 0.8
	if shot_t < 0.8:
		if shot_t > 0.25:
			dash_dir = p + Vector3.UP * 0.9
		U.aim_beam(_lasers[0], muzzle, dash_dir)
		# keep facing the skater, not the point stored for the shot
		face(p - global_position, delta, 10.0)
	if shot_t <= 0.0:
		shot_t = 2.4
		_lasers[0].visible = false
		anim("shoot")
		if crowd:
			crowd.call("enemy_shot", muzzle, dash_dir, 12.0, 34.0, U.GOLD)
	wave_t -= delta
	if wave_t <= 0.0:
		wave_t = 4.0
		if crowd and int(crowd.call("count", "boss_wave")) == 0:
			crowd.call("spawn_wave", "thug", 4, center, ARENA * 0.6, "boss_wave")
			_taunt()


func _laser_sweep(delta: float, p: Vector3) -> void:
	_beam_cool -= delta
	var warm := 0.8
	if mode_t > warm:
		sweep += delta * 1.5
	var y := center.y + 0.45
	var origin := Vector3(global_position.x, y, global_position.z)
	for i in 2:
		var ang := sweep + i * PI
		var dir := Vector3(cos(ang), 0, sin(ang))
		U.aim_beam(_lasers[i], origin + dir * 0.8, origin + dir * ARENA * 1.6)
		# thin and blinking while warming up
		_lasers[i].transparency = 0.0 if mode_t > warm else (0.6 if fmod(mode_t, 0.16) < 0.08 else 0.95)
		if mode_t > warm and p.y - center.y < 0.45:
			var rel := Vector2(p.x - origin.x, p.z - origin.z)
			var fwd := Vector2(dir.x, dir.z)
			if rel.dot(fwd) > 0.8 and absf(rel.cross(fwd)) < 0.4:
				if _beam_cool <= 0.0:
					_beam_cool = 1.0
					G.damage_player(14.0, global_position)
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
		_limo_strip = U.strip(self, U.GOLD, limo_from, limo_from + limo_dir * (ARENA * 2.0 + 16.0), 2.8)
		var path := "res://assets/models/cars/car_lux.glb"
		limo = (load(path) as PackedScene).instantiate() if ResourceLoader.exists(path) else Node3D.new()
		limo.top_level = true
		add_child(limo)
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
		G.damage_player(20.0, limo.global_position)
	if travel > ARENA * 2.0 + 16.0:
		_end_limo()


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
	if phase == 1:
		if source != "coin":
			return
		U.burst(aim_point() - impulse.normalized() * 1.6, "ricochet")
		_apply(minf(damage, hp - max_hp * 2.0 / 3.0))
		return
	if source == "bash":
		damage = minf(damage, 70.0)
	if mode != STUNNED:
		damage *= 0.25
		U.burst(aim_point(), "ricochet")
	_apply(damage)
	if alive:
		knock = impulse * 0.05


func _apply(damage: float) -> void:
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
		_taunt()
	elif phase == 2 and hp <= max_hp / 3.0 + 0.01:
		phase = 3
		_set_mode(IDLE)
		limo_t = 2.0
		_taunt()
		U.sfx("heat_up")
	if hp <= 0.0:
		die(Vector3.UP * 9.0 - global_transform.basis.z * -8.0, "boss")


func _on_death(_source: String) -> void:
	_set_mode(IDLE)
	_end_limo()
	_bubble.visible = false
	_stun_star.visible = false
	G.boss_hp.emit(TITLE, -1.0)
	G.subtitle.emit(TITLE, "This city... was mine...", 4.0)
	G.add_money(2000)
	U.burst(aim_point(), "coin")
	Juice.shake(0.8)
	boss_defeated.emit()
