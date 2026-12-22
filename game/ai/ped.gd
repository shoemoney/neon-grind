extends "actor.gd"
## Pedestrian walking a sidewalk loop. Dives from the skater, cheers combos, sometimes drops cash.

enum { WALK, DIVE, CHEER, FILM, FLEE }

var walk: Rail
var dist := 0.0
var walk_dir := 1.0
var pace := 1.3
var mode := WALK
var mode_t := 0.0
var dive_vel := Vector3.ZERO
var _parked := false
var loiter := false ## stands with a crowd at a stall or a stop instead of walking a loop
var post := Vector3.ZERO
var _phone: Phone
var _act_t := 0.0
var look_id := -1 ## clothing hue index, so twins never bunch up
var stature := 1.0
var _phone_walker := false
var _habit := 0 ## what this one does when something happens, and to pass the time
var _show := "" ## what he is doing about the trick he is watching
var _knocked := false
var _looking := false
var _nerve := 1.0 ## seconds of warning this one needs
var _aside := 0.0 ## how far right of the line he walks just now
var _give_way := false
var _floor := 0.0 ## height of the ground above the line, eased
var _rise := 0.0
var _feel := 0.0

const CLEAR := 0.8 ## metres between him and anybody
## What each habit does while waiting about, and when somebody pulls a trick in front of them.
const PASTIME := [["idle_phone", "idle_phone", "crossed"], ["crossed", "drink", ""], ["talk", "laugh", ""],
	["smoke", "", "crossed"], ["", "talk", "idle_phone"], ["drink", "wave", ""]]
const AMAZED := ["film", "point", "cheer", "", "film", "wave"]
const HUES := [0.0, 0.11, 0.23, 0.36, 0.49, 0.62, 0.75, 0.88]
const CLOTHES := preload("shaders/clothes.gdshader")
static var _cloth: Dictionary = {}


func _init() -> void:
	super()
	collision_mask = 0
	hp = 20.0
	max_hp = 20.0
	pace = randf_range(1.0, 1.7)
	_nerve = randf_range(0.7, 1.15)


func _ready() -> void:
	super()
	stature = randf_range(0.94, 1.06)
	vis.scale = Vector3.ONE * stature
	_habit = randi() % AMAZED.size()
	_phone_walker = _habit == 0
	dress(look_id if look_id >= 0 else randi() % HUES.size())


func dress(id: int) -> void:
	look_id = id
	if vis.has_method("set_outfit"):
		vis.call("set_outfit", id)
		return
	for mi: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
		var src := mi.mesh.surface_get_material(0) as StandardMaterial3D
		if src == null or src.albedo_texture == null:
			continue
		if not _cloth.has(src):
			var m := ShaderMaterial.new()
			m.shader = CLOTHES
			m.set_shader_parameter("albedo_tex", src.albedo_texture)
			_cloth[src] = m
		mi.set_surface_override_material(0, _cloth[src])
		mi.set_instance_shader_parameter("hue", HUES[id])
		mi.set_instance_shader_parameter("value", 0.8 + 0.1 * (id % 3))


func think(_dt: float) -> void:
	var p := U.player_pos()
	var d := global_position.distance_to(p)
	lod()
	_parked = d > 55.0
	if _parked and walk:
		# out of sight: keep them on the loop without paying for movement
		U.place(self, walk.sample(dist))
	# someone pulling a trick nearby gets filmed
	if mode == WALK and d > 4.5 and d < 16.0 and randf() < (0.5 if loiter else 0.2):
		var st := U.player_state()
		if st == 2 or st == 4 or (st == 1 and p.y - global_position.y > 1.2):
			film()
	# heads turn while he is still a good way off
	if vis.has_method("set_look"):
		if d < 13.0 and mode != FLEE:
			vis.call("set_look", p + Vector3.UP * 1.5)
			_looking = true
		elif _looking:
			_looking = false
			vis.call("clear_look")
	if mode == WALK or mode == FILM or mode == CHEER:
		# will he pass within an arm's length in the next second or so? then move now
		var v := U.player_vel()
		v.y = 0.0
		var to := global_position - p
		to.y = 0.0
		var speed := v.length()
		if speed > 2.5 and absf(p.y - global_position.y) < 2.0:
			var along := to.dot(v) / speed
			var miss := (to - v / speed * along).length()
			if along > -0.3 and along < speed * _nerve and miss < 1.35:
				_dive(to, v)
	if mode == DIVE and not _knocked and d < 1.9 and U.player_vel().length() > 7.0 and crowd:
		crowd.call("shave", self)


## Step smartly out of the way: a dodge, never a fall.
func _dive(to: Vector3, v: Vector3) -> void:
	var side := Vector3(-v.z, 0, v.x).normalized()
	if side.dot(to) < 0.0:
		side = -side
	mode = DIVE
	mode_t = 0.0
	_hold_phone(false)
	dive_vel = side * 5.6
	# everyone startles their own way, and keeps to it
	anim(["startle_hop", "startle_shield", "startle_clutch"][_habit % 3])


func cheer() -> void:
	if mode == WALK and alive:
		mode = CHEER
		mode_t = 0.0
		anim("cheer" if randf() < 0.6 else "taunt")


func film() -> void:
	if mode != WALK or not alive:
		return
	mode = FILM
	mode_t = 0.0
	# one in three gets the phone out; the rest point, cheer, laugh, or stop and stare
	_show = str(AMAZED[_habit])
	if _show != "":
		anim(_show)
	_hold_phone(_show == "film")


## The phone is in his hand while he uses it and in his pocket otherwise.
func _hold_phone(on: bool) -> void:
	if on and _phone == null and vis is Humanoid and (vis as Humanoid).skeleton != null:
		_phone = Phone.give(vis as Humanoid)
	if _phone:
		if not on and _phone.visible:
			anim("") # or he would go on holding up an empty hand
		_phone.visible = on


func step(delta: float) -> void:
	if _parked:
		dist += pace * walk_dir * delta
		return
	mode_t += delta
	var p := U.player_pos()
	_keep_clear(p)
	if mode == FILM:
		face(p - global_position, delta, 8.0)
		if mode_t > 2.6 + 0.4 * _habit or global_position.distance_to(p) < 3.5:
			mode = WALK
			_act_t = 0.0
			_hold_phone(false)
	elif mode == WALK:
		if loiter:
			var back := post - global_position
			if back.length() > 0.4:
				global_position = global_position.move_toward(post, pace * delta)
				face(back, delta)
				if not far:
					pose_move(pace, delta)
			else:
				_act_t -= delta
				if _act_t <= 0.0:
					_act_t = randf_range(2.0, 5.0)
					var next: String = PASTIME[_habit][randi() % (PASTIME[_habit] as Array).size()]
					_hold_phone(next == "idle_phone")
					anim(next)
		elif walk:
			dist = walk.wrap_dist(dist + pace * walk_dir * delta)
			var target := _path(delta)
			var d := target - global_position
			global_position = global_position.move_toward(target, (pace + 2.0) * delta)
			face(d if d.length() > 0.3 else walk.tangent(dist) * walk_dir, delta)
			if not far:
				pose_move(pace, delta)
				if _phone_walker and vis.has_method("current_action") and vis.call("current_action") == "":
					_hold_phone(true)
					anim("idle_phone")
	elif mode == DIVE:
		dive_vel = dive_vel.move_toward(Vector3.ZERO, 9.0 * delta)
		global_position += dive_vel * delta
		face(-dive_vel, delta)
		if mode_t > (2.3 if _knocked else 1.1):
			mode = WALK
			_knocked = false
			# shaken: most of them do not hang about
			if randf() < 0.5:
				flee(p)
	elif mode == FLEE:
		_run(delta)
	elif mode == CHEER:
		face(p - global_position, delta)
		if mode_t > 2.2:
			mode = WALK


## Where he walks: on the right-hand side of the line, each at his own distance from it, a step further over
## when somebody is in front of him, and on the ground that is really there (a ramp's foot may lie on the line).
func _path(delta: float) -> Vector3:
	var at := walk.sample(dist)
	if far:
		return at
	var ahead := walk.tangent(dist) * walk_dir
	var right := Vector3(-ahead.z, 0, ahead.x).normalized()
	_feel -= delta
	if _feel <= 0.0:
		_feel = 0.2
		_give_way = _somebody_ahead(ahead, right)
		var up := U.ground_y(self, at + right * _aside + Vector3.UP * 1.2) - at.y
		_rise = up if up > -0.3 and up < 1.0 else 0.0
	_aside = move_toward(_aside, 0.35 + 0.11 * _habit + (0.6 if _give_way else 0.0), 1.3 * delta)
	_floor = move_toward(_floor, _rise, 1.5 * delta)
	return at + right * _aside + Vector3.UP * _floor


func _somebody_ahead(ahead: Vector3, right: Vector3) -> bool:
	if crowd == null:
		return false
	for a: Node3D in crowd.get("actors"):
		if a == self or a.get_script() != get_script():
			continue
		var to := a.global_position - global_position
		var front := to.dot(ahead)
		if front > 0.0 and front < 2.5 and absf(to.dot(right)) < 1.0 and absf(to.y) < 1.5:
			return true
	return false


## Nobody is ever skated through: brushed aside when he is slow, bowled over to one side when he is not.
func _keep_clear(p: Vector3) -> void:
	var off := global_position - p
	if absf(off.y) > 1.6:
		return
	off.y = 0.0
	var d := off.length()
	if d >= CLEAR:
		return
	var v := U.player_vel()
	v.y = 0.0
	if v.length() > 3.0 and not _knocked:
		_bumped()
	var out := off / d if d > 0.05 else Vector3(-v.z, 0, v.x).normalized()
	# out of his path rather than along it
	if v.length() > 1.0:
		var across := out - v.normalized() * out.dot(v.normalized())
		out = across.normalized() if across.length() > 0.1 else Vector3(-v.z, 0, v.x).normalized()
	if out.length() < 0.5:
		out = Vector3.RIGHT
	global_position += out * (CLEAR - d)


## Something violent nearby: get out of there.
func flee(from: Vector3) -> void:
	if mode == DIVE or mode == FLEE or not alive:
		return
	_hold_phone(false)
	if walk == null and crowd:
		walk = crowd.call("nearest_walk", global_position)
		if walk:
			dist = walk.closest(global_position).dist
	mode = FLEE
	mode_t = randf_range(-1.0, 0.0)
	if walk:
		var away := global_position - from
		walk_dir = 1.0 if walk.tangent(dist).dot(away) >= 0.0 else -1.0
	anim("startle_hop")


## Along the sidewalk, away from the trouble: they stay on ground they can actually run on.
func _run(delta: float) -> void:
	if walk == null or mode_t > 4.0:
		mode = WALK
		_act_t = 0.0
		return
	# a beat to take it in before they bolt
	var speed := 5.4 * clampf((mode_t + 1.2) * 2.0, 0.0, 1.0)
	dist = walk.wrap_dist(dist + speed * walk_dir * delta)
	var target := _path(delta)
	var way := target - global_position
	global_position = global_position.move_toward(target, (speed + 1.0) * delta)
	face(way if way.length() > 0.3 else walk.tangent(dist) * walk_dir, delta)
	if not far:
		pose_move(speed, delta)


## Actually hit: goes over, rolls and gets back up.
func _bumped() -> void:
	if _knocked:
		return
	mode = DIVE
	mode_t = 0.0
	_knocked = true
	_hold_phone(false)
	var v := U.player_vel()
	v.y = 0.0
	var side := Vector3(-v.z, 0, v.x).normalized()
	if side.dot(global_position - U.player_pos()) < 0.0:
		side = -side
	dive_vel = v * 0.35 + side * 4.0
	anim("dive")
	U.sfx_at("punch_light", global_position, -8.0)
	U.react("boo", global_position)
	if randf() < 0.2:
		G.add_money(randi_range(2, 12))
		U.burst(aim_point(), "cash")
		U.sfx_at("money", global_position)
	if crowd:
		crowd.call("notify_bump", self)


## Peds never die: a hit just sends them diving.
func take_hit(_damage: float, impulse: Vector3, _source: String) -> void:
	_bumped()
	dive_vel = Vector3(impulse.x, 0, impulse.z).limit_length(6.0)
