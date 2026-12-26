class_name Duet
extends Node
## Two people, one clock: a punch and the fall it causes, a throw, a dodge, an arrest. The clips are the bought pairs of
## tools/moves_import.py (DUETS there, kind "duet" in the index), so without assets/people_bought try_start() answers null
## and the caller fights as he did before.
##
##   var d := Duet.try_start(thug, other, ["punch", "throw"])     both in front of each other, about an arm apart
##   d.contact.connect(func(one, two, blow): ...)                the moment it lands (or misses: blow.hit false)
##   d.done.connect(func(result): ...)                            {ok, why, down, at, yaw, face_down}
##   Duet.busy(actor)                                             his legs and his brain are spoken for
##
## `one` and `two` are Humanoids, or actors that carry theirs as `vis`; whatever was given is what gets moved. Both are
## drawn to their marks in a quarter of a second, no further than DRAW_MOST each, and from then on the clip's own travel
## moves them, so nobody's body is ever away from where he is. It ends by itself when either is hit, told to do something
## else, dies, or finds no floor. A man left lying keeps the last pose and is `downed`: ragdoll_launch() or a get-up
## takes it from there.
##
## The skater is never moved. A hero who is being ridden (manual) can only finish somebody off ("finisher"): then the
## other one alone plays his half, from where the hero stands. There are no duets against the hero.

signal contact(one: Node3D, two: Node3D, blow: Dictionary)
signal done(result: Dictionary)

const DRAW := 0.25 ## seconds to the marks
const DRAW_MOST := 0.4 ## metres one of them may be drawn
const TURN_MOST := 1.22 ## radians either may look past the other
const LEVEL := 0.14 ## metres the floor may differ along the way
const TALLER := 0.22 ## metres between their heights
const ELBOW_ROOM := 0.6 ## nobody else this close to where they will be
## still water the floor rays take for floor: the pool in Chrome Heights (world/parks/heights.gd)
const WATER: Array[Rect2] = [Rect2(136, -119, 12, 14)]

static var _last: PackedStringArray = []

var name_ := "" ## which pair runs
var t := 0.0
var length := 0.0
var info: Dictionary = {}
var _who: Array[Node3D] = [null, null] ## what gets moved
var _body: Array[Humanoid] = [null, null]
var _clips: Array = [null, null]
var _paths: Array = [null, null] ## per frame, where his clip takes him from his mark, in his own space
var _mark: Array[Transform3D] = [Transform3D(), Transform3D()]
var _from: Array[Transform3D] = [Transform3D(), Transform3D()]
var _off: Array[Transform3D] = [Transform3D(), Transform3D()] ## body seen from the mover
var _play: Array[bool] = [true, true] ## false: the ridden hero, who is left alone
var _floor := 0.0
var _landed := false
var _over := false
var _lethal := false
var _frame := 0


static func busy(who: Node) -> bool:
	return who != null and who.has_meta("duet") and is_instance_valid(who.get_meta("duet"))


static func of(who: Node) -> Duet:
	return who.get_meta("duet") as Duet if busy(who) else null


static func _person(who: Node) -> Humanoid:
	return who as Humanoid if who is Humanoid else (who.get("vis") as Humanoid if who != null and "vis" in who else null)


## What he fights with, when the caller does not say: a board for the hero, a bat for whoever has something in his fist.
static func holds_of(h: Humanoid) -> String:
	if h.kind == "hero":
		return "board"
	return "bat" if h._holds[0] or h._holds[1] else ""


## The pairs for any of these tags that can be done with that in the hands. Tags: punch combo kick throw takedown
## finisher dodge baton arrest. No tags: every fight (arrests only when asked for).
static func pairs(kinds: Array = [], holds: String = "") -> PackedStringArray:
	var out := PackedStringArray()
	for id in Moves.ids():
		var a := Moves.about(id)
		if a.get("kind", "") != "duet" or a.role != "a" or not holds in a.holds:
			continue
		var tags: Array = a.tags
		if kinds.is_empty() and "arrest" in tags or not kinds.is_empty() and not kinds.any(func(k: String) -> bool: return k in tags):
			continue
		out.append(a.pair)
	return out


## Starts the pair that fits them best, or answers null. opts: "only" one pair by name, "holds" ("" "bat" "board" "gun"),
## "others" who must not be in the way (default: the group "npcs"), "manual" true: the caller calls step(), "lethal" true:
## the blow kills, so the other one being dead after it does not end it.
static func try_start(one: Node3D, two: Node3D, kinds: Array = [], opts: Dictionary = {}) -> Duet:
	if not Moves.ready() or one == null or two == null or one == two or busy(one) or busy(two):
		return null
	var a := _person(one)
	var b := _person(two)
	# never against the skater
	if a == null or b == null or not Moves.can(b) or b.kind in ["hero", "boss"] or not _alive(one) or not _alive(two) or not a.is_inside_tree():
		return null
	var ridden := a.manual
	if ridden and not (a.kind == "hero" and kinds.has("finisher")):
		return null
	if not ridden and (not Moves.can(a) or a.kind == "boss"):
		return null
	var holds: String = opts.get("holds", holds_of(a))
	if absf(tall(a) - tall(b)) > TALLER:
		return null
	var way := b.global_position - a.global_position
	if absf(way.y) > LEVEL:
		return null
	way.y = 0.0
	var apart := way.length()
	if apart < 0.05:
		return null
	way /= apart
	if _forward(b).angle_to(-way) > TURN_MOST or not ridden and _forward(a).angle_to(way) > TURN_MOST:
		return null
	var room := DRAW_MOST if ridden else DRAW_MOST * 2.0
	var fits: Array = []
	for n in pairs(kinds, holds):
		if opts.has("only") and n != str(opts.only):
			continue
		var want := _apart(Moves.about(n + "_a"), a, b)
		var out := absf(want - apart)
		if out <= room:
			fits.append([out + (1.0 if n in _last else 0.0), n, want])
	fits.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for f: Array in fits:
		var d := Duet.new()
		if d._set_up(one, two, f[1], f[2], way, apart, ridden, opts):
			_last.append(f[1])
			if _last.size() > 3:
				_last.remove_at(0)
			return d
		d.free()
	return null


static func tall(h: Humanoid) -> float:
	return h.height * h._build_scale.y * h.scale.y


## How far apart these two have to start: the doer's reach by his build, the rest by the other's.
static func _apart(about: Dictionary, a: Humanoid, b: Humanoid) -> float:
	var fore := float(about.fore)
	var miss := 0.08 if "dodge" in about.tags else 0.0 # air between a blow and the man who gets out of its way
	return fore * _long(a) + (float(about.reach) - fore) * _long(b) + miss


## What a metre of the clip's 1.8 m body comes to, forward, on this one.
static func _long(h: Humanoid) -> float:
	return h.height / 1.8 * h._build_scale.z * h.scale.z


static func _alive(who: Node) -> bool:
	return who.get("alive") != false


static func _forward(n: Node3D) -> Vector3:
	var f := -n.global_basis.z
	f.y = 0.0
	return f.normalized()


static func _yaw(way: Vector3) -> float:
	return atan2(-way.x, -way.z)


func _set_up(one: Node3D, two: Node3D, pair: String, want: float, way: Vector3, apart: float, ridden: bool, opts: Dictionary) -> bool:
	name_ = pair
	info = Moves.about(pair + "_a")
	_who = [one, two]
	_body = [_person(one), _person(two)]
	_play = [not ridden, true]
	_lethal = opts.get("lethal", false)
	# each gives half; a ridden hero gives nothing
	var mid := (_body[0].global_position + _body[1].global_position) * 0.5
	var first := _body[0].global_position if ridden else mid - way * want * 0.5
	for k in 2:
		var h := _body[k]
		var at := first if k == 0 else first + way * want
		at.y = h.global_position.y
		_mark[k] = Transform3D(Basis(Vector3.UP, _yaw(way if k == 0 else -way)), at)
		_from[k] = Transform3D(Basis(Vector3.UP, _yaw(_forward(h))), h.global_position)
		_off[k] = Transform3D(Basis(Vector3.UP, _yaw(_forward(_who[k]))), _who[k].global_position).affine_inverse() * _from[k]
		var id := pair + ("_a" if k == 0 else "_b")
		var made := Moves.clip(id, h.model_kind in Moves.BROAD)
		if made.is_empty():
			return false
		# the travel leaves the hips and goes to the man himself
		var own := made.duplicate()
		var hips: PackedVector3Array = (made.hips as PackedVector3Array).duplicate()
		var path := PackedVector3Array()
		path.resize(hips.size())
		for f in hips.size():
			path[f] = Vector3(hips[f].x, 0.0, hips[f].z) * h._build_scale * h.scale * (h.height / 1.8) # as humanoid.gd sizes hips
			hips[f] = Vector3(0.0, hips[f].y, 0.0)
		own.hips = hips
		_clips[k] = own
		_paths[k] = path
	length = Moves.length(pair + "_a")
	_floor = _body[1].global_position.y
	if not _clear(opts):
		return false
	for k in 2:
		if _play[k] and not Moves.play(_body[k], pair + ("_a" if k == 0 else "_b"), {"stay": true, "hero": true, "blend": 0.18, "at": 0.0}):
			if k == 1 and _play[0]:
				Moves.stop(_body[0], 0.2)
			return false
	for k in 2:
		if _play[k]:
			var h := _body[k]
			h._clip = _clips[k]
			h._clip_t = 0.0
			h._rate = 0.0 # the clock is ours
			# the clip's feet are settled and the man travels exactly as it does: planting them again would bend a kick
			h._spec.plant = false
			h._spec.rests = true
		_who[k].set_meta("duet", self)
	process_priority = -10 # before anybody is posed
	set_process(not opts.get("manual", false))
	_body[0].get_parent().add_child(self)
	return true


## Is the ground level and free wherever either of them will be?
func _clear(opts: Dictionary) -> bool:
	var space := _body[1].get_world_3d().direct_space_state
	var others: Array = opts.get("others", _body[1].get_tree().get_nodes_in_group("npcs"))
	for k in 2:
		var path: PackedVector3Array = _paths[k]
		var was := _mark[k].origin
		for f in range(0, path.size(), 6):
			var at := _mark[k] * path[f]
			if not _floor_at(space, at):
				return false
			for high: float in [0.5, 1.3]:
				var ray := PhysicsRayQueryParameters3D.create(was + Vector3.UP * high, at + (at - was).normalized() * 0.25 + Vector3.UP * high, 1)
				if at.distance_to(was) > 0.01 and not space.intersect_ray(ray).is_empty():
					return false
			was = at
			for o: Node3D in others:
				if is_instance_valid(o) and o != _who[0] and o != _who[1] and o != _body[0] and o != _body[1] and Vector2(o.global_position.x - at.x, o.global_position.z - at.z).length() < ELBOW_ROOM and absf(o.global_position.y - at.y) < 1.0:
					return false
	# and room for all of him where he comes to lie
	if info.ends_down:
		var path: PackedVector3Array = _paths[1]
		var at := _mark[1] * path[path.size() - 1]
		var head := at + Vector3.FORWARD.rotated(Vector3.UP, _yaw(_mark[1].basis * Vector3.FORWARD) + deg_to_rad(float(info.lies))) * 0.8
		if not _floor_at(space, head) or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, head + Vector3.UP * 0.3, 1)).is_empty():
			return false
	return true


func _floor_at(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	if at.y < 1.0:
		for pool in WATER:
			if pool.has_point(Vector2(at.x, at.z)):
				return false
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 0.6, 1))
	return not hit.is_empty() and absf((hit.position as Vector3).y - _floor) <= LEVEL


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	if _over:
		return
	var why := _wrong()
	if why != "":
		_finish(why)
		return
	var before := t
	t = minf(t + delta, length)
	for k in 2:
		if not _play[k]:
			continue
		var path: PackedVector3Array = _paths[k]
		var f := clampf(t * 30.0, 0.0, path.size() - 1.0)
		var i := mini(int(f), path.size() - 2)
		var at := _mark[k] * path[i].lerp(path[i + 1], f - i)
		var yaw := _yaw(_mark[k].basis * Vector3.FORWARD)
		var w := smoothstep(0.0, DRAW, t)
		if w < 1.0:
			at = _from[k].origin.lerp(at, w)
			yaw = lerp_angle(_yaw(_from[k].basis * Vector3.FORWARD), yaw, w)
		var body := Transform3D(Basis(Vector3.UP, yaw), at)
		var mover := body * _off[k].affine_inverse()
		_who[k].global_position = mover.origin
		_who[k].global_rotation = Vector3(0.0, _yaw(mover.basis * Vector3.FORWARD), 0.0)
		if Moves.playing(_body[k]) != "":
			_body[k]._clip_t = t
	var hit_at := float(info.at)
	if not _landed and t >= hit_at and before <= hit_at:
		_landed = true
		var way: Array = info.way
		contact.emit(_who[0], _who[1], {"pair": name_, "hit": not "dodge" in info.tags, "limb": info.limb, "tags": info.tags,
			"way": _mark[0].basis * Vector3(float(way[0]), float(way[1]), float(way[2])), "high": float(info.high), "down": info.ends_down})
		if _over: # the answer to the blow ended it
			return
	if info.ends_down and info.down != null and t >= float(info.down):
		_body[1].downed = true
	if t >= length:
		_finish("")


## Why it cannot go on, or "".
func _wrong() -> String:
	for k in 2:
		if not is_instance_valid(_who[k]) or not is_instance_valid(_body[k]) or not _body[k].is_inside_tree():
			return "gone"
		if not _alive(_who[k]) and not (k == 1 and _lethal and _landed):
			return "dead"
		var h := _body[k]
		if not _play[k]:
			continue
		if h.ragdolling or h.downed and not (k == 1 and _landed):
			return "knocked"
		var want := name_ + ("_a" if k == 0 else "_b")
		if t < length - 0.15 and Moves.playing(h) != want:
			return "interrupted" # a blow, or somebody else's order
	_frame += 1
	if _frame % 6 == 0:
		var space := _body[1].get_world_3d().direct_space_state
		for k in 2:
			if _play[k] and not _floor_at(space, _body[k].global_position):
				return "floor"
	return ""


## Over now: from outside when the caller needs one of them back.
func cancel(why: String = "cancelled") -> void:
	_finish(why)


func _finish(why: String) -> void:
	if _over:
		return
	_over = true
	var result := {"ok": why == "", "why": why, "pair": name_, "down": false, "at": Vector3.ZERO, "yaw": 0.0, "face_down": false}
	for k in 2:
		if is_instance_valid(_who[k]) and _who[k].has_meta("duet") and _who[k].get_meta("duet") == self:
			_who[k].remove_meta("duet")
	var two := _body[1]
	if is_instance_valid(two):
		var lying: bool = info.ends_down and _landed and (info.down == null or t >= float(info.down) - 0.3)
		result.down = lying
		result.at = two.global_position
		result.yaw = _yaw(_mark[1].basis * Vector3.FORWARD) + deg_to_rad(float(info.lies))
		result.face_down = info.face_down
		if lying:
			two.downed = true
			two._fell = "front" if info.face_down else "back" # which way up he has to get up from
		elif Moves.playing(two) == name_ + "_b":
			two._clip_t = minf(t, length)
			Moves.stop(two, 0.25)
	if _play[0] and is_instance_valid(_body[0]) and Moves.playing(_body[0]) == name_ + "_a":
		Moves.stop(_body[0], 0.3)
	done.emit(result)
	queue_free()


func _exit_tree() -> void:
	for k in 2:
		if is_instance_valid(_who[k]) and _who[k].has_meta("duet") and _who[k].get_meta("duet") == self:
			_who[k].remove_meta("duet")
