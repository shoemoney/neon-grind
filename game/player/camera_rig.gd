class_name CameraRig
extends Node3D
## Third person chase camera: critically damped position and yaw, vert-air top view, orbit,
## title reveal and cinematic shots.

enum Mode {CHASE, ORBIT, CINEMATIC}

const Lens := preload("res://ai/lens.gd")
const Sight := preload("res://look/sight_index.gd")
const Hole := preload("res://look/lens_hole.gd")

const DIST := 3.0
const HEIGHT := 1.3
const LOOK_HEIGHT := 1.5 ## over the shoulders, so the rider stands on the lower third
const SPEED_HEIGHT := 0.95 ## the lens gets low when it is flying
const FEET_FLOOR := 0.62 ## grounded feet never lower than this (1 = bottom edge): the combo text lives there
const HANDHELD := 0.05 ## noise gain: about 3 cm of drift at speed
const WEAVE := 0.06
const CUT_POINTS := 8000
const CUT_TIME := 0.7
const CUT_EVERY := 20.0
const HERO_HEIGHT := 1.75
const MIN_HERO := 0.42 ## share of screen height for a standing rider when cruising (he rides crouched: about 0.8 of this)
const MIN_HERO_FAST := 0.37 ## and flat out: a step back, so speed opens the picture
const AIR_BACK := 0.3 ## metres the lens steps back per metre of air
const AIR_BACK_MAX := 1.8
const MIN_AIR_HERO := 0.36 ## in any air or gap shot (a tucked rider is about 0.8 of this)
const MIN_FLIP_HERO := 0.5 ## and once a flip starts: he is at full stretch, with the board hanging under him
const MIN_GRAB_HERO := 0.78 ## tucked up in a grab he takes half of that
const OVER_FLOOR := 0.95 ## the lens never sits lower than this over the ground, ramp or box under it
const VERT_OFF := 3.35 ## metres the lens hangs out from the wall over a vert air
const VERT_PITCH := 0.75 ## radians, 43 degrees
const PROP_CLEAR := 1.3 ## and keeps this far from set pieces, or their edge cuts the frame
const ROLL_LEAN := 0.03 ## radians the picture leans with him in any turn
const ROLL_CARVE := 0.085 ## and by the load of a hard one, about 6 degrees flat out
const ROUGH := {"asphalt": 1.0, "grit": 1.5, "wood": 0.55, "metal": 0.45, "concrete": 0.4, "ramp": 0.3} ## how much road comes up through the lens
const SURGE := 0.045 ## metres of reach per m/s2: pulled away by boost, caught up under braking
const GRIND_SIDE := 0.5 ## radians the camera swings to the side on a rail
const FOV := 63.0 ## standing still
const FOV_ROLL := 66.0 ## at 5 m/s, a stroll
const FOV_CRUISE := 74.0 ## at 9 m/s: the first step up in pace must be seen, not only the last
const FOV_FAST := 86.0
const FOV_PER_FLOW := 1.5
const FIGHT_RANGE := 14.0
const FIGHT_DIST := 4.1
const FIGHT_UP := 0.3
const FIGHT_YAW := 0.61 ## 35 degrees toward the pack
const BOSS_RANGE := 48.0 ## across the whole terrace
const BOSS_LEVEL := 14.0 ## but not from a storey far below
const BOSS_FOV := 75.0 ## the rider is about a quarter of the screen at BOSS_DIST
const BOSS_FOV_FAR := 45.0 ## the further off he is, the longer the lens and the further back it stands: both of them grow, he most
const BOSS_DIST_FAR := 6.6
const BOSS_SIDE := 0.2 ## radians to one side of the line between them, or the hero stands in front of his legs
const BOSS_DIST := 5.2
const BOSS_HEIGHT := 1.7
const BOSS_HEADROOM := 0.115 ## his health bar covers the top twelfth
const FRAME_FOV_MAX := 88.0
const FEET_AT := 0.66 ## rider's feet this far below centre (1 = bottom edge)
const COVER_SOON := 0.4 ## seconds: somebody he is about to pass is looked over before he is in the way
const COVER_UP := 0.8 ## metres, enough to see over a hat
const NEAR_BODY := 3.2 ## metres from the lens within which people in the picture count against a view
const HERO_MIN := 3.4 ## in a fight the lens never comes closer than this
const ATTACKER_CONE := 0.66 ## the nearest attacker stays this close to the view direction
const GRIND_LOW := 1.0 ## first second of a grind: low and close
const GRIND_CLOSE := 1.68
const GRIND_REACH := 1.7 ## and the rest of it
const MOMENT_POINTS := 10000
const MOMENT_TIME := 0.8
const MOMENT_SLOW := 0.6
const MOMENT_YAW := 1.7
const ACTION_TIME := 0.9
const ACTION_YAW := 0.9
const WIDE_BACK := 2.4
const HOSTILE: PackedStringArray = ["thug", "enforcer", "boss", "drone"]
const POS_TIME := 0.07
const HEIGHT_TIME := 0.16
const HEIGHT_TIME_DOWN := 0.09 ## falling: stay with him, or the landing drops off the frame
const YAW_TIME := 0.22
const YAW_TIME_AIR := 0.75
const VIEW_YAW: Array[float] = [0.0, 0.4, -0.4, 0.8, -0.8, 1.2, -1.2]
const VIEW_UP: Array[float] = [0.0, 0.3, 0.6]
const VIEWS := 21
const VIEWS_PER_FRAME := 3 ## the whole fan is looked at again every seven frames
const VIEW_AHEAD := 0.55 ## seconds: a side has to be clear where he is going, not just where he is
const NEAR_FACE := 4.0
const WALL_TURN := 0.5 ## radians at most that the view turns away from a wall beside the lens
const WALL_OFF := 3.35 ## metres the lens keeps off a wall he rides along
const WALL_BACK := 4.1 ## and off one he goes straight up
const WALL_TRAIL := 3.0
const RIDE_TRAIL := 1.7 ## and in a wallride: less far behind, so he is seen from the side of his line,
const RIDE_UP := 0.5 ## and from lower, against the wall and the sky
const WALL_FOV := 54.0 ## he has to be kept at arm's length here, so the lens comes closer instead
const SIDE_ROOM := 2.2
const BALL := 0.25 ## the room the lens itself needs
const BALL_LEAST := 0.21 ## and what will do for a picture, where the other way is to jump
const BALL_LAST := 0.13 ## the last resort before a jump: clear of the wall, and no more
const RING := 16 ## directions a fight can be filmed from,
const RING_UP: Array[float] = [0.18, 0.38] ## each from close and low, and from as far off as he may get small
const RING_PER_FRAME := 4 ## the whole ring is looked at again every eight pictures
const RING_SOON := 0.35 ## seconds: judged where everybody will be when the lens gets there
const RING_BETTER := 0.3 ## another side has to be this much better to be worth the move
const RING_HOLD := 0.5 ## seconds at least on one side
const RING_TURN := 1.5 ## rad/s: a swing the eye can follow
const RING_SPIN := 1.87 ## and the most the view itself turns while it swings
const RING_WAY := 0.15 ## what it costs to swing past a bad side on the way to a good one
const RING_WALL := 0.24 ## share of the picture one wall may take before it counts against a side
const RING_FRONT := 0.2 ## and all that stands between the lens and him together: a frame of posts is many small faces
const STRUCK := 0.5 ## seconds after a blow the picture belongs to him and the man he hit,
const STRUCK_TURN := 1.1 ## and the lens hardly swings: rad/s,
const STRUCK_SPIN := 2.2 ## nor turns
const HERO_NEAR := 3.1 ## the least it takes when the lens is wide
const LENS_IN := 9.0 ## m/s at most that the lens comes in on him while somebody fights him,
const LENS_NEAR := 2.8 ## and it never comes nearer: beside a wall it slides along, or rises
const POST_TIME := 0.08 ## seconds a post may stand in front of him before the lens steps aside
const CROWD_NEAR := 6.0 ## two men this close and the lens rises and draws back,
const CROWD_UP := 0.04 ## radians
const CROWD_BACK := 0.2 ## metres
const PACK := 3 ## this many within PACK_NEAR metres are a pack:
const PACK_NEAR := 4.0
const PACK_BACK := 1.34 ## the lens draws back this much more,
const PACK_RISE := 0.35 ## and up, where there is no roof,
const ROOF_SEEN := 5.0 ## metres over him that are looked at for one
const UNDER_ROOF := 1.45 ## and how far below it the lens then stays
const PACK_SLOW := 0.6 ## and every turn of the view in the fight takes this share of its speed
const MAX_ROLL := 0.11 ## radians, about 6 degrees: the horizon leans no further, on a wall, in a finisher or under a blow
const FIGHT_ROLL := 0.048 ## and in a fight under 3 degrees
const AIR_HERO_MOST := 0.5 ## off a wall or a lip he takes no more of the height than this: the coping and the way down stay in,
const AIR_HERO_LEAST := 0.4 ## and no less than this
const BEHIND_COST := 1.4 ## a side from which he and the man attacking stand one behind the other
const FIGHT_TURN := 1.87 ## rad/s (107 degrees): in a fight nothing turns the view faster, whatever asks for it,
const HAND_TURN := 5.8 ## but the player's own stick
const BLOW_STILL := 0.15 ## seconds after the world has stopped for a blow that nothing turns
const LET_DOWN := 0.6 ## seconds after a fight that the view still eases over to the chase, not snaps
const KEEP_TURN := 5.0 ## rad/s at most that keeping all of him in the picture adds
const FIGHT_MOVE := 22.0 ## and no corner makes the lens hop round him faster than this, m/s
const PUNCH_FOV := 12.0 ## degrees the picture closes in on a big hit,
const PUNCH_IN := 0.07 ## real seconds to get there,
const PUNCH_HOLD := 0.4 ## share of the whole it stays, before it eases out
const PUNCH_TURN := 0.09 ## radians at most that the view turns toward the point of contact
const FIGHT_GLIDE := 27.0 ## m/s, when no step is free and it has to go through something
const BLIND_MOST := 0.25 ## seconds a fight's lens may be behind something before it hops out
const HELD_MOST := 0.5 ## seconds at most on a half blind way past a corner
const HERO_LEAST := 0.232 ## and whatever else is to be shown, the picture never gets so wide or so far off that he is less than this
const FIGHT_HERO := 0.252 ## he never stands smaller than this share of the picture's height in a fight
const SWOOP := 24.0 ## m/s at most that the lens moves round him
const SPIN := 6.5 ## and rad/s that it turns
const RECENTRE_AFTER := 1.2
const RECENTRE_TIME := 0.4 ## the swing home eases in as well as out, and waits while he stands still
const MOUSE_RATE := 0.0032
const STICK_RATE := 2.8

var camera: Camera3D
var target: Node3D ## defaults to G.player
var mode: Mode = Mode.CHASE

var _pivot := Vector3.ZERO
var _pivot_vel := Vector3.ZERO
var _yaw := 0.0
var _yaw_vel := 0.0
var _yaw_goal := 0.0
var _reverse_t := 0.0
var _lead := 0.0
var _roll := 0.0
var _in_brawl := false
var _stuck := 0.0
var _blow := 0.0 ## seconds left of a blow
var _aimed := Quaternion() ## the view as the chase left it, before anything done to the picture alone,
var _aimed_on := false ## and whether that was the last picture shown
var _after_fight := 0.0 ## seconds the limit on turning stays on once a fight is over
var _fight_q := Quaternion() ## where the view of the fight really pointed last
var _away := 0.0 ## radians the view of a fight is turned from a wall beside it
var _bowed := 0.0 ## and tilted down from a low roof over the lens
var _struck: Node3D ## the man he hit last
var _struck_t := 0.0
var _hp_was := {}
var _ring_most := RING_TURN
var _sky := 0.88
var _close := 0.0 ## share of the picture one face nearer than NEAR_FACE takes, and
var _front := 0.0 ## share of the picture standing in front of him, as _wall_share saw it last
var _wall_faces := Vector3.BACK ## and the way the biggest one faces
var _dist := DIST
var _vert_w := 0.0
var _vert_normal := Vector3.BACK
var _orbit_yaw := 0.0
var _orbit_pitch := 0.0
var _orbit_idle := 9.0
var _orbit_vel := Vector2.ZERO ## yaw, pitch speed of the swing home
var _mouse := Vector2.ZERO
var _ready_snap := true
var _side := 0.0
var _side_sign := 1.0
var _was_grind := false
var _dip := 0.0
var _air_back := 0.0
var _trick_share := MIN_FLIP_HERO
var _tight := 0.0 ## 1 while a grab or flip is on in the air
var _lift := 0.0
var _reach := DIST ## how far back the shot wants to be right now
var _lift_low := 0.0 ## the same, measured before the wall sweep
var _surge := 0.0
var _last_spd := 0.0
var _text_tilt := 0.0
var _dip_vel := 0.0
var _vert_point := Vector3.ZERO
var _fight := 0.0
var _fight_near := false
var _company := 0.0 ## 1 with an enemy about
var _cover := 0.0
var _cover_goal := 0.0
var _scan_t := 0.0
var _crowd: Node
var _people: Array[Node3D] = [] ## everybody but him close enough to get in the way of the lens
var _action_t := 0.0 ## counts down through a big-air side angle
var _action_sign := 1.0
var _wide := 0.0
var _probe := PhysicsRayQueryParameters3D.new()
var _centroid := Vector3.ZERO
var _boss: Node3D
var _nearest: Node3D
var _hostile_near := false
var _scale_was := 1.0 ## time scale at the last picture
var _long_way := 0.0 ## which way round him the lens goes when the short way is through a wall
var _beside := 0.0 ## the chase looks this far past him, away from a wall,
var _beside_goal := 0.0
var _beside_n := 0
var _drawn: Node ## the rider as drawn
var _ring_on := false ## a fight is being filmed
var _crowded := 0.0 ## 1 with two or more men near
var _pack := 0.0 ## 1 with PACK or more on him
var _ring_left := 0.0 ## seconds it still is after the last one has gone
var _ring_cost: PackedFloat32Array = []
var _ring_off: PackedFloat32Array = [] ## how far each looks past him, away from a wall
var _ring_wall: PackedFloat32Array = [] ## and how much of its picture one wall takes
var _room := 1.0 ## 0 when the side it films from has a wall in the picture: no drawing back into that
var _ring_next := 0
var _ring_pick := 0
var _ring_held := 0.0
var _ring_yaw := 0.0 ## where the lens looks from, as _yaw
var _ring_vel := 0.0
var _ring_up := 0.18
var _ring_tight := false
var _ring_ease := 0.0 ## 1 as a fight begins or ends: the lens walks over, it does not leap
var _ring_far := 0.0 ## 0 close, 1 as far off as it goes
var _ring_lean := 0.0 ## the view leans from him towards the next attacker
var _ring_stick := 0.0 ## what the right stick had turned at the last picture
var _foes: Array[Node3D] = [] ## enemies near enough to matter, nearest first
var _next_foe: Node3D ## the one who strikes next
var _boss_yaw := 0.0
var _boss_turn := 0.0 ## the way it last swung round
var _boss_dist := BOSS_DIST
var _fov := FOV
var _punch_at := Vector3.ZERO
var _punch_long := 0.0 ## real seconds a push lasts, 0 = none
var _punch_t := 0.0
var _real := 0.0 ## real seconds since the last picture
var _cut_t := 0.0 ## highlight cut running
var _cut_cool := 0.0
var _cut_side := 1.0
var _boss_w := 0.0
var _edge_up := 0.0
var _fight_back := 1.0 ## how much further off a close fight is filmed
var _bias := 0.0 ## yaw toward the fight
var _high := 0.0 ## 1 in the air off a wall or a lip: the lens opens until the way down is in the picture
var _high_t := 0.0
var _view_cost := PackedFloat32Array()
var _view_next := 0
var _view_pick := 0
var _view_off := Vector2.ZERO ## yaw and rise that clear the shot
var _view_vel := Vector2.ZERO
var _riding := 0.0 ## 1 in a wallride: seen from more to the side, and lower
var _wall_w := 0.0 ## riding a wall or a transition: filmed from out in the open, along it
var _wall_n := Vector3.BACK
var _wall_side := 1.0
var _wall_along := 0.0
var _wall_lat := 0.0 ## m/s along the wall
var _shove := 0.0
var _hang := 0.0 ## 1 in a held grab at the top of a vert air
var _snug := 0.0 ## 1 on a rail with nobody about
var _arm := Vector3.ZERO ## last picture's lens, from his shoulders
var _rel := Vector3.ZERO ## and from his feet, where it ended up
var _held := 0.0 ## how long the lens has been feeling its way past a corner
var _capped := false ## this picture is of a fight and no cut: what moves the view has a speed limit
var _look_q := Quaternion.IDENTITY
var _swoop_from_here := true
var _chin := 0.0
var _crown := Vector3.UP ## the way his head points, as drawn
var _aside := 0.0 ## metres to the right the lens has stepped because of a post
var _aside_goal := 0.0
var _aside_free := 0.0
var _post_t := 0.0
var _aside_wait := 0.0
var _post_look := 0.0
var _posts: Array[PackedVector3Array] = [] ## the thin and tall things near him
var _loose := {} ## and those only a ray has found: collider -> [post, time left]
var post_cover := false ## something drawn stands in front of him in this picture: Look opens the hole round him
var _sight: RefCounted ## every drawn triangle of the city (look/sight_index.gd), colliders or not
var _round := Vector3.ZERO ## how the lens stands off its spot for something drawn: radians round him, metres up, share nearer
var _round_goal := Vector3.ZERO
var _round_clear := 0.0 ## seconds the spot itself has been clear again
var _blind := 0.0 ## seconds a fight's lens has been behind something solid, held there by its own speed limit
var _sheet := false ## the last look for a flat sheet in front of the lens
var _sheet_left := 0
var _wall_odd := false ## the walls are asked about every other picture
var _wall_seen := false
var _covered_for := 0.0 ## seconds the hole stays open after the last thing went by
const PANEL := 1.6 ## metres: a surface this near over most of the upper picture is a flat sheet, whatever it is
const CROWN := 1.45 ## metres round a tree's head that are leaves
var _crowns: PackedVector3Array = []
var _crowns_city: Node
const DUCK_AHEAD := 0.15 ## seconds of his way ahead at which the lens asks whether it will still see him
const DUCK_IN := 12.0 ## m/s over or in front of what is coming between
const DUCK_OUT := 2.5 ## and back out slowly, or a row of posts would pump the picture
var _duck := Vector3.ZERO
var _ducked := Vector3.ZERO ## what of it the lens has
var _props: Array[AABB] = [] ## visual bounds of big set pieces whose colliders are smaller or absent
var _props_city: Node
var _kits_city: Node
var _kits_found: Array = []
var _grind_t := 9.0
var _moment := 0.0 ## real seconds left of the hero moment
var _moment_sign := 1.0
var _time := 0.0
var _noise := FastNoiseLite.new()
var _sweep := PhysicsShapeQueryParameters3D.new()
var _small := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()

var _reveal_target: Variant
var _reveal_dist := 8.0
var _reveal_height := 3.0
var _reveal_speed := 0.25
var _reveal_angle := 0.0
var _cine_pos := Vector3.ZERO
var _cine_look := Vector3.ZERO
var _cine_left := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.08
	camera.far = 900.0
	add_child(camera)
	camera.make_current()
	G.camera = camera
	_noise.frequency = 1.0
	var ball := SphereShape3D.new()
	ball.radius = BALL
	_sweep.shape = ball
	_sweep.collision_mask = 1 | 2
	_ray.collision_mask = 1 | 2
	_probe.collision_mask = 1
	G.combo_banked.connect(_on_banked)
	add_child(Lens.Clear.new(self))


func _exit_tree() -> void:
	_end_moment()


## A huge bank earns a beat of slow motion and a swing round the rider.
func _on_banked(total: int, _line: String) -> void:
	var player: Node3D = target if target else G.player
	if total < MOMENT_POINTS or mode != Mode.CHASE or G.state != "play" or player == null:
		return
	if player.get("overclock") or (player.has_method("steering") and float(player.call("steering")) > 0.3):
		return
	_moment = MOMENT_TIME
	_moment_sign = -1.0 if player.get("switch_stance") else 1.0
	Juice.set_slow(MOMENT_SLOW, "moment")


func _end_moment() -> void:
	if _moment <= 0.0:
		return
	_moment = 0.0
	Juice.set_slow(1.0, "moment") # Overclock or a finisher keep theirs

## Follow `skater` and snap instead of flying whenever it teleports.
func setup(skater: Node3D) -> void:
	target = skater
	if skater.has_signal("teleported") and not skater.is_connected("teleported", snap):
		skater.connect("teleported", snap)
	if skater.has_signal("landed") and not skater.is_connected("landed", _on_landed):
		skater.connect("landed", _on_landed)
	if skater.has_signal("trick_started") and not skater.is_connected("trick_started", _on_trick):
		skater.connect("trick_started", _on_trick)
	snap()


## Specials, and any air trick on a fat combo, get a short side angle.
func _on_trick(trick_name: String) -> void:
	var player: Node3D = target if target else G.player
	if player == null:
		return
	highlight(player)
	if int(player.get("state")) != 1 or player.get("vert") or _action_t > 0.0 or _cut_t > 0.0:
		return
	var tricks: Object = player.get("tricks")
	var big := trick_name == "Diamond Drop" or (tricks != null and int(tricks.call("total")) >= 10000)
	var vel: Vector3 = player.get("velocity")
	if big or (float(player.get("air_height")) > 2.5 and vel.y > 0.0):
		action_shot(player)


## A hard cut to a low side angle for a huge combo, then straight back. At most every CUT_EVERY.
func highlight(player: Node3D) -> bool:
	var tricks: Object = player.get("tricks")
	var state := int(player.get("state"))
	if tricks == null or int(tricks.call("total")) < CUT_POINTS or (state != 1 and state != 2):
		return false
	# (nor while a fight is still in the picture: there the lens walks, it does not jump)
	if _cut_cool > 0.0 or mode != Mode.CHASE or _moment > 0.0 or _hostile_near or _ring_on or _boss != null or player.get("vert"):
		return false
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var head := player.global_position + Vector3.UP
	var a := _clearance(head, right * 3.0)
	var b := _clearance(head, -right * 3.0)
	if maxf(a, b) < 0.9:
		return false
	_cut_side = 1.0 if a >= b else -1.0
	_cut_t = CUT_TIME
	_cut_cool = CUT_EVERY
	return true


## A side angle of at most ACTION_TIME, only when the landing is flat and far enough off.
func action_shot(player: Node3D) -> bool:
	if not _safe_landing(player.global_position, player.get("velocity")):
		return false
	_action_t = ACTION_TIME
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var head := player.global_position + Vector3.UP
	_action_sign = 1.0 if _clearance(head, right * 3.0) >= _clearance(head, -right * 3.0) else -1.0
	return true


## Follow the arc: true when it comes down on flat ground no sooner than the shot ends.
func _safe_landing(from: Vector3, vel: Vector3) -> bool:
	var world := get_world_3d()
	if world == null:
		return false
	var p := from + Vector3.UP * 0.2
	var v := vel
	for i in 25:
		var next := p + v * 0.1 + Vector3.DOWN * 0.1
		v.y -= 1.9
		_probe.from = p
		_probe.to = next
		var hit := world.direct_space_state.intersect_ray(_probe)
		if not hit.is_empty():
			return (hit.normal as Vector3).y > 0.9 and i >= 6
		p = next
	return false


## Everyone who could be a threat: the "npcs" group, else the crowd's actors. Combat.threats is not
## used: it only lists off-screen attackers mid wind-up, as HUD arrow data.
func _threats() -> Array:
	var npcs := get_tree().get_nodes_in_group("npcs")
	if not npcs.is_empty():
		return npcs
	if _crowd == null or not is_instance_valid(_crowd):
		_crowd = get_tree().get_first_node_in_group("crowd")
	return _crowd.get("actors") if _crowd != null else []


## Ten times a second: who is close, where is the pack, is someone standing in front of the hero?
func _scan_fight(hero: Vector3) -> void:
	_fight_near = false
	_cover_goal = 0.0
	_boss = null
	_nearest = null
	_hostile_near = false
	var closest := INF
	var eye := camera.global_position
	var to_hero := hero + Vector3.UP - eye
	var depth := to_hero.length()
	var near: Array[Vector3] = []
	_foes.clear()
	_people.clear()
	var going: Vector3 = target.get("velocity") * COVER_SOON if target != null and "velocity" in target else Vector3.ZERO
	for actor: Variant in _threats():
		if not is_instance_valid(actor):
			continue
		var a := actor as Node3D
		if a != null and a != target and a.is_visible_in_tree() and a.global_position.distance_squared_to(hero) < 81.0:
			_people.append(a)
		if a != null and a != target and _cover_goal < 1.0:
			# a body against the lens or on the line from it to him, now or in a moment: rise over it
			for ahead: Vector3 in [Vector3.ZERO, going]:
				var rel := a.global_position + Vector3.UP - eye - ahead
				var along := rel.dot(to_hero) / maxf(depth, 0.01)
				if rel.length() < 1.7 or (along > 0.0 and along < depth - 0.7 and (rel - to_hero * (along / depth)).length() < 0.7):
					_cover_goal = 1.0
		if a == null or ("alive" in a and not a.get("alive")) or ("hp" in a and float(a.get("hp")) <= 0.0):
			continue
		var kind := String(a.get("kind")) if "kind" in a else ""
		if not (a.get("hostile") if "hostile" in a else HOSTILE.has(kind)):
			continue
		var at := a.global_position
		var far := at.distance_to(hero)
		if kind == "boss" and far < BOSS_RANGE and absf(at.y - hero.y) < BOSS_LEVEL:
			_boss = a
		if far > FIGHT_RANGE:
			continue
		_hostile_near = true
		_foes.append(a)
		if far < closest:
			closest = far
			_nearest = a
		near.append(at)
		var rel := at + Vector3.UP - eye
		var along := rel.dot(to_hero) / maxf(depth, 0.01)
		if along > 0.3 and along < depth - 0.4 and (rel - to_hero * (along / depth)).length() < 0.9:
			_cover_goal = 1.0
	_fight_near = near.size() >= 2 or _boss != null
	_who_is_next(hero)
	if _boss != null:
		_centroid = _boss.global_position
	elif near.size() >= 2:
		near.sort_custom(func(x: Vector3, y: Vector3) -> bool: return x.distance_squared_to(hero) < y.distance_squared_to(hero))
		var sum := Vector3.ZERO
		var count := mini(3, near.size())
		for i in count:
			sum += near[i]
		_centroid = sum / count


## Whoever just lost health at arm's length is the man he hit.
func _watch_blows(hero: Vector3, dt: float) -> void:
	_struck_t = maxf(0.0, _struck_t - dt)
	if _foes.is_empty() and _struck_t <= 0.0:
		_hp_was.clear()
	for a in _foes:
		if not is_instance_valid(a) or not "hp" in a:
			continue
		var id := a.get_instance_id()
		var now := float(a.get("hp"))
		if now < float(_hp_was.get(id, now)) - 0.5 and a.global_position.distance_to(hero) < 5.0:
			_struck = a
			_struck_t = STRUCK
		_hp_was[id] = now


## Who has to be in the picture with him: the man he has just hit, else whoever strikes next.
func _shown_foe() -> Node3D:
	if _struck_t > 0.0 and is_instance_valid(_struck) and _struck.is_inside_tree() and not _unseen_blow():
		return _struck
	return _next_foe if is_instance_valid(_next_foe) else null


## The one who strikes next is winding up outside the picture.
func _unseen_blow() -> bool:
	return is_instance_valid(_next_foe) and _next_foe.has_method("winding") and _next_foe.call("winding") and not camera.is_position_in_frustum(_next_foe.global_position + Vector3.UP * 1.2)


## The six nearest he can be reached by, and whoever else winds up, and which of them strikes first: whoever winds up furthest, else whoever has
## stepped out of the ring, else the nearest.
func _who_is_next(hero: Vector3) -> void:
	_foes.sort_custom(func(x: Node3D, y: Node3D) -> bool: return x.global_position.distance_squared_to(hero) < y.global_position.distance_squared_to(hero))
	var world := get_world_3d()
	var had := _next_foe if is_instance_valid(_next_foe) else null
	_next_foe = null
	var best := 0.0
	var open: Array[Node3D] = []
	for a in _foes:
		# (but a man winding up counts however many stand nearer: a charge and a gun come from further off)
		if open.size() >= 6 and not (a.has_method("winding") and a.call("winding")):
			continue
		if world != null and not _sees(world, a.global_position + Vector3.UP * 1.4, hero + Vector3.UP * 1.2):
			continue # behind a wall: turning to him would only show the wall
		open.append(a)
		var due := 1.0 - 0.06 * a.global_position.distance_to(hero) + (0.4 if a == had else 0.0)
		if "engage_t" in a and float(a.get("engage_t")) >= 0.0:
			due += 0.95 # (stepped out to strike: he comes before a nearer man who only stands there, last one looked at or not)
		if a.has_method("winding") and a.call("winding"):
			due += 1.0 + 2.0 * float(a.call("urgency")) # (of two who wind up, the one nearer to landing)
		if _next_foe == null or due > best:
			best = due
			_next_foe = a
	_foes = open


## Yaw toward the fight. Never argues with the stick and never swings the lens into a wall.
func _fight_yaw(hero: Vector3, steer: float) -> float:
	if not _fight_near:
		return 0.0
	var dir := _centroid - hero
	var diff := angle_difference(_yaw, atan2(-dir.x, -dir.z))
	if absf(diff) > 2.3:
		return 0.0 # they are behind: turning would be a spin
	var goal := clampf(diff, -FIGHT_YAW, FIGHT_YAW)
	if absf(steer) > 0.2 and signf(goal) == signf(steer):
		return 0.0
	var head := hero + Vector3.UP * 1.1
	var turned := _yaw + goal
	return goal if _clearance(head, Vector3(sin(turned), 0.25, cos(turned)) * FIGHT_DIST) > 0.8 else 0.0


## Twenty-one places the lens could stand, a few judged each frame. The cheapest wins: no wall in the way
## now or in a moment, the rider in the clear, no surface filling the picture, and no more of a swing
## than that takes. Moving the camera comes before cutting holes in the world.
func _pick_view(pos: Vector3, vel: Vector3, yaw: float, dt: float) -> void:
	_find_props()
	var ahead := pos + Vector3(vel.x, 0.0, vel.z) * VIEW_AHEAD
	if vel.y < -1.0: # coming down beside a wall that he is still above
		ahead.y += maxf(vel.y * VIEW_AHEAD, _ground_y(ahead) - pos.y)
	for i in VIEWS_PER_FRAME:
		_view_cost[_view_next] = _judge_view(_view_next, pos, ahead, yaw)
		_view_next = (_view_next + 1) % VIEWS
	var best := _view_pick
	for i in VIEWS:
		if _view_cost[i] < _view_cost[best] - (0.0 if best != _view_pick else 0.18):
			best = i
	_view_pick = best
	var goal := Vector2(VIEW_YAW[best % 7], VIEW_UP[best / 7]) * (1.0 - _wall_w)
	var x := _damp(_view_off.x, goal.x, _view_vel.x, 0.25, dt)
	var y := _damp(_view_off.y, goal.y, _view_vel.y, 0.3, dt)
	_view_off = Vector2(x.x, y.x)
	_view_vel = Vector2(x.y, y.y)


func _judge_view(i: int, pos: Vector3, ahead: Vector3, yaw: float) -> float:
	var world := get_world_3d()
	if world == null:
		return 0.0
	var turn := VIEW_YAW[i % 7]
	var up := VIEW_UP[i / 7]
	var cost := 0.4 * absf(turn) + 0.65 * up
	var back := Vector3(sin(yaw + turn), 0.0, cos(yaw + turn))
	var chest := pos + Vector3.UP * 1.35
	var arm := back * _reach * cos(up) + Vector3.UP * (_reach * sin(up) - 0.05)
	var eye := chest + arm
	var floor_y := _floor_y(eye)
	if floor_y + OVER_FLOOR > eye.y: # it will be lifted over this: judge it from there
		arm.y += minf(floor_y + OVER_FLOOR - eye.y, 2.0)
	var free := _clearance(chest, arm)
	eye = chest + arm * free
	if free < 0.98:
		cost += 0.5 + 1.6 * (1.0 - free)
	if _near_prop(eye):
		cost += 0.8
	# people: with a wall at the lens there is no choice to make
	var seat := chest + arm * free
	cost += maxf(_bodies(seat, chest, Vector3.ZERO, 0.0), _bodies(seat, chest, ahead - pos, VIEW_AHEAD)) * smoothstep(0.6, 0.95, free)
	for h: float in [0.25, 1.5]:
		if not _sees(world, eye, pos + Vector3.UP * h):
			cost += 0.6
	# where he will be in a moment, and whether something low (a pipe, a ledge) will cover his legs there
	if not _sees(world, eye + ahead - pos, ahead + Vector3.UP * 0.25):
		cost += 0.45
	var next := _clearance(ahead + Vector3.UP * 1.35, arm)
	if next < 0.98:
		cost += 0.3 + 0.8 * (1.0 - next)
	# a coarse look through the lens for one face close by
	var basis := Basis.looking_at(Vector3(-back.x, -0.12 - 0.7 * up, -back.z), Vector3.UP)
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var soon := eye + (ahead - pos) * 0.8 * next # judged a little further on: the swing takes time
	var faces := {}
	var most := 0
	for x: float in [-0.8, -0.27, 0.27, 0.8]:
		for y: float in [-0.5, 0.1, 0.7]:
			_probe.from = soon
			_probe.to = soon + (basis * Vector3(x * t * 1.777, y * t, -1.0)).normalized() * NEAR_FACE
			var hit := world.direct_space_state.intersect_ray(_probe)
			if hit.is_empty() or (hit.normal as Vector3).y > 0.8:
				continue
			var id := hash([hit.collider_id, hit.shape])
			faces[id] = int(faces.get(id, 0)) + 1
			most = maxi(most, faces[id])
	return cost + 2.4 * maxf(0.0, most / 12.0 - 0.17)


## How much of the picture seen from `eye` people in front of him take, now or `later` seconds on (he will have gone `by`).
## A whole back at arm's length costs more than any swing round him.
func _bodies(eye: Vector3, chest: Vector3, by: Vector3, later: float) -> float:
	var sum := 0.0
	var line := chest - eye
	var reach := maxf(line.length(), 0.1)
	line /= reach
	for a: Variant in _people:
		if not is_instance_valid(a) or a == _boss:
			continue
		var foot := (a as Node3D).global_position
		if later > 0.0 and "velocity" in a:
			foot += (a.get("velocity") as Vector3) * later
		var tall: float = a.get("height") if "height" in a else 1.8
		var rel := foot + Vector3.UP * clampf(eye.y + by.y - foot.y, 0.3, tall) - eye - by
		var gap := rel.length()
		var depth := rel.dot(line)
		if gap > NEAR_BODY + 0.4 or depth > reach - 0.7 or (depth < 0.35 * gap and gap > 0.7):
			continue # far off, at his side or beyond him, or out of the picture
		sum += clampf(1.5 / maxf(gap * gap, 0.4) - 0.14, 0.0, 2.0)
		if (rel - line * depth).length() < 0.6:
			sum += 0.6
	return sum


## Radians to tilt the view down so that a roof just over the lens takes less than a third of the picture. Not so far that
## his chest leaves the middle of it.
func _under_roof(eye: Vector3, basis: Basis, to_him: Vector3) -> float:
	var ahead := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var low := NEAR_FACE
	var over := 0
	for off: float in [0.0, 1.5, 3.0]:
		_probe.from = eye + ahead * off
		_probe.to = _probe.from + Vector3.UP * NEAR_FACE * 0.6
		var hit := get_world_3d().direct_space_state.intersect_ray(_probe)
		if not hit.is_empty() and (hit.normal as Vector3).y < -0.5:
			over += 1
			low = minf(low, hit.position.y - eye.y)
	if over < 2:
		return 0.0
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var pitch := asin(clampf(-basis.z.y, -1.0, 1.0))
	var least := asin(clampf(to_him.y, -1.0, 1.0)) - atan(0.45 * t)
	return maxf(0.0, pitch - maxf(asin(low / NEAR_FACE) - atan(0.35 * t), least))


## Is he on a wall, a transition or right beside the one he just popped off? Which way does it face?
func _wall_shot(player: Node3D, pos: Vector3, vel: Vector3, state: int, vert: bool, dt: float) -> void:
	var n: Vector3 = player.get("up_normal") if "up_normal" in player else Vector3.UP
	var want := 0.0
	if state == 4:
		want = 1.0
	elif state == 0 or state == 3:
		want = smoothstep(0.93, 0.75, n.y)
		if want < 0.99:
			# about to go up one
			var soon := pos + vel * 0.48
			_probe.from = pos + Vector3.UP * 0.5
			_probe.to = soon + Vector3.UP * 0.5
			var hit := get_world_3d().direct_space_state.intersect_ray(_probe)
			if hit.is_empty():
				_probe.from = soon + Vector3.UP * 0.5
				_probe.to = soon + Vector3.DOWN * 1.0
				hit = get_world_3d().direct_space_state.intersect_ray(_probe)
			if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.85 and (hit.normal as Vector3).dot(vel) < -0.4 * vel.length():
				n = hit.normal
				want = maxf(want, 0.85)
	elif state == 1 and not vert and _wall_w <= 0.3:
		# dropping onto one
		_probe.from = pos + Vector3.UP * 0.5
		_probe.to = _probe.from + vel * 0.35
		var hit := get_world_3d().direct_space_state.intersect_ray(_probe)
		if not hit.is_empty() and absf((hit.normal as Vector3).y) < 0.75:
			n = hit.normal
			want = 0.85
	elif (state == 1 or state == 6) and _wall_w > 0.3 and not vert:
		# popped off it, or lying at its foot: hold the shot while it is still beside him
		_probe.from = pos + Vector3.UP * 0.5
		_probe.to = _probe.from - _wall_n * 2.4
		want = 0.0 if get_world_3d().direct_space_state.intersect_ray(_probe).is_empty() else 1.0
		n = _wall_n
	if vert:
		n = player.get("vert_normal")
		want = 1.0
	elif state == 0 and vel.y < 0.0:
		# rolling down and out of it: what matters is ahead of him, not along it
		var out := Vector3(n.x, 0.0, n.z).normalized().dot(vel) / maxf(Vector2(vel.x, vel.z).length(), 1.0)
		want *= 1.0 - smoothstep(0.6, 0.85, out)
	if _boss != null or _hostile_near:
		want = 0.0
	var flat := Vector3(n.x, 0.0, n.z)
	if want > 0.0 and flat.length_squared() > 0.01:
		flat = flat.normalized()
		_wall_n = flat if _wall_w < 0.05 else _wall_n.lerp(flat, 1.0 - exp(-10.0 * dt)).normalized()
		var lat := vel.dot(Vector3.UP.cross(_wall_n))
		if absf(lat) > 1.5:
			_wall_side = signf(lat)
		_wall_lat = lerpf(_wall_lat, absf(lat), 1.0 - exp(-6.0 * dt))
		_wall_along = lerpf(_wall_along, clampf(absf(lat) / maxf(vel.length(), 4.0) * 1.3, 0.0, 1.0), 1.0 - exp(-4.0 * dt))
	_wall_w = move_toward(_wall_w, want, dt * (5.0 if want > _wall_w else 2.5))
	_riding = move_toward(_riding, 1.0 if state == 4 else 0.0, dt * 3.0)


## Metres to move right (or left, negative) so the lens keeps SIDE_ROOM from walls beside it, now and
## a moment further on. In a narrow lane that is the middle.
func _elbow_room(eye: Vector3, right: Vector3, vel: Vector3) -> float:
	var room := [SIDE_ROOM, SIDE_ROOM]
	for i in 2:
		for later: float in [0.0, 0.2, 0.4]:
			_probe.from = eye + vel * later
			_probe.to = _probe.from + right * (SIDE_ROOM if i == 0 else -SIDE_ROOM)
			var hit := get_world_3d().direct_space_state.intersect_ray(_probe)
			if not hit.is_empty():
				room[i] = minf(room[i], _probe.from.distance_to(hit.position))
	return clampf((float(room[0]) - float(room[1])) * 0.8, -1.2, 1.2)


## Out from the wall and behind him, looking along it with the ground and the skyline in the picture.
func _wall_eye(pos: Vector3, _back: Vector3) -> Transform3D:
	var along := Vector3.UP.cross(_wall_n) * _wall_side
	var slant := maxf(_wall_along, 0.65) # even going straight up it is seen from an angle, never face on
	var foot := _ground_y(pos + _wall_n * 2.5 + Vector3.UP * 0.5)
	var high := clampf(pos.y - foot, 0.0, 5.0)
	var eye := pos + _wall_n * lerpf(WALL_BACK, WALL_OFF, _wall_along) - along * lerpf(WALL_TRAIL, RIDE_TRAIL, _riding) * slant
	eye.y = pos.y + lerpf(1.2, RIDE_UP, _riding) - minf(0.4 * high, 1.6)
	var aim := pos + Vector3.UP * 1.0 + along * 1.3 * slant
	return Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)


## Would he be looked at through a tree's head, or the lens be in it? Trees are one mesh with the rest of their park, but
## each stands on a trunk box of one size (Furniture.tree), and its head is 1.55 m over that box's middle.
func _leaves(eye: Vector3, at: Vector3) -> bool:
	if _crowns_city != G.city and G.city != null:
		_crowns_city = G.city
		_crowns.clear()
		for n: Node in G.city.find_children("*", "CollisionShape3D", true, false):
			var shape := n as CollisionShape3D
			if shape.shape is BoxShape3D and (shape.shape as BoxShape3D).size.is_equal_approx(Vector3(0.22, 2.4, 0.22)):
				_crowns.append(shape.global_position + Vector3.UP * 1.55)
	for c in _crowns:
		if c.distance_squared_to(eye) < 36.0 and Geometry3D.get_closest_point_to_segment(c, eye, at).distance_squared_to(c) < CROWN * CROWN:
			return true
	return false


## The statue, plus anything that joins the "occluders" group. Gathered once per city.
func _find_props() -> void:
	if _props_city == G.city and not _props.is_empty():
		return
	_props_city = G.city
	_props.clear()
	var roots: Array = get_tree().get_nodes_in_group("occluders")
	if G.city != null:
		roots.append_array(G.city.find_children("statue", "Node3D", true, false))
	for node: Node in roots:
		var meshes := node.find_children("*", "MeshInstance3D", true, false)
		if node is MeshInstance3D:
			meshes.append(node)
		var whole := AABB()
		for m: MeshInstance3D in meshes:
			var box := m.global_transform * m.get_aabb()
			whole = box if whole.size == Vector3.ZERO else whole.merge(box)
		if whole.size != Vector3.ZERO:
			_props.append(whole)


func _near_prop(at: Vector3) -> bool:
	for box in _props:
		if box.grow(PROP_CLEAR).has_point(at):
			return true
	return false


func _sees(world: World3D, from: Vector3, to: Vector3) -> bool:
	for box in _props:
		if box.intersects_segment(from, to) != null:
			return false
	# Looked along from HIS side. The ramps and the cladding round them are shells: a ray that starts behind such a face
	# goes straight out through it, and the lens thought it saw him from inside the halfpipe's back.
	_probe.from = to
	_probe.to = from
	return world.direct_space_state.intersect_ray(_probe).is_empty()

## A small knee-bend on touchdown, sized by the impact.
func _on_landed(impact: float) -> void:
	_dip_vel -= clampf(impact * 0.3, 0.3, 3.6)


## Title orbit around the skater.
func reveal(reveal_node: Node3D, dist: float, height: float, speed: float) -> void:
	orbit(reveal_node, dist, height, speed)


## Back to the chase camera, snapped behind the skater.
func follow() -> void:
	chase()


## Title / reveal orbit around a Node3D or a Vector3.
func orbit(orbit_target: Variant, dist: float, height: float, speed: float) -> void:
	_reveal_target = orbit_target
	_reveal_dist = dist
	_reveal_height = height
	_reveal_speed = speed
	mode = Mode.ORBIT


func cinematic(pos: Vector3, look: Vector3, seconds: float) -> void:
	_cine_pos = pos
	_cine_look = look
	_cine_left = seconds
	mode = Mode.CINEMATIC


## Return to the chase view.
func chase() -> void:
	mode = Mode.CHASE
	_orbit_yaw = 0.0
	_orbit_pitch = 0.0
	_orbit_idle = 9.0
	_mouse = Vector2.ZERO
	_ready_snap = true


## A big hit at `at`: the picture closes in on it for `seconds` of real time.
func punch_in(at: Vector3, seconds: float) -> void:
	_punch_at = at
	_punch_long = seconds
	_punch_t = 0.0


func snap() -> void:
	_end_moment()
	_ready_snap = true


func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_mouse += motion.relative


func _process(delta: float) -> void:
	Hole.near(mode == Mode.CHASE and camera.current)
	# A blow freezes time in the middle of a picture whose `delta` was still counted at full speed: divided by the new
	# scale it threw the lens three steps on in one, over the wall beside him and into the hollow behind it.
	var dt := minf(delta / maxf(maxf(Engine.time_scale, _scale_was), 0.35), 0.05)
	var real := minf(delta / maxf(maxf(Engine.time_scale, _scale_was), 0.01), 0.05)
	_scale_was = Engine.time_scale
	_time += dt
	if mode != Mode.CHASE:
		_aimed_on = false
	if mode == Mode.CINEMATIC:
		_cine_left -= dt
		_place(_cine_pos, _cine_look, Vector3.UP)
		camera.fov = lerpf(camera.fov, 62.0, 1.0 - exp(-4.0 * dt))
		if _cine_left <= 0.0:
			chase()
		return
	if mode == Mode.ORBIT:
		var centre := Vector3.ZERO
		if _reveal_target is Vector3:
			centre = _reveal_target
		elif is_instance_valid(_reveal_target) and _reveal_target is Node3D:
			centre = (_reveal_target as Node3D).global_position
		_reveal_angle += _reveal_speed * dt
		var at := centre + Vector3(sin(_reveal_angle) * _reveal_dist, _reveal_height, cos(_reveal_angle) * _reveal_dist)
		_place(at, centre + Vector3.UP, Vector3.UP)
		camera.fov = lerpf(camera.fov, 60.0, 1.0 - exp(-3.0 * dt))
		return
	var player: Node3D = target if target else G.player
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	_real = real
	_know_the_city(player.global_position)
	_chase(player, dt)


## A new city is looked over once: the hole goes into its materials, and its triangles are filed a few a picture.
func _know_the_city(at: Vector3) -> void:
	if G.city == null or not G.city.is_inside_tree():
		_sight = null
		return
	if _sight == null or _sight.city != G.city:
		Hole.dress(G.city)
		_sight = Sight.new()
		_sight.setup(G.city)
	_sight.build(at, 3.0)


## The same, all of it, while the bar is up: a single big mesh takes 40 ms, and in play those were the first seconds of
## the first fight.
func learn_city() -> void:
	_know_the_city(Vector3.ZERO)
	while _sight != null and not _sight.done():
		await get_tree().process_frame
		if _sight != null and is_inside_tree():
			_sight.build(Vector3.ZERO, 30.0)


## Is he behind something drawn, seen from `eye`, as broad as he is: a wall, a shutter, an awning? A post or a wire
## crosses one of the lines and no more, and the hole round him is enough for it.
func _walled(eye: Vector3, pos: Vector3) -> bool:
	if _sight == null:
		return false
	var chest := pos + Vector3.UP * 1.05
	if not _sight.covers(eye, chest) or not _sight.covers(eye, pos + Vector3.UP * 1.6):
		return false
	var side := (chest - eye).cross(Vector3.UP).normalized() * 0.3
	return _sight.covers(eye, chest + side) or _sight.covers(eye, chest - side)


## Would most of the upper half of the picture from `eye` be one surface at arm's length (the roof of a stall, the
## underside of an awning)?
func _sheeted(eye: Vector3, pos: Vector3) -> bool:
	if _sight == null:
		return false
	var view := Basis.looking_at(pos + Vector3.UP * 1.3 - eye, Vector3.UP)
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var near := 0
	for x: float in [-0.7, 0.0, 0.7]:
		for y: float in [0.1, 0.65]:
			if _sight.first(eye, eye + (view * Vector3(x * t * 1.777, y * t, -1.0)).normalized() * PANEL) < INF:
				near += 1
	return near >= 4


## `at`, moved by `by` round him: radians, metres up, share of the way in.
func _rounded(at: Vector3, pos: Vector3, by: Vector3) -> Vector3:
	var chest := pos + Vector3.UP
	return chest + (at - chest).rotated(Vector3.UP, by.x) * (1.0 - by.z) + Vector3.UP * by.y


func _way_ok(at: Vector3, pos: Vector3, open: Vector3) -> bool:
	return at.distance_to(pos + Vector3.UP) >= 2.0 and _has_room(at) and not _lost(at, pos) and not _leaves(at, pos + Vector3.UP) and _clearance(open, at - open) >= 0.999 and not _walled(at, pos) and not _sheeted(at, pos)


## A wall, a shutter or an awning with no collider comes between, or the spot is under a roof at arm's length: the lens
## goes under it, in front of it or round him, at a pace the eye follows, and back when the spot has been clear a while.
func _go_round(at: Vector3, pos: Vector3, open: Vector3, may: bool, cut: bool, dt: float) -> Vector3:
	if cut or _sight == null:
		_round = Vector3.ZERO
		_round_goal = Vector3.ZERO
		return at
	var on: Vector3 = target.get("velocity") * DUCK_AHEAD * 2.0 if target != null and "velocity" in target else Vector3.ZERO
	on.y = 0.0
	_sheet_left -= 1
	if _sheet_left <= 0:
		_sheet_left = 4 # (six rays: a roof does not come and go faster than that)
		_sheet = _sheeted(at, pos)
	_wall_odd = not _wall_odd
	if _wall_odd:
		_wall_seen = _walled(at, pos) or _walled(at, pos + on)
	if not may:
		_round_goal = Vector3.ZERO
	elif _sheet or _wall_seen:
		_round_clear = 0.0
		if _round_goal == Vector3.ZERO or not _way_ok(_rounded(at, pos, _round_goal), pos, open):
			for way: Vector3 in [Vector3(0, -0.6, 0), Vector3(0, 0, 0.25), Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0, 0.8, 0.15), Vector3(0.9, 0, 0.15), Vector3(-0.9, 0, 0.15), Vector3(0, -0.5, 0.35), Vector3(1.4, 0, 0.25), Vector3(-1.4, 0, 0.25)]:
				if _way_ok(_rounded(at, pos, way), pos, open):
					_round_goal = way
					break
	else:
		_round_clear += dt
		if _round_clear > 0.6:
			_round_goal = Vector3.ZERO
	if _round == Vector3.ZERO and _round_goal == Vector3.ZERO:
		return at
	var pace := dt * (1.0 if _round_goal != Vector3.ZERO or not may else 0.45) # (and at once back when it may not at all)
	var next := Vector3(move_toward(_round.x, _round_goal.x, 2.2 * pace), move_toward(_round.y, _round_goal.y, 2.5 * pace), move_toward(_round.z, _round_goal.z, 1.0 * pace))
	var spot := _rounded(at, pos, next)
	# never into or past anything solid: where the next step would be, it stays as far round as it is, or comes back
	if not _has_room(spot) or _clearance(open, spot - open) < 0.999:
		next = _round.move_toward(Vector3.ZERO, 3.0 * dt)
		spot = _rounded(at, pos, next)
		if not _has_room(spot):
			next = Vector3.ZERO
			spot = at
	_round = next
	return spot


## Any of his head, his middle or his shoes behind something drawn?
func _veiled(eye: Vector3, player: Node3D) -> bool:
	if _sight == null:
		return false
	var body := _body_points(player)
	if body.is_empty():
		var at := player.global_position
		body = [at + Vector3.UP * 1.6, at + Vector3.UP * 1.0, at + Vector3.UP * 0.35]
	var feet := 0
	for i in body.size():
		if _sight.covers(eye, body[i]):
			if i < 2:
				return true
			feet += 1
	return feet >= 2


func _chase(player: Node3D, dt: float) -> void:
	# A snap must use the true transform: the interpolated one can lag a teleport by a tick.
	var xf := player.global_transform if _ready_snap else player.get_global_transform_interpolated()
	var pos := xf.origin
	var vel: Vector3 = player.get("velocity") if "velocity" in player else Vector3.ZERO
	var fwd: Vector3 = player.get("heading") if "heading" in player else -xf.basis.z
	var state: int = player.get("state") if "state" in player else 0
	var air := state == 1 or state == 4
	var vert: bool = player.get("vert") if "vert" in player else false
	var flat := Vector3(vel.x, 0.0, vel.z)

	if _ready_snap or _pivot.distance_to(pos) > 6.0:
		_ready_snap = false
		_pivot = pos
		_pivot_vel = Vector3.ZERO
		var f := flat if flat.length() > 1.0 else fwd
		if Vector2(f.x, f.z).length() > 0.01:
			_yaw = atan2(-f.x, -f.z)
		_yaw_goal = _yaw
		_yaw_vel = 0.0
		_vert_w = 0.0
		_side = 0.0
		_dip = 0.0
		_dip_vel = 0.0
		_air_back = 0.0
		_tight = 0.0
		_lift = 0.0
		_lift_low = 0.0
		_surge = 0.0
		_last_spd = flat.length()
		_text_tilt = 0.0
		_aside = 0.0
		_aside_goal = 0.0
		_post_look = 0.0
		_loose.clear()
		_action_t = 0.0
		_wide = 0.0
		_fight = 0.0
		_cover = 0.0
		_bias = 0.0
		_view_cost.resize(VIEWS)
		_view_cost.fill(0.0)
		_view_pick = 0
		_view_off = Vector2.ZERO
		_view_vel = Vector2.ZERO
		_wall_w = 0.0
		_wall_lat = 0.0
		_shove = 0.0
		_hang = 0.0
		_snug = 0.0
		_swoop_from_here = true
		_chin = 0.0
		_boss_w = 0.0
		_grind_t = 9.0
		_ring_on = false
		_crowded = 0.0
		_pack = 0.0
		_beside = 0.0
		_ring_ease = 0.0
		_ring_left = 0.0
		_long_way = 0.0
		_cut_t = 0.0
		_boss_dist = BOSS_DIST
		_fov = camera.fov
		# look again at once: a snap may have left the fight behind, or landed in one
		_scan_t = 0.0
		_high = 0.0
		_aimed_on = false
		_after_fight = 0.0

	# Lead by the spring's own lag so speed never pushes the rider away from the lens.
	var pace: float = player.get("air_pace") if "air_pace" in player else 1.0
	var lead := pos + flat * POS_TIME * pace
	var px := _damp(_pivot.x, lead.x, _pivot_vel.x, POS_TIME, dt)
	# Falling, the lens comes down with him and sinks a hand's width past: trailing half a metre behind
	# and settling after he has landed is what made every ollie float.
	if air and vel.y < 0.0:
		lead.y += vel.y * HEIGHT_TIME_DOWN * pace * 0.85
	var py := _damp(_pivot.y, lead.y, _pivot_vel.y, HEIGHT_TIME_DOWN if vel.y < -1.0 else HEIGHT_TIME, dt)
	var pz := _damp(_pivot.z, lead.z, _pivot_vel.z, POS_TIME, dt)
	_pivot = Vector3(px.x, py.x, pz.x)
	_pivot_vel = Vector3(px.y, py.y, pz.y)

	# Yaw follows travel. A sudden reversal (fakie, wall bounce, 180) is held, then eased round.
	if flat.length() > 2.0 and not vert:
		var want := atan2(-flat.x, -flat.z)
		var diff := absf(angle_difference(_yaw, want))
		if diff > 2.1:
			_reverse_t = 0.0 if air else _reverse_t + dt
			if _reverse_t > 0.9:
				_yaw_goal = want
		else:
			_reverse_t = 0.0
			_yaw_goal = want
	var goal := _yaw + angle_difference(_yaw, _yaw_goal)
	var y := _damp(_yaw, goal, _yaw_vel, YAW_TIME_AIR if air else YAW_TIME, dt)
	var turn_step := clampf(y.x - _yaw, -3.2 * dt, 3.2 * dt)
	_yaw = wrapf(_yaw + turn_step, -PI, PI)
	_yaw_vel = y.y

	_orbit_input(dt)

	var spd := vel.length()
	var head := pos + Vector3.UP * 1.1

	# On a rail swing a little to whichever side has room.
	var grind := state == 2
	if grind and not _was_grind:
		var right_now := Vector3(cos(_yaw), 0.0, -sin(_yaw))
		var back_now := Vector3(sin(_yaw), 0.0, cos(_yaw))
		# The chest (and face) is turned right for a regular stance, left when switch.
		var face := -1.0 if player.get("switch_stance") else 1.0
		var a := _clearance(head, (back_now * DIST + right_now * 2.0 * face))
		var b := _clearance(head, (back_now * DIST - right_now * 2.0 * face))
		_side_sign = face if a > 0.85 or a >= b else -face
		_find_props()
		var spot := pos + back_now * GRIND_CLOSE + Vector3.UP * GRIND_LOW
		if _near_prop(spot + right_now * 1.5 * _side_sign) and not _near_prop(spot - right_now * 1.5 * _side_sign):
			_side_sign = -_side_sign
	_was_grind = grind
	_grind_t = _grind_t + dt if grind else 9.0
	if grind and _grind_t > 8.99:
		_grind_t = 0.0
	var drama := smoothstep(0.0, 0.25, _grind_t) * (1.0 - smoothstep(1.0, 1.5, _grind_t))
	# no close-up with company: the fight and the boss need the wide view
	if _hostile_near or _boss != null:
		drama = 0.0
	_snug = lerpf(_snug, 1.0 if grind and not _hostile_near and _boss == null else 0.0, 1.0 - exp(-3.5 * dt))
	_side = lerpf(_side, GRIND_SIDE * _side_sign if grind else 0.0, 1.0 - exp(-3.5 * dt))

	_watch_blows(pos, dt)
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.1
		_scan_fight(pos)
	_fight = lerpf(_fight, 1.0 if _fight_near else 0.0, 1.0 - exp(-2.5 * dt))
	_cover = lerpf(_cover, _cover_goal, 1.0 - exp(-4.0 * dt))
	_wide = lerpf(_wide, 1.0 if player.get("wide_shot") else 0.0, 1.0 - exp(-3.5 * dt))
	# Big-air side angle: eases out and back, no cut, and drops at once if the rider lands.
	var action := 0.0
	if _action_t > 0.0:
		_action_t = _action_t - dt if air else 0.0
		action = sin(PI * clampf(1.0 - _action_t / ACTION_TIME, 0.0, 1.0))
	# Hero moment: any steering hands the camera straight back.
	var moment := 0.0
	if _moment > 0.0:
		var steering: float = player.call("steering") if player.has_method("steering") else 0.0
		if (steering > 0.3 and _moment < MOMENT_TIME - 0.05) or _mouse.length_squared() > 4.0 or state == 6:
			_end_moment()
		elif _moment - dt <= 0.0:
			_end_moment()
		else:
			_moment -= dt
			moment = sin(PI * clampf(1.0 - _moment / MOMENT_TIME, 0.0, 1.0))

	var steer: float = player.get("lean") if "lean" in player else 0.0
	_bias = lerpf(_bias, _fight_yaw(pos, steer if absf(steer) > 0.2 and not grind else 0.0), 1.0 - exp(-2.0 * dt))
	_boss_w = lerpf(_boss_w, 1.0 if _boss != null else 0.0, 1.0 - exp(-2.5 * dt))
	var swing := _side + action * ACTION_YAW * _action_sign + _wide * 0.85 + _bias + moment * MOMENT_YAW * _moment_sign

	if not _ring_on:
		_pick_view(pos, vel, _yaw + _orbit_yaw + swing, dt)
	var yaw := _yaw + _orbit_yaw + swing + _view_off.x
	var back := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var lean: float = player.get("lean") if "lean" in player else 0.0
	# Look into the turn, and a little toward whatever he is about to hit.
	var turning: float = player.get("turn_input") if "turn_input" in player else lean
	var glance := 0.0
	if "look_target" in player and state != 1:
		var mark: Vector3 = player.get("look_target")
		glance = clampf((mark - pos).dot(right) * 0.09, -0.35, 0.35)
	_lead = lerpf(_lead, turning * 0.5 + glance, 1.0 - exp(-3.0 * dt))

	var fov := lerpf(FOV, FOV_ROLL, spd / 5.0) if spd < 5.0 else lerpf(FOV_ROLL, FOV_CRUISE, smoothstep(5.0, 9.0, spd)) if spd < 9.0 else lerpf(FOV_CRUISE, FOV_FAST, clampf((spd - 9.0) / 7.0, 0.0, 1.0))
	var level: int = player.get("flow") if "flow" in player else 0
	fov += FOV_PER_FLOW * level
	if player.get("boosting"):
		fov += 4.0
	if state == 1 and str(player.get("grab_kind")) != "":
		fov = minf(fov, 72.0) # a longer lens for the pose, not one in his face
	_fov = clampf(lerpf(_fov, fov + Juice.fov_kick, 1.0 - exp(-7.0 * dt)), 40.0, 110.0)
	camera.fov = _fov

	# Dolly in as the lens widens: speed reads in the background, the rider keeps their size.
	var zoom := clampf(float(G.settings.get("camera_distance", 1.0)), 0.6, 1.6)
	var reach := minf(DIST, HERO_HEIGHT / (2.0 * lerpf(MIN_HERO, MIN_HERO_FAST, smoothstep(9.0, 15.0, spd)) * tan(deg_to_rad(camera.fov) * 0.5)))

	# Air opens the shot, acceleration stretches it, brakes squash it.
	var height_now: float = maxf(0.0, pos.y - _ground_y(pos)) if air and not vert else 0.0
	_air_back = lerpf(_air_back, clampf((height_now - 0.5) * AIR_BACK, 0.0, AIR_BACK_MAX), 1.0 - exp(-(4.0 if air else 11.0) * dt))
	var pull := clampf((flat.length() - _last_spd) / maxf(dt, 0.001), -14.0, 12.0)
	_last_spd = flat.length()
	_surge = lerpf(_surge, pull * SURGE if state == 0 else 0.0, 1.0 - exp(-7.0 * dt))
	reach += _air_back + _surge
	reach = lerpf(reach, FIGHT_DIST, _fight)
	reach = lerpf(reach, minf(reach, GRIND_REACH), _snug)
	reach = lerpf(reach, minf(reach, GRIND_CLOSE), drama)
	reach = lerpf(reach, 3.0, moment)
	var trick := state == 1 and (str(player.get("grab_kind")) != "" or str(player.get("flip_kind")) != "")
	_tight = lerpf(_tight, 1.0 if trick else 0.0, 1.0 - exp(-(7.0 if trick else 2.5) * dt))
	_trick_share = lerpf(_trick_share, MIN_GRAB_HERO if str(player.get("grab_kind")) != "" else MIN_FLIP_HERO, 1.0 - exp(-6.0 * dt))
	var share := lerpf(MIN_AIR_HERO, _trick_share, _tight)
	reach = minf(reach + WIDE_BACK * _wide, maxf(HERO_HEIGHT / (2.0 * share * tan(deg_to_rad(camera.fov) * 0.5)), FIGHT_DIST * _fight)) * zoom

	# rolling down, the slope lifts the lens as far as it is back: half the reach is the same distance
	reach *= 1.0 - 0.35 * _chin
	_reach = reach

	_dip_vel += (-230.0 * _dip - 21.0 * _dip_vel) * dt
	_dip += _dip_vel * dt

	_company = lerpf(_company, 1.0 if _hostile_near else 0.0, 1.0 - exp(-2.5 * dt))
	var calm := maxf(maxf(_snug, _boss_w), _company) # on a rail, before Voss and among enemies the lens stays up
	var base := lerpf(lerpf(HEIGHT, SPEED_HEIGHT, smoothstep(lerpf(5.0, 10.0, calm), lerpf(15.0, 16.0, calm), spd)), GRIND_LOW, drama)
	var height := base + _orbit_pitch * 3.0 + FIGHT_UP * _fight + COVER_UP * _cover * (1.0 - _boss_w) + 0.4 * _wide + 0.25 * _air_back - 0.25 * action - 0.25 * moment
	var want_pos := _pivot + back * reach * cos(_view_off.y) + Vector3.UP * (height + _dip + reach * sin(_view_off.y))
	var look := _pivot + Vector3.UP * (LOOK_HEIGHT + _dip * 0.6 - (HEIGHT - base) - moment * 0.6) - back * 1.2 + right * _lead

	_wall_shot(player, pos, vel, state, vert, dt)
	if _wall_w > 0.01:
		var w := smoothstep(0.0, 1.0, _wall_w)
		var shot := _wall_eye(pos, back)
		if absf(_orbit_yaw) + absf(_orbit_pitch) > 0.001: # the stick works up here as well: round him, from where the shot stands
			var round_him := Basis(Vector3.UP, _orbit_yaw)
			shot = Transform3D(round_him * shot.basis, pos + round_him * (shot.origin - pos) + Vector3.UP * _orbit_pitch * 2.0)
		want_pos = want_pos.lerp(shot.origin, w)
		look = look.lerp(shot.origin - shot.basis.z * 4.0, w)
		camera.fov = lerpf(camera.fov, minf(camera.fov, lerpf(WALL_FOV - 6.0, WALL_FOV, _wall_along)), w * smoothstep(2.7, 3.5, _arm.dot(_wall_n))) # zooms once it is out there

	# A wall right beside the lens fills half the picture: drift off it.
	_shove = lerpf(_shove, _elbow_room(want_pos, right, vel) * (1.0 - _wall_w), 1.0 - exp(-12.0 * dt))
	want_pos += right * _shove

	# Something low behind him: look over it, before pulling in front of it is considered.
	if not vert:
		_lift_low = _rise(want_pos, _lift_low, dt)
		want_pos.y += _lift_low

	# Wall avoidance: sweep a ball from the rider's chest to the camera, never past what it hits.
	head.y = pos.y + 1.35 # over his shoulder: from the chest every kerb-high box would block it
	head = head.lerp(pos + _wall_n * 0.8 + Vector3.UP * 0.6, smoothstep(0.0, 0.5, _wall_w)) # on a wall his shoulder is out, not up
	var full := want_pos - head
	var length := full.length()
	var allowed := maxf(0.3, length * _clearance(head, full))
	_dist = allowed if allowed < _dist else lerpf(_dist, allowed, 1.0 - exp(-lerpf(4.0, 16.0, _wall_w) * dt))
	var used := minf(_dist, length)
	want_pos = head + full / maxf(length, 0.001) * used
	# Squeezed against a wall: ride up over the rider instead of into their back.
	var squeeze := clampf((1.6 - used) / 1.0, 0.0, 1.0)
	if squeeze > 0.0:
		var up_room := _clearance(want_pos, Vector3.UP * 1.3)
		want_pos.y += 1.3 * up_room * squeeze
		look.y -= 0.5 * squeeze

	# Life at speed: a slow sway with the push, and a buzz from road asphalt.
	var grounded := state == 0 or state == 3
	var k := clampf((spd - 3.0) / 6.0, 0.0, 1.0) if grounded else 0.0
	var held := HANDHELD * clampf(spd / 14.0, 0.0, 1.0)
	var sway := right * _noise.get_noise_2d(_time * 1.6, 61.0) * held + Vector3.UP * _noise.get_noise_2d(_time * 2.1, 83.0) * held
	sway.y += sin(_time * 9.2) * 0.006 * k
	# from a cruise up the lens weaves after him, a hand's width either way
	sway += right * sin(_time * 2.3) * WEAVE * smoothstep(5.5, 9.0, spd) * float(grounded) * minf(float(G.settings.get("shake", 1.0)), 1.0)
	var surface: String = player.get("surface_kind") if "surface_kind" in player else ""
	if grounded:
		# nothing at walking pace, a tremble at a cruise, a rattle flat out
		var rattle := float(ROUGH.get(surface, 0.4)) * pow(clampf(spd / 14.0, 0.0, 1.15), 1.8) * float(G.settings.get("shake", 1.0))
		sway += (Vector3.UP * _noise.get_noise_2d(_time * 60.0, 5.0) + right * 0.5 * _noise.get_noise_2d(_time * 47.0, 23.0)) * 0.055 * rattle
	want_pos += sway
	look += sway * 0.5

	var basis := Basis.looking_at(look - want_pos, Vector3.UP)

	var brawl_view := _hostile_near and _boss == null and not vert and _wall_w < 0.3 # (the fight does this at the end, from where the lens really is)
	# Landing or rolling right beside a wall: look a little past him, away from it, or it is half the picture.
	_beside_n = (_beside_n + 1) % 3 if not brawl_view else _beside_n
	if _beside_n == 0 and not brawl_view:
		_beside_goal = 0.0
		var upright: bool = state != 4 and player.global_basis.y.y > 0.95 # (riding the wall itself has its own shot)
		if not _ring_on and upright and _vert_w < 0.01 and _boss == null and get_world_3d() != null:
			var view := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
			var wall := _wall_share(get_world_3d(), want_pos, view, 0.0, NEAR_FACE)
			# (to the side the wall faces: where most of it is in the picture changes at its end)
			_beside_goal = signf(view.signed_angle_to(_wall_faces, Vector3.UP)) * WALL_TURN * smoothstep(0.2, 0.34, wall.x)
	_beside = lerpf(_beside, 0.0 if brawl_view else _beside_goal, 1.0 - exp(-9.0 * dt))
	if absf(_beside) > 0.005:
		basis = Basis(Vector3.UP, _beside) * basis

	_ring_left = 0.7 if _struck_t > 0.0 or _foes.size() > 1 or _foes.size() == 1 and (_ring_on or _wants_a_look(pos)) else _ring_left - dt
	if _ring_left > 0.0 and _boss == null and not vert and _wall_w < 0.3 and _moment <= 0.0:
		var framed := _fight_frame(pos, vel, basis, dt)
		want_pos = framed.origin
		basis = framed.basis
	elif _ring_on: # the chase goes on from where the fight left the lens
		_ring_on = false
		_ring_ease = 1.0
		_long_way = 0.0
		_orbit_yaw = 0.0
		_yaw = wrapf(_ring_yaw - swing - _view_off.x, -PI, PI)
		_yaw_goal = _yaw
		_yaw_vel = 0.0
	if _boss_w > 0.01 and is_instance_valid(_boss):
		var framed := _boss_frame(pos, dt)
		want_pos = want_pos.lerp(framed.origin, _boss_w)
		basis = basis.slerp(framed.basis, _boss_w)

	# Never down on the deck of whatever is under the lens.
	# (fight and boss shots clear the floor themselves: moving the lens after they aimed would spoil the aim)
	_lift = _rise(want_pos, _lift, dt) if not vert and _boss_w < 0.01 and not _hostile_near else 0.0
	if _lift > 0.01:
		want_pos.y += _lift * _clearance(want_pos, Vector3.UP * _lift)

	# Nothing above may end behind something solid: come back in front of it.
	var over := _head_room(pos)
	var open := (pos + Vector3.UP * over).lerp(pos + _wall_n * 0.8 + Vector3.UP * 0.6, smoothstep(0.0, 0.5, _wall_w))
	if _lost(want_pos, pos):
		want_pos = _reachable(open, want_pos)

	# In a fight the spot itself is chosen clear of the walls he is riding up to, so there is nothing to come in from.
	var brawl := _hostile_near and _boss == null and not vert and _wall_w < 0.3
	var hub := pos + Vector3.UP * over
	if brawl:
		var ahead := Vector3(vel.x, 0.0, vel.z) * 0.25
		ahead *= _clearance(hub, ahead)
		want_pos = hub + _clear_way(hub + ahead, want_pos - hub, maxf(LENS_NEAR, (want_pos - hub).length()), false, _further(hub, vel))
	want_pos = _step_aside(want_pos, pos, right, player, vert, dt)

	# Vert air: hang out over the pipe, face the deck and the skyline behind it, and hold rider and lip
	# in one picture. Never steeper than VERT_PITCH: straight down there is no horizon to land by.
	if vert:
		_vert_normal = player.get("vert_normal")
		var lip: Variant = player.get("_vert_point")
		_vert_point = lip if lip is Vector3 else pos
	# a top-down vert view would lose the boss
	_vert_w = move_toward(_vert_w, 1.0 if vert and _boss == null else 0.0, dt * (2.6 if vert else 2.0))
	if _vert_w > 0.0:
		# slanting along the wall he is still going somewhere: the wall shot shows where
		var w := smoothstep(0.0, 1.0, _vert_w) * (1.0 - smoothstep(4.5, 7.0, _wall_lat) * _wall_w)
		var above := clampf(pos.y - _vert_point.y, 0.0, 12.0)
		var side := Vector3.UP.cross(_vert_normal)
		var lip := _vert_point + side * (pos - _vert_point).dot(side)
		var chest := pos + Vector3.UP * 0.4 + _vert_normal * 0.6
		# His body points out at the lens up there, so it stands off by a body length more than on the flat.
		# Hanging with a hand on the board it moves in half a metre and lets a high lip go, but never the ramp.
		_hang = lerpf(_hang, _tight if above > 1.2 and vel.y > -3.5 else 0.0, 1.0 - exp(-7.0 * dt))
		var out := _vert_normal.rotated(Vector3.UP, _orbit_yaw) # and wherever the stick has turned it
		var eye := _reachable(chest, pos + out * (VERT_OFF - 0.55 * _hang) + Vector3.UP * (1.3 - 0.2 * minf(above, 4.0) + _orbit_pitch * 2.0))
		lip = lip.lerp(pos + Vector3.DOWN * minf(above + 0.3, 1.5), _hang)
		var points: Array[Vector3] = [pos + _vert_normal * 0.9 + Vector3.UP * 0.9, pos + _vert_normal * 1.4 + Vector3.DOWN * 0.35]
		var fit := _fit(eye, -out, lip, points, minf(camera.fov, WALL_FOV), 0.05)
		want_pos = want_pos.lerp(eye, w)
		basis = basis.slerp(_aim(eye, -out, maxf(float(fit.pitch), -VERT_PITCH)).basis, w)
		camera.fov = lerpf(camera.fov, fit.fov, w)

	# Dropping in: chin up, so the picture is the run ahead and the skyline, not the planks under him.
	_chin = lerpf(_chin, smoothstep(0.25, 0.5, -vel.y / maxf(spd, 3.0)) if state == 0 and not _hostile_near else 0.0, 1.0 - exp(-5.0 * dt))
	if _chin > 0.01 and _boss_w < 0.01:
		var short := -deg_to_rad(camera.fov) * 0.4 - asin(clampf(-basis.z.y, -1.0, 1.0))
		basis *= Basis(Vector3.RIGHT, maxf(short, 0.0) * _chin * (1.0 - maxf(_wall_w, _vert_w)))

	# Whatever chose this spot, the lens travels there: round him, quickly, but never as a cut.
	_ring_ease = move_toward(_ring_ease, 0.0, dt * 1.4) if not _ring_tight else 0.0
	var bound := want_pos
	var cut := _swoop_from_here
	if _swoop_from_here:
		_swoop_from_here = false
	else:
		var here := want_pos - hub
		var far := here.distance_to(_arm)
		var step := (4.0 + 12.0 * far) * dt
		if far > step and far > 0.02:
			var k2 := minf(step, minf(lerpf(SWOOP, 6.0, _ring_ease), 13.0 if brawl else SWOOP) * dt) / far
			var dir := _round_him(_arm.normalized(), here.normalized(), k2) if brawl else _arm.normalized().slerp(here.normalized(), k2) if _arm.normalized().dot(here.normalized()) > -0.99 else here.normalized()
			var on_way := hub + dir * lerpf(_arm.length(), here.length(), k2)
			# in the open and seeing him, it may take its time; otherwise straight in front of what is there
			want_pos = on_way if brawl or _stands(on_way, hub) else _reachable(open, on_way)
		var off := _look_q.angle_to(basis.get_rotation_quaternion())
		var spin := minf((1.0 + 10.0 * off) * dt, (HAND_TURN if _orbit_idle < RECENTRE_AFTER else (STRUCK_SPIN if _struck_t > 0.0 else RING_SPIN) if _ring_on and not _ring_tight else lerpf(SPIN, RING_SPIN, _ring_ease)) * dt)
		if off > spin:
			basis = Basis(_look_q.slerp(basis.get_rotation_quaternion(), spin / off))
	if brawl:
		var long := maxf(LENS_NEAR, clampf((want_pos - hub).length(), _arm.length() - LENS_IN * dt, _arm.length() + 2.0 * LENS_IN * dt))
		var clear := hub + _clear_way(hub, want_pos - hub, long, true)
		want_pos = clear
		# not in one hop, as long as he can be seen from the spots in between
		if not cut:
			var stood := hub + _arm
			var smooth := false
			for most: float in [13.0, 20.0, 32.0]:
				var to := clear - hub
				var part := minf(1.0, most * dt / maxf(stood.distance_to(clear), 0.01))
				var next := hub + _round_him(_arm.normalized(), to.normalized(), part) * lerpf(_arm.length(), to.length(), part)
				if _stands(next, hub) or _has_room(next) and not _lost(next, pos):
					want_pos = next
					smooth = true
					break
			_stuck = 0.0 if smooth else _stuck + dt
			if not smooth and _stuck < 0.25: # a corner came in between: then to the nearest spot that sees him, not to the best one
				var near := hub + _clear_way(hub, _arm, maxf(LENS_NEAR, _arm.length() - LENS_IN * dt), true)
				if near.distance_to(stood) < clear.distance_to(stood):
					want_pos = near
			# (and if that corner keeps it there, away from everybody, one step to the good spot is better)
	# Swinging past the end of a wall or the corner of a container it would look into its back for a quarter of a second:
	# instead it comes in along its own sight line while it swings, a little before it has to, and eases out again.
	var off := Vector3.ZERO
	var on := Vector3(vel.x, 0.0, vel.z) * DUCK_AHEAD
	on *= _clearance(hub, on)
	if not cut and _boss == null and not vert and state != 6 and (_lost(want_pos, pos) or _lost(want_pos, pos + on) or _leaves(want_pos, pos + Vector3.UP)):
		# over it if that will do, and else no closer than it takes
		for way: Array in [[-1.0, 1.0], [-1.0, 0.75], [0.5, 1.0], [1.0, 1.0], [0.0, 0.85], [0.6, 0.85], [1.4, 0.85], [0.0, 0.7], [0.8, 0.7]]:
			var at: Vector3 = open.lerp(want_pos, way[1]) + Vector3.UP * float(way[0])
			if at.distance_to(pos + Vector3.UP) >= minf(LENS_NEAR, want_pos.distance_to(pos + Vector3.UP)) and _has_room(at) and not _lost(at, pos) and not _lost(at, pos + on) and not _leaves(at, pos + Vector3.UP) and _clearance(open, at - open) >= 0.999:
				off = at - want_pos
				break
	_duck = _duck.move_toward(off, dt * (DUCK_IN if off != Vector3.ZERO else DUCK_OUT))
	if cut:
		_duck = Vector3.ZERO
	# (what is free of it can change from all to nothing between two pictures: what is applied may not)
	_ducked = _ducked.move_toward(_duck * _clearance(want_pos, _duck), DUCK_IN * dt)
	if cut:
		_ducked = Vector3.ZERO
	want_pos += _ducked

	# and whatever moved it, it ends up in the open: a lens raised over a ledge could stand in the beam above it
	if not _has_room(want_pos):
		want_pos = _reachable(open, want_pos)
		if not _has_room(want_pos): # (the sweep set off touching a wall and brushed a post)
			for part: float in [0.8, 0.6, 0.4, 0.2]:
				if _has_room(open.lerp(want_pos, part)):
					want_pos = open.lerp(want_pos, part)
					break
	# His own shoulders brush through a beam or a sign: nothing can be swept from there, so it holds the spot it had.
	var stay := pos + Vector3.UP * over + _arm
	if want_pos.distance_to(open) < 0.5 and _arm.length() > 1.0 and _has_room(stay) and (not brawl or not _lost(stay, pos)):
		want_pos = stay
	elif not vert and _vert_w < 0.01 and want_pos.distance_to(open) < 1.0:
		want_pos = _past_the_post(pos + Vector3.UP * over, open, bound, want_pos)
	_arm = want_pos - pos - Vector3.UP * over
	_look_q = basis.get_rotation_quaternion()

	if brawl:
		# Looking further down than at him shows the floor, and him from above: chest at the middle or below it.
		var to_him := (pos + Vector3.UP * 0.9 - want_pos).normalized()
		var steep := asin(clampf(to_him.y, -1.0, 1.0)) + atan(0.15 * tan(deg_to_rad(camera.fov) * 0.5)) - asin(clampf(-basis.z.y, -1.0, 1.0))
		if steep > 0.0:
			basis *= Basis(Vector3.RIGHT, steep)
		# Under a low roof half the picture is its underside: tilt down until he stands in the upper half instead.
		_bowed = lerpf(_bowed, _under_roof(want_pos, basis, to_him), 1.0 - exp(-12.0 * dt))
		basis *= Basis(Vector3.RIGHT, -_bowed)
		# and past a wall that has come close, as in the chase: he stands off the middle, the wall is less of it
		_beside_n = (_beside_n + 1) % 3
		if _beside_n == 0:
			var view := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
			var wall := _wall_share(get_world_3d(), want_pos, view, 0.3, NEAR_FACE * 1.5)
			_beside_goal = signf(view.signed_angle_to(_wall_faces, Vector3.UP)) * WALL_TURN * smoothstep(0.2, 0.34, wall.x)
			var man := _shown_foe()
			if man != null and _beside_goal != 0.0: # but never so far that the man he fights goes out on the other side
				var to_man := Vector3(man.global_position.x - want_pos.x, 0.0, man.global_position.z - want_pos.z)
				var at_man := Vector3(-basis.z.x, 0.0, -basis.z.z).signed_angle_to(to_man, Vector3.UP)
				var half := _half_view()
				if absf(at_man) < half * 1.1:
					_beside_goal = clampf(_beside_goal, minf(at_man - half, 0.0), maxf(at_man + half, 0.0))
		_away = lerpf(_away, _beside_goal, 1.0 - exp(-9.0 * dt))
		basis = Basis(Vector3.UP, _away) * basis
		# all that together no faster than the eye follows; only he himself may pull it faster
		var turned := _fight_q.angle_to(basis.get_rotation_quaternion())
		if _in_brawl and not cut and turned > 5.0 * dt:
			basis = Basis(_fight_q.slerp(basis.get_rotation_quaternion(), 5.0 * dt / turned))
		# (pulling him in from far off turns the view about a slanted axis: without this the horizon stood at 50 degrees)
		for i in 2:
			basis = _level(_keep_rider(want_pos, _level(basis), pos + Vector3.UP * 0.9, 0.62))
		camera.fov = minf(camera.fov, _hero_fov(want_pos, basis, pos))
	else:
		_away = 0.0
		_bowed = 0.0
	if _moment <= 0.0:
		# (also through the vert fade: a hard fall off a wall outruns the springs)
		basis = _keep_rider(want_pos, basis, pos + Vector3.UP * 0.9, lerpf(0.62, 0.8, _vert_w))
		# all of him, however fast he is dropping: board and crown inside the frame
		var body: Vector3 = player.global_basis.y if state != 6 else Vector3.UP
		basis = _keep_rider(want_pos, basis, pos, 0.86)
		# touching down off a wall his body comes upright a moment after his board; tucked, he hangs lower still
		_crown = body if _vert_w < 0.01 else _crown.lerp(body, 1.0 - exp(-7.0 * dt))
		basis = _keep_rider(want_pos, basis, pos + _crown * 1.65, lerpf(0.92, 0.7, _vert_w))
		basis = _keep_rider(want_pos, basis, pos + body * 1.65, 0.92)
		var clear := state != 6 and _vert_w < 0.01 and _boss == null and not _hostile_near
		_text_tilt = lerpf(_text_tilt, _text_overlap(want_pos, basis, pos) if clear else 0.0, 1.0 - exp(-12.0 * dt))
		basis *= Basis(Vector3.RIGHT, -_text_tilt)
		if state != 2 and (_vert_w < 0.01 or state == 0): # (rolling out of the vert he is on his board again; on a rail the close shot has room for him)
			basis = _keep_drawn(want_pos, basis, player, dt)

	if brawl:
		basis = _level(basis)
	# Anywhere near a fight (on a wall or over the ramp as well), unless it is a cut, a fall or Voss's own shot.
	_capped = (brawl or _in_brawl or (_hostile_near or _ring_on) and _boss == null) and not cut and state != 6
	# a corner between two good spots may ask for a hop: the lens gets there in a few pictures instead of one
	var rel := want_pos - pos
	_held = maxf(0.0, _held - dt)
	if _capped and _rel.distance_to(rel) > FIGHT_MOVE * dt:
		var way := _capped_step(pos, pos + Vector3.UP * over, rel, FIGHT_MOVE * dt)
		if way != Vector3.INF:
			want_pos = way
			# (from here the spot it was going to was aimed at: keep him in this one)
			basis = _keep_rider(want_pos, basis, pos + Vector3.UP * 0.9, 0.62)
	# Whatever chose the spot, and whether or not a good step was found: in a fight it gets one step of it a picture. Only
	# where every step would be inside something does it glide through.
	if _capped and _rel.distance_to(want_pos - pos) > FIGHT_MOVE * dt * 1.1:
		var long := FIGHT_MOVE * dt
		var way := _rel.move_toward(want_pos - pos, long)
		# Behind a wall no short step may lead out, and staying put was taken for one: the lens sat there for good, two
		# metres from him on the wrong side. A quarter of a second of that and it goes through after all.
		_blind = _blind + dt if _lost(pos + _rel, pos) else 0.0
		# straight, or nearer to him, or a step round him, or where it is: the first that is not inside anything.
		# Where none has the usual room round it, one with a little less, and then with hardly any, before the lens jumps.
		var stepped := false
		for ball: float in [0.0, BALL_LEAST, BALL_LAST]: # (0: the usual room)
			for short_: Vector3 in [way, _rel.move_toward(Vector3.UP * over, long), way + Vector3.UP * long * 0.5, _rel.rotated(Vector3.UP, 0.04), _rel.rotated(Vector3.UP, -0.04), way + Vector3.DOWN * long * 0.5, _rel]:
				if _rel.distance_to(short_) <= long * 1.2 and (_has_room(pos + short_) if ball == 0.0 else _nearly_room(pos + short_, ball)) and (_blind < BLIND_MOST or not _lost(pos + short_, pos)):
					want_pos = pos + short_
					basis = _keep_rider(want_pos, basis, pos + Vector3.UP * 0.9, 0.62)
					stepped = true
					break
			if stepped:
				break
		if not stepped: # through the brick then, in a few pictures and not in one: behind it he is not seen anyway
			want_pos = pos + _rel.move_toward(want_pos - pos, FIGHT_GLIDE * dt)
			basis = _keep_rider(want_pos, basis, pos + Vector3.UP * 0.9, 0.62)
	_rel = want_pos - pos
	if _capped: # next picture it travels from where it is, not from where it was headed
		_arm = _rel - Vector3.UP * over
	var swung := _fight_q.angle_to(basis.get_rotation_quaternion())
	_blow = BLOW_STILL if Engine.time_scale < 0.2 else maxf(0.0, _blow - dt)
	var by_hand := _orbit_idle < RECENTRE_AFTER
	var quick := HAND_TURN if by_hand else FIGHT_TURN * lerpf(1.0, PACK_SLOW, _pack)
	if (brawl or _in_brawl) and not cut and state != 6 and swung > quick * dt:
		basis = _level(Basis(_fight_q.slerp(basis.get_rotation_quaternion(), quick * dt / swung)))
	_in_brawl = brawl
	_fight_q = basis.get_rotation_quaternion()
	basis = _open_up(player, pos, want_pos, basis, state, dt)
	# (tilting to keep him in turns about a slanted axis: the only lean is the one put on below)
	if not cut:
		basis = _level(basis)
	var bank: float = clampf(float(player.get("carve_g")) / 2.4, -1.0, 1.0) if "carve_g" in player and state == 0 else 0.0
	# (in the air and on a wall the horizon comes level: it must be level when he comes down)
	_roll = lerpf(_roll, -lean * ROLL_LEAN - bank * absf(bank) * ROLL_CARVE if state == 0 or state == 3 else 0.0, 1.0 - exp(-6.0 * dt))
	var shake := Juice.trauma * Juice.trauma
	var t := _time * 28.0
	basis = basis * Basis.from_euler(Vector3(
		_noise.get_noise_2d(t, 0.0) * shake * 0.09,
		_noise.get_noise_2d(t, 17.0) * shake * 0.09,
		_roll + _noise.get_noise_2d(t, 41.0) * shake * 0.12))
	# A push toward the point of contact: by the lens and a small turn, never by moving, so that no wall is gone through.
	# By the real clock: it lands inside the very slow motion that the blow brings with it.
	if _punch_long > 0.0:
		_punch_t += _real
		var much := minf(_punch_t / PUNCH_IN, 1.0) * (1.0 - smoothstep(_punch_long * PUNCH_HOLD, _punch_long, _punch_t))
		much *= 0.0 if G.settings.get("reduce_motion", false) else clampf(float(G.settings.get("shake", 1.0)), 0.0, 1.0)
		camera.fov -= minf(PUNCH_FOV * much, camera.fov - 30.0) # (the chase sets the fov afresh every picture)
		var to := (_punch_at - want_pos).normalized()
		var axis := (-basis.z).cross(to)
		if much > 0.0 and axis.length_squared() > 1e-6 and (-basis.z).dot(to) > 0.0:
			basis = Basis(axis.normalized(), minf((-basis.z).angle_to(to) * 0.4, PUNCH_TURN) * much) * basis
		if _punch_t >= _punch_long:
			_punch_long = 0.0
	# the swing, the shake of a blow and the push toward it, all together no faster than the eye follows
	# (measured from the view before the step round an awning below: from the picture with that in it, the limit
	# added it on again every time, and the lens spun)
	var from := _aimed if _aimed_on else camera.global_basis.get_rotation_quaternion()
	_after_fight = LET_DOWN if _capped else maxf(0.0, _after_fight - dt)
	if _capped or _after_fight > 0.0 and not cut and state != 6:
		var all := from.angle_to(basis.get_rotation_quaternion())
		var may := (HAND_TURN if by_hand or not _capped else 0.0 if _blow > 0.0 else FIGHT_TURN) * dt
		if all > may:
			basis = Basis(from.slerp(basis.get_rotation_quaternion(), may / all))
		# whatever the pace, his middle stays in the middle of it and all of him inside
		for part: Array in [[pos + Vector3.UP * 0.9, 0.6], [pos, 0.86], [pos + Vector3.UP * 1.7, 0.9]]:
			basis = _level(_keep_rider(want_pos, basis, part[0], part[1]))
		var kept := from.angle_to(basis.get_rotation_quaternion())
		if kept > KEEP_TURN * dt:
			basis = _level(Basis(from.slerp(basis.get_rotation_quaternion(), KEEP_TURN * dt / kept)))
	_aimed = basis.get_rotation_quaternion()
	_aimed_on = true
	# Last, round what is only drawn: on the picture alone, so the chase knows nothing of it and cannot run away with it.
	# Never in a fight (the ring picks its own side there), under the player's own stick, or on a cut: the hole does there.
	var spot := _go_round(want_pos, pos, pos + Vector3.UP * over, _boss == null and not vert and state != 1 and state != 6 and not _hostile_near and not _ring_on and _wall_w < 0.3 and _moment <= 0.0 and _orbit_idle > RECENTRE_AFTER, cut, dt)
	if spot != want_pos:
		var chest := pos + Vector3.UP
		basis = _level(Basis(Quaternion((chest - want_pos).normalized(), (chest - spot).normalized())) * basis)
		# come nearer and the lens opens by as much: what was in the picture stays in it
		var nearer := want_pos.distance_to(chest) / maxf(spot.distance_to(chest), 0.5)
		if nearer > 1.0:
			camera.fov = minf(rad_to_deg(atan(tan(deg_to_rad(camera.fov) * 0.5) * nearer)) * 2.0, maxf(camera.fov, FRAME_FOV_MAX))
		want_pos = spot
		# and all of him stays in, board and crown, with the room over him that a jump needs
		for part: Vector3 in [pos, pos + player.global_basis.y * 1.65]:
			basis = _keep_rider(spot, basis, part, 0.82)
	camera.global_transform = Transform3D(_clamp_roll(basis, FIGHT_ROLL if _hostile_near else MAX_ROLL), want_pos)
	_covered_for = 0.2 if not _posts.is_empty() and _covers(want_pos, _body_points(player)) > 0 or _veiled(want_pos, player) else _covered_for - dt
	post_cover = _covered_for > 0.0

	_cut_cool = maxf(0.0, _cut_cool - dt)
	if _cut_t > 0.0:
		_cut_t = 0.0 if state == 6 else _cut_t - dt
		_highlight_shot(pos, right)
		_aimed_on = false


## A short step from where the lens was towards `rel` (both from his feet): round him as he is, or straight, over a ledge,
## lip or post if it has to. Never into a shell of a ramp or behind a wall. INF when there is no such step: then it hops.
func _capped_step(pos: Vector3, hub: Vector3, rel: Vector3, long: float) -> Vector3:
	var part := minf(1.0, long / maxf(_rel.distance_to(rel), 0.01))
	var up := hub - pos
	var from := _rel - up
	var to := rel - up
	var round_ := up + _round_him(from.normalized(), to.normalized(), part) * lerpf(from.length(), to.length(), part)
	for way: Vector3 in [_rel.move_toward(rel, long), round_]:
		for high: float in [0.0, long]: # (no more up than along: a lift of its own every picture climbs out of sight)
			# (the two together are still one step: added on top it went 1.4 times as fast as it may)
			var at := pos + _rel.move_toward(way + Vector3.UP * high, long)
			if _stands(at, hub):
				return at
	# half hidden for a few pictures is better than a hop; and where he is lost already, the way on loses nothing
	var blind := _lost(pos + _rel, pos)
	for way: Vector3 in [round_, _rel.move_toward(rel, long), _rel]:
		var at := pos + way
		if _held < HELD_MOST and _has_room(at) and (blind or not _lost(at, pos)):
			_held += 2.0 * get_process_delta_time()
			return at
	# no step will do: where it is it still sees him, so it stays a picture and tries again, and does not jump
	if _has_room(pos + _rel) and not blind:
		return pos + _rel
	return Vector3.INF


## A post on the way round presses the lens down on his head, and there it stays: then rather step past the post, or to
## whatever side has room.
func _past_the_post(hub: Vector3, open: Vector3, bound: Vector3, jammed: Vector3) -> Vector3:
	var here := bound - hub
	if here.length() > 1.4 and _arm.length() > 0.05:
		for part: float in [0.2, 0.4, 0.6, 0.8, 1.0]:
			var way := _arm.normalized().slerp(here.normalized(), part) if _arm.normalized().dot(here.normalized()) > -0.99 else here.normalized()
			var at := hub + way * maxf(1.5, lerpf(_arm.length(), here.length(), part))
			if _stands(at, hub):
				return at
	var ahead := Vector3(-here.x, 0.0, -here.z)
	return _make_room(open, jammed, ahead.normalized() if ahead.length() > 0.1 else Vector3.FORWARD)


## Part of the way from one side of him to another: round him, not over his head, where he is a dot on the floor.
static func _round_him(from: Vector3, to: Vector3, part: float) -> Vector3:
	if Vector2(from.x, from.z).length() < 0.2 or Vector2(to.x, to.z).length() < 0.2:
		return from.slerp(to, part) if from.dot(to) > -0.99 else to
	var yaw := lerp_angle(atan2(from.x, from.z), atan2(to.x, to.z), part)
	var up := lerpf(asin(clampf(from.y, -1.0, 1.0)), asin(clampf(to.y, -1.0, 1.0)), part)
	return Vector3(sin(yaw) * cos(up), sin(up), cos(yaw) * cos(up))


## From him to a spot as far off as `long`, in the direction of `arm` or as little beside or above it as it takes for
## nothing to be in between, and if it can be found nothing from `later` on his way either. Only where there is no such way does it come nearer.
func _clear_way(hub: Vector3, arm: Vector3, long: float, must: bool, later := Vector3.INF) -> Vector3:
	var dir := arm.normalized() if arm.length() > 0.05 else Vector3.BACK
	var yaw := atan2(dir.x, dir.z)
	var up := asin(clampf(dir.y, -1.0, 1.0))
	var side := signf(angle_difference(yaw, atan2(_arm.x, _arm.z))) if Vector2(_arm.x, _arm.z).length() > 0.1 else 1.0
	side = 1.0 if side == 0.0 else side
	var from := hub
	hub = _off_the_wall(hub)
	for part: float in ([1.0, 0.8, 0.6] if later == Vector3.INF else [1.01, 1.0, 0.8, 0.6]): # (1.01: seen from both)
		for off: float in [0.0, 0.1, 0.2, 0.32, 0.46, 0.62, 0.8, 1.0, 1.25, 1.5, 1.8]:
			for way: Vector2 in ([Vector2.ZERO] if off == 0.0 else [Vector2(side, 0.0), Vector2(side * 0.8, 0.5), Vector2(-side, 0.0), Vector2(-side * 0.8, 0.5), Vector2(0.0, 1.0)]):
				# (never from overhead: a rider seen from above is a dot)
				var high := minf(up + way.y * off, maxf(minf(up, 0.68), 0.5 if part >= 1.0 else 0.65))
				var around := yaw + way.x * off
				var try := Vector3(sin(around) * cos(high), sin(high), cos(around) * cos(high)) * long * part
				if _clearance(hub, try) >= 0.999 and (part <= 1.0 or _clearance(later, try) >= 0.999):
					return try + hub - from
	return arm.normalized() * long * _clearance(hub, arm.normalized() * long) if must else arm


## Where he will be in half a second, or in front of the wall that is in between.
func _further(hub: Vector3, vel: Vector3) -> Vector3:
	var way := Vector3(vel.x, 0.0, vel.z) * 0.5
	return hub + way * _clearance(hub, way)


## Riding with a shoulder on a wall nothing can be swept from his neck: start a hand's width off it.
func _off_the_wall(at: Vector3) -> Vector3:
	if _has_room(at):
		return at
	for off: float in [0.2, 0.4]:
		for i in 8:
			var beside := at + Vector3(sin(TAU * i / 8.0), 0.0, cos(TAU * i / 8.0)) * off
			if _has_room(beside) and _sees(get_world_3d(), at, beside):
				return beside
	return at


## A post, a sign or a mast in front of him for more than a moment: half a metre or so to the side, as you would lean
## to look past it, and back when he is clear of it.
func _step_aside(eye: Vector3, pos: Vector3, right: Vector3, player: Node3D, vert: bool, dt: float) -> Vector3:
	var body := _body_points(player)
	if body.is_empty():
		for h: float in [0.2, 0.9, 1.5]:
			body.append(pos + Vector3.UP * h)
	_post_look -= dt
	if _post_look <= 0.0:
		_post_look = 0.2
		_find_posts(pos)
	_feel_posts(eye, body[1], dt)
	var side := (body[1] - eye).cross(Vector3.UP).normalized()
	if side.dot(right) < 0.0:
		side = -side
	var going: Vector3 = player.get("velocity") if "velocity" in player else Vector3.ZERO
	var down: bool = player.get("state") == 6
	# where he will be before the lens has moved; in a fall, where he will come to lie
	var on := going * (clampf(going.length() / 12.0, 0.1, 0.35) if down else 0.2)
	var soon: Array[Vector3] = []
	for p in body:
		soon.append(p + on)
	_aside_free = _aside_free + dt if _covers(eye, body) + _covers(eye + on, soon) == 0 else 0.0
	_aside_wait -= dt
	var bad := _covers(eye + side * _aside_goal, body)
	if down:
		bad = maxi(bad, _covers(eye + on + side * _aside_goal, soon))
	_post_t = _post_t + dt if bad > 0 else 0.0
	if vert or _aside_free > 0.35:
		_aside_goal = 0.0
	elif _aside_wait <= 0.0 and bad > 0 and (_post_t > POST_TIME or down or going.length() < 3.0):
		# as far as it takes and no further; to change sides it has to be worth it
		var least := _covers(eye + side * _aside_goal, body, 0.25) + _covers(eye + on + side * _aside_goal, soon, 0.25) + 0.3 * absf(_aside_goal) - 0.5
		for shift: float in [0.45, 0.8, 1.2]:
			for way: float in [1.0, -1.0]:
				var by := side * shift * way
				var n := _covers(eye + by, body, 0.25) + _covers(eye + on + by, soon, 0.25) + 0.3 * shift + (2.5 if signf(_aside) != way and absf(_aside) > 0.3 else 0.0)
				if n < least and _stands(eye + by, body[1]):
					least = n
					_aside_goal = shift * way
					_aside_wait = 0.3
	_aside = lerpf(_aside, _aside_goal, 1.0 - exp(-(12.0 if _aside_goal != 0.0 else 3.0) * dt))
	if absf(_aside) < 0.01:
		return eye
	var step := side * _aside
	return eye + step * _clearance(eye, step)


## His head, his middle and his shoes, as drawn.
func _body_points(player: Node3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var body: Node3D = _drawn.get("hero") if is_instance_valid(_drawn) else null
	if is_instance_valid(body) and body.is_inside_tree():
		for bone: String in ["head", "spine", "foot.L", "foot.R"]:
			out.append(body.global_transform * (body.call("bone_position", bone) as Vector3))
		if out[1].distance_to(player.global_position + Vector3.UP * 0.6) > 1.6:
			out.clear()
	return out


## How many of these points a post covers, seen from there.
func _covers(eye: Vector3, body: Array[Vector3], room: float = 0.08) -> int:
	var n := 0
	for p in body:
		for post in _posts:
			if _crosses(eye, p, post, room):
				n += 1
				break
	return n


static func _crosses(eye: Vector3, to: Vector3, post: PackedVector3Array, room: float) -> bool:
	var line := Vector2(to.x - eye.x, to.z - eye.z)
	var far := line.length()
	if far < 0.5:
		return false
	line /= far
	var mid := post[0].lerp(post[1], 0.3)
	var rel := Vector2(mid.x - eye.x, mid.z - eye.z)
	var along := rel.dot(line)
	if along < 0.1 or along > far - 0.25 or absf(rel.cross(line)) > post[2].x + room:
		return false
	var y := lerpf(eye.y, to.y, along / far)
	return y > post[0].y - 0.1 and y < post[1].y + 0.1


func _find_posts(pos: Vector3) -> void:
	_posts.clear()
	for kit: Variant in _kits():
		for post: PackedVector3Array in kit.get("uprights"):
			if Vector2(post[0].x - pos.x, post[0].z - pos.z).length_squared() < 64.0 and post[1].y > pos.y and post[0].y < pos.y + 4.0:
				_posts.append(post)
	for id: int in _loose:
		_posts.append(_loose[id][0])


func _kits() -> Array:
	if G.city == null:
		return []
	if _kits_city != G.city:
		_kits_city = G.city
		_kits_found.clear()
		for n: Node in G.city.get_children():
			var kit: Variant = n.get("kit")
			if kit is Object and "uprights" in kit:
				_kits_found.append(kit)
	return _kits_found


## Street lamps and signs are not in that list, but they are solid: something in the way with nothing beside it is a post.
func _feel_posts(eye: Vector3, middle: Vector3, dt: float) -> void:
	for id: int in _loose.keys():
		_loose[id][1] -= dt
		if _loose[id][1] <= 0.0:
			_loose.erase(id)
			_post_look = 0.0
	var world := get_world_3d()
	if world == null:
		return
	_probe.from = eye
	_probe.to = middle
	var hit := world.direct_space_state.intersect_ray(_probe)
	if hit.is_empty() or (hit.position as Vector3).distance_to(middle) < 0.4:
		return
	var at: Vector3 = hit.position
	var side := (middle - eye).cross(Vector3.UP).normalized() * 0.4
	for way: float in [1.0, -1.0]:
		_probe.from = eye
		_probe.to = eye + (at + side * way - eye) * 1.2
		var beside := world.direct_space_state.intersect_ray(_probe)
		if not beside.is_empty() and eye.distance_to(beside.position) < eye.distance_to(at) + 0.5:
			return
	var id := hash([hit.collider_id, hit.shape, at.snappedf(0.5)])
	if not _loose.has(id):
		var post := PackedVector3Array([at + Vector3.DOWN * 2.0, at + Vector3.UP * 4.0, Vector3(0.1, 0.0, 0.0)])
		_loose[id] = [post, 0.8]
		_posts.append(post)
	_loose[id][1] = 0.8


## Head and shoes where they are really drawn: laid over on a bank his head is lower than his feet, in a stride one
## foot is far out, and the body line knows nothing of it. The view gives way first, then the lens opens.
func _keep_drawn(eye: Vector3, basis: Basis, player: Node3D, dt: float) -> Basis:
	if not is_instance_valid(_drawn):
		_drawn = null
		for n: Node in player.get_parent().get_children():
			if n is RiderVisual and n.get("skater") == player:
				_drawn = n
	var body: Node3D = _drawn.get("hero") if _drawn != null else null
	if not is_instance_valid(body) or not body.is_inside_tree():
		return basis
	var points: Array[Vector3] = []
	for bone: String in ["foot.L", "foot.R", "head"]:
		points.append(body.global_transform * (body.call("bone_position", bone) as Vector3))
	# (a body that has not caught up with a jump of the skater is no guide)
	var at := player.get_global_transform_interpolated().origin
	if points[2].distance_to(at + Vector3.UP * 0.8) > 1.6:
		return basis
	points[2] += Vector3.UP * 0.18
	# he is drawn after the lens has moved: what is known is his last picture, a step behind
	var behind: Vector3 = (at - (_drawn as Node3D).global_position).limit_length(1.2)
	for i in points.size():
		points[i] += behind
	var up := player.global_basis.y if player.get("state") != 6 else Vector3.UP
	points.append(at + up * 0.1)
	points.append(points[3] + up * 1.5)
	# in the air a hand's width of sky over his head: he is still rising when the lens is not
	_sky = lerpf(_sky, 0.7 if player.get("state") == 1 and not _ring_on else 0.88, 1.0 - exp(-8.0 * dt))
	for turn in 2:
		for i in points.size():
			basis = _keep_rider(eye, basis, points[i], _sky if i == 2 else 0.88)
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var need := t
	for p in points:
		var local := basis.inverse() * (p - eye)
		if local.z < -0.2:
			need = maxf(need, maxf(absf(local.y), absf(local.x) / 1.6) / -local.z / 0.92)
	if need > t:
		camera.fov = minf(rad_to_deg(atan(need)) * 2.0, FRAME_FOV_MAX + 7.0)
	return basis


## The cut itself: low, to one side and a little ahead, no blend in or out.
func _highlight_shot(pos: Vector3, right: Vector3) -> void:
	var ahead := right.cross(Vector3.DOWN)
	var chest := pos + Vector3.UP * 0.9
	var at := _reachable(chest, pos + right * _cut_side * 2.7 + ahead * 1.3 + Vector3.UP * 0.45)
	if at.distance_squared_to(chest) < 1.0:
		_cut_t = 0.0
		return
	camera.global_transform = Transform3D(Basis.looking_at(pos + Vector3.UP * 1.05 - at, Vector3.UP), at)
	camera.fov = 62.0


## How far to tilt down so grounded feet stay clear of the combo read-out.
func _text_overlap(eye: Vector3, basis: Basis, feet: Vector3) -> float:
	var local := basis.inverse() * (feet - eye)
	if local.z > -0.5:
		return 0.0
	return maxf(0.0, atan(local.y / local.z) - atan(FEET_FLOOR * tan(deg_to_rad(camera.fov) * 0.5)))


## Eased height the lens needs to stay OVER_FLOOR above what is under it: up fast, down slowly.
func _rise(at: Vector3, was: float, dt: float) -> float:
	var need := clampf(_floor_y(at) + OVER_FLOOR - at.y, 0.0, 2.0)
	return lerpf(was, need, 1.0 - exp(-(14.0 if need > was else 4.0) * dt))


## The surface under the lens, found from a metre above it so a box it is sinking into counts.
func _floor_y(at: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return -INF
	# (but not from above a low roof: that is no floor, and the lens was sent up through it)
	_probe.from = at
	_probe.to = at + Vector3.UP * 0.9
	var roof := world.direct_space_state.intersect_ray(_probe)
	_probe.from = at + Vector3.UP * 0.9 if roof.is_empty() else (roof.position as Vector3) + Vector3.DOWN * 0.02
	_probe.to = at + Vector3.DOWN * OVER_FLOOR
	var hit := world.direct_space_state.intersect_ray(_probe)
	return -INF if hit.is_empty() or (hit.normal as Vector3).y < 0.3 else (hit.position as Vector3).y


## How high over his feet a sweep of the lens can start: at his neck, or under the roof that is right above it. (A ball
## that already touches the roof goes nowhere, and the lens sat on his head up on the shelves of the warehouse.)
func _head_room(pos: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return 1.2
	_probe.from = pos + Vector3.UP * 0.5
	_probe.to = pos + Vector3.UP * (1.2 + BALL + 0.05)
	var hit := world.direct_space_state.intersect_ray(_probe)
	var high := 1.2 if hit.is_empty() else maxf(0.6, (hit.position as Vector3).y - pos.y - BALL - 0.05)
	for h: float in [high, 0.9, 0.6, 0.4]: # flying past a beam with his head in it, start below it
		if h <= high and _has_room(pos + Vector3.UP * h):
			return h
	return high


## Height of whatever he is flying over (8 m down at most).
func _ground_y(pos: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return pos.y
	_probe.from = pos + Vector3.UP * 0.2
	_probe.to = pos + Vector3.DOWN * 8.0
	var hit := world.direct_space_state.intersect_ray(_probe)
	return pos.y - 8.0 if hit.is_empty() else (hit.position as Vector3).y


## Pitch and FOV that put the rider's feet low and every point of `tops` under the headroom line,
## with the view facing `ahead` (flat) from `eye`. Widens the lens before it ever tilts down.
## Returns {pitch, fov, ok}.
func _fit(eye: Vector3, ahead: Vector3, feet: Vector3, points: Array[Vector3], base_fov: float, headroom: float) -> Dictionary:
	var right := ahead.cross(Vector3.UP)
	var aspect := 1.777
	var view := camera.get_viewport()
	if view != null:
		var size := view.get_visible_rect().size
		aspect = size.x / maxf(size.y, 1.0)
	var low := feet - eye
	var low_angle := atan2(low.y, maxf(low.dot(ahead), 0.5))
	var out := {"pitch": 0.0, "fov": base_fov, "ok": false}
	var f := base_fov
	while f <= FRAME_FOV_MAX + 0.01:
		var t := tan(deg_to_rad(f) * 0.5)
		var pitch := low_angle + atan(FEET_AT * t)
		var ok := true
		for p in points:
			var d := p - eye
			var depth := d.dot(ahead) * cos(pitch) + d.y * sin(pitch)
			if depth < 0.3:
				ok = false
				break
			var y := (d.y * cos(pitch) - d.dot(ahead) * sin(pitch)) / (depth * t)
			var x := d.dot(right) / (depth * t * aspect)
			if y > 1.0 - 2.0 * headroom or y < -0.97 or absf(x) > 0.94:
				ok = false
				break
		out = {"pitch": pitch, "fov": f, "ok": ok}
		if ok:
			break
		f += 2.0
	if not out.ok:
		# nothing puts the feet low and keeps everyone: centre the group in the widest lens
		var lo := low_angle
		var hi := low_angle
		for p in points:
			var d := p - eye
			var angle := atan2(d.y, maxf(d.dot(ahead), 0.3))
			lo = minf(lo, angle)
			hi = maxf(hi, angle)
		# but never at the price of the rider
		var keep := low_angle + atan(0.9 * tan(deg_to_rad(FRAME_FOV_MAX) * 0.5))
		out.pitch = clampf(minf((lo + hi) * 0.5, keep), -1.35, 1.35)
	return out


func _aim(eye: Vector3, ahead: Vector3, pitch: float) -> Transform3D:
	return Transform3D(Basis.looking_at(ahead * cos(pitch) + Vector3.UP * sin(pitch), Vector3.UP), eye)


## Where the lens can actually be: the wanted spot, pulled in front of whatever is in the way.
func _reachable(from: Vector3, to: Vector3) -> Vector3:
	return from.lerp(to, _clearance(from, to - from))


## Lock-on: the camera sits behind the rider on the line to the boss, so both are always ahead.
func _boss_frame(pos: Vector3, dt: float) -> Transform3D:
	var at := _boss.global_position
	var tall: float = _boss.get("height") if "height" in _boss else 2.4
	var vis: Variant = _boss.get("vis")
	if vis is Node3D:
		tall *= (vis as Node3D).scale.y
	var to := Vector3(at.x - pos.x, 0.0, at.z - pos.z)
	# riding by right under him: turn for where Voss will be in a moment, not when the throne is already in between
	var going: Vector3 = target.get("velocity") if target != null and "velocity" in target else Vector3.ZERO
	var soon := to - Vector3(going.x, 0.0, going.z) * 0.4 * (1.0 - smoothstep(2.0, 4.0, to.length()))
	if soon.length() > 0.8:
		var want := atan2(-soon.x, -soon.z)
		if _boss_w < 0.05:
			_boss_yaw = _yaw
		var swing := angle_difference(_boss_yaw, want)
		# he rode past Voss: half way round is as far one way as the other, so go on the way it began, or the lens
		# stands still in two minds with the throne between them
		if absf(swing) > 2.2 and _boss_turn != 0.0 and signf(swing) != _boss_turn:
			swing += TAU * _boss_turn
		_boss_turn = signf(swing)
		_boss_yaw += clampf(swing * (1.0 - exp(-9.0 * dt)), -6.0 * dt, 6.0 * dt)
	var yaw := _boss_yaw + _orbit_yaw
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var across := ahead.cross(Vector3.UP) * 0.9
	var past := ahead.rotated(Vector3.UP, BOSS_SIDE * smoothstep(4.0, 9.0, to.length())) # the way the lens looks at him
	ahead = ahead.slerp(past, 0.6)
	var points: Array[Vector3] = [at + Vector3.UP * tall, at + across + Vector3.UP * tall * 0.5,
			at - across + Vector3.UP * tall * 0.5, at, pos + Vector3.UP * 1.75]
	var chest := pos + Vector3.UP
	var off := smoothstep(4.0, 12.0, to.length())
	var lens := lerpf(BOSS_FOV, BOSS_FOV_FAR, off)
	var stand := lerpf(BOSS_DIST, BOSS_DIST_FAR, off)
	# step back only when the widest lens cannot hold them both from here
	var want_dist := stand
	var high := BOSS_HEIGHT + COVER_UP * _cover # his guards get between them
	for d: float in [stand, stand + 1.2, stand + 2.6, stand + 4.2]:
		want_dist = d
		var eye := _reachable(chest, _over_floor(pos - past * d + Vector3.UP * high))
		if _fit(eye, ahead, pos, points, lens, BOSS_HEADROOM).ok:
			break
	_boss_dist = lerpf(_boss_dist, want_dist, 1.0 - exp(-6.0 * dt))
	var eye := _reachable(chest, _over_floor(pos - past * _boss_dist + Vector3.UP * high))
	eye = _over_edge(eye, pos, dt)
	if eye.distance_to(chest) < HERO_MIN:
		eye = _make_room(chest, eye, ahead)
		ahead = _face(eye, pos, ahead, _boss)
	var fit := _fit(eye, ahead, pos, points, lens, BOSS_HEADROOM)
	camera.fov = lerpf(_fov, fit.fov, _boss_w)
	return _aim(eye, ahead, fit.pitch)


## `at`, raised clear of whatever is under it.
func _over_floor(at: Vector3) -> Vector3:
	return Vector3(at.x, maxf(at.y, _floor_y(at) + OVER_FLOOR), at.z)


## A ramp or box between lens and rider hides his legs: rise until his shins show.
func _over_edge(eye: Vector3, pos: Vector3, dt: float) -> Vector3:
	var need := 0.0
	var world := get_world_3d()
	if world != null:
		for up: float in [0.0, 0.5, 1.0, 1.6]:
			var at := eye + Vector3.UP * up
			if not _sees(world, at, pos + Vector3.UP * 1.2):
				break # up through the edge of a deck he is under: worse than hidden shins
			need = up
			if _sees(world, at, pos + Vector3.UP * 0.45):
				break
	_edge_up = lerpf(_edge_up, need, 1.0 - exp(-7.0 * dt))
	return eye + Vector3.UP * _edge_up * _clearance(eye, Vector3.UP * maxf(_edge_up, 0.01))


## Room for the lens here, with a clear line to him?
func _stands(eye: Vector3, hub: Vector3) -> bool:
	var world := get_world_3d()
	if world == null or not _sees(world, eye, hub):
		return false
	return _has_room(eye)


## Not inside anything, with less to spare than _has_room asks.
func _nearly_room(eye: Vector3, radius: float) -> bool:
	var world := get_world_3d()
	if world == null:
		return true
	_small.collision_mask = 1 | 2
	_small.transform = Transform3D(Basis.IDENTITY, eye)
	if _small.shape == null:
		_small.shape = SphereShape3D.new()
	(_small.shape as SphereShape3D).radius = radius
	return world.direct_space_state.intersect_shape(_small, 1).is_empty()


func _has_room(eye: Vector3) -> bool:
	var world := get_world_3d()
	if world == null:
		return true
	_sweep.transform = Transform3D(Basis.IDENTITY, eye)
	_sweep.motion = Vector3.ZERO
	return world.direct_space_state.intersect_shape(_sweep, 1).is_empty()


func _lost(eye: Vector3, pos: Vector3) -> bool:
	var world := get_world_3d()
	return world != null and not _sees(world, eye, pos + Vector3.UP * 1.2) and not _sees(world, eye, pos + Vector3.UP * 0.7)


## A spot at least HERO_MIN from the rider when something is at their back: higher, or round
## to one side. Keeps `eye` if nowhere is better.
func _make_room(chest: Vector3, eye: Vector3, ahead: Vector3) -> Vector3:
	var best := eye
	var room := eye.distance_to(chest)
	# Never from overhead: a rider seen from above is a dot, and tilting to him cuts the other one's head off.
	for turn_up: Vector2 in [Vector2(0, 0.4), Vector2(0, 0.65), Vector2(0.6, 0.45), Vector2(-0.6, 0.45), Vector2(1.2, 0.45), Vector2(-1.2, 0.45), Vector2(1.5, 0.4), Vector2(-1.5, 0.4),
			Vector2(0, 0.12), Vector2(0.6, 0.12), Vector2(-0.6, 0.12), Vector2(1.2, 0.12), Vector2(-1.2, 0.12), Vector2(0, 0.85)]: # (low ones: under a loft there is no up)
		var behind := (-ahead).rotated(Vector3.UP, turn_up.x)
		var at := chest + (behind * cos(turn_up.y) + Vector3.UP * sin(turn_up.y)) * (HERO_MIN + 0.05)
		var got := _reachable(chest, _over_floor(at))
		if got.distance_to(chest) > room:
			room = got.distance_to(chest)
			best = got
		if room >= HERO_MIN:
			break
	return best


## From a new perch: look at the rider, leaning toward the other party by no more than 35 degrees.
func _face(eye: Vector3, pos: Vector3, ahead: Vector3, other: Node3D) -> Vector3:
	var to_hero := Vector3(pos.x - eye.x, 0.0, pos.z - eye.z)
	if to_hero.length() < 0.3:
		return ahead
	var facing := to_hero.normalized()
	if other != null:
		var to_other := Vector3(other.global_position.x - eye.x, 0.0, other.global_position.z - eye.z)
		if to_other.length() > 0.3:
			facing = facing.rotated(Vector3.UP, clampf(facing.signed_angle_to(to_other.normalized(), Vector3.UP) * 0.5, -0.6, 0.6))
	return facing


## The same view with its horizon no more than `most` off level. (Looking straight up or down there is none.)
static func _clamp_roll(basis: Basis, most := MAX_ROLL) -> Basis:
	if absf(basis.z.y) > 0.98:
		return basis
	var roll := atan2(basis.x.y, basis.y.y)
	return basis * Basis(Vector3.BACK, clampf(roll, -most, most) - roll) if absf(roll) > most else basis


## In the air off a wall or a lip the close shot filled the picture with him, and neither the coping he left nor the
## place he would come down was in it. The lens opens until both are, as long as he stays big enough to read.
func _open_up(player: Node3D, pos: Vector3, eye: Vector3, basis: Basis, state: int, dt: float) -> Basis:
	var high := state == 1 and (_vert_w > 0.5 or _wall_w > 0.5) and _boss == null
	var was := _high
	_high = move_toward(_high, 1.0 if high else 0.0, dt * (4.0 if high else 2.5))
	if _high <= 0.0:
		return basis
	var far := maxf(eye.distance_to(pos + Vector3.UP * 0.9), 1.0)
	var points: Array[Vector3] = [pos, pos + player.global_basis.y * 1.7]
	if _vert_w > 0.5:
		points.append(_vert_point)
	var need := 0.0
	for p in points:
		var local := basis.inverse() * (p - eye)
		if local.z < -0.2:
			need = maxf(need, maxf(absf(local.y), absf(local.x) / 1.6) / -local.z / 0.8)
	need = clampf(need, HERO_HEIGHT / (2.0 * AIR_HERO_MOST * far), HERO_HEIGHT / (2.0 * AIR_HERO_LEAST * far))
	_high_t = need if was <= 0.0 else lerpf(_high_t, need, 1.0 - exp(-6.0 * dt))
	camera.fov = lerpf(camera.fov, maxf(camera.fov, minf(rad_to_deg(atan(_high_t)) * 2.0, 84.0)), _high)
	# and he in the middle of it, not against its upper edge
	return basis.slerp(_keep_rider(eye, basis, pos + Vector3.UP * 0.9, 0.58), _high)


## The same view with the horizon level.
static func _level(basis: Basis) -> Basis:
	return Basis.looking_at(-basis.z, Vector3.UP) if absf(basis.z.y) < 0.98 else basis


## Last word on every ground shot: if the rider would fall outside the frame, tilt just enough.
func _keep_rider(eye: Vector3, basis: Basis, chest: Vector3, safe: float) -> Basis:
	var to := (chest - eye).normalized()
	var look := -basis.z
	# the safe area is as wide as the picture, not a circle: a rider off to one side of a fight is fine
	var local := basis.inverse() * to
	var t := tan(deg_to_rad(camera.fov) * 0.5) * maxf(-local.z, 0.05)
	var off := Vector2(local.x / (t * 1.6), local.y / t).length() / safe
	var over := look.angle_to(to) * (1.0 - 1.0 / maxf(off, 1.0)) if local.z < 0.0 else look.angle_to(to) - atan(safe * tan(deg_to_rad(camera.fov) * 0.5))
	var axis := look.cross(to)
	if over <= 0.0 or axis.length_squared() < 1e-8:
		return basis
	return Basis(axis.normalized(), over) * basis


## With attackers about the lens leaves the chase: it goes to the side of him from which he, the next attacker and as
## many others as possible are in the picture and no wall takes a third of it, at a speed the eye can follow. The right
## stick turns it from there, and then it stays put for as long as it does after any other turn of the stick.
func _fight_frame(pos: Vector3, vel: Vector3, basis: Basis, dt: float) -> Transform3D:
	var chest := pos + Vector3.UP * minf(1.0, _head_room(pos))
	var stick := angle_difference(_ring_stick, _orbit_yaw)
	_ring_stick = _orbit_yaw
	if not _ring_on:
		_ring_on = true
		_ring_ease = 1.0
		_ring_yaw = atan2(basis.z.x, basis.z.z)
		_ring_vel = 0.0
		_ring_lean = 0.0
		_ring_held = 0.0
		_ring_up = RING_UP[0]
		_ring_cost.resize(RING * RING_UP.size())
		_ring_cost.fill(0.0)
		_ring_off.resize(_ring_cost.size())
		_ring_wall.resize(_ring_cost.size())
		for i in _ring_cost.size():
			_ring_cost[i] = _judge_side(i, pos, vel)
		_ring_pick = posmod(roundi(_ring_yaw / TAU * RING), RING)
		if _swoop_from_here: # after a cut there is no swing to watch: start on the best side
			for i in _ring_cost.size():
				if _ring_cost[i] < _ring_cost[_ring_pick] - RING_BETTER:
					_ring_pick = i
			_ring_yaw = wrapf(TAU * (_ring_pick % RING) / RING, -PI, PI)
	else:
		for i in RING_PER_FRAME:
			# (half of what it was a moment ago: who is just in and just out of the picture changes all the time)
			_ring_cost[_ring_next] = lerpf(_ring_cost[_ring_next], _judge_side(_ring_next, pos, vel), 0.6)
			_ring_next = (_ring_next + 1) % _ring_cost.size()
	var foe := _shown_foe()
	var struck := foe != null and _struck_t > 0.0 and foe == _struck
	_ring_held += dt
	if _orbit_idle < RECENTRE_AFTER:
		if _orbit_idle <= 0.0:
			_ring_yaw = wrapf(_ring_yaw + stick, -PI, PI)
		_ring_vel = 0.0
		_ring_pick = posmod(roundi(_ring_yaw / TAU * RING), RING)
	else:
		# the man about to strike is not in the picture: no time to sit it out
		var unseen := foe != null and not camera.is_position_in_frustum(foe.global_position + Vector3.UP * 1.2)
		if not (struck and _calm_side(chest)) and _ring_held > (0.15 if unseen else RING_HOLD if _ring_cost[_ring_pick] < 1.5 else 0.3):
			var best := _ring_pick
			# half way round it takes more to turn it back: a lens in two minds shows neither side
			var left := absf(angle_difference(_ring_yaw, TAU * (_ring_pick % RING) / RING))
			var least := _ring_cost[_ring_pick] + _on_the_way(_ring_pick) - RING_BETTER * (0.3 if _unseen_blow() else 1.0 + minf(left, 1.0))
			for i in _ring_cost.size():
				if _ring_cost[i] < least and _ring_cost[i] + _on_the_way(i) < least:
					least = _ring_cost[i] + _on_the_way(i)
					best = i
			if best != _ring_pick:
				_ring_held = 0.0 if best % RING != _ring_pick % RING else _ring_held
				_ring_pick = best
		var goal := _ring_yaw + _way_round(chest, _ring_yaw, TAU * (_ring_pick % RING) / RING)
		var turn := _damp(_ring_yaw, goal, _ring_vel, lerpf(0.3, 0.3 / PACK_SLOW, _pack), dt)
		_ring_most = move_toward(_ring_most, STRUCK_TURN if struck and _calm_side(chest) else RING_TURN, 8.0 * dt)
		var most := _ring_most * (2.2 if _ring_tight else lerpf(1.0, PACK_SLOW, _pack)) # jammed between him and a wall there is nothing to follow
		var step := clampf(turn.x - _ring_yaw, -most * dt, most * dt)
		_ring_yaw = wrapf(_ring_yaw + step, -PI, PI)
		_ring_vel = clampf(turn.y, -most, most)
	_ring_up = lerpf(_ring_up, RING_UP[_ring_pick / RING], 1.0 - exp(-4.0 * dt))
	_ring_far = lerpf(_ring_far, float(_ring_pick / RING), 1.0 - exp(-3.0 * dt))

	var near := 0
	var close := 0
	for a in _foes:
		near += 1 if is_instance_valid(a) and a.global_position.distance_to(pos) < CROWD_NEAR else 0
		close += 1 if is_instance_valid(a) and a.global_position.distance_to(pos) < PACK_NEAR else 0
	_pack = lerpf(_pack, 1.0 if close >= PACK else 0.0, 1.0 - exp(-(2.2 if close >= PACK else 0.8) * dt))
	_crowded = lerpf(_crowded, 1.0 if near >= 2 else 0.0, 1.0 - exp(-1.6 * dt))
	var up := clampf(_ring_up + CROWD_UP * _crowded + _orbit_pitch * 0.7, 0.05, 1.1)
	var ahead := Vector3(-sin(_ring_yaw), 0.0, -cos(_ring_yaw))
	var give := (_pivot - pos) * 0.7 # the spring's, as in the chase
	_room = lerpf(_room, 1.0 - smoothstep(0.12, RING_WALL, _ring_wall[posmod(roundi(_ring_yaw / TAU * RING), RING) + RING * (_ring_pick / RING)]), 1.0 - exp(-3.0 * dt))
	var out := give + _side_arm(chest, ahead, up, _fight_reach(_ring_far) + CROWD_BACK * _crowded * _room)
	if _cover > 0.02: # over whoever is about to stand at the lens or in front of it, if there is no roof
		var over := out + Vector3.UP * COVER_UP * 1.6 * _cover
		if _clearance(chest, over) * over.length() > _clearance(chest, out) * out.length() - 0.05:
			out = over
	# clear of the walls he is riding up to, so that what follows aims from where the lens will really be
	var ride := Vector3(vel.x, 0.0, vel.z) * 0.25
	var eye := _over_floor(chest + _clear_way(chest + ride * _clearance(chest, ride), out, maxf(LENS_NEAR, out.length()), true, _further(chest, vel)))
	eye = _reachable(chest, eye)
	_ring_tight = eye.distance_to(chest) < 2.0
	if eye.distance_to(chest) < HERO_MIN - 0.2: # a wall behind: climb around him until there is room
		eye = _make_room(chest, eye, ahead)
	var facing := Vector3(chest.x - eye.x, 0.0, chest.z - eye.z)
	ahead = facing.normalized() if facing.length() > 0.3 else ahead
	var lean := 0.0
	if struck and not _sees(get_world_3d(), eye, foe.global_position + Vector3.UP * 0.6) and not _sees(get_world_3d(), eye, foe.global_position + Vector3.UP * 1.4):
		lean = 0.0 # he flew behind a wall: turning to him would only show the wall
	elif struck:
		lean = _lean_both(ahead, eye, foe.global_position, _next_foe.global_position if is_instance_valid(_next_foe) else foe.global_position, _half_view())
	elif foe != null:
		lean = _keep_in(ahead, eye, foe.global_position, _lean_to(ahead, eye, foe.global_position), _half_view())
	lean = clampf(lean + _ring_off[posmod(roundi(_ring_yaw / TAU * RING), RING) + RING * (_ring_pick / RING)], -0.75, 0.75)
	_ring_lean = lerpf(_ring_lean, lean, 1.0 - exp(-(9.0 if _unseen_blow() else 4.0) * dt))
	ahead = ahead.rotated(Vector3.UP, _ring_lean)

	var points: Array[Vector3] = [pos + Vector3.UP * 1.75, pos]
	if foe != null and foe.global_position.distance_to(pos) < 8.0:
		var tall: float = 0.9 if struck else foe.get("height") if "height" in foe else 1.8
		var at := foe.global_position
		if _inside(eye, ahead, -0.15, FRAME_FOV_MAX, [at + Vector3.UP] as Array[Vector3]) or at.distance_to(pos) < 4.0:
			points.append(at + Vector3.UP * tall)
			points.append(at + Vector3.UP * (0.1 if struck else 0.4))
	var pitch := atan2(pos.y + LOOK_HEIGHT - 0.15 - eye.y, maxf(facing.length() + 1.2, 1.0))
	# Someone tall at arm's length: back off and up a little rather than cut his head off.
	out = eye - chest
	var want_back := 1.0
	for k: float in [1.0, 1.25, 1.5]:
		want_back = k
		var there := _reachable(chest, chest + out * k)
		if _inside(there, ahead, pitch, camera.fov, points) or _fit(there, ahead, pos, points, camera.fov, 0.06).ok:
			break
	_fight_back = lerpf(_fight_back, want_back, 1.0 - exp(-6.0 * dt))
	eye = _over_edge(_reachable(chest, chest + out * _fight_back), pos, dt)
	# (over the lip of a ramp to his shins, but not to a view straight down on him)
	var lower := Vector3(eye.x, minf(eye.y, chest.y + 0.7 * Vector2(eye.x - chest.x, eye.z - chest.z).length()), eye.z)
	if lower.y < eye.y and _stands(lower, chest):
		eye = lower
	if not _inside(eye, ahead, pitch, camera.fov, points):
		var fit := _fit(eye, ahead, pos, points, camera.fov, 0.06)
		# whoever is below or behind, the rider stays out of the top of the frame
		var chest_at := chest - eye
		pitch = maxf(fit.pitch, atan2(chest_at.y, maxf(chest_at.dot(ahead), 0.5)) - atan(0.12 * tan(deg_to_rad(fit.fov) * 0.5)))
		camera.fov = fit.fov
	# He comes first: a wide lens or a high one brings it nearer, and only then does the third man leave the picture.
	var level := Vector2(eye.x - chest.x, eye.z - chest.z).length() / maxf(eye.distance_to(chest), 0.1)
	eye = chest + (eye - chest).limit_length(maxf(HERO_NEAR, HERO_HEIGHT * level / (2.0 * FIGHT_HERO * 0.97 * tan(deg_to_rad(camera.fov) * 0.5))))
	# A pack: straight on back from there, as far as there is room. (A longer arm from the start found none in a room and
	# was cut to eight tenths of itself: the lens came closer.)
	# A pack: straight back from there as far as there is room, and up only under open sky. In a room the lens stays under
	# the lamps: they hang from the roof, have no colliders, and seen from above one of them hid him.
	_probe.from = chest
	_probe.to = chest + Vector3.UP * ROOF_SEEN
	var roof := get_world_3d().direct_space_state.intersect_ray(_probe)
	if _pack > 0.01:
		var more := Vector3(eye.x - chest.x, 0.0, eye.z - chest.z).normalized() * PACK_BACK * _pack
		more.y = PACK_RISE * _pack if roof.is_empty() else 0.0
		eye += more * _clearance(eye, more)
	if not roof.is_empty():
		var low := Vector3(eye.x, minf(eye.y, maxf(roof.position.y - UNDER_ROOF, chest.y + 1.0)), eye.z)
		if low.y < eye.y and _stands(low, chest):
			eye = low
	var framed := _aim(eye, ahead, pitch)
	camera.fov = minf(camera.fov, _hero_fov(eye, framed.basis, pos))
	return framed


## The widest lens that still shows him at HERO_LEAST, standing, from there.
func _hero_fov(eye: Vector3, basis: Basis, pos: Vector3) -> float:
	var crown := basis.inverse() * (pos + Vector3.UP * HERO_HEIGHT - eye)
	var sole := basis.inverse() * (pos - eye)
	if crown.z > -0.5 or sole.z > -0.5:
		return FRAME_FOV_MAX
	return maxf(50.0, rad_to_deg(atan(absf(crown.y / -crown.z - sole.y / -sole.z) / (2.0 * HERO_LEAST))) * 2.0)


## One man alone, some way off and in the picture as it is, is not a fight yet.
## The side it films from is good enough to stay on while a blow is watched.
func _calm_side(chest: Vector3) -> bool:
	return not _ring_tight and _ring_cost[_ring_pick] < 0.9 and _beside_him(camera.global_position, chest) == 0 and _bodies(camera.global_position, chest, Vector3.ZERO, 0.25) < 0.2


## How many of his two shoulders (and the hand's width beside them) the edge of a wall covers from there.
func _beside_him(eye: Vector3, chest: Vector3) -> int:
	var world := get_world_3d()
	var side := (chest - eye).cross(Vector3.UP).normalized() * 0.45
	return int(not _sees(world, eye, chest + side)) + int(not _sees(world, eye, chest - side))


## Half the angle the picture is wide, less a margin.
func _half_view() -> float:
	var size := camera.get_viewport().get_visible_rect().size
	return atan(tan(deg_to_rad(camera.fov) * 0.5) * 0.85 * size.x / maxf(size.y, 1.0))


## A lean that has him in the picture for certain, where `lean` alone would leave him outside its edge.
func _keep_in(ahead: Vector3, eye: Vector3, at: Vector3, lean: float, half: float) -> float:
	var to := Vector3(at.x - eye.x, 0.0, at.z - eye.z)
	if to.length() < 0.5:
		return lean
	var angle := ahead.signed_angle_to(to.normalized(), Vector3.UP)
	if absf(angle) > 1.4: # behind the lens: the swing round brings him in, a lean would only show a wall
		return lean
	var least := maxf(0.0, absf(angle) - half * 0.8) * signf(angle)
	return clampf(lean if absf(lean) > absf(least) and signf(lean) == signf(angle) else least if least != 0.0 else lean, -0.75, 0.75)


## The same with two men to show: the one he hit stays in for certain, the one who strikes next if there is room.
func _lean_both(ahead: Vector3, eye: Vector3, hit: Vector3, next: Vector3, half: float) -> float:
	var to := Vector3(hit.x - eye.x, 0.0, hit.z - eye.z)
	var a := ahead.signed_angle_to(to, Vector3.UP) if to.length() > 0.5 else 0.0
	to = Vector3(next.x - eye.x, 0.0, next.z - eye.z)
	var b := ahead.signed_angle_to(to, Vector3.UP) if to.length() > 0.5 else 0.0
	var lo := minf(a, 0.0)
	var hi := maxf(a, 0.0)
	var mid := (lo + hi) * 0.5
	if absf(b) < 2.0 and hi - lo < half * 1.8:
		mid = clampf((minf(lo, b) + maxf(hi, b)) * 0.5, hi - half * 0.9, lo + half * 0.9)
	return clampf(mid, -0.6, 0.6)


func _wants_a_look(pos: Vector3) -> bool:
	var man := _foes[0]
	if not is_instance_valid(man):
		return false
	var at := man.global_position
	return at.distance_to(pos) < 6.0 or man.has_method("winding") and man.call("winding") or not _inside(camera.global_position, Vector3(-camera.global_basis.z.x, 0.0, -camera.global_basis.z.z).normalized(), 0.0, camera.fov, [at + Vector3.UP] as Array[Vector3])


## How far off a fight is filmed: as the chase would, but no closer than HERO_MIN and never so far that he gets small.
func _fight_reach(far: float) -> float:
	var most := maxf(HERO_MIN, HERO_HEIGHT / (2.0 * FIGHT_HERO * tan(deg_to_rad(_fov) * 0.5)))
	return lerpf(clampf(_reach, HERO_MIN, most), most, far)


## From him to a lens that looks along `ahead`: from above, or level with him where a roof leaves no room for that.
func _side_arm(chest: Vector3, ahead: Vector3, up: float, reach: float) -> Vector3:
	var arm := (Vector3.UP * sin(up) - ahead * cos(up)) * reach
	var free := _clearance(chest, arm)
	if free * reach < HERO_MIN - 0.2:
		var level := (Vector3.UP * 0.04 - ahead) * reach
		if _clearance(chest, level) > free + 0.2:
			return level
	return arm


## What the swing to side `i` shows before it gets there, by the shorter way.
func _on_the_way(i: int) -> float:
	var here := posmod(roundi(_ring_yaw / TAU * RING), RING)
	var steps := posmod(i - here + RING / 2, RING) - RING / 2
	var sum := 0.0
	for k in range(1, absi(steps)):
		var at := posmod(here + k * signi(steps), RING)
		sum += maxf(0.0, minf(_ring_cost[at], _ring_cost[at + RING]) - 1.0)
	return sum * RING_WAY


## What is wrong with filming the fight from side `i` of him, a moment from now.
func _judge_side(i: int, pos: Vector3, vel: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return 0.0
	var yaw := TAU * (i % RING) / RING
	var up := RING_UP[i / RING]
	var ahead := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var flat := Vector3(vel.x, 0.0, vel.z)
	var going := flat * RING_SOON
	going *= _clearance(pos + Vector3.UP, going) if going.length() > 0.1 else 1.0
	var chest := pos + going + Vector3.UP
	var reach := _fight_reach(float(i / RING)) + CROWD_BACK * _crowded # (not PACK_BACK: that is added where there is room)
	up += CROWD_UP * _crowded
	var arm := _side_arm(chest, ahead, up, reach)
	var free := _clearance(chest, arm)
	var eye := chest + arm * free
	var cost := 0.12 * up + 0.16 * absf(angle_difference(_ring_yaw, yaw))
	cost += 0.45 * (0.5 - 0.5 * ahead.dot(flat.normalized())) * clampf(flat.length() / 6.0, 0.0, 1.0) # he should see where he is going
	if free * reach < HERO_MIN - 0.2:
		cost += 0.6 + 1.2 * (1.0 - free)
	if not _sees(world, eye, chest + Vector3.DOWN * 0.6):
		cost += 0.4
	cost += 0.1 * _beside_him(eye, chest)
	if _near_prop(eye):
		cost += 0.5
	cost += _bodies(eye, chest, Vector3.ZERO, RING_SOON) * 2.6
	# who is in the picture from there
	var half := _half_view()
	var mark := _shown_foe()
	var turned := _keep_in(ahead, eye, _soon(mark), _lean_to(ahead, eye, _soon(mark)), half) if mark != null else 0.0
	if mark != null: # side by side: with one behind the other, one of the two is covered
		var between := Vector2(mark.global_position.x - pos.x, mark.global_position.z - pos.z)
		if between.length() > 0.3 and between.length() < CROWD_NEAR:
			cost += BEHIND_COST * smoothstep(0.6, 0.95, absf(between.normalized().dot(Vector2(ahead.x, ahead.z))))
	var hit := mark != null and mark == _struck and _struck_t > 0.0
	if hit:
		turned = _lean_both(ahead, eye, mark.global_position + going, _soon(_next_foe) if is_instance_valid(_next_foe) else mark.global_position + going, half)
	var view := ahead.rotated(Vector3.UP, turned)
	if hit:
		var to := _struck.global_position + Vector3.UP * 0.6 + going - eye
		if absf(view.signed_angle_to(Vector3(to.x, 0.0, to.z), Vector3.UP)) > half or not _sees(world, eye, eye + to):
			cost += 1.2
	var shown := 0.0
	for a in _foes:
		if not is_instance_valid(a):
			continue
		var at := _soon(a) + Vector3.UP * 1.3
		var to := at - eye
		var here := 1.0 if absf(view.signed_angle_to(Vector3(to.x, 0.0, to.z), Vector3.UP)) < half and _sees(world, eye, at) else 0.0
		if here > 0.0: # and now already, not only in a moment?
			var now := a.global_position + going - eye
			here = 1.0 if absf(view.signed_angle_to(Vector3(now.x, 0.0, now.z), Vector3.UP)) < half else 0.6
		if absf(view.signed_angle_to(Vector3(to.x, 0.0, to.z), Vector3.UP)) > half * 0.8:
			here *= 0.85 # at the very edge is a poor place for him
		shown += here
		if a == _next_foe:
			cost += 2.4 * (1.0 - here)
	if not _foes.is_empty():
		cost += 0.6 * maxf(0.0, 1.0 - shown) + 0.5 * (1.0 - shown / _foes.size())
	# and how much of it is one wall: looking a little away from it helps, he may stand off the middle
	var wall := _wall_share(world, eye, view, up, 12.0, eye.distance_to(chest) - 0.6)
	var front := _front
	var close := _close
	_ring_off[i] = 0.0
	if wall.x > RING_WALL:
		var off := clampf(view.signed_angle_to(ahead, Vector3.UP) + signf(wall.y) * 0.6, -0.4, 0.4)
		if mark != null: # but not so far that the next attacker falls out on the other side
			var to := mark.global_position + going - eye
			var at := view.signed_angle_to(Vector3(to.x, 0.0, to.z), Vector3.UP)
			if absf(at) < half * 0.85:
				off = clampf(off, at - half * 0.85, at + half * 0.85)
		var other := _wall_share(world, eye, view.rotated(Vector3.UP, off), up, 12.0, eye.distance_to(chest) - 0.6)
		if other.x < wall.x - 0.05:
			wall = other
			front = _front
			close = _close
			_ring_off[i] = off
	_ring_wall[i] = wall.x
	return cost + 6.0 * maxf(0.0, wall.x - RING_WALL) + 10.0 * maxf(0.0, wall.x - 0.34) + 5.0 * maxf(0.0, front - maxf(RING_FRONT, wall.x)) + 5.0 * maxf(0.0, close - 0.28)


## The share of the picture the biggest steep face takes, and on which side of it that is (x, right is more than 0).
func _wall_share(world: World3D, eye: Vector3, view: Vector3, up: float, within: float = 12.0, him: float = 0.0) -> Vector2:
	var basis := Basis.looking_at(view + Vector3.DOWN * (0.05 + 0.5 * up), Vector3.UP)
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var faces := {}
	var most := Vector2.ZERO
	_front = 0.0
	_close = 0.0
	var beside := {}
	for x: float in [-0.84, -0.5, -0.17, 0.17, 0.5, 0.84]:
		for y: float in [-0.6, 0.0, 0.6]:
			_probe.from = eye
			_probe.to = eye + (basis * Vector3(x * t * 1.777, y * t, -1.0)).normalized() * within
			var hit := world.direct_space_state.intersect_ray(_probe)
			if hit.is_empty() or absf((hit.normal as Vector3).y) > 0.5:
				continue
			if eye.distance_to(hit.position) < him:
				_front += 1.0 / 18.0
			var id := hash([hit.collider_id, hit.shape])
			if eye.distance_to(hit.position) < NEAR_FACE:
				beside[id] = float(beside.get(id, 0.0)) + 1.0 / 18.0
				_close = maxf(_close, beside[id])
			faces[id] = (faces.get(id, Vector2.ZERO) as Vector2) + Vector2(1.0, x)
			if (faces[id] as Vector2).x > most.x:
				most = faces[id]
				_wall_faces = Vector3(hit.normal.x, 0.0, hit.normal.z)
	return most / 18.0


## How far the view turns off him, who is straight `ahead` of the lens, to have the other one in it as well.
func _lean_to(ahead: Vector3, eye: Vector3, at: Vector3) -> float:
	var to := Vector3(at.x - eye.x, 0.0, at.z - eye.z)
	if to.length() < 0.5:
		return 0.0
	# (who stands behind the lens is not shown by leaning: it only turned the view into the nearest wall)
	var angle := ahead.signed_angle_to(to.normalized(), Vector3.UP)
	return clampf(angle * 0.5, -0.6, 0.6) * (1.0 - smoothstep(1.4, 1.9, absf(angle)))


func _soon(a: Node3D) -> Vector3:
	return a.global_position + ((a.get("velocity") as Vector3) * RING_SOON if "velocity" in a else Vector3.ZERO)


## How far the lens still has to turn round him, by the short way unless a wall stands there and the long way is open.
func _way_round(chest: Vector3, yaw: float, goal: float) -> float:
	var short := angle_difference(yaw, goal)
	if absf(short) < 0.8:
		_long_way = 0.0
		return short
	var long := short - signf(short) * TAU
	if _long_way != 0.0:
		return short if signf(short) == _long_way else long # once off, no turning back
	for part: float in [0.3, 0.5, 0.7]:
		var at := yaw + long * part
		if _clearance(chest, Vector3(sin(at), 0.0, cos(at)) * 2.0) < 1.0:
			return short
	for part: float in [0.3, 0.5, 0.7]:
		var at := yaw + short * part
		if _clearance(chest, Vector3(sin(at), 0.0, cos(at)) * 2.0) < 1.0:
			_long_way = signf(long)
			return long
	return short


func _inside(eye: Vector3, ahead: Vector3, pitch: float, fov: float, points: Array[Vector3]) -> bool:
	var frame := _aim(eye, ahead, pitch).affine_inverse()
	var t := tan(deg_to_rad(fov) * 0.5)
	for p in points:
		var local := frame * p
		if local.z > -0.3 or absf(local.y / -local.z) > t * 0.95 or absf(local.x / -local.z) > t * 1.6:
			return false
	return true


## Fraction of `motion` a camera-sized ball can travel from `from` before touching geometry.
func _clearance(from: Vector3, motion: Vector3) -> float:
	var world := get_world_3d()
	if world == null:
		return 1.0
	_sweep.transform = Transform3D(Basis.IDENTITY, from)
	_sweep.motion = motion
	var free := world.direct_space_state.cast_motion(_sweep)[0]
	if free < 1.0 or motion.length() < 0.01:
		return free
	# A ball that already touches a wall when it sets off is not stopped by it: with his shoulder on the wall the lens
	# went straight through to the far side. A line down the middle still finds it.
	_ray.from = from
	_ray.to = from + motion
	var hit := world.direct_space_state.intersect_ray(_ray)
	if hit.is_empty():
		return 1.0
	var into := absf(motion.dot(hit.normal))
	return maxf(0.0, (from.distance_to(hit.position) / motion.length()) - BALL / maxf(into, 0.01))


func _orbit_input(dt: float) -> void:
	var sens := float(G.settings.get("sensitivity", 1.0))
	var inv := -1.0 if G.settings.get("invert_y", false) else 1.0
	var stick := Vector2(Input.get_axis("cam_left", "cam_right"), Input.get_axis("cam_up", "cam_down"))
	var moved := _mouse * MOUSE_RATE + stick * STICK_RATE * dt
	_mouse = Vector2.ZERO
	if moved.length_squared() > 1e-7:
		_orbit_idle = 0.0
		_orbit_vel = Vector2.ZERO
		_orbit_yaw = wrapf(_orbit_yaw - moved.x * sens, -PI, PI)
		_orbit_pitch = clampf(_orbit_pitch + moved.y * sens * inv * 0.6, -0.45, 0.8)
	else:
		_orbit_idle += dt
		if _orbit_idle > RECENTRE_AFTER and _last_spd > 1.5:
			var turn := _damp(_orbit_yaw, 0.0, _orbit_vel.x, RECENTRE_TIME, dt)
			var tilt := _damp(_orbit_pitch, 0.0, _orbit_vel.y, RECENTRE_TIME, dt)
			_orbit_yaw = turn.x
			_orbit_pitch = tilt.x
			_orbit_vel = Vector2(turn.y, tilt.y)


## Critically damped spring step: returns (value, velocity).
func _damp(value: float, goal: float, vel: float, time: float, dt: float) -> Vector2:
	var w := 2.0 / time
	var x := w * dt
	var e := 1.0 / (1.0 + x + 0.48 * x * x + 0.235 * x * x * x)
	var change := value - goal
	var tmp := (vel + w * change) * dt
	return Vector2(goal + (change + tmp) * e, (vel - w * tmp) * e)


func _place(at: Vector3, look: Vector3, up: Vector3) -> void:
	if at.distance_squared_to(look) < 0.01:
		return
	camera.global_transform = Transform3D(Basis.looking_at(look - at, up), at)
