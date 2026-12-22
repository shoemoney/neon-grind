class_name Skater
extends CharacterBody3D
## Arcade skater. Motion is integrated here (no move_and_slide): the origin is the board's contact
## point, the basis is the board (-Z nose, Y = up_normal). Ground and landings come from raycasts,
## walls from a small sphere carried at chest height.

signal ollied(power: float)
signal landed(impact: float)
signal state_changed(s: int)
signal trick_started(trick_name: String)
signal attacked
signal blasted
signal teleported

enum State {GROUND, AIR, GRIND, MANUAL, WALLRIDE, SKITCH, BAIL}

const ACTIONS: PackedStringArray = ["fwd", "back", "left", "right", "ollie", "flip", "grab", "grind", "boost", "overclock", "manual", "attack", "blast", "interact", "respawn"]

# Ground
const CRUISE := 9.0
const BOOST_CAP := 16.0
const PUMP_CAP := 17.5
const MAX_SPEED := 22.0
const PUSH_PERIOD := 0.55
const PUSH_ACCEL := 11.0
const START_SPEED := 2.2
const BOOST_ACCEL := 10.0
const BOOST_DRAIN := 0.06
const PUMP_ACCEL := 6.0
const COAST_FRICTION := 0.45
const BRAKE_DECEL := 9.0
const TURN_SLOW := 190.0
const TURN_FAST := 95.0
const SIDE_GRIP := 18.0
const GRAVITY_GROUND := 22.0
const CLIMB_ASSIST := 0.5 ## gravity scale while riding up a transition with fwd held
const NORMAL_SMOOTH := 25.0
const TRUCK := 0.35
const STEP_UP := 0.36
const SNAP := 0.36
const CREST_ANGLE := 25.0
# Walls
const HEAD_ON := 0.82
const HEAD_ON_BAIL := 12.5
const AIR_REBOUND := 3.0
const SPIN_COUNTS := 45.0 ## degrees of player spin before a crooked landing can bail
const MAGNET_APEX := 0.9
# Air
const POP_MIN := 4.6
const POP_MAX := 8.2
const CROUCH_TIME := 0.45
const COYOTE := 0.11
const JUMP_BUFFER := 0.13
const GRAVITY_RISE := 17.0
const GRAVITY_FALL := 21.0
const SPIN_RATE := 420.0
const VERT_NORMAL_Y := 0.57
const VERT_BOOST := 2.2
const VERT_MAX := 12.5
const ASSIST_TIME := 0.2
const YAW_CLEAN := 35.0
const YAW_SKETCHY := 60.0
const MISMATCH_BAIL := 65.0
const HARD_DROP := 9.0
# Grind / balance / wall
const GRIND_RADIUS := 1.5
const GRIND_RADIUS_DESCEND := 2.2
const GRIND_BUFFER := 0.25
const GRIND_MIN_SPEED := 8.0
const GRIND_ACCEL := 1.5
const GRIND_MAX_SPEED := 17.0
const GRIND_BLEND := 0.07
const GRIND_BLEND_MAX := 0.16
const IDLE_DECEL := 5.0 ## coast-to-stop while input is disabled
const RAIL_COOLDOWN := 0.25
const BALANCE_FREE := 1.2
const WALLRIDE_TIME := 1.1
const WALLRIDE_REACH := 0.9
const WALLRIDE_GRAVITY := 6.0
# Misc
const BAIL_TIME := 1.1
const BAIL_MIN := 0.45
const INVULN := 0.8
const OVERCLOCK_COST_MIN := 0.35
const OVERCLOCK_DRAIN := 0.2
const OVERCLOCK_SLOW := 0.45
const ATTACK_TIME := 0.35
const BLAST_REPEAT := 0.25
const BOUNDS := 175.0
const BODY_HEIGHT := 0.65

const FLIPS := {
	"": ["Kickflip", "kickflip", 0.40, 300, Vector3(0, 0, -1)],
	"left": ["Heelflip", "heelflip", 0.40, 320, Vector3(0, 0, 1)],
	"back": ["360 Shove-It", "shove", 0.45, 380, Vector3(0, 1, 0)],
	"fwd": ["Tre Flip", "treflip", 0.55, 700, Vector3(0.0, 0.707, -0.707)],
	"right": ["Hardflip", "hardflip", 0.50, 500, Vector3(0.707, 0.0, -0.707)],
}
const GRABS := {"": "Melon", "right": "Indy", "fwd": "Nosegrab", "back": "Tailgrab", "left": "Method"}

var state: State = State.GROUND
var speed := 0.0
var up_normal := Vector3.UP
var heading := Vector3.FORWARD
var air_time := 0.0
var air_height := 0.0
var switch_stance := false
var crouch := 0.0
var lean := 0.0
var balance := 0.0
var flip_t := 0.0
var flip_kind := ""
var flip_axis := Vector3(0, 0, -1)
var spin_deg := 0.0
var grab_kind := ""
var grind_kind := ""
var rail: Rail
var grind_dir := 1.0
var overclock := false
var boosting := false
var bail_t := 0.0
var attacking_t := 0.0
var skitch_target: Node3D
var push_phase := 0.0
var vert := false ## in vert air off a transition
var vert_normal := Vector3.BACK ## outward horizontal normal of that transition
var bail_reason := ""

var virtual_input: Dictionary = {}
var use_virtual_input := false
var tricks: Tricks

var _now: Dictionary = {}
var _prev: Dictionary = {}
var _input_enabled := true
var _rng := RandomNumberGenerator.new()
var _ray: PhysicsRayQueryParameters3D

var _coyote := 0.0
var _jump_buffer := 0.0
var _manual_buffer := 0.0
var _grind_buffer := 0.0
var _flip_buffer := 0.0
var _fwd_tap := 9.0
var _takeoff_y := 0.0
var _peak_y := 0.0
var _no_land := 0.0
var _spin_vel := 0.0
var _spin_held_over := false
var _spun := false
var _vert_point := Vector3.ZERO
var _vert_time := 1.0
var _vert_turn := 1.0
var _vert_prog := 0.0
var _vert_out := false
var _air_trick_index := -1
var _flip_dur := 0.4
var _flip_points := 0
var _flip_name := ""
var _flip_queued := ""
var _has_queued := false
var _grab_name := ""
var _grab_time := 0.0
var _grab_release := 9.0
var _rail_d := 0.0
var _rail_speed := 0.0
var _rail_t := 0.0
var _rail_offset := Vector3.ZERO
var _rail_blend := 0.0
var _rail_blend_time := GRIND_BLEND
var _grind_yaw := 0.0
var _rail_cool := 0.0
var _last_rail: Rail
var _balance_vel := 0.0
var _manual_t := 0.0
var _revert_t := 0.0
var _wall_n := Vector3.ZERO
var _wall_t := 0.0
var _wall_used := false
var _last_wall_n := Vector3.ZERO
var _stuck_t := 0.0
var _invuln := 0.0
var _bail_elapsed := 0.0
var _blast_t := 0.0
var _safe_pos := Vector3.ZERO
var _safe_heading := Vector3.FORWARD
var _safe_t := 0.0
var _was_boost := false
var _predicted := Vector3.UP
var _rolled := false ## air came from rolling off an edge, not from a pop
var _magnet_rail: Rail
var _magnet := false


func _init() -> void:
	collision_layer = 8
	collision_mask = 1 | 2
	safe_margin = 0.02
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.3
	shape.shape = sphere
	shape.position = Vector3(0, BODY_HEIGHT, 0)
	add_child(shape)
	for a in ACTIONS:
		_now[a] = 0.0
		_prev[a] = 0.0
	_rng.seed = 2089


func _ready() -> void:
	tricks = Tricks.new()
	tricks.name = "Tricks"
	add_child(tricks)
	_ray = PhysicsRayQueryParameters3D.create(Vector3.ZERO, Vector3.DOWN, 1 | 2, [get_rid()])
	heading = _flat(-global_basis.z, Vector3.FORWARD)
	_safe_pos = global_position
	_safe_heading = heading
	G.player = self
	_apply_basis()


func _exit_tree() -> void:
	if overclock:
		_end_overclock()


func _physics_process(delta: float) -> void:
	step(delta)


# --- public API ---------------------------------------------------------------

func teleport(pos: Vector3, facing: Vector3) -> void:
	_leave_special_states()
	global_position = pos
	velocity = Vector3.ZERO
	speed = 0.0
	up_normal = Vector3.UP
	heading = _flat(facing, Vector3.FORWARD)
	vert = false
	bail_t = 0.0
	crouch = 0.0
	switch_stance = false
	_jump_buffer = 0.0
	_safe_pos = pos
	_safe_heading = heading
	tricks.lose()
	_set_state(State.GROUND)
	_apply_basis()
	reset_physics_interpolation()
	teleported.emit()


func on_hit(amount: float, from: Vector3 = Vector3.ZERO) -> void:
	if state == State.BAIL or _invuln > 0.0:
		return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized()
	Juice.shake(clampf(amount * 0.02, 0.1, 0.6))
	if amount >= 10.0:
		velocity += away * 4.0
		force_bail("hit")
	else:
		velocity += away * 1.5


func launch(vel: Vector3) -> void:
	if state == State.BAIL:
		return
	_leave_special_states()
	_start_air()
	velocity = vel
	_no_land = 0.12
	_coyote = 0.0


func force_bail(reason: String) -> void:
	if state == State.BAIL:
		return
	bail_reason = reason
	_leave_special_states()
	_clear_air_tricks()
	vert = false
	bail_t = BAIL_TIME
	_bail_elapsed = 0.0
	crouch = 0.0
	balance = 0.0
	boosting = false
	tricks.lose()
	_set_state(State.BAIL)
	Juice.shake(0.55)
	Juice.hitstop(0.07)
	Juice.rumble(0.6, 0.9, 0.3)
	_sfx("bail")
	G.bailed.emit()


## Disabled: no edges fire (nothing pops on release) and the skater coasts to a stop and idles.
func set_input_enabled(b: bool) -> void:
	_input_enabled = b
	if not b:
		for a in ACTIONS:
			_now[a] = 0.0
			_prev[a] = 0.0
		crouch = 0.0
		boosting = false
		_jump_buffer = 0.0
		_grind_buffer = 0.0
		_manual_buffer = 0.0
		_flip_buffer = 0.0


func get_board_transform() -> Transform3D:
	return global_transform


# --- main step ----------------------------------------------------------------

## One simulation tick. Public so tests and capture tools can drive it deterministically.
func step(delta: float) -> void:
	_read_input()
	var dt := delta
	if overclock:
		# The world runs at OVERCLOCK_SLOW; the player claws most of that back.
		dt = delta * clampf(lerpf(1.0, 1.0 / maxf(Engine.time_scale, 0.05), 0.6), 1.0, 1.8)
	_timers(dt, delta)
	if _pressed("respawn"):
		_respawn()
	_actions(dt, delta)
	match state:
		State.GROUND, State.MANUAL:
			_ground(dt)
		State.AIR:
			_air(dt)
		State.GRIND:
			_grind(dt)
		State.WALLRIDE:
			_wallride(dt)
		State.SKITCH:
			_skitch(dt)
		State.BAIL:
			_bail(dt)
	var p := global_position
	if p.y < -12.0 or absf(p.x) > BOUNDS or absf(p.z) > BOUNDS or not p.is_finite() or not velocity.is_finite():
		_respawn()
	speed = velocity.length()
	tricks.double = overclock
	tricks.tick(dt, state != State.GROUND and state != State.BAIL)
	_apply_basis()
	_audio()


func _timers(dt: float, real: float) -> void:
	_coyote = maxf(0.0, _coyote - dt)
	_jump_buffer = maxf(0.0, _jump_buffer - dt)
	_manual_buffer = maxf(0.0, _manual_buffer - dt)
	_grind_buffer = maxf(0.0, _grind_buffer - dt)
	_flip_buffer = maxf(0.0, _flip_buffer - dt)
	_rail_cool = maxf(0.0, _rail_cool - dt)
	_revert_t = maxf(0.0, _revert_t - dt)
	_invuln = maxf(0.0, _invuln - dt)
	_no_land = maxf(0.0, _no_land - dt)
	_blast_t = maxf(0.0, _blast_t - real)
	_fwd_tap = 0.0 if _pressed("fwd") else _fwd_tap + dt
	if _pressed("grind"):
		_grind_buffer = GRIND_BUFFER
	if _pressed("manual"):
		_manual_buffer = 0.2
	if _pressed("flip"):
		_flip_buffer = 0.15


func _actions(dt: float, real: float) -> void:
	if overclock:
		G.add_special(-OVERCLOCK_DRAIN * real / maxf(Engine.time_scale, OVERCLOCK_SLOW))
		if G.special <= 0.0:
			_end_overclock()
	elif _pressed("overclock") and G.special >= OVERCLOCK_COST_MIN and state != State.BAIL:
		overclock = true
		Juice.set_slow(OVERCLOCK_SLOW)
		G.overclock_changed.emit(true)
		_sfx("overclock_on")
	if attacking_t > 0.0:
		attacking_t += dt / ATTACK_TIME
		if attacking_t >= 1.0:
			attacking_t = 0.0
	if state == State.BAIL:
		return
	if _pressed("attack") and attacking_t == 0.0:
		attacking_t = 0.001
		if state != State.GRIND and speed < BOOST_CAP:
			velocity += heading.slide(up_normal).normalized() * 3.0
		attacked.emit()
	if _held("blast") and _blast_t <= 0.0:
		_blast_t = BLAST_REPEAT
		blasted.emit()


# --- ground -------------------------------------------------------------------

func _ground(dt: float) -> void:
	var manual := state == State.MANUAL
	var steer := _strength("right") - _strength("left")
	var fwd := _strength("fwd")
	var back := _strength("back")
	var up := up_normal
	heading = _tangent(heading, up)
	velocity = velocity.slide(up).normalized() * velocity.length() if velocity.slide(up).length_squared() > 0.0001 else velocity.slide(up)

	# Rolling backwards becomes fakie.
	if velocity.dot(heading) < -0.3:
		heading = -heading
		switch_stance = not switch_stance

	var spd := velocity.length()
	var braking := not manual and back > 0.3 and spd > 0.4
	var turn := lerpf(TURN_SLOW, TURN_FAST, clampf((spd - 3.0) / 11.0, 0.0, 1.0))
	if braking:
		turn *= 1.6
	var rot := -steer * deg_to_rad(turn) * dt
	if rot != 0.0:
		heading = heading.rotated(up, rot).normalized()
		velocity = velocity.rotated(up, rot)
	lean = lerpf(lean, steer * clampf(spd / 9.0, 0.3, 1.0), 1.0 - exp(-10.0 * dt))

	# Grip: kill sideways velocity fast (a powerslide drifts a little).
	var along := heading * velocity.dot(heading)
	var side := velocity - along
	velocity = along + side * exp(-(6.0 if braking else SIDE_GRIP) * dt)

	var mult := 1.0 + 0.06 * G.upgrade("speed")
	boosting = not manual and _held("boost") and G.special > 0.0
	if boosting:
		if not _was_boost:
			Juice.kick_fov(8.0)
			_sfx("boost")
		G.add_special(-BOOST_DRAIN * dt)
		if velocity.length() < BOOST_CAP * mult:
			velocity += heading * BOOST_ACCEL * dt
	_was_boost = boosting

	spd = velocity.length()
	if braking:
		velocity = velocity.move_toward(Vector3.ZERO, BRAKE_DECEL * back * dt)
		push_phase = 0.0
	elif not manual and fwd > 0.2 and up.y > 0.7 and spd < CRUISE * mult:
		if spd < 0.5:
			velocity = heading * START_SPEED
		push_phase = fposmod(push_phase + dt / PUSH_PERIOD, 1.0)
		var burst := 1.0 if push_phase < 0.6 else 0.45
		velocity += heading * minf(PUSH_ACCEL * burst * fwd * mult * dt, CRUISE * mult - spd)
	else:
		push_phase = 0.0
		velocity = velocity.move_toward(Vector3.ZERO, (COAST_FRICTION if _input_enabled else IDLE_DECEL) * dt)

	# Gravity along the slope. Climbing with fwd held is assisted so transitions reach the lip.
	var g := Vector3(0, -GRAVITY_GROUND, 0).slide(up)
	if up.y < 0.97 and velocity.y > 0.0 and fwd > 0.2:
		g *= CLIMB_ASSIST
	velocity += g * dt
	var pumping := _held("ollie") and up.y < 0.98 and velocity.y < -0.5
	if pumping:
		velocity += velocity.normalized() * PUMP_ACCEL * dt
	var cap := (PUMP_CAP if pumping or up.y < 0.9 else BOOST_CAP) * mult
	spd = velocity.length()
	if spd > cap:
		velocity *= maxf(cap, spd - 6.0 * dt) / spd
	if spd > MAX_SPEED:
		velocity = velocity.limit_length(MAX_SPEED)

	# Never hang on a wall: point downhill when slow and steep.
	if up.y < 0.7 and velocity.length() < 2.0 and g.length_squared() > 1.0:
		heading = _tangent(heading.lerp(g.normalized(), 1.0 - exp(-8.0 * dt)), up)
		velocity += g.normalized() * 6.0 * dt

	_unstick(dt, fwd > 0.2 or absf(steer) > 0.2, braking)

	if _ollie_ground(dt):
		return
	if _ground_extras(dt):
		return

	_move(velocity * dt)
	if state == State.BAIL:
		return
	_follow_ground(dt)


func _unstick(dt: float, pushing: bool, braking: bool) -> void:
	if pushing and not braking and velocity.length() < 0.3 and not _held("ollie"):
		_stuck_t += dt
		if _stuck_t > 0.7:
			_stuck_t = 0.0
			heading = _tangent(heading.rotated(up_normal, 1.9) + _last_wall_n, up_normal)
			velocity = heading * 3.0
	else:
		_stuck_t = 0.0


## Crouch, pop and buffered pops. Returns true if the skater left the ground.
func _ollie_ground(dt: float) -> bool:
	if _held("ollie"):
		crouch = minf(1.0, crouch + dt / CROUCH_TIME)
		return false
	if _released("ollie") or _jump_buffer > 0.0:
		_pop()
		return true
	crouch = move_toward(crouch, 0.0, dt * 6.0)
	return false


## Manual, revert, grind from the ground, skitch.
func _ground_extras(dt: float) -> bool:
	if _revert_t > 0.0 and (_pressed("manual") or _manual_buffer > 0.0):
		_revert_t = 0.0
		_manual_buffer = 0.0
		tricks.add("Revert", 200)
		trick_started.emit("Revert")
		if _held("manual"):
			_start_manual()
	elif state == State.GROUND and _manual_buffer > 0.0 and velocity.length() > 1.0:
		_manual_buffer = 0.0
		_start_manual()
	elif state == State.MANUAL:
		_manual_t += dt
		if _balance(dt, _strength("fwd") - _strength("back"), _manual_t):
			force_bail("manual")
			return true
		tricks.accrue(220.0 * dt)
		if (not _held("manual") and _manual_t > 0.3) or velocity.length() < 0.8:
			_set_state(State.GROUND)
			balance = 0.0
	if state == State.GROUND and tricks.active() == false and G.special > 0.0 and not overclock:
		G.add_special(-0.008 * dt)
	if (_pressed("grind") or _grind_buffer > 0.0) and _try_grind(true):
		return true
	if _held("interact") and state == State.GROUND and _try_skitch():
		return true
	return false


func _start_manual() -> void:
	_manual_t = 0.0
	balance = _rng.randf_range(-0.08, 0.08)
	_balance_vel = 0.0
	_set_state(State.MANUAL)
	tricks.add("Manual", 120)
	trick_started.emit("Manual")


## Unstable inverted pendulum. Returns true when it tips over.
func _balance(dt: float, input: float, t: float) -> bool:
	var hard := 0.12 + maxf(0.0, t - BALANCE_FREE) * 0.3
	hard = minf(hard, 2.2) / (1.0 + 0.25 * G.upgrade("balance"))
	if overclock:
		hard *= 0.4
	_balance_vel += (balance * 2.6 * hard + _rng.randf_range(-3.0, 3.0) * hard + input * 5.0) * dt
	_balance_vel *= exp(-2.5 * dt)
	balance += _balance_vel * dt
	return absf(balance) > 1.0


func _follow_ground(dt: float) -> void:
	var up := up_normal
	var pos := global_position
	var centre := _ground_ray(pos, up)
	var front := _ground_ray(pos + heading * TRUCK, up)
	var back := _ground_ray(pos - heading * TRUCK, up)
	if centre.is_empty() and (front.is_empty() or back.is_empty()):
		_leave_ground()
		return
	var sum := Vector3.ZERO
	var offset := 0.0
	var count := 0
	for hit: Dictionary in [centre, front, back]:
		if hit.is_empty():
			continue
		var n: Vector3 = hit.normal
		var hp: Vector3 = hit.position
		sum += n
		offset += (hp - pos).dot(up)
		count += 1
	var target := sum.normalized()
	if not centre.is_empty():
		var cp: Vector3 = centre.position
		offset = (cp - pos).dot(up)
	else:
		offset /= count
	# Convex crest taken fast: let go instead of wrapping over it.
	var spd := velocity.length()
	if spd > 6.0 and up.angle_to(target) > deg_to_rad(CREST_ANGLE) and (target - up).dot(velocity) > 0.0:
		_leave_ground()
		return
	var next := _blend_up(up, target, 1.0 - exp(-NORMAL_SMOOTH * dt))
	_rotate_frame(up, next)
	global_position = pos + up * offset
	_safe_t += dt
	if next.y > 0.95 and _safe_t > 0.25 and not centre.is_empty() and not front.is_empty() and not back.is_empty():
		_safe_t = 0.0
		_safe_pos = global_position
		_safe_heading = _flat(heading, _safe_heading)


func _ground_ray(at: Vector3, up: Vector3) -> Dictionary:
	var hit := _cast(at + up * 0.6, at - up * SNAP)
	if hit.is_empty():
		return hit
	var n: Vector3 = hit.normal
	var p: Vector3 = hit.position
	if n.dot(up) < 0.5 or (p - at).dot(up) > STEP_UP:
		return {}
	return hit


func _leave_ground() -> void:
	var up := up_normal
	var manual_was := state == State.MANUAL
	_start_air()
	_coyote = COYOTE
	_no_land = 0.05
	if manual_was:
		balance = 0.0
	_rolled = true
	if up.y < VERT_NORMAL_Y and velocity.y > 1.0:
		_start_vert(up, 0.0)
	else:
		_launch_assist()


func _pop() -> void:
	var up := up_normal
	var power := lerpf(POP_MIN, POP_MAX, crouch) + 0.35 * G.upgrade("pop")
	var steep := up.y < VERT_NORMAL_Y
	_start_air()
	_jump_buffer = 0.0
	_coyote = 0.0
	_no_land = 0.08
	if steep and velocity.y > 0.5:
		_start_vert(up, (power - POP_MIN) * 0.5 + 0.8)
	else:
		velocity += (up + Vector3.UP).normalized() * power
		_launch_assist()
	crouch = 0.0
	ollied.emit(power)
	_sfx("ollie")


## Kickers and gap ramps declare a Marker3D in group "launchers". Taking one roughly straight
## replaces the arc with one that reaches its rail or landing, so the big lines feel heroic.
func _launch_assist() -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() < 2.0:
		return
	var pos := global_position
	for node in get_tree().get_nodes_in_group("launchers"):
		var mk := node as Node3D
		if mk == null:
			continue
		var d := pos - mk.global_position
		if absf(d.y) > 1.2 or d.length_squared() > 36.0:
			continue
		var fwd: Vector3 = mk.get_meta("forward")
		var f := d.dot(fwd)
		var half: float = mk.get_meta("half")
		if f < -1.8 or f > 1.2 or absf(d.dot(fwd.cross(Vector3.UP))) > half + 0.4 or flat.normalized().dot(fwd) < 0.82:
			continue
		var rail_target: Rail = mk.get_meta("rail") if mk.has_meta("rail") else null
		var target: Vector3 = mk.get_meta("target") if rail_target == null else rail_target.closest(mk.global_position).point
		var apex := maxf(pos.y, target.y) + (MAGNET_APEX if rail_target else float(mk.get_meta("apex")))
		var vy := sqrt(2.0 * GRAVITY_RISE * (apex - pos.y))
		var t := vy / GRAVITY_RISE + sqrt(2.0 * (apex - target.y) / GRAVITY_FALL)
		var reach := target - pos
		reach.y = 0.0
		var out := reach / t
		if rail_target:
			var tan := _flat(rail_target.tangent(rail_target.closest(target).dist), fwd)
			if tan.dot(flat) < 0.0:
				tan = -tan
			out = reach.slide(tan) / t + tan * maxf(flat.dot(tan), GRIND_MIN_SPEED)
		velocity = out + Vector3.UP * vy
		heading = _flat(out, heading)
		_rotate_frame(up_normal, Vector3.UP)
		_magnet = true
		_magnet_rail = rail_target
		_rolled = false
		return


func _start_vert(n: Vector3, extra: float) -> void:
	var nh := _flat(n, Vector3.BACK)
	var along := Vector3.UP.cross(nh).normalized()
	var lat := velocity.dot(along)
	var climb := sqrt(maxf(0.0, velocity.length_squared() - lat * lat))
	var vy := minf(VERT_MAX, climb + VERT_BOOST + extra)
	vert_normal = nh
	_vert_point = global_position
	# A deliberate fwd tap at the lip airs out onto the deck.
	var over := global_position - nh * 1.2 + Vector3.UP * 1.0
	_vert_out = _held("fwd") and _fwd_tap < 0.3 and not _cast(over, over + Vector3.DOWN * 2.0).is_empty()
	if _vert_out:
		velocity = along * lat - nh * 3.5 + Vector3.UP * vy
		_rotate_frame(up_normal, Vector3.UP)
		return
	velocity = along * lat + Vector3.UP * vy
	vert = true
	_rotate_frame(up_normal, nh)
	heading = _tangent(velocity, nh)
	_vert_time = maxf(0.3, vy / GRAVITY_RISE + vy / GRAVITY_FALL)
	_vert_prog = 0.0
	_vert_turn = 1.0
	if absf(lat) > 0.3 and heading.rotated(nh, 0.1).dot(along * lat) < heading.dot(along * lat):
		_vert_turn = -1.0


func _try_skitch() -> bool:
	var pos := global_position
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Node3D
		if car == null or not "forward" in car:
			continue
		var bumper := car.get("bumper") as Node3D
		var at := bumper.global_position if bumper else car.global_position
		var fwd: Vector3 = car.get("forward")
		var d := pos - at
		d.y = 0.0
		if d.length() > 2.0 or d.dot(fwd) > 0.6:
			continue
		skitch_target = car
		_set_state(State.SKITCH)
		tricks.add("Skitch", 200)
		trick_started.emit("Skitch")
		return true
	return false


func _skitch(dt: float) -> void:
	if not is_instance_valid(skitch_target):
		skitch_target = null
		_set_state(State.GROUND)
		return
	var fwd: Vector3 = skitch_target.get("forward")
	var car_speed: float = skitch_target.get("speed")
	var bumper := skitch_target.get("bumper") as Node3D
	var at := bumper.global_position if bumper else skitch_target.global_position
	if not _held("interact") or _released("ollie") or at.distance_to(global_position) > 6.0:
		velocity = fwd * (car_speed + 4.0)
		heading = _tangent(fwd, up_normal)
		skitch_target = null
		Juice.kick_fov(10.0)
		if _released("ollie"):
			crouch = maxf(crouch, 0.3)
			_pop()
		else:
			_set_state(State.GROUND)
		return
	if _held("ollie"):
		crouch = minf(1.0, crouch + dt / CROUCH_TIME)
	var target := at - fwd * 0.9
	target.y = global_position.y
	velocity = fwd * car_speed + (target - global_position) * 4.0
	heading = _tangent(fwd, up_normal)
	lean = lerpf(lean, (_strength("right") - _strength("left")) * 0.5, 1.0 - exp(-8.0 * dt))
	tricks.accrue(300.0 * dt)
	_move(velocity * dt)
	if state == State.SKITCH:
		var hit := _ground_ray(global_position, Vector3.UP)
		if hit.is_empty():
			launch(velocity)
		else:
			var p: Vector3 = hit.position
			global_position.y = p.y


# --- walls --------------------------------------------------------------------

## Move the chest sphere, resolving walls for whatever state we are in.
func _move(motion: Vector3) -> void:
	for i in 3:
		var col := move_and_collide(motion)
		if col == null:
			return
		var n := col.get_normal()
		motion = col.get_remainder().slide(n)
		var floorish := n.y > 0.7 or n.dot(up_normal) > 0.5
		var into := -velocity.dot(n)
		if floorish or into <= 0.0:
			if not floorish:
				continue
			if state != State.GROUND and state != State.MANUAL and into > 0.0:
				velocity = velocity.slide(n)
			continue
		_last_wall_n = _flat(n, n)
		var spd := velocity.length()
		var sine := into / maxf(spd, 0.001)
		if state == State.GROUND or state == State.MANUAL or state == State.SKITCH:
			if sine > HEAD_ON:
				if into > HEAD_ON_BAIL:
					velocity = velocity.bounce(n) * 0.25
					force_bail("wall")
					return
				velocity = velocity.bounce(n).slide(up_normal).normalized() * maxf(1.2, spd * 0.35)
				heading = _tangent(velocity, up_normal)
				switch_stance = not switch_stance
				motion = Vector3.ZERO
			else:
				var t := velocity.slide(n).slide(up_normal).normalized()
				velocity = t * spd * lerpf(1.0, 0.72, sine)
				heading = _tangent(t, up_normal)
			if spd > 3.0:
				Juice.shake(sine * 0.25)
				_sfx("bash")
		else:
			velocity = velocity.slide(n)
			# Kick off a wall met square in the air instead of hanging on it.
			if state == State.AIR and into > 4.0 and not vert:
				velocity += n * AIR_REBOUND
				_magnet = false


# --- air ----------------------------------------------------------------------

func _start_air() -> void:
	air_time = 0.0
	air_height = 0.0
	_takeoff_y = global_position.y
	_peak_y = _takeoff_y
	spin_deg = 0.0
	_spin_vel = 0.0
	_spun = false
	_spin_held_over = _held("left") or _held("right")
	_air_trick_index = -1
	_wall_used = false
	_magnet = false
	_magnet_rail = null
	_rolled = false
	_grab_release = 9.0
	push_phase = 0.0
	boosting = false
	vert = false
	_set_state(State.AIR)


func _air(dt: float) -> void:
	air_time += dt
	var steer := _strength("right") - _strength("left")
	lean = lerpf(lean, steer * 0.6, 1.0 - exp(-8.0 * dt))
	crouch = minf(1.0, crouch + dt * 3.0) if _held("ollie") else move_toward(crouch, 0.0, dt * 4.0)

	if _released("ollie") or _pressed("ollie"):
		_jump_buffer = JUMP_BUFFER
	if _coyote > 0.0 and _released("ollie"):
		_coyote = 0.0
		_jump_buffer = 0.0
		var power := lerpf(POP_MIN, POP_MAX, crouch) + 0.35 * G.upgrade("pop")
		velocity.y = maxf(velocity.y, 0.0) + power
		ollied.emit(power)
		_sfx("ollie")

	# Spin. Input held over from the carve ramps up gently, fresh presses are instant.
	if steer == 0.0:
		_spin_held_over = false
	var ramp := 1400.0 if _spin_held_over else 5200.0
	var want := steer * SPIN_RATE * (0.3 if _rolled and air_time < 0.35 else 1.0)
	_spin_vel = move_toward(_spin_vel, want, (ramp if steer != 0.0 else 6000.0) * dt)
	if _spin_vel != 0.0:
		var d := _spin_vel * dt
		spin_deg += d
		heading = heading.rotated(up_normal, -deg_to_rad(d)).normalized()
	if absf(spin_deg) > 45.0:
		_spun = true

	# Nudge.
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if not vert and not _magnet and flat.length_squared() > 0.25:
		velocity += flat.normalized() * (_strength("fwd") - _strength("back")) * 1.8 * dt

	_flips(dt)
	_grabs(dt)

	if (_held("grind") or _grind_buffer > 0.0) and _try_grind(false):
		return
	if _magnet_rail and velocity.y < 0.0 and _magnet_catch():
		return
	if _held("grind") and _try_wallride():
		return

	var impact_in := _time_to_impact()
	if vert:
		_vert_air(dt)
	else:
		var next := _blend_up(up_normal, Vector3.UP, 1.0 - exp(-4.0 * dt))
		if impact_in.x < ASSIST_TIME:
			next = _blend_up(up_normal, _predicted, 1.0 - exp(-16.0 * dt))
		_rotate_frame(up_normal, next)
	if impact_in.x < ASSIST_TIME and absf(steer) < 0.3:
		_assist_yaw(dt)

	var g := GRAVITY_RISE if velocity.y > 0.0 else GRAVITY_FALL
	velocity.y -= g * dt * 0.5
	var from := global_position
	var motion := velocity * dt
	if _land_check(from, motion):
		return
	_move(motion)
	velocity.y -= g * dt * 0.5
	_peak_y = maxf(_peak_y, global_position.y)
	air_height = maxf(air_height, global_position.y - _takeoff_y)


func _vert_air(dt: float) -> void:
	# Pull gently back to just inside the lip so the landing meets the transition.
	var off := (global_position - _vert_point).dot(vert_normal)
	var vn := velocity.dot(vert_normal)
	velocity += vert_normal * (clampf((0.08 - off) * 6.0, -3.0, 3.0) - vn)
	if not _spun and absf(_strength("right") - _strength("left")) < 0.3:
		var p := smoothstep(0.12, 0.82, air_time / _vert_time)
		if p > _vert_prog:
			heading = heading.rotated(vert_normal, _vert_turn * PI * (p - _vert_prog)).normalized()
			_vert_prog = p


## x = seconds until the board meets a surface (9 if not within ASSIST_TIME), sets _predicted.
func _time_to_impact() -> Vector2:
	if velocity.y > 0.0:
		return Vector2(9, 0)
	var from := global_position + Vector3.UP * 0.05
	var to := global_position + velocity * ASSIST_TIME + Vector3.DOWN * (0.5 * GRAVITY_FALL * ASSIST_TIME * ASSIST_TIME)
	var hit := _cast(from, to)
	if hit.is_empty() and vert:
		hit = _cast(global_position + vert_normal * 0.6, global_position - vert_normal * 0.4 + Vector3.DOWN * 0.8)
	if hit.is_empty():
		return Vector2(9, 0)
	_predicted = hit.normal
	var p: Vector3 = hit.position
	return Vector2(ASSIST_TIME * clampf(from.distance_to(p) / maxf(0.01, from.distance_to(to)), 0.0, 0.99), 0)


func _assist_yaw(dt: float) -> void:
	var up := up_normal
	var travel := velocity.slide(_predicted).slide(up)
	if travel.length_squared() < 1.0:
		return
	travel = travel.normalized()
	if heading.dot(travel) < 0.0:
		travel = -travel
	var err := heading.signed_angle_to(travel, up)
	if absf(err) < deg_to_rad(65.0):
		var turn := err * (1.0 - exp(-12.0 * dt))
		heading = heading.rotated(up, turn).normalized()


func _land_check(from: Vector3, motion: Vector3) -> bool:
	if _no_land > 0.0:
		return false
	var to := from + motion
	var hit := _cast(from + Vector3.UP * 0.45, to + Vector3.DOWN * 0.03)
	if (hit.is_empty() or (hit.normal as Vector3).y < -0.1) and vert and velocity.y < 0.0:
		hit = _cast(to + vert_normal * 0.6, to - vert_normal * 0.04)
	if hit.is_empty():
		return false
	var n: Vector3 = hit.normal
	if velocity.dot(n) > 0.3:
		return false
	# Steep faces are only rideable from a transition.
	if n.y < 0.25 and not vert and up_normal.dot(n) < 0.7:
		return false
	global_position = hit.position
	_land(n)
	return true


func _land(n: Vector3) -> void:
	var impact := maxf(0.0, -velocity.dot(n))
	var was_vert := vert
	var drop := _peak_y - global_position.y
	var mismatch := rad_to_deg(up_normal.angle_to(n))
	var travel := velocity.slide(n)
	var head := heading.slide(n)
	var fold := 0.0
	var reversed := false
	if travel.length() > 1.0 and head.length_squared() > 0.001:
		var err := rad_to_deg(head.angle_to(travel))
		reversed = err > 90.0
		fold = 180.0 - err if reversed else err
	# Never spun: the board follows the line of travel (drop-ins, deflections, vert).
	if absf(spin_deg) < SPIN_COUNTS:
		fold = 0.0
	# A flip pressed just before touchdown simply never happened.
	if flip_kind != "" and flip_t < 0.2:
		flip_kind = ""
		flip_t = 0.0
		_has_queued = false
	var sketchy := false
	var stomped := false
	var reason := ""
	if mismatch > MISMATCH_BAIL:
		reason = "tilt"
	elif fold >= YAW_SKETCHY:
		reason = "yaw"
	elif flip_kind != "" and flip_t < 0.75:
		reason = "flip"
	elif drop > HARD_DROP and n.y > 0.9:
		if _held("ollie"):
			stomped = true
		else:
			reason = "drop"
	if reason != "":
		_rotate_frame(up_normal, n)
		velocity = travel * 0.7
		force_bail(reason)
		return
	sketchy = fold >= YAW_CLEAN
	if flip_kind != "":
		sketchy = true
		_finish_flip()
	if grab_kind != "":
		sketchy = true
		_finish_grab()
	elif _grab_release < 0.12:
		sketchy = true
	_has_queued = false

	var turns := roundi(absf(spin_deg) / 180.0) if absf(spin_deg) >= 140.0 else 0
	if turns > 0:
		tricks.spin(turns * 180, _air_trick_index)
	if stomped:
		tricks.add("Stomped It", 500)
		trick_started.emit("Stomped It")
	if sketchy and tricks.values.size() > 0 and _air_trick_index >= 0:
		for i in range(_air_trick_index, tricks.values.size()):
			tricks.values[i] *= 0.5

	_rotate_frame(up_normal, n)
	if reversed:
		switch_stance = not switch_stance
	var spd := travel.length()
	velocity = travel * (0.86 if sketchy else 1.0)
	if spd > 1.0:
		heading = _tangent(travel, n)
	else:
		heading = _tangent(heading, n)
	vert = false
	_revert_t = 0.3 if was_vert else 0.0
	_set_state(State.GROUND)
	G.air_ended.emit(air_time, air_height)
	spin_deg = 0.0
	_spin_vel = 0.0

	var force := impact / 12.0
	if impact > 3.0:
		Juice.shake(clampf(force * 0.3, 0.05, 0.45))
		Juice.rumble(clampf(force * 0.4, 0.0, 1.0), clampf(force * 0.5, 0.0, 1.0), 0.12)
	if impact > 9.0 or stomped:
		Juice.hitstop(0.045)
	_sfx("land_hard" if impact > 9.0 else "land")
	landed.emit(impact)

	if _held("manual") or _manual_buffer > 0.0:
		if _revert_t <= 0.0:
			_manual_buffer = 0.0
			_start_manual()


func _flips(dt: float) -> void:
	if _pressed("flip") or (_flip_buffer > 0.0 and air_time < 0.1):
		_flip_buffer = 0.0
		if G.special >= 0.9 and _held("grab") and flip_kind == "":
			_start_flip("Diamond Drop", "diamond_drop", 0.7, 4000, Vector3.UP)
			G.add_special(-0.5)
		else:
			var key := _direction()
			if flip_kind == "":
				_start_flip_key(key)
			else:
				_flip_queued = key
				_has_queued = true
	if flip_kind != "":
		flip_t += dt / _flip_dur
		if flip_t >= 1.0:
			_finish_flip()
			_sfx("catch")
			if _has_queued:
				_has_queued = false
				_start_flip_key(_flip_queued)


func _start_flip_key(key: String) -> void:
	var f: Array = FLIPS[key]
	_start_flip(f[0], f[1], f[2], f[3], f[4])


func _start_flip(title: String, kind: String, duration: float, points: int, axis: Vector3) -> void:
	if grab_kind != "":
		_finish_grab()
	_flip_name = title
	flip_kind = kind
	_flip_dur = duration
	_flip_points = points
	flip_axis = axis
	flip_t = 0.0
	_sfx("flip")
	trick_started.emit(title)


func _finish_flip() -> void:
	_air_add(_flip_name, _flip_points, flip_kind != "diamond_drop")
	flip_kind = ""
	flip_t = 0.0


func _grabs(dt: float) -> void:
	_grab_release += dt
	if _held("grab") and flip_kind == "":
		if grab_kind == "":
			_grab_name = GRABS[_direction()]
			grab_kind = _grab_name.to_lower()
			_grab_time = 0.0
			trick_started.emit(_grab_name)
		_grab_time += dt
	elif grab_kind != "":
		_finish_grab()
		_grab_release = 0.0


func _finish_grab() -> void:
	_air_add(_grab_name, 200 + int(_grab_time * 600.0))
	grab_kind = ""


func _air_add(title: String, points: int, fill: bool = true) -> void:
	if _air_trick_index < 0:
		_air_trick_index = tricks.names.size()
	tricks.add(title, points, fill)


func _clear_air_tricks() -> void:
	flip_kind = ""
	flip_t = 0.0
	grab_kind = ""
	_has_queued = false
	spin_deg = 0.0
	_spin_vel = 0.0


# --- grind --------------------------------------------------------------------

## A launcher's rail is caught without a button: the arc was built to meet it.
func _magnet_catch() -> bool:
	var c := _magnet_rail.closest(global_position)
	var p: Vector3 = c.point
	if float(c.gap) > 1.1 or global_position.y - p.y > 0.5:
		return false
	_enter_grind(_magnet_rail, c.dist)
	return true


func _try_grind(from_ground: bool) -> bool:
	var city: Node = G.city
	if city == null or not city.has_method("find_rail"):
		return false
	var pos := global_position
	var radius := 1.0 if from_ground else GRIND_RADIUS
	if not from_ground and velocity.y < 0.0:
		radius = GRIND_RADIUS_DESCEND
	var found: Dictionary = city.call("find_rail", pos, velocity, radius)
	if found.is_empty():
		return false
	var r: Rail = found.rail
	var p: Vector3 = found.point
	if (r == _last_rail and _rail_cool > 0.0) or p.y - pos.y > (0.9 if from_ground else 1.2):
		return false
	if from_ground and p.y - pos.y < -0.3:
		return false
	# Do not snatch a rail far below a rider who is still rising.
	if not from_ground and velocity.y > 1.0 and pos.y - p.y > 0.8:
		return false
	_enter_grind(r, found.dist)
	return true


func _enter_grind(r: Rail, d: float) -> void:
	var tan := r.tangent(d)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var lead := flat if flat.length_squared() > 0.25 else heading
	grind_dir = 1.0 if lead.dot(tan) >= 0.0 else -1.0
	var along := tan * grind_dir
	var approach := rad_to_deg(lead.angle_to(_flat(along, along))) if flat.length_squared() > 0.25 else 0.0

	# Land whatever was mid-air before locking on.
	if flip_kind != "":
		if flip_t < 0.6:
			_clear_air_tricks()
		else:
			_finish_flip()
	var payday := _held("grab") and G.special >= 0.9
	if grab_kind != "":
		_finish_grab()
	var turns := roundi(absf(spin_deg) / 180.0) if absf(spin_deg) >= 140.0 else 0
	if state == State.AIR and turns > 0:
		tricks.spin(turns * 180, _air_trick_index)
	spin_deg = 0.0
	_spin_vel = 0.0

	var title := "50-50"
	var yaw := 0.0
	if payday:
		title = "Payday Slide"
		yaw = PI * 0.5
		G.add_special(-0.5)
	elif approach > 50.0:
		title = "Boardslide"
		yaw = PI * 0.5
	elif _held("fwd") and not _held("boost") and _fwd_tap < 0.4:
		title = "Nosegrind"
	elif _held("back"):
		title = "5-0"
	elif _held("left"):
		title = "Smith"
		yaw = 0.35
	elif _held("right"):
		title = "Feeble"
		yaw = -0.35
	grind_kind = "payday" if payday else title.to_lower()

	rail = r
	_rail_d = d
	_rail_speed = minf(GRIND_MAX_SPEED, maxf(maxf(flat.length(), velocity.dot(along)), GRIND_MIN_SPEED))
	_rail_t = 0.0
	_rail_offset = global_position - r.sample(d)
	# 70 ms for a normal snap; a long reach blends a little longer so it never pops.
	_rail_blend_time = clampf(_rail_offset.length() * 0.09, GRIND_BLEND, GRIND_BLEND_MAX)
	_rail_blend = _rail_blend_time
	_grind_yaw = yaw
	_grind_buffer = 0.0
	vert = false
	crouch = 0.0
	balance = _rng.randf_range(-0.06, 0.06)
	_balance_vel = 0.0
	velocity = along * _rail_speed
	_set_state(State.GRIND)
	_orient_grind()
	tricks.add(title, 3000 if payday else 220, not payday)
	trick_started.emit(title)
	G.grind_started.emit(r.kind)
	_sfx("grind_start")
	Juice.shake(0.12)



func _orient_grind() -> void:
	var along := rail.tangent(_rail_d) * grind_dir
	var side := along.cross(Vector3.UP)
	var next := side.cross(along).normalized() if side.length_squared() > 0.001 else Vector3.UP
	up_normal = next
	heading = along.rotated(next, _grind_yaw).normalized()


func _grind(dt: float) -> void:
	_rail_t += dt
	var tan := rail.tangent(_rail_d) * grind_dir
	_rail_speed = clampf(_rail_speed + (GRIND_ACCEL - GRAVITY_GROUND * tan.y) * dt, 5.0, GRIND_MAX_SPEED)
	var next_d := _rail_d + _rail_speed * grind_dir * dt
	var off_end := not rail.closed and (next_d <= 0.0 or next_d >= rail.length)
	_rail_d = clampf(next_d, 0.0, rail.length) if not rail.closed else rail.wrap_dist(next_d)
	_orient_grind()
	_rail_blend = maxf(0.0, _rail_blend - dt)
	var k := _rail_blend / _rail_blend_time
	global_position = rail.sample(_rail_d) + _rail_offset * smoothstep(0.0, 1.0, k)
	velocity = tan * _rail_speed
	tricks.accrue((700.0 if grind_kind == "payday" else 350.0) * dt)
	var steer := _strength("right") - _strength("left")
	var tipped := _balance(dt, steer, _rail_t)
	lean = balance

	if _held("ollie"):
		crouch = minf(1.0, crouch + dt / CROUCH_TIME)
	if _released("ollie") or _jump_buffer > 0.0 and not _held("ollie"):
		var power := lerpf(POP_MIN, POP_MAX, crouch) * 0.92 + 0.35 * G.upgrade("pop")
		var side := tan.cross(Vector3.UP).normalized() * steer * 3.0
		_exit_grind(velocity + side + Vector3.UP * power)
		ollied.emit(power)
		_sfx("ollie")
	elif off_end:
		_exit_grind(velocity + Vector3.UP * 2.4)
	elif tipped:
		velocity = tan * _rail_speed * 0.6 + tan.cross(Vector3.UP) * signf(balance) * 2.0
		force_bail("balance")


func _exit_grind(vel: Vector3) -> void:
	_leave_special_states()
	_jump_buffer = 0.0
	_start_air()
	velocity = vel
	_rotate_frame(up_normal, Vector3.UP)
	heading = _flat(velocity, heading)
	_no_land = 0.08
	crouch = 0.0
	_sfx("grind_end")


## Drop rail / car references when leaving a state for any reason.
func _leave_special_states() -> void:
	if rail:
		_last_rail = rail
		_rail_cool = RAIL_COOLDOWN
	rail = null
	grind_kind = ""
	skitch_target = null
	balance = 0.0


# --- wallride -----------------------------------------------------------------

func _try_wallride() -> bool:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if _wall_used or flat.length() < 5.0 or air_time < 0.08 or vert:
		return false
	var dir := flat.normalized()
	var side := dir.cross(Vector3.UP)
	var at := global_position + Vector3.UP * 0.5
	for s: float in [1.0, -1.0]:
		var hit := _cast(at, at + side * s * WALLRIDE_REACH)
		if hit.is_empty():
			continue
		var n: Vector3 = hit.normal
		if absf(n.y) > 0.3 or absf(dir.dot(n)) > sin(deg_to_rad(50.0)):
			continue
		_wall_n = _flat(n, n)
		_wall_t = 0.0
		_wall_used = true
		var along := flat.slide(_wall_n).normalized() * flat.length()
		velocity = along + Vector3.UP * clampf(velocity.y, 1.5, 4.0)
		var p: Vector3 = hit.position
		global_position += _wall_n * (0.05 - (global_position - p).dot(_wall_n))
		_clear_air_tricks()
		_set_state(State.WALLRIDE)
		tricks.add("Wallride", 400)
		trick_started.emit("Wallride")
		_sfx("wallride")
		return true
	return false


func _wallride(dt: float) -> void:
	_wall_t += dt
	velocity.y -= WALLRIDE_GRAVITY * dt
	var next := _blend_up(up_normal, _wall_n, 1.0 - exp(-14.0 * dt))
	up_normal = next
	heading = _tangent(velocity, next)
	tricks.accrue(400.0 * dt)
	if _released("ollie") or _pressed("ollie"):
		var v := velocity.slide(_wall_n)
		v.y = 6.2
		_end_wallride(v + _wall_n * 4.0)
		_wall_used = false
		tricks.add("Wallie", 300)
		trick_started.emit("Wallie")
		_sfx("ollie")
		return
	var at := global_position + _wall_n * 0.3 + Vector3.UP * 0.3
	if _wall_t > WALLRIDE_TIME or not _held("grind") or _cast(at, at - _wall_n * 0.7).is_empty():
		_end_wallride(velocity + _wall_n * 2.0)
		return
	var motion := velocity * dt
	var floor_hit := _cast(global_position + _wall_n * 0.1 + Vector3.UP * 0.45, global_position + _wall_n * 0.1 + motion)
	if not floor_hit.is_empty() and (floor_hit.normal as Vector3).y > 0.6:
		var v := velocity
		_end_wallride(v + _wall_n * 1.0)
		_no_land = 0.0
		return
	_move(motion)


func _end_wallride(vel: Vector3) -> void:
	var height := air_height
	var used := _wall_used
	_start_air()
	air_height = height
	_wall_used = used
	_rotate_frame(up_normal, Vector3.UP)
	velocity = vel
	heading = _flat(vel, heading)
	_no_land = 0.05


# --- bail and respawn ---------------------------------------------------------

func _bail(dt: float) -> void:
	_bail_elapsed += dt
	bail_t -= dt
	if _pressed("ollie"):
		bail_t = maxf(bail_t - 0.15, BAIL_MIN - _bail_elapsed)
	velocity.y -= GRAVITY_FALL * dt
	_move(velocity * dt)
	var pos := global_position
	var hit := _cast(pos + Vector3.UP * 0.6, pos + Vector3.DOWN * 0.08)
	var grounded := false
	if not hit.is_empty() and (hit.normal as Vector3).y > 0.15:
		grounded = true
		var n: Vector3 = hit.normal
		global_position = hit.position
		velocity = velocity.slide(n)
		velocity = velocity.move_toward(Vector3.ZERO, 7.0 * dt)
		_rotate_frame(up_normal, _blend_up(up_normal, n, 1.0 - exp(-12.0 * dt)))
	if bail_t <= 0.0:
		bail_t = 0.0
		_invuln = INVULN
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		heading = _flat(flat if flat.length() > 1.0 else heading, _safe_heading)
		up_normal = Vector3.UP
		velocity = heading * maxf(flat.length(), 2.0)
		crouch = 0.0
		if grounded:
			_set_state(State.GROUND)
		else:
			_start_air()


func _respawn() -> void:
	_leave_special_states()
	_clear_air_tricks()
	tricks.lose()
	global_position = _safe_pos
	velocity = Vector3.ZERO
	up_normal = Vector3.UP
	heading = _safe_heading
	vert = false
	bail_t = 0.0
	crouch = 0.0
	_jump_buffer = 0.0
	_invuln = INVULN
	_set_state(State.GROUND)
	_apply_basis()
	reset_physics_interpolation()
	teleported.emit()


# --- helpers ------------------------------------------------------------------

func _set_state(s: State) -> void:
	if state == s:
		return
	if state == State.AIR and s != State.AIR:
		_coyote = 0.0
	state = s
	_stuck_t = 0.0
	state_changed.emit(s)


func _end_overclock() -> void:
	overclock = false
	Juice.set_slow(1.0)
	G.overclock_changed.emit(false)
	_sfx("overclock_off")


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	_ray.from = from
	_ray.to = to
	return get_world_3d().direct_space_state.intersect_ray(_ray)


func _rotate_frame(old_up: Vector3, new_up: Vector3) -> void:
	if old_up.dot(new_up) < 0.9999999:
		# Shortest arc: stays well conditioned for the tiny rotations of a smooth surface.
		var q := Quaternion(old_up.normalized(), new_up.normalized()).normalized()
		heading = (q * heading).normalized()
		if state == State.GROUND or state == State.MANUAL:
			velocity = q * velocity
	up_normal = new_up


## Normalised lerp: Vector3.slerp errors on nearly parallel normals.
func _blend_up(a: Vector3, b: Vector3, weight: float) -> Vector3:
	var v := a.lerp(b, weight)
	return v.normalized() if v.length_squared() > 1e-6 else b


func _tangent(v: Vector3, up: Vector3) -> Vector3:
	var t := v.slide(up)
	if t.length_squared() < 1e-6:
		t = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD)
	return t.normalized()


func _flat(v: Vector3, fallback: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length_squared() > 1e-6 else fallback


func _apply_basis() -> void:
	var up := up_normal.normalized()
	var fwd := _tangent(heading, up)
	heading = fwd
	global_basis = Basis(fwd.cross(up).normalized(), up, -fwd).orthonormalized()


func _read_input() -> void:
	for a in ACTIONS:
		_prev[a] = _now[a]
		var v := 0.0
		if _input_enabled:
			if use_virtual_input:
				v = float(virtual_input.get(a, 0.0))
			else:
				v = Input.get_action_strength(a)
		_now[a] = v


func _strength(a: String) -> float:
	return _now[a]


func _held(a: String) -> bool:
	return float(_now[a]) > 0.3


func _pressed(a: String) -> bool:
	return float(_now[a]) > 0.3 and float(_prev[a]) <= 0.3


func _released(a: String) -> bool:
	return float(_now[a]) <= 0.3 and float(_prev[a]) > 0.3


func _direction() -> String:
	for a: String in ["left", "right", "back"]:
		if _held(a):
			return a
	# fwd is held almost all the time while pushing, so only a fresh tap counts.
	if _held("fwd") and _fwd_tap < 0.3:
		return "fwd"
	return ""


func _sfx(id: String) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s and s.has_method("play"):
		s.call("play", id)


func _audio() -> void:
	var s := get_node_or_null("/root/Sfx")
	if s == null or not s.has_method("set_loop"):
		return
	var k := clampf(speed / 16.0, 0.0, 1.0)
	var rolling := state == State.GROUND or state == State.MANUAL or state == State.SKITCH
	s.call("set_loop", "roll_asphalt", minf(1.0, speed / 5.0) * 0.8 if rolling else 0.0, 0.75 + k * 0.6)
	s.call("set_loop", "grind", 0.9 if state == State.GRIND or state == State.WALLRIDE else 0.0, 0.85 + k * 0.4)
	s.call("set_loop", "wind", clampf((speed - 6.0) / 10.0, 0.0, 1.0) * 0.7, 0.9 + k * 0.3)
