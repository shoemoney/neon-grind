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
	"nose": {"hand": 1, "point": Vector3(0.02, 0, -0.38), "move": Vector3(0.12, 0.1, 0.1), "turn": Vector3(52, 34, 8),
		"free": Vector3(-20, 0, 168), "arch": 2.0, "side": -22.0},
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

## Standing for the title screen: beside the board, one foot on the tail, eyes on `lens` (world space).
var presenting := false:
	set(on):
		if on and not presenting:
			_show_t = 0.0
		presenting = on
var lens := Vector3.ZERO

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
	{"twist": 16.0, "pitch": 10.0, "side": 4.0, "front": Vector3(36, 20, 52), "fb": 24.0, "back": Vector3(-24, -20, 92), "bb": 12.0},
]
## One silhouette per flip. Feet are offsets from the bolts at full kick (x + = toe side, y up, z + = tail),
## torso is (pitch + = back, twist + = toward the tail, side + = toward the nose) degrees, arms are the
## (flex, yaw out, lift) they are held at with the elbow bend, tuck pulls the hips down onto the knees.
const FLIP_SHAPES: Dictionary = {
	"kickflip": {"kick": Vector3(-0.40, 0.10, -0.20), "scoop": Vector3(0.05, 0.02, 0.06), "torso": Vector3(-6, 14, 8),
		"front": Vector3(10, 10, 84), "fb": 14.0, "back": Vector3(-14, 0, 58), "bb": 30.0, "tuck": 0.0},
	"heelflip": {"kick": Vector3(0.38, 0.12, -0.18), "scoop": Vector3(-0.05, 0.02, 0.06), "torso": Vector3(16, -16, -6),
		"front": Vector3(46, 0, 34), "fb": 30.0, "back": Vector3(-20, 0, 104), "bb": 12.0, "tuck": -0.04},
	"shove": {"kick": Vector3(0.0, 0.16, -0.08), "scoop": Vector3(-0.36, 0.04, 0.18), "torso": Vector3(-10, -36, 0),
		"front": Vector3(78, 0, 18), "fb": 34.0, "back": Vector3(-64, 0, 40), "bb": 20.0, "tuck": 0.03},
	"treflip": {"kick": Vector3(0.18, 0.30, -0.14), "scoop": Vector3(-0.40, 0.02, 0.22), "torso": Vector3(4, 34, -10),
		"front": Vector3(10, 0, 128), "fb": 10.0, "back": Vector3(-34, 0, 44), "bb": 44.0, "tuck": 0.04},
	"hardflip": {"kick": Vector3(0.06, 0.32, -0.36), "scoop": Vector3(-0.04, 0.10, 0.34), "torso": Vector3(-24, 6, 0),
		"front": Vector3(74, 0, 62), "fb": 20.0, "back": Vector3(-58, 0, 72), "bb": 10.0, "tuck": 0.06},
	"diamond_drop": {"kick": Vector3(-0.08, 0.26, -0.40), "scoop": Vector3(0.08, 0.26, 0.40), "torso": Vector3(26, 0, 0),
		"front": Vector3(4, 0, 122), "fb": 0.0, "back": Vector3(-6, 0, 112), "bb": 0.0, "tuck": -0.08},
}
## Same columns for everything balanced on a truck, a deck or a pair of wheels. "sink" deepens the stance.
const BALANCE_SHAPES: Dictionary = {
	"50-50": {"torso": Vector3(-6, 12, 0), "front": Vector3(30, 0, 46), "fb": 24.0, "back": Vector3(-24, 0, 58), "bb": 30.0, "sink": 0.0},
	"nosegrind": {"torso": Vector3(-26, 8, 22), "front": Vector3(52, 0, 6), "fb": 16.0, "back": Vector3(-46, 0, 98), "bb": 6.0, "sink": 0.05},
	"5-0": {"torso": Vector3(12, -10, -20), "front": Vector3(20, 0, 88), "fb": 34.0, "back": Vector3(-44, 0, 20), "bb": 10.0, "sink": -0.05},
	"smith": {"torso": Vector3(-8, 40, 12), "front": Vector3(6, 0, 142), "fb": 14.0, "back": Vector3(-30, 0, 26), "bb": 26.0, "sink": 0.06},
	"feeble": {"torso": Vector3(-4, -38, -8), "front": Vector3(60, 0, 14), "fb": 40.0, "back": Vector3(0, 0, 118), "bb": 16.0, "sink": 0.02},
	"boardslide": {"torso": Vector3(-14, 0, 0), "front": Vector3(8, 0, 84), "fb": 6.0, "back": Vector3(8, 0, 84), "bb": 6.0, "sink": 0.12},
	"payday": {"torso": Vector3(20, 0, -34), "front": Vector3(20, 0, 172), "fb": 0.0, "back": Vector3(50, 0, 20), "bb": 96.0, "sink": 0.3},
	"axle_stall": {"torso": Vector3(-14, 0, 0), "front": Vector3(10, 0, 78), "fb": 10.0, "back": Vector3(10, 0, 62), "bb": 14.0, "sink": 0.14},
	"nose_stall": {"torso": Vector3(-28, 6, 26), "front": Vector3(56, 0, 14), "fb": 20.0, "back": Vector3(-46, 0, 116), "bb": 4.0, "sink": 0.12},
	"tail_stall": {"torso": Vector3(14, -8, -26), "front": Vector3(40, 0, 104), "fb": 6.0, "back": Vector3(-36, 0, 26), "bb": 26.0, "sink": 0.02},
	"rock": {"torso": Vector3(-20, 40, 10), "front": Vector3(76, 0, 40), "fb": 10.0, "back": Vector3(-52, 0, 52), "bb": 30.0, "sink": 0.24},
	"disaster": {"torso": Vector3(-12, -52, -6), "front": Vector3(0, 0, 148), "fb": 8.0, "back": Vector3(30, 0, 34), "bb": 40.0, "sink": 0.18},
	"natas": {"torso": Vector3(-10, 0, 0), "front": Vector3(10, 0, 104), "fb": 8.0, "back": Vector3(-12, 0, 58), "bb": 18.0, "sink": 0.08},
	"manual": {"torso": Vector3(8, -8, -14), "front": Vector3(24, 0, 100), "fb": 12.0, "back": Vector3(-10, 0, 56), "bb": 24.0, "sink": -0.02},
	"nose manual": {"torso": Vector3(-30, 6, 18), "front": Vector3(40, 0, 20), "fb": 20.0, "back": Vector3(-56, 0, 86), "bb": 4.0, "sink": 0.06},
}
## The chrome arm's swings: where the fist is (metres from the chest, x right, y up, z back, seen from
## behind) at the wind-up, the hit and the follow-through, and what the chest (yaw + = left, pitch) does.
## Chained bashes walk through the list, each starting from where the last one ended.
const BASHES: Array = [
	{"path": [Vector3(-0.52, 0.22, 0.34), Vector3(-0.30, 0.20, -0.56), Vector3(0.56, 0.10, -0.30)], "yaw": [34.0, -34.0, -64.0], "pitch": [4.0, -10.0, -14.0]},
	{"path": [Vector3(0.50, 0.14, -0.16), Vector3(-0.10, 0.26, -0.60), Vector3(-0.66, 0.34, 0.06)], "yaw": [-52.0, 6.0, 46.0], "pitch": [-12.0, -2.0, 6.0]},
	{"path": [Vector3(-0.30, 0.66, 0.16), Vector3(-0.16, 0.34, -0.56), Vector3(0.10, -0.40, -0.40)], "yaw": [22.0, -14.0, -40.0], "pitch": [16.0, -10.0, -22.0]},
]
## The same in switch, where the chrome arm trails and comes round the open side.
const BASHES_SWITCH: Array = [
	{"path": [Vector3(0.24, 0.26, 0.52), Vector3(-0.60, 0.20, -0.10), Vector3(0.04, 0.10, -0.62)], "yaw": [30.0, -34.0, -64.0], "pitch": [4.0, -10.0, -14.0]},
	{"path": [Vector3(-0.02, 0.10, -0.56), Vector3(-0.60, 0.28, -0.10), Vector3(-0.10, 0.36, 0.60)], "yaw": [-52.0, 6.0, 40.0], "pitch": [-12.0, -2.0, 6.0]},
	{"path": [Vector3(-0.10, 0.70, 0.24), Vector3(-0.46, 0.34, -0.34), Vector3(-0.20, -0.40, -0.40)], "yaw": [22.0, -14.0, -40.0], "pitch": [16.0, -10.0, -22.0]},
]
const HEELSIDE: Dictionary = {"torso": Vector3(-10, -14, 6), "front": Vector3(-6, 0, 52), "fb": 12.0, "back": Vector3(26, 0, 78), "bb": 26.0}
const WALL: Dictionary = {"torso": Vector3.ZERO, "front": Vector3(24, 0, 104), "fb": 10.0, "back": Vector3(-26, 0, 66), "bb": 24.0}
## Powerslide: trailing hand low behind him, the other thrown ahead as he hangs back against the skid.
const SLIDE: Dictionary = {"torso": Vector3(-16, 0, 0), "front": Vector3(34, 0, 86), "fb": 14.0, "back": Vector3(-20, 0, 74), "bb": 10.0}
## Towed: sat back against the pull, the free arm low and wide.
const TOWED: Dictionary = {"torso": Vector3(10, -20, 0), "front": Vector3(70, 0, 40), "fb": 6.0, "back": Vector3(-24, 0, 64), "bb": 14.0}
const SLIDE_LEAN := 0.5 ## radians off upright at full skid
const STUMBLE_TIME := 0.95
const SHOW_LOOP := 16.0 ## seconds of title-screen business before it repeats
const BASH_TIME := 0.6
const FLIP_STRETCH := 1.0 ## how much of the shown flip fits in the skater's own; the catch follows it
const PLANT := Vector3(0.27, 0.0, -0.28) ## where the pushing foot comes down, x toward the toes
const PLANT_END := 0.56 ## how far behind the board's middle it is carried before it has to lift
## Arms through a plain jump: rising, at the top, coming down. One pattern per jump, and in none of
## them do both hands go up together.
const AIR_ARMS: Array = [
	[{"front": Vector3(70, 0, 40), "fb": 14.0, "back": Vector3(-44, 0, 26), "bb": 40.0}, {"front": Vector3(26, 0, 78), "fb": 24.0, "back": Vector3(-24, 0, 40), "bb": 44.0}, {"front": Vector3(40, 0, 30), "fb": 34.0, "back": Vector3(-20, 0, 92), "bb": 12.0}],
	[{"front": Vector3(-20, 0, 96), "fb": 26.0, "back": Vector3(36, 0, 14), "bb": 50.0}, {"front": Vector3(54, 0, 16), "fb": 62.0, "back": Vector3(-50, 0, 58), "bb": 14.0}, {"front": Vector3(16, 0, 98), "fb": 10.0, "back": Vector3(8, 0, 34), "bb": 36.0}],
	[{"front": Vector3(82, 0, 8), "fb": 24.0, "back": Vector3(-60, 0, 22), "bb": 20.0}, {"front": Vector3(88, 0, -4), "fb": 54.0, "back": Vector3(-58, 0, 44), "bb": 10.0}, {"front": Vector3(50, 0, 50), "fb": 16.0, "back": Vector3(-40, 0, 66), "bb": 30.0}],
	[{"front": Vector3(30, 0, 46), "fb": 40.0, "back": Vector3(-10, 0, 100), "bb": 20.0}, {"front": Vector3(4, 0, 30), "fb": 50.0, "back": Vector3(0, 0, 122), "bb": 16.0}, {"front": Vector3(30, 0, 76), "fb": 14.0, "back": Vector3(-34, 0, 30), "bb": 44.0}],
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
var _last_attack := 0.0
var _bash_t := 9.0 ## seconds since the chrome arm started its swing
var _bash_n := 0
var _bash_from := Vector3.ZERO
var _bash_hand := Vector3.ZERO ## fist, metres from the chest in stance axes
var _flip_shape: Dictionary = FLIP_SHAPES.kickflip
var _flip_p := 0.0 ## 0..1 over the whole flip as shown, doubles included
var _flip_on := false
var _flip_rate := 2.0
var _flip_axis := Vector3.BACK
var _flip_angle := 0.0 ## turns shown last frame
var _flip_slip := 0.0 ## turns still to be made good after a flip became a double
var _catch_t := 9.0 ## seconds since the feet found the board again
var _shape: Dictionary = BALANCE_SHAPES["50-50"]
var _push_w := 0.0
var _plant_at := Vector3.ZERO ## world point the pushing foot stands on
var _planted := false
var _push_free := Vector3.ZERO ## where it let go
var _push_free_t := 0.2
var _foot_roll := 0.0 ## heel lifting off the ground, radians
var _show_t := 0.0
var _neck := Vector2.ZERO ## pitch and yaw (degrees) the neck has had to add to keep looking at the lens
var _stumble_t := 9.0
var _stumble_kind := "yaw" ## "yaw": landed crooked, a foot slides off. "flip": deck half caught, front foot hops
var _skid := 0.0
var _stall_turn := 0.0
var _skid_dir := Vector3.FORWARD ## travel, in stance axes, while skidding
var _lag := Vector3.ZERO ## the arms' and coat's sprung delay behind the body, metres-ish in stance axes
var _lag_vel := Vector3.ZERO
var _was_velocity := Vector3.ZERO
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
		_loosen_hem()
		dress(hero)
	if skater.has_signal("ollied"):
		skater.connect("ollied", _on_ollied)
	if skater.has_signal("landed"):
		skater.connect("landed", _on_landed)
	if skater.has_signal("trick_started"):
		skater.connect("trick_started", _on_trick)
	if skater.has_signal("stumbled"):
		skater.connect("stumbled", _on_stumbled)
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


func _on_stumbled(reason: String) -> void:
	_stumble_t = 0.0
	_stumble_kind = "flip" if reason == "flip" else "yaw"
	_wobble_t = 9.0 # this replaces the ordinary untidy landing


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
	if presenting:
		_present(delta)
		return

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
	# on a double, flip_t wraps once per turn; _flip_p (when there is one) runs 0..1 over the whole trick
	var whole := _num("_flip_p", flip_t)
	if flip_kind != "" and state == AIR:
		var p := minf(whole, 1.0) * FLIP_STRETCH
		if not _flip_on or p < _flip_p - 0.35:
			_flip_angle = wrapf(_flip_angle, -0.5, 0.5) if _flip_on else 0.0
			_flip_slip = 0.0
			_flip_rate = 1.6
		elif p > _flip_p:
			_flip_rate = clampf((p - _flip_p) / delta, 1.0, 2.4)
		_flip_on = true
		_flip_p = p
		_flip_shape = FLIP_SHAPES.get(flip_kind, FLIP_SHAPES.kickflip)
		var axis := _vec("flip_axis", Vector3.BACK)
		_flip_axis = axis.normalized() if axis.length_squared() > 0.01 else Vector3.BACK
	elif _flip_on:
		# the trick is scored, the deck is still coming up to the shoes
		_flip_p += delta * (_flip_rate if state == AIR else 9.0)
		_flip_on = _flip_p < 1.0 and state != BAIL
	var flipping := _flip_on
	var free := 0.0
	var turns := 0.0
	if flipping:
		free = _window(_flip_p, 0.04, 0.2, 0.74, 0.92)
		# the deck hangs a beat while the foot drags, whips round, and slows into the shoes
		var k := clampf((_flip_p - 0.07) / 0.8, 0.0, 1.0)
		turns = lerpf(k, smoothstep(0.0, 1.0, k), 0.6) * maxf(_num("_flip_turns", 1.0), 1.0)
		if turns + _flip_slip < _flip_angle - 0.02 or turns + _flip_slip > _flip_angle + 0.25 + delta * 6.0:
			_flip_slip = _flip_angle - turns
		_flip_slip *= exp(-9.0 * delta)
		turns += _flip_slip
		_flip_angle = turns
		_catch_t = 0.0 if _flip_p < 0.86 else _catch_t + delta
	else:
		_flip_angle = 0.0
		_flip_slip = 0.0
		_catch_t += delta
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
	var lift := -sit + _air * (0.03 + sin(_air_clock * 7.5) * 0.045) + _tuck * 0.17 - _reach * 0.04 + bone * move.y
	var pitch := pop * deg_to_rad(36.0) + _manual * _manual_dir * deg_to_rad(21.0) + _grind * _grind_pitch + bone * deg_to_rad(turn.x)
	var style: Dictionary = STYLES[_style]
	var tweak: Vector3 = (style.board as Vector3) * (_air * (1.0 - _grab) * (0.0 if flipping else 1.0))
	pitch += deg_to_rad(tweak.x)
	# chatter from the road
	var buzz := clampf(speed / 14.0, 0.0, 1.0) * (1.0 - _air) * (1.0 - _grind * 0.5)
	pitch += _n(11.0, 9.0) * 0.022 * buzz
	var pivot := Vector3(0, 0.02, TAIL_PIVOT.z)
	if on == "smith" or on == "feeble":
		# only the back truck is on the rail: the nose hangs off the side of it
		pivot = Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z)
	elif pop < 0.01:
		pivot = Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z * (1.0 if pitch >= 0.0 else -1.0))
	# the wheels stay planted while the rig banks over them; only the deck tilts on its trucks
	var bank := _bank_angle()
	var wobble_yaw := sin(_time * 19.0) * 0.14 * _window(_wobble_t, 0.0, 0.08, 0.4, 0.75)
	_stumble_t += delta
	_track_skid(state, speed, velocity, delta)
	var off := _stumbling()
	if off > 0.0:
		if _stumble_kind == "yaw":
			# the board fishtails under him
			wobble_yaw += sin(_stumble_t * 15.0) * 0.3 * off
		else:
			# it lands on the tail and slaps down
			pitch += absf(sin(_stumble_t * 11.0)) * 0.34 * off
	var tilt := Basis(Vector3.UP, bone * deg_to_rad(turn.y) * s + deg_to_rad(tweak.y) * s + wobble_yaw) * Basis(Vector3.RIGHT, pitch) \
		* Basis(Vector3.BACK, bank * 0.85 + bone * deg_to_rad(turn.z) * s + deg_to_rad(tweak.z) * s)
	var deck_roll := (-_lean * 0.26 + _n(12.0, 7.0) * 0.02 * buzz) * (1.0 - _air) * (1.0 - _wall)
	var center := Vector3(0, Board.DECK_Y, 0)
	var origin := pivot + tilt * (center - pivot) + Vector3(s * bone * move.x, lift, bone * move.z)
	var board_tf := Transform3D(tilt, origin) # deck centre in stance space
	var spin := Basis.IDENTITY
	var flown := board_tf
	if flipping:
		spin = Basis(_flip_axis, turns * TAU)
		# The chase camera looks along the board, where a kickflip is only a turning end. Swing it
		# across the view and lift the nose so the whole length of grip, then art, comes round.
		var show_off := free * _air * (1.0 - absf(_flip_axis.y))
		flown.basis = Basis(Vector3.UP, -0.62 * s * show_off) * flown.basis * Basis(Vector3.RIGHT, 0.42 * show_off)
		flown.origin.y -= 0.2 * free * _air
	board.flare(free * _air)
	var shown := Transform3D(flown.basis * spin, flown.origin) * Transform3D(Basis.IDENTITY, -center)

	_update_bail(state, velocity, delta)
	if _bail > 0.001:
		shown = shown.interpolate_with(_board_fly, _bail)
	board.transform = shown
	board.set_deck_roll(deck_roll)
	# feet ride the tilted deck, so the ankles roll with every carve
	board_tf.basis = board_tf.basis * Basis(Vector3.BACK, deck_roll)
	board.roll(speed if state != BAIL else 0.0, delta)

	_follow_through(velocity, delta)
	_pose_hero(delta, state, s, board_tf, free, pop, _flip_p if flipping else 0.0)


static func _smooth_pulse(t: float, peak: float, end: float) -> float:
	return smoothstep(0.0, peak, t) * (1.0 - smoothstep(peak, end, t))


## Layered noise, roughly -1..1.
func _n(channel: float, rate: float) -> float:
	return clampf(_noise.get_noise_2d(_time * rate, channel * 17.3) * 1.9, -1.0, 1.0)


func _bank_angle() -> float:
	return _lean * (0.3 + 0.16 * _fast + 0.08 * clampf(-_lean * _side, 0.0, 1.0)) * (1.0 - _air)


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
	# the skater already knows the next rail or enemy; anything but its "straight ahead" default counts
	var target := _vec("look_target", Vector3.ZERO)
	var to_target := target - pos
	if target != Vector3.ZERO and to_target.length() > 1.0 and to_target.normalized().dot(ahead) > 0.2 \
			and (state == GRIND or Vector2(to_target.x, to_target.z).normalized().dot(Vector2(ahead.x, ahead.z).normalized()) < 0.999):
		_aim = target
		_aim_on = true
		return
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
	_track_push(pushing, push_p, delta)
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
	_flip_arms = _ease(_flip_arms, 1.0 if _flip_on and state == AIR else 0.0, 14.0, delta)

	var held := _str("grind_kind")
	var stalled := held.contains("lip") or held.contains("stall") or held.contains("natas") or held == "rock" or held == "disaster"
	_lip = _ease(_lip, 1.0 if state == GRIND and stalled else 0.0, 10.0, delta)
	var quiet := 1.0 - smoothstep(0.2, 0.5, absf(_raw_lean))
	_speed_tuck = _ease(_speed_tuck, smoothstep(11.6, 12.8, speed) * quiet if state == GROUND and not pushing and _num("crouch", 0.0) < 0.3 else 0.0, 5.0, delta)
	var pitch := 0.0
	if state == GRIND:
		var kind := _str("grind_kind")
		if kind.contains("nose_stall") or kind.contains("nose stall"):
			pitch = -0.5
		elif kind.contains("tail_stall"):
			pitch = 0.5
		elif kind == "rock":
			pitch = -0.12
		elif kind.contains("nose"):
			pitch = -0.24
		elif kind == "5-0":
			pitch = 0.24
		elif kind == "smith":
			pitch = -0.24
		elif kind == "feeble":
			pitch = -0.13
		for key: String in BALANCE_SHAPES:
			if kind.contains(key):
				_shape = BALANCE_SHAPES[key]
		if kind.contains("slide") and kind != "payday":
			_shape = BALANCE_SHAPES.boardslide
	# on both trucks the board lies along the coping, though the skater's own heading points over it
	var along := PI * 0.5 if state == GRIND and _str("grind_kind") == "axle_stall" else 0.0
	_stall_turn = _ease(_stall_turn, along, 11.0, delta)
	_stance.rotation.y = _stall_turn * _side if _stall_turn > 0.001 else 0.0
	_grind_pitch = _ease(_grind_pitch, pitch, 12.0, delta)
	if state == MANUAL:
		var nose: bool = (_str("manual_kind") + _str("grind_kind")).contains("nose") or skater.get("nose_manual") == true or _nose_trick
		_manual_dir = -1.0 if nose else 1.0
		_shape = BALANCE_SHAPES["nose manual" if nose else "manual"]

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
	var off := _stumbling()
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
	depth += 0.36 * press - 0.07 * bounce
	var caught := _window(_catch_t, 0.0, 0.05, 0.08, 0.26) * _air
	depth += float(_flip_shape.tuck) * _flip_arms - 0.1 * free * _air - 0.16 * caught
	depth += float(_shape.sink) * maxf(_grind, _manual)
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
		# rolling slowly he stands up; the working crouch comes with speed
		var slow := (1.0 - smoothstep(3.0, 8.5, speed_now)) * (1.0 - _air) * (1.0 - _grind) * (1.0 - _crouch) * (1.0 - _skid) * (1.0 - off)
		depth = 0.09 + clampf(-_base_hips.y, 0.0, 0.42) * 0.9 * (1.0 - 0.6 * slow) + (depth - 0.13) * 0.72 * (1.0 - 0.3 * slow) \
				+ (0.07 + 0.05 * clampf(speed_now / 12.0, 0.0, 1.0)) * (1.0 - 0.9 * slow) * (1.0 - _idle) * (1.0 - _push * 0.6) * (1.0 - _air * 0.5)
		depth = maxf(depth, 0.2 * _air * (1.0 - _grab))
	var back_lean := clampf(-_lean * s, 0.0, 1.0) * (1.0 - _air) * (1.0 - _grind)
	# a manual is stood up in, over the back truck, or it looks like sitting down too
	depth *= (1.0 - 0.52 * back_lean) * (1.0 - 0.3 * _manual)
	depth += (0.3 if _stumble_kind == "yaw" else 0.22) * off + 0.14 * _skid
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
		s * (-0.015 - 0.11 * depth) + _lean * (0.08 + 0.04 * _fast) * (1.0 - 1.3 * back_lean) * (1.0 - 0.7 * _manual) + _balance * 0.1 * balancing + across * _grind,
		-depth + breathe,
		along + sin(_time * 0.62) * 0.08 * _idle)
	shift.x += 0.08 * s * _skitch # out of the way of his own arm
	shift += _tow_shift * _skitch
	# hips never lower than a squat: past that he bends at the waist (see _tow_fold)
	shift.y = lerpf(shift.y, maxf(shift.y, 0.33 - hero.rest_position(0).y - Board.DECK_Y), _skitch)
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
	var g := _grind * (1.0 - _lip)
	if g > 0.01:
		var wave := sin(_time * 4.1) + 0.5 * sin(_time * 7.3 + 1.0)
		var wave2 := sin(_time * 3.2 + 2.0) + 0.5 * sin(_time * 6.1)
		# chest turned against the hips, shoulders tipping against the balance needle
		var coil := (14.0 + wave2 * 6.0) * _side * g
		hero.add_rotation(1, Vector3(-10.0 * g, coil * 0.45, (-_balance * 20.0 + wave * 5.0) * g))
		hero.add_rotation(2, Vector3(-4.0 * g, coil * 0.55, (-_balance * 16.0 + wave2 * 5.0) * g))
		hero.add_rotation(4, Vector3(0, -coil * 0.6, (_balance * 14.0) * g))

	# anticipation: arms draw back and down while loading, then fly up with the pop
	# (yaw +left/-right swings the arms into the plane the chase camera sees)
	_arm(true, -40.0 * wind, 34.0 * wind, 22.0 * wind, 30.0 * wind)
	_arm(false, -55.0 * wind, -20.0 * wind, 24.0 * wind, 26.0 * wind)
	_arm(front_left, 54.0 * throw, 0, 58.0 * throw, -10.0 * throw)
	_arm(not front_left, -34.0 * throw, 0, 16.0 * throw, 24.0 * throw)
	# legs reaching, arms floating out to steady the fall
	_arm(true, 12.0 * _reach, 0, 22.0 * _reach)
	_arm(false, -12.0 * _reach, 0, 22.0 * _reach)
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
	hero.add_rotation(1, Vector3(4.0 * toeside - 12.0 * heel, 0, 0))
	hero.add_rotation(2, Vector3(6.0 * toeside - 8.0 * heel, 0, 0))
	_arm(front_left, 46.0 * toeside + 62.0 * heel, 34.0 * toeside - 20.0 * heel, 72.0 * toeside + 30.0 * heel)
	_arm(not front_left, 24.0 * toeside + 48.0 * heel, -46.0 * toeside, 42.0 * toeside + 34.0 * heel)

	back_lean *= 1.0 - _manual
	if back_lean > 0.01:
		# inside hand low toward the ground he is leaning at, the other up as the counterweight
		_hold(HEELSIDE, back_lean * (0.8 if _captured else 0.5), s, front_left)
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
	_life(life * (1.7 + 0.2 * _flow) * (1.0 - 0.5 * cap) * (1.0 - 0.6 * _skitch), speed_now)
	_beats(styled * (1.0 - tall * 0.5) * (1.0 - vert) * (1.0 - acid) * (1.0 - 0.35 * cap), s, front_left)
	_air_styles(style, styled * (1.0 - 0.45 * cap), tall, falling, gap, vert, acid, s, front_left)
	if _captured:
		_float_arms(styled * (1.0 - vert) * (1.0 - acid) * (1.0 - falling * 0.6), s, front_left)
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

	var steady := maxf(maxf(g, _lip * _grind), _manual)
	if steady > 0.01:
		_hold(_shape, steady, s, front_left)
		# the arms trade height as he hunts for the balance point
		var hunt := clampf(_balance * 1.6 + 0.4 * sin(_time * 4.1) + 0.2 * sin(_time * 7.3 + 1.0), -1.0, 1.0) * steady
		var busy := 1.0 + 0.6 * _manual
		_arm(front_left, 12.0 * hunt, 0, 24.0 * hunt * busy, -8.0 * hunt)
		_arm(not front_left, -14.0 * hunt, 0, -30.0 * hunt * busy, 14.0 * hunt)
		hero.add_rotation(1, Vector3(5.0 * hunt, 0, 7.0 * hunt * _manual))
	if _flip_arms > 0.01:
		_hold(_flip_shape, _flip_arms, s, front_left)
		# shoulders load against the flick, then unwind past it
		var load := _window(flip_t, 0.0, 0.08, 0.1, 0.26) * _flip_arms
		hero.add_rotation(2, Vector3(-10.0 * load, -24.0 * load * s, 0))
		_arm(front_left, -20.0 * load, 0, -40.0 * load, 20.0 * load)
	if caught > 0.01:
		# stomped back onto the bolts: hands drop, then float
		_arm(true, 14.0 * caught, 0, -26.0 * caught, 14.0 * caught)
		_arm(false, 14.0 * caught, 0, -26.0 * caught, 14.0 * caught)
	if _wall > 0.01:
		# the wall is under his feet and the street beside him: chest up out of it, not folded over it
		var sky := (hero_tf.basis.inverse() * (Vector3.UP * global_basis)).normalized()
		hero.add_rotation(1, Vector3(sky.z * 46.0 * _wall, 0, -sky.x * 24.0 * _wall))
		hero.add_rotation(2, Vector3(sky.z * 30.0 * _wall, 0, -sky.x * 18.0 * _wall))
		_hold(WALL, _wall, s, front_left)
	if _skitch > 0.01:
		_hold(TOWED, _skitch, s, front_left)
		var bend := _tow_fold * _skitch
		hero.add_rotation(1, Vector3(-14.0 * bend, 0, 4.0 * s * bend))
		hero.add_rotation(2, Vector3(-8.0 * bend, 0, 4.0 * s * bend))
		hero.add_rotation(4, Vector3(13.0 * bend, 0, 0))
	if _skid > 0.01:
		_hold(SLIDE, _skid, s, front_left)
	if off > 0.01:
		_flail(off, s, front_left)
	_trail_arms(yaw)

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
			look = lerpf(look, clampf(wrapf(yaw_to - counter, -180.0, 180.0), -100.0, 100.0), 0.9 * _aim_w)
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

	var bashing := _swing_body(s)
	# captured motion carries its own follow-through: springs stay out of its way
	hero.quickness = 3.0 if bashing else (2.4 if _captured else (1.9 if _pop_t < 0.3 or wind > 0.5 else 1.35))
	hero.damping = 0.85 if _captured else 0.55

	# on a wall the board lies flat against it but the body still fights gravity: tip up about the board
	if _wall > 0.01:
		var sky := Vector3.UP * global_basis
		var axis := Vector3.UP.cross(sky)
		if axis.length_squared() > 0.001:
			var tip := Basis(axis.normalized(), Vector3.UP.angle_to(sky) * 0.62 * _wall)
			var deck := Vector3(0, Board.DECK_Y, 0)
			hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf

	if _skid > 0.01:
		# hang back off the board, away from where it is sliding, until it has stopped
		var axis := Vector3.UP.cross(-_skid_dir)
		if axis.length_squared() > 0.001:
			var tip := Basis(axis.normalized(), SLIDE_LEAN * _skid)
			var deck := Vector3(0, Board.DECK_Y, 0)
			hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf
	if _skitch > 0.01:
		var tip := Basis(Vector3.RIGHT, 0.24 * _skitch)
		var deck := Vector3(0, Board.DECK_Y, 0)
		hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf
	if _captured:
		var sway_at := _base_hips - _ride_hips
		shift += hero_tf.basis * Vector3(clampf(sway_at.x, -0.12, 0.12), 0.0, clampf(sway_at.z, -0.12, 0.12)) * (1.0 - _idle) * (1.0 - back_lean)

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
			foot_basis = sole_tilt * Basis(Vector3.UP, lerpf(foot_yaw, -deg_to_rad(12.0) * _side, _push_w))
		if free > 0.0:
			# front foot drags up and off the edge, back foot scoops; the back one lands first
			var clear := _window(flip_t, 0.03, 0.18, 0.80, 0.95) if front else _window(flip_t, 0.06, 0.22, 0.72, 0.86)
			var long := _flip_shape == FLIP_SHAPES.diamond_drop
			var swing := _window(flip_t, 0.06, 0.22, 0.32, 0.72) if front else _window(flip_t, 0.02, 0.16, 0.24, 0.62)
			if long:
				swing = _window(flip_t, 0.08, 0.3, 0.66, 0.9)
			var kick: Vector3 = _flip_shape.kick if front else _flip_shape.scoop
			sole += Vector3(0.02 * s, 0.26, -0.03 if front else 0.05) * clear * _air
			sole += Vector3(kick.x * s, kick.y, kick.z) * swing * (1.3 if _late and front else 1.0) * _air
			# the shoe rolls over with the flick: toes point where the board was sent
			foot_basis = foot_basis * Basis(Vector3.RIGHT, -0.7 * swing) * Basis(Vector3.BACK, 0.5 * signf(kick.x) * swing)
		if not front and _idle > 0.01:
			# standing still: the back foot rests on the ground beside the board
			var rest := Vector3(0.21 * s, 0.0, 0.2)
			var step_off := smoothstep(0.25, 1.0, _idle)
			sole = sole.lerp(rest, step_off) + Vector3.UP * sin(step_off * PI) * 0.09
		if not front and _push_w > 0.01:
			sole = sole.lerp(_push_foot(sole, s), _push_w)
			foot_basis = foot_basis * Basis(Vector3.RIGHT, -_foot_roll * _push_w)
		if varial != 0.0:
			# the body turns over the board: feet come off, swing round and set back down
			sole = board_tf.origin + body_turn * (sole - board_tf.origin) + Vector3.UP * varial_lift
			foot_basis = body_turn * foot_basis
		if off > 0.01:
			var step := _stumble_foot(front, s)
			sole += step
			foot_basis = foot_basis * Basis(Vector3.RIGHT, -1.0 * maxf(step.y, 0.0))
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
	if bashing:
		_swing_fist(inv, delta)
	# a heavy landing puts the back hand down to save it
	var save := smoothstep(10.0, 13.0, _impact) * _window(_land_t, 0.0, 0.1, 0.28, 0.6) if state == GROUND else 0.0
	if save > 0.01:
		var hand_at := inv * Vector3(0.42 * s, 0.06, 0.26)
		var out := Vector3(-1.0 if back_hand == Humanoid.ARM_L else 1.0, 0.2, 0.6)
		hero.set_ik(back_hand, hand_at, out, save)
	if _skitch > 0.01:
		_hold_car(inv, front_hand, s, delta)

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
	_rein_hem()
	_close_hands(front_left)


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
		_arm(front_left, work * w, 20.0 * s * spread * styled, (work * 0.7) * w + (46.0 if _style % 2 == 0 else 6.0) * spread * styled)
		_arm(not front_left, -work * w, -20.0 * s * spread * styled, (-work * 0.7) * w + (6.0 if _style % 2 == 0 else 46.0) * spread * styled)
		hero.add_rotation(1, Vector3(sin(_air_clock * 6.0) * 9.0 * w, work * 0.4 * w, 0))
		hero.add_rotation(2, Vector3(0, work * 0.6 * w, sin(_air_clock * 7.0 + _jitter.y) * 9.0 * w))
		_arm(front_left, (front.x + _jitter.x) * w, front.y * s * w, (front.z - 30.0 + _jitter.y) * w, bend.x * w)
		_arm(not front_left, (back.x - _jitter.y) * w, back.y * s * w, (back.z - 30.0 - _jitter.x) * w, bend.y * w)
		hero.add_rotation(1, Vector3(float(style.lean) * w, float(style.twist) * 0.4 * s * w, 0))
		hero.add_rotation(2, Vector3(float(style.lean) * 0.4 * w, float(style.twist) * 0.6 * s * w, _jitter.x * 0.5 * w))
	if tall > 0.01:
		# big air: stretched out, both arms high and wide
		var pump := sin(_air_clock * 5.0) * 12.0
		_arm(front_left, 30.0 * tall, 30.0 * s * tall, (30.0 + pump) * tall)
		_arm(not front_left, 30.0 * tall, -30.0 * s * tall, (74.0 - pump) * tall)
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
		hero.add_rotation(1, Vector3(4.0 * _lip, 0, 0))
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


## Where the pushing foot is in its stride: reaching, planted, or swinging back up. While planted it is
## pinned to a point on the ground, so how long it stays down follows from how fast he rolls.
func _track_push(pushing: bool, phase: float, delta: float) -> void:
	_push_w = move_toward(_push_w, 1.0, delta * 16.0) if pushing else _ease(_push_w, 0.0, 12.0, delta)
	if not pushing:
		_planted = false
		return
	if phase < _push_p:
		_planted = false
		_push_free_t = 0.2
	var s := 1.0 if _side >= 0.0 else -1.0
	var plant := Vector3(PLANT.x * s, 0.0, PLANT.z)
	if not _planted and _push_p < 0.2 and phase >= 0.2:
		_planted = true
		_plant_at = skater.global_transform * plant
		_push_free = plant
	_push_p = phase


func is_push_planted() -> bool:
	return _planted


## Back foot during a push: step down ahead of the toe edge, stand on the ground, swing back up.
func _push_foot(deck: Vector3, s: float) -> Vector3:
	var t := _push_p
	var plant := Vector3(PLANT.x * s, 0.0, PLANT.z)
	_foot_roll = 0.0
	if t < 0.2:
		# reach past the mark, then come down moving backward with the road
		var k := smoothstep(0.0, 0.2, t)
		_foot_roll = -0.25 * sin(k * PI)
		return deck.lerp(plant, k) + Vector3(0.0, 0.07, -0.1) * sin(k * PI)
	if _planted:
		var at := _stance.to_local(_plant_at)
		at = Vector3(at.x, 0.0, at.z)
		# the heel peels off as the leg runs out of length; the ball of the foot stays put
		_foot_roll = 0.75 * smoothstep(0.1, PLANT_END, at.z)
		at.y = 0.075 * sin(_foot_roll)
		_push_free = at
		_push_free_t = t
		if at.z < PLANT_END and t < 0.7:
			return at
		_planted = false
	var k := smoothstep(_push_free_t, 1.0, t)
	_foot_roll = 0.9 * (1.0 - smoothstep(0.1, 0.8, k))
	# trails out behind, then the knee brings it through
	var out := Vector3(0.05 * s, 0.24, 0.12) * sin(k * PI)
	return _push_free.lerp(deck, k) + out


# ---------------------------------------------------------------- held shapes

## Lay a silhouette from FLIP_SHAPES or BALANCE_SHAPES over the pose so far.
func _hold(shape: Dictionary, weight: float, s: float, front_left: bool) -> void:
	var torso: Vector3 = shape.torso
	for i: int in [1, 2]:
		hero.add_rotation(i, Vector3(torso.x, torso.y * s, -torso.z * s) * (0.5 * weight))
	hero.add_rotation(4, Vector3(-torso.x * 0.6 * weight, 0, 0))
	for front: bool in [true, false]:
		var bone := 5 if front == front_left else 11
		hero.add_pose_bone(Humanoid.BONES[bone], shape.front if front else shape.back, weight * 0.88)
		hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(float(shape.fb if front else shape.bb), 0, 0), weight * 0.88)


## The arms of a plain jump, following the arc rather than the clock.
func _float_arms(weight: float, s: float, front_left: bool) -> void:
	if weight < 0.01:
		return
	var up := smoothstep(0.6, 4.5, _vy)
	var down := smoothstep(0.8, 5.5, -_vy)
	var mix := [up, maxf(0.0, 1.0 - up - down), down]
	var keys: Array = AIR_ARMS[_style % AIR_ARMS.size()]
	var arms := {"torso": Vector3.ZERO, "front": _jitter * 0.6, "back": Vector3(-_jitter.y, 0, _jitter.x) * 0.6, "fb": 0.0, "bb": 0.0}
	for k in 3:
		for column: String in ["front", "back", "fb", "bb"]:
			arms[column] += keys[k][column] * float(mix[k])
	_hold(arms, weight, s, front_left)


# ---------------------------------------------------------------- stumbles and skids

## 1 just after a saved bad landing, 0 once he has it back.
func _stumbling() -> float:
	return _window(_stumble_t, 0.0, 0.07, 0.42, STUMBLE_TIME) * (1.0 - _bail) if _stumble_t < STUMBLE_TIME else 0.0


func _flail(off: float, s: float, front_left: bool) -> void:
	var p := _stumble_t * 13.0
	if _stumble_kind == "yaw":
		# thrown sideways, then the other way: both arms go round like a windmill
		var sway := cos(_stumble_t * 7.5) * 30.0 * off
		hero.add_rotation(1, Vector3(-8.0 * off, 0, sway * s))
		hero.add_rotation(2, Vector3(0, 14.0 * sin(p * 0.6) * off, sway * 0.6 * s))
		hero.add_rotation(4, Vector3(0, 0, -sway * 0.9 * s))
		for left: bool in [true, false]:
			var turn := p if left else p + PI
			var bone := 5 if left else 11
			hero.add_pose_bone(Humanoid.BONES[bone], Vector3(58.0 * cos(turn), 0, 82.0 + 52.0 * sin(turn)), off * 0.92)
			hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(16, 0, 0), off * 0.92)
	else:
		# pitched over the nose, arms out ahead to stop the fall, then rocked back upright
		var rock := cos(_stumble_t * 6.5) * off
		hero.add_rotation(1, Vector3(-46.0 * rock, 0, 12.0 * s * off))
		hero.add_rotation(2, Vector3(-18.0 * rock, 0, 0))
		hero.add_rotation(4, Vector3(-14.0 * maxf(rock, 0.0), 0, 0)) # looking for his feet
		_hold({"torso": Vector3.ZERO, "front": Vector3(96.0 * rock, 0, 50), "fb": 14.0, "back": Vector3(20.0 - 60.0 * rock, 0, 112), "bb": 20.0}, off, s, front_left)


## Crooked: the back foot skates off the heel edge, dabs the ground and is dragged back.
## Half caught: the front foot comes up off the deck twice before it sticks.
func _stumble_foot(front: bool, s: float) -> Vector3:
	var k := _stumble_t
	if _stumble_kind == "yaw":
		if front:
			return Vector3.ZERO
		var out := _window(k, 0.05, 0.2, 0.36, 0.66)
		return Vector3(-0.3 * s * out, -0.1 * _window(k, 0.14, 0.24, 0.34, 0.46) + 0.12 * _window(k, 0.42, 0.52, 0.54, 0.66), 0.1 * out)
	if not front:
		return Vector3.ZERO
	var first := _window(k, 0.02, 0.12, 0.24, 0.38)
	var second := _window(k, 0.4, 0.48, 0.54, 0.68)
	return Vector3(-0.3 * s * first - 0.12 * s * second, 0.36 * first + 0.18 * second, -0.14 * first)


## How hard the board is skidding sideways, and which way. Let go only once he has stopped.
func _track_skid(state: int, speed: float, velocity: Vector3, delta: float) -> void:
	# the board straightens as he slows, but he hangs back until it stops
	var across := smoothstep(0.1, 0.42, absf(_num("slide_angle", 0.0))) if state == GROUND else 0.0
	var local := velocity * global_basis
	local.y = 0.0
	if local.length() > 0.6:
		_skid_dir = local.normalized()
	var want := across * smoothstep(0.2, 0.9, speed)
	_skid = _ease(_skid, want, 12.0 if want > _skid else 5.0, delta)


# ---------------------------------------------------------------- title screen

## Stood beside the board for the camera: weight on the right leg, left foot on the tail. He breathes,
## shifts, looks up into the lens, pops the nose, and turns the chrome wrist over now and then.
func _present(delta: float) -> void:
	_show_t += delta
	_stance.rotation.y = 0.0
	var c := fposmod(_show_t, SHOW_LOOP)
	var press := _window(c, 3.2, 3.3, 3.36, 3.56) * 0.7 + _window(c, 4.0, 4.16, 5.3, 5.55) + _window(c, 13.4, 13.5, 13.56, 13.76) * 0.7
	var wrist := _window(c, 7.4, 8.1, 10.2, 11.0)
	var shrug := _window(c, 11.8, 12.2, 12.4, 13.0)

	# the board points past the camera; standing on the tail tips it up over the back wheels
	var turn := Basis(Vector3.UP, 0.34)
	var at := Vector3(-0.27, 0.0, -0.31)
	var pivot := Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z)
	var tip := Basis(Vector3.RIGHT, 0.44 * press)
	var board_tf := Transform3D(turn, at) * Transform3D(tip, pivot - tip * pivot)
	board.transform = board_tf
	board.set_deck_roll(0.0)
	board.flare(0.35 * press)
	board.roll(0.0, delta)

	var sway := sin(_time * 0.55) + 0.4 * sin(_time * 0.93 + 1.0)
	var breath := sin(_time * 1.9)
	var yaw := -0.2 + 0.05 * sin(_time * 0.31)
	var hero_tf := Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	hero.clear_target()
	if _captured and not _clip("idle_a").is_empty():
		# two takes cross-fading, so the loop never shows
		_sample("idle_a", _show_t, _base)
		_mix("idle_c", _show_t * 0.9, 0.5 + 0.5 * sin(_time * 0.21))
		_base[0] = Quaternion(Vector3.UP, -_base[0].get_euler().y) * _base[0] # square to the camera
		for i in 17:
			_shown[i] = _base[i]
			_put(i, Quaternion().slerp(_base[i], 0.75) if i < 5 else _base[i])
	else:
		hero.add_pose(Poses.IDLE, 1.0)
	hero.add_rotation(0, Vector3(0, 0, -2.5 - sway * 1.2))
	hero.add_rotation(1, Vector3(1.5 + breath * 1.1, 0, 3.0 + sway * 1.6))
	hero.add_rotation(2, Vector3(2.0 + breath * 1.6 + 5.0 * shrug, -6.0, -sway * 0.8))
	_arm(true, 4.0 + breath, 0, 9.0 + breath * 1.4 + 9.0 * shrug, 12.0)
	_arm(false, -2.0 + breath, 0, 9.0 + breath * 1.4 + 9.0 * shrug, 14.0)
	hero.add_rotation(3, Vector3(0, 0, 9.0 * shrug * sin(c * 5.0)))

	var inv := hero_tf.affine_inverse()
	hero.add_hips(Vector3(0.045 + 0.02 * sway, -0.035 + breath * 0.003 - 0.02 * press, 0.02))
	var ankle_off := Vector3.UP * hero.ankle_height() + Vector3(0, 0, 0.055)
	for left: bool in [false, true]:
		var foot := Basis(Vector3.UP, 0.12 if left else -0.42)
		var sole := Vector3(0.12, 0.0, 0.05)
		if left:
			foot = turn * tip * Basis(Vector3.RIGHT, 0.16) * Basis(Vector3.UP, -0.22)
			sole = board_tf * Vector3(0.0, Board.top_y(0.0, 0.31), 0.31)
		var limb := Humanoid.LEG_L if left else Humanoid.LEG_R
		var goal := inv * (sole + foot * ankle_off)
		hero.set_ik(limb, goal, inv.basis * (foot * Vector3.FORWARD) + Vector3(-0.25 if left else 0.25, 0, 0), 1.0)
		hero.set_ik_end(limb, (inv.basis * foot).get_rotation_quaternion())
		_foot_goal[limb] = goal

	var watch := hero_tf * hero.bone_position("hand.L")
	if wrist > 0.01:
		# forearm up in front of the chest, the chrome hand turning over in the light
		var palm := hero.bone_position("chest") + Vector3(-0.2, 0.1 + 0.015 * breath, -0.36)
		hero.set_ik(Humanoid.ARM_L, palm, Vector3(-0.9, -0.8, 0.2), wrist)
		hero.set_ik_end(Humanoid.ARM_L, (Quaternion(Vector3.RIGHT, 2.5) * Quaternion(Vector3.UP, sin(c * 2.6) * 1.1)).normalized())

	# eyes: up from the board into the lens, across to the wrist, and back to the lens
	var down := 1.0 - smoothstep(0.7, 1.5, _show_t)
	down = maxf(down, _window(c, 3.0, 3.2, 3.5, 3.9) * 0.55)
	var admire := _window(c, 7.7, 8.2, 9.3, 9.8)
	var head := hero.bone_position("head")
	var to := (inv * _stance.to_local(lens) - head).normalized()
	to = to.lerp((inv * watch - head).normalized(), admire * 0.8).lerp((inv * board_tf.origin - head).normalized(), down * 0.75).normalized()
	var now := hero._delta[4] * Vector3.FORWARD
	var gain := minf(1.0, delta * 7.0)
	_neck.x = clampf(_neck.x + (rad_to_deg(asin(clampf(to.y, -1.0, 1.0)) - asin(clampf(now.y, -1.0, 1.0))) - 2.0) * gain, -45.0, 30.0)
	_neck.y = clampf(_neck.y + rad_to_deg(wrapf(atan2(-to.x, -to.z) - atan2(-now.x, -now.z), -PI, PI)) * gain, -70.0, 70.0)
	hero.add_rotation(3, Vector3(_neck.x * 0.4, _neck.y * 0.4, 0))
	hero.add_rotation(4, Vector3(_neck.x * 0.6, _neck.y * 0.6, 2.0 * sin(_time * 0.4)))
	hero.quickness = 1.6
	hero.damping = 1.0
	hero.transform = hero_tf
	hero.solve(delta)
	_rein_hem()


# ---------------------------------------------------------------- bash

## Clock and torso of the swing. Runs on past the skater's own attack timer so the arm recovers.
func _swing_body(s: float) -> bool:
	var attack := _num("attacking_t", 0.0)
	if attack > 0.0 and (_last_attack <= 0.0 or attack < _last_attack):
		_bash_n = (_bash_n + 1) % BASHES.size() if _bash_t < 1.1 else 0
		_bash_from = _bash_hand if _bash_t < BASH_TIME else Vector3(-0.3, -0.3, -0.1)
		_bash_t = 0.0
	_last_attack = attack
	if _bash_t >= BASH_TIME or _bail > 0.3:
		return false
	var move: Dictionary = (BASHES if s > 0.0 else BASHES_SWITCH)[_bash_n]
	var yaw := _bash_curve(move.yaw, 0.0)
	var pitch := _bash_curve(move.pitch, 0.0)
	hero.add_rotation(0, Vector3(0, yaw * 0.12, 0))
	hero.add_rotation(1, Vector3(pitch * 0.5, yaw * 0.42, 0))
	hero.add_rotation(2, Vector3(pitch * 0.5, yaw * 0.46, 0))
	# eyes stay on the target while the shoulders go round
	hero.add_rotation(4, Vector3(-pitch * 0.5, -yaw * 0.7, 0))
	# the other arm counterweights: back as the fist goes forward
	var w := _window(_bash_t, 0.0, 0.08, 0.28, BASH_TIME)
	hero.add_pose_bone("upper_arm.R", Vector3(-yaw * 0.5 - 10.0, 0, 40.0 + absf(yaw) * 0.4), w * 0.8)
	hero.add_pose_bone("forearm.R", Vector3(50, 0, 0), w * 0.8)
	hero.add_hips(Vector3(0, -0.07 * w, -0.05 * w))
	return true


## Value at the current swing time through start, wind-up, hit, follow-through and back to rest.
func _bash_curve(keys: Array, rest: float) -> float:
	var t := _bash_t
	if t < 0.07:
		return lerpf(rest, float(keys[0]), smoothstep(0.0, 0.07, t))
	if t < 0.15:
		var k := (t - 0.07) / 0.08
		return lerpf(float(keys[0]), float(keys[1]), k * k)
	if t < 0.23:
		var k := 1.0 - (t - 0.15) / 0.08
		return lerpf(float(keys[2]), float(keys[1]), k * k)
	return lerpf(float(keys[2]), rest, smoothstep(0.3, BASH_TIME, t))


func _swing_fist(inv: Transform3D, delta: float) -> void:
	var move: Dictionary = (BASHES if _side >= 0.0 else BASHES_SWITCH)[_bash_n]
	var path: Array = move.path
	var t := _bash_t
	var at: Vector3
	if t < 0.07:
		at = _bash_from.lerp(path[0], smoothstep(0.0, 0.07, t))
	elif t < 0.23:
		# one arc through all three, fastest at the hit
		var k := (t - 0.07) / 0.16
		k = smoothstep(0.0, 1.0, k)
		var a := (path[0] as Vector3).lerp(path[1], k * 2.0) if k < 0.5 else (path[1] as Vector3).lerp(path[2], k * 2.0 - 1.0)
		var corner: Vector3 = (path[1] as Vector3) * 2.0 - ((path[0] as Vector3) + (path[2] as Vector3)) * 0.5
		at = (path[0] as Vector3).lerp(corner, k).lerp(corner.lerp(path[2], k), k).lerp(a, 0.25)
	else:
		at = (path[2] as Vector3) + Vector3(0.0, -0.04, 0.04) * smoothstep(0.23, 0.4, t)
	_bash_hand = at
	var chest := hero.bone_position("chest")
	var goal := chest + inv.basis * at + Vector3(0, 0.12, 0)
	var weight := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.3, BASH_TIME, t)) * (1.0 - _bail)
	hero.set_ik(Humanoid.ARM_L, goal, inv.basis * Vector3(-0.5, -0.6, 0.6), weight)
	_bash_t += delta


# ---------------------------------------------------------------- follow-through

## A soft spring dragged along by the rider's own acceleration.
func _follow_through(velocity: Vector3, delta: float) -> void:
	var push := ((velocity - _was_velocity) / delta).limit_length(45.0) * global_basis
	if (velocity - _was_velocity).length() > 14.0:
		push = Vector3.ZERO # teleported
	_was_velocity = velocity
	var h := minf(delta, 0.05) / 2.0
	for n in 2:
		_lag_vel += (-push - _lag * 90.0 - _lag_vel * 8.0) * h
		_lag += _lag_vel * h
	_lag = _lag.limit_length(0.4)


## Hands arrive after the body does: they hang back on a push, fly out of a turn, float in a drop.
func _trail_arms(yaw: float) -> void:
	var loose := (1.0 - _bail) * (1.0 - 0.7 * _grab) * (1.0 - _skitch)
	var d := (_lag * Basis(Vector3.UP, yaw)) * 110.0 * loose
	_arm(true, -d.z, 0, clampf(d.y * 0.7 - d.x, -14.0, 34.0), absf(d.z) * 0.4)
	_arm(false, -d.z, 0, clampf(d.y * 0.7 + d.x, -14.0, 34.0), absf(d.z) * 0.4)
	for i: int in [7, 13]:
		hero.add_rotation(i, Vector3(-d.z * 0.8, 0, d.y * 0.6))


# ---------------------------------------------------------------- holding on to a car

const GRIP_AT := 0.95 ## metres up: where a hand wants to hold on
const GRIP_SIDE := 0.4 ## metres off the car's centre line, clear of his own back
const KNUCKLE := 0.105 ## metres from the wrist along the hand, and the middle joint of the fingers
const FINGER := 0.155
const ARM_REACH := 0.44 ## shoulder to wrist: enough bend left in the elbow to soak up his sway

static var _grips: Dictionary = {} ## mesh -> ledge to hold in the mesh's own space, per side

var _tow_shift := Vector3.ZERO ## how far the hips have moved to let the hand reach
var _tow_fold := 0.0 ## 0..1 bent at the waist for a low bumper
var _grip := Vector3.ZERO ## world point the fingers fold over
var _curls: Array[PackedInt32Array] = [] ## finger bones of the left hand, then the right


## The nearest thing to a handle on the back of a car: a ledge within reach of its tail, as close to
## GRIP_AT as the bodywork offers. Found once per model by probing its real triangles.
static func _find_grip(car: Node3D, tail: float, side: float) -> Dictionary:
	var shell: MeshInstance3D = null
	var biggest := 7.5 # cubic metres: past the headlight cones, short of the smallest car
	for found in car.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		if mi.mesh is ArrayMesh and mi.get_aabb().get_volume() > biggest:
			biggest = mi.get_aabb().get_volume()
			shell = mi
	if shell == null:
		return {}
	if not _grips.has(shell.mesh):
		_grips[shell.mesh] = {}
	var known: Dictionary = _grips[shell.mesh]
	if not known.has(side):
		var to_mesh := (car.global_transform.affine_inverse() * shell.global_transform).affine_inverse()
		if to_mesh.basis.is_equal_approx(Basis.IDENTITY) or to_mesh.basis.get_rotation_quaternion().get_angle() < 0.12:
			to_mesh = Transform3D(Basis.IDENTITY.scaled(to_mesh.basis.get_scale()), Vector3.ZERO) # as built, not mid-bounce on its springs
		var skin := shell.mesh.generate_triangle_mesh()
		var best := Vector3(side * GRIP_SIDE, GRIP_AT, tail) # a smooth tail: a palm flat on it
		var off := 9.0
		for step in 76:
			var y := 0.4 + step * 0.0125
			var rear := skin.intersect_segment(to_mesh * Vector3(side * GRIP_SIDE, y, tail + 1.0), to_mesh * Vector3(side * GRIP_SIDE, y, tail - 0.28))
			if rear.is_empty():
				continue
			var z := (to_mesh.affine_inverse() * (rear.position as Vector3)).z
			# is there a top to lay fingers on just inside that face?
			var top := skin.intersect_segment(to_mesh * Vector3(side * GRIP_SIDE, y + 0.08, z - 0.035), to_mesh * Vector3(side * GRIP_SIDE, y - 0.02, z - 0.035))
			if top.is_empty() or absf((to_mesh.basis.inverse() * (top.normal as Vector3)).normalized().y) < 0.5:
				continue # nothing there, or a slope the fingers would slide off
			var at := to_mesh.affine_inverse() * (top.position as Vector3)
			if absf(at.y - GRIP_AT) < off:
				off = absf(at.y - GRIP_AT)
				best = Vector3(at.x, at.y, z)
		known[side] = to_mesh * best
	return {"mesh": shell, "point": known[side]}


## The leading hand on the car: wrist below and behind the ledge, palm to the metal, fingers over it.
func _hold_car(inv: Transform3D, hand: int, s: float, delta: float) -> void:
	var target: Variant = skater.get("skitch_target")
	if target is Node3D and is_instance_valid(target) and (target as Node3D).is_inside_tree():
		var car := target as Node3D
		var live := car.get_global_transform_interpolated() if car.is_physics_interpolated_and_enabled() else car.global_transform
		var tail := _num("_skitch_tail", 2.3)
		var found := _find_grip(car, tail, -s)
		if found.is_empty():
			_grip = live * Vector3(-s * GRIP_SIDE, GRIP_AT, tail)
		else:
			var shell := found.mesh as MeshInstance3D
			_grip = live * (car.global_transform.affine_inverse() * shell.global_transform) * (found.point as Vector3)
	elif _skitch < 0.05:
		return
	var low := 1.0 - smoothstep(0.5, 0.85, _grip.y - skater.global_position.y)
	_tow_fold = _ease(_tow_fold, low, 6.0, delta)
	var left := hand == Humanoid.ARM_L
	var edge := inv * _stance.to_local(_grip)
	var up := (inv.basis * (global_basis.inverse() * Vector3.UP)).normalized()
	var ahead := (inv.basis * Vector3.FORWARD).normalized()
	ahead = (ahead - up * ahead.dot(up)).normalized()
	# the hand comes up at the ledge at a slant, so the wrist never has to fold right back
	var along := (up * 0.72 + ahead * 0.7).normalized()
	var palm := (ahead * 0.72 - up * 0.7).normalized()
	var wrist := edge - along * (KNUCKLE + 0.01) - palm * 0.04
	var shoulder := hero.bone_position("upper_arm.L" if left else "upper_arm.R")
	# he shifts his weight toward the car, and sinks for a low one, until the arm can reach
	var short := (wrist - shoulder).length() - ARM_REACH
	var pull := hero.transform.basis * (wrist - shoulder).normalized() * short
	# always easing back to his own stance, or he keeps whatever slump the first grab needed
	_tow_shift = _tow_shift.lerp(Vector3.ZERO, 1.0 - exp(-1.6 * delta)) + pull * minf(1.0, delta * 14.0)
	_tow_shift = _tow_shift.clamp(Vector3(-0.2, -0.36, -0.32), Vector3(0.2, 0.05, 0.12))
	hero.set_ik(hand, wrist, Vector3(-1.0 if left else 1.0, -0.6, 0.2), _skitch)
	var x := palm if left else -palm
	var rest := hero.skeleton.get_bone_global_rest(hero.skeleton.find_bone("hand.L" if left else "hand.R")).basis.orthonormalized()
	hero.set_ik_end(hand, (Basis(x, along, x.cross(along)) * rest.inverse()).get_rotation_quaternion())


func _close_hands(front_left: bool) -> void:
	for n in _curls.size():
		var closed := _skitch if (n == 0) == front_left else 0.0
		var way := -1.0 if n == 0 else 1.0
		for k in 2:
			hero.skeleton.set_bone_pose_rotation(_curls[n][k], Quaternion(Vector3.BACK, way * closed * (0.8 if k == 0 else 0.6)))


# ---------------------------------------------------------------- the jacket

static var _hem_mesh: ArrayMesh
static var _hem_skin: Skin

const HEM_TOP := 1.22 ## the coat moves with the chest above this
const HEM_LOW := 0.985 ## and ends here
const HEM_SWING := 0.5 ## radians

var _hem_bones: PackedInt32Array = []

## Leather grain, twill and pores, baked from his own maps by tools/hero_detail.py.
static func dress(person: Humanoid) -> void:
	if person.skeleton == null:
		return
	for found in person.skeleton.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		for i in body.get_surface_override_material_count():
			var m := body.get_active_material(i) as StandardMaterial3D
			if m == null or not (m.resource_name == "hero" or m.resource_name.begins_with("hero_head")):
				continue
			var part := "head" if m.resource_name.begins_with("hero_head") else "body"
			var normal := "res://assets/models/hero/%s_normal.webp" % part
			var orm := "res://assets/models/hero/%s_orm.webp" % part
			if not ResourceLoader.exists(normal) or not ResourceLoader.exists(orm):
				continue
			m.normal_enabled = true
			m.normal_texture = load(normal)
			m.roughness_texture = load(orm)
			m.metallic_texture = m.roughness_texture
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


## Give the jacket's hem four bones of its own. Humanoid already swings any bone called swing_*, so
## all this does is hand part of the hem's skin weights over to them.
func _loosen_hem() -> void:
	var skeleton := hero.skeleton
	if skeleton == null or skeleton.find_bone("swing_hem_0") >= 0:
		return
	var found := skeleton.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		return
	var body := found[0] as MeshInstance3D
	var source := body.mesh as ArrayMesh
	if source == null or body.skin == null or source.get_surface_count() == 0:
		return
	var k := hero.height / 1.8
	var hips := skeleton.find_bone("hips")
	var rest := skeleton.get_bone_global_rest(hips)
	var first := body.skin.get_bind_count()
	var hang: Array[Vector3] = [Vector3(-0.13, HEM_TOP, 0.13), Vector3(0.13, HEM_TOP, 0.13), Vector3(0.16, HEM_TOP, -0.09), Vector3(-0.16, HEM_TOP, -0.09)]
	var bones: Array[Transform3D] = []
	for n in 4:
		var bone := skeleton.add_bone("swing_hem_%d" % n)
		_hem_bones.append(bone)
		skeleton.set_bone_parent(bone, hips)
		var at := Transform3D(Basis.IDENTITY, hang[n] * k)
		skeleton.set_bone_rest(bone, rest.affine_inverse() * at)
		skeleton.reset_bone_pose(bone)
		var tip := skeleton.add_bone("hem_tip_%d" % n)
		skeleton.set_bone_parent(tip, bone)
		skeleton.set_bone_rest(tip, Transform3D(Basis.IDENTITY, Vector3(0, HEM_LOW - HEM_TOP, 0) * k))
		skeleton.reset_bone_pose(tip)
		bones.append(at)
	for title: String in ["hand.L", "hand.R"]:
		var hand := skeleton.find_bone(title)
		var chain := PackedInt32Array()
		var at := skeleton.get_bone_global_rest(hand)
		for joint in 2:
			var bone := skeleton.add_bone("curl_%d_%s" % [joint, title.right(1)])
			skeleton.set_bone_parent(bone, hand if joint == 0 else chain[0])
			var rest_here := Transform3D(Basis.IDENTITY, Vector3(0, KNUCKLE if joint == 0 else FINGER - KNUCKLE, 0))
			skeleton.set_bone_rest(bone, rest_here)
			skeleton.reset_bone_pose(bone)
			at = at * rest_here
			bones.append(at)
			chain.append(bone)
		_curls.append(chain)
	if _hem_mesh == null:
		var arms := PackedInt32Array()
		for n in first:
			var bone := body.skin.get_bind_bone(n)
			var title := skeleton.get_bone_name(bone) if bone >= 0 else String(body.skin.get_bind_name(n))
			if title.contains("arm") or title.contains("hand"):
				arms.append(n)
		_hem_mesh = _weigh_hem(source, first, k, arms, _hand_binds(body.skin, skeleton))
		_hem_skin = body.skin.duplicate() as Skin
		for n in 4:
			_hem_skin.add_bind(skeleton.find_bone("swing_hem_%d" % n), bones[n].affine_inverse())
		for n in 4:
			_hem_skin.add_bind(_curls[n / 2][n % 2], bones[4 + n].affine_inverse())
	if _hem_mesh == null:
		return
	var overrides: Array[Material] = []
	for i in source.get_surface_count():
		overrides.append(body.get_surface_override_material(i))
	body.mesh = _hem_mesh
	body.skin = _hem_skin
	for i in overrides.size():
		body.set_surface_override_material(i, overrides[i])
	hero._find_swings()


## Leather is stiff: however hard he is thrown about, the hem never flies past HEM_SWING.
func _rein_hem() -> void:
	var skeleton := hero.skeleton
	for bone in _hem_bones:
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var now := skeleton.get_bone_pose_rotation(bone)
		var angle := rest.angle_to(now)
		if angle > HEM_SWING:
			skeleton.set_bone_pose_rotation(bone, rest.slerp(now, HEM_SWING / angle))


## [bind index, rest transform inverted] for the left and right hand.
static func _hand_binds(skin: Skin, skeleton: Skeleton3D) -> Array:
	var out := []
	for title: String in ["hand.L", "hand.R"]:
		for n in skin.get_bind_count():
			var bone := skin.get_bind_bone(n)
			if (skeleton.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(n))) == title:
				out.append([n, skeleton.get_bone_global_rest(skeleton.find_bone(title)).affine_inverse()])
	return out


## Hand the part of each hand past the knuckles to its finger bones. True if this vertex was one.
static func _weigh_fingers(skin: PackedByteArray, v: int, point: Vector3, hands: Array, first: int) -> bool:
	for n in hands.size():
		var at := v * 16
		var held := 0
		for j in 4:
			if skin.decode_u16(at + j * 2) == int(hands[n][0]):
				held += skin.decode_u16(at + 8 + j * 2)
		if held < 58000:
			continue
		var p := (hands[n][1] as Transform3D) * point
		var palmward := p.x if n == 0 else -p.x
		if p.y < KNUCKLE - 0.012 or palmward > 0.07: # the thumb stays with the palm
			return false
		var a := smoothstep(KNUCKLE - 0.012, KNUCKLE + 0.018, p.y)
		var b := smoothstep(FINGER - 0.013, FINGER + 0.013, p.y)
		var binds := [int(hands[n][0]), first + n * 2, first + n * 2 + 1, 0]
		var parts := [1.0 - a, a * (1.0 - b), a * b, 0.0]
		for j in 4:
			skin.encode_u16(at + j * 2, binds[j])
			skin.encode_u16(at + 8 + j * 2, int(float(parts[j]) * 65535.0))
		return true
	return false


## A copy of the mesh whose jacket hem is partly skinned to binds `first`..`first + 3`.
static func _weigh_hem(source: ArrayMesh, first: int, k: float, arms: PackedInt32Array, hands: Array = []) -> ArrayMesh:
	var surfaces: Array = source.get("_surfaces")
	if surfaces.is_empty() or not (surfaces[0] as Dictionary).has("skin_data"):
		return null
	var surface: Dictionary = (surfaces[0] as Dictionary).duplicate()
	var skin: PackedByteArray = surface.skin_data
	var points: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if skin.size() != points.size() * 16:
		return null # not the plain four 16-bit bones and weights this knows how to edit
	for v in points.size():
		if _weigh_fingers(skin, v, points[v], hands, first + 4):
			continue
		var p := points[v] / k
		if p.y > HEM_TOP or p.y < HEM_LOW - 0.02:
			continue
		var at := v * 16
		var arm := 0
		for j in 4:
			if arms.has(skin.decode_u16(at + j * 2)):
				arm += skin.decode_u16(at + 8 + j * 2)
		if arm > 6000:
			continue
		var amount := (1.0 - smoothstep(HEM_LOW + 0.03, HEM_TOP, p.y)) * smoothstep(HEM_LOW - 0.02, HEM_LOW, p.y) * 0.6
		if p.z < -0.05:
			amount *= smoothstep(0.09, 0.115, absf(p.x)) # the tee between the zips stays on the belly
		if amount < 0.01:
			continue
		# two nearest of the four, blended across the back and round each side
		var right := smoothstep(-0.12, 0.12, p.x)
		var back := smoothstep(-0.09, 0.09, p.z)
		var share: Array[float] = [(1.0 - right) * back, right * back, right * (1.0 - back), (1.0 - right) * (1.0 - back)]
		var a := 0
		for n in 4:
			if share[n] > share[a]:
				a = n
		var b := (a + 1) % 4
		for n in 4:
			if n != a and share[n] > share[b]:
				b = n
		# keep the two strongest body bones
		var top := [0, -1]
		var weights: Array[int] = []
		for j in 4:
			weights.append(skin.decode_u16(at + 8 + j * 2))
		for j in range(1, 4):
			if weights[j] > weights[top[0]]:
				top[1] = top[0]
				top[0] = j
			elif top[1] < 0 or weights[j] > weights[top[1]]:
				top[1] = j
		var kept := maxf(float(weights[top[0]] + weights[top[1]]), 1.0)
		var binds := [skin.decode_u16(at + int(top[0]) * 2), skin.decode_u16(at + int(top[1]) * 2), first + a, first + b]
		var split := share[a] / maxf(share[a] + share[b], 0.001)
		var parts := [(1.0 - amount) * weights[top[0]] / kept, (1.0 - amount) * weights[top[1]] / kept, amount * split, amount * (1.0 - split)]
		for j in 4:
			skin.encode_u16(at + j * 2, binds[j])
			skin.encode_u16(at + 8 + j * 2, int(float(parts[j]) * 65535.0))
	surface.skin_data = skin
	# per-bone culling boxes only cover the bones that were there before
	var boxes: Array = (surface.get("bone_aabbs", []) as Array).duplicate()
	if not boxes.is_empty():
		while boxes.size() < first + (8 if not hands.is_empty() else 4):
			boxes.append(AABB(Vector3(-0.25, -0.3, -0.25) * k, Vector3(0.5, 0.35, 0.5) * k))
		surface.bone_aabbs = boxes
	surfaces = surfaces.duplicate()
	surfaces[0] = surface
	var out := ArrayMesh.new()
	out.set("_surfaces", surfaces)
	return out if out.get_surface_count() == source.get_surface_count() else null
