extends "ped.gd"
## One of the audience at a skate spot (audience.gd). A pedestrian who keeps his place instead of walking a loop: what he does
## there is decided for the whole crowd at once, and here he only holds his seat, watches, and gets out of the way.

const DODGE := 1.7 ## the skater this close, however slowly, and he steps aside
const WATCH := 45.0 ## his eyes stay on the skater this far
const STEP_UP := 0.45 ## standing, he is this far in front of his chair: the seat is where his calves would be

var aud: Node3D ## the Audience he belongs to
var spot_yaw := 0.0 ## the way his place faces
var seat := false ## his place has a chair
var seated := false ## and he is in it, or on his way down into it
var clip := "" ## what he was last told to do
var clip_left := 0.0 ## seconds until he does something else
var reacted_at := -1.0 ## clock of the last thing he did because of the skater
var turn_to := Vector3.INF ## somebody beside him he turns to for a moment (a high five)
var turn_left := 0.0
var _from := Vector3.ZERO ## what he is running from
var _watching := false
var _way_clear := INF ## radians off "straight away" that he runs, INF when there is no way. His own: ped.gd turns by _veer
var leans := false ## his place is at a rail, and in quiet moments his elbows are on it
var room := Vector3.ZERO ## a step off his place so that nobody stands in him (audience.gd)
var _behind := 0.0 ## how long the skater has been over his shoulder: the feet come last


func _ready() -> void:
	super()
	_phone_walker = false
	if _held: # what the crowd carries is dealt by the audience, so that it is spread about
		_held.queue_free()
		_held = null
		(vis as Humanoid).shows = false
	rotation.y = spot_yaw
	if brolly(): # an umbrella stays up on a chair, and hides whoever is behind it
		brolly().away = true
	aud.call("join", self)


## Something in his right hand, the first of these that there is. False when there is none (no bought props).
func carry(names: Array) -> bool:
	if _held or not vis is Humanoid or brolly() and not brolly().away: # no hand left beside an umbrella
		return false
	for n: String in names:
		_held = Held.give(vis as Humanoid, n)
		if _held:
			(vis as Humanoid).shows = n == "popcorn"
			Wand.dress(_held, vis as Humanoid)
			return true
	return false


func holds() -> String:
	return _held.what if _held else ""


## Free to do what the audience asks: not dodging, fallen or running.
func at_ease() -> bool:
	return alive and mode == WALK


func busy() -> bool:
	return vis is Humanoid and str(vis.get("_action")) != ""


func phone(on: bool) -> void:
	_hold_phone(on)


## Nothing that needs his arms or lifts him off the rail.
func clock_free() -> bool:
	return clip in ["", "crossed", "watch_a", "watch_b"] and turn_left <= 0.0 and global_position.distance_to(post) < 0.3


## The audience does all of this for him, with its own timing.
func cheer() -> void:
	pass


func film() -> void:
	pass


func pity() -> void:
	pass


func think(_dt: float) -> void:
	lod()
	var p := U.player_pos()
	_watching = mode != FLEE and global_position.distance_to(p) < WATCH
	if _alive:
		_alive.set("lean", leans and mode == WALK and holds() == "" and clock_free())
	if vis.has_method("set_look"):
		if _watching:
			vis.call("set_look", p + Vector3.UP * 1.3)
			_looking = true
		elif _looking:
			_looking = false
			vis.call("clear_look")
	if mode != WALK and mode != CHEER:
		if mode == DIVE and not _knocked and global_position.distance_to(p) < 1.9 and U.player_vel().length() > 7.0 and crowd:
			crowd.call("shave", self)
		return
	var to := global_position - p
	if absf(to.y) > 2.0:
		return
	to.y = 0.0
	var v := U.player_vel()
	v.y = 0.0
	var speed := v.length()
	if speed > 2.5:
		var along := to.dot(v) / speed
		var miss := (to - v / speed * along).length()
		if along > -0.3 and along < speed * _nerve and miss < 1.45:
			_up()
			_dive(to, v)
			return
	if to.length() < DODGE: # he walks up to them: aside, not through
		_up()
		_dive(to, Vector3(-to.z, 0, to.x))


## A shove off his chair is no reason to leave: it is the skater he came to see. Anything else is, and then the chair goes too.
func flee(from: Vector3) -> void:
	if G.state != "play": # behind the loading card shots are fired to warm them up
		return
	if from.is_equal_approx(U.player_pos()) and float(aud.get("_scattered")) < 0.0:
		return
	if seat:
		seat = false
		aud.call("_take_chair", self)
	_from = from
	_up()
	super.flee(from)


func _bumped() -> void:
	_up()
	super._bumped()


## Out of the chair, whatever for.
func _up() -> void:
	seated = false
	if vis is Humanoid:
		(vis as Humanoid).drum = 0
	clip = ""
	turn_left = 0.0
	if vis is Humanoid:
		(vis as Humanoid).stop_clap()
		(vis as Humanoid).floor_feet = false
	Moves.stop(vis, 0.15)


## Far from any pavement (the terrace, the mega ramp) there is no loop to run along: straight away from it, on what ground there is.
func _run(delta: float) -> void:
	if walk != null:
		super._run(delta)
		return
	if mode_t > 4.0:
		mode = WALK
		return
	var away := global_position - _from
	away.y = 0.0
	away = away.normalized()
	_probe -= delta
	if _probe <= 0.0:
		_probe = 0.1
		_way_clear = INF
		for turn: float in [0.0, 0.7, -0.7, 1.5, -1.5]:
			if _solid(global_position + away.rotated(Vector3.UP, turn) * 0.8):
				_way_clear = turn
				break
	if _way_clear != INF and mode_t > 0.0:
		var way := away.rotated(Vector3.UP, _way_clear)
		global_position += way * 4.5 * delta
		face(way, delta)
		if not far:
			if vis.get("_action") == "startle_hop":
				anim("")
			pose_move(4.5, delta)


func step(delta: float) -> void:
	clip_left -= delta
	if mode != WALK:
		super.step(delta)
		return
	mode_t += delta
	if _watching:
		_noticed += delta
	_comes_round(U.player_pos())
	var p := U.player_pos()
	if _looking and not far:
		vis.call("set_look", p + Vector3.UP * 1.3)
	_keep_clear(p)
	if mode != WALK: # bowled over just now
		return
	var yaw := spot_yaw
	var goal := post
	if seat and not seated:
		goal += Vector3(-sin(spot_yaw), 0, -cos(spot_yaw)) * STEP_UP
	if not seated:
		goal += room
	if p.distance_to(goal) < DODGE + 0.4: # he is standing in that very place: wait until he has gone
		goal = global_position
	var back := goal - global_position
	back.y = 0.0
	global_position.y = move_toward(global_position.y, post.y, 2.0 * delta)
	if back.length() > 0.6: # on his way back from a dodge
		seated = false
		if busy():
			_up()
			anim("")
		global_position = _round_things(Vector3(goal.x, global_position.y, goal.z), pace * delta) if not far else global_position.move_toward(goal, pace * delta)
		face(back, delta)
		if not far:
			pose_move(pace, delta)
		return
	global_position = global_position.move_toward(Vector3(goal.x, global_position.y, goal.z), 0.9 * delta)
	turn_left -= delta
	if turn_left > 0.0 and not seated: # his chair does not turn with him
		var to := turn_to - global_position
		yaw = atan2(-to.x, -to.z)
	elif not seated and _watching and not leans: # over the shoulder only goes so far
		var at := atan2(global_position.x - p.x, global_position.z - p.z)
		if absf(angle_difference(rotation.y, at)) > 0.9 or absf(angle_difference(spot_yaw, rotation.y)) > 0.3:
			_behind += delta
			yaw = at if _behind > 0.45 + _quick else rotation.y
		else:
			_behind = 0.0
	rotation.y = lerp_angle(rotation.y, yaw, 1.0 - exp(-(9.0 if seated else 3.0) * delta))
