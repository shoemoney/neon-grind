extends "actor.gd"
## Razorback thug or Nova enforcer: guard, alert, chase, telegraphed swing or pistol burst.

enum { IDLE, ALERT, CHASE, WINDUP, RECOVER, AIM, SHOOT, STAGGER }

const CHASE_SPEED := 6.5
const WINDUP_TIME := 0.45
const AIM_TIME := 0.7

var mode := IDLE
var mode_t := 0.0
var home := Vector3.ZERO
var guard := false
var guard_radius := 14.0
var gunner := false
var shield := false
var shots_left := 0
var cool := 0.0
var aim_at := Vector3.ZERO
var strafe := 1.0
var _move := Vector3.ZERO
var _flash: MeshInstance3D
var _laser: MeshInstance3D
var _shield: MeshInstance3D


func _init() -> void:
	super()
	hostile = true
	gunner = randf() < 0.45
	strafe = 1.0 if randf() < 0.5 else -1.0


func _ready() -> void:
	super()
	home = global_position
	var col := U.AMBER if kind == "enforcer" else U.MAGENTA
	_flash = U.mesh_node(U.sphere(0.16), U.glow(Color(1, 0.95, 0.8), 4.0), self, Vector3(0, 2.15, 0))
	_flash.visible = false
	_laser = U.beam(self, col, 0.02)
	if shield:
		_shield = U.mesh_node(U.box(Vector3(0.75, 1.15, 0.05)), U.glow(Color(U.AMBER, 0.3), 1.4, true), self, Vector3(0, 0.95, -0.55))


func _set_mode(m: int) -> void:
	mode = m
	mode_t = 0.0
	_flash.visible = m == WINDUP
	_laser.visible = false
	if (m == CHASE or m == IDLE or m == STAGGER or m == ALERT) and crowd:
		crowd.call("release_token", self)


func think(dt: float) -> void:
	lod()
	cool = maxf(0.0, cool - dt)
	var p := U.player_pos()
	var to := p - global_position
	var d := Vector2(to.x, to.z).length()
	_move = Vector3.ZERO
	match mode:
		IDLE:
			var see := guard_radius if guard else 22.0
			if d < see and absf(to.y) < 6.0:
				_set_mode(ALERT)
				anim("taunt")
			elif global_position.distance_to(home) > 1.5:
				_move = (home - global_position).normalized() * 1.5
		CHASE:
			if d > (guard_radius * 2.5 if guard else 60.0):
				_set_mode(IDLE)
				return
			var dir := Vector3(to.x, 0, to.z).normalized()
			var side := Vector3(-dir.z, 0, dir.x) * strafe
			if gunner:
				if d > 12.0:
					_move = dir * CHASE_SPEED
				elif d < 6.0:
					_move = -dir * 3.0 + side * 2.0
				else:
					_move = side * 1.6
				if cool <= 0.0 and d > 3.0 and d < 22.0 and _token():
					_set_mode(AIM)
					aim_at = p + Vector3.UP * 0.9
			else:
				_move = (dir + side * (0.5 if d > 5.0 else 0.0)).normalized() * (CHASE_SPEED if d > 1.7 else 0.0)
				if cool <= 0.0 and d < 2.4 and absf(to.y) < 1.6 and _token():
					_set_mode(WINDUP)
					U.sfx_at("pickup", global_position, -6.0, 0.6)
			if is_on_wall():
				_move = (_move + side * CHASE_SPEED).limit_length(CHASE_SPEED)
				if randf() < 0.1:
					strafe = -strafe
			if crowd:
				var push: Vector3 = crowd.call("separation", self)
				_move += push


func _token() -> bool:
	return crowd == null or crowd.call("request_token", self)


func step(delta: float) -> void:
	mode_t += delta
	var p := U.player_pos()
	var to := p - global_position
	match mode:
		ALERT:
			face(to, delta)
			if mode_t > 0.4:
				_set_mode(CHASE)
		CHASE, IDLE:
			face(_move if _move.length() > 2.0 else to, delta)
		WINDUP:
			_move = Vector3.ZERO
			face(to, delta, 6.0)
			_flash.scale = Vector3.ONE * (1.0 + absf(sin(mode_t * 25.0)) * 0.9)
			if mode_t >= WINDUP_TIME:
				anim("punch")
				U.sfx_at("bash", global_position, -4.0, 0.8)
				var fwd := -global_transform.basis.z
				if to.length() < 2.8 and fwd.dot(Vector3(to.x, 0, to.z).normalized()) > 0.3:
					G.damage_player(8.0, global_position)
				cool = randf_range(1.0, 2.0)
				_set_mode(RECOVER)
		RECOVER:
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

	velocity.x = move_toward(velocity.x, _move.x + knock.x, 30.0 * delta)
	velocity.z = move_toward(velocity.z, _move.z + knock.z, 30.0 * delta)
	velocity.y = -1.0 if is_on_floor() else velocity.y - GRAVITY * delta
	knock = knock.move_toward(Vector3.ZERO, 25.0 * delta)
	if velocity.x * velocity.x + velocity.z * velocity.z > 0.01 or not is_on_floor():
		move_and_slide()
	if not far:
		pose_move(Vector2(velocity.x, velocity.z).length(), delta)


func muzzle() -> Vector3:
	return global_position + Vector3.UP * 1.35 - global_transform.basis.z * 0.55


func take_hit(damage: float, impulse: Vector3, source: String) -> void:
	if not alive:
		return
	if shield and source == "coin" and (-global_transform.basis.z).dot(impulse.normalized()) < -0.4:
		U.burst(muzzle(), "ricochet")
		U.sfx_at("coin_hit", global_position, -4.0, 1.6)
		damage *= 0.15
	super(damage, impulse, source)
	if alive:
		_set_mode(STAGGER)


func _on_death(_source: String) -> void:
	_flash.visible = false
	_laser.visible = false
	if _shield:
		_shield.queue_free()
		_shield = null
	if crowd:
		crowd.call("release_token", self)
	U.burst(aim_point(), "coin")
	U.sfx_at("money", global_position)
	G.add_money(randi_range(15, 35))
	G.add_special(0.08)
