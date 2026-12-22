extends "actor.gd"
## Razorback or Nova enforcer. Loiters with its crew until it spots the skater, then plays a role:
## front, flank (cuts off the line), rider (hover-board chaser), brute (shield) or pistol.

const Gear := preload("gear.gd")

enum { IDLE, ALERT, CHASE, WINDUP, RECOVER, AIM, SHOOT, STAGGER }

const CHASE_SPEED := 6.5
const WINDUP_TIME := 0.45
const RIDER_WINDUP := 0.3
const AIM_TIME := 0.7
const BARKS: PackedStringArray = ["There he is! Box him in!", "Baldy's in the yard! Cut him off!", "Get that board!", "Left side! Don't let him roll!"]

static var _last_bark := -10000

var mode := IDLE
var mode_t := 0.0
var variant := "" ## "" brawler | pistol | rider | brute
var role := 0 ## 0 straight at him, -1 / 1 flanks
var activity := "lean" ## lean | taunt | spray | talk
var home := Vector3.ZERO
var guard := false
var guard_radius := 14.0
var gunner := false
var shield := false
var shots_left := 0
var cool := 0.0
var aim_at := Vector3.ZERO
var strafe := 1.0
var alert_in := -1.0
var _move := Vector3.ZERO
var _idle_t := 0.0
var _flash: MeshInstance3D
var _laser: MeshInstance3D
var _shield: Node3D
var _board: Node3D
var _glyph: Label3D
var _can: Node3D


func _init() -> void:
	super()
	hostile = true
	gunner = false
	strafe = 1.0 if randf() < 0.5 else -1.0
	_idle_t = randf() * 2.0


func _ready() -> void:
	if variant == "brute":
		radius = 0.5
		height = 2.2
	super()
	home = global_position
	var col := U.AMBER if kind == "enforcer" else U.MAGENTA
	_flash = U.mesh_node(U.sphere(0.09), U.glow(U.AMBER, 1.6), self, Vector3(0, height + 0.35, 0))
	_flash.visible = false
	_laser = U.beam(self, col, 0.02)
	_glyph = Fx.glyph(self, "!", col, height + 0.55)
	if kind == "thug":
		match variant:
			"pistol":
				gunner = true
				Gear.pistol(self, vis)
				Gear.tint(vis, Color(U.GOLD, 0.1))
			"rider":
				_board = Gear.hoverboard(self, vis)
				vis.scale = Vector3.ONE * 0.94
				vis.position.y = 0.2
				Gear.tint(vis, Color(U.MAGENTA, 0.08))
				if vis.has_method("set_pose"):
					vis.call("set_pose", "ride", 1.0)
			"brute":
				vis.scale = Vector3.ONE * 1.28
				_shield = Gear.brute(self, vis)
				Gear.tint(vis, Color(0.35, 0.0, 0.3, 0.3))
			_:
				Gear.pipe(self, vis)
		if activity == "spray":
			_can = Gear.can(self, vis)
	if shield and not _shield:
		_shield = U.mesh_node(U.box(Vector3(0.75, 1.15, 0.05)), U.glow(Color(U.AMBER, 0.2), 0.9, true), self, Vector3(0, 0.95, -0.55))


func _set_mode(m: int) -> void:
	mode = m
	mode_t = 0.0
	_flash.visible = m == WINDUP
	_laser.visible = false
	_glyph.visible = m == ALERT
	if m != IDLE and _can:
		_can.visible = false
	if (m == CHASE or m == IDLE or m == STAGGER or m == ALERT) and crowd:
		crowd.call("release_token", self)


## Spotted him: glyph, bark, and tell the crew with a little stagger.
func alert(spread: bool) -> void:
	if mode != IDLE:
		return
	_set_mode(ALERT)
	vis.rotation.x = 0.0
	vis.rotation.z = 0.0
	anim("taunt")
	var now := Time.get_ticks_msec()
	if kind == "thug" and now - _last_bark > 6000:
		_last_bark = now
		G.subtitle.emit("RAZORBACK", BARKS[randi() % BARKS.size()], 1.6)
		U.sfx_at("heat_up", global_position, -6.0, 1.3)
	if spread and crowd:
		crowd.call("alert_crew", self)


func think(dt: float) -> void:
	lod()
	cool = maxf(0.0, cool - dt)
	var p := U.player_pos()
	var to := p - global_position
	var d := Vector2(to.x, to.z).length()
	# a rider keeps rolling through its own swing
	if not (variant == "rider" and (mode == WINDUP or mode == RECOVER)):
		_move = Vector3.ZERO
	match mode:
		IDLE:
			var see := guard_radius if guard else 22.0
			if d < see and absf(to.y) < 6.0:
				alert(true)
			elif global_position.distance_to(home) > 1.5:
				_move = (home - global_position).normalized() * 1.5
		CHASE:
			if d > (guard_radius * 2.5 if guard else 60.0):
				_set_mode(IDLE)
				return
			_plan(p, to, d)
			if crowd:
				var push: Vector3 = crowd.call("separation", self)
				_move += push


func _plan(p: Vector3, to: Vector3, d: float) -> void:
	var dir := Vector3(to.x, 0, to.z).normalized()
	var side := Vector3(-dir.z, 0, dir.x) * strafe
	var pv := U.player_vel()
	pv.y = 0.0
	var speed := pv.length()
	var reach := 3.2 if variant == "rider" else 2.4
	if gunner:
		if d > 12.0:
			_move = dir * CHASE_SPEED
		elif d < 6.0:
			_move = -dir * 3.0 + side * 2.0
		else:
			_move = side * 1.8
		if cool <= 0.0 and d > 3.0 and d < 22.0 and _token():
			_set_mode(AIM)
			aim_at = p + Vector3.UP * 0.9
		return
	# aim where the skater is going; flankers go wide of that point to close the line
	var lead := p + pv * clampf(d / 12.0, 0.0, 0.9)
	if role != 0 and speed > 2.0 and d > 4.0:
		var ahead := pv / speed
		lead += ahead * 4.0 + Vector3(-ahead.z, 0, ahead.x) * (role * clampf(d * 0.45, 2.0, 5.0))
	elif role != 0 and d > 5.0:
		lead += side * 4.0
	var go := lead - global_position
	go.y = 0.0
	var top := CHASE_SPEED
	if variant == "rider":
		top = clampf(speed + 3.5, 9.0, 16.0)
	elif variant == "brute":
		top = 4.2
	_move = go.normalized() * top if d > 1.6 else Vector3.ZERO
	if cool <= 0.0 and d < reach and absf(to.y) < 1.8 and _token():
		_set_mode(WINDUP)
		U.sfx_at("pickup", global_position, -6.0, 0.6)


func _token() -> bool:
	return crowd == null or crowd.call("request_token", self)


func step(delta: float) -> void:
	mode_t += delta
	var p := U.player_pos()
	var to := p - global_position
	if alert_in >= 0.0:
		alert_in -= delta
		if alert_in < 0.0:
			alert(false)
	match mode:
		IDLE:
			_loiter(delta)
			if _move.length() > 0.5:
				face(_move, delta)
		ALERT:
			face(to, delta)
			_glyph.scale = Vector3.ONE * (1.0 + maxf(0.0, 0.25 - mode_t) * 3.0)
			if mode_t > 0.55:
				_set_mode(CHASE)
		CHASE:
			face(_move if _move.length() > 2.0 else to, delta)
			if is_on_wall():
				_move = (_move + Vector3(-to.z, 0, to.x).normalized() * strafe * CHASE_SPEED).limit_length(CHASE_SPEED)
				if randf() < 0.02:
					strafe = -strafe
		WINDUP:
			if variant != "rider":
				_move = Vector3.ZERO
			face(to, delta, 8.0)
			_flash.scale = Vector3.ONE * (1.0 + absf(sin(mode_t * 25.0)) * 0.9)
			if mode_t >= (RIDER_WINDUP if variant == "rider" else WINDUP_TIME):
				_swing(to)
		RECOVER:
			if variant != "rider":
				_move = Vector3.ZERO
			if mode_t > 0.45:
				_set_mode(CHASE)
		AIM:
			_move = Vector3.ZERO
			# the sight locks for the last 0.25 s, so skating across the line dodges
			if mode_t < AIM_TIME - 0.25:
				aim_at = p + Vector3.UP * 0.9
			face(aim_at - global_position, delta, 14.0)
			U.aim_beam(_laser, muzzle(), aim_at)
			# fades in over the telegraph, blinks once the sight has locked
			var fade := 1.0 - clampf(mode_t / 0.3, 0.0, 1.0)
			_laser.transparency = fade if mode_t < AIM_TIME - 0.25 or fmod(mode_t, 0.08) < 0.04 else 0.7
			if mode_t >= AIM_TIME:
				shots_left = 3
				_set_mode(SHOOT)
		SHOOT:
			_move = Vector3.ZERO
			if mode_t >= 0.13 or shots_left == 3:
				mode_t = 0.0
				shots_left -= 1
				anim("shoot")
				if crowd:
					var jitter := Vector3(randf_range(-0.25, 0.25), randf_range(-0.15, 0.15), randf_range(-0.25, 0.25))
					crowd.call("enemy_shot", muzzle(), aim_at + jitter, 6.0, 26.0, U.AMBER if kind == "enforcer" else U.MAGENTA)
				if shots_left <= 0:
					cool = randf_range(1.8, 3.0)
					_set_mode(CHASE)
		STAGGER:
			_move = Vector3.ZERO
			if mode_t > 0.5:
				_set_mode(CHASE)

	var want := _move
	if mode != IDLE:
		want += camera_steer()
	var grip := 45.0 if variant == "rider" else 30.0
	velocity.x = move_toward(velocity.x, want.x + knock.x, grip * delta)
	velocity.z = move_toward(velocity.z, want.z + knock.z, grip * delta)
	velocity.y = -1.0 if is_on_floor() else velocity.y - GRAVITY * delta
	knock = knock.move_toward(Vector3.ZERO, 25.0 * delta)
	if velocity.x * velocity.x + velocity.z * velocity.z > 0.01 or not is_on_floor():
		move_and_slide()
	# stagger: the body leans away from the blow and eases back
	var k := 1.0 - exp(-10.0 * delta)
	if mode != IDLE:
		vis.rotation.x = lerpf(vis.rotation.x, _lean.x, k)
		vis.rotation.z = lerpf(vis.rotation.z, _lean.y, k)
	_lean = _lean.lerp(Vector2.ZERO, 1.0 - exp(-5.0 * delta))
	if _board:
		_board.rotation.z = clampf(velocity.length() * 0.012, 0.0, 0.2) * sin(Time.get_ticks_msec() * 0.006 + home.x)
	elif not far:
		pose_move(Vector2(velocity.x, velocity.z).length(), delta)


## Alive before the fight: leaning, mouthing off, tagging, talking to a mate.
func _loiter(delta: float) -> void:
	if far:
		return
	_idle_t -= delta
	if activity == "lean":
		vis.rotation.z = lerpf(vis.rotation.z, 0.14 * strafe, 1.0 - exp(-4.0 * delta))
		vis.rotation.x = lerpf(vis.rotation.x, 0.1, 1.0 - exp(-4.0 * delta))
	elif activity == "talk" and crowd:
		var mate: Node3D = crowd.call("nearest_mate", self)
		if mate:
			face(mate.global_position - global_position, delta, 5.0)
	if _idle_t > 0.0:
		return
	match activity:
		"spray":
			_idle_t = 0.35
			anim("shoot")
			var nozzle := global_position + Vector3.UP * 1.35 - global_transform.basis.z * 0.75
			Fx.pop(nozzle, U.MAGENTA, 0.7)
			if randf() < 0.3:
				U.sfx_at("spray", global_position, -12.0)
		"talk":
			_idle_t = randf_range(1.6, 3.0)
			anim("taunt")
		"taunt":
			_idle_t = randf_range(2.0, 3.5)
			anim("taunt")
		_:
			_idle_t = 4.0
			anim("idle_phone")


func _swing(to: Vector3) -> void:
	anim("punch")
	U.sfx_at("bash", global_position, -4.0, 0.8)
	var fwd := -global_transform.basis.z
	var combat := get_tree().get_first_node_in_group("combat")
	var reach := 3.4 if variant == "rider" else 2.8
	cool = randf_range(1.0, 2.0)
	_set_mode(RECOVER)
	if Vector2(to.x, to.z).length() > reach or fwd.dot(Vector3(to.x, 0, to.z).normalized()) < 0.2:
		return
	if combat and combat.call("try_matador", self):
		return
	if to.length() < reach:
		G.damage_player(14.0 if variant == "brute" else 8.0, global_position)


func muzzle() -> Vector3:
	return global_position + Vector3.UP * 1.35 - global_transform.basis.z * 0.55


## The brute's shield eats anything from the front unless it comes from the air.
func blocks(impulse: Vector3, source: String) -> bool:
	if variant != "brute" or (source != "bash" and source != "coin"):
		return false
	if source == "bash" and U.player_state() == 1:
		return false
	return (-global_transform.basis.z).dot(Vector3(impulse.x, 0, impulse.z).normalized()) < -0.3


func take_hit(damage: float, impulse: Vector3, source: String) -> void:
	if not alive:
		return
	if blocks(impulse, source):
		Fx.pop(global_position + Vector3.UP * 1.2 - global_transform.basis.z * 0.7, U.GOLD)
		U.sfx_at("coin_hit", global_position, 0.0, 0.55)
		knock += Vector3(impulse.x, 0, impulse.z) * 0.12
		if source == "bash":
			G.toast.emit("BLOCKED - hit him from behind or from the air", "info")
		if mode == IDLE:
			alert(true)
		return
	if shield and source == "coin" and (-global_transform.basis.z).dot(impulse.normalized()) < -0.4:
		U.burst(muzzle(), "ricochet")
		U.sfx_at("coin_hit", global_position, -4.0, 1.6)
		damage *= 0.15
	super(damage, impulse, source)
	if alive:
		if mode == IDLE and crowd:
			crowd.call("alert_crew", self)
		_set_mode(STAGGER)


func _on_death(source: String) -> void:
	_flash.visible = false
	_laser.visible = false
	_glyph.visible = false
	if _shield:
		_shield.queue_free()
		_shield = null
	if _board:
		_board.queue_free()
		_board = null
		vis.position.y = 0.0
	if _can:
		_can.visible = false
	if crowd:
		crowd.call("release_token", self)
		crowd.call("alert_crew", self)
	Fx.pop(aim_point(), U.MAGENTA if kind == "thug" else U.AMBER, 1.1)
	Fx.pop(aim_point(), U.GOLD, 0.7)
	U.sfx_at("money", global_position)
	G.add_money(randi_range(15, 35))
	G.add_special(0.08)
