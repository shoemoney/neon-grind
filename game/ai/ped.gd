extends "actor.gd"
## Pedestrian walking a sidewalk loop. Dives from the skater, cheers combos, sometimes drops cash.

enum { WALK, DIVE, CHEER, FILM }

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

const HUES := [0.0, 0.11, 0.23, 0.36, 0.49, 0.62, 0.75, 0.88]
const CLOTHES := preload("shaders/clothes.gdshader")
static var _cloth: Dictionary = {}


func _init() -> void:
	super()
	collision_mask = 0
	hp = 20.0
	max_hp = 20.0
	pace = randf_range(1.0, 1.7)


func _ready() -> void:
	super()
	stature = randf_range(0.94, 1.06)
	vis.scale = Vector3.ONE * stature
	_phone_walker = randf() < 0.25
	dress(look_id if look_id >= 0 else randi() % HUES.size())


func dress(id: int) -> void:
	look_id = id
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
	if mode == WALK and d < 4.5:
		var v := U.player_vel()
		var to := global_position - p
		to.y = 0.0
		if v.length() > 4.0 and v.normalized().dot(to.normalized()) > 0.55:
			_dive(to, v)


## Step smartly out of the way: a dodge, never a fall.
func _dive(to: Vector3, v: Vector3) -> void:
	var side := Vector3(-v.z, 0, v.x).normalized()
	if side.dot(to) < 0.0:
		side = -side
	mode = DIVE
	mode_t = 0.0
	dive_vel = side * 4.2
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
		if global_position.distance_squared_to(p) < 0.55 and U.player_vel().length() > 3.0:
			_bumped()
	elif mode == DIVE:
		dive_vel = dive_vel.move_toward(Vector3.ZERO, 9.0 * delta)
		global_position += dive_vel * delta
		face(-dive_vel, delta)
		if mode_t > (2.3 if _knocked else 1.1):
			mode = WALK
			_knocked = false
	elif mode == CHEER:
		face(p - global_position, delta)
		if mode_t > 2.2:
			mode = WALK


## Something violent nearby: get out of there.
func flee(from: Vector3) -> void:
	if mode == DIVE or not alive:
		return
	var away := global_position - from
	away.y = 0.0
	mode = DIVE
	mode_t = 0.0
	dive_vel = away.normalized() * 4.5
	anim("dodge")


## Actually hit: goes over, rolls and gets back up.
func _bumped() -> void:
	if _knocked:
		return
	mode = DIVE
	mode_t = 0.0
	_knocked = true
	dive_vel = U.player_vel() * 0.5
	dive_vel.y = 0.0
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
