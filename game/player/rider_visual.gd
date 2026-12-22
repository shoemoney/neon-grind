class_name RiderVisual
extends Node3D
## Draws the hero and board from the Skater's variables. Frames:
##   self    world pose of the skater (interpolated), -Z travel, +Y lagged up_normal, rolled by lean
##   _stance holds the board and the hero
## Matches Skater: origin at the board's contact point, basis is the board (slides and spins are
## already turned into it), velocity is the travel direction the eyes follow.

enum { GROUND, AIR, GRIND, MANUAL, WALLRIDE, SKITCH, BAIL } ## mirrors Skater.State

const BODY_YAW := 70.0 ## degrees the chest is turned across the board
const FOOT_Z := 0.215
const TAIL_PIVOT := Vector3(0, 0.02, 0.3)
## hand: +1 front, -1 back. point: x +toe/-heel edge (mirrored by stance), z -nose/+tail.
const GRABS: Dictionary = {
	"indy": {"hand": -1, "point": Vector3(0.105, 0, 0.03)},
	"melon": {"hand": 1, "point": Vector3(-0.105, 0, -0.03)},
	"method": {"hand": 1, "point": Vector3(-0.105, 0, -0.05), "roll": -38.0, "back": 0.2},
	"mute": {"hand": 1, "point": Vector3(0.105, 0, -0.08)},
	"stale": {"hand": -1, "point": Vector3(-0.105, 0, 0.08)},
	"nose": {"hand": 1, "point": Vector3(0.02, 0, -0.38)},
	"tail": {"hand": -1, "point": Vector3(0.02, 0, 0.38)},
	"japan": {"hand": 1, "point": Vector3(0.105, 0, -0.06), "roll": 45.0, "back": 0.16},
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
var _grab_point := Vector3(0.105, 0, 0.03)
var _grab_hand := -1
var _grab_roll := 0.0
var _grab_back := 0.0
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
	_bob_vel -= dv * 0.42
	var h := minf(delta, 0.05) / 3.0
	for n in 3:
		_bob_vel += (-190.0 * _bob - 13.0 * _bob_vel) * h
		_bob = clampf(_bob + _bob_vel * h, -0.26, 0.1)

	# --- board
	var flip_kind := _str("flip_kind")
	var flip_t := _num("flip_t", 0.0)
	var flipping := flip_kind != "" and state == AIR
	var free := _window(flip_t, 0.0, 0.14, 0.78, 0.98) if flipping else 0.0
	_pop_t += delta
	var pop := _window(_pop_t, 0.0, 0.08, 0.09, 0.36) if _pop_t < 0.4 else 0.0

	var lift := _air * 0.12 + _grab * 0.09 - free * 0.07
	var pitch := pop * deg_to_rad(34.0) + _manual * _manual_dir * deg_to_rad(13.0) + _grind * _grind_pitch
	var pivot := Vector3(0, 0.02, TAIL_PIVOT.z)
	if pop < 0.01:
		pivot = Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z * (1.0 if pitch >= 0.0 else -1.0))
	var tilt := Basis(Vector3.RIGHT, pitch) \
		* Basis(Vector3.BACK, _lean * 0.13 + _grab * deg_to_rad(_grab_roll) * s)
	var center := Vector3(0, Board.DECK_Y, 0)
	var origin := pivot + tilt * (center - pivot) + Vector3(-s * _grab * _grab_back, lift, 0)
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

	_pose_hero(delta, state, s, board_tf, free, pop)


func _read_weights(state: int, velocity: Vector3, delta: float) -> void:
	_lean = _ease(_lean, clampf(_num("lean", 0.0), -1.0, 1.0), 8.0, delta)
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
		var data: Dictionary = GRABS.indy
		for key: String in GRABS:
			if grab_kind.contains(key):
				data = GRABS[key]
				break
		_grab_point = data.point
		_grab_hand = data.hand
		_grab_roll = data.get("roll", 0.0)
		_grab_back = data.get("back", 0.0)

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
	basis_now = basis_now * Basis(Vector3.BACK, -_lean * 0.24 * (1.0 - _air))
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


func _pose_hero(delta: float, state: int, s: float, board_tf: Transform3D, free: float, pop: float) -> void:
	var poses := _mirrored if s < 0.0 else _poses
	var front_hand := Humanoid.ARM_L if s > 0.0 else Humanoid.ARM_R
	var back_hand := Humanoid.ARM_R if s > 0.0 else Humanoid.ARM_L
	var front_leg := Humanoid.LEG_L if s > 0.0 else Humanoid.LEG_R

	# --- where the body stands
	var yaw := -deg_to_rad(lerpf(BODY_YAW, 38.0, _push)) * _side
	yaw = lerpf(yaw, -deg_to_rad(52.0) * _side, _skitch)
	var hero_tf := Transform3D(Basis(Vector3.UP, yaw), Vector3(0, Board.DECK_Y + _air * 0.03 + pop * 0.05, 0))

	var depth := 0.14 + 0.25 * _crouch + 0.1 * _air + 0.07 * _grab + 0.07 * _grind + 0.2 * _skitch \
		+ 0.1 * _wall + 0.09 * _push + 0.03 * _manual - _bob
	depth = clampf(depth, 0.02, 0.56) * hero.height / 1.8
	var breathe := sin(_time * 2.3) * 0.006
	# hips sit slightly heel-side so the knees can travel over the toes
	var shift := Vector3(
		s * (-0.015 - 0.11 * depth) + _lean * 0.05 + _balance * 0.07 * maxf(_grind, _manual) - s * _grab * _grab_back * 0.4,
		-depth + breathe,
		0.1 * _manual * _manual_dir - 0.12 * _push + _grab * _grab_point.z * 0.25)

	# --- upper body
	hero.clear_target()
	hero.add_pose(Poses.IDLE, 1.0)
	hero.add_pose(poses.ride, 1.0)
	hero.add_pose(poses.push, _push)
	hero.add_pose(poses.air, _air)
	hero.add_pose(poses.grab, _grab)
	hero.add_pose(poses.grind, _grind)
	hero.add_pose(poses.manual, _manual)
	hero.add_pose(poses.wallride, _wall)
	hero.add_pose(poses.skitch, _skitch)
	hero.add_rotation(1, Vector3(-15.0 * _crouch - 6.0 * maxf(0.0, -_bob) * 5.0, 0, 0))
	hero.add_rotation(2, Vector3(-6.0 * _crouch, 0, 0))

	var sway := sin(_time * 2.1) * 3.0 + sin(_time * 3.7) * 2.0
	var wobble := _balance * 34.0 * maxf(_grind, _manual)
	hero.add_rotation(5, Vector3(0, 0, sway + wobble + _lean * 16.0 * s - _bob * 70.0))
	hero.add_rotation(11, Vector3(0, 0, -sway - wobble - _lean * 16.0 * s - _bob * 70.0))
	hero.add_rotation(1, Vector3(0, 0, -wobble * 0.25))
	if _push > 0.01:
		var swing := sin(_push_p * TAU) * 30.0 * _push * s
		hero.add_rotation(5, Vector3(-swing, 0, 0))
		hero.add_rotation(11, Vector3(swing, 0, 0))
	var twist := clampf(_spin_rate * 0.075, -38.0, 38.0)
	if absf(twist) > 0.5:
		hero.add_rotation(2, Vector3(0, twist * 0.6, 0))
		hero.add_rotation(3, Vector3(0, twist * 0.6, 0))
		hero.add_rotation(5, Vector3(0, twist, absf(twist) * 0.4))
		hero.add_rotation(11, Vector3(0, -twist, absf(twist) * 0.4))
	# slides and reverts: the hips go with the board while the shoulders stay open to the travel direction
	var travel := rad_to_deg(_travel)
	var counter := clampf(travel, -100.0, 100.0) * 0.25
	hero.add_rotation(1, Vector3(0, counter * 0.5, 0))
	hero.add_rotation(2, Vector3(0, counter * 0.5, 0))
	if _grab > 0.01:
		# fold toward the end of the board being grabbed (model +X points at the tail when regular)
		var side_bend := -_grab_point.z * 55.0 * s
		hero.add_rotation(1, Vector3(-6.0 * _grab, 0, side_bend * _grab))

	# head: eyes down the line of travel
	var look := wrapf(travel - rad_to_deg(yaw) - counter, -180.0, 180.0)
	look = clampf(look, -100.0, 100.0)
	hero.add_rotation(2, Vector3(0, look * 0.1, 0))
	hero.add_rotation(3, Vector3(0, look * 0.34, 0))
	hero.add_rotation(4, Vector3(-4.0 * _crouch, look * 0.46, 0))

	var attack := _num("attacking_t", 0.0)
	if attack > 0.001 and attack < 0.999:
		hero.apply_track(Poses.ATTACK, attack)
	hero.quickness = 3.0 if attack > 0.001 else 1.0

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
	for front: bool in [true, false]:
		var limb := front_leg if front else 1 - front_leg
		var z := -FOOT_Z if front else FOOT_Z
		var sole := board_tf.origin + tilt * Vector3(0.012 * s, Board.top_y(0.0, z) - Board.DECK_Y, z)
		var foot_yaw := -deg_to_rad(78.0 if front else 92.0) * _side
		var foot_basis := tilt * Basis(Vector3.UP, foot_yaw)
		if front:
			# the front foot drags up the grip as the tail snaps
			sole += up * pop * 0.03
			foot_basis = tilt * Basis(Vector3.UP, lerpf(foot_yaw, -deg_to_rad(40.0) * _side, _push))
		else:
			foot_basis = tilt * Basis(Vector3.UP, lerpf(foot_yaw, -deg_to_rad(12.0) * _side, _push))
		if free > 0.0:
			sole += Vector3(0.05 * s, 0.22, -0.05 if front else 0.06) * free
		if not front and _push > 0.01:
			sole = sole.lerp(_push_foot(sole, s), _push)
		var ankle_off := Vector3.UP * hero.ankle_height() + Vector3.FORWARD * -0.055
		var ankle := sole + foot_basis * ankle_off
		var goal := inv * ankle
		var toe := inv.basis * (foot_basis * Vector3.FORWARD)
		var splay := Vector3(-1.0 if limb == Humanoid.LEG_L else 1.0, 0, 0)
		var weight := 1.0 - _bail
		hero.set_ik(limb, goal, toe + splay * 0.3 + Vector3.UP * 0.1, weight)
		hero.set_ik_end(limb, (inv.basis * foot_basis).get_rotation_quaternion())
		_foot_goal[limb] = goal

	# --- hands
	if _grab > 0.01:
		var hand := front_hand if _grab_hand > 0 else back_hand
		var p := Vector3(_grab_point.x * s, 0.0, _grab_point.z)
		p.y = Board.top_y(p.x, p.z) - Board.DECK_Y
		var edge := board_tf * p + tilt * Vector3(signf(p.x) * 0.03, 0.045, 0.0)
		var out := Vector3(-1.0 if hand == Humanoid.ARM_L else 1.0, 0.2, 0.4)
		hero.set_ik(hand, inv * edge, out, _grab)
	if _skitch > 0.01:
		var target: Variant = skater.get("skitch_target")
		var aim := Vector3(0, 0.95, -1.5)
		if target is Node3D and is_instance_valid(target) and (target as Node3D).is_inside_tree():
			aim = _stance.to_local((target as Node3D).global_position + Vector3.UP * 0.7)
		var local := inv * aim
		var shoulder := hero.bone_position("upper_arm.L" if front_hand == Humanoid.ARM_L else "upper_arm.R")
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
		hero_tf = hero_tf.interpolate_with(_hero_fly, _bail)

	hero.transform = hero_tf
	hero.solve(delta)


## Back foot during a push: step down beside the toe edge, drive back along the ground, swing up.
func _push_foot(deck: Vector3, s: float) -> Vector3:
	var t := _push_p
	var plant := Vector3(0.2 * s, 0.0, -0.1)
	var leave := Vector3(0.2 * s, 0.0, 0.4)
	if t < 0.2:
		var k := smoothstep(0.0, 0.2, t)
		return deck.lerp(plant, k) + Vector3.UP * sin(k * PI) * 0.05
	if t < 0.66:
		return plant.lerp(leave, (t - 0.2) / 0.46)
	var k := smoothstep(0.66, 1.0, t)
	return leave.lerp(deck, k) + Vector3.UP * sin(k * PI) * 0.16
