class_name RiderVisual
extends Node3D
## Draws the hero and board from the Skater's variables. Frames:
##   self    world pose of the skater (interpolated), -Z travel, +Y lagged up_normal, rolled by lean
##   _stance holds the board and the hero
## Matches Skater: origin at the board's contact point, basis is the board (slides and spins are
## already turned into it), velocity is the travel direction the eyes follow.

enum { GROUND, AIR, GRIND, MANUAL, WALLRIDE, SKITCH, BAIL } ## mirrors Skater.State

const BODY_YAW := 50.0 ## degrees the chest is turned off the travel line: open enough to show the back art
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

## Wheels meeting water, for whoever wants to make the splash.
signal splash(position: Vector3, impact: float)

## One air posture per jump: arms (flex, camera-plane yaw, lift) and elbows for the front and back
## arm, chest twist, spine pitch, extra knee tuck, and a board tweak (pitch, yaw, roll degrees).
const STYLES: Array = [
	{"front": Vector3(0, 35, 45), "back": Vector3(0, -35, 55), "bend": Vector2(0, 0), "twist": 0.0, "lean": 0.0, "tuck": 0.0, "board": Vector3.ZERO},
	{"front": Vector3(70, 0, -10), "back": Vector3(-55, -25, 75), "bend": Vector2(50, 0), "twist": -24.0, "lean": -8.0, "tuck": 0.04, "board": Vector3(0, 24, 0)},
	{"front": Vector3(-20, 30, 100), "back": Vector3(55, 0, -5), "bend": Vector2(0, 65), "twist": 24.0, "lean": 4.0, "tuck": -0.03, "board": Vector3(4, -22, 14)},
	{"front": Vector3(45, 10, -18), "back": Vector3(30, -10, -12), "bend": Vector2(75, 75), "twist": 6.0, "lean": -20.0, "tuck": 0.14, "board": Vector3(-12, 0, 0)},
	{"front": Vector3(20, 55, 120), "back": Vector3(-30, -30, -5), "bend": Vector2(10, 35), "twist": -10.0, "lean": 12.0, "tuck": -0.05, "board": Vector3(6, 0, -20)},
	{"front": Vector3(-60, 25, 60), "back": Vector3(-60, -25, 60), "bend": Vector2(0, 0), "twist": 0.0, "lean": -26.0, "tuck": 0.02, "board": Vector3(12, 8, 0)},
]
## Three beats per air style, keyed to the arc itself so they fit any length of jump:
## going up, at the top, coming down. Each: chest twist (+ = toward the back foot when regular),
## spine pitch, side bend, then front and back arm as (flex, camera-plane yaw, lift) and elbow bend.
const BEATS: Array = [
	{"twist": 38.0, "pitch": -6.0, "side": 10.0, "front": Vector3(70, 30, 62), "fb": 10.0, "back": Vector3(-65, -20, 30), "bb": 40.0},
	{"twist": -34.0, "pitch": -30.0, "side": -8.0, "front": Vector3(15, -35, 25), "fb": 75.0, "back": Vector3(40, -30, 95), "bb": 15.0},
	{"twist": 16.0, "pitch": 10.0, "side": 4.0, "front": Vector3(-10, 55, 88), "fb": 8.0, "back": Vector3(5, -55, 80), "bb": 8.0},
]
const GESTURES: PackedStringArray = ["fist", "brush", "point"]

var skater: Node3D
var hero: Humanoid
var board: Board
## The motion capture library (player/mocap.gd), or null. Everything captured switches on only when
## it has "skate_ride"; without it the procedural poses play as before.
var mocap: Object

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
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _game: Node ## the G autoload, when there is one
var _style := 0
var _jitter := Vector3.ZERO
var _takeoff_y := 0.0
var _air_clock := 0.0
var _air_dirty := false ## the landing coming up will be untidy
var _land_amp := 0.0
var _wobble_t := 9.0
var _speed_tuck := 0.0
var _seam_left := 4.0
var _jolt := 0.0
var _lip := 0.0
var _acid := false
var _nose_trick := false
var _late := false
var _was_flipping := false
var _varial := 0.0
var _flow := 0.0
var _cheer_pending := 0.0
var _gesture := ""
var _gesture_t := 0.0
var _lookback_t := 0.0
var _lookback_wait := 3.0
var _scan_t := 0.0
var _aim := Vector3.ZERO
var _aim_on := false
var _aim_w := 0.0
var _query: PhysicsShapeQueryParameters3D

## Mocap's bone order has both arms before both legs; this is the take's index for each of ours.
const FROM_MOCAP: PackedInt32Array = [0, 1, 2, 3, 4, 5, 6, 7, 11, 12, 13, 8, 9, 10, 14, 15, 16]

var _clips: Dictionary = {} ## id -> {clip, fix: Quaternion} or {}
var _capture_side := 1.0 ## +1 when the recorded skater rides regular
var _captured := false
var _raw: Array[Quaternion] = [] ## scratch: a clip's model-space sample
var _base: Array[Quaternion] = [] ## blended parent-relative pose being built
var _layer: Array[Quaternion] = [] ## scratch: the clip being blended in
var _shown: Array[Quaternion] = [] ## last frame's base, for inertial blending
var _offset: Array[Quaternion] = []
var _ride_mean: Array[Quaternion] = []
var _base_hips := Vector3.ZERO
var _layer_hips := Vector3.ZERO
var _ride_hips := Vector3.ZERO ## mean hips offset of the ride cycle
var _iner_t := 9.0
var _ride_t := 0.0
var _idle_clock := 0.0
var _idle_id := "idle_a"
var _start_t := 9.0
var _stop := 0.0
var _stop_t := 0.0
var _duck := 0.0
var _jump := 0.0
var _jump_t := 0.0
var _takeoff_vy := 6.0
var _last_speed := 0.0
var _was_pushing := false
var _fall_id := "fall_back"
var _getup_id := "getup_back"
var _remount_t := 9.0
var _punch_id := "punch_a"
var _was_attacking := false
var _posed_state := GROUND


func _init() -> void:
	name = "RiderVisual"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_stance = Node3D.new()
	add_child(_stance)
	board = Board.new()
	_stance.add_child(board)
	_rng.randomize()
	_noise.seed = 2089
	_noise.frequency = 1.0
	_query = PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 14.0
	_query.shape = ball
	_query.collision_mask = 4
	for n in 17:
		for list: Array[Quaternion] in [_raw, _base, _layer, _shown, _offset, _ride_mean]:
			list.append(Quaternion())
	if ResourceLoader.exists("res://player/mocap.gd"):
		var library: GDScript = load("res://player/mocap.gd")
		if library and library.can_instantiate():
			mocap = library


## Colour of the jacket piping and the board's underglow.
func set_glow(color: Color) -> void:
	board.set_glow(color)
	if hero:
		hero.set_glow(color)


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
	if skater.has_signal("trick_started"):
		skater.connect("trick_started", _on_trick)
	_game = get_node_or_null("/root/G") if is_inside_tree() else null
	if _game and not _game.is_connected("combo_banked", _on_banked):
		_game.connect("combo_banked", _on_banked)
	for pose_name: String in Poses.LIBRARY:
		_poses[pose_name] = Poses.LIBRARY[pose_name]
		_mirrored[pose_name] = _mirror(Poses.LIBRARY[pose_name])
	_first = true
	reload_captures()


## Look at the capture library again (after assigning `mocap`).
func reload_captures() -> void:
	_clips.clear()
	_captured = false
	if _clip("skate_ride").is_empty():
		return
	_captured = true
	var clip: Object = _clip("skate_ride").clip
	var length: float = clip.length
	_capture_side = -1.0 if _mean_yaw(clip) > 0.0 else 1.0
	# the ride cycle's average is the neutral that micro motion is measured from
	_ride_hips = Vector3.ZERO
	for n in 24:
		_ride_hips += _sample("skate_ride", length * n / 24.0, _layer) / 24.0
		for i in 17:
			_ride_mean[i] = _layer[i] if n == 0 else _ride_mean[i].slerp(_layer[i], 1.0 / (n + 1))


# ---------------------------------------------------------------- captured motion

## Average heading of a take's hips (0 faces -Z, the travel line in skate takes).
func _mean_yaw(clip: Object) -> float:
	var sum := Vector2.ZERO
	for n in 24:
		clip.sample(float(clip.length) * n / 24.0, _raw)
		var fwd := _raw[0] * Vector3.FORWARD
		sum += Vector2(fwd.x, fwd.z).normalized()
	return atan2(-sum.x, -sum.y) if sum.length() > 0.5 else 0.0


## {clip, fix} for an id, or {} when the library lacks it.
func _clip(id: String) -> Dictionary:
	if _clips.has(id):
		return _clips[id]
	var entry: Dictionary = {}
	if mocap and mocap.call("has", id):
		var clip: Variant = mocap.call("clip", id)
		if clip is Object and float(clip.length) > 0.0:
			# skate takes were skated at all sorts of angles: square each one up so the stance
			# yaw stays in this script's hands, while the twist within the take survives
			var fix := Quaternion(Vector3.UP, -_mean_yaw(clip)) if id.begins_with("skate_") else Quaternion()
			entry = {"clip": clip, "fix": fix}
	_clips[id] = entry
	return entry


## Sample into parent-relative rotations; returns the hips offset.
func _sample(id: String, time: float, out: Array[Quaternion]) -> Vector3:
	var entry := _clip(id)
	var clip: Object = entry.clip
	var length: float = clip.length
	var hips: Vector3 = clip.sample(fposmod(time, length) if clip.loop else clampf(time, 0.0, length), _raw)
	var fix: Quaternion = entry.fix
	for i in 17:
		var parent: int = Humanoid.PARENTS[i]
		var q: Quaternion = _raw[FROM_MOCAP[i]]
		out[i] = (fix * q).normalized() if parent < 0 else (_raw[FROM_MOCAP[parent]].inverse() * q).normalized()
	return fix * hips


## Cross-fade a clip into the base pose. Missing clips are skipped.
func _mix(id: String, time: float, weight: float) -> void:
	if weight < 0.01 or _clip(id).is_empty():
		return
	var hips := _sample(id, time, _layer)
	for i in 17:
		_base[i] = _base[i].slerp(_layer[i], minf(weight, 1.0))
	_base_hips = _base_hips.lerp(hips, minf(weight, 1.0))


func _length(id: String) -> float:
	var entry := _clip(id)
	return 1.0 if entry.is_empty() else float(entry.clip.length)


func _event(id: String, names: Array, fallback: float) -> float:
	var entry := _clip(id)
	if not entry.is_empty():
		for key: String in names:
			if (entry.clip.events as Dictionary).has(key):
				return float(entry.clip.events[key])
	return fallback * _length(id)


## Humanoid takes rotations as (flex, yaw out, lift) degrees; this is the exact inverse of that.
func _put(bone: int, q: Quaternion) -> void:
	var e := q.get_euler() * (180.0 / PI)
	if bone >= 5:
		var side := -1.0 if bone < 11 else 1.0
		e = Vector3(e.x, -e.y * side, e.z * side)
	hero.add_rotation(bone, e)


## Which clips the moment calls for. Runs once a frame, before posing.
func _drive_captures(state: int, speed: float, velocity: Vector3, delta: float) -> void:
	var grounded := state == GROUND
	_ride_t += delta * (1.0 + _n(30.0, 0.35) * 0.35)
	var pushing := grounded and _push_p > 0.0 and _push > 0.3
	if pushing and not _was_pushing and speed < 3.5:
		_start_t = 0.0
	_was_pushing = pushing
	_start_t += delta
	var braking := grounded and (speed - _last_speed) / maxf(delta, 0.001) < -4.0 and speed > 0.3
	_last_speed = speed
	_stop = _ease(_stop, 1.0 if braking else 0.0, 7.0, delta)
	_stop_t = _stop_t + delta if braking else (0.0 if _stop < 0.05 else _stop_t)

	var steep := 1.0 - smoothstep(0.75, 0.97, _up.y)
	_duck = _ease(_duck, clampf(maxf(_crouch, steep * 0.6 + _speed_tuck), 0.0, 1.0) if grounded or state == MANUAL else 0.0, 9.0, delta)

	# the jump take is laid over load, pop, flight and touchdown
	var off := _event("skate_jump", ["takeoff", "pop", "jump"], 0.34)
	var land := _event("skate_jump", ["land", "touchdown"], 0.74)
	var apex := _event("skate_jump", ["apex", "peak"], (off + land) * 0.5 / _length("skate_jump"))
	var want := 0.0
	var at := _jump_t
	if state == AIR:
		if _air_clock <= delta * 1.5:
			_takeoff_vy = clampf(velocity.y, 3.0, 12.0)
		want = 1.0
		var k := clampf(velocity.y / _takeoff_vy, -1.0, 1.0)
		at = lerpf(off, apex, 1.0 - k) if k > 0.0 else lerpf(apex, land, -k)
	elif grounded and _land_t < 0.45:
		want = 1.0 - smoothstep(0.25, 0.45, _land_t)
		at = lerpf(land, _length("skate_jump"), _land_t / 0.45)
	elif grounded and _crouch > 0.05:
		want = smoothstep(0.05, 0.5, _crouch) * 0.75
		at = off * clampf(_crouch, 0.0, 1.0)
	_jump = _ease(_jump, want, 14.0, delta)
	_jump_t = at

	if _idle < 0.02:
		_idle_clock = 0.0
	elif _idle_clock == 0.0:
		var pool: PackedStringArray = []
		for id: String in ["idle_a", "idle_b", "idle_c", "idle_d"]:
			if not _clip(id).is_empty():
				pool.append(id)
		if not pool.is_empty():
			_idle_id = pool[_rng.randi() % pool.size()]
	if _idle >= 0.02:
		_idle_clock += delta

	var attacking := _num("attacking_t", 0.0) > 0.001
	if attacking and not _was_attacking:
		var moves: PackedStringArray = []
		for id: String in ["punch_a", "punch_b", "punch_c", "combo_a"]:
			if not _clip(id).is_empty():
				moves.append(id)
		_punch_id = moves[_rng.randi() % moves.size()] if not moves.is_empty() else ""
	_was_attacking = attacking


## Blend the capture layers into `_base` (parent-relative) for this frame.
func _build_base() -> void:
	# mirroring the whole set keeps the lead foot, the push leg and the look over the shoulder right
	var flip := "_m" if _side != _capture_side else ""
	_base_hips = _sample("skate_ride" + flip, _ride_t, _base)
	var lean := _lean * (1.0 - _air)
	# a mirrored "lean left" is a lean to the right
	_mix("skate_lean_" + ("r" if flip != "" else "l") + flip, _ride_t, smoothstep(0.05, 0.8, -lean))
	_mix("skate_lean_" + ("l" if flip != "" else "r") + flip, _ride_t, smoothstep(0.05, 0.8, lean))
	# the straight-line ride take is a third of a second long: drift through the real leans and a
	# little of the duck so no two stretches of road look alike
	_mix("skate_lean_l" + flip, _ride_t * 0.7, maxf(_n(31.0, 0.23), 0.0) * 0.55)
	_mix("skate_lean_r" + flip, _ride_t * 0.6 + 0.4, maxf(_n(32.0, 0.19), 0.0) * 0.55)
	_mix("skate_duck" + flip, 0.2 + _n(33.0, 0.3) * 0.15, maxf(_n(34.0, 0.27), 0.0) * 0.4)
	_mix("skate_duck" + flip, _ride_t, _duck * 0.9)
	# line the take's foot plant up with the moment the IK foot touches down
	_mix("skate_push" + flip, _event("skate_push", ["plant_l", "plant_r", "plant"], 0.2) + (_push_p - 0.2) * _length("skate_push"), _push)
	_mix("skate_start" + flip, _start_t, _window(_start_t, 0.0, 0.15, 0.8, 1.2) * _push)
	_mix("skate_stop" + flip, _stop_t, _stop)
	_mix("skate_jump" + flip, _jump_t, _jump)
	_mix(_idle_id, _idle_clock, _idle)


## Put the captured base on the (cleared) hero, easing across sudden changes of source.
func _apply_base(delta: float, changed: bool) -> void:
	_build_base()
	if changed:
		_iner_t = 0.0
		for i in 17:
			_offset[i] = (_shown[i] * _base[i].inverse()).normalized()
	_iner_t += delta
	var carry := 1.0 - smoothstep(0.0, 0.28, _iner_t)
	for i in 17:
		var q := _base[i]
		if i == 3 or i == 4:
			# aiming the head is the gaze code's job: keep only what the take's head does around it
			q = q.slerp((q * _ride_mean[i].inverse()).normalized(), 1.0 - _idle)
		if carry > 0.001:
			q = (Quaternion().slerp(_offset[i], carry) * q).normalized()
		_shown[i] = q
		_put(i, q)


## Trick poses replace the base; the captured breathing and wobble ride on top of them.
func _apply_micro(weight: float) -> void:
	if weight < 0.01:
		return
	var id := "skate_ride"
	_sample(id, _ride_t, _layer)
	for i in 17:
		if i < 8 or (i >= 11 and i < 14):
			var micro := (_layer[i] * _ride_mean[i].inverse()).normalized()
			_put(i, Quaternion().slerp(micro, minf(weight * 1.3, 1.3)))


## The chrome (left) arm throws a captured punch while the legs keep riding.
func _apply_punch(attack: float) -> bool:
	if _punch_id == "" or _clip(_punch_id).is_empty():
		return false
	var key := "__arm_" + _punch_id
	if not _clips.has(key):
		var travel := [0.0, 0.0]
		var length := _length(_punch_id)
		_sample(_punch_id, 0.0, _layer)
		var first: Array[Quaternion] = [_layer[5] * _layer[6], _layer[11] * _layer[12]]
		for n in range(1, 16):
			_sample(_punch_id, length * n / 16.0, _layer)
			travel[0] += first[0].angle_to(_layer[5] * _layer[6])
			travel[1] += first[1].angle_to(_layer[11] * _layer[12])
		_clips[key] = {"mirror": travel[1] > travel[0]}
	var id := _punch_id + "_m" if _clips[key].mirror and not _clip(_punch_id + "_m").is_empty() else _punch_id
	var hit := _event(_punch_id, ["hit", "impact"], 0.5)
	_sample(id, hit + (attack - 0.5) * 0.8, _layer)
	var weight := _window(attack, 0.0, 0.18, 0.78, 1.0)
	var reach := _window(attack, 0.2, 0.45, 0.65, 0.95)
	for i: int in [1, 2, 5, 6, 7]:
		var share := weight if i >= 5 else weight * 0.7
		var now := hero_target(i)
		_put(i, (Quaternion().slerp(_layer[i] * now.inverse(), share)).normalized())
	# wind the shoulders back, then throw them down the travel line so the hit reads from behind
	var twist := (20.0 * reach - 24.0 * _window(attack, 0.0, 0.15, 0.2, 0.4)) * _side
	hero.add_rotation(1, Vector3(-6.0 * reach, twist * 0.5, 0))
	hero.add_rotation(2, Vector3(-6.0 * reach, twist * 0.5, 0))
	_arm(true, 12.0 * reach, 14.0 * reach, 46.0 * reach, -20.0 * reach)
	return true


## What this frame has asked of a bone so far (base only; used to steer overlays toward a capture).
func hero_target(bone: int) -> Quaternion:
	return _shown[bone]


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


## A visible squash on touchdown that recovers in about 0.35 s; untidy landings wobble afterwards.
func _on_landed(impact: float) -> void:
	_impact = impact
	_land_t = 0.0
	_land_amp = clampf(0.4 + impact / 14.0, 0.4, 1.0)
	_bob_vel -= 0.3 + minf(impact, 15.0) * 0.08
	if _air_dirty or skater.get("sketchy") == true:
		_wobble_t = 0.0
	_air_dirty = false
	_acid = false
	if _is_wet(skater.global_position):
		splash.emit(skater.global_position, impact)


func _is_wet(at: Vector3) -> bool:
	var city: Variant = _game.get("city") if _game else null
	if city is Object and is_instance_valid(city) and (city as Object).has_method("is_water"):
		return (city as Object).call("is_water", at)
	# the shallow strip down the middle of The Cut
	return at.y < -4.6 and absf(at.x + 125.0) < 3.0


func _on_trick(trick_name: String) -> void:
	var t := trick_name.to_lower()
	if t.contains("acid"):
		_acid = true
	if t.contains("nose manual"):
		_nose_trick = true
	elif t == "manual":
		_nose_trick = false


func _on_banked(total: int, _line: String) -> void:
	if total >= 3000:
		_cheer_pending = 4.0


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
	_events(state, speed, velocity, delta)
	if _captured:
		_drive_captures(state, speed, velocity, delta)

	# --- board
	var flip_kind := _str("flip_kind")
	var flip_t := _num("flip_t", 0.0)
	var flipping := flip_kind != "" and state == AIR
	# doubles run past 1: stay clear of the board until it is over
	# on a double, flip_t wraps once per turn; _flip_p (when there is one) runs 0..1 over the whole trick
	var whole := _num("_flip_p", flip_t)
	var free := _window(whole, 0.0, 0.14, 0.78, 0.98) if flipping and whole <= 1.0 else (0.8 if flipping else 0.0)
	_pop_t += delta
	var pop := _window(_pop_t, 0.0, 0.08, 0.09, 0.36) if _pop_t < 0.4 else 0.0

	_grab_time = _grab_time + delta if _grab > 0.05 else 0.0
	# tweak: the board keeps being pushed out for a beat after the hand arrives
	var bone := _grab * (0.55 + 0.45 * smoothstep(0.08, 0.34, _grab_time) + 0.06 * sin(_grab_time * 7.0) + (0.4 if _str("grab_kind").contains("tweak") else 0.0))
	var move: Vector3 = _grab_data.move
	var turn: Vector3 = _grab_data.turn
	# the rail line is the top of the tube: trucks sit on it, and a slide rests on the deck itself
	var on := _str("grind_kind")
	var on_deck := on.contains("slide") or on == "payday" or on == "rock" or on == "disaster" or on.contains("natas")
	var sit := _grind * (0.092 if on_deck else 0.027)
	var lift := -sit + _air * (0.03 + sin(_air_clock * 7.5) * 0.045) + _tuck * 0.17 - _reach * 0.04 + bone * move.y - free * 0.17
	var pitch := pop * deg_to_rad(36.0) + _manual * _manual_dir * deg_to_rad(15.0) + _grind * _grind_pitch + bone * deg_to_rad(turn.x)
	var style: Dictionary = STYLES[_style]
	var tweak: Vector3 = (style.board as Vector3) * (_air * (1.0 - _grab) * (0.0 if flipping else 1.0))
	pitch += deg_to_rad(tweak.x)
	# chatter from the road
	var buzz := clampf(speed / 14.0, 0.0, 1.0) * (1.0 - _air) * (1.0 - _grind * 0.5)
	pitch += _n(11.0, 9.0) * 0.022 * buzz
	var pivot := Vector3(0, 0.02, TAIL_PIVOT.z)
	if pop < 0.01:
		pivot = Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z * (1.0 if pitch >= 0.0 else -1.0))
	# the wheels stay planted while the rig banks over them; only the deck tilts on its trucks
	var bank := _bank_angle()
	var wobble_yaw := sin(_time * 19.0) * 0.14 * _window(_wobble_t, 0.0, 0.08, 0.4, 0.75)
	var tilt := Basis(Vector3.UP, bone * deg_to_rad(turn.y) * s + deg_to_rad(tweak.y) * s + wobble_yaw) * Basis(Vector3.RIGHT, pitch) \
		* Basis(Vector3.BACK, bank * 0.85 + bone * deg_to_rad(turn.z) * s + deg_to_rad(tweak.z) * s)
	var deck_roll := (-_lean * 0.26 + _n(12.0, 7.0) * 0.02 * buzz) * (1.0 - _air) * (1.0 - _wall)
	var center := Vector3(0, Board.DECK_Y, 0)
	var origin := pivot + tilt * (center - pivot) + Vector3(s * bone * move.x, lift, bone * move.z)
	var board_tf := Transform3D(tilt, origin) # deck centre in stance space
	var spin := Basis.IDENTITY
	if flipping:
		var axis := _vec("flip_axis", Vector3.BACK)
		if axis.length_squared() < 0.01:
			axis = Vector3.BACK
		spin = Basis(axis.normalized(), maxf(flip_t, 0.0) * TAU)
	var shown := Transform3D(board_tf.basis * spin, board_tf.origin) * Transform3D(Basis.IDENTITY, -center)

	_update_bail(state, velocity, delta)
	if _bail > 0.001:
		shown = shown.interpolate_with(_board_fly, _bail)
	board.transform = shown
	board.set_deck_roll(deck_roll)
	# feet ride the tilted deck, so the ankles roll with every carve
	board_tf.basis = board_tf.basis * Basis(Vector3.BACK, deck_roll)
	board.roll(speed if state != BAIL else 0.0, delta)

	_pose_hero(delta, state, s, board_tf, free, pop, flip_t if flipping else 0.0)


static func _smooth_pulse(t: float, peak: float, end: float) -> float:
	return smoothstep(0.0, peak, t) * (1.0 - smoothstep(peak, end, t))


## Layered noise, roughly -1..1.
func _n(channel: float, rate: float) -> float:
	return clampf(_noise.get_noise_2d(_time * rate, channel * 17.3) * 1.9, -1.0, 1.0)


func _bank_angle() -> float:
	return _lean * (0.3 + 0.16 * _fast + 0.18 * clampf(-_lean * _side, 0.0, 1.0)) * (1.0 - _air)


## Things that happen once: take-offs, bumps, gestures, glances, what the eyes settle on.
func _events(state: int, speed: float, velocity: Vector3, delta: float) -> void:
	var grounded := state == GROUND or state == MANUAL
	var pos := skater.global_position
	var flipping := _str("flip_kind") != "" and state == AIR
	if state == AIR:
		if _air_clock == 0.0:
			# a fresh way of flying every time
			_style = (_style + _rng.randi_range(1, STYLES.size() - 1)) % STYLES.size()
			_jitter = Vector3(_rng.randf_range(-16.0, 16.0), _rng.randf_range(-16.0, 16.0), _rng.randf_range(-0.05, 0.06))
			_takeoff_y = pos.y
		_air_clock += delta
		var nose := -skater.global_basis.z
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		var off := 0.0
		if flat.length() > 2.0:
			off = rad_to_deg(flat.angle_to(Vector3(nose.x, 0.0, nose.z)))
			off = minf(off, 180.0 - off)
		_air_dirty = _str("grab_kind") != "" or flipping or off > 32.0
		if flipping and not _was_flipping:
			_late = _air_clock > 0.4
	else:
		_air_clock = 0.0
		_late = false
	_was_flipping = flipping

	# seams and kerbs: the knees take a knock
	if grounded and speed > 2.0:
		_seam_left -= speed * delta
		if _seam_left <= 0.0:
			_seam_left = _rng.randf_range(2.5, 6.5)
			_jolt = 1.0
			_bob_vel -= 0.22 * clampf(speed / 10.0, 0.3, 1.2)
	_jolt = maxf(0.0, _jolt - delta * 7.0)
	_wobble_t += delta

	_cheer_pending = maxf(0.0, _cheer_pending - delta)
	var cruising := state == GROUND and speed > 2.5 and _num("crouch", 0.0) < 0.15 and _num("attacking_t", 0.0) == 0.0 and _push < 0.3
	if _gesture != "":
		_gesture_t += delta
		if _gesture_t > 1.35 or state == BAIL or state == AIR:
			_gesture = ""
	elif _cheer_pending > 0.0 and cruising:
		var pick := GESTURES[_rng.randi() % GESTURES.size()]
		play_gesture(pick)
		_cheer_pending = 0.0

	var heat: float = _game.get("heat") if _game else 0.0
	_lookback_t = maxf(0.0, _lookback_t - delta)
	if heat >= 1.0 and cruising and _gesture == "":
		_lookback_wait -= delta
		if _lookback_wait <= 0.0:
			_lookback_t = 1.3
			_lookback_wait = _rng.randf_range(3.5, 6.0)

	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.25
		_find_interest(state, speed, velocity)
	_aim_w = _ease(_aim_w, 1.0 if _aim_on else 0.0, 6.0, delta)


## Start one of the celebration gestures: fist, brush or point.
func play_gesture(gesture: String) -> void:
	_gesture = gesture
	_gesture_t = 0.0


## The nearest character ahead, else the rail he is closing on.
func _find_interest(state: int, speed: float, velocity: Vector3) -> void:
	_aim_on = false
	if not is_inside_tree() or state == BAIL or speed < 2.0:
		return
	var pos := skater.global_position
	var ahead := velocity.normalized()
	_query.transform = Transform3D(Basis.IDENTITY, pos)
	var best := 1e9
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(_query, 8):
		var body := hit.collider as Node3D
		if body == null:
			continue
		var to := body.global_position - pos
		var d := to.length()
		if d < best and d > 1.0 and to.dot(ahead) > 0.2 * d:
			best = d
			_aim = body.global_position + Vector3.UP * 1.4
			_aim_on = true
	if _aim_on or state == GRIND:
		return
	var city: Variant = _game.get("city") if _game else null
	if city is Object and is_instance_valid(city) and (city as Object).has_method("find_rail"):
		var found: Dictionary = (city as Object).call("find_rail", pos + velocity * 0.6, velocity, 4.0)
		if not found.is_empty():
			_aim = found.point
			_aim_on = (_aim - pos).dot(ahead) > 1.0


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
	_flow = _ease(_flow, _num("flow", 0.0), 3.0, delta)
	_fast = _ease(_fast, smoothstep(7.5, 15.0, speed), 3.0, delta)
	_tuck = _ease(_tuck, _air * (1.0 - smoothstep(2.5, 8.5, absf(velocity.y))), 10.0, delta)
	_reach = _ease(_reach, smoothstep(3.0, 9.0, -velocity.y) if state == AIR and grab_kind == "" else 0.0, 10.0, delta)
	_still = _still + delta if grounded and speed < 0.4 and _num("crouch", 0.0) < 0.1 and not pushing else 0.0
	_idle = _ease(_idle, smoothstep(0.5, 1.4, _still), 9.0 if _still == 0.0 else 4.0, delta)
	_flip_arms = _ease(_flip_arms, 1.0 if _str("flip_kind") != "" and state == AIR else 0.0, 14.0, delta)

	var held := _str("grind_kind")
	var stalled := held.contains("lip") or held.contains("stall") or held.contains("natas") or held == "rock" or held == "disaster"
	_lip = _ease(_lip, 1.0 if state == GRIND and stalled else 0.0, 10.0, delta)
	var quiet := 1.0 - smoothstep(0.2, 0.5, absf(_raw_lean))
	_speed_tuck = _ease(_speed_tuck, smoothstep(11.6, 12.8, speed) * quiet if state == GROUND and not pushing and _num("crouch", 0.0) < 0.3 else 0.0, 5.0, delta)
	var pitch := 0.0
	if state == GRIND:
		var kind := _str("grind_kind")
		if kind.contains("nose_stall") or kind.contains("nose stall"):
			pitch = -0.32
		elif kind.contains("tail_stall") or kind.contains("lip"):
			pitch = 0.32
		elif kind == "rock":
			pitch = 0.16
		elif kind.contains("nose"):
			pitch = -0.24
		elif kind == "5-0":
			pitch = 0.24
		elif kind == "smith" or kind == "feeble":
			pitch = 0.17
	_grind_pitch = _ease(_grind_pitch, pitch, 12.0, delta)
	if state == MANUAL:
		var nose: bool = (_str("manual_kind") + _str("grind_kind")).contains("nose") or skater.get("nose_manual") == true or _nose_trick
		_manual_dir = -1.0 if nose else 1.0

	if state == AIR and _prev_state != AIR and velocity.y > 1.5 and _pop_t > 0.4 and not skater.has_signal("ollied"):
		_pop_t = 0.0
	if state == GRIND and _prev_state != GRIND:
		_bob_vel -= 1.7 # the trucks bite the rail
	_prev_state = state

	var spin := _num("spin_deg", 0.0)
	var rate := (spin - _prev_spin) / delta if state == AIR else 0.0
	_prev_spin = spin
	_spin_rate = _ease(_spin_rate, clampf(rate, -720.0, 720.0), 9.0, delta)


## Vector3.slerp complains about its own axis when the two are nearly parallel, so rotate by hand.
static func _turn_toward(from: Vector3, to: Vector3, weight: float) -> Vector3:
	var a := from.normalized()
	var b := to.normalized()
	var axis := a.cross(b)
	if axis.length_squared() < 0.000001:
		if a.dot(b) > 0.0:
			return b
		axis = a.cross(Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP)
	return a.rotated(axis.normalized(), a.angle_to(b) * weight).normalized()


func _align(state: int, velocity: Vector3, delta: float) -> void:
	var tf := skater.global_transform
	if skater.is_inside_tree() and skater.is_physics_interpolated_and_enabled():
		tf = skater.get_global_transform_interpolated()
	var pos := tf.origin
	var snap := _first or pos.distance_squared_to(_last_pos) > 25.0
	_last_pos = pos
	var up := _vec("up_normal", Vector3.UP).normalized()
	_up = up if snap else _turn_toward(_up, up, 1.0 - exp(-(5.0 if state == AIR else 16.0) * delta))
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
	basis_now = basis_now * Basis(Vector3.BACK, -_bank_angle())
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
	_remount_t += delta
	if state != BAIL:
		if _bail_t > 0.0:
			_remount_t = 0.0
		_bail = maxf(0.0, _ease(_bail, 0.0, 9.0, delta) - delta * 0.2)
		_bail_t = 0.0
		return
	if _bail_t == 0.0:
		var way: String = ["back", "front", "side"][_rng.randi() % 3]
		_fall_id = "fall_" + way
		_getup_id = "getup_front" if way == "front" else "getup_back"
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
		_board_fly.basis = Basis(_board_fly.basis.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), 0.5))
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
	var cap := 1.0 if _captured else 0.0
	var velocity_now := _vec("velocity", Vector3.ZERO)
	var speed_now := _num("speed", 0.0)
	var poses := _mirrored if s < 0.0 else _poses
	var front_left := s > 0.0
	var front_hand := Humanoid.ARM_L if front_left else Humanoid.ARM_R
	var back_hand := Humanoid.ARM_R if front_left else Humanoid.ARM_L
	var front_leg := Humanoid.LEG_L if front_left else Humanoid.LEG_R

	var squash := clampf(-_bob / 0.22, 0.0, 1.0) * (1.0 - _air)
	var rebound := clampf(_bob / 0.1, 0.0, 1.0) * (1.0 - _air)
	var throw := _window(_pop_t, 0.0, 0.1, 0.22, 0.55) if _pop_t < 0.6 else 0.0
	var wind := smoothstep(0.02, 0.3, _crouch) * (1.0 - _air) * (1.0 - 0.6 * cap)
	var grind_kind := _str("grind_kind") if state == GRIND else ""

	# --- where the body stands
	var open := lerpf(BODY_YAW, 62.0, _crouch)
	if _captured:
		open = lerpf(open, 14.0, _push) # pushing squares the hips to travel
	open = lerpf(open, 30.0, _push)
	open = lerpf(open, 46.0, _skitch)
	open = lerpf(open, 46.0, _idle)
	var yaw := -deg_to_rad(open) * _side
	var hero_tf := Transform3D(Basis(Vector3.UP, yaw), Vector3(0, Board.DECK_Y + _air * 0.03 + pop * 0.06, 0))

	var depth := 0.13 + 0.42 * sqrt(_crouch) + 0.09 * _fast * (1.0 - _idle) + 0.05 * _air + 0.12 * _tuck - 0.07 * _reach \
		+ (0.08 - float(_grab_data.get("rise", 0.0))) * _grab + 0.24 * _grind * (1.0 - _lip * 0.5) + 0.22 * _skitch + 0.1 * _wall + 0.09 * _push + 0.03 * _manual \
		+ 0.06 * absf(_lean) - 0.09 * _idle - 0.1 * throw - _bob * (1.0 if _bob < 0.0 else 1.7) \
		+ 0.24 * sin(clampf(_push_p / 0.85, 0.0, 1.0) * PI) * _push + 0.22 * _speed_tuck + 0.16 * _lip
	# landing: down fast, back up inside 0.35 s, a small overshoot after
	var press := _land_amp * (smoothstep(0.0, 0.06, _land_t) * (1.0 - smoothstep(0.1, 0.4, _land_t)))
	var bounce := _land_amp * _window(_land_t, 0.3, 0.4, 0.42, 0.58)
	depth += 0.3 * press - 0.07 * bounce
	# the air posture chosen for this jump, and what kind of jump it turned into
	var style: Dictionary = STYLES[_style]
	var styled := _air * (1.0 - _grab) * (1.0 - _flip_arms * 0.6) * (1.0 - clampf(absf(_spin_rate) / 300.0, 0.0, 1.0))
	var tall := styled * smoothstep(1.5, 2.6, _num("air_height", 0.0))
	var falling := styled * smoothstep(0.5, 1.5, _takeoff_y - skater.global_position.y)
	var flat_speed := Vector2(velocity_now.x, velocity_now.z).length()
	var gap := styled * smoothstep(11.5, 15.0, flat_speed) * smoothstep(0.4, 0.75, _air_clock) * (1.0 - falling)
	var vert := styled * (1.0 if skater.get("vert") == true else 0.0)
	var acid := _air if _acid or skater.get("acid_drop") == true else 0.0
	depth += sin(_air_clock * 7.5 + _jitter.y) * 0.07 * styled
	depth += (float(style.tuck) + _jitter.z) * styled - 0.1 * tall * (1.0 - _tuck) + 0.1 * vert + 0.14 * acid
	# micro motion: nothing on a moving board is ever quite still
	var life := (0.45 + clampf(speed_now / 11.0, 0.0, 1.0)) * (1.0 - _bail) * (1.0 - _grab * 0.7)
	depth += (_n(1.0, 1.7) * 0.04 + sin(_time * 2.6) * 0.028) * life * (1.0 - _air) * (1.0 - _grind * 0.5) + _jolt * 0.035
	depth += 0.028 * _flow * (1.0 - _idle)
	if _captured:
		# the take supplies the stance height; state extras sit on top of it, scaled down
		depth = 0.09 + clampf(-_base_hips.y, 0.0, 0.42) * 0.9 + (depth - 0.13) * 0.6
	depth = clampf(depth, 0.02, 0.63) * hero.height / 1.8
	var breathe := sin(_time * 2.3) * 0.006 + sin(_time * 1.7) * 0.01 * _idle
	var balancing := maxf(_grind, _manual)
	# weight over the rail: toward the nose on a nosegrind, back over the tail on a 5-0
	var drive := smoothstep(0.18, 0.66, _push_p) * (1.0 - smoothstep(0.7, 1.0, _push_p))
	var along := 0.1 * _manual * _manual_dir + (-0.13 + 0.2 * drive) * _push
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
	shift += Vector3(_n(2.0, 0.9) * 0.045, 0.0, _n(3.0, 0.7) * 0.055) * life * (1.0 - cap)

	# --- upper body
	hero.clear_target()
	if _captured:
		_apply_base(delta, state != _posed_state)
	else:
		hero.add_pose(Poses.IDLE, 1.0)
		hero.add_pose(poses.ride, 1.0 - _idle * 0.9)
		hero.add_pose(poses.push, _push)
		hero.add_pose(poses.air, _air)
	_posed_state = state
	hero.add_pose(poses.grab, _grab)
	hero.add_pose(poses.grind, _grind)
	hero.add_pose(poses.manual, _manual)
	hero.add_pose(poses.wallride, _wall)
	hero.add_pose(poses.skitch, _skitch)
	if _captured:
		_apply_micro(maxf(_grab, maxf(_grind, maxf(_manual, maxf(_wall, _skitch)))))

	# fold: crouch, speed tuck, landing squash; unfold on the pop and the rebound
	var fold := 14.0 * _crouch + 4.0 * _fast * (1.0 - _idle) * (1.0 - _air) + 40.0 * squash - 14.0 * throw - 10.0 * rebound
	hero.add_rotation(1, Vector3(-fold * 0.7, 0, 0))
	hero.add_rotation(2, Vector3(-fold * 0.4, 0, 0))
	hero.add_rotation(4, Vector3(fold * 0.6, 0, 0))

	var sway := (sin(_time * 2.1) * 3.0 + sin(_time * 3.7) * 2.0) * (1.0 - _idle) * (1.0 - cap)
	var wobble := _balance * 46.0 * balancing + sin(_time * 8.5) * 5.0 * _grind
	_arm(true, 0, 0, sway + wobble - _bob * 90.0 * (1.0 - _air))
	_arm(false, 0, 0, -sway - wobble - _bob * 90.0 * (1.0 - _air))
	hero.add_rotation(1, Vector3(0, 0, -wobble * 0.3))
	if _grind > 0.01:
		var g := _grind * (1.0 - _lip)
		var wave := sin(_time * 4.1) + 0.5 * sin(_time * 7.3 + 1.0)
		var wave2 := sin(_time * 3.2 + 2.0) + 0.5 * sin(_time * 6.1)
		# chest turned against the hips, shoulders tipping against the balance needle
		var coil := (34.0 + wave2 * 6.0) * _side * g
		hero.add_rotation(1, Vector3(-10.0 * g, coil * 0.45, (-_balance * 20.0 + wave * 5.0) * g))
		hero.add_rotation(2, Vector3(-4.0 * g, coil * 0.55, (-_balance * 16.0 + wave2 * 5.0) * g))
		# one arm reaches low and forward, the other high and behind: they trade as he balances
		var trade := clampf(_balance * 1.6 + wave * 0.45, -1.0, 1.0)
		_arm(front_left, (34.0 + trade * 26.0) * g, (-10.0 + wave2 * 16.0) * s * g, (4.0 + trade * 52.0) * g, (38.0 - trade * 22.0) * g)
		_arm(not front_left, (-30.0 + wave2 * 20.0) * g, (-24.0 - wave * 14.0) * s * g, (22.0 - trade * 46.0) * g, (44.0 + trade * 20.0) * g)
		hero.add_rotation(4, Vector3(0, -coil * 0.6, (_balance * 14.0) * g))

	# anticipation: arms draw back and down while loading, then fly up with the pop
	# (yaw +left/-right swings the arms into the plane the chase camera sees)
	_arm(true, -40.0 * wind, 34.0 * wind, 22.0 * wind, 30.0 * wind)
	_arm(false, -55.0 * wind, -20.0 * wind, 24.0 * wind, 26.0 * wind)
	_arm(true, 62.0 * throw, 0, 62.0 * throw, -10.0 * throw)
	_arm(false, 26.0 * throw, 0, 72.0 * throw, -10.0 * throw)
	# legs reaching, arms floating out to steady the fall
	_arm(true, 12.0 * _reach, 0, 22.0 * _reach)
	_arm(false, -12.0 * _reach, 0, 30.0 * _reach)
	# touchdown: hands drop toward the deck, then float back up through the bounce
	hero.add_rotation(1, Vector3(-34.0 * press, 0, 0))
	hero.add_rotation(2, Vector3(-16.0 * press, 0, 0))
	hero.add_rotation(4, Vector3(24.0 * press, 0, 0))
	_arm(true, 38.0 * press, 34.0 * s * press, -34.0 * press + 36.0 * bounce, -20.0 * press)
	_arm(false, 30.0 * press, -34.0 * s * press, -34.0 * press + 36.0 * bounce, -20.0 * press)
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
	var carve := _lean * s * (1.0 - _air) * (1.0 - 0.7 * cap)
	var toeside := maxf(carve, 0.0)
	var heel := maxf(-carve, 0.0)
	hero.add_rotation(1, Vector3(4.0 * toeside + 17.0 * heel, 0, 0))
	hero.add_rotation(2, Vector3(6.0 * toeside + 9.0 * heel, 0, 0))
	_arm(front_left, 46.0 * toeside + 62.0 * heel, 34.0 * toeside - 20.0 * heel, 72.0 * toeside + 30.0 * heel)
	_arm(not front_left, 24.0 * toeside + 48.0 * heel, -46.0 * toeside, 42.0 * toeside + 34.0 * heel)

	if _captured:
		# the take's arms hang close; open them a little and let them float out of step
		var loose := (1.0 - _idle) * (1.0 - _grab) * (1.0 - _grind) * (1.0 - _bail) * (0.4 + 0.6 * (1.0 - _air))
		_arm(true, 8.0 + _n(35.0, 0.6) * 14.0, _n(36.0, 0.4) * 10.0, (17.0 + _n(37.0, 0.5) * 11.0) * loose, 6.0)
		_arm(false, 2.0 + _n(38.0, 0.55) * 14.0, _n(39.0, 0.35) * 10.0, (13.0 + _n(40.0, 0.45) * 11.0) * loose, 4.0)
		hero.add_rotation(1, Vector3(-4.0 + _n(41.0, 0.33) * 5.0, _n(42.0, 0.27) * 7.0, _n(43.0, 0.41) * 4.0) * loose)

	if _push > 0.01 and not _captured:
		# the arm opposite the driving leg swings through, big enough to read from behind
		var swing := sin((_push_p - 0.2) * TAU) * _push
		_arm(front_left, 70.0 * swing, 26.0 * s * swing, 30.0 * absf(swing), 25.0 * maxf(swing, 0.0))
		_arm(not front_left, -68.0 * swing, 26.0 * s * swing, 34.0 * maxf(swing, 0.0), 0.0)
		hero.add_rotation(1, Vector3(-18.0 * sin(clampf(_push_p / 0.7, 0.0, 1.0) * PI) * _push, 0, 0))
		hero.add_rotation(2, Vector3(0, 12.0 * swing * s, 0))

	var held := (1.0 - _air) * (1.0 - _idle) * (1.0 - _push) * (1.0 - _speed_tuck) * (1.0 - _grab) * (1.0 - cap)
	_arm(front_left, 0.0, 24.0 * s * held, 10.0 * held)
	_arm(not front_left, 0.0, -24.0 * s * held, 10.0 * held)
	hero.add_rotation(1, Vector3(-4.0 * _flow * (1.0 - _idle) * (1.0 - _air), 0, 0))
	_arm(true, 0, 10.0 * s * _flow * held, 6.0 * _flow * held)
	_arm(false, 0, -10.0 * s * _flow * held, 6.0 * _flow * held)
	_life(life * (1.7 + 0.2 * _flow) * (1.0 - 0.5 * cap), speed_now)
	_beats(styled * (1.0 - tall * 0.5) * (1.0 - vert) * (1.0 - acid) * (1.0 - 0.35 * cap), s, front_left)
	_air_styles(style, styled * (1.0 - 0.45 * cap), tall, falling, gap, vert, acid, s, front_left)
	_tricks_extra(front_left, s, balancing)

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

	if _idle > 0.01 and not _captured:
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
	look = clampf(look - _lean * 16.0, -100.0, 100.0)
	var nod := 0.0
	if _aim_w > 0.01:
		var to := hero_tf.affine_inverse() * _stance.to_local(_aim) - hero.bone_position("head")
		var yaw_to := rad_to_deg(atan2(-to.x, -to.z))
		if absf(wrapf(yaw_to - counter, -180.0, 180.0)) < 125.0:
			look = lerpf(look, clampf(wrapf(yaw_to - counter, -180.0, 180.0), -100.0, 100.0), 0.75 * _aim_w)
			nod = clampf(rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())), -30.0, 20.0) * _aim_w
	var back_glance := _window(1.3 - _lookback_t, 0.0, 0.25, 0.95, 1.3) if _lookback_t > 0.0 else 0.0
	if back_glance > 0.0:
		var behind := clampf(wrapf(travel + 180.0 - rad_to_deg(yaw) - counter, -180.0, 180.0), -125.0, 125.0)
		look = lerpf(look, behind, back_glance)
		hero.add_rotation(2, Vector3(0, behind * 0.34 * back_glance, 0))
		_arm(front_left, 20.0 * back_glance, 30.0 * s * back_glance, 24.0 * back_glance)
	look = look * (1.0 - _idle) + _n(4.0, 0.8) * 7.0
	hero.add_rotation(4, Vector3(nod + _n(5.0, 1.1) * 4.0, 0, 0))
	hero.add_rotation(2, Vector3(0, look * 0.1, 0))
	hero.add_rotation(3, Vector3(0, look * 0.34, 0))
	hero.add_rotation(4, Vector3(-4.0 * _crouch, look * 0.46, 0))

	var attack := _num("attacking_t", 0.0)
	if attack > 0.001 and attack < 0.999:
		if not (_captured and _apply_punch(attack)):
			hero.apply_track(Poses.ATTACK, attack)
	# captured motion carries its own follow-through: springs stay out of its way
	hero.quickness = 3.0 if attack > 0.001 else (2.4 if _captured else (1.9 if _pop_t < 0.3 or wind > 0.5 else 1.35))
	hero.damping = 0.85 if _captured else 0.55

	# on a wall the board lies flat against it but the body still fights gravity: tip up about the board
	if _wall > 0.01:
		var sky := Vector3.UP * global_basis
		var axis := Vector3.UP.cross(sky)
		if axis.length_squared() > 0.001:
			var tip := Basis(axis.normalized(), Vector3.UP.angle_to(sky) * 0.55 * _wall)
			var deck := Vector3(0, Board.DECK_Y, 0)
			hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf

	if _captured:
		var sway_at := _base_hips - _ride_hips
		shift += hero_tf.basis * Vector3(clampf(sway_at.x, -0.12, 0.12), 0.0, clampf(sway_at.z, -0.12, 0.12)) * (1.0 - _idle)

	var inv := hero_tf.affine_inverse()
	hero.add_hips(inv.basis * shift)

	# --- feet on the bolts
	var tilt := board_tf.basis
	var up := tilt.y
	var sole_tilt := Basis(tilt.get_rotation_quaternion().slerp(Quaternion(), 0.5 * _grab))
	var spinning := _num("body_varial_t", 0.0)
	if spinning > 0.0:
		_varial = clampf(spinning, 0.0, 1.0) * TAU * (-1.0 if _str("_flip_name").begins_with("backside") else 1.0)
	else:
		_varial = lerp_angle(_varial, 0.0, 1.0 - exp(-16.0 * delta))
		if absf(_varial) < 0.01:
			_varial = 0.0
	var varial := _varial + deg_to_rad(_num("body_spin_deg", 0.0))
	var body_turn := Basis(Vector3.UP, -varial)
	var varial_lift := absf(sin(varial)) * 0.2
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
				sole += Vector3(signf(axis.z + 0.01) * 0.2 * s, 0.02, -0.17) * flick * absf(axis.z) * (1.6 if _late else 1.0)
			else:
				sole += Vector3(-0.2 * s, -0.02, 0.12) * flick * absf(axis.y)
		if not front and _idle > 0.01:
			# standing still: the back foot rests on the ground beside the board
			var rest := Vector3(0.21 * s, 0.0, 0.2)
			var step_off := smoothstep(0.25, 1.0, _idle)
			sole = sole.lerp(rest, step_off) + Vector3.UP * sin(step_off * PI) * 0.09
		if not front and _push > 0.01:
			sole = sole.lerp(_push_foot(sole, s), _push)
		if varial != 0.0:
			# the body turns over the board: feet come off, swing round and set back down
			sole = board_tf.origin + body_turn * (sole - board_tf.origin) + Vector3.UP * varial_lift
			foot_basis = body_turn * foot_basis
		if _remount_t < 0.6 and _bail < 0.6:
			# one foot, then the other, lifted from beside the deck onto the bolts
			var k := smoothstep(0.0 if front else 0.22, 0.3 if front else 0.55, _remount_t)
			var beside := Vector3(0.24 * s, 0.0, z * 1.2)
			sole = beside.lerp(sole, k) + Vector3.UP * sin(k * PI) * 0.14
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
	_gesture_hands(s)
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
		if _captured and state == BAIL and not _clip(_fall_id).is_empty():
			hero_tf = hero_tf.interpolate_with(_hero_fly, _bail)
			hero_tf = _captured_fall(hero_tf, yaw)
		else:
			hero_tf = hero_tf.interpolate_with(_hero_fly, _bail)

	if varial != 0.0:
		hero_tf = Transform3D(body_turn, Vector3.ZERO) * hero_tf
	hero.transform = hero_tf
	hero.solve(delta)


## Shoulders roll, hands flutter, elbows never lock.
func _life(life: float, speed: float) -> void:
	var rate := 1.1 + clampf(speed / 8.0, 0.0, 1.4)
	hero.add_rotation(1, Vector3(_n(6.0, rate) * 7.0, _n(7.0, rate * 0.7) * 11.0, _n(8.0, rate) * 8.0) * life)
	hero.add_rotation(2, Vector3(_n(9.0, rate * 1.3) * 6.0, _n(10.0, rate) * 12.0, _n(13.0, rate * 0.9) * 8.0) * life)
	# an easy pumping sway: the arms trade places while the knees give
	var pump := sin(_time * 2.6 + _n(14.0, 0.3) * 2.0)
	for i in 2:
		var c := 20.0 + i * 10.0
		var opposite := 1.0 if i == 0 else -1.0
		_arm(i == 0, (_n(c, rate) * 24.0 + pump * 12.0 * opposite) * life, (_n(c + 1.0, rate * 0.8) * 20.0) * life,
			(_n(c + 2.0, rate * 1.2) * 24.0 + pump * 9.0 * opposite) * life, _n(c + 3.0, rate * 1.5) * 30.0 * life)
		var hand := 7 if i == 0 else 13
		hero.add_rotation(hand, Vector3(_n(c + 4.0, 3.4) * 34.0, _n(c + 5.0, 2.6) * 22.0, _n(c + 6.0, 4.1) * 30.0) * life)
	var breath := sin(_time * 2.8)
	var roll := (1.0 - _air) * (1.0 - _grind) * life
	hero.add_rotation(2, Vector3(breath * 5.0 * roll, cos(_time * 1.4) * 6.0 * roll, sin(_time * 1.4) * 6.0 * roll))
	_arm(true, breath * 9.0 * roll, 0, breath * 7.0 * roll)
	_arm(false, -breath * 9.0 * roll, 0, breath * 7.0 * roll)
	# the tucked speed stance: chest to knees, one hand forward, the other behind the back
	if _speed_tuck > 0.01:
		var w := _speed_tuck
		var lead := _side > 0.0
		hero.add_rotation(1, Vector3(-30.0 * w, 0, 0))
		hero.add_rotation(2, Vector3(-14.0 * w, 0, 0))
		hero.add_rotation(4, Vector3(34.0 * w, 0, 0))
		_arm(lead, 70.0 * w, -18.0 * _side * w, -28.0 * w, 26.0 * w)
		_arm(not lead, -62.0 * w, 20.0 * _side * w, -26.0 * w, 50.0 * w)


func _beats(weight: float, s: float, front_left: bool) -> void:
	if weight < 0.01:
		return
	var up := smoothstep(0.6, 4.5, _vy)
	var down := smoothstep(0.8, 5.5, -_vy)
	var mix := [up, maxf(0.0, 1.0 - up - down), down]
	# every other style mirrors the twist, and no two jumps hit the same numbers
	var hand := s * (1.0 if _style % 2 == 0 else -1.0)
	for k in 3:
		var w: float = weight * float(mix[k])
		if w < 0.01:
			continue
		var beat: Dictionary = BEATS[(k + (_style / 3)) % 3 if k < 2 else 2]
		var twist := (float(beat.twist) + _jitter.x * 0.5) * hand
		hero.add_rotation(1, Vector3(float(beat.pitch) * w, twist * 0.45 * w, float(beat.side) * hand * w))
		hero.add_rotation(2, Vector3(float(beat.pitch) * 0.4 * w, twist * 0.55 * w, float(beat.side) * 0.6 * hand * w))
		var front: Vector3 = beat.front
		var back: Vector3 = beat.back
		_arm(front_left, (front.x + _jitter.y) * w, front.y * s * w, (front.z - 35.0) * w, float(beat.fb) * w)
		_arm(not front_left, (back.x - _jitter.y) * w, back.y * s * w, (back.z - 35.0) * w, float(beat.bb) * w)


func _air_styles(style: Dictionary, styled: float, tall: float, falling: float, gap: float, vert: float, acid: float, s: float, front_left: bool) -> void:
	# the per-jump flavour sits on top of the three beats
	var w := 0.45 * styled * (1.0 - maxf(tall, maxf(falling, maxf(gap, vert))))
	if w > 0.01:
		var front: Vector3 = style.front
		var back: Vector3 = style.back
		var bend: Vector2 = style.bend
		var bloom := smoothstep(0.08, 0.4, _air_clock)
		var work := sin(_air_clock * 8.5 + _jitter.x) * 30.0
		var spread := smoothstep(2.0, 8.0, -_vy)
		w *= lerpf(0.25, 1.0, bloom) * (1.0 - spread * 0.55)
		_arm(front_left, work * w, 20.0 * s * spread * styled, (work * 0.7) * w + 46.0 * spread * styled)
		_arm(not front_left, -work * w, -20.0 * s * spread * styled, (-work * 0.7) * w + 46.0 * spread * styled)
		hero.add_rotation(1, Vector3(sin(_air_clock * 6.0) * 9.0 * w, work * 0.4 * w, 0))
		hero.add_rotation(2, Vector3(0, work * 0.6 * w, sin(_air_clock * 7.0 + _jitter.y) * 9.0 * w))
		_arm(front_left, (front.x + _jitter.x) * w, front.y * s * w, (front.z - 30.0 + _jitter.y) * w, bend.x * w)
		_arm(not front_left, (back.x - _jitter.y) * w, back.y * s * w, (back.z - 30.0 - _jitter.x) * w, bend.y * w)
		hero.add_rotation(1, Vector3(float(style.lean) * w, float(style.twist) * 0.4 * s * w, 0))
		hero.add_rotation(2, Vector3(float(style.lean) * 0.4 * w, float(style.twist) * 0.6 * s * w, _jitter.x * 0.5 * w))
	if tall > 0.01:
		# big air: stretched out, both arms high and wide
		var pump := sin(_air_clock * 5.0) * 12.0
		_arm(front_left, 30.0 * tall, 30.0 * s * tall, (86.0 + pump) * tall)
		_arm(not front_left, 30.0 * tall, -30.0 * s * tall, (86.0 - pump) * tall)
		hero.add_rotation(2, Vector3(16.0 * tall, 0, 0))
	if falling > 0.01:
		# drops and stair sets: sit back, one arm thrown up behind
		hero.add_rotation(1, Vector3(20.0 * falling, 0, 0))
		_arm(front_left, 62.0 * falling, 18.0 * s * falling, -24.0 * falling, 20.0 * falling)
		_arm(not front_left, -30.0 * falling, -34.0 * s * falling, 98.0 * falling)
	if gap > 0.01:
		# long gaps: chest down, both arms swept back
		hero.add_rotation(1, Vector3(-28.0 * gap, 0, 0))
		hero.add_rotation(4, Vector3(24.0 * gap, 0, 0))
		_arm(true, -68.0 * gap, 36.0 * s * gap, 20.0 * gap)
		_arm(false, -68.0 * gap, -36.0 * s * gap, 20.0 * gap)
	if vert > 0.01:
		# vert: compact, one hand reaching down for the coping, the other high
		hero.add_rotation(1, Vector3(-16.0 * vert, 0, -18.0 * s * vert))
		_arm(front_left, 20.0 * vert, 30.0 * s * vert, 112.0 * vert)
		_arm(not front_left, 62.0 * vert, 0.0, -46.0 * vert, -20.0 * vert)
	if acid > 0.01:
		# acid drop: stepped off the edge, leaning back, arms up and behind
		hero.add_rotation(1, Vector3(22.0 * acid, 0, 0))
		_arm(true, -40.0 * acid, 26.0 * s * acid, 84.0 * acid, 40.0 * acid)
		_arm(false, -20.0 * acid, -26.0 * s * acid, 108.0 * acid, 30.0 * acid)


func _tricks_extra(front_left: bool, s: float, balancing: float) -> void:
	if _lip > 0.01:
		# stalled on the coping: weight back over the deck, arms held out to hover
		hero.add_rotation(1, Vector3(14.0 * _lip, 0, 0))
		_arm(front_left, 20.0 * _lip, 40.0 * s * _lip, 70.0 * _lip)
		_arm(not front_left, -46.0 * _lip, -20.0 * s * _lip, 40.0 * _lip, 40.0 * _lip)
	# near the edge of balance: windmill
	var mill := smoothstep(0.5, 0.85, absf(_balance)) * balancing
	# sketchy landings: catch it with the whole upper body
	var wobble := _window(_wobble_t, 0.0, 0.08, 0.45, 0.8)
	var flail := maxf(mill, wobble)
	if flail > 0.01:
		var p := _time * 13.0
		_arm(true, 62.0 * cos(p) * flail, 30.0 * s * flail, (54.0 + 58.0 * sin(p)) * flail)
		_arm(false, 62.0 * cos(p + 2.4) * flail, -30.0 * s * flail, (54.0 + 58.0 * sin(p + 2.4)) * flail)
		hero.add_rotation(1, Vector3(0, sin(_time * 8.0) * 9.0 * flail, sin(_time * 11.0) * 15.0 * flail))
		hero.add_rotation(2, Vector3(sin(_time * 9.0) * 8.0 * flail, 0, sin(_time * 11.0 - 0.8) * 12.0 * flail))


## Celebrations after banking a big line. The chrome arm is always the left one.
func _gesture_hands(s: float) -> void:
	if _gesture == "":
		return
	var w := _window(_gesture_t, 0.0, 0.22, 1.05, 1.35)
	if _gesture == "fist":
		# out to the camera's side and above the head, pumping, so it is never hidden behind him
		var shoulder := hero.bone_position("upper_arm.L")
		var travel := Basis(Vector3.UP, _travel - hero.transform.basis.get_euler().y)
		var at := shoulder + travel * Vector3(-0.34 * s, 0.34 + 0.14 * sin(_gesture_t * 15.0), -0.05)
		hero.set_ik(Humanoid.ARM_L, at, Vector3(-1.0, -0.5, 0.2), w)
		hero.add_rotation(2, Vector3(10.0 * w, 0, 8.0 * w))
	elif _gesture == "brush":
		var shoulder := hero.bone_position("upper_arm.L")
		var stroke := sin(_gesture_t * 16.0)
		var at := shoulder + Vector3(0.04 + 0.08 * stroke, 0.06 - 0.03 * stroke, -0.12)
		hero.set_ik(Humanoid.ARM_R, at, Vector3(1.0, 0.5, -0.2), w)
		hero.add_rotation(4, Vector3(-6.0 * w, 30.0 * w, 0))
	else:
		var shoulder := hero.bone_position("upper_arm.R")
		var travel := Basis(Vector3.UP, _travel - hero.transform.basis.get_euler().y)
		# up and off to the side: straight ahead would be hidden behind his own back
		var at := shoulder + travel * Vector3(0.36 * s, 0.42 + 0.06 * sin(_gesture_t * 14.0), -0.3)
		hero.set_ik(Humanoid.ARM_R, at, Vector3(1.0, -0.6, 0.3), w)


## After the first roll: land in the captured fall, then push up with the captured get-up.
func _captured_fall(tumbling: Transform3D, yaw: float) -> Transform3D:
	var left := _num("bail_t", 0.0)
	var rising := left > 0.001 and left < 0.55 and not _clip(_getup_id).is_empty()
	var take := smoothstep(0.12, 0.34, _bail_t)
	if take <= 0.01:
		return tumbling
	var id := _getup_id if rising else _fall_id
	var time: float
	if rising:
		# skip the lie-still opening and finish on the feet as the skater gets control back
		time = lerpf(0.22, 0.95, 1.0 - left / 0.55) * _length(id)
	else:
		# run the fall fast enough that it hits the ground while the tumble does
		time = clampf((_bail_t - 0.12) * 1.7, 0.0, _length(id))
	var hips := _sample(id, time, _layer)
	for i in 17:
		var q := hero_target(i).slerp(_layer[i], take)
		_shown[i] = q
		hero.add_pose_bone(Humanoid.BONES[i], Vector3.ZERO, take)
		_put(i, q)
	hero.add_pose_bone("_hips", hips, take)
	for limb in 4:
		hero.set_ik(limb, Vector3.ZERO, Vector3.FORWARD, 0.0)
	return tumbling.interpolate_with(Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO), take)


## Back foot during a push: step down beside the toe edge, drive back along the ground, swing up.
func _push_foot(deck: Vector3, s: float) -> Vector3:
	var t := _push_p
	var plant := Vector3(0.27 * s, 0.0, -0.1)
	var leave := Vector3(0.32 * s, 0.0, 0.7)
	if t < 0.2:
		var k := smoothstep(0.0, 0.2, t)
		return deck.lerp(plant, k) + Vector3.UP * sin(k * PI) * 0.05
	if t < 0.66:
		var d := (t - 0.2) / 0.46
		return plant.lerp(leave, d) + Vector3.UP * smoothstep(0.75, 1.0, d) * 0.06
	var k := smoothstep(0.66, 1.0, t)
	return (leave + Vector3.UP * 0.06).lerp(deck, k) + Vector3.UP * sin(k * PI) * 0.3
