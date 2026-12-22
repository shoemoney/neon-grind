extends "actor.gd"
## Pedestrian walking a sidewalk loop. Dives from the skater, cheers combos, sometimes drops cash.

enum { WALK, DIVE, CHEER }

var walk: Rail
var dist := 0.0
var walk_dir := 1.0
var pace := 1.3
var mode := WALK
var mode_t := 0.0
var dive_vel := Vector3.ZERO
var _lod_far := false


func _init() -> void:
	super()
	collision_mask = 0
	hp = 20.0
	max_hp = 20.0
	pace = randf_range(1.0, 1.7)


func think(_dt: float) -> void:
	var p := U.player_pos()
	var d := global_position.distance_to(p)
	var far := d > 55.0
	if far != _lod_far:
		_lod_far = far
		vis.visible = not far
		vis.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
	if far and walk:
		# out of sight: keep them on the loop without paying for movement
		U.place(self, walk.sample(dist))
	vis.set("update_rate", 1 if d < 18.0 else 3)
	if mode == WALK and d < 4.5:
		var v := U.player_vel()
		var to := global_position - p
		to.y = 0.0
		if v.length() > 4.0 and v.normalized().dot(to.normalized()) > 0.55:
			_dive(to, v)


func _dive(to: Vector3, v: Vector3) -> void:
	var side := Vector3(-v.z, 0, v.x).normalized()
	if side.dot(to) < 0.0:
		side = -side
	mode = DIVE
	mode_t = 0.0
	dive_vel = side * 5.5
	anim("fall")


func cheer() -> void:
	if mode == WALK and alive:
		mode = CHEER
		mode_t = 0.0
		anim("taunt")


func step(delta: float) -> void:
	if _lod_far:
		dist += pace * walk_dir * delta
		return
	mode_t += delta
	var p := U.player_pos()
	if mode == WALK:
		if walk:
			dist = walk.wrap_dist(dist + pace * walk_dir * delta)
			var target := walk.sample(dist)
			var d := target - global_position
			global_position = global_position.move_toward(target, (pace + 2.0) * delta)
			face(d if d.length() > 0.3 else walk.tangent(dist) * walk_dir, delta)
			pose_move(pace, delta)
		if global_position.distance_squared_to(p) < 0.55 and U.player_vel().length() > 3.0:
			_bumped()
	elif mode == DIVE:
		dive_vel = dive_vel.move_toward(Vector3.ZERO, 9.0 * delta)
		global_position += dive_vel * delta
		face(-dive_vel, delta)
		if mode_t > 1.6:
			mode = WALK
			recover()
	elif mode == CHEER:
		face(p - global_position, delta)
		if mode_t > 2.2:
			mode = WALK


func _bumped() -> void:
	mode = DIVE
	mode_t = 0.0
	dive_vel = U.player_vel() * 0.5
	dive_vel.y = 0.0
	anim("fall")
	U.sfx_at("hit", global_position, -8.0)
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
