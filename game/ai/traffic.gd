class_name Traffic
extends Node3D
## Cars on city.lanes that keep their distance, plus Nova cruisers that hunt the player.

const U := preload("ai_util.gd")
const CarT := preload("car.gd")
const ACCEL := 4.0
const BRAKE := 13.0
const FAR := 60.0 ## beyond this a driver thinks at FAR_STEP and coasts in between
const FAR_STEP := 1.0 / 30.0
const NEAR_STEP := 1.0 / 60.0 ## close by he thinks every other tick, half of the cars on each
const LESSON_GAP := 9.0 ## metres every driver keeps from him while he is being taught
const LESSON_AFTER := 10.0 ## seconds they still wait when it is over: he is standing between them
const SCAN := 0.1 ## how often each driver looks round for who might get in his way
const BEHIND := 14.0 ## metres behind the lens's plane, past the reach of his beams and his shadow, he is not drawn
const STEPPED := 45.0 ## beyond this a car placed at the physics' own steps looks the same

var cars: Array = [] ## all Car nodes, cruisers included
var car_count := 27
var _by_lane: Array = [] ## per lane: cars in driving order
var _lanes: Array = []
var _omni: Array[OmniLight3D] = []
var _light_t := 0.0
var _near: Array = []
var _obstacle_t := 0.0
var _spare: CarT ## a cruiser built and waiting out of sight
var _spare_t := 1.0
var _ticking := false
var _lesson := false ## a mission marked "safe" is running, or was a moment ago
var _lesson_t := 0.0
var _dismiss := false
var _on_lane: Array[Vector2] = [] ## per lane: where the skater is along it and how far off its centre


func _ready() -> void:
	add_to_group("traffic")
	process_priority = 60 # after the camera: what is behind it is decided for this very picture
	for i in 3:
		var l := OmniLight3D.new()
		l.omni_range = 5.5
		l.light_energy = 1.6
		l.distance_fade_enabled = true
		l.distance_fade_begin = 45.0
		l.visible = false
		add_child(l)
		_omni.append(l)


func populate() -> void:
	if not _lanes.is_empty() or G.city == null or car_count <= 0:
		return
	var v: Variant = G.city.get("lanes")
	if not v is Array or (v as Array).is_empty():
		return
	_lanes = v
	var total := 0.0
	for r: Rail in _lanes:
		total += r.length
	var types: Array[String] = ["car_muscle", "car_van", "car_muscle", "car_lux", "car_muscle", "car_van", "car_cop", "car_muscle", "car_lux", "car_van", "car_muscle"]
	var made := 0
	for li in _lanes.size():
		var r: Rail = _lanes[li]
		var n := mini(maxi(1, roundi(car_count * r.length / total)), int(r.length / 12.0))
		var list: Array = []
		var off := randf() * r.length
		for i in n:
			var c := _new_car(types[made % types.size()])
			made += 1
			c.lane = li
			c.number = made
			c.owed = NEAR_STEP * 0.5 * (made % 2) # half of them think on the odd ticks
			c.dist = fposmod(off + r.length * i / n, r.length)
			c.cruise = randf_range(9.0, 13.0)
			c.speed = c.cruise * 0.5
			c.set_pose(r.sample(c.dist), r.tangent(c.dist))
			c.reset_physics_interpolation()
			list.append(c)
		list.sort_custom(func(a: CarT, b: CarT) -> bool: return a.dist < b.dist)
		_by_lane.append(list)


func _new_car(type: String) -> CarT:
	var c := CarT.new()
	c.setup(type)
	add_child(c)
	cars.append(c)
	return c


## A cruiser takes a frame's worth of building, so one always stands ready.
func _stock_cruiser() -> void:
	_spare = CarT.new()
	_spare.setup("car_cop")
	add_child(_spare)
	_stow()


func _stow() -> void:
	_spare.visible = false
	_spare.collision_layer = 0
	_spare.remove_from_group("vehicles")
	_spare.global_position = Vector3(0, -300, 0)
	_spare_t = 2.0


func spawn_cop(pos: Vector3, facing: Vector3) -> CarT:
	if _spare == null:
		_stock_cruiser()
	var c := _spare
	_spare = null
	c.in_view(false, false)
	c.visible = true
	c.collision_layer = 2
	c.add_to_group("vehicles")
	cars.append(c)
	c.chasing = true
	c.speed = 0.0
	facing.y = 0.0
	c.set_pose(pos, facing.normalized())
	c.reset_physics_interpolation()
	return c


func cops() -> Array:
	return cars.filter(func(c: CarT) -> bool: return c.chasing and not c.wreck)


func dismiss_cops() -> void:
	if _ticking: # a cruiser has just run him down: the list is being walked right now
		_dismiss = true
		return
	for i in range(cars.size() - 1, -1, -1):
		var c: CarT = cars[i]
		if c.chasing:
			cars.remove_at(i)
			if _spare == null and not c.wreck and c.hits == 0:
				c.chasing = false
				_spare = c
				_stow()
			else:
				c.queue_free()


func _physics_process(delta: float) -> void:
	if _lanes.is_empty():
		populate()
	if _spare == null:
		_spare_t -= delta
		if _spare_t <= 0.0:
			_stock_cruiser()
	_obstacle_t -= delta
	if _obstacle_t <= 0.0:
		_obstacle_t = SCAN
		_lesson_t = LESSON_AFTER if _is_lesson() else maxf(0.0, _lesson_t - SCAN)
		_lesson = _lesson_t > 0.0
		_look_round()
		_find_on_lanes()
	var p := U.player_pos()
	for li in _by_lane.size():
		var list: Array = _by_lane[li]
		var rail: Rail = _lanes[li]
		for i in list.size():
			var c: CarT = list[i]
			var gap := INF
			if list.size() > 1:
				var lead: CarT = list[(i + 1) % list.size()]
				gap = fposmod(lead.dist - c.dist, rail.length) - c.half_length() - lead.half_length()
			c.owed += delta
			var off_ := _is_far(c, p) or c.unseen
			if c.owed < (FAR_STEP if off_ else NEAR_STEP) - 0.0005:
				# roll on along the nose; the next thought puts him exactly on the lane again
				if c.speed > 0.0 and not c.wreck:
					c.global_position += c.forward * c.speed * delta
				continue
			_drive(c, rail, gap, p, c.owed)
			c.animate(c.owed)
			c.owed = 0.0
	_ticking = true
	for i in range(cars.size() - 1, -1, -1):
		var c: CarT = cars[i]
		if c.chasing:
			_chase(c, U.quarry(), delta)
			if c.wreck and c.wreck_t > 6.0:
				cars.remove_at(i)
				c.queue_free()
				continue
		if c.wreck:
			c.wreck_t += delta
			# wrecks are cleared once nobody is looking
			if not c.chasing and c.wreck_t > 8.0 and c.global_position.distance_to(p) > 45.0:
				c.repair()
		if c.chasing:
			c.animate(delta)
			_check_player(c, p, delta)
		elif not _is_far(c, p):
			_check_player(c, p, delta)
	_ticking = false
	if _dismiss:
		_dismiss = false
		dismiss_cops()


## The first mission teaches him to stand on the board: nobody runs him over in it, wherever he rolls.
func _is_lesson() -> bool:
	var m := get_tree().get_first_node_in_group("missions")
	if m == null or str(m.get("active")) == "":
		return false
	var def: Variant = m.get("_def")
	return def is Dictionary and (def as Dictionary).get("safe", false)


func _is_far(c: CarT, p: Vector3) -> bool:
	return absf(c.global_position.x - p.x) > FAR or absf(c.global_position.z - p.z) > FAR


## Each driver's short list for the next tenth of a second: the people and the crossing cars he could meet by
## then. Comparing every car with everybody on every tick was most of what traffic cost.
func _look_round() -> void:
	var people: PackedVector3Array = []
	var crowd := get_tree().get_first_node_in_group("crowd")
	if crowd:
		for a: Node3D in crowd.get("actors"):
			if a.get("kind") != "drone":
				people.append(a.global_position)
	for c: CarT in cars:
		c.people.clear()
		c.others.clear()
		if c.wreck or c.chasing:
			continue
		var at := c.global_position
		var reach := _look(c) + 3.0
		for q in people:
			if absf(q.x - at.x) < reach and absf(q.z - at.z) < reach:
				c.people.append(q)
		for o: CarT in cars:
			if o != c and (o.lane != c.lane or o.chasing) and absf(o.global_position.x - at.x) < 17.0 and absf(o.global_position.z - at.z) < 17.0:
				c.others.append(o)


## How far ahead a driver at this speed has to look to stop in time.
func _look(c: CarT) -> float:
	return c.speed * c.speed / (2.0 * BRAKE) + c.half_length() + 7.0


## Where the skater stands on each lane, so drivers see him round a bend as well as dead ahead.
func _find_on_lanes() -> void:
	_on_lane.resize(_lanes.size())
	var p := U.player_pos()
	for i in _lanes.size():
		var c: Dictionary = (_lanes[i] as Rail).closest(p)
		var at: Vector3 = c.point
		var gap: float = c.gap
		_on_lane[i] = Vector2(c.dist, gap if absf(p.y - at.y) < 2.5 else INF)


## Distance along the car's nose to a point in its path, or INF.
func _ahead(c: CarT, at: Vector3, reach: float, half_w: float) -> float:
	var rel := at - c.global_position
	if absf(rel.y) > 2.5:
		return INF
	var along := rel.x * c.forward.x + rel.z * c.forward.z
	if along <= 0.0 or along > reach:
		return INF
	if absf(rel.x * c.forward.z - rel.z * c.forward.x) > half_w:
		return INF
	return along


func _drive(c: CarT, rail: Rail, gap: float, p: Vector3, delta: float) -> void:
	if c.wreck:
		return
	var desired := c.cruise * (1.6 if c.panic_t > 0.0 else 1.0)
	if gap < INF:
		desired = minf(desired, sqrt(2.0 * ACCEL * maxf(0.0, gap - 2.5)))
	var look := _look(c)
	var a := _ahead(c, p, look + 4.0, 2.0)
	var spot: Vector2 = _on_lane[c.lane] if c.lane >= 0 and c.lane < _on_lane.size() else Vector2(0, INF)
	if spot.y < 1.9:
		var along := fposmod(spot.x - c.dist, rail.length)
		if along < look + 4.0:
			a = minf(a, along)
	var dodge := 0.0
	if a < INF:
		desired = minf(desired, maxf(0.0, a - c.half_length() - 2.5) * 1.6)
		# lean out of his way as well as braking
		var side := (p - c.global_position).dot(Vector3(-c.forward.z, 0, c.forward.x))
		dodge = -0.9 if side > 0.0 else 0.9
		if c.horn_cool <= 0.0 and (c.speed > 4.0 or c.stuck_t > 1.2):
			c.horn_cool = 3.0
			c.flash_t = 0.6
			U.sfx_at("horn", c.global_position)
	if _lesson:
		var off := Vector3(p.x - c.global_position.x, 0, p.z - c.global_position.z)
		if off.dot(c.forward) > -c.half_length():
			desired = minf(desired, maxf(0.0, off.length() - c.half_length() - LESSON_GAP) * 1.2)
	c.swerve = move_toward(c.swerve, dodge, minf(c.speed, 4.0) * 0.35 * delta)
	var cx := c.global_position.x
	var cz := c.global_position.z
	for at in c.people:
		# cheap box reject before the function call: this pair count is the hot loop
		if absf(at.x - cx) > look or absf(at.z - cz) > look:
			continue
		var d := _ahead(c, at, look, 1.5)
		if d < INF:
			desired = minf(desired, maxf(0.0, d - c.half_length() - 1.5) * 1.6)
	# cars crossing from other loops; the lower number wins a stand-off
	c.ignore_t -= delta
	if c.ignore_t <= 0.0:
		for other: Variant in c.others:
			if not is_instance_valid(other):
				continue
			var o: CarT = other
			var op := o.global_position
			if absf(op.x - cx) > 13.0 or absf(op.z - cz) > 13.0:
				continue
			var d := _ahead(c, o.global_position, c.half_length() + o.half_length() + 4.0, 2.3)
			if d < INF:
				if _ahead(o, c.global_position, 12.0, 2.3) < INF and c.number < o.number:
					continue
				desired = minf(desired, maxf(0.0, d - c.half_length() - o.half_length() - 0.8) * 1.6)
	c.speed = move_toward(c.speed, desired, (BRAKE if desired < c.speed else ACCEL) * delta)
	c.stuck_t = c.stuck_t + delta if c.speed < 0.3 else 0.0
	if c.stuck_t > 6.0:
		c.ignore_t = 2.0
		c.stuck_t = 0.0
	var move := c.speed * delta
	if gap < INF:
		var room := maxf(0.0, gap - 0.6)
		if move > room:
			move = room
			c.speed = 0.0
	c.dist = rail.wrap_dist(c.dist + move)
	# the indicator comes on before the bend, as a driver's would
	var bend := c.forward.signed_angle_to(rail.tangent(rail.wrap_dist(c.dist + 14.0)) * Vector3(1, 0, 1), Vector3.UP)
	c.blink = 0 if absf(bend) < 0.2 else int(signf(bend))
	var front := rail.sample(c.dist + c.half_length() * 0.7)
	var back := rail.sample(c.dist - c.half_length() * 0.7)
	var f := front - back
	f.y = 0.0
	var nose := f.normalized() if f.length_squared() > 0.01 else c.forward
	c.set_pose(rail.sample(c.dist) + Vector3(-nose.z, 0, nose.x) * c.swerve, nose)


func _ray(from: Vector3, dir: Vector3, length: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * length, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return length
	var n: Vector3 = hit.normal
	if n.y > 0.7:
		return length
	var at: Vector3 = hit.position
	return from.distance_to(at)


## Steer straight at the skater, veering with feelers; back off when boxed in.
func _chase(c: CarT, p: Vector3, delta: float) -> void:
	if c.wreck:
		return
	var from := c.global_position + Vector3.UP * 0.7
	var want := p - c.global_position
	want.y = 0.0
	var d := want.length()
	want = want.normalized() if d > 0.1 else c.forward
	var reach := 6.0 + c.speed * 0.5
	var left := _ray(from, c.forward.rotated(Vector3.UP, 0.5), reach)
	var right := _ray(from, c.forward.rotated(Vector3.UP, -0.5), reach)
	var ahead := _ray(from, c.forward, reach)
	if left < reach or right < reach or ahead < reach:
		want = c.forward.rotated(Vector3.UP, 1.2 if left > right else -1.2)
	var target := clampf(d * 1.2, 8.0, 17.0) if not U.nova_lost else clampf(d - 6.0, 0.0, 9.0)
	for o: CarT in cars:
		if o != c and _ahead(c, o.global_position, c.half_length() + o.half_length() + 2.0, 2.0) < INF:
			target = minf(target, o.speed * 0.6)
			want = want.rotated(Vector3.UP, 0.7)
	if ahead < c.half_length() + 1.2 and c.reverse_t <= 0.0:
		c.reverse_t = 1.0
	if c.reverse_t > 0.0:
		c.reverse_t -= delta
		target = -5.0
		want = -want
	c.speed = move_toward(c.speed, target, (BRAKE if target < c.speed else 7.0) * delta)
	var turn := clampf(c.forward.signed_angle_to(want, Vector3.UP), -1.9 * delta, 1.9 * delta)
	var f := c.forward.rotated(Vector3.UP, turn)
	c.blink = 0
	var move := c.speed * delta
	if move > 0.0 and _ray(from, f, c.half_length() + move + 0.2) < c.half_length() + move + 0.2:
		move = 0.0
		c.speed = 0.0
	var np := c.global_position + f * move
	# not over the rim of The Cut, not off a terrace: a cruiser waits up on the street
	if move > 0.0 and U.ground_y(self, c.global_position + f * (c.half_length() + 0.6) + Vector3.UP * 0.5) < c.global_position.y - 1.0:
		np = c.global_position
		c.speed = 0.0
	np.y = lerpf(np.y, U.ground_y(self, np), 1.0 - exp(-10.0 * delta))
	c.set_pose(np, f)


## A fast meeting of skater and car launches the skater. Above the roof is safe (ollie onto it).
func _check_player(c: CarT, p: Vector3, delta: float) -> void:
	if c.wreck or c.hit_cool > 0.0 or _lesson and not c.chasing or not is_instance_valid(G.player):
		return
	if absf(p.x - c.global_position.x) > 7.0 or absf(p.z - c.global_position.z) > 7.0:
		return
	var rel := U.player_vel() - c.forward * c.speed
	if rel.length() < 7.0:
		return
	var h := p.y - c.global_position.y
	if h > c.size.y - 0.3 or h < -1.5:
		return
	var local := c.global_transform.affine_inverse() * (p + rel * maxf(delta, 0.03))
	if absf(local.x) > c.size.x * 0.5 + 0.4 or absf(local.z) > c.half_length() + 0.4:
		_near_miss(c, local, rel.length())
		return
	var away := p - c.global_position
	away.y = 0.0
	away = away.normalized()
	# only when they are closing on each other: a car pulling away is harmless
	if (-rel).dot(away) <= 0.0:
		return
	c.hit_cool = 1.5
	if not U.can_hurt():
		return
	var fling := c.forward * c.speed * 0.8 + away * 4.0 + Vector3.UP * 6.0
	if G.player.has_method("launch"):
		G.player.call("launch", fling)
	elif G.player.has_method("force_bail"):
		G.player.call("force_bail", "car")
	U.hurt(15.0, c.global_position, "heavy", "Nova Security" if c.chasing else "traffic")
	U.sfx_at("hit", c.global_position, 3.0, 0.7)
	Juice.shake(0.6)
	c.take_hit(0.0, rel, "player")


## A hand's width at speed: points, a whoosh and an angry driver.
func _near_miss(c: CarT, local: Vector3, closing: float) -> void:
	if closing < 12.0 or c.near_cool > 0.0 or U.player_vel().length() < 5.0:
		return
	if absf(local.x) > c.size.x * 0.5 + 1.5 or absf(local.z) > c.half_length() + 0.6:
		return
	c.near_cool = 3.0
	c.flash_t = 0.6
	U.trick("Near Miss", 300)
	U.sfx_at("horn", c.global_position, 0.0, 1.15)
	U.sfx_at("car_pass", c.global_position)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var at := cam.global_position if cam else U.player_pos()
	if cam:
		_put_away(at, -cam.global_basis.z, U.player_pos())
	_light_t -= delta
	if _light_t <= 0.0:
		_light_t = 0.3
		var list := cars.filter(func(c: CarT) -> bool: return not c.wreck)
		list.sort_custom(func(a: CarT, b: CarT) -> bool: return a.global_position.distance_squared_to(at) < b.global_position.distance_squared_to(at))
		_near = list.slice(0, _omni.size())
	for i in _omni.size():
		var on := i < _near.size() and is_instance_valid(_near[i])
		_omni[i].visible = on
		if on:
			var c: CarT = _near[i]
			_omni[i].light_color = CarT.TAIL[c.type]
			_omni[i].global_position = c.global_position - c.forward * (c.half_length() + 0.4) + Vector3.UP * 0.7
	if not _near.is_empty() and is_instance_valid(_near[0]):
		var c: CarT = _near[0]
		var near := clampf(1.0 - c.global_position.distance_to(at) / 25.0, 0.0, 1.0)
		U.loop("engine", near * 0.6, 0.6 + c.speed * 0.05)


## Cars the picture cannot show are not drawn. Never one close to him, whatever the lens does.
func _put_away(eye: Vector3, ahead: Vector3, p: Vector3) -> void:
	for c: CarT in cars:
		var to := c.global_position - eye
		var far := to.length_squared() > STEPPED * STEPPED
		var behind := to.dot(ahead) < -BEHIND and c.global_position.distance_squared_to(p) > 400.0
		c.in_view(behind, behind or far and c.global_position.distance_squared_to(p) > STEPPED * STEPPED)
