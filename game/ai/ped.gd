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
var _phone: Node3D
var _act_t := 0.0
var look_id := -1 ## clothing hue index, so twins never bunch up
var stature := 1.0
var _phone_walker := false
var _knocked := false
var _looking := false
var _nerve := 1.0 ## seconds of warning this one needs

const CLEAR := 0.8 ## metres between him and anybody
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
	_phone_walker = randf() < 0.25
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
	if _phone:
		_phone.visible = false
	dive_vel = side * 5.6
	# everyone startles their own way, and keeps to it
	anim(["startle_hop", "startle_shield", "startle_clutch"][get_instance_id() % 3])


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
	_act_t = 0.0
	if _phone == null:
		_phone = Node3D.new()
		add_child(_phone)
		U.mesh_node(U.box(Vector3(0.2, 0.11, 0.02)), U.glow(Color(0.6, 0.85, 1.0), 1.4), _phone)
		U.mesh_node(U.sphere(0.022), U.glow(Color(1.0, 0.1, 0.1), 3.0), _phone, Vector3(0.07, 0.085, 0))
		_phone.position = Vector3(0.05, 1.52, -0.48)
	_phone.visible = true


func step(delta: float) -> void:
	if _parked:
		dist += pace * walk_dir * delta
		return
	mode_t += delta
	var p := U.player_pos()
	_keep_clear(p)
	if mode == FILM:
		face(p - global_position, delta, 8.0)
		_act_t -= delta
		if _act_t <= 0.0:
			_act_t = 0.7
			anim("shoot")
		if mode_t > 2.6 or global_position.distance_to(p) < 3.5:
			mode = WALK
			_phone.visible = false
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
					anim(["idle_phone", "taunt", "cheer", "idle_phone", "crossed"][randi() % 5])
		elif walk:
			dist = walk.wrap_dist(dist + pace * walk_dir * delta)
			var target := walk.sample(dist)
			var d := target - global_position
			global_position = global_position.move_toward(target, (pace + 2.0) * delta)
			face(d if d.length() > 0.3 else walk.tangent(dist) * walk_dir, delta)
			if not far:
				pose_move(pace, delta)
				if _phone_walker and vis.has_method("current_action") and vis.call("current_action") == "":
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
	if _phone:
		_phone.visible = false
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
	var target := walk.sample(dist)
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
	if _phone:
		_phone.visible = false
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
