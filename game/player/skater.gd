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
signal stumbled(reason: String) ## a bad landing saved: half the points, most of the speed gone
signal flow_changed(level: int)

enum State {GROUND, AIR, GRIND, MANUAL, WALLRIDE, SKITCH, BAIL}

const ACTIONS: PackedStringArray = ["fwd", "back", "left", "right", "ollie", "flip", "grab", "grind", "boost", "overclock", "manual", "attack", "blast", "interact", "respawn"]

# Ground
const CRUISE := 9.0
const BOOST_CAP := 16.0
const PUMP_CAP := 17.5
const MAX_SPEED := 22.0
const PUSH_PERIOD := 0.55 ## the beat of the thrust (PUSH_ACCEL); the leg keeps its own time, _stride()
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
const HEAD_ON_STUMBLE := 7.0 ## m/s square into a flat wall from which he stumbles off it instead of bouncing
const SMACK_LAND := 0.8 ## seconds after such a blow in the air within which the landing is that stumble
const STALL_TIME := 0.4 ## seconds left standing against something before he pushes himself off it
const AIR_REBOUND := 3.0
const SPIN_COUNTS := 45.0 ## degrees of player spin before a crooked landing can bail
const MAGNET_APEX := 0.9
# Weight and feel
const LEAN_TAU := 0.03 ## steering shapes in over this, but is non-zero on the very first tick
const LEAN_TAU_FAST := 0.085 ## at speed the board waits for the weight: he leans, then it bites
const SWING_FROM := 0.2 ## radians in one tick: more than any stick can do
const SWING_TAU := 0.07
const STEP_FROM := 0.12 ## metres up or down in one tick that his speed does not explain
const STEP_TAU := 0.045
const WALL_CLOSE := 8.0 ## m/s sideways onto the wall when a wallride catches
const WEIGHT_TAU := 0.05 ## his weight goes over first
const CARVE_SCRUB := 3.0 ## m/s2 a full-lock turn costs flat out; nothing near cruising speed, he needs that for the next bank
const CARVE_GIVE := 0.85 ## share of it that comes back when he stands the board up again
const CARVE_BANK_MAX := 2.5 ## m/s
const CARVE_TAU := 0.055 ## velocity swings round after the board by about this much
const APEX_BAND := 1.4 ## m/s either side of the top of an air
const APEX_GRAVITY := 0.7
const GRAVITY_DROP := 25.0 ## past the apex: heavier than the way up
## Airs are flown faster than the clock: the path through space, and so every gap, stays exactly the same,
## but he snaps up, does not hover at the top, and comes down with his weight.
const PACE_RISE := 1.1
const PACE_FALL := 1.3
const PACE_TAP := 1.1 ## and a tapped ollie quicker again: about 0.46 s, where a real one takes 0.37 to 0.5
const PACE_VERT := 1.12 ## coming down a vert wall: the hang up there is the point of it
const PUMP_GAIN := 2.4 ## m/s per radian of transition ridden while compressed
const SPIN_IN := 0.065
const SPIN_OUT := 0.11 ## spin keeps going a moment after the stick lets go
const LAND_DIP := 0.2 ## share of speed swallowed by a heavy landing, given straight back
const SLIDE_MAX := 1.15
const SLIDE_BITE := 0.8 ## how much harder the brakes bite with the board fully across
const PEEL_TIME := 0.34 ## seconds before a square hit that he starts turning along the wall
const PEEL_RATE := 330.0
const BANK_KEEP := 0.5 ## share of his forward speed that always survives a landing on a slope
const PLAIN_OUT := 3.0 ## airs up a wall without a trick, and the next lip lets him out
const PLAIN_STEER := 0.5 ## one he steered in counts for this much: he may be spinning on purpose, or looking for the way out
const RIM_TIME := 0.08 ## seconds pushing against a low edge without getting anywhere
const BEND_TIME := 1.1 ## a blow struck beside a wall: for this long his line comes away from it, towards who is left,
const BEND_RATE := 1.0 ## this fast (rad/s)
const BEND_MOST := 0.8 ## and no further than this in all
const JAM_TIME := 0.25
const LEDGE_HOP := 0.42 ## an air that clips an edge by less than this rolls up onto it
const CORNER_LOCK := 0.25 ## steering is ignored this long after being turned out of a corner
const WOBBLE_FROM := 13.5
const ROLL_DRAG := {"asphalt": 0.75, "concrete": 0.45, "ramp": 0.25, "wood": 0.3, "metal": 0.3, "grit": 1.0}
const BASH_TAP := 0.25 ## grab let go this quickly on the ground is a board bash (pad players have no attack button)
const FLOW_STEP := 3 ## clean tricks per Flow level
const FLOW_MAX := 3
const FLOW_SPEED := 0.05 ## top speed per level
const FLOW_IDLE := 10.0 ## seconds without a trick before a level drains
const RAIL_MEMORY := 4.0 ## back on the same rail this soon continues the trick
const LIP_NAMES := {"": ["Axle Stall", "axle_stall"], "fwd": ["Nose Stall", "nose_stall"], "back": ["Tail Stall", "tail_stall"],
	"left": ["Rock to Fakie", "rock"], "right": ["Disaster", "disaster"]}
# Air
const POP_MIN := 4.6
const POP_MAX := 8.2
const CROUCH_TIME := 0.45
const COYOTE := 0.11
const JUMP_BUFFER := 0.13
const FLIP_HURRY := 1.4 ## the last of a flip may run this much faster to be caught before the wheels touch
const FLIP_CAUGHT := 0.9 ## share of a flip at which the shoes are back on the deck: the catch sounds, and landing is clean
const GRAVITY_RISE := 17.0
const GRAVITY_FALL := 21.0
const SPIN_RATE := 420.0
const VERT_NORMAL_Y := 0.57
const VERT_BOOST := 2.2
const VERT_MAX := 12.5
const OFF_THE_END := 6.0 ## m/s along a ramp that carry him off its end instead of back onto it
const VERT_MARGIN := 0.7 ## metres of ramp kept to the side of the landing
const ASSIST_TIME := 0.2
const YAW_CLEAN := 35.0
const YAW_SKETCHY := 60.0
const MISMATCH_BAIL := 65.0
const STUMBLE_YAW := 82.0 ## crooked up to here, or a flip half caught, is saved by a stumble...
const STUMBLE_FLIP := 0.4
const STUMBLE_EVERY := 3.0 ## ...but only one in this many seconds
const WHY := {"yaw": "Landed sideways", "flip": "Board still flipping", "tilt": "Landed off balance", "drop": "Dropped too far",
	"wall": "Hit the wall", "balance": "Lost balance", "manual": "Lost the manual", "hit": "Knocked down"}
const HARD_DROP := 9.0
# Grind / balance / wall
const GRIND_RADIUS := 1.5
const GRIND_RADIUS_DESCEND := 2.2
const GRIND_BUFFER := 0.25
const GRIND_MIN_SPEED := 8.0
const GRIND_ACCEL := 1.5
const GRIND_MAX_SPEED := 17.0
const GRIND_BLEND_MAX := 0.16 ## seconds onto a lip or a post
## A rail is caught from up to two metres off. He is his own weight's way onto it: the last bit of the air bends into
## its line, and only when the trucks are on it does it spark, sound and score.
const REACH_MIN := 0.07 ## seconds
const REACH_MAX := 0.28
const REACH_PER_M := 0.1
const REACH_SHARE := 0.35 ## of what is left of the rail, at most: a short one is still a grind
const IDLE_DECEL := 5.0 ## coast-to-stop while input is disabled
const SKITCH_GAP := 0.4 ## from the car's tail to the middle of the board: hand on the boot, nose clear
const RAIL_COOLDOWN := 0.25
const BALANCE_FREE := 1.2
const WALLRIDE_TIME := 1.1
const WALLRIDE_REACH := 0.9
const WALLRIDE_GRAVITY := 6.0
# Misc
const BAIL_TIME := 1.5 ## long enough for the fall to be seen; a tap on ollie gets him up sooner
const BAIL_MIN := 0.36
const BAIL_DRAG := 2.5 ## a body on the road brakes by this share of its speed a second (hard at first) ...
const BAIL_GRIP := 4.0 ## ... and by this much besides, so it does come to rest
const BAIL_CARRY := 6.0 ## what he would still have had rolling on: that, not the body's speed, is what he gets up with
const BAIL_CLEAR := 0.7 ## the sprawled body's radius: keep that far off walls
const BAIL_PAST := 0.75 ## how far to one side of a pole ahead a fall is sent
const BAIL_POLE := 0.55 ## and this far off the middle of a pole, which stops nobody on a board
const INVULN := 0.8
const OVERCLOCK_COST_MIN := 0.35
const OVERCLOCK_DRAIN := 0.2 ## a full meter lasts 5 s
const OVERCLOCK_CORE := 0.2 ## and a fifth of that longer per level of the Overclock Core: 10 s at level 5
const OVERCLOCK_FILL := 0.25 ## share of anything earned while it runs that goes back in the meter
const OVERCLOCK_REFILL := 0.5 ## most it can win back in one go: a full meter lasts 5 s, 7.5 at best
const OVERCLOCK_GIFT := 0.33 ## a single award this big is a scripted refill (the boss fight): kept whole
const OVERCLOCK_SLOW := 0.45
const ATTACK_TIME := 0.35
const BLAST_REPEAT := 0.25
const BOUNDS := 175.0
const BODY_HEIGHT := 0.65

## Axes are for a regular rider, chest to +X, nose to -Z. A kickflip drops the heel edge (-X), so it turns
## about +Z; the shove-its scoop the tail to his heels, about -Y. A hardflip is a kickflip that stands on
## its tail between his legs: nose up is +X. _start_flip mirrors them for a switch stance.
const FLIPS := {
	"": ["Kickflip", "kickflip", 0.50, 300, Vector3(0, 0, 1)],
	"left": ["Heelflip", "heelflip", 0.50, 320, Vector3(0, 0, -1)],
	"back": ["360 Shove-It", "shove", 0.45, 380, Vector3(0, -1, 0)],
	"fwd": ["Tre Flip", "treflip", 0.55, 700, Vector3(0.0, -0.707, 0.707)],
	"right": ["Hardflip", "hardflip", 0.50, 500, Vector3(0.707, 0.0, 0.707)],
	# The same presses, told apart by what the rider does with them (_variant): spinning, or riding switch.
	"fs_shove": ["FS Pop Shove-It", "fs_shove", 0.45, 380, Vector3(0, 1, 0)],
	"bigspin": ["Bigspin", "bigspin", 0.45, 550, Vector3(0, -1, 0)],
	"fs_bigspin": ["FS Bigspin", "bigspin", 0.45, 550, Vector3(0, 1, 0)],
	"bigflip": ["Big Flip", "bigflip", 0.55, 900, Vector3(0, 0, 1)],
	"fakie_flip": ["Fakie Flip", "fakie_flip", 0.50, 340, Vector3(0, 0, 1)],
	"fakie_tre": ["Fakie Tre Flip", "fakie_tre", 0.55, 760, Vector3(0.0, 0.707, 0.707)],
	"halfcab": ["Halfcab Flip", "halfcab_flip", 0.50, 450, Vector3(0, 0, 1)],
	# Off the ground with a foot down: hold ollie, tap flip, let go.
	"no_comply": ["No Comply", "no_comply", 0.42, 250, Vector3(0, 1, 0)],
	"boneless": ["Boneless", "boneless", 0.50, 350, Vector3(0, 1, 0)],
}
const FLIP_BOARD := {"bigspin": 0.5, "fs_shove": 0.5, "no_comply": 0.0, "boneless": 0.0} ## turns of the board as seen from the rider, if not one
const HALF_TURN: PackedStringArray = ["bigspin", "bigflip", "halfcab_flip", "no_comply"] ## the 180 is part of the trick
const PLANTS: PackedStringArray = ["no_comply", "boneless"]
const PLANT_TIME := 0.07 ## seconds the foot is down before he goes
const BONELESS_WAIT := 0.35
const BONELESS_POP := 0.35 ## m/s more than an ollie: he jumps off a leg and carries the board in his hand
const SPIN_MEANT := 15.0 ## degrees with the stick still over: he means to spin
const SPIN_SET := 50.0 ## and with it let go again
const VARIANT_BY := 0.55 ## share of a flip by which the spin must have begun to make it another trick
const SIDE_TAP := 0.3
const GRABS := {"": "Melon", "right": "Indy", "fwd": "Nosegrab", "back": "Tailgrab", "left": "Method"}

var state: State = State.GROUND
var speed := 0.0
var up_normal := Vector3.UP
var heading := Vector3.FORWARD
var air_time := 0.0
var _pop_pace := 1.0
var _flip_hurry := 1.0
var air_pace := 1.0 ## how much faster than the clock this air is being flown (1 on the ground)
var air_height := 0.0
var switch_stance := false
var crouch := 0.0
var lean := 0.0
var balance := 0.0
var flip_t := 0.0
var flip_kind := ""
var flip_axis := Vector3(0, 0, 1)
var flip_board := 1.0 ## turns the board makes about it, seen from the rider
var plant_kind := "" ## "no_comply" | "boneless": armed on the ground, he goes when ollie is let go
var _back_wait := 0.0
var plant_t := 0.0 ## 0..1 while the foot is down, still on the ground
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
var _tow_t := 0.0
var _skitch_tail := 0.0 ## how far behind the car's own centre its bodywork ends
var push_phase := 0.0 ## 0..1 through one stroke of the back leg, 0 while he rides on both feet
var _thrust_phase := 0.0
var _stride_long := 0.8 ## seconds this stroke takes
var _stride_rest := 0.0 ## seconds on both feet before the next
var _stride_brisk := 0 ## quick strokes left to get going
var _stride_n := 0
var _stride_tick := 0 ## physics frame it was last run: a gap means he left the ground
var vert := false ## in vert air off a transition
var flow := 0 ## 0..3 momentum level
var manual_kind := "" ## "manual" | "nose"
var body_varial_t := 0.0 ## 0..1 while the body spins over a still board (0 idle)
var wide_shot := false ## on a big gap: the camera steps back
# for animation and camera
var turn_input := 0.0 ## -1..1, the steering as the body feels it (+ right)
var carve_load := 0.0 ## 0..1, a hard turn at speed: wheels scrubbing
var _bank_t := 0.0 ## seconds since a bank or transition still count as one
var _carve_bank := 0.0 ## speed the turn owes him
var carve_g := 0.0 ## lateral load of the carve in g (+ right)
var surface_kind := "concrete" ## asphalt | concrete | ramp | wood | metal | grit
var land_impact := 0.0 ## 0..1, jumps on touchdown and drains in 0.4 s
var stumble_t := 0.0 ## 1 on a saved bad landing, drains in half a second
var slide_angle := 0.0 ## radians the board is turned across the travel line in a powerslide (+ left)
var look_target := Vector3.ZERO ## the next rail or enemy ahead, for eyes and lens
var pop_squash := 0.0 ## 1 for the two frames after a pop, then snaps away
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
var _vert_in := INF ## how far inside the lip the wall is, half a metre down; INF: no wall found, nothing to follow
var _plain_airs := 0.0 ## times he came up a wall in a row without touching a trick button on it
var _plain_steered := false
var _plain_at := -99.0
var _vert_t := 0.0
var _clock_meter := 0.0 ## the meter as Overclock last left it
var _clock_refill := 0.0
var _vert_lost := false ## the ramp is no longer under him: a flat landing it is, and a stumble at worst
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
var _rail_blend_time := GRIND_BLEND_MAX
var reach_t := 0.0 ## 0..1 on the way onto a rail he has caught, for the pose; 0 = not on the way to one
var reach_kind := "" ## and the grind it will be
var _reach_rail: Rail
var _reach_d := 0.0 ## where along it he is by now (before its end: the line carried on)
var _reach_speed := 0.0
var _reach_time := 0.1
var _reach_from := Vector3.ZERO
var _reach_vel := Vector3.ZERO
var _reach_title := ""
var _grind_yaw := 0.0
var _rail_cool := 0.0
var _last_rail: Rail
var _balance_vel := 0.0
var _manual_t := 0.0
var _stale: Dictionary = {} ## directions already down when a balance began: they do nothing to it until let go once
var _revert_t := 0.0
var _wall_n := Vector3.ZERO
var _wall_t := 0.0
var _wall_gap := 0.0 ## still to close when a wallride catches the wall from a little way off
var _seen_fwd := Vector3.ZERO
var _seen_pos := Vector3.INF
var step_lag := 0.0 ## metres he is shown under where he stands, dying away: a ledge rolled up in one tick is climbed, not jumped
var _swing := 0.0 ## radians the board is shown behind his path, dying away
var _tick := 1.0 / 120.0
var _wall_used := false
var _smack_at := -9.0 ## when he last met a flat wall square and fast in the air
var _smack_n := Vector3.ZERO
var _still_t := 0.0 ## standing against something with nothing to do
var _off_t := 0.0 ## pushing off it, for this much longer
var _off_way := Vector3.ZERO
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
var _bail_steered := false
var _bail_carry := Vector3.ZERO ## level speed the player gets back as he stands up
var _switching := false
var _flow_run := 0
var _flow_idle := 0.0
var _clock := 0.0
var _rail_memory: Dictionary = {} ## rail instance id -> [time, combo id, entry index]
var _grind_entry := -1
var _stall := "" ## "" | "lip" | "natas": standing on a coping or a post
var _flip_p := 0.0
var _flip_turns := 1
var _flip_key := ""
var _spin_goal := 0.0 ## degrees a trick with a half turn in it finishes by itself
var _spin_left := 0.0 ## seconds it has for that
var _spin_named := false ## the trick's name already says the half turn
var _side_t := [9.0, 9.0] ## seconds since the stick was last held left, right
var _tweaked := false
var _popped_flat := false
var _carve_pending := 0.0 ## heading rotation the velocity has not caught up with yet
var _rebound := 0.0 ## speed a landing is holding back
var _rebound_rate := 0.0
var _rebound_wait := 0.0
var _squash_t := 0.0
var _slide_side := 1.0
var _bounce_at := Vector3.ZERO
var _bounce_t := -9.0
var _grab_tap := -1.0 ## seconds grab has been down on the ground; -1 = not a tap candidate
var _landing_soon := false
var _look_t := 0.0
var _surface_t := 0
var _recent_speed := 0.0 ## ground speed over the last moments, for the no-dead-stop guard
var _hang_at := Vector3.ZERO
var _pin_at := Vector3.ZERO
var _pin_t := 0.0
var _pins := 0
var _corner_t := 0.0
var _peel_at := -9.0
var _peel_way := Vector3.ZERO
var _peel_chosen := false
var _stumble_at := -9.0
var _landed_at := -9.0
var _wall_age := 9.0 ## seconds since the body last met a wall
var _hang_t := 0.0
var _rim := Vector3.ZERO ## way off the low edge his shins are against this tick
var _rim_t := 0.0
var _bend_t := 0.0
var _bend_left := 0.0
var _jam_t := 0.0
var _hang_touch := -9.0
var _hang_n := Vector3.UP
var _lip_used := false ## grind must be let go before another lip stall
var _used_posts: Array[Rail] = [] ## spun on since last touching the ground: no re-catch
var _latched: Dictionary = {} ## actions pressed since the last tick, so quick taps survive hit-stop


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


func _unhandled_input(event: InputEvent) -> void:
	if use_virtual_input or not _input_enabled or event is InputEventMouseMotion:
		return
	for a in ACTIONS:
		if event.is_action_pressed(a):
			_latched[a] = true


# --- public API ---------------------------------------------------------------

func teleport(pos: Vector3, facing: Vector3) -> void:
	_leave_special_states()
	if overclock:
		_end_overclock()
	attacking_t = 0.0
	_bend_t = 0.0
	_blast_t = 0.0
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
	_clear_air_tricks()
	_magnet = false
	_switching = false
	wide_shot = false
	_rail_memory.clear()
	_used_posts.clear()
	_plain_airs = 0.0
	_set_flow(0)
	_flow_run = 0
	_recent_speed = 0.0
	_carve_pending = 0.0
	_bank_t = 0.0
	_seen_fwd = Vector3.ZERO
	_swing = 0.0
	_seen_pos = Vector3.INF
	step_lag = 0.0
	_wall_gap = 0.0
	_rebound = 0.0
	slide_angle = 0.0
	turn_input = 0.0
	carve_g = 0.0
	carve_load = 0.0
	_carve_bank = 0.0
	land_impact = 0.0
	_squash_t = 0.0
	_safe_pos = pos
	_safe_heading = heading
	stumble_t = 0.0
	_stumble_at = -9.0
	tricks.bank() # being moved is not a mistake: he keeps what he had
	_set_state(State.GROUND)
	_apply_basis()
	reset_physics_interpolation()
	teleported.emit()


var hit_from := Vector3.ZERO ## where the last blow came from; RiderVisual lets him fall away from it


func on_hit(amount: float, from: Vector3 = Vector3.ZERO) -> void:
	if state == State.BAIL or _invuln > 0.0:
		return
	var away := global_position - from
	away.y = 0.0
	away = away.normalized()
	Juice.shake(clampf(amount * 0.02, 0.1, 0.6))
	hit_from = from
	if amount >= 10.0:
		# whatever he had towards the man who hit him is stopped by the blow, then he is sent the other way
		velocity += away * (4.0 + 0.8 * maxf(-velocity.dot(away), 0.0))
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
	_rebound = 0.0
	_carve_pending = 0.0
	slide_angle = 0.0
	_leave_special_states()
	_clear_air_tricks()
	vert = false
	bail_t = BAIL_TIME
	_bail_elapsed = 0.0
	_bail_steered = false
	_choose_side()
	_bail_carry = Vector3(velocity.x, 0.0, velocity.z)
	crouch = 0.0
	balance = 0.0
	boosting = false
	if tricks.active() and WHY.has(reason):
		G.toast.emit(WHY[reason], "bad")
	tricks.lose()
	_flow_run = 0
	_set_flow(0)
	_magnet = false
	_switching = false
	wide_shot = false
	_set_state(State.BAIL)
	Juice.shake(0.55)
	Juice.hitstop(0.07)
	Juice.rumble(0.6, 0.9, 0.3)
	_sfx("bail")
	G.bailed.emit()


## How hard the rider is steering or braking right now, 0..1.
func steering() -> float:
	return maxf(absf(_strength("right") - _strength("left")), _strength("back"))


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
		_drop_plant()


# --- main step ----------------------------------------------------------------

## One simulation tick. Public so tests and capture tools can drive it deterministically.
func step(delta: float) -> void:
	_read_input()
	var dt := delta
	if overclock:
		# The world runs at OVERCLOCK_SLOW; the player claws most of that back.
		dt = delta * clampf(lerpf(1.0, 1.0 / maxf(Engine.time_scale, 0.05), 0.6), 1.0, 1.8)
	_tick = dt
	_timers(dt, delta)
	if _pressed("respawn"):
		_respawn()
	_actions(dt, delta)
	if state != State.AIR:
		air_pace = 1.0
	match state:
		State.GROUND, State.MANUAL:
			_ground(dt)
		State.AIR:
			# (on the way onto a rail back to the clock's own pace, or he would brake as he touches it)
			air_pace = _pace() if _reach_rail == null else lerpf(air_pace, 1.0, 1.0 - exp(-dt / 0.04))
			_air(dt * air_pace)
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
	_recent_speed = maxf(Vector2(velocity.x, velocity.z).length(), _recent_speed - 30.0 * dt)
	tricks.double = overclock
	tricks.tick(dt, state != State.GROUND and state != State.BAIL)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.1
		_find_look_target()
	_apply_basis()
	_audio()


## Where the eyes go: an enemy just ahead, else the next rail, else down the line.
func _find_look_target() -> void:
	var dir := _flat(velocity, heading)
	var pos := global_position
	look_target = pos + dir * 8.0 + Vector3.UP
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd != null:
		var best := 12.0
		for a: Variant in crowd.get("actors"):
			if not is_instance_valid(a) or not (a as Node).get("hostile"):
				continue
			var at: Vector3 = (a as Node3D).global_position
			var to := at - pos
			if to.length() < best and to.normalized().dot(dir) > 0.4:
				best = to.length()
				look_target = at + Vector3.UP * 1.4
		if best < 12.0:
			return
	if state == State.GRIND and rail != null:
		look_target = rail.sample(_rail_d + grind_dir * 5.0)
		return
	var city: Node = G.city
	if city != null and city.has_method("find_rail") and speed > 3.0:
		var found: Dictionary = city.call("find_rail", pos + dir * 5.0, velocity, 3.5)
		if not found.is_empty():
			look_target = found.point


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
	_side_t[0] = 0.0 if _held("left") else _side_t[0] + dt
	_side_t[1] = 0.0 if _held("right") else _side_t[1] + dt
	_corner_t = maxf(0.0, _corner_t - dt)
	turn_input = lerpf(turn_input, _strength("right") - _strength("left") if _corner_t <= 0.0 else 0.0, 1.0 - exp(-dt / (lerpf(LEAN_TAU, LEAN_TAU_FAST, smoothstep(8.0, 13.0, speed)) if state == State.GROUND else LEAN_TAU)))
	stumble_t = move_toward(stumble_t, 0.0, dt * 2.0)
	land_impact = move_toward(land_impact, 0.0, dt * 2.5)
	pop_squash = 1.0 if _squash_t > 0.0 else move_toward(pop_squash, 0.0, dt * 20.0)
	_clock += dt
	if flow > 0:
		_flow_idle += dt
		if _flow_idle > FLOW_IDLE:
			_flow_run = (flow - 1) * FLOW_STEP
			_set_flow(flow - 1)
	if _pressed("grind"):
		_grind_buffer = GRIND_BUFFER
	if _pressed("manual"):
		_manual_buffer = 0.2
	if _pressed("flip"):
		_flip_buffer = 0.15


func _actions(dt: float, real: float) -> void:
	if overclock:
		# Doubled points and takedowns must not feed it for ever: a quarter counts, up to a limit.
		var gained := G.special - _clock_meter
		if gained - tricks.fed >= OVERCLOCK_GIFT:
			gained = tricks.fed
		tricks.fed = 0.0
		if gained > 0.0:
			var kept := minf(gained * OVERCLOCK_FILL, OVERCLOCK_REFILL - _clock_refill)
			_clock_refill += kept
			G.add_special(kept - gained)
		G.add_special(-OVERCLOCK_DRAIN / (1.0 + OVERCLOCK_CORE * G.upgrade("overclock")) * real / maxf(Engine.time_scale, OVERCLOCK_SLOW))
		_clock_meter = G.special
		if G.special <= 0.0:
			_end_overclock()
	elif _pressed("overclock") and G.special >= OVERCLOCK_COST_MIN and state != State.BAIL:
		overclock = true
		_clock_meter = G.special
		_clock_refill = 0.0
		tricks.fed = 0.0
		Juice.set_slow(OVERCLOCK_SLOW, "overclock")
		G.overclock_changed.emit(true)
		_sfx("overclock_on")
	if attacking_t > 0.0:
		attacking_t += dt / ATTACK_TIME
		if attacking_t >= 1.0:
			attacking_t = 0.0
	if state == State.BAIL:
		return
	if vert or up_normal.y < 0.9:
		for a: String in ["ollie", "flip", "grab", "grind", "manual"]:
			if _held(a):
				_plain_airs = 0.0
	var grounded := state == State.GROUND or state == State.MANUAL
	if not grounded:
		_grab_tap = -1.0
	elif _pressed("grab"):
		_grab_tap = 0.0
	elif _grab_tap >= 0.0:
		_grab_tap += dt
	var tapped := _released("grab") and _grab_tap >= 0.0 and _grab_tap <= BASH_TAP
	if _released("grab"):
		_grab_tap = -1.0
	if (_pressed("attack") or tapped) and attacking_t == 0.0:
		attacking_t = 0.001
		if state != State.GRIND and speed < BOOST_CAP:
			velocity += heading.slide(up_normal).normalized() * 3.0
		attacked.emit()
		if state == State.GROUND and (_bend_t <= 0.0 or _bend_left <= 0.0):
			_bend_t = BEND_TIME
			_bend_left = BEND_MOST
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
	# Pulled back while he is loading a pop it may be a boneless: the brakes wait for that, not for long.
	# (whichever of the two buttons comes first)
	var both := back > 0.3 and _held("ollie") and (_pressed("back") or _pressed("ollie") and absf(slide_angle) < 0.6)
	_back_wait = 0.0 if back <= 0.3 else BONELESS_WAIT if both else maxf(0.0, _back_wait - dt)
	var braking := not manual and back > 0.3 and spd > 0.4 and _back_wait <= 0.0 and plant_kind != "boneless"
	var turn := lerpf(TURN_SLOW, TURN_FAST, clampf((spd - 3.0) / 11.0, 0.0, 1.0))
	if braking:
		turn *= 1.6
	# The board answers the stick at once; the velocity swings round after it.
	var rot := -turn_input * deg_to_rad(turn) * dt + (_bend(dt, steer) if not braking else 0.0)
	heading = _rot(heading, up, rot).normalized()
	_carve_pending += rot
	var swing := _carve_pending * (1.0 - exp(-dt / CARVE_TAU))
	velocity = _rot(velocity, up, swing)
	_carve_pending -= swing
	carve_g = lerpf(carve_g, -(swing / dt) * spd / 9.81, 1.0 - exp(-14.0 * dt))
	lean = lerpf(lean, steer * clampf(spd / 9.0, 0.3, 1.0), 1.0 - exp(-dt / WEIGHT_TAU))

	# Powerslide: the board comes round across the line of travel, then snaps back.
	if absf(turn_input) > 0.25:
		_slide_side = signf(turn_input)
	if braking and spd > 3.0:
		slide_angle = move_toward(slide_angle, -_slide_side * SLIDE_MAX * clampf(spd / 8.0, 0.0, 1.0), 9.0 * dt)
	elif manual or back <= 0.3 or absf(slide_angle) < 0.35 or _back_wait > 0.0 or plant_kind == "boneless": # else he stops, and stands, side on
		slide_angle = lerpf(slide_angle, 0.0, 1.0 - exp(-dt / 0.09))

	# Grip: kill sideways velocity fast (a powerslide drifts a little).
	var travel := _rot(heading, up, -_carve_pending)
	var along := travel * velocity.dot(travel)
	var side := velocity - along
	velocity = along + side * exp(-(6.0 if braking else SIDE_GRIP) * dt)

	# A hard turn at speed loads the board: the wheels scrub, and standing it up again springs him out of the turn.
	# (Not between two banks: there he lives on the speed he carries across.)
	_bank_t = 1.5 if up.y < 0.9 else _bank_t - dt
	carve_load = smoothstep(1.2, 2.2, absf(carve_g)) * smoothstep(10.5, 13.0, spd) if not braking and not manual and _bank_t <= 0.0 else 0.0
	if carve_load > 0.05:
		var lost := CARVE_SCRUB * carve_load * dt
		velocity -= velocity.normalized() * lost
		_carve_bank = minf(_carve_bank + lost * CARVE_GIVE, CARVE_BANK_MAX)
	elif _carve_bank > 0.0:
		var give := minf(_carve_bank, 5.0 * dt)
		_carve_bank = 0.0 if braking else _carve_bank - give
		velocity += velocity.normalized() * give

	var mult := (1.0 + 0.06 * G.upgrade("speed")) * (1.0 + FLOW_SPEED * flow)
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
		velocity = velocity.move_toward(Vector3.ZERO, BRAKE_DECEL * (0.65 + SLIDE_BITE * absf(slide_angle) / SLIDE_MAX) * back * dt)
		_thrust_phase = 0.0
	elif not manual and fwd > 0.2 and up.y > 0.7 and spd < CRUISE * mult:
		if spd < 0.5:
			velocity = heading * START_SPEED
		_thrust_phase = fposmod(_thrust_phase + dt / PUSH_PERIOD, 1.0)
		var burst := 1.0 if _thrust_phase < 0.6 else 0.45
		velocity += heading * minf(PUSH_ACCEL * burst * fwd * mult * dt, CRUISE * mult - spd)
	else:
		_thrust_phase = 0.0
		velocity = velocity.move_toward(Vector3.ZERO, (float(ROLL_DRAG.get(surface_kind, COAST_FRICTION)) if _input_enabled else IDLE_DECEL) * dt)

	_stride(dt, not braking and not manual and up.y > 0.7 and crouch < 0.02 and attacking_t <= 0.0, fwd > 0.2 and velocity.length() < CRUISE * mult + 0.2, velocity.length(), CRUISE * mult)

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

	if _rebound > 0.0:
		_rebound_wait -= dt
		if braking:
			_rebound = 0.0
		elif _rebound_wait <= 0.0:
			var give := minf(_rebound, _rebound_rate * dt)
			velocity += heading * give
			_rebound -= give

	_unstick(dt, fwd > 0.2 or absf(steer) > 0.2, braking)
	_unpin(dt, fwd > 0.2 and not braking)
	_push_off(dt, braking)
	if not boosting and not braking and not _held("interact"):
		_peel(dt, steer)

	if _ollie_ground(dt):
		return
	if _ground_extras(dt):
		return

	_rim = Vector3.ZERO
	var was := global_position
	_move(velocity * dt)
	if state == State.BAIL:
		return
	# His shins on the top edge of a low box read as floor: he would ride on the spot against it for ever.
	var made := (global_position - was).slide(up).length()
	_rim_t = _rim_t + dt if _rim != Vector3.ZERO and velocity.length() > 2.0 and made < velocity.length() * dt * 0.25 else 0.0
	_jam_t = _jam_t + dt if velocity.length() > 4.0 and made < velocity.length() * dt * 0.25 else 0.0
	if _rim_t > RIM_TIME:
		_off_the_rim(steer)
	elif _jam_t > JAM_TIME: # wedged some other way: all that speed and going nowhere
		_jam_t = 0.0
		_hop_out()
		return
	_follow_ground(dt)


## Fighting his way along a wall he struck, missed the rest and rode on beside it with nothing to do. After a blow his
## line leans off the wall, towards the nearest one left. Any push of the stick has the last word.
func _bend(dt: float, steer: float) -> float:
	if _bend_t <= 0.0:
		return 0.0
	_bend_t -= dt
	if absf(steer) > 0.15 or speed < 3.0 or up_normal.y < 0.95:
		_bend_t = 0.0
		return 0.0
	var chest := global_position + Vector3.UP
	var right := heading.cross(Vector3.UP).normalized()
	var side := 0.0
	for way: float in [1.0, -1.0]:
		var hit := _cast(chest, chest + right * way * 2.0)
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.4:
			side = way
	var man := _nearest_enemy(12.0) if side != 0.0 or _bend_left < BEND_MOST else null
	if man == null:
		return 0.0
	var to := _flat(man.global_position - global_position, heading)
	var off := heading.signed_angle_to(to, Vector3.UP)
	if side != 0.0 and signf(off) != side or absf(off) < 0.12: # never into the wall
		return 0.0
	var turn := minf(minf(BEND_RATE * dt, _bend_left), absf(off)) * signf(off)
	_bend_left -= absf(turn)
	return turn


func _nearest_enemy(within: float) -> Node3D:
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd == null:
		return null
	var best: Node3D = null
	for a: Variant in crowd.get("actors"):
		if is_instance_valid(a) and a is Node3D and a.get("alive") and a.get("hostile") and absf((a as Node3D).global_position.y - global_position.y) < 1.5:
			var far := (a as Node3D).global_position.distance_to(global_position)
			if far < within:
				within = far
				best = a
	return best


## Along the face of it, to the side he steers or already goes.
func _off_the_rim(steer: float) -> void:
	_rim_t = 0.0
	var spd := velocity.length()
	var along := _rim.cross(Vector3.UP)
	var way := velocity.dot(along) / spd
	if absf(way) < 0.3 and absf(steer) > 0.2:
		way = along.dot(heading.cross(Vector3.UP)) * steer
	elif absf(way) < 0.05:
		var stand := global_position + _rim * 0.3 + Vector3.UP * 0.4
		way = _room(stand, along) - _room(stand, -along) + 0.01
	heading = _tangent(along * (1.0 if way > 0.0 else -1.0) + _rim * 0.25, up_normal)
	velocity = heading * maxf(4.5, spd * 0.72)
	_carve_pending = 0.0
	_last_wall_n = _rim
	_wall_age = 0.0
	Juice.shake(0.1)
	_sfx("bash")


func _unstick(dt: float, pushing: bool, braking: bool) -> void:
	if pushing and not braking and velocity.length() < 0.3 and not _held("ollie"):
		_stuck_t += dt
		if _stuck_t > 0.7:
			_stuck_t = 0.0
			heading = _tangent(_rot(heading, up_normal, 1.9) + _last_wall_n, up_normal)
			velocity = heading * 3.0
	else:
		_stuck_t = 0.0


## Pushing into a wall and getting nowhere (bouncing off and back): carry on along it.
func _unpin(dt: float, pushing: bool) -> void:
	_wall_age += dt
	if not pushing or global_position.distance_squared_to(_pin_at) > 2.6:
		_pin_at = global_position
		_pin_t = 0.0
		_pins = 0
		return
	_pin_t += dt
	if _pin_t < 1.5 or _wall_age > 1.0 or _held("ollie"):
		return
	_pin_t = 0.0
	_pins += 1
	if _pins > 1:
		_hop_out()
		return
	var along := _last_wall_n.cross(Vector3.UP)
	if along.dot(heading) < 0.0:
		along = -along
	heading = _tangent(along + _last_wall_n * 0.35, up_normal)
	velocity = heading * 6.0


## About to hit a wall square: turn along it, to the side he leans or already favours. Holding
## boost commits, and a full-speed slam still throws him.
func _peel(dt: float, steer: float) -> void:
	var spd := velocity.length()
	if spd < 5.0 or up_normal.y < 0.9:
		return
	var dir := velocity / spd
	var from := global_position + up_normal * 0.45
	var reach := dir * (spd * PEEL_TIME + 0.35)
	var hit := _cast(from, from + reach)
	if hit.is_empty(): # shoulders are wider than a line: narrow slabs and corners count too
		var side := dir.cross(up_normal) * 0.27
		hit = _cast(from + side, from + side + reach)
		if hit.is_empty():
			hit = _cast(from - side, from - side + reach)
	if hit.is_empty():
		return
	var n: Vector3 = hit.normal
	if absf(n.y) > 0.25 or -dir.dot(n) < 0.5 or _is_post(hit.position, n):
		return
	if _clock - _landed_at < 0.45 and -dir.dot(n) > HEAD_ON and -velocity.dot(n) > HEAD_ON_STUMBLE:
		return # dropped out of the air square at it: that is a stumble, not a neat turn
	if _held("ollie"): # about to pop: over it if it is low, a wallride if he comes at an angle
		var high := global_position + Vector3.UP * 1.8
		if -dir.dot(n) < 0.77 or _cast(high, high + dir * (spd * PEEL_TIME + 0.8)).is_empty():
			return
	n = _flat(n, n)
	var along := n.cross(Vector3.UP)
	var bias := dir.dot(along)
	if absf(steer) > 0.2 and absf(bias) < 0.4: # further round than that, turning back would take him through it
		bias = along.dot(dir.cross(Vector3.UP)) * steer
	elif absf(bias) < 0.08:
		var stand: Vector3 = hit.position + n * 0.5
		bias = _room(stand, along) - _room(stand, -along) + 0.01
	var fresh := _clock - _peel_at > 0.25 or _peel_way.dot(n) > 0.3
	if fresh:
		_peel_chosen = false
	if not fresh and (_peel_chosen or absf(steer) <= 0.2):
		bias = along.dot(_peel_way) # one decision per wall; the stick has the first real say
	_peel_chosen = _peel_chosen or absf(steer) > 0.2
	if bias < 0.0:
		along = -along
	_peel_at = _clock
	_peel_way = along
	var want := _tangent(along + n * 0.1, up_normal)
	var turn := clampf(dir.signed_angle_to(want, up_normal), -deg_to_rad(PEEL_RATE) * dt, deg_to_rad(PEEL_RATE) * dt)
	velocity = _rot(velocity, up_normal, turn)
	heading = _rot(heading, up_normal, turn).normalized()


func _room(from: Vector3, dir: Vector3) -> float:
	var hit := _cast(from, from + dir * 4.0)
	return 4.0 if hit.is_empty() else from.distance_to(hit.position)


## Boxed in between posts and edges: hop out over them, toward the most open side.
func _hop_out() -> void:
	_pins = 0
	var from := global_position + Vector3.UP * 1.0
	var best := heading
	var room := 0.0
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var clear := _room(from, dir)
		if clear > room + 0.1:
			room = clear
			best = dir
	_start_air()
	heading = best
	velocity = best * 3.5 + Vector3.UP * 7.0
	_no_land = 0.12


## Crouch, pop and buffered pops. Returns true if the skater left the ground.
func _ollie_ground(dt: float) -> bool:
	if plant_t > 0.0:
		plant_t = minf(1.0, plant_t + dt / PLANT_TIME)
		if plant_t < 1.0:
			return false
		_pop()
		return true
	if _held("ollie"):
		crouch = minf(1.0, crouch + dt / CROUCH_TIME)
		if _pressed("flip") and not _held("grab") and up_normal.y > 0.9:
			plant_kind = "boneless" if _held("back") else "no_comply"
		return false
	if _released("ollie") or _jump_buffer > 0.0:
		# flip tapped just before letting go is still a flip off the pop
		if plant_kind != "" and _flip_buffer <= dt and up_normal.y > 0.9:
			plant_t = 0.001
			_start_flip_key(plant_kind)
			return false
		_pop()
		return true
	plant_kind = ""
	crouch = move_toward(crouch, 0.0, dt * 6.0)
	return false


## Something else took him off the ground, or the controls away, with his foot still down.
func _drop_plant() -> void:
	if plant_t > 0.0:
		flip_kind = ""
		flip_t = 0.0
	plant_kind = ""
	plant_t = 0.0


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
		if _balance(dt, _fresh("fwd") - _fresh("back"), _manual_t):
			force_bail("manual")
			return true
		tricks.accrue(220.0 * dt)
		if (not _held("manual") and _manual_t > 0.3) or velocity.length() < 0.8:
			if _manual_t > 0.6:
				_credit()
			_set_state(State.GROUND)
			balance = 0.0
	if state == State.GROUND and tricks.active() == false and G.special > 0.0 and not overclock:
		G.add_special(-0.008 * dt)
	var climbing := up_normal.y < VERT_NORMAL_Y and velocity.y > 0.0 # leave it for a lip trick
	if not climbing and (_pressed("grind") or _grind_buffer > 0.0) and _try_grind(true):
		return true
	if _held("interact") and state == State.GROUND and _try_skitch():
		return true
	return false


func _start_manual() -> void:
	_manual_t = 0.0
	_mark_held()
	balance = _rng.randf_range(-0.08, 0.08)
	_balance_vel = 0.0
	manual_kind = "nose" if _held("fwd") and _fwd_tap < 0.35 else "manual"
	_set_state(State.MANUAL)
	var title := "Nose Manual" if manual_kind == "nose" else "Manual"
	tricks.add(title, 140 if manual_kind == "nose" else 120)
	trick_started.emit(title)


## Pushing, carving and picking a trick leave a direction held down; that is not a balance input.
func _mark_held() -> void:
	_stale.clear()
	for a: String in ["fwd", "back", "left", "right"]:
		if _held(a):
			_stale[a] = true


## A direction as balance reads it: nothing until it has been let go once since the balance began.
func _fresh(a: String) -> float:
	if _stale.has(a):
		if _held(a):
			return 0.0
		_stale.erase(a)
	return _strength(a)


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
	# Compressed through a transition: the legs put speed in.
	if _held("ollie") and (next - up).dot(velocity) < 0.0 and spd > 3.0:
		var cap := PUMP_CAP * (1.0 + FLOW_SPEED * flow)
		velocity = velocity.normalized() * minf(maxf(cap, spd), spd + up.angle_to(next) * PUMP_GAIN)
	_surface_t -= 1
	if _surface_t <= 0 and not centre.is_empty():
		_surface_t = 6
		surface_kind = _surface(centre.collider, pos, next)
	_rotate_frame(up, next)
	global_position = pos + up * offset
	_safe_t += dt
	if next.y > 0.95 and _safe_t > 0.25 and not centre.is_empty() and not front.is_empty() and not back.is_empty():
		_safe_t = 0.0
		_safe_pos = global_position
		_safe_heading = _flat(heading, _safe_heading)


## What the wheels are on: a collider may say ("surface" meta); otherwise judged from the place.
func _surface(body: Object, pos: Vector3, up: Vector3) -> String:
	if body != null and body.has_meta("surface"):
		return body.get_meta("surface")
	if up.y < 0.97:
		return "ramp"
	if pos.y < 0.3 and (absf(absf(pos.x) - 60.0) < 7.0 or absf(absf(pos.z) - 60.0) < 7.0):
		return "asphalt"
	if pos.x > 72.0 and pos.z > 72.0 and pos.y < 0.5:
		return "grit"
	return "concrete"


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
	if plant_t > 0.0:
		_pop()
		return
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
	var tapped := lerpf(PACE_TAP, 1.0, clampf(crouch / 0.5, 0.0, 1.0))
	var planted := flip_kind if plant_t > 0.0 else ""
	if planted == "boneless":
		power += BONELESS_POP
	_start_air()
	if planted != "":
		plant_t = 0.0
		trick_started.emit(_flip_name)
	if planted == "no_comply":
		# he steps off to his heel side and turns with the shoulders: half round, or the way he is told
		var steer := _strength("right") - _strength("left")
		_turn_half(signf(steer) if absf(steer) > 0.3 else (1.0 if switch_stance else -1.0))
	_pop_pace = tapped
	_popped_flat = up.y > 0.95
	velocity += heading * (_rebound + _carve_bank) # popping out of a carve springs him as well
	_rebound = 0.0
	_carve_bank = 0.0
	_jump_buffer = 0.0
	_coyote = 0.0
	_no_land = 0.08
	if steep and velocity.y > 0.5:
		_start_vert(up, (power - POP_MIN) * 0.5 + 0.8)
	else:
		velocity += (up + Vector3.UP).normalized() * power
		_launch_assist()
	# two frames of squash, then the legs snap straight
	_squash_t = 2.0 / 60.0
	crouch = 1.0
	pop_squash = 1.0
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
		wide_shot = rail_target == null and reach.length() > 10.0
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
	var over := global_position - nh * 0.7 + Vector3.UP * 1.0
	var behind := _cast(over, over + Vector3.DOWN * 2.5)
	_vert_out = _held("fwd") and _fwd_tap < 0.3 and not behind.is_empty()
	# Another transition falling away behind the lip is a spine: go over and ride down it.
	var spine := _vert_out and (behind.normal as Vector3).dot(-nh) > 0.25
	# Somebody who only pushes and steers would go up and down for good: before long he rolls out over the top.
	_plain_airs = _plain_airs + 1.0 if _clock - _plain_at < 8.0 else 1.0
	_plain_at = _clock
	_plain_steered = false
	if _plain_airs >= PLAIN_OUT and _held("fwd") and not spine and not behind.is_empty() and (behind.normal as Vector3).y > 0.9:
		_plain_airs = 0.0
		_vert_out = true
		vy = minf(vy, 4.5)
	if _vert_out and not spine:
		velocity = along * lat - nh * 3.5 + Vector3.UP * vy
		_rotate_frame(up_normal, Vector3.UP)
		return
	velocity = along * lat + Vector3.UP * vy
	vert = true
	_vert_t = 0.0
	_rotate_frame(up_normal, nh)
	heading = _tangent(velocity, nh)
	_vert_time = maxf(0.3, vy / GRAVITY_RISE + vy / GRAVITY_FALL)
	_vert_prog = 0.0
	_vert_turn = 1.0
	if absf(lat) > 0.3 and _rot(heading, nh, 0.1).dot(along * lat) < heading.dot(along * lat):
		_vert_turn = -1.0
	if spine:
		vert_normal = -nh
		_vert_point = global_position - nh * 0.5
	var wall := _wall_under(_vert_point)
	_vert_in = INF if wall.is_empty() else ((wall.position as Vector3) - _vert_point).dot(vert_normal)
	var held := _hold_drift(along, lat)
	if absf(lat) > OFF_THE_END and held * signf(lat) < 1.5 and not spine:
		# Right at the end of the ramp and fast along it: turning him back would stop him dead. He sails off the end.
		vert = false
		_vert_lost = true
		return
	velocity += along * (held - lat)
	if spine:
		_air_add("Spine Transfer", 800)
		trick_started.emit("Spine Transfer")


## Sideways speed that brings him down on the ramp he left: slowed, or turned back near its edge.
func _hold_drift(along: Vector3, lat: float) -> float:
	var way := along * (1.0 if lat >= 0.0 else -1.0)
	var want := absf(lat) * _vert_time
	if not _transition_at(_vert_point):
		return lat
	var reach := 0.0
	while reach < want + VERT_MARGIN:
		if not _transition_at(_vert_point + way * (reach + 0.25)):
			break
		reach += 0.25
	return signf(way.dot(along)) * minf(want, reach - VERT_MARGIN) / _vert_time


## Is there ramp to ride down just inside the lip here?
func _transition_at(lip: Vector3) -> bool:
	return not _wall_under(lip).is_empty()


func _wall_under(lip: Vector3) -> Dictionary:
	# (from well inside: the lip of a bowl curves in as he drifts along it)
	var from := lip + vert_normal * 2.2 + Vector3.DOWN * 0.45
	var hit := _cast(from, from - vert_normal * 2.7)
	return hit if not hit.is_empty() and (hit.normal as Vector3).dot(vert_normal) > 0.5 else {}


## Where he will cross lip height again: nothing to ride there means the air is a drop, and he has
## to know early enough to get his feet under him.
func _check_vert(dt: float) -> void:
	_vert_t -= dt
	if _vert_t > 0.0:
		return
	_vert_t = 0.1
	var above := maxf(0.0, global_position.y - _vert_point.y)
	var rise := maxf(0.0, velocity.y)
	var fall := maxf(0.0, -velocity.y)
	var top := above + rise * rise / (2.0 * GRAVITY_RISE)
	var time := rise / GRAVITY_RISE + (sqrt(fall * fall + 2.0 * GRAVITY_DROP * top) - fall) / GRAVITY_DROP
	var side := Vector3.UP.cross(vert_normal)
	var lip := _vert_point + side * ((global_position - _vert_point).dot(side) + velocity.dot(side) * time)
	var wall := _wall_under(lip)
	if wall.is_empty():
		vert = false
		_vert_lost = true
	elif _vert_in != INF:
		# the lip of a bowl bends away from a straight drift: bring him down on the wall that is there
		var n := _flat(wall.normal, vert_normal)
		var at: Vector3 = (wall.position as Vector3) - n * _vert_in
		vert_normal = n
		_vert_point = Vector3(at.x, _vert_point.y, at.z)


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
		if car is PhysicsBody3D:
			add_collision_exception_with(car) # held at arm's length by the tow, not by bumping into it
		_skitch_tail = _tail(car, at)
		_tow_t = 0.0
		slide_angle = 0.0
		_set_state(State.SKITCH)
		tricks.add("Skitch", 200)
		trick_started.emit("Skitch")
		return true
	return false


## Rear face of the car's solid boxes, in metres behind its centre; the bumper marker floats a little off it.
func _tail(car: Node3D, bumper_at: Vector3) -> float:
	var far := 0.0
	for node in car.find_children("*", "CollisionShape3D", true, false):
		var cs := node as CollisionShape3D
		var box := cs.shape as BoxShape3D
		if box != null:
			far = maxf(far, car.to_local(cs.global_position).z + box.size.z * 0.5)
	return far if far > 0.0 else car.to_local(bumper_at).z


func _let_go() -> void:
	if is_instance_valid(skitch_target) and skitch_target is PhysicsBody3D:
		remove_collision_exception_with(skitch_target)
	skitch_target = null


func _skitch(dt: float) -> void:
	if not is_instance_valid(skitch_target):
		_let_go()
		_set_state(State.GROUND)
		return
	var fwd: Vector3 = skitch_target.get("forward")
	var car_speed: float = skitch_target.get("speed")
	var bumper := skitch_target.get("bumper") as Node3D
	var at := bumper.global_position if bumper else skitch_target.global_position
	if not _held("interact") or _released("ollie") or at.distance_to(global_position) > 6.0:
		if "hit_cool" in skitch_target:
			skitch_target.set("hit_cool", 1.6) # the sling and the pop off the bumper are not a collision
		_let_go()
		# Slung out past the car: the way he leans, else to the kerb (traffic keeps right).
		var out := fwd.cross(Vector3.UP)
		var lean_out := _strength("right") - _strength("left")
		var from := global_position + Vector3.UP * 0.5
		if lean_out < -0.3 or (absf(lean_out) <= 0.3 and _room(from, out) < 3.0 and _room(from, -out) > 3.0):
			out = -out
		var way := (fwd + out * (0.0 if _released("ollie") else 0.4)).normalized()
		velocity = way * (car_speed + 4.0)
		heading = _tangent(way, up_normal)
		Juice.kick_fov(10.0)
		if _released("ollie"):
			crouch = maxf(crouch, 0.3)
			_pop()
		else:
			_set_state(State.GROUND)
		return
	if _held("ollie"):
		crouch = minf(1.0, crouch + dt / CROUCH_TIME)
	var target := skitch_target.global_position - fwd * (_skitch_tail + SKITCH_GAP)
	if is_greater_than(skitch_target):
		target -= fwd * car_speed * dt # the car has already moved this tick: do not run a step ahead of it
	target.y = global_position.y
	_tow_t += dt
	# Drawn in gently, then held firmly: a loose hold let the car's tail swing through him in bends.
	velocity = fwd * car_speed + ((target - global_position) * lerpf(4.0, 16.0, smoothstep(0.2, 0.8, _tow_t))).limit_length(9.0)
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
	var touched := Vector3.ZERO
	for i in 3:
		var col := move_and_collide(motion)
		if col == null:
			break
		var n := col.get_normal()
		motion = col.get_remainder().slide(n)
		if state == State.AIR:
			_hang_n = n
			_hang_touch = _clock
			# The body met the floor before the landing rays did (board still sideways): that is a landing.
			if n.y > 0.7 and velocity.y < -1.0 and _no_land <= 0.0:
				_rotate_frame(up_normal, n)
				_land(n)
				return
		var floorish := n.y > 0.7 or n.dot(up_normal) > 0.5
		var into := -velocity.dot(n)
		# A car driving away is hit only as hard as he is catching it up: match it, do not slam.
		var car := col.get_collider() as Node3D
		if car != null and "forward" in car and "speed" in car:
			var pace: float = -(car.get("forward") as Vector3).dot(n) * float(car.get("speed"))
			if pace > 1.0 and into - pace < HEAD_ON_BAIL:
				velocity += n * maxf(0.0, into - pace)
				global_position += _flat(n, Vector3.ZERO) * 0.012
				continue
		# Step clear of the face: a sphere left in contact reports zero travel forever and sticks.
		if not floorish:
			global_position += _flat(n, Vector3.ZERO) * 0.012
		if floorish or into <= 0.0:
			if not floorish:
				continue
			# the rim of a box caught by his shins on the way down is neither floor nor wall
			if state == State.AIR and n.y < 0.9 and into > 0.0 and _hop_edge(n):
				motion = velocity.normalized() * motion.length()
				continue
			if (state == State.GROUND or state == State.MANUAL) and n.y < 0.7 and into > 0.0:
				_rim = _flat(n, Vector3.ZERO)
			if state != State.GROUND and state != State.MANUAL and into > 0.0:
				var kerb := _is_kerb(n)
				velocity = velocity.slide(Vector3.UP if kerb else n)
				if state == State.AIR and n.y < 0.7 and not kerb:
					touched = _flat(n, Vector3.ZERO) # a rim too high to roll up on takes his speed like a wall: see below
			continue
		var before := _last_wall_n
		var since := _wall_age
		if state == State.AIR and _hop_edge(n):
			motion = velocity.normalized() * motion.length()
			continue
		_last_wall_n = _flat(n, n)
		_wall_age = 0.0
		_carve_pending = 0.0 # a turn not yet taken up must not steer back into the face
		touched = _last_wall_n
		var spd := velocity.length()
		if spd > 1.0 and _is_post(col.get_position(), n):
			_skirt_post(col.get_position(), n, spd)
			break
		if state != State.AIR and since < 0.2 and spd > 1.5 and before.dot(_last_wall_n) < 0.6:
			_leave_corner(before, _last_wall_n)
			break
		var sine := into / maxf(spd, 0.001)
		if state == State.GROUND or state == State.MANUAL or state == State.SKITCH:
			if sine > HEAD_ON:
				# a wall right behind the landing is nobody's fault: bounce, do not slam
				var down := false
				if into > HEAD_ON_BAIL and _clock - _landed_at > 0.35:
					var combat := get_tree().get_first_node_in_group("combat")
					var saved: bool = combat != null and combat.call("brawling") and (sine < 0.91 or attacking_t > 0.0 or combat.call("since_swing") < 0.6) and _clock - _stumble_at > STUMBLE_EVERY
					if not saved:
						velocity = velocity.bounce(n) * 0.25
						force_bail("wall")
						return
					# in a brawl his own blow took him there, or he hit it at a slant: a stumble and half the line, not the floor
					down = true
				elif into > HEAD_ON_STUMBLE and absf(n.y) < 0.25 and _clock - _stumble_at > STUMBLE_EVERY:
					down = true
				if down: # half the line, and round off the face instead of back and forth against it
					_wall_stumble()
					tricks.halve(0)
					heading = _tangent(_off_face(n), up_normal)
					velocity = heading * maxf(4.5, spd * 0.45)
					motion = Vector3.ZERO
					continue
				var again := _clock - _bounce_t < 4.0 and global_position.distance_squared_to(_bounce_at) < 9.0
				_bounce_t = _clock
				_bounce_at = global_position
				if again:
					# same spot twice: stop bouncing off it and carry on along the face
					var along := _flat(n, n).cross(Vector3.UP)
					if along.dot(heading) < 0.0:
						along = -along
					heading = _tangent(along + n * 0.35, up_normal)
					velocity = heading * maxf(5.0, spd * 0.6)
				else:
					velocity = velocity.bounce(n).slide(up_normal).normalized() * maxf(2.6, spd * 0.4)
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
			var flat_spd := Vector2(velocity.x, velocity.z).length()
			if state == State.AIR and not vert and absf(n.y) < 0.25 and into > HEAD_ON_STUMBLE and into > HEAD_ON * flat_spd:
				_smack_at = _clock
				_smack_n = n
			velocity = velocity.slide(n)
			# Kick off a wall met square in the air instead of hanging on it.
			if state == State.AIR and into > 4.0 and not vert:
				velocity += n * AIR_REBOUND
				_magnet = false
	# Corners and pinches must never eat all the speed: roll out along the wall instead.
	var rolling := state == State.GROUND or state == State.MANUAL or state == State.AIR
	if rolling and _recent_speed > 6.0 and touched != Vector3.ZERO and Vector2(velocity.x, velocity.z).length() < 2.0:
		var along := touched.cross(Vector3.UP).normalized()
		if along.dot(heading) < 0.0:
			along = -along
		var out := (along + touched * 0.6).normalized() * maxf(3.0, _recent_speed * 0.35)
		velocity = Vector3(out.x, velocity.y, out.z)
		heading = _tangent(out, up_normal)


func _wall_stumble() -> void:
	_stumble_at = _clock
	stumble_t = 1.0
	G.toast.emit("Stumble: hit the wall", "bad")
	stumbled.emit("wall")
	Juice.shake(0.3)
	_sfx("land_hard")


## The way off a face he has met square: along it, to the side he was already going or that has more room, and out.
func _off_face(n: Vector3) -> Vector3:
	var out := _flat(n, -heading)
	var along := out.cross(Vector3.UP)
	var bias := along.dot(velocity)
	if absf(bias) < 0.8:
		var from := global_position + out * 0.6 + Vector3.UP * 0.5
		bias = _room(from, along) - _room(from, -along) + 0.01
	return (along * signf(bias) + out * 0.6).normalized()


## Run into a corner and left standing there: a kick turn and a push toward the most open side, nobody's button needed.
func _push_off(dt: float, braking: bool) -> void:
	if _off_t > 0.0:
		_off_t = 0.0 if absf(turn_input) > 0.25 or braking else _off_t - dt
		var turn := clampf(heading.signed_angle_to(_off_way, up_normal), -8.0 * dt, 8.0 * dt)
		heading = _rot(heading, up_normal, turn).normalized()
		velocity = heading * move_toward(velocity.length(), 4.0, 14.0 * dt)
		return
	var idle := velocity.length() < 1.2 and _wall_age < 3.0 and _input_enabled and not braking and attacking_t <= 0.0 \
			and not _held("ollie") and not _held("interact") and up_normal.y > 0.9
	_still_t = _still_t + dt if idle else 0.0
	if _still_t < STALL_TIME:
		return
	_still_t = 0.0
	var from := global_position + Vector3.UP * 0.4
	var best := Vector3.ZERO
	var most := -INF
	var near := INF
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var room := _room(from, dir)
		near = minf(near, room)
		var worth := minf(room, _room(from + dir.cross(Vector3.UP) * 0.3, dir)) + dir.dot(_last_wall_n)
		if worth > most:
			most = worth
			best = dir
	if near < 1.0:
		_off_way = best
		_off_t = 0.45
		_wall_age = 9.0 # once for each time he runs into something


## Two faces at once: come out along the new one, away from the old one, with speed in hand.
func _leave_corner(old: Vector3, new: Vector3) -> void:
	var along := new.cross(Vector3.UP).normalized()
	var way := along.dot(old)
	if absf(way) < 0.2:
		way = along.dot(heading)
	if way < 0.0:
		along = -along
	heading = _tangent(along + new * 0.35 + old * 0.2, up_normal)
	velocity = heading * maxf(4.5, _recent_speed * 0.65)
	_corner_t = CORNER_LOCK


## Clipped the edge of something a little higher than the board: roll up onto it.
func _hop_edge(n: Vector3) -> bool:
	if vert or n.y < -0.3 or n.y > 0.9 or _no_land > 0.0:
		return false
	var at := global_position - _flat(n, n) * 0.5
	var hit := _cast(at + Vector3.UP * 0.9, at + Vector3.UP * 0.02)
	if hit.is_empty() or (hit.normal as Vector3).y < 0.9:
		return false
	var rise: float = (hit.position as Vector3).y - global_position.y
	if rise > LEDGE_HOP:
		return false
	var head := Vector3.UP * (rise + 0.03)
	if test_move(global_transform, head) or test_move(global_transform.translated(head), -_flat(n, n) * 0.4):
		return false
	global_position += head
	velocity.y = maxf(velocity.y, 0.0)
	return true


## Thin things (lamp posts, poles): nothing half a metre to either side of the contact.
func _is_post(at: Vector3, n: Vector3) -> bool:
	var flat := _flat(n, Vector3.ZERO)
	if flat == Vector3.ZERO:
		return false
	var side := flat.cross(Vector3.UP)
	for s: float in [-0.45, 0.45]:
		var from := at + flat * 0.3 + side * s
		if not _cast(from, from - flat * 0.6).is_empty():
			return false
	return true


## Slip round a post on whichever side of it the body already is, keeping most of the speed.
func _skirt_post(at: Vector3, n: Vector3, spd: float) -> void:
	var side := _flat(n, heading).cross(Vector3.UP)
	# Dead centre picks one side and sticks with it; only a clear offset the other way flips it.
	if (global_position - at).dot(side) < -0.03:
		side = -side
	var out := (side * 0.8 + _flat(velocity, heading)).normalized()
	global_position += side * 0.15
	velocity = Vector3(out.x * spd * 0.85, velocity.y, out.z * spd * 0.85)
	heading = _tangent(out, up_normal)
	Juice.shake(0.1)
	_sfx("bash")


# --- air ----------------------------------------------------------------------

func _start_air() -> void:
	_pop_pace = 1.0
	_carve_pending = 0.0
	air_time = 0.0
	air_height = 0.0
	_hang_at = global_position
	_hang_t = 0.0
	_takeoff_y = global_position.y
	_peak_y = _takeoff_y
	spin_deg = 0.0
	_spin_vel = 0.0
	_spun = false
	_spin_held_over = _held("left") or _held("right")
	_air_trick_index = -1
	_wall_used = false
	_smack_at = -9.0
	_off_t = 0.0
	_still_t = 0.0
	_magnet = false
	_magnet_rail = null
	_rolled = false
	_switching = false
	_popped_flat = false
	plant_kind = ""
	_spin_goal = 0.0
	_spin_named = false
	wide_shot = false
	_grab_release = 9.0
	push_phase = 0.0
	_thrust_phase = 0.0
	_stride_rest = 0.0
	_stride_brisk = 0
	boosting = false
	vert = false
	_vert_lost = false
	_wall_age = 9.0
	_corner_t = 0.0
	_set_state(State.AIR)


func _pace() -> float:
	if vert:
		return lerpf(1.0, PACE_VERT, smoothstep(0.0, -3.0, velocity.y))
	return lerpf(PACE_RISE, PACE_FALL, smoothstep(2.5, -2.5, velocity.y)) * _pop_pace


func _air(dt: float) -> void:
	if _reach_rail != null:
		_reach(dt)
		return
	air_time += dt
	var steer := 0.0 if _switching else _strength("right") - _strength("left")
	lean = lerpf(lean, steer * 0.6, 1.0 - exp(-8.0 * dt))
	carve_g = 0.0
	carve_load = 0.0
	_carve_bank = 0.0
	slide_angle = lerpf(slide_angle, 0.0, 1.0 - exp(-dt / 0.06))
	if _squash_t > 0.0:
		_squash_t -= dt
		crouch = 1.0
	else:
		crouch = minf(1.0, crouch + dt * 3.0) if _held("ollie") else move_toward(crouch, 0.0, dt * 12.0)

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
	# (the stick still over from aiming at something on the way up is not a spin)
	if vert and absf(steer) > 0.3 and not _spin_held_over and not _plain_steered:
		_plain_steered = true
		_plain_airs = maxf(0.0, _plain_airs - PLAIN_STEER)
	var want := steer * SPIN_RATE * (0.3 if _rolled and air_time < 0.35 else 1.0)
	var tau := (0.2 if _spin_held_over else SPIN_IN) if steer != 0.0 else SPIN_OUT
	if steer == 0.0 and _landing_soon:
		tau = 0.04 # spot the landing
	_spin_vel += (want - _spin_vel) * (1.0 - exp(-dt / tau))
	if steer == 0.0 and absf(_spin_vel) < 6.0:
		_spin_vel = 0.0
	if _spin_goal != 0.0:
		_finish_half(dt, steer)
	if _spin_vel != 0.0:
		var d := _spin_vel * dt
		spin_deg += d
		heading = _rot(heading, up_normal, -deg_to_rad(d)).normalized()
	if absf(spin_deg) > 45.0:
		_spun = true

	# Nudge.
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if not vert and not _magnet and flat.length_squared() > 0.25:
		velocity += flat.normalized() * (_strength("fwd") - _strength("back")) * 1.8 * dt

	_flips(dt)
	_grabs(dt)

	if _try_lip():
		return
	if (_held("grind") or _grind_buffer > 0.0) and _try_grind(false):
		return
	if _magnet_rail and velocity.y < 0.0 and _magnet_catch():
		return
	if _held("grind") and _try_wallride():
		return

	var impact_in := _time_to_impact()
	_landing_soon = impact_in.x < ASSIST_TIME
	# He whips it round when the ground is coming: airs are quicker than they were, the time to press is not.
	_flip_hurry = clampf((FLIP_CAUGHT + 0.02 - _flip_p) * _flip_dur / maxf(impact_in.x, 0.01), 1.0, FLIP_HURRY) if _landing_soon and flip_kind != "" else 1.0
	if vert:
		_check_vert(dt)
	if vert:
		_vert_air(dt)
	else:
		var next := _blend_up(up_normal, Vector3.UP, 1.0 - exp(-4.0 * dt))
		if impact_in.x < ASSIST_TIME:
			next = _blend_up(up_normal, _predicted, 1.0 - exp(-16.0 * dt))
		_rotate_frame(up_normal, next)
	if _spin_goal != 0.0 and absf(spin_deg) < 179.0:
		_spin_left = minf(_spin_left, impact_in.x - 0.03)
	elif impact_in.x < ASSIST_TIME and absf(steer) < 0.3:
		_assist_yaw(dt)

	# Hang at the top, drop harder after. A launch assist keeps the plain arc it was aimed with.
	var g := GRAVITY_RISE if velocity.y > 0.0 else GRAVITY_FALL
	if not _magnet:
		if absf(velocity.y) < APEX_BAND:
			g = GRAVITY_RISE * APEX_GRAVITY
		elif velocity.y < 0.0:
			g = GRAVITY_DROP
	velocity.y -= g * dt * 0.5
	var from := global_position
	var motion := velocity * dt
	if _land_check(from, motion):
		return
	_move(motion)
	if state != State.AIR:
		return
	_unhang(dt)
	velocity.y -= g * dt * 0.5
	_peak_y = maxf(_peak_y, global_position.y)
	air_height = maxf(air_height, global_position.y - _takeoff_y)


## A trick with a half turn in it: from here he brings it round by himself, in time for the landing.
func _turn_half(way: float) -> void:
	_spin_goal = 180.0 * way
	_spin_left = maxf(0.2, _flip_dur * (0.92 - _flip_p))
	_spin_named = true


func _finish_half(dt: float, steer: float) -> void:
	_spin_left -= dt
	var way := signf(_spin_goal)
	var rest := (_spin_goal - spin_deg) * way
	var pushed := steer * way > 0.3
	if rest > 0.01:
		var need := minf(rest / maxf(_spin_left, dt), 900.0)
		if pushed and not _landing_soon:
			need = SPIN_RATE # further round is his to ask for, at the pace of any spin
		_spin_vel = way * lerpf(_spin_vel * way, need, 1.0 - exp(-dt / 0.03))
		if _landing_soon or not pushed:
			_spin_vel = way * minf(_spin_vel * way, rest / dt)
	elif _landing_soon or not pushed:
		_spin_vel = 0.0 # there, and no room for another half: he stands it
	else:
		_spin_goal = 0.0


## Hung on an edge in mid air (not the top of an arc): kick off it.
func _unhang(dt: float) -> void:
	# only something he is touching can hold him: the slow top of an arc is not a hang
	if _clock - _hang_touch > 0.1 or global_position.distance_squared_to(_hang_at) > 0.02:
		_hang_at = global_position
		_hang_t = 0.0
		return
	_hang_t += dt
	if _hang_t < 0.3:
		return
	_hang_t = 0.0
	vert = false
	_magnet = false
	_rotate_frame(up_normal, Vector3.UP)
	var away := _flat(_hang_n, heading)
	global_position += away * 0.08
	velocity = away * 3.5 + Vector3.UP * 3.5


func _vert_air(dt: float) -> void:
	# Over a spine the board rolls across the top, never through the ramp.
	if up_normal.dot(vert_normal) < 0.999:
		var axis := up_normal.cross(vert_normal)
		if axis.length_squared() < 0.01:
			axis = Vector3.UP.cross(vert_normal)
			if _rot(up_normal, axis, 0.1).y < up_normal.y:
				axis = -axis
		var turn := minf(up_normal.angle_to(vert_normal), 5.0 * dt)
		up_normal = _rot(up_normal, axis, turn).normalized()
		heading = _rot(heading, axis, turn).normalized()
	# Pull gently back to just inside the lip so the landing meets the transition.
	var off := (global_position - _vert_point).dot(vert_normal)
	var vn := velocity.dot(vert_normal)
	velocity += vert_normal * (clampf((0.08 - off) * 6.0, -3.0, 3.0) - vn)
	if not _spun and absf(_strength("right") - _strength("left")) < 0.3:
		var p := smoothstep(0.12, 0.82, air_time / _vert_time)
		if p > _vert_prog:
			heading = _rot(heading, vert_normal, _vert_turn * PI * (p - _vert_prog)).normalized()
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
	# A wall in the way is not a landing: tilting the board onto it threw riders off every kerb-high box.
	if not vert and (hit.normal as Vector3).y < 0.25 and up_normal.dot(hit.normal) < 0.7:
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
		heading = _rot(heading, up, turn).normalized()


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


## The bevelled edge of a kerb: level ground a step up on one side and a step down on the other.
func _is_kerb(n: Vector3) -> bool:
	if vert or n.y < 0.5 or n.y > 0.95:
		return false
	var out := _flat(n, Vector3.ZERO) * 0.4
	var from := global_position + Vector3.UP * 0.5
	var low := _cast(from + out, from + out + Vector3.DOWN * 1.0)
	var high := _cast(from - out, from - out + Vector3.DOWN * 1.0)
	if low.is_empty() or high.is_empty() or (low.normal as Vector3).y < 0.95 or (high.normal as Vector3).y < 0.95:
		return false
	return (high.position as Vector3).y - (low.position as Vector3).y < STEP_UP


func _land(n: Vector3) -> void:
	# The trucks bridge a kerb: coming down square on the bevel must not cancel the roll.
	if _is_kerb(n):
		n = Vector3.UP
	var impact := maxf(0.0, -velocity.dot(n))
	var was_vert := vert
	var drop := _peak_y - global_position.y
	var mismatch := rad_to_deg(up_normal.angle_to(n))
	var travel := velocity.slide(n)
	# Dropped square into a bank that faces him: the knees take the fall, and he rolls on up it instead of stopping dead.
	if not was_vert and n.y > 0.3 and n.y < 0.999:
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		var keep := lerpf(BANK_KEEP, 0.85, smoothstep(0.8, 0.97, n.y)) # ground that hardly rises takes hardly anything
		if flat.dot(n) < 0.0 and travel.length() < flat.length() * keep:
			travel = flat.slide(n).normalized() * flat.length() * keep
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
	# A flip pressed just before touchdown simply never happened. Nor did one begun in front of a ramp that came up
	# to meet him while he was still rising: there was no air to finish it in.
	if flip_kind != "" and (_flip_p < 0.2 or (velocity.y > 0.0 and n.y < 0.95 and _flip_p < 0.75)):
		flip_kind = ""
		flip_t = 0.0
		_has_queued = false
	var sketchy := false
	var stomped := false
	var reason := ""
	# A crooked board only throws him if it actually hits hard.
	if mismatch > MISMATCH_BAIL and impact > 5.0:
		reason = "tilt"
	elif fold >= YAW_SKETCHY:
		reason = "yaw"
	elif (flip_kind != "" and _flip_p < 0.75 and not flip_kind in PLANTS) or (body_varial_t > 0.0 and body_varial_t < 0.75):
		reason = "flip"
	elif drop > HARD_DROP and n.y > 0.9:
		if _held("ollie"):
			stomped = true
		else:
			reason = "drop"
	# The first bad one is a warning he can see: a stumble. The next one throws him.
	var saved := (reason == "yaw" and fold < STUMBLE_YAW) or (reason == "flip" and _flip_p >= STUMBLE_FLIP) or (reason == "tilt" and mismatch < 80.0)
	if (saved and _clock - _stumble_at > STUMBLE_EVERY) or (reason != "" and _vert_lost):
		_stumble_at = _clock
		stumble_t = 1.0
		travel *= 0.55
		G.toast.emit("Stumble: " + String(WHY[reason]).to_lower(), "bad")
		stumbled.emit(reason)
		Juice.shake(0.3)
		_sfx("land_hard")
		reason = ""
	var smacked := reason == "" and _clock - _smack_at < SMACK_LAND and _clock - _stumble_at > STUMBLE_EVERY
	if smacked:
		_wall_stumble()
		travel = _off_face(_smack_n).slide(n).normalized() * maxf(4.5, travel.length() * 0.55)
		reversed = false
	_smack_at = -9.0
	if reason != "":
		_rotate_frame(up_normal, n)
		velocity = travel * 0.7
		force_bail(reason)
		return
	sketchy = fold >= YAW_CLEAN or stumble_t == 1.0
	if flip_kind != "":
		sketchy = sketchy or (_flip_p < FLIP_CAUGHT and not flip_kind in PLANTS)
		_finish_flip()
	if body_varial_t > 0.0:
		sketchy = true
		_finish_varial()
	if grab_kind != "":
		sketchy = true
		_finish_grab()
	elif _grab_release < 0.12:
		sketchy = true
	_has_queued = false

	var turns := roundi(absf(spin_deg) / 180.0) if absf(spin_deg) >= 140.0 else 0
	if turns > 0:
		_score_spin(turns)
	if stomped:
		tricks.add("Stomped It", 500)
		trick_started.emit("Stomped It")
	# Popped off the flat and dropped into a transition.
	if _popped_flat and _takeoff_y - global_position.y > 0.7 and n.y < 0.97 and velocity.x * n.x + velocity.z * n.z > 0.0:
		_air_add("Acid Drop", 500)
		trick_started.emit("Acid Drop")
	if sketchy:
		_flow_run = flow * FLOW_STEP
		if smacked:
			if _air_trick_index >= 0:
				_credit()
			tricks.halve(0)
		elif _air_trick_index >= 0:
			tricks.halve(_air_trick_index)
	elif _air_trick_index >= 0:
		_credit()

	_rotate_frame(up_normal, n)
	if reversed:
		switch_stance = not switch_stance
	var spd := travel.length()
	velocity = travel * (0.86 if sketchy else 1.0)
	if spd > 1.0:
		heading = _tangent(travel, n)
	else:
		heading = _tangent(heading, n)
	land_impact = clampf(impact / 12.0, 0.0, 1.0)
	_landed_at = _clock
	_landing_soon = false
	_carve_pending = 0.0
	# A heavy one on the flat swallows speed for a beat and hands it straight back.
	if n.y > 0.85 and impact > 3.0:
		var dip := velocity * (clampf((impact - 3.0) / 12.0, 0.0, 1.0) * LAND_DIP)
		velocity -= dip
		_rebound = dip.length()
		_rebound_rate = _rebound / 0.24
		_rebound_wait = 0.09
	vert = false
	wide_shot = false
	_magnet = false
	_switching = false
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


func _score_spin(turns: int) -> void:
	# a no comply turns him half round for one tap: that half is in its points, not in the multiplier
	var free: bool = _spin_named and _air_trick_index >= 0 and _air_trick_index < tricks.entries.size() and tricks.entries[_air_trick_index].name == FLIPS.no_comply[0]
	tricks.spin(turns * 180, _air_trick_index, _spin_named, free)


func _flips(dt: float, fresh: bool = true) -> void:
	if fresh:
		_change_flip()
	if fresh and (_pressed("flip") or (_flip_buffer > 0.0 and air_time < 0.1)):
		_flip_buffer = 0.0
		if flip_kind in PLANTS:
			_finish_flip()
		if G.special >= 0.9 and _held("grab") and flip_kind == "":
			_start_flip("Diamond Drop", "diamond_drop", 0.7, 4000, Vector3.UP)
			G.add_special(-0.5)
		elif grab_kind != "":
			_tweak()
		elif _held("boost") and flip_kind == "":
			_start_varial()
		else:
			var key := _direction()
			if flip_kind == "":
				_start_flip_key(key)
			elif _flip_turns == 1 and _flip_p < 0.6 and (key == _flip_key or key == "") and flip_kind != "diamond_drop":
				# tapped twice: the board goes round again
				_flip_turns = 2
				_flip_dur *= 1.55
				_flip_p /= 1.55
				_flip_points = int(_flip_points * 2.2)
				_flip_name = "Double " + _flip_name
				_sfx("flip")
				trick_started.emit(_flip_name)
			else:
				_flip_queued = key
				_has_queued = true
	if flip_kind != "":
		var was := _flip_p
		_flip_p += dt / _flip_dur * _flip_hurry
		if was < FLIP_CAUGHT and _flip_p >= FLIP_CAUGHT:
			_sfx("catch")
		flip_t = fposmod(_flip_p * _flip_turns, 1.0) if _flip_p < 1.0 else 1.0
		if _flip_p >= 1.0:
			_finish_flip()
			if _has_queued:
				_has_queued = false
				_start_flip_key(_flip_queued)
	if body_varial_t > 0.0:
		body_varial_t += dt / 0.45
		if body_varial_t >= 1.0:
			_finish_varial()


func _start_varial() -> void:
	if body_varial_t > 0.0:
		return
	body_varial_t = 0.001
	_flip_name = "Body Varial"
	if _held("left"):
		_flip_name = "Frontside Body Varial"
	elif _held("right"):
		_flip_name = "Backside Body Varial"
	_sfx("flip")
	trick_started.emit(_flip_name)


func _finish_varial() -> void:
	var title := "Body Varial"
	if _flip_name.ends_with("Body Varial"):
		title = _flip_name
	_air_add(title, 450)
	body_varial_t = 0.0


func _tweak() -> void:
	if _tweaked:
		return
	_tweaked = true
	_grab_name = "Tweaked " + _grab_name
	grab_kind += "_tweak"
	trick_started.emit(_grab_name)


## Which side he is turning to on purpose: -1 left, 1 right, 0 neither, or too far round for a half turn.
func _spin_way() -> float:
	var steer := _strength("right") - _strength("left")
	var held := absf(steer) > 0.3
	var on := steer if held else _spin_vel / SPIN_RATE
	# the stick rolled from the side to the back leaves him turning a little: that alone is no spin
	if vert or _switching or _landing_soon or absf(spin_deg) < (SPIN_MEANT if held else SPIN_SET) or absf(spin_deg) > 140.0 or on * spin_deg <= 0.0 or absf(on) < 0.3:
		return 0.0
	return signf(spin_deg)


## The trick a press becomes. Left is frontside for a regular rider, right for a switch one.
func _variant(key: String) -> String:
	var way := _spin_way()
	var front := 1.0 if switch_stance else -1.0
	match key:
		"back":
			if way != 0.0:
				return "fs_bigspin" if way == front else "bigspin"
			var lately: float = _side_t[1 if front > 0.0 else 0]
			return "fs_shove" if lately < SIDE_TAP and lately < _side_t[0 if front > 0.0 else 1] else key
		"fwd":
			return "fakie_tre" if switch_stance else "bigflip" if way == -front else key
		"":
			if switch_stance:
				return "halfcab" if way != 0.0 else "fakie_flip"
	return key


## Left and right with flip are tricks of their own, so the spin mostly comes a moment after the press: until the
## board is half round it still makes a shove-it a bigspin. Over the ground the board turns the same in both.
func _change_flip() -> void:
	if flip_kind == "" or _flip_turns != 1 or _flip_p > VARIANT_BY or _spin_goal != 0.0:
		return
	var way := _spin_way()
	if way == 0.0:
		return
	var back := way == (-1.0 if switch_stance else 1.0)
	var to := ""
	match flip_kind:
		"shove": to = "bigspin" if back else ""
		"fs_shove": to = "" if back else "fs_bigspin"
		"treflip": to = "bigflip" if back else ""
		"fakie_flip": to = "halfcab"
	if to == "":
		return
	var f: Array = FLIPS[to]
	_flip_name = ("Late " if _flip_name.begins_with("Late ") else "") + String(f[0])
	_flip_points = int(f[3] * (1.4 if _flip_name.begins_with("Late ") else 1.0))
	flip_kind = f[1]
	flip_board = FLIP_BOARD.get(flip_kind, 1.0)
	flip_axis = _stance_axis(f[4])
	_turn_half(way)
	trick_started.emit(_flip_name) # it goes by another name now


func _stance_axis(axis: Vector3) -> Vector3:
	return Vector3(axis.x, -axis.y, -axis.z) if switch_stance else axis # seen in a mirror


func _start_flip_key(pressed: String) -> void:
	var key := _variant(pressed)
	var f: Array = FLIPS[key]
	var late := air_time > 0.45 and velocity.y < 0.0 and state == State.AIR
	_start_flip("Late " + String(f[0]) if late else String(f[0]), f[1], f[2], int(f[3] * (1.4 if late else 1.0)), f[4])
	_flip_key = pressed
	if state == State.AIR and flip_kind in HALF_TURN:
		_turn_half(signf(spin_deg))


func _start_flip(title: String, kind: String, duration: float, points: int, axis: Vector3) -> void:
	if grab_kind != "":
		_finish_grab()
	_flip_name = title
	flip_kind = kind
	_flip_dur = duration
	_flip_points = points
	flip_axis = _stance_axis(axis)
	flip_board = FLIP_BOARD.get(kind, 1.0)
	flip_t = 0.0
	_flip_p = 0.0
	_flip_turns = 1
	if plant_t > 0.0:
		return # heard and named when he goes
	_sfx("flip")
	trick_started.emit(title)


func _finish_flip() -> void:
	_air_add(_flip_name, _flip_points, flip_kind != "diamond_drop")
	flip_kind = ""
	flip_t = 0.0
	_flip_p = 0.0


func _grabs(dt: float) -> void:
	_grab_release += dt
	if _held("grab") and flip_kind in PLANTS:
		_finish_flip()
	if _held("grab") and flip_kind == "":
		if grab_kind == "":
			_grab_name = GRABS[_direction()]
			grab_kind = _grab_name.to_lower()
			_grab_time = 0.0
			_tweaked = false
			trick_started.emit(_grab_name)
		_grab_time += dt
	elif grab_kind != "":
		_finish_grab()
		_grab_release = 0.0


func _finish_grab() -> void:
	_air_add(_grab_name, (500 if _tweaked else 200) + int(_grab_time * 600.0))
	grab_kind = ""


func _air_add(title: String, points: int, fill: bool = true) -> void:
	if _air_trick_index < 0:
		_air_trick_index = tricks.entries.size()
	tricks.add(title, points, fill)


func _clear_air_tricks() -> void:
	plant_kind = ""
	plant_t = 0.0
	_spin_goal = 0.0
	_spin_named = false
	body_varial_t = 0.0
	_flip_p = 0.0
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
	_go_for_rail(_magnet_rail, c.dist)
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
	if r.kind == "post":
		# The hop off outlasts the rail cooldown, so a held grind would latch the same post forever.
		if r in _used_posts or absf(p.y - pos.y) >= 1.2:
			return false
		_used_posts.append(r)
		_enter_stall("natas", r, found.dist, "Natas Spin", "natas", 500)
		return true
	if (r == _last_rail and _rail_cool > 0.0) or p.y - pos.y > (0.9 if from_ground else 1.2):
		return false
	if from_ground and p.y - pos.y < -0.3:
		return false
	# Do not snatch a rail far below a rider who is still rising.
	if not from_ground and velocity.y > 1.0 and pos.y - p.y > 0.8:
		return false
	# Catching the very end he is heading off would launch him again at once, over and over.
	if not r.closed:
		var d: float = found.dist
		var lead := velocity if Vector2(velocity.x, velocity.z).length() > 0.5 else heading
		var toward_end := lead.dot(r.tangent(d)) >= 0.0
		if (toward_end and d > r.length - 0.3) or (not toward_end and d < 0.3):
			return false
	_go_for_rail(r, found.dist)
	return true


## The rail is his from here on. What is left is the way there.
func _go_for_rail(r: Rail, d: float) -> void:
	_mark_held()
	var tan := r.tangent(d)
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var lead := flat if flat.length_squared() > 0.25 else heading
	grind_dir = 1.0 if lead.dot(tan) >= 0.0 else -1.0
	var along := tan * grind_dir
	var approach := rad_to_deg(lead.angle_to(_flat(along, along))) if flat.length_squared() > 0.25 else 0.0

	var title := "50-50"
	var yaw := 0.0
	if _held("grab") and G.special >= 0.9:
		title = "Payday Slide"
		yaw = PI * 0.5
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

	var speed_on := minf(GRIND_MAX_SPEED, maxf(maxf(flat.length(), velocity.dot(along)), GRIND_MIN_SPEED))
	var going := velocity
	if state != State.AIR:
		_start_air()
	_reach_rail = r
	_reach_title = title
	reach_kind = "payday" if title == "Payday Slide" else title.to_lower()
	reach_t = 0.001
	_grind_yaw = yaw
	_reach_speed = speed_on
	_grind_buffer = 0.0
	_coyote = 0.0
	slide_angle = 0.0
	vert = false
	wide_shot = false
	# Still short of its end: he flies the line it would have, and is on it when it begins.
	var short := 0.0 if r.closed else maxf(0.0, (r.sample(d) - global_position).dot(along))
	_reach_d = d - short * grind_dir
	_reach_from = global_position - _rail_line(r, _reach_d)
	_reach_vel = going - along * speed_on
	var until := short / speed_on + 0.01
	var fall := _reach_from.y / -going.y if going.y < -0.5 and _reach_from.y > 0.05 else 0.0
	var left := INF if r.closed else (r.length - d if grind_dir > 0.0 else d)
	_reach_time = clampf(maxf(0.05 + _reach_from.length() * REACH_PER_M, fall), REACH_MIN, REACH_MAX)
	_reach_time = maxf(minf(_reach_time, until + REACH_SHARE * left / speed_on), maxf(until, REACH_MIN + 0.05 * _reach_from.length()))
	_reach(_tick * air_pace, false) # this very tick: he must not stand in the air for one


## A point of the rail; before its ends, of the line it is on.
func _rail_line(r: Rail, d: float) -> Vector3:
	if r.closed:
		return r.sample(r.wrap_dist(d))
	var on := clampf(d, 0.0, r.length)
	return r.sample(on) + r.tangent(on) * (d - on)


func _reach(dt: float, tricks_too: bool = true) -> void:
	air_time += dt
	lean = lerpf(lean, 0.0, 1.0 - exp(-8.0 * dt))
	crouch = move_toward(crouch, 0.0, dt * 6.0)
	if _released("ollie") or _pressed("ollie"):
		_jump_buffer = JUMP_BUFFER
	if tricks_too and (flip_kind != "" or body_varial_t > 0.0):
		_flips(dt, false)
	if tricks_too and grab_kind != "":
		_grabs(dt)
	var u := minf(1.0, reach_t + dt / _reach_time)
	reach_t = u
	_reach_d += _reach_speed * grind_dir * dt
	# starts with the speed he has, ends with the rail's: nothing in it is a jump
	var off := (1.0 - u) * (1.0 - u) * ((1.0 + 2.0 * u) * _reach_from + u * _reach_time * _reach_vel)
	if off.y * _reach_from.y < 0.0:
		off.y = 0.0 # never through it
	var at := _rail_line(_reach_rail, _reach_d) + off
	velocity = (at - global_position) / dt
	global_position = at
	_peak_y = maxf(_peak_y, at.y)
	air_height = maxf(air_height, at.y - _takeoff_y)
	var on := _reach_rail.wrap_dist(_reach_d) if _reach_rail.closed else clampf(_reach_d, 0.0, _reach_rail.length)
	var frame := _grind_frame(_reach_rail, on)
	var share := minf(1.0, dt / maxf(dt, (1.0 - u) * _reach_time + dt))
	_rotate_frame(up_normal, _blend_up(up_normal, frame.y, share))
	var want := _tangent(-frame.z, up_normal)
	heading = _rot(heading, up_normal, heading.signed_angle_to(want, up_normal) * share).normalized()
	if u >= 1.0:
		_lock_on(_reach_rail, on)


## Trucks on the steel.
func _lock_on(r: Rail, d: float) -> void:
	# Land whatever was mid-air before locking on.
	if flip_kind != "":
		if _flip_p < 0.6 and not flip_kind in PLANTS:
			_clear_air_tricks()
		else:
			_finish_flip()
	if grab_kind != "":
		_finish_grab()
	var turns := roundi(absf(spin_deg) / 180.0) if absf(spin_deg) >= 140.0 else 0
	if turns > 0:
		_score_spin(turns)
	spin_deg = 0.0
	_spin_vel = 0.0

	var title := _reach_title
	var payday := reach_kind == "payday"
	if payday:
		G.add_special(-0.5)
	grind_kind = reach_kind
	rail = r
	_rail_d = d
	_rail_speed = _reach_speed
	_rail_t = 0.0
	_rail_offset = Vector3.ZERO
	_rail_blend = 0.0
	crouch = 0.0
	balance = _rng.randf_range(-0.06, 0.06)
	_balance_vel = 0.0
	velocity = r.tangent(d) * grind_dir * _rail_speed
	_set_state(State.GRIND)
	_orient_grind()
	# Straight back onto the rail just left is the same trick carrying on.
	var memo: Array = _rail_memory.get(r.get_instance_id(), [])
	if not payday and not memo.is_empty() and _clock - float(memo[0]) < RAIL_MEMORY and memo[1] == tricks.combo_id and tricks.active():
		_grind_entry = memo[2]
	else:
		if _switching:
			tricks.add("Rail Switch", 300)
			trick_started.emit("Rail Switch")
		_grind_entry = tricks.add(title, 3000 if payday else 220, not payday, payday)
		trick_started.emit(title)
		_credit()
	_rail_memory[r.get_instance_id()] = [_clock, tricks.combo_id, _grind_entry]
	_switching = false
	_magnet = false
	G.grind_started.emit(r.kind)
	_sfx("grind_start")
	Juice.shake(0.12)


## The board on a rail there: Y up, -Z where it points.
func _grind_frame(r: Rail, d: float) -> Basis:
	var along := r.tangent(d) * grind_dir
	var side := along.cross(Vector3.UP)
	var up := side.cross(along).normalized() if side.length_squared() > 0.001 else Vector3.UP
	var ahead := _rot(along, up, _grind_yaw).normalized()
	return Basis(ahead.cross(up).normalized(), up, -ahead)


func _orient_grind() -> void:
	var frame := _grind_frame(rail, _rail_d)
	up_normal = frame.y
	heading = -frame.z


func _grind(dt: float) -> void:
	if _stall != "":
		_stall_step(dt)
		return
	_rail_t += dt
	var tan := rail.tangent(_rail_d) * grind_dir
	_rail_speed = clampf(_rail_speed + (GRIND_ACCEL - GRAVITY_GROUND * tan.y) * dt, 5.0, GRIND_MAX_SPEED)
	var next_d := _rail_d + _rail_speed * grind_dir * dt
	var off_end := not rail.closed and (next_d <= 0.0 or next_d >= rail.length)
	_rail_d = clampf(next_d, 0.0, rail.length) if not rail.closed else rail.wrap_dist(next_d)
	_orient_grind()
	global_position = rail.sample(_rail_d)
	velocity = tan * _rail_speed
	tricks.accrue((700.0 if grind_kind == "payday" else 350.0) * dt, _grind_entry)
	var steer := _strength("right") - _strength("left")
	var tipped := _balance(dt, _fresh("right") - _fresh("left"), _rail_t)
	lean = balance

	if _held("ollie"):
		crouch = minf(1.0, crouch + dt / CROUCH_TIME)
	if _released("ollie") or _jump_buffer > 0.0 and not _held("ollie"):
		var power := lerpf(POP_MIN, POP_MAX, crouch) * 0.92 + 0.35 * G.upgrade("pop")
		var side := tan.cross(Vector3.UP).normalized()
		var hop := _rail_hop(side * signf(steer), tan) if absf(steer) > 0.5 else {}
		if hop.is_empty():
			_exit_grind(velocity + side * steer * 3.0 + Vector3.UP * power)
		else:
			_exit_grind(hop.velocity)
			_magnet = true
			_magnet_rail = hop.rail
			_switching = true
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


## A parallel rail within reach on the side being steered: {rail, velocity} to land on it.
func _rail_hop(side: Vector3, tan: Vector3) -> Dictionary:
	var city: Node = G.city
	if city == null or not city.has_method("find_rail"):
		return {}
	var pos := global_position
	for reach: float in [1.6, 2.6, 3.6]:
		var found: Dictionary = city.call("find_rail", pos + side * reach + tan * 2.0, velocity, 1.0)
		if found.is_empty() or found.rail == rail:
			continue
		var other: Rail = found.rail
		var p: Vector3 = found.point
		var across := (p - pos).dot(side)
		if across < 0.8 or absf(other.tangent(found.dist).dot(tan)) < 0.9 or absf(p.y - pos.y) > 1.2:
			continue
		var apex := maxf(pos.y, p.y) + 0.7
		var vy := sqrt(2.0 * GRAVITY_RISE * (apex - pos.y))
		var time := vy / GRAVITY_RISE + sqrt(2.0 * (apex - p.y) / GRAVITY_FALL)
		return {"rail": other, "velocity": tan * _rail_speed + side * (across / time) + Vector3.UP * vy}
	return {}


# --- stalls: lip tricks and post spins -----------------------------------------

## Hold grind arriving at the coping without much sideways speed.
func _try_lip() -> bool:
	if not _held("grind"):
		_lip_used = false
	if not vert or _lip_used or not _held("grind") or absf(global_position.y - _vert_point.y) > 0.7:
		return false
	if absf(velocity.dot(Vector3.UP.cross(vert_normal))) > 3.0:
		return false
	var city: Node = G.city
	if city == null or not city.has_method("find_rail"):
		return false
	var found: Dictionary = city.call("find_rail", _vert_point, Vector3.ZERO, 0.7)
	if found.is_empty() or (found.rail == _last_rail and _rail_cool > 0.0):
		return false
	var names: Array = LIP_NAMES[_direction()]
	_clear_air_tricks()
	_enter_stall("lip", found.rail, found.dist, names[0], names[1], 450)
	_lip_used = true
	return true


func _enter_stall(mode: String, r: Rail, d: float, title: String, kind: String, points: int) -> void:
	_mark_held()
	slide_angle = 0.0
	_stall = mode
	rail = r
	_rail_d = d
	_rail_t = 0.0
	_rail_offset = global_position - r.sample(d)
	_rail_blend_time = GRIND_BLEND_MAX
	_rail_blend = _rail_blend_time
	grind_kind = kind
	velocity = Vector3.ZERO
	balance = _rng.randf_range(-0.06, 0.06)
	_balance_vel = 0.0
	crouch = 0.0
	vert = false
	_grind_buffer = 0.0
	up_normal = (vert_normal * 0.25 + Vector3.UP).normalized() if mode == "lip" else Vector3.UP
	heading = _tangent(-vert_normal, up_normal) if mode == "lip" else _tangent(heading, Vector3.UP)
	_set_state(State.GRIND)
	_grind_entry = tricks.add(title, points)
	trick_started.emit(title)
	_credit()
	G.grind_started.emit(r.kind)
	_sfx("grind_start")
	Juice.shake(0.12)


func _stall_step(dt: float) -> void:
	_rail_t += dt
	_rail_blend = maxf(0.0, _rail_blend - dt)
	global_position = rail.sample(_rail_d) + _rail_offset * smoothstep(0.0, 1.0, _rail_blend / _rail_blend_time)
	velocity = Vector3.ZERO
	tricks.accrue((600.0 if _stall == "natas" else 250.0) * dt, _grind_entry)
	var steer := _strength("right") - _strength("left")
	if _stall == "natas":
		heading = _rot(heading, Vector3.UP, -(7.0 + steer * 3.0) * dt).normalized()
	var tipped := _balance(dt, _fresh("right") - _fresh("left"), _rail_t * 0.7)
	lean = balance
	if _held("ollie"):
		crouch = minf(1.0, crouch + dt / CROUCH_TIME)
	var pop := _released("ollie")
	if tipped:
		var away := vert_normal if _stall == "lip" else heading
		_leave_special_states()
		velocity = away * 2.0
		force_bail("balance")
	elif _stall == "lip":
		if pop or (_rail_t > 0.3 and not _held("grind") and not _held("ollie")) or _rail_t > 3.0:
			_drop_in(pop)
	elif pop or _rail_t > 3.0:
		var out := heading * 3.0 + Vector3.UP * lerpf(POP_MIN, POP_MAX, crouch)
		_exit_grind(out)


## Back down the transition the stall was on.
func _drop_in(popped: bool) -> void:
	var rock := grind_kind == "rock"
	var n := vert_normal
	_leave_special_states()
	var lip := global_position
	_start_air()
	vert = true
	_vert_point = lip
	_vert_prog = 1.0
	_vert_time = 1.0
	global_position = lip + n * 0.08
	_rotate_frame(up_normal, n)
	heading = _tangent(Vector3.UP if rock else Vector3.DOWN, n)
	velocity = n * 0.6 + Vector3.UP * (3.0 if popped else -0.5)
	_no_land = 0.08
	crouch = 0.0


# --- flow -----------------------------------------------------------------------

func _credit() -> void:
	_flow_run += 1
	_flow_idle = 0.0
	var level := mini(FLOW_MAX, _flow_run / FLOW_STEP)
	if level > flow:
		_set_flow(level)
		G.toast.emit("FLOW x%d" % level, "good")
		_sfx("boost")
		Juice.kick_fov(5.0)


func _set_flow(level: int) -> void:
	_flow_idle = 0.0
	if level == flow:
		return
	flow = level
	flow_changed.emit(flow)


## Drop rail / car references when leaving a state for any reason.
func _leave_special_states() -> void:
	_drop_reach()
	_stall = ""
	if rail:
		_last_rail = rail
		_rail_cool = RAIL_COOLDOWN
		var memo: Array = _rail_memory.get(rail.get_instance_id(), [])
		if not memo.is_empty():
			memo[0] = _clock
	rail = null
	grind_kind = ""
	_let_go()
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
		_wall_gap = maxf(0.0, (global_position - p).dot(_wall_n) - 0.05)
		if _wall_gap == 0.0:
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
	var closing := minf(_wall_gap, WALL_CLOSE * dt)
	_wall_gap -= closing
	global_position -= _wall_n * closing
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
	if _wall_t > WALLRIDE_TIME or not _held("grind") or _cast(at, at - _wall_n * (0.7 + _wall_gap)).is_empty():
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


# --- the pushing leg ----------------------------------------------------------

## The stride is its own clock, apart from the thrust above, which alone moves him. A stroke begun is finished unless he
## brakes, loads, swings or leaves the ground. From a standstill three quick ones, then an unhurried one with a ride on
## both feet after it, and holding speed one every two or three seconds. Never quite in time.
func _stride(dt: float, able: bool, wants: bool, speed: float, cruise: float) -> void:
	var frame := Engine.get_physics_frames()
	if frame - _stride_tick > 1:
		push_phase = 0.0
		_stride_rest = 0.0
	_stride_tick = frame
	if not able:
		push_phase = 0.0
		_stride_rest = 0.4 # time for the foot to get home
		return
	if push_phase > 0.0:
		push_phase += dt / _stride_long
		if push_phase >= 1.0:
			push_phase = 0.0
		return
	_stride_rest -= dt
	if not wants:
		_stride_brisk = 0
		return
	if speed < 3.0 and _stride_brisk == 0:
		_stride_brisk = 3
		_stride_rest = 0.0
	if _stride_rest > 0.0:
		return
	_stride_n += 1
	var vary := fposmod(sin(_stride_n * 12.9898) * 43758.5453, 1.0) # no metronome, and no dice anyone else rolls
	if _stride_brisk > 0:
		_stride_brisk -= 1
		_stride_long = 0.78 + 0.08 * vary
		_stride_rest = 0.0 if _stride_brisk > 0 else 0.6
	else:
		_stride_long = 1.1 + 0.2 * vary
		# well under his speed he works at it; holding it, a long ride between
		_stride_rest = 0.25 + 0.2 * vary if speed < cruise - 1.0 else 1.1 + 0.6 * fposmod(vary * 7.0, 1.0)
	push_phase = dt / _stride_long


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
		velocity = velocity.move_toward(Vector3.ZERO, (BAIL_GRIP + BAIL_DRAG * velocity.length()) * dt)
		_bail_carry = _bail_carry.move_toward(Vector3.ZERO, BAIL_CARRY * dt)
		_rotate_frame(up_normal, _blend_up(up_normal, n, 1.0 - exp(-12.0 * dt)))
	_clear_walls(dt)
	_clear_poles(dt)
	_steer_get_up()
	if bail_t <= 0.0:
		bail_t = 0.0
		_invuln = INVULN
		var flat := _bail_carry
		heading = _flat(flat if flat.length() > 1.0 and not _bail_steered else heading, _safe_heading)
		up_normal = Vector3.UP
		velocity = heading * maxf(flat.length(), 4.0 if _bail_steered else 2.0)
		crouch = 0.0
		if grounded:
			_set_state(State.GROUND)
		else:
			_start_air()


## Keep limbs and board out of walls: ease the body off anything closer than its radius and
## let it slide along.
func _clear_walls(dt: float) -> void:
	var from := global_position + Vector3.UP * 0.5
	var push := Vector3.ZERO
	for i in 8:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 8.0)
		var hit := _cast(from, from + dir * BAIL_CLEAR)
		if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.5:
			continue
		var n := _flat(hit.normal, -dir)
		var gap := (from - (hit.position as Vector3)).dot(n)
		var need := n * maxf(0.0, BAIL_CLEAR - gap)
		if need.length_squared() > push.length_squared():
			push = need
		if velocity.dot(n) < 0.0:
			velocity = velocity.slide(n)
		if _bail_carry.dot(n) < 0.0:
			_bail_carry = _bail_carry.slide(n)
	if push != Vector3.ZERO:
		_move_clear(push.limit_length(6.0 * dt))


## A pole ahead of a fall: it goes down past one side of it, its line bent just enough before anything is drawn.
func _choose_side() -> void:
	var city: Node = G.city
	var posts: Variant = city.get("posts") if city != null else null
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if not posts is Array or flat.length() < 1.0:
		return
	var dir := flat.normalized()
	var right := dir.cross(Vector3.UP)
	for post: Vector4 in posts:
		var off := Vector3(post.x - global_position.x, 0.0, post.z - global_position.z)
		var along := off.dot(dir)
		var aside := off.dot(right)
		if absf(global_position.y - post.y) > 1.5 or along < 0.1 or along > 0.5 + flat.length() * 0.5 or absf(aside) >= BAIL_PAST:
			continue
		var out := (dir * along - right * (BAIL_PAST - absf(aside)) * (1.0 if aside >= 0.0 else -1.0)).normalized()
		var turned := dir.signed_angle_to(out, Vector3.UP)
		flat = flat.rotated(Vector3.UP, clampf(turned, -0.7, 0.7))
		velocity = Vector3(flat.x, velocity.y, flat.z)
		return


## He does not lie or get up with a pole through him: eased off to one side of it, the side he is on or going past.
func _clear_poles(dt: float) -> void:
	var city: Node = G.city
	var posts: Variant = city.get("posts") if city != null else null
	if not posts is Array:
		return
	for post: Vector4 in posts:
		var off := Vector3(global_position.x - post.x, 0.0, global_position.z - post.z)
		if absf(global_position.y - post.y) > 1.5 or off.length() >= BAIL_POLE:
			continue
		var across := _flat(velocity, heading).cross(Vector3.UP)
		var way := across * (1.0 if across.dot(off) >= 0.0 else -1.0)
		_move_clear(way * minf(BAIL_POLE - off.length(), 6.0 * dt))


func _move_clear(offset: Vector3) -> void:
	move_and_collide(offset)


## A direction pressed while getting up is where the rider sets off, relative to the screen.
## Holding forward alone (the usual state) keeps the line of travel.
func _steer_get_up() -> void:
	var x := _strength("right") - _strength("left")
	if absf(x) < 0.3 and _strength("back") < 0.3:
		return
	var y := _strength("fwd") - _strength("back")
	var ahead := heading
	var cam: Camera3D = G.camera
	if cam != null and is_instance_valid(cam) and cam.is_inside_tree():
		ahead = _flat(-cam.global_basis.z, heading)
	if _bail_steered and cam == null:
		return
	var right := ahead.cross(Vector3.UP)
	var want := _flat(ahead * y + right * x, ahead)
	# never set off into the wall the body is lying beside
	var from := global_position + Vector3.UP * 0.5
	var hit := _cast(from, from + want * 1.4)
	if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.5:
		want = _flat(want.slide(hit.normal), want)
	heading = want
	_bail_steered = true


func _respawn() -> void:
	wide_shot = false
	_magnet = false
	_switching = false
	slide_angle = 0.0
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
	_drop_reach()
	if state == s:
		return
	if state == State.AIR and s != State.AIR:
		_coyote = 0.0
	if s != State.AIR and s != State.GROUND and s != State.MANUAL:
		_drop_plant()
	state = s
	if s == State.GROUND or s == State.MANUAL:
		_used_posts.clear()
	_stuck_t = 0.0
	state_changed.emit(s)


func _drop_reach() -> void:
	_reach_rail = null
	reach_t = 0.0
	reach_kind = ""


func _end_overclock() -> void:
	overclock = false
	Juice.set_slow(1.0, "overclock") # a finisher keeps its own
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


## Every rotation goes through here so a short or drifted axis can never reach the engine.
func _rot(v: Vector3, axis: Vector3, angle: float) -> Vector3:
	if axis.length_squared() < 1e-8:
		return v
	return v.rotated(axis.normalized(), angle)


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
	if _seen_pos.is_finite() and (state == State.GROUND or state == State.MANUAL or state == State.AIR):
		var rise := (global_position - _seen_pos - velocity * _tick).dot(up)
		if absf(rise) > STEP_FROM and absf(rise) < 0.6:
			step_lag = clampf(step_lag + rise, -0.5, 0.5)
	_seen_pos = global_position
	step_lag *= exp(-_tick / STEP_TAU)
	var shown := slide_angle
	if (state == State.GROUND or state == State.MANUAL) and speed > WOBBLE_FROM:
		# trucks getting nervous near the top end: seen, never steering
		shown += sin(_clock * 34.0) * 0.024 * smoothstep(WOBBLE_FROM, 17.0, speed)
	# Glancing off a wall turns his path in one tick. The board is seen to swing round after it, not to jump.
	var jump := fwd.signed_angle_to(_seen_fwd.slide(up), up) if _seen_fwd.slide(up).length_squared() > 0.1 else 0.0
	_seen_fwd = fwd
	if absf(jump) > SWING_FROM and absf(jump) < 2.6 and (state == State.GROUND or state == State.AIR):
		_swing = clampf(_swing + jump, -2.0, 2.0)
	_swing *= exp(-_tick / SWING_TAU)
	shown += _swing
	if shown != 0.0:
		fwd = _rot(fwd, up, shown).normalized()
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
				if v <= 0.3 and _latched.has(a):
					v = 1.0
		_now[a] = v
	_latched.clear()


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
	# touching down the wheels bite: louder and lower for a moment, by how hard he hit
	s.call("set_loop", "roll_asphalt", minf(1.0, speed / 5.0) * (0.8 + 0.7 * land_impact) if rolling else 0.0, (0.75 + k * 0.6) * (1.0 - 0.22 * land_impact))
	s.call("set_loop", "grind", 0.9 if (state == State.GRIND and _stall == "") or state == State.WALLRIDE else 0.0, 0.85 + k * 0.4)
	s.call("set_loop", "wind", clampf((speed - 4.5) / 10.0, 0.0, 1.0) * 0.7 + 0.07 * flow, 0.9 + k * 0.3 + 0.05 * flow)
