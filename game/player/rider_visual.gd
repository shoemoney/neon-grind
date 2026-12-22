class_name RiderVisual
extends Node3D
## Draws the hero and board from the Skater's variables. Frames:
##   self    world pose of the skater (interpolated), -Z travel, +Y lagged up_normal, rolled by lean
##   _stance holds the board and the hero
## Matches Skater: origin at the board's contact point, basis is the board (slides and spins are
## already turned into it), velocity is the travel direction the eyes follow.

enum { GROUND, AIR, GRIND, MANUAL, WALLRIDE, SKITCH, BAIL } ## mirrors Skater.State

const BODY_YAW := 56.0 ## degrees the chest is turned off the travel line: open enough to show the back art
const FOOT_Z := 0.215
const TAIL_PIVOT := Vector3(0, 0.02, 0.3)
## Every grab is a different shape from the chase camera.
##   hand: +1 front, -1 back. point: x +toe/-heel edge, z -nose/+tail.
##   move: board offset (x toward toes, y up, z toward tail). turn: board (pitch nose-up, yaw, roll) degrees.
##   free: the other arm (flex, yaw, lift). arch: spine pitch added (+ arches back). side: torso tilt toward tail.
const GRABS: Dictionary = {
	"melon": {"hand": 1, "point": Vector3(-0.105, 0, -0.03), "move": Vector3(-0.15, 0.06, 0.0), "turn": Vector3(6, -32, -30),
		"free": Vector3(-25, 0, 148), "arch": 6.0, "side": 10.0},
	"indy": {"hand": -1, "point": Vector3(0.105, 0, 0.03), "move": Vector3(0.17, 0.02, 0.02), "turn": Vector3(0, 30, 34),
		"free": Vector3(30, 0, 158), "arch": -6.0, "side": -6.0},
	"method": {"hand": 1, "point": Vector3(-0.105, 0, -0.06), "move": Vector3(-0.33, 0.3, 0.06), "turn": Vector3(-8, 24, -70),
		"free": Vector3(35, 0, 170), "arch": 40.0, "side": -4.0, "rise": 0.22, "knee_drop": 1.3},
	"nose": {"hand": 1, "point": Vector3(0.02, 0, -0.38), "move": Vector3(0.1, 0.07, 0.06), "turn": Vector3(34, 46, 12),
		"free": Vector3(-55, 0, 92), "arch": -10.0, "side": -18.0},
	"tail": {"hand": -1, "point": Vector3(0.02, 0, 0.38), "move": Vector3(-0.08, 0.06, -0.05), "turn": Vector3(-36, -48, -14),
		"free": Vector3(100, -40, 105), "arch": -4.0, "side": 20.0},
	"mute": {"hand": 1, "point": Vector3(0.105, 0, -0.08), "move": Vector3(0.14, 0.04, 0), "turn": Vector3(0, -30, 30),
		"free": Vector3(-20, 0, 130), "arch": -4.0, "side": 8.0},
	"stale": {"hand": -1, "point": Vector3(-0.105, 0, 0.08), "move": Vector3(-0.14, 0.03, 0), "turn": Vector3(0, -24, -28),
		"free": Vector3(40, 0, 130), "arch": 4.0, "side": -10.0},
	"japan": {"hand": 1, "point": Vector3(0.105, 0, -0.06), "move": Vector3(-0.22, 0.24, 0.05), "turn": Vector3(-12, 30, 62),
		"free": Vector3(10, 0, 140), "arch": 24.0, "side": 0.0},
}

var skater: Node3D
var hero: Humanoid
var board: Board

var _stance: Node3D
var _poses: Dictionary = {}
var _mirrored: Dictionary = {}
var _up := Vector3.UP
var _fwd := Vector3.FORWARD
var _basis_live := false
var _last_pos := Vector3.ZERO
var _first := true
var _time := 0.0
var _side := 1.0 ## +1 regular (left foot forward), -1 switch; eased
var _lean := 0.0
var _balance := 0.0
var _crouch := 0.0
var _air := 0.0
var _grab := 0.0
var _grind := 0.0
var _manual := 0.0
var _wall := 0.0
var _skitch := 0.0
var _push := 0.0
var _push_p := 0.0
var _travel := 0.0 ## travel direction relative to the board nose, radians, + = left
var _grind_pitch := 0.0
var _manual_dir := 1.0
var _grab_data: Dictionary = GRABS.indy
var _grab_time := 0.0
var _raw_lean := 0.0
var _fast := 0.0 ## 0..1 high speed: lower and more committed
var _tuck := 0.0 ## knees up around the apex
var _reach := 0.0 ## legs stretching for the ground on the way down
var _still := 0.0 ## seconds stopped
var _idle := 0.0
var _land_t := 9.0
var _impact := 0.0
var _flip_arms := 0.0
var _vy := 0.0
var _bob := 0.0
var _bob_vel := 0.0
var _pop_t := 9.0
var _prev_state := GROUND
var _prev_spin := 0.0
var _spin_rate := 0.0
var _bail := 0.0 ## blend toward the tumbled transforms
var _bail_t := 0.0
var _board_fly := Transform3D()
var _board_vel := Vector3.ZERO
var _board_spin := Vector3.ZERO
var _hero_fly := Transform3D()
var _foot_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]


func _init() -> void:
	name = "RiderVisual"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_stance = Node3D.new()
	add_child(_stance)
	board = Board.new()
	_stance.add_child(board)


func setup(skater_node: Node3D) -> void:
	skater = skater_node
	if hero == null:
		hero = Humanoid.create("hero")
		hero.manual = true
		_stance.add_child(hero)
	if skater.has_signal("ollied"):
		skater.connect("ollied", _on_ollied)
	if skater.has_signal("landed"):
		skater.connect("landed", _on_landed)
	for pose_name: String in Poses.LIBRARY:
		_poses[pose_name] = Poses.LIBRARY[pose_name]
		_mirrored[pose_name] = _mirror(Poses.LIBRARY[pose_name])
	_first = true


## Distance between where a foot should be and where IK put it (metres).
func foot_error(side: String) -> float:
	var i := 0 if side == "L" else 1
	return hero.bone_position("foot." + side).distance_to(_foot_goal[i])


static func _mirror(pose: Dictionary) -> Dictionary:
	var out := {}
	for key: String in pose:
		var v: Vector3 = pose[key]
		if key.ends_with(".L"):
			out[key.trim_suffix(".L") + ".R"] = v
		elif key.ends_with(".R"):
			out[key.trim_suffix(".R") + ".L"] = v
		elif key == "_hips":
			out[key] = Vector3(-v.x, v.y, v.z)
		else:
			out[key] = Vector3(v.x, -v.y, -v.z)
	return out


func _on_ollied(_power: float = 1.0) -> void:
	_pop_t = 0.0


## Squash on touchdown, scaled by the hit; the underdamped spring gives the overshoot on the way up.
func _on_landed(impact: float) -> void:
	_impact = impact
	_land_t = 0.0
	_bob_vel -= 1.1 + minf(impact, 15.0) * 0.32


func _process(delta: float) -> void:
	step(delta)


func _num(key: String, fallback: float) -> float:
	var v: Variant = skater.get(key)
	return fallback if v == null else float(v)


func _vec(key: String, fallback: Vector3) -> Vector3:
	var v: Variant = skater.get(key)
	return fallback if v == null else v


func _str(key: String) -> String:
	var v: Variant = skater.get(key)
	return "" if v == null else String(v).to_lower()


static func _ease(value: float, to: float, rate: float, delta: float) -> float:
	return lerpf(value, to, 1.0 - exp(-rate * delta))


static func _window(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))


func step(delta: float) -> void:
	if skater == null or not is_instance_valid(skater) or hero == null or hero.skeleton == null or delta <= 0.0:
		return
	_time += delta
	var state := int(_num("state", GROUND))
	var speed := _num("speed", 0.0)
	var velocity := _vec("velocity", Vector3.ZERO)
	_read_weights(state, velocity, delta)
	_align(state, velocity, delta)
	var s := 1.0 if _side >= 0.0 else -1.0

	# --- hips height spring: knees soak up the ground and overshoot on landings
	var dv := clampf(velocity.y - _vy, -9.0, 9.0)
	_vy = velocity.y
	_bob_vel -= dv * (0.14 if skater.has_signal("landed") else 0.42)
	_land_t += delta
	var h := minf(delta, 0.05) / 3.0
	for n in 3:
		_bob_vel += (-170.0 * _bob - 8.0 * _bob_vel) * h
		_bob = clampf(_bob + _bob_vel * h, -0.42, 0.14)

	# --- board
	var flip_kind := _str("flip_kind")
	var flip_t := _num("flip_t", 0.0)
	var flipping := flip_kind != "" and state == AIR
	var free := _window(flip_t, 0.0, 0.14, 0.78, 0.98) if flipping else 0.0
	_pop_t += delta
	var pop := _window(_pop_t, 0.0, 0.08, 0.09, 0.36) if _pop_t < 0.4 else 0.0

	_grab_time = _grab_time + delta if _grab > 0.05 else 0.0
	# tweak: the board keeps being pushed out for a beat after the hand arrives
	var bone := _grab * (0.55 + 0.45 * smoothstep(0.08, 0.34, _grab_time) + 0.06 * sin(_grab_time * 7.0))
	var move: Vector3 = _grab_data.move
	var turn: Vector3 = _grab_data.turn
	var lift := _air * 0.03 + _tuck * 0.17 - _reach * 0.04 + bone * move.y - free * 0.17
	var pitch := pop * deg_to_rad(36.0) + _manual * _manual_dir * deg_to_rad(15.0) + _grind * _grind_pitch + bone * deg_to_rad(turn.x)
	var pivot := Vector3(0, 0.02, TAIL_PIVOT.z)
	if pop < 0.01:
		pivot = Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z * (1.0 if pitch >= 0.0 else -1.0))
	var tilt := Basis(Vector3.UP, bone * deg_to_rad(turn.y) * s) * Basis(Vector3.RIGHT, pitch) \
		* Basis(Vector3.BACK, _lean * 0.13 + bone * deg_to_rad(turn.z) * s)
	var center := Vector3(0, Board.DECK_Y, 0)
	var origin := pivot + tilt * (center - pivot) + Vector3(s * bone * move.x, lift, bone * move.z)
	var board_tf := Transform3D(tilt, origin) # deck centre in stance space
	var spin := Basis.IDENTITY
	if flipping:
		var axis := _vec("flip_axis", Vector3.BACK)
		if axis.length_squared() < 0.01:
			axis = Vector3.BACK
		spin = Basis(axis.normalized(), clampf(flip_t, 0.0, 1.0) * TAU)
	var shown := Transform3D(board_tf.basis * spin, board_tf.origin) * Transform3D(Basis.IDENTITY, -center)

	_update_bail(state, velocity, delta)
	if _bail > 0.001:
		shown = shown.interpolate_with(_board_fly, _bail)
	board.transform = shown
	board.roll(speed if state != BAIL else 0.0, delta)

	_pose_hero(delta, state, s, board_tf, free, pop, flip_t if flipping else 0.0)


func _read_weights(state: int, velocity: Vector3, delta: float) -> void:
	_raw_lean = clampf(_num("lean", 0.0), -1.0, 1.0)
	_lean = _ease(_lean, _raw_lean, 6.0, delta)
	_balance = _ease(_balance, clampf(_num("balance", 0.0), -1.0, 1.0), 10.0, delta)
	_crouch = _ease(_crouch, clampf(_num("crouch", 0.0), 0.0, 1.0), 14.0, delta)
	_side = move_toward(_side, -1.0 if skater.get("switch_stance") == true else 1.0, delta * 7.0)
	var grab_kind := _str("grab_kind")
	var push_p := _num("push_phase", 0.0)
	var pushing := state == GROUND and push_p > 0.001 and push_p < 0.999
	if pushing:
		_push_p = push_p
	_air = _ease(_air, 1.0 if state == AIR else 0.0, 9.0, delta)
	_grab = _ease(_grab, 1.0 if grab_kind != "" and state == AIR else 0.0, 12.0, delta)
	_grind = _ease(_grind, 1.0 if state == GRIND else 0.0, 14.0, delta)
	_manual = _ease(_manual, 1.0 if state == MANUAL else 0.0, 11.0, delta)
	_wall = _ease(_wall, 1.0 if state == WALLRIDE else 0.0, 10.0, delta)
	_skitch = _ease(_skitch, 1.0 if state == SKITCH else 0.0, 8.0, delta)
	_push = _ease(_push, 1.0 if pushing else 0.0, 12.0, delta)

	if grab_kind != "":
		for key: String in GRABS:
			if grab_kind.contains(key):
				_grab_data = GRABS[key]
				break
	var speed := _num("speed", 0.0)
	var grounded := state == GROUND or state == MANUAL
	_fast = _ease(_fast, smoothstep(7.5, 15.0, speed), 3.0, delta)
	_tuck = _ease(_tuck, _air * (1.0 - smoothstep(2.5, 8.5, absf(velocity.y))), 10.0, delta)
	_reach = _ease(_reach, smoothstep(3.0, 9.0, -velocity.y) if state == AIR and grab_kind == "" else 0.0, 10.0, delta)
	_still = _still + delta if grounded and speed < 0.4 and _num("crouch", 0.0) < 0.1 and not pushing else 0.0
	_idle = _ease(_idle, smoothstep(0.5, 1.4, _still), 9.0 if _still == 0.0 else 4.0, delta)
	_flip_arms = _ease(_flip_arms, 1.0 if _str("flip_kind") != "" and state == AIR else 0.0, 14.0, delta)

	var pitch := 0.0
	if state == GRIND:
		var kind := _str("grind_kind")
		if kind.contains("nose"):
			pitch = -0.24
		elif kind == "5-0":
			pitch = 0.24
		elif kind == "smith" or kind == "feeble":
			pitch = 0.17
	_grind_pitch = _ease(_grind_pitch, pitch, 12.0, delta)
	if state == MANUAL:
		_manual_dir = -1.0 if (_str("manual_kind") + _str("grind_kind")).contains("nose") else 1.0

	if state == AIR and _prev_state != AIR and velocity.y > 1.5 and _pop_t > 0.4 and not skater.has_signal("ollied"):
		_pop_t = 0.0
	if state == GRIND and _prev_state != GRIND:
		_bob_vel -= 1.7 # the trucks bite the rail
	_prev_state = state

	var spin := _num("spin_deg", 0.0)
	var rate := (spin - _prev_spin) / delta if state == AIR else 0.0
	_prev_spin = spin
	_spin_rate = _ease(_spin_rate, clampf(rate, -720.0, 720.0), 9.0, delta)


func _align(state: int, velocity: Vector3, delta: float) -> void:
	var tf := skater.global_transform
	if skater.is_inside_tree() and skater.is_physics_interpolated_and_enabled():
		tf = skater.get_global_transform_interpolated()
	var pos := tf.origin
	var snap := _first or pos.distance_squared_to(_last_pos) > 25.0
	_last_pos = pos
	var up := _vec("up_normal", Vector3.UP).normalized()
	_up = up if snap else _up.slerp(up, 1.0 - exp(-(5.0 if state == AIR else 16.0) * delta)).normalized()
	# The skater's basis is the body orientation (spins included). Until it has ever turned, use heading.
	if not _basis_live and not tf.basis.get_rotation_quaternion().is_equal_approx(Quaternion()):
		_basis_live = true
	var fwd := -tf.basis.z if _basis_live else _vec("heading", Vector3.FORWARD)
	fwd -= _up * fwd.dot(_up)
	if fwd.length_squared() < 0.01:
		fwd = velocity - _up * velocity.dot(_up)
	if fwd.length_squared() < 0.01:
		fwd = _fwd - _up * _fwd.dot(_up)
	if fwd.length_squared() > 0.000001:
		_fwd = fwd.normalized()
	var basis_now := Basis.looking_at(_fwd, _up)
	# carve: the whole rig banks toward the turn (positive lean = toward +X)
	basis_now = basis_now * Basis(Vector3.BACK, -_lean * (0.3 + 0.16 * _fast + 0.18 * clampf(-_lean * _side, 0.0, 1.0)) * (1.0 - _air))
	global_transform = Transform3D(basis_now, pos)
	var local := velocity * Basis.looking_at(_fwd, _up)
	if Vector2(local.x, local.z).length() > 0.8:
		var want := atan2(-local.x, -local.z)
		# riding backwards: look over the leading shoulder instead of flickering between the two
		if absf(want) > 2.6:
			want = 2.6 * _side
		_travel = want if _first else lerp_angle(_travel, want, 1.0 - exp(-9.0 * delta))
	else:
		_travel = lerp_angle(_travel, 0.0, 1.0 - exp(-4.0 * delta))
	_first = false


func _update_bail(state: int, velocity: Vector3, delta: float) -> void:
	if state != BAIL:
		_bail = maxf(0.0, _ease(_bail, 0.0, 9.0, delta) - delta * 0.2)
		_bail_t = 0.0
		return
	if _bail_t == 0.0:
		_board_fly = board.transform
		_board_vel = Vector3(randf_range(-1.6, 1.6), 3.4, -1.0 - minf(velocity.length(), 10.0) * 0.12)
		_board_spin = Vector3(randf_range(5.0, 11.0), randf_range(-8.0, 8.0), randf_range(-9.0, 9.0))
	_bail_t += delta
	_bail = _ease(_bail, 1.0, 22.0, delta)
	_board_vel.y -= 14.0 * delta
	_board_fly.origin += _board_vel * delta
	if _board_fly.origin.y < 0.02:
		_board_fly.origin.y = 0.02
		_board_vel = Vector3(_board_vel.x * 0.6, -_board_vel.y * 0.35, _board_vel.z * 0.6)
		_board_spin *= 0.5
		var flat := Basis(Vector3.UP, _board_fly.basis.get_euler().y)
		_board_fly.basis = _board_fly.basis.slerp(flat, 0.5)
	elif _board_spin.length_squared() > 0.01:
		_board_fly.basis = (Basis(_board_spin.normalized(), _board_spin.length() * delta) * _board_fly.basis).orthonormalized()


static func _side_of(limb: int) -> String:
	return "upper_arm.L" if limb == Humanoid.ARM_L else "upper_arm.R"


## Add (flex, yaw, lift) degrees to an arm (bone 5 = left, 11 = right), and bend its elbow.
func _arm(left: bool, flex: float, yaw: float, lift: float, bend: float = 0.0) -> void:
	var i := 5 if left else 11
	hero.add_rotation(i, Vector3(flex, yaw, lift))
	if bend != 0.0:
		hero.add_rotation(i + 1, Vector3(bend, 0, 0))


func _pose_hero(delta: float, state: int, s: float, board_tf: Transform3D, free: float, pop: float, flip_t: float) -> void:
	var poses := _mirrored if s < 0.0 else _poses
	var front_left := s > 0.0
	var front_hand := Humanoid.ARM_L if front_left else Humanoid.ARM_R
	var back_hand := Humanoid.ARM_R if front_left else Humanoid.ARM_L
	var front_leg := Humanoid.LEG_L if front_left else Humanoid.LEG_R

	var squash := clampf(-_bob / 0.22, 0.0, 1.0) * (1.0 - _air)
	var rebound := clampf(_bob / 0.1, 0.0, 1.0) * (1.0 - _air)
	var throw := _window(_pop_t, 0.0, 0.1, 0.22, 0.55) if _pop_t < 0.6 else 0.0
	var wind := smoothstep(0.25, 0.9, _crouch) * (1.0 - _air)
	var grind_kind := _str("grind_kind") if state == GRIND else ""

	# --- where the body stands
	var open := lerpf(BODY_YAW, 62.0, _crouch)
	open = lerpf(open, 30.0, _push)
	open = lerpf(open, 46.0, _skitch)
	open = lerpf(open, 46.0, _idle)
	var yaw := -deg_to_rad(open) * _side
	var hero_tf := Transform3D(Basis(Vector3.UP, yaw), Vector3(0, Board.DECK_Y + _air * 0.03 + pop * 0.06, 0))

	var depth := 0.13 + 0.37 * _crouch + 0.09 * _fast * (1.0 - _idle) + 0.05 * _air + 0.12 * _tuck - 0.07 * _reach \
		+ (0.08 - float(_grab_data.get("rise", 0.0))) * _grab + 0.09 * _grind + 0.22 * _skitch + 0.1 * _wall + 0.09 * _push + 0.03 * _manual \
		+ 0.06 * absf(_lean) - 0.09 * _idle - 0.1 * throw - _bob * (1.0 if _bob < 0.0 else 1.7) \
		+ 0.08 * sin(clampf(_push_p / 0.66, 0.0, 1.0) * PI) * _push
	depth = clampf(depth, 0.02, 0.63) * hero.height / 1.8
	var breathe := sin(_time * 2.3) * 0.006 + sin(_time * 1.7) * 0.01 * _idle
	var balancing := maxf(_grind, _manual)
	# weight over the rail: toward the nose on a nosegrind, back over the tail on a 5-0
	var along := 0.1 * _manual * _manual_dir - 0.13 * _push
	var across := 0.0
	if grind_kind.contains("nose"):
		along -= 0.15
	elif grind_kind == "5-0":
		along += 0.16
	elif grind_kind == "smith" or grind_kind == "feeble":
		across = (0.11 if grind_kind == "smith" else -0.11) * s
	# hips sit slightly heel-side so the knees can travel over the toes
	var shift := Vector3(
		s * (-0.015 - 0.11 * depth) + _lean * (0.08 + 0.04 * _fast) + _balance * 0.1 * balancing + across * _grind,
		-depth + breathe,
		along + sin(_time * 0.62) * 0.08 * _idle)

	# --- upper body
	hero.clear_target()
	hero.add_pose(Poses.IDLE, 1.0)
	hero.add_pose(poses.ride, 1.0 - _idle * 0.9)
	hero.add_pose(poses.push, _push)
	hero.add_pose(poses.air, _air)
	hero.add_pose(poses.grab, _grab)
	hero.add_pose(poses.grind, _grind)
	hero.add_pose(poses.manual, _manual)
	hero.add_pose(poses.wallride, _wall)
	hero.add_pose(poses.skitch, _skitch)

	# fold: crouch, speed tuck, landing squash; unfold on the pop and the rebound
	var fold := 14.0 * _crouch + 4.0 * _fast * (1.0 - _idle) * (1.0 - _air) + 40.0 * squash - 14.0 * throw - 10.0 * rebound
	hero.add_rotation(1, Vector3(-fold * 0.7, 0, 0))
	hero.add_rotation(2, Vector3(-fold * 0.4, 0, 0))
	hero.add_rotation(4, Vector3(fold * 0.6, 0, 0))

	var sway := (sin(_time * 2.1) * 3.0 + sin(_time * 3.7) * 2.0) * (1.0 - _idle)
	var wobble := _balance * 46.0 * balancing + sin(_time * 8.5) * 5.0 * _grind
	_arm(true, 0, 0, sway + wobble - _bob * 90.0 * (1.0 - _air))
	_arm(false, 0, 0, -sway - wobble - _bob * 90.0 * (1.0 - _air))
	hero.add_rotation(1, Vector3(0, 0, -wobble * 0.3))
	if _grind > 0.01:
		var work := sin(_time * 5.3) * 12.0 + sin(_time * 8.9) * 6.0
		_arm(true, 0, 30.0 * _grind, (26.0 + work) * _grind, -14.0 * _grind)
		_arm(false, 0, -30.0 * _grind, (22.0 - work) * _grind, -14.0 * _grind)
		hero.add_rotation(2, Vector3(0, 0, work * 0.35 * _grind))

	# anticipation: arms draw back and down while loading, then fly up with the pop
	# (yaw +left/-right swings the arms into the plane the chase camera sees)
	_arm(true, -40.0 * wind, 34.0 * wind, 22.0 * wind, 30.0 * wind)
	_arm(false, -55.0 * wind, -20.0 * wind, 24.0 * wind, 26.0 * wind)
	_arm(true, 62.0 * throw, 0, 62.0 * throw, -10.0 * throw)
	_arm(false, 26.0 * throw, 0, 72.0 * throw, -10.0 * throw)
	# legs reaching, arms floating out to steady the fall
	_arm(true, 12.0 * _reach, 0, 22.0 * _reach)
	_arm(false, -12.0 * _reach, 0, 30.0 * _reach)
	# squash drives the hands down and forward, the rebound flings them up
	_arm(true, 20.0 * squash, 55.0 * squash, 66.0 * squash + 30.0 * rebound)
	_arm(false, 20.0 * squash, -55.0 * squash, 66.0 * squash + 30.0 * rebound)
	# high speed: front arm spearing ahead, back arm trailing low
	var tucked := _fast * (1.0 - _air) * (1.0 - _idle) * (1.0 - _push)
	_arm(front_left, 22.0 * tucked, 24.0 * s * tucked, 6.0 * tucked, 14.0 * tucked)
	_arm(not front_left, -30.0 * tucked, -24.0 * s * tucked, 4.0 * tucked)

	var slam := smoothstep(10.0, 13.0, _impact) * _window(_land_t, 0.0, 0.1, 0.28, 0.6) if state == GROUND else 0.0
	if slam > 0.01:
		hero.add_rotation(1, Vector3(-22.0 * slam, 0, 0))
		hero.add_rotation(2, Vector3(-16.0 * slam, 0, 0))
		_arm(front_left, 0, 40.0 * s * slam, 70.0 * slam)

	# carving: shoulders and eyes open into the turn before the board does, outside arm rises
	var lead := (_raw_lean - _lean) * (1.0 - _air) * (1.0 - wind)
	var turn_in := (lead * 46.0 + _lean * 12.0) * (1.0 - _air)
	hero.add_rotation(1, Vector3(0, -turn_in * 0.4, _lean * 8.0 * _fast))
	hero.add_rotation(2, Vector3(0, -turn_in * 0.6, 0))
	# wind up against the coming spin while loading the pop
	hero.add_rotation(2, Vector3(0, _raw_lean * wind * 34.0, 0))
	var carve := _lean * s * (1.0 - _air)
	var toeside := maxf(carve, 0.0)
	var heel := maxf(-carve, 0.0)
	hero.add_rotation(1, Vector3(4.0 * toeside + 17.0 * heel, 0, 0))
	hero.add_rotation(2, Vector3(6.0 * toeside + 9.0 * heel, 0, 0))
	_arm(front_left, 46.0 * toeside + 62.0 * heel, 34.0 * toeside - 20.0 * heel, 72.0 * toeside + 30.0 * heel)
	_arm(not front_left, 24.0 * toeside + 48.0 * heel, -46.0 * toeside, 42.0 * toeside + 34.0 * heel)

	if _push > 0.01:
		var swing := sin(_push_p * TAU) * 42.0 * _push * s
		_arm(true, -swing, 0, 0)
		_arm(false, swing, 0, 0)
		hero.add_rotation(1, Vector3(-7.0 * sin(clampf(_push_p / 0.66, 0.0, 1.0) * PI) * _push, 0, 0))

	# spins: head first, then shoulders, the trailing arm whipping across the chest
	var rel := clampf(_spin_rate / 420.0, -1.0, 1.0)
	if absf(rel) > 0.02:
		hero.add_rotation(1, Vector3(0, -18.0 * rel, 0))
		hero.add_rotation(2, Vector3(0, -26.0 * rel, 0))
		hero.add_rotation(3, Vector3(0, -18.0 * rel, 0))
		hero.add_rotation(4, Vector3(0, -24.0 * rel, 0))
		var r := maxf(rel, 0.0)
		var l := maxf(-rel, 0.0)
		_arm(true, 68.0 * r - 46.0 * l, -45.0 * r + 10.0 * l, -18.0 * r - 8.0 * l, 30.0 * r)
		_arm(false, 68.0 * l - 46.0 * r, -45.0 * l + 10.0 * r, -18.0 * l - 8.0 * r, 30.0 * l)

	if _flip_arms > 0.01:
		# wings out: the board is spinning, the body stays quiet and wide
		_arm(front_left, 4.0 * _flip_arms, 34.0 * _flip_arms, 34.0 * _flip_arms, -12.0 * _flip_arms)
		_arm(not front_left, 0.0, -34.0 * _flip_arms, 30.0 * _flip_arms, -12.0 * _flip_arms)

	if grind_kind.contains("nose"):
		hero.add_rotation(1, Vector3(-18, 0, 14.0 * s))
		_arm(front_left, 30, 0, -24)
		_arm(not front_left, -45, 0, 26)
	elif grind_kind == "5-0":
		hero.add_rotation(1, Vector3(8, 0, -13.0 * s))
		_arm(front_left, 45, 0, 30)
		_arm(not front_left, -20, 0, -22)
	elif grind_kind == "smith" or grind_kind == "feeble":
		var twist := 26.0 if grind_kind == "smith" else -26.0
		hero.add_rotation(2, Vector3(-6, twist, twist * 0.35))
		_arm(front_left, twist, 0, twist)
		_arm(not front_left, -twist, 0, -twist)
	elif grind_kind.contains("slide") or grind_kind == "payday":
		_arm(true, 8, 0, 26, -16)
		_arm(false, 8, 0, 26, -16)

	if _grab > 0.01:
		var arch: float = _grab_data.arch
		var tail_side: float = _grab_data.side
		hero.add_rotation(0, Vector3(arch * 0.3 * _grab, 0, 0))
		hero.add_rotation(1, Vector3(arch * 0.55 * _grab, 0, -tail_side * s * _grab))
		hero.add_rotation(2, Vector3(arch * 0.45 * _grab, 0, -tail_side * 0.6 * s * _grab))
		var free_left: bool = (int(_grab_data.hand) > 0) != front_left
		var free_bone := 5 if free_left else 11
		var want: Vector3 = _grab_data.free
		hero.add_pose_bone(Humanoid.BONES[free_bone], want, _grab)
		hero.add_pose_bone(Humanoid.BONES[free_bone + 1], Vector3(14, 0, 0), _grab)

	if _idle > 0.01:
		# breathe, shift the weight, have a look around
		var glance := sin(_time * 0.83) * 48.0 + sin(_time * 0.31 + 1.7) * 30.0
		hero.add_rotation(1, Vector3(sin(_time * 1.7) * 2.0 * _idle, glance * 0.08 * _idle, sin(_time * 0.62) * 4.0 * _idle))
		hero.add_rotation(2, Vector3(sin(_time * 1.7) * 3.0 * _idle, glance * 0.14 * _idle, 0))
		hero.add_rotation(4, Vector3(sin(_time * 0.57) * 9.0 * _idle, glance * _idle, 0))
		_arm(true, sin(_time * 1.7) * 6.0 * _idle, 0, (4.0 + sin(_time * 1.7) * 5.0) * _idle)
		# every few seconds: roll the shoulders and stretch
		var stretch := smoothstep(0.82, 0.98, sin(_time * 0.9 - 1.0)) * _idle
		_arm(true, 20.0 * stretch, 20.0 * stretch, 135.0 * stretch, 40.0 * stretch)
		_arm(false, 0, 0, 30.0 * stretch, 60.0 * stretch)
		hero.add_rotation(2, Vector3(14.0 * stretch, 0, 0))
		_arm(false, sin(_time * 1.7 + 0.6) * 4.0 * _idle, 0, sin(_time * 1.7) * 3.0 * _idle)

	# slides and reverts: the hips go with the board while the shoulders stay open to the travel direction
	var travel := rad_to_deg(_travel)
	var counter := clampf(travel, -100.0, 100.0) * 0.25
	hero.add_rotation(1, Vector3(0, counter * 0.5, 0))
	hero.add_rotation(2, Vector3(0, counter * 0.5, 0))

	# shoulders sit open toward where he is going: that also turns the back art to the chase camera
	var opened := 22.0 * (1.0 - _idle) * (1.0 - _grab) * (1.0 - 0.6 * _grind) * (1.0 - _skitch) * (1.0 - _flip_arms * 0.5)
	hero.add_rotation(1, Vector3(0, -opened * 0.45 * _side, 0))
	hero.add_rotation(2, Vector3(0, -opened * 0.55 * _side, 0))
	counter -= opened * _side

	# head: eyes down the line of travel
	var look := wrapf(travel - rad_to_deg(yaw) - counter, -180.0, 180.0)
	look = clampf(look - _lean * 16.0, -100.0, 100.0) * (1.0 - _idle)
	hero.add_rotation(2, Vector3(0, look * 0.1, 0))
	hero.add_rotation(3, Vector3(0, look * 0.34, 0))
	hero.add_rotation(4, Vector3(-4.0 * _crouch, look * 0.46, 0))

	var attack := _num("attacking_t", 0.0)
	if attack > 0.001 and attack < 0.999:
		hero.apply_track(Poses.ATTACK, attack)
	hero.quickness = 3.0 if attack > 0.001 else 1.35

	# on a wall the board lies flat against it but the body still fights gravity: tip up about the board
	if _wall > 0.01:
		var sky := Vector3.UP * global_basis
		var axis := Vector3.UP.cross(sky)
		if axis.length_squared() > 0.001:
			var tip := Basis(axis.normalized(), Vector3.UP.angle_to(sky) * 0.55 * _wall)
			var deck := Vector3(0, Board.DECK_Y, 0)
			hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf

	var inv := hero_tf.affine_inverse()
	hero.add_hips(inv.basis * shift)

	# --- feet on the bolts
	var tilt := board_tf.basis
	var up := tilt.y
	var sole_tilt := Basis(tilt.get_rotation_quaternion().slerp(Quaternion(), 0.5 * _grab))
	for front: bool in [true, false]:
		var limb := front_leg if front else 1 - front_leg
		var z := -FOOT_Z if front else FOOT_Z
		var sole := board_tf.origin + tilt * Vector3(0.012 * s, Board.top_y(0.0, z) - Board.DECK_Y, z)
		var foot_yaw := -deg_to_rad(78.0 if front else 92.0) * _side
		var foot_basis := sole_tilt * Basis(Vector3.UP, foot_yaw)
		if front:
			# the front foot drags up the grip as the tail snaps
			sole += up * pop * 0.03
			foot_basis = sole_tilt * Basis(Vector3.UP, lerpf(foot_yaw, -deg_to_rad(40.0) * _side, _push))
		else:
			foot_basis = sole_tilt * Basis(Vector3.UP, lerpf(foot_yaw, -deg_to_rad(12.0) * _side, _push))
		if free > 0.0:
			sole += Vector3(0.05 * s, 0.22, -0.05 if front else 0.06) * free
			# the flick: the front foot kicks off the nose, the back foot scoops on shoves
			var flick := _window(flip_t, 0.0, 0.16, 0.3, 0.62)
			var axis := _vec("flip_axis", Vector3.BACK)
			if front:
				sole += Vector3(signf(axis.z + 0.01) * 0.2 * s, 0.02, -0.17) * flick * absf(axis.z)
			else:
				sole += Vector3(-0.2 * s, -0.02, 0.12) * flick * absf(axis.y)
		if not front and _idle > 0.01:
			# standing still: the back foot rests on the ground beside the board
			var rest := Vector3(0.21 * s, 0.0, 0.2)
			var step_off := smoothstep(0.25, 1.0, _idle)
			sole = sole.lerp(rest, step_off) + Vector3.UP * sin(step_off * PI) * 0.09
		if not front and _push > 0.01:
			sole = sole.lerp(_push_foot(sole, s), _push)
		var ankle_off := Vector3.UP * hero.ankle_height() + Vector3.FORWARD * -0.055
		var ankle := sole + foot_basis * ankle_off
		var goal := inv * ankle
		var toe := inv.basis * (foot_basis * Vector3.FORWARD)
		var splay := Vector3(-1.0 if limb == Humanoid.LEG_L else 1.0, 0, 0)
		var weight := 1.0 - _bail
		hero.set_ik(limb, goal, toe + splay * 0.3 + Vector3.UP * (0.1 - float(_grab_data.get("knee_drop", 0.0)) * _grab), weight)
		hero.set_ik_end(limb, (inv.basis * foot_basis).get_rotation_quaternion())
		_foot_goal[limb] = goal

	# --- hands
	if _grab > 0.01:
		var hand := front_hand if int(_grab_data.hand) > 0 else back_hand
		var at: Vector3 = _grab_data.point
		var p := Vector3(at.x * s, 0.0, at.z)
		p.y = Board.top_y(p.x, p.z) - Board.DECK_Y
		var edge := board_tf * p + tilt * Vector3(signf(p.x) * 0.03, 0.045, 0.0)
		var out := Vector3(-1.0 if hand == Humanoid.ARM_L else 1.0, 0.2, 0.4)
		hero.set_ik(hand, inv * edge, out, _grab)
	# a heavy landing puts the back hand down to save it
	var save := smoothstep(10.0, 13.0, _impact) * _window(_land_t, 0.0, 0.1, 0.28, 0.6) if state == GROUND else 0.0
	if save > 0.01:
		var hand_at := inv * Vector3(0.42 * s, 0.06, 0.26)
		var out := Vector3(-1.0 if back_hand == Humanoid.ARM_L else 1.0, 0.2, 0.6)
		hero.set_ik(back_hand, hand_at, out, save)
	if _skitch > 0.01:
		var target: Variant = skater.get("skitch_target")
		var aim := Vector3(0, 0.95, -1.5)
		if target is Node3D and is_instance_valid(target) and (target as Node3D).is_inside_tree():
			aim = _stance.to_local((target as Node3D).global_position + Vector3.UP * 0.7)
		var local := inv * aim
		var shoulder := hero.bone_position(_side_of(front_hand))
		var out := Vector3(-1.0 if front_hand == Humanoid.ARM_L else 1.0, -0.6, 0.2)
		hero.set_ik(front_hand, shoulder + (local - shoulder).limit_length(0.56), out, _skitch)

	# --- bail: cartwheel off the board, sprawl, then spring back up
	if _bail > 0.001:
		hero.add_pose(Poses.LIBRARY.bail, _bail)
		var k := clampf(_bail_t / 0.85, 0.0, 1.0)
		if state == BAIL:
			hero.add_pose(Poses.LIBRARY.sprawl, smoothstep(0.55, 1.0, k))
			var flail := (1.0 - k) * 45.0
			hero.add_rotation(5, Vector3(sin(_time * 17.0) * flail, 0, cos(_time * 13.0) * flail))
			hero.add_rotation(11, Vector3(cos(_time * 15.0) * flail, 0, sin(_time * 19.0) * flail))
			var angle := -(1.0 - (1.0 - k) * (1.0 - k)) * (TAU + PI * 0.5)
			var roll_basis := Basis(Vector3.RIGHT, angle) * Basis(Vector3.UP, yaw)
			var hips := hero.rest_position(0)
			var centre := Vector3(0, lerpf(hips.y, 0.17, k) + sin(k * PI) * 0.75, -0.5 * k)
			_hero_fly = Transform3D(roll_basis, centre - roll_basis * hips)
			# the last half second: roll up onto a knee instead of floating upright
			var left := _num("bail_t", 0.0)
			if left > 0.001 and left < 0.55:
				var up_t := 1.0 - left / 0.55
				var kneel_basis := Basis(Vector3.UP, yaw)
				var low := Vector3(0, lerpf(0.42, hips.y - 0.2, smoothstep(0.55, 1.0, up_t)), -0.35 * (1.0 - up_t))
				var kneel_tf := Transform3D(kneel_basis, low - kneel_basis * hips)
				var k2 := smoothstep(0.0, 0.5, up_t)
				_hero_fly = _hero_fly.interpolate_with(kneel_tf, k2)
				hero.add_pose(Poses.LIBRARY.kneel, k2 * (1.0 - smoothstep(0.7, 1.0, up_t)))
				_board_fly = _board_fly.interpolate_with(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)), 1.0 - exp(-7.0 * delta))
		hero_tf = hero_tf.interpolate_with(_hero_fly, _bail)

	hero.transform = hero_tf
	hero.solve(delta)


## Back foot during a push: step down beside the toe edge, drive back along the ground, swing up.
func _push_foot(deck: Vector3, s: float) -> Vector3:
	var t := _push_p
	var plant := Vector3(0.25 * s, 0.0, -0.14)
	var leave := Vector3(0.24 * s, 0.0, 0.5)
	if t < 0.2:
		var k := smoothstep(0.0, 0.2, t)
		return deck.lerp(plant, k) + Vector3.UP * sin(k * PI) * 0.05
	if t < 0.66:
		return plant.lerp(leave, (t - 0.2) / 0.46)
	var k := smoothstep(0.66, 1.0, t)
	return leave.lerp(deck, k) + Vector3.UP * sin(k * PI) * 0.16
