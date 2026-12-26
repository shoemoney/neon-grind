extends SkeletonModifier3D
## What a blow does to a body in the frame it lands, laid over whatever clip is playing: the trunk gives way along
## the blow at once, head and arms are late, then everything swings back. It is there on the first drawn frame, so the
## stop on impact holds the contact and not a man who has not noticed yet. Also puts a shield man's hand on his grip,
## both hands on a pipe, and the fist or the iron of whoever strikes on what he strikes (touch): the captured blow
## brings it near, two bones and the law of cosines do the last hand's breadth (as intro/limbs.gd does for the film).

const CATCH := 0.7 ## seconds in which a struck man's feet find their places again
const RISE := 0.03 ## seconds from standing to the full give: two frames
const LATE := 0.05 ## head and arms run this far behind the trunk
const BACK := 0.13 ## how fast he comes back from it
const BACK_UP := 0.22 ## and a man who keeps his feet, who has nothing else to show it with
const STEP := 0.11 ## seconds a catching step takes
const FULL := 0.75 ## radians of trunk at strength 1

const PALM := 0.085 ## from the wrist to the middle of a closed hand
const REACHING := 0.1 ## seconds before contact in which the blow is steered to its mark
const RESTING := 0.045 ## and how long it stays there: as long as the world holds its breath
const PIN_GONE := 0.09 ## and a man struck there is free of it this much later
const GIVEN := 0.14 ## metres the spot itself goes back with the blow: what the arm still has in it, and it keeps their chests apart
const LEAVING := 0.16

var hold: Node3D ## what the left hand holds on to
var rod: Node3D ## the pipe in his right hand
var both := false ## and the left belongs on it as well
var _both_w := 0.0
var carry := false ## nothing captured has his arms: he holds the pipe ready before him
var _carry_w := 0.0
var gaze := Vector3.INF ## where his head turns (the hero; the others have Humanoid.set_look)
var _gaze_w := 0.0
var _gaze_at := Vector3.ZERO
var gap := INF ## metres between what strikes and its mark in the frame of contact, for the tests
var _mark := Callable() ## -> Vector3, where the blow has to land; Vector3.INF calls it off
var _due := 0.0
var _went := 0.0
var _iron := 0.0 ## how far along the rod it lands; 0 = the fist
var _side := "R"
var _at := Vector3.ZERO
var _landed := false
var follow := 0.0 ## metres the fist goes on through after the contact, and the shoulder with it
var miss := Vector3.ZERO
var _catch_t := 10.0 ## since the blow that he has to keep his feet under
var _planted: Array[Vector3] = [Vector3.INF, Vector3.INF] ## in the world
var _step_from := Vector3.ZERO
var _step_at := -1.0 ## 0 to 1 while a foot is in the air
var _stepping := 0
var slack := Vector3.ZERO ## how far the grip is out of his reach: the shield comes to him by that much (gangster.gd)
## A blow that takes a man off his feet, laid over the fall (fold.gd) for its first half second: he is folded round the
## fist, hips driven back and legs trailing, then his feet fly up and he comes down on his back, and only then does the
## fall have him. One leg is kicked up and the foot of the other stays where the fall left it: with both off the floor he
## hangs there like a doll. Seconds since the blow and the pose; as (side, up, along), "along" being the way the blow travels:
## [seconds, hips up, hips belly, chest up, chest belly, head up, head belly, upper arm L, R, forearm L, R, thigh L, R, shin L, R,
## height of the hips over the floor as a share of standing, how far they are driven on in metres]
const OVER := [ ## he faced it: head, chest and hips are thrown back the way it travels, his feet leave and he comes down flat
	[0.0, [0,0.96,-0.28], [0,-0.28,-0.96], [0,0.6,0.8], [0,0.8,-0.6], [0,0.2,0.98], [0,0.98,-0.2], [-0.75,0.1,-0.65], [0.75,0.05,-0.65], [-0.45,0.6,-0.65], [0.45,0.5,-0.75], [-0.2,-0.85,-0.5], [0.2,-0.95,-0.3], [-0.15,-0.9,0.45], [0.15,-0.9,0.45], 1.0, 0.2],
	[0.09, [0,0.85,0.5], [0,0.5,-0.85], [0,0.57,0.82], [0,0.82,-0.57], [0,0.2,0.98], [0,0.98,-0.2], [-0.75,0.45,-0.45], [0.75,0.4,-0.5], [-0.45,0.85,-0.25], [0.45,0.8,-0.35], [-0.2,-0.3,-0.95], [0.2,-0.45,-0.9], [-0.15,-1,0.15], [0.15,-0.95,0.3], 1.14, 0.3],
	[0.21, [0,0.45,0.9], [0,0.9,-0.45], [0,0.55,0.83], [0,0.83,-0.55], [0,0.75,0.65], [0,0.65,-0.75], [-0.7,0.55,-0.45], [0.7,0.45,-0.55], [-0.4,0.85,-0.35], [0.4,0.75,-0.5], [-0.25,0.55,-0.8], [0.25,0.35,-0.94], [-0.2,-0.45,-0.89], [0.2,-0.75,-0.66], 0.62, 0.1],
	[0.33, [0,0.3,0.95], [0,0.95,-0.3], [0,0.35,0.94], [0,0.94,-0.35], [0,0.8,0.6], [0,0.6,-0.8], [-0.8,0.45,0.1], [0.8,0.35,0.2], [-0.5,0.8,0], [0.6,0.6,0.3], [-0.25,0.7,-0.7], [0.25,0.5,-0.85], [-0.2,0.1,-1], [0.2,-0.15,-1], 0.3, 0.0],
]
const AWAY := [ ## struck in the back or the side: the chest is left behind, then he dives
	[0.0, [0,0.97,-0.24], [0,0.24,0.97], [0,0.65,0.76], [0,-0.76,0.65], [0,0.3,0.95], [0,-0.95,0.3], [-0.6,0,-0.8], [0.6,0,-0.8], [-0.4,0.4,-0.8], [0.4,0.4,-0.8], [-0.2,-0.75,-0.65], [0.2,-0.85,-0.45], [-0.15,-1,-0.2], [0.15,-0.95,-0.3], 0.96, 0.2],
	[0.09, [0,0.9,-0.3], [0,0.3,0.95], [0,0.75,-0.65], [0,0.65,0.75], [0,0.55,-0.85], [0,0.85,0.55], [-0.7,0.1,-0.7], [0.7,0.1,-0.7], [-0.5,0.5,-0.7], [0.5,0.5,-0.7], [-0.2,-0.65,-0.75], [0.2,-0.75,-0.65], [-0.15,-0.8,-0.6], [0.15,-0.7,-0.7], 1.1, 0.25],
	[0.21, [0,0.45,0.9], [0,-0.9,0.45], [0,0.35,0.94], [0,-0.94,0.35], [0,0.7,0.7], [0,-0.7,0.7], [-0.75,0.2,0.6], [0.75,0.2,0.6], [-0.4,0.1,0.9], [0.4,0.1,0.9], [-0.25,-0.3,-0.9], [0.25,-0.15,-1], [-0.2,0.45,-0.9], [0.2,0.2,-1], 0.66, 0.1],
	[0.33, [0,0.15,1], [0,-1,0.15], [0,0.2,0.98], [0,-0.98,0.2], [0,0.6,0.8], [0,-0.8,0.6], [-0.65,-0.3,0.7], [0.65,-0.3,0.7], [-0.3,-0.3,0.9], [0.3,-0.3,0.9], [-0.25,-0.1,-1], [0.25,-0.05,-1], [-0.2,0.35,-0.95], [0.2,0.15,-1], 0.34, 0.0],
]
const HANDED := 0.46 ## seconds after which the fall has all of him
const TAKING := 0.3 ## and at which it starts to take him
var _air: Array = [] ## OVER or AWAY while it runs
var _air_t := 0.0
var _air_way := Vector3.BACK ## in the world
var _air_floor := 0.0
var _way := Vector3.FORWARD ## where the blow pushes, in the skeleton's space
var _hard := 0.0
var _fold := false ## doubled up round the board instead of rocked back
var _back := BACK
var _was := Vector3.INF ## where he stood a frame ago
var _going := Vector3.ZERO ## his speed over the floor, m/s
var _chop := false ## from above: the knees give
var _whip := false ## high and hard: head and shoulders snap away with it, the hips and legs come after
var _hook := 0.0 ## round the side: the trunk is wrung this way
var _twist := 0.0
var _t := 10.0
var _real := 1.0 ## seconds of the real clock since the blow: the head goes first, also while the world holds its breath
var _final := false ## the blow that takes him out: it lifts him higher and throws him further
var sway := false ## he waits his turn: weight from foot to foot, and never a shop dummy
var _sway_w := 0.0
var _sway_t := 0.0
var _pin := Vector3.INF ## in the skeleton's space: where a fist is on him, and stays while it rests
var _pin_bone := ""
var _pin_on := Vector3.ZERO ## the same spot, as that bone has it
var _pin_t := 0.0
var _sk: Skeleton3D
var _ids: Dictionary = {} ## bone name -> index, looked up once


static func on(vis: Node3D) -> SkeletonModifier3D:
	var sk: Variant = vis.get("skeleton") if vis else null
	if not sk is Skeleton3D:
		return null
	var r: SkeletonModifier3D = (sk as Skeleton3D).get_node_or_null("Recoil")
	if r == null:
		r = (load("res://ai/recoil.gd") as GDScript).new()
		r.name = "Recoil"
		(sk as Skeleton3D).add_child(r)
		r.active = false
		if "joints" in vis:
			r.set("_dress_joints", vis.get("joints"))
		(sk as Skeleton3D).skeleton_updated.connect(Callable(r, "_keep"))
	return r


## A skeleton only shows the pose with all its layers while it is being updated; outside it gives the clip alone, and a fist
## led to that would stop 10 to 20 cm in front of a man who has already given way. So what is drawn is kept while somebody aims at him.
func pose(bone: String) -> Variant:
	_asked = Engine.get_process_frames()
	return _drawn.get(bone) if _asked - _kept <= 2 else null


func _keep() -> void:
	var now := Engine.get_process_frames()
	if now - _asked > 4:
		return
	_kept = now
	var sk := get_skeleton()
	for bone: String in ["hips", "chest", "head", "shin.L"]:
		var i := sk.find_bone(bone)
		if i >= 0:
			_drawn[bone] = sk.get_bone_global_pose(i)


var _drawn := {}
var _kept := -100
var _asked := -100


## `push`: the way the blow travels, in the world. 0.4 is a start, 1 the full swing of a board.
func strike(push: Vector3, strength: float, fold: bool, how: String = "", side: float = 0.0) -> void:
	var sk := get_skeleton()
	push.y = 0.0
	if sk == null or push.length_squared() < 0.0001:
		return
	if _t < 0.25 and strength < _hard * 0.7:
		return # a start does not wipe out the blow he is still feeling
	_way = (sk.global_basis.orthonormalized().inverse() * push.normalized()).normalized()
	_hard = strength
	_fold = fold
	_twist = 1.0 if _way.x > 0.0 else -1.0
	_chop = how == "chop"
	_whip = how == "whip"
	_hook = side if how == "hook" else 0.0
	_back = BACK
	_t = 0.0
	_real = 0.0
	active = true


## A fist is on him at `at` (given in the world), at this bone: he gives way round it. Head, chest and arms go where the blow
## sends them, and the spot itself stays under the fist until that leaves, or he would be drawn a hand short of it.
## Before he has moved: `at` is read against the pose he is drawn in now.
func pin(at: Vector3, bone: String) -> void:
	var sk := get_skeleton()
	if sk == null or sk.find_bone(bone) < 0 or not at.is_finite():
		return
	var drawn: Variant = pose(bone)
	var had: Transform3D = drawn if drawn is Transform3D else sk.get_bone_global_pose(sk.find_bone(bone))
	_pin = space(sk).affine_inverse() * at # in his own space: the squash and his turning take him and the spot together
	_pin_on = had.affine_inverse() * _pin
	_pin += _way * GIVEN
	_pin_bone = bone
	_pin_t = 0.0
	active = true


## Off his feet (see OVER). `push`: the way the blow travels, in the world. After Fold.on: it is laid over the fall.
func launch(push: Vector3, floor_: float, final := false) -> void:
	var sk := get_skeleton()
	push.y = 0.0
	if sk == null or push.length_squared() < 0.0001:
		return
	_air_way = push.normalized()
	var facing := (-sk.global_basis.z * Vector3(1, 0, 1)).normalized()
	_air = OVER if facing.dot(_air_way) < -0.35 else AWAY
	_air_t = 0.0
	_real = 0.0
	_final = final
	_air_floor = floor_
	_catch_t = 10.0
	_mark = Callable()
	sk.move_child(self, -1) # over the fall, not under it
	active = true


func launched() -> bool:
	return not _air.is_empty()


## He was hit and stays up: his feet hold the floor, and step after him one at a time.
func catch_feet() -> void:
	_catch_t = 0.0
	_back = BACK_UP
	_was = Vector3.INF
	_going = Vector3.ZERO
	_planted = [Vector3.INF, Vector3.INF]
	_step_at = -1.0
	active = true


func clear() -> void:
	_catch_t = 10.0
	_t = 10.0
	_pin = Vector3.INF
	_air = []
	_mark = Callable()
	active = hold != null


## The blow he has begun is to land on `mark` in `due` seconds: with the fist of that side, or `iron` metres along the rod.
func touch(side: String, due: float, mark: Callable, iron: float = 0.0) -> void:
	_side = side
	_due = due
	_mark = mark
	_iron = iron
	_went = 0.0
	_landed = false
	miss = Vector3.ZERO
	gap = INF
	active = true


## Now: the game has counted the blow in this very tick.
func land() -> void:
	if _mark.is_valid():
		_went = _due # not later either: he rests on him from the contact on


## Missed, parried or knocked over: his arm is his own again.
func let_go() -> void:
	if _mark.is_valid() and _went < _due + RESTING:
		_went = _due + RESTING
		_landed = true


func striking() -> bool:
	return _mark.is_valid()


## How far he has given way, 0 to 1, `late` seconds behind the blow. Swings a little past upright on the way back.
func give(late: float = 0.0) -> float:
	var t := _t - late
	if t < 0.0:
		return 0.0
	if t < RISE: # nearly all of it in the frame it lands: that is the picture the stop holds. (Not from above: the fist
		var first := 0.6 if _chop else 0.85 # is on him a moment before he has given way to it)
		return first + (1.0 - first) * t / RISE if late == 0.0 else t / RISE
	t = (t - RISE) / _back
	return exp(-t) * cos(t * 0.9)


func _process_modification_with_delta(delta: float) -> void:
	_sk = get_skeleton()
	if _sk == null or _bone("hips") < 0:
		return
	_real += _step(delta)
	_sway_w = move_toward(_sway_w, 1.0 if sway and _t >= 1.0 and _air.is_empty() and _catch_t >= CATCH else 0.0, delta * 4.0)
	if _sway_w > 0.0:
		_shift(delta)
	if not _air.is_empty():
		_fly(delta)
	if _t < 1.0:
		if _air.is_empty(): # off his feet the recoil is in the pose itself
			_bend()
		_t += delta
	var fall := _sk.get_node_or_null("Fold") as SkeletonModifier3D
	if _pin.is_finite() and not (fall and fall.active and fall.get_index() > get_index()):
		hold_pin(delta) # (a fall that is laid over this does it itself, after it has placed him)
	if _catch_t < CATCH:
		_feet(delta)
	if gaze.is_finite() or _gaze_w > 0.0:
		_look(delta)
	if _mark.is_valid():
		_land(delta)
	if hold and is_instance_valid(hold) and hold.is_inside_tree():
		_grip()
	_carry_w = move_toward(_carry_w, 1.0 if carry and not _mark.is_valid() else 0.0, delta * 8.0)
	_both_w = move_toward(_both_w, 1.0 if both and is_instance_valid(rod) and rod.is_inside_tree() else 0.0, delta * 9.0)
	if _both_w > 0.0:
		_second_hand()
	if _dress_joints != null:
		_dress_joints.call("apply", _sk)
	if _t >= 1.0 and _air.is_empty() and _catch_t >= CATCH and hold == null and not both and _both_w <= 0.0 and not _mark.is_valid() and _gaze_w <= 0.0 and not gaze.is_finite() and not sway and _sway_w <= 0.0 and not _pin.is_finite():
		active = false


var _dress_joints: Object ## the bones that keep the hero's elbows round (Humanoid.joints)


## Everything drawn stands between two ticks: a blow measured at the tick would miss by a hand at speed.
static func space(n: Node3D) -> Transform3D:
	return n.get_global_transform_interpolated() if n.is_inside_tree() else n.transform


## Seconds of the real clock in this frame. No more than a frame's worth at once: the frame in which the world is told
## to hold its breath still carries a step of full speed, and divided by the hold it came to half a second.
static func _step(delta: float) -> float:
	return minf(delta / clampf(Engine.time_scale, 0.04, 1.0), 0.02)


## The last word on where his hips are, for as long as the fist rests: recoil's own, or fold.gd's when it is laid over.
func hold_pin(delta: float) -> void:
	if not _pin.is_finite():
		return
	_sk = get_skeleton()
	var bone := _bone(_pin_bone)
	var w := 1.0 - smoothstep(RESTING, RESTING + PIN_GONE, _pin_t)
	_pin_t += minf(delta, 0.02)
	if w <= 0.0 or bone < 0:
		_pin = Vector3.INF
		return
	_move(_bone("hips"), (_pin - _sk.get_bone_global_pose(bone) * _pin_on) * w)


## A planted foot stays where it is until the body has left it a stride behind; then it is picked up and put down again,
## and only one at a time. At the end both are handed back to the clip.
func _feet(delta: float) -> void:
	_catch_t += delta
	var fold := _sk.get_node_or_null("Fold") as SkeletonModifier3D
	if fold and fold.active: # off his feet after all
		_catch_t = CATCH
		return
	var here := _sk.global_transform
	var back := here.affine_inverse()
	var up := (back.basis * Vector3.UP).normalized()
	var w := 1.0 - smoothstep(CATCH - 0.18, CATCH, _catch_t)
	var sag := 0.16 * sin(clampf(_catch_t / 0.5, 0.0, 1.0) * PI) # the knees take it
	if _was.is_finite() and delta > 0.0001:
		_going = _going.lerp(((here.origin - _was) * Vector3(1, 0, 1) / delta).limit_length(9.0), 0.5)
	_was = here.origin
	_move(_bone("hips"), Vector3.DOWN * sag * w)
	var homes: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	var far := -1
	var most := 0.24
	for i in 2:
		var c := _bone("foot." + ["L", "R"][i])
		if c < 0:
			return
		homes[i] = here * (_sk.get_bone_global_pose(c).origin + up * sag * w)
		if not _planted[i].is_finite():
			_planted[i] = homes[i]
		_planted[i].y = homes[i].y
		var off := _planted[i].distance_to(homes[i])
		if off > most:
			most = off
			far = i
	if _step_at < 0.0 and far >= 0:
		_stepping = far
		_step_from = _planted[far]
		_step_at = 0.0
	if _step_at >= 0.0:
		_step_at = minf(1.0, _step_at + delta / STEP)
		# he puts it down ahead of where he is going, or he would be dragged off it again at once
		var there := homes[_stepping] + (_going * STEP).limit_length(0.45) * _step_at
		_planted[_stepping] = _step_from.lerp(there, smoothstep(0.0, 1.0, _step_at))
	for i in 2:
		var side: String = ["L", "R"][i]
		var a := _bone("thigh." + side)
		var b := _bone("shin." + side)
		var c := _bone("foot." + side)
		var goal := back * _planted[i]
		if i == _stepping and _step_at >= 0.0:
			goal += up * 0.19 * sin(_step_at * PI)
		var l1 := _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)
		var l2 := _sk.get_bone_global_rest(b).origin.distance_to(_sk.get_bone_global_rest(c).origin)
		var was := _sk.get_bone_global_pose(c).basis
		_arm(a, b, c, goal, Vector3(0, 0, -1), l1, l2, w)
		_set_global(c, was)
	if _step_at >= 1.0:
		_step_at = -1.0


func _fly(delta: float) -> void:
	var w := 1.0 - smoothstep(TAKING, HANDED, _air_t)
	var here := _sk.global_transform
	var back := here.affine_inverse()
	var up := (back.basis * Vector3.UP).normalized()
	var ahead := (back.basis * _air_way).slide(up).normalized()
	var to := Basis(ahead.cross(up), up, ahead)
	var i := 0
	while i < _air.size() - 2 and float(_air[i + 1][0]) <= _air_t:
		i += 1
	var a: Array = _air[i]
	var b: Array = _air[i + 1]
	var u := clampf((_air_t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	var d: Array[Vector3] = []
	for k in range(1, 15):
		var from := Vector3(a[k][0], a[k][1], a[k][2]).normalized()
		d.append((to * from.slerp(Vector3(b[k][0], b[k][1], b[k][2]).normalized(), u)).normalized())
	var hips := _bone("hips")
	var tall := _sk.get_bone_global_rest(hips).origin.y
	var floor_ := (back * Vector3(here.origin.x, _air_floor, here.origin.z)).dot(up)
	var at := _sk.get_bone_global_pose(hips).origin
	var high := 1.14 if _final and _air_t < 0.26 else 1.0 # the last one takes him clean off the street
	var want := at.slide(up) + up * (floor_ + tall * lerpf(a[15], b[15], u) * high) + ahead * lerpf(a[16], b[16], u)
	# where the fall has the foot he keeps, before the hips go anywhere
	var kept := "R" if int(get_instance_id() >> 4) % 2 == 0 else "L"
	var free := "L" if kept == "R" else "R"
	var thigh := _bone("thigh." + kept)
	var shin := _bone("shin." + kept)
	var foot := _bone("foot." + kept)
	var stays := _sk.get_bone_global_pose(foot).origin
	var flat := _sk.get_bone_global_pose(foot).basis
	var trunk := w * _first(1)
	var low := w * _first(2)
	_move(hips, (want - at) * low)
	_lay(hips, _frame(d[0], d[1]), low)
	var chest := _frame(d[2], d[3])
	_lay(_bone("spine"), Basis(_frame(d[0], d[1]).get_rotation_quaternion().slerp(chest.get_rotation_quaternion(), 0.55)), trunk)
	_lay(_bone("chest"), chest, trunk)
	var head := _frame(d[4], d[5])
	_lay(_bone("neck"), Basis(chest.get_rotation_quaternion().slerp(head.get_rotation_quaternion(), 0.5)), w)
	_lay(_bone("head"), head, w)
	for limb: Array in [["upper_arm.L", "forearm.L", 6], ["upper_arm.R", "forearm.R", 7], ["forearm.L", "hand.L", 8], ["forearm.R", "hand.R", 9],
			["thigh." + free, "shin." + free, 10], ["shin." + free, "foot." + free, 12]]:
		var one := _bone(limb[0])
		var end := _bone(limb[1])
		if one < 0 or end < 0:
			continue
		var from := _sk.get_bone_global_pose(one).origin
		var line: Vector3 = d[int(limb[2])]
		# nothing through the floor
		var length := _sk.get_bone_global_pose(end).origin.distance_to(from)
		var least := clampf((floor_ + 0.08 - from.dot(up)) / maxf(length, 0.01), -1.0, 0.98)
		if line.dot(up) < least:
			line = line.slide(up).normalized() * sqrt(1.0 - least * least) + up * least
		_swivel(one, _sk.get_bone_global_pose(end).origin - from, line, w)
	var l1 := _sk.get_bone_global_rest(thigh).origin.distance_to(_sk.get_bone_global_rest(shin).origin)
	var l2 := _sk.get_bone_global_rest(shin).origin.distance_to(_sk.get_bone_global_rest(foot).origin)
	var hip := _sk.get_bone_global_pose(thigh).origin
	# never a straight leg under an arched back: the two make a plank
	_arm(thigh, shin, foot, hip + (stays - hip).limit_length((l1 + l2) * 0.93), Vector3(0, 0, -1), l1, l2, w)
	_set_global(foot, flat)
	_air_t += delta
	if _air_t >= HANDED:
		_air = []


static func _frame(y: Vector3, belly: Vector3) -> Basis:
	var f := belly - y * belly.dot(y)
	if f.length() < 0.05:
		f = y.cross(Vector3.RIGHT)
	var z := -f.normalized()
	return Basis(y.cross(z).normalized(), y.normalized(), z)


## `model`: how far the bone is turned from the way it stands at rest.
func _lay(bone: int, model: Basis, w: float) -> void:
	if bone < 0 or w <= 0.0:
		return
	var rest := _sk.get_bone_global_rest(bone).basis.orthonormalized()
	var now := _sk.get_bone_global_pose(bone).basis.orthonormalized() * rest.inverse()
	_set_global(bone, Basis(now.get_rotation_quaternion().slerp(model.get_rotation_quaternion(), w)) * rest)


## The arm is led to its mark, the trunk goes with it when the arm alone is too short.
func _land(delta: float) -> void:
	_went += delta
	var leaving := LEAVING + follow * 0.2
	var w := smoothstep(_due - REACHING, _due - 0.008, _went) * (1.0 - smoothstep(_due + RESTING + follow * 0.2, _due + RESTING + leaving, _went))
	if _went > _due + RESTING + leaving:
		_mark = Callable()
		return
	# the shoulder is drawn back first, and after the contact goes on through him
	var wound := sin(clampf(_went / maxf(_due * 0.8, 0.01), 0.0, 1.0) * PI) if _went < _due else 0.0
	var through := smoothstep(_due + RESTING * 0.6, _due + RESTING + 0.07, _went) # after the hold, not in it * (1.0 - smoothstep(_due + RESTING + 0.12, _due + RESTING + leaving, _went))
	var twist := (wound * 0.55 - through * follow * 1.4) * (1.0 if _side == "L" else -1.0) * minf(1.0, follow * 3.0)
	if absf(twist) > 0.001:
		_turn("spine", Vector3.UP, twist * 0.4)
		_turn("chest", Vector3.UP, twist * 0.6)
		_turn("neck", Vector3.UP, -twist * 0.6)
	if w <= 0.001:
		return
	var here := space(_sk)
	if _went <= _due + RESTING:
		var p: Vector3 = _mark.call()
		if not p.is_finite():
			_mark = Callable()
			return
		_at = here.affine_inverse() * p
	var a := _bone("upper_arm." + _side)
	var b := _bone("forearm." + _side)
	var c := _bone("hand." + _side)
	if a < 0 or b < 0 or c < 0:
		return
	var l1 := _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)
	var l2 := _sk.get_bone_global_rest(b).origin.distance_to(_sk.get_bone_global_rest(c).origin) + PALM
	var root := _sk.get_bone_global_pose(a).origin
	var iron := _iron > 0.0 and is_instance_valid(rod)
	var aim := _at + ((_at - root) * Vector3(1, 0, 1)).normalized() * follow * through
	# with a pipe the hand goes where the iron, laid out along the blow, ends on the mark
	var line := (aim - root).normalized()
	var goal := aim - line * _iron if iron else aim
	var short := goal.distance_to(root) - (l1 + l2) * 0.985
	if short > 0.0:
		# first the shoulder goes round to where the arm has to go, then he leans after it
		var off := root - _sk.get_bone_global_pose(_bone("chest")).origin
		var round_ := clampf(Vector3(off.x, 0, off.z).signed_angle_to(Vector3(_at.x, 0, _at.z), Vector3.UP), -1.25, 1.25) * minf(1.0, short * 4.0) * smoothstep(0.45, 0.65, Vector2(_at.x, _at.z).length()) * w
		_turn("hips", Vector3.UP, round_ * 0.25)
		_turn("spine", Vector3.UP, round_ * 0.4)
		_turn("chest", Vector3.UP, round_ * 0.45)
		_turn("neck", Vector3.UP, -round_ * 0.5)
		root = _sk.get_bone_global_pose(a).origin
		line = (aim - root).normalized()
		goal = aim - line * _iron if iron else aim
		short = maxf(0.0, goal.distance_to(root) - (l1 + l2) * 0.985)
	var later := 0.0 # what the rest of the lean will still bring
	if short > 0.0:
		later = minf(short / 0.4, 0.8) * (1.0 - w) * 0.3 * Vector2(line.x, line.z).length()
		var flat := Vector3(line.x, 0, line.z).normalized()
		var lean := minf(short / 0.4, 0.8) * w
		_turn("spine", Vector3.UP.cross(flat).normalized(), lean * 0.55)
		_turn("chest", Vector3.UP.cross(flat).normalized(), lean * 0.6)
		root = _sk.get_bone_global_pose(a).origin
		line = (aim - root).normalized()
		goal = aim - line * _iron if iron else aim
	# what is still missing when all of him has gone as far as it goes (combat.gd brings his man that much nearer)
	miss = here.basis * (line * maxf(0.0, goal.distance_to(root) - (l1 + l2) * 0.99 - later)) if _went < _due else miss
	_arm(a, b, c, goal, Vector3(0.75 if _side == "R" else -0.75, -0.7, 0.35), l1, l2, w)
	if iron:
		_swing_rod(c, (_at - _palm(b, c)).normalized(), w)
	if not _landed and _went >= _due:
		_landed = true
		gap = (_palm(b, c) + (_rod_way(c) * _iron if iron else Vector3.ZERO)).distance_to(_at) * here.basis.get_scale().y


func _palm(b: int, c: int) -> Vector3:
	var hand := _sk.get_bone_global_pose(c).origin
	return hand + (hand - _sk.get_bone_global_pose(b).origin).normalized() * PALM


## Which way the rod points from his hand (Gear hangs it along -y of the model at rest).
func _rod_way(c: int) -> Vector3:
	return (_sk.get_bone_global_pose(c).basis.orthonormalized() * _sk.get_bone_global_rest(c).basis.orthonormalized().inverse() * Vector3.DOWN).normalized()


func _swing_rod(c: int, way: Vector3, w: float) -> void:
	var now := _rod_way(c)
	_set_global(c, Basis(Quaternion.IDENTITY.slerp(Quaternion(now, way), w)) * _sk.get_bone_global_pose(c).basis.orthonormalized())


## Two bones: the middle of the hand to `goal`, the elbow toward `pole`.
func _arm(a: int, b: int, c: int, goal: Vector3, pole: Vector3, l1: float, l2: float, w: float) -> void:
	var root := _sk.get_bone_global_pose(a).origin
	var to := goal - root
	var d := clampf(to.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.995)
	var dir := to.normalized()
	var side := (pole - dir * pole.dot(dir)).normalized()
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var elbow := dir * along + side * sqrt(maxf(0.0, l1 * l1 - along * along))
	_swivel(a, _sk.get_bone_global_pose(b).origin - root, elbow, w)
	var from := _sk.get_bone_global_pose(b).origin
	_swivel(b, _sk.get_bone_global_pose(c).origin - from, root + dir * d - from, w)


func _swivel(bone: int, now: Vector3, want: Vector3, w: float) -> void:
	if now.length_squared() < 0.000001 or want.length_squared() < 0.000001:
		return
	var by := Quaternion(now.normalized(), want.normalized())
	_set_global(bone, Basis(Quaternion.IDENTITY.slerp(by, w)) * _sk.get_bone_global_pose(bone).basis.orthonormalized())


## The left hand closes on the rod a hand's breadth above the right one, where he can reach it.
func _second_hand() -> void:
	var a := _bone("upper_arm.L")
	var b := _bone("forearm.L")
	var c := _bone("hand.L")
	var r := _bone("hand.R")
	if a < 0 or b < 0 or c < 0 or r < 0:
		return
	var l1 := _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)
	var l2 := _sk.get_bone_global_rest(b).origin.distance_to(_sk.get_bone_global_rest(c).origin) + PALM
	if _carry_w > 0.001:
		# before him, iron up over the right shoulder: a run or a step swings his trunk, and the pipe with it
		var chest := _bone("chest")
		var trunk := _sk.get_bone_global_pose(chest).basis.orthonormalized() * _sk.get_bone_global_rest(chest).basis.orthonormalized().inverse()
		var tall := _sk.get_bone_global_rest(_bone("head")).origin.y / 1.63
		var ra := _bone("upper_arm.R")
		var rb := _bone("forearm.R")
		var r1 := _sk.get_bone_global_rest(ra).origin.distance_to(_sk.get_bone_global_rest(rb).origin)
		var r2 := _sk.get_bone_global_rest(rb).origin.distance_to(_sk.get_bone_global_rest(r).origin) + PALM
		var hand := _sk.get_bone_global_pose(ra).origin + trunk * (Vector3(-0.09, -0.27, -0.3) * tall)
		_arm(ra, rb, r, hand, Vector3(0.8, -0.7, 0.3), r1, r2, _both_w * _carry_w)
		_swing_rod(r, (trunk * Vector3(0.12, 0.9, -0.42)).normalized(), _both_w * _carry_w)
	# iron up: the free hand closes under the other one, else beyond it
	var grip := _palm(_bone("forearm.R"), r) + _rod_way(r) * (0.12 if _carry_w < 0.5 else -0.12)
	_arm(a, b, c, grip, Vector3(-0.7, -0.8, 0.2), l1, l2, _both_w)


## He keeps his eyes on whoever he is about to hit, or whoever is about to hit him.
func _look(delta: float) -> void:
	if gaze.is_finite():
		_gaze_at = gaze
	_gaze_w = move_toward(_gaze_w, 1.0 if gaze.is_finite() else 0.0, delta * 7.0)
	var head := _bone("head")
	if head < 0:
		return
	var to := (space(_sk).affine_inverse() * _gaze_at - _sk.get_bone_global_pose(head).origin).normalized()
	var now := (_sk.get_bone_global_pose(head).basis.orthonormalized() * _sk.get_bone_global_rest(head).basis.orthonormalized().inverse() * Vector3.FORWARD).normalized()
	var axis := now.cross(to)
	if axis.length() < 0.01:
		return
	var angle := minf(now.angle_to(to), 1.1) * smoothstep(0.0, 1.0, _gaze_w)
	_turn("neck", axis.normalized(), angle * 0.4)
	_turn("head", axis.normalized(), angle * 0.6)


func _bend() -> void:
	var a := FULL * _hard
	var now := give() * a
	var late := give(LATE) * a
	# turning about this axis tips a standing man the way he is pushed
	var axis := Vector3.UP.cross(_way).normalized()
	if _back > BACK and not _chop and not _whip: # he stays up: a jab, and it has to be seen from across the yard
		_jab(axis)
		return
	if _hook != 0.0: # head first, the shoulders after it, the hips last
		_turn("hips", Vector3.UP, _hook * late * 0.4)
		_turn("spine", Vector3.UP, _hook * now * 0.5)
		_turn("chest", Vector3.UP, _hook * now * 0.9)
		_turn("head", Vector3.UP, _hook * now * 0.5)
		for s: String in [".L", ".R"]:
			_turn("upper_arm" + s, _way, -_hook * late * 0.9)
	if _chop:
		var drop := 0.18 * _hard * (0.3 * give() + 0.7 * give(LATE)) # the fist is on him first, then his knees go
		var knee := acos(clampf(1.0 - drop / 0.85, -1.0, 1.0))
		_move(_bone("hips"), Vector3.DOWN * drop)
		for s: String in [".L", ".R"]:
			_turn("thigh" + s, Vector3.RIGHT, knee)
			_turn("shin" + s, Vector3.RIGHT, -knee * 2.0)
		_turn("spine", Vector3.RIGHT, -late * 0.6)
		_turn("chest", Vector3.RIGHT, -now * 0.4)
		_turn("neck", Vector3.RIGHT, -late * 0.6)
		for s: String in [".L", ".R"]:
			_turn("upper_arm" + s, Vector3.BACK, (late if s == ".R" else -late) * 0.9)
	elif _whip:
		var after := (0.15 * give() + 0.85 * give(LATE)) * 0.24 * _hard
		_move(_bone("hips"), _way * after + Vector3.DOWN * after * 0.35)
		for s: String in [".L", ".R"]:
			_turn("thigh" + s, axis, after / 0.85)
		_turn("spine", axis, now * 0.4)
		_turn("chest", axis, now * 0.75)
		_turn("chest", Vector3.UP, _twist * now * 0.6)
		_turn("neck", axis, now * 0.5)
		_turn("head", axis, now * 0.7)
		_turn("head", Vector3.UP, _twist * now * 0.5)
		for s: String in [".L", ".R"]: # the arms stay where they were and are dragged along
			_turn("upper_arm" + s, axis, late * 0.5 - now * 1.0)
			_turn("forearm" + s, axis, late * 0.4 - now * 0.5)
	elif _fold:
		# hips driven back, chest and head coming forward over the board, arms thrown out after the board
		var hips := _bone("hips")
		var leg := 0.85
		var shift := 0.26 * _hard * give()
		_move(hips, _way * shift + Vector3.DOWN * shift * 0.35)
		for s: String in [".L", ".R"]:
			_turn("thigh" + s, axis, shift / leg)
		_turn("spine", axis, -now * 0.75)
		_turn("chest", axis, -now * 0.6)
		_turn("chest", Vector3.UP, _twist * now * 0.35)
		_turn("neck", axis, now * 0.3 - late * 0.7)
		_turn("head", axis, now * 0.25 - late * 0.6)
		for s: String in [".L", ".R"]:
			_turn("upper_arm" + s, axis, now * 1.35 + late * 1.1)
			_turn("forearm" + s, axis, late * 0.5)
	else:
		_turn("spine", axis, now * 0.4 * _first(1))
		_turn("chest", axis, now * 0.5 * _first(1))
		_turn("chest", Vector3.UP, _twist * now * 0.55)
		_turn("neck", axis, now * 0.4)
		_turn("head", axis, now * 0.55)
		for s: String in [".L", ".R"]:
			_turn("upper_arm" + s, axis, late * 0.6)
			_turn("forearm" + s, axis, late * 0.45)


## How much of the first snap a part has: the head all of it at once, the trunk a frame later, the hips two.
func _first(part: int) -> float:
	if part == 0:
		return 1.0
	# (the chest waits for the fist to be on it: it is what the fist is aimed at)
	return clampf((0.3 if part == 1 else 0.1) + _real * (20.0 if part == 1 else 15.0), 0.0, 1.0)


## A blow he takes on his feet: head back, then the chest, then the hips give ground; the arms fly out from his sides.
func _jab(axis: Vector3) -> void:
	var full := clampf(_hard, 0.6, 1.1)
	var now := give() * full
	var after := maxf(give(LATE), give() * _first(2)) * full
	var hips := _bone("hips")
	_move(hips, (_way * 0.16 + Vector3.DOWN * 0.06) * after)
	_turn("spine", axis, now * 0.34 * _first(1))
	_turn("chest", axis, now * 0.36 * _first(1))
	_turn("chest", Vector3.UP, (_hook * 0.7 if _hook != 0.0 else _twist * 0.35) * now)
	_turn("neck", axis, now * 0.3)
	_turn("head", axis, now * 0.4)
	var chest := _bone("chest")
	for s: String in [".L", ".R"]:
		var a := _bone("upper_arm" + s)
		var b := _bone("forearm" + s)
		if a < 0 or b < 0 or chest < 0:
			continue
		var line := _sk.get_bone_global_pose(b).origin - _sk.get_bone_global_pose(a).origin
		var out := (_sk.get_bone_global_pose(a).origin - _sk.get_bone_global_pose(chest).origin) * Vector3(1, 0, 1)
		var round_ := line.cross(out)
		if round_.length() > 0.001:
			_turn("upper_arm" + s, round_.normalized(), now * 0.85)
			_turn("forearm" + s, round_.normalized(), now * 0.4)


## Waiting: from one foot to the other with a small dip in the knees, and the shoulders after it. The feet stay put.
func _shift(delta: float) -> void:
	_sway_t += delta
	var beat := _sway_t * 4.4 + float(get_instance_id() % 97)
	var hips := _bone("hips")
	var feet: Array[Transform3D] = []
	for s: String in [".L", ".R"]:
		if _bone("foot" + s) < 0:
			return
		feet.append(_sk.get_bone_global_pose(_bone("foot" + s)))
	var to := sin(beat) * _sway_w
	_move(hips, Vector3(to * 0.085, -(0.02 + 0.045 * absf(cos(beat))) * _sway_w, sin(beat * 0.5) * 0.04 * _sway_w))
	_turn("spine", Vector3.BACK, to * 0.07)
	_turn("chest", Vector3.UP, sin(beat * 0.5) * 0.2 * _sway_w)
	_turn("head", Vector3.BACK, -to * 0.05)
	for i in 2:
		var s: String = [".L", ".R"][i]
		var a := _bone("thigh" + s)
		var b := _bone("shin" + s)
		var c := _bone("foot" + s)
		var l1 := _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)
		var l2 := _sk.get_bone_global_rest(b).origin.distance_to(_sk.get_bone_global_rest(c).origin)
		_arm(a, b, c, feet[i].origin, Vector3(0, 0, -1), l1, l2, 1.0)
		_set_global(c, feet[i].basis)


## The left hand goes to the grip, elbow down and out.
func _grip() -> void:
	var a := _bone("upper_arm.L")
	var b := _bone("forearm.L")
	var c := _bone("hand.L")
	if a < 0 or b < 0 or c < 0:
		return
	var goal := _sk.global_transform.affine_inverse() * hold.global_position
	var from := _sk.get_bone_global_pose(a).origin
	var l1 := _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)
	var l2 := _sk.get_bone_global_rest(b).origin.distance_to(_sk.get_bone_global_rest(c).origin)
	var to := goal - from
	var d := clampf(to.length(), absf(l1 - l2) + 0.02, (l1 + l2) * 0.995)
	var dir := to.normalized()
	slack = _sk.global_basis * (dir * maxf(0.0, to.length() - d))
	var pole := Vector3(-0.75, -0.7, 0.15)
	pole = (pole - dir * pole.dot(dir)).normalized()
	var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var elbow := from + dir * along + pole * sqrt(maxf(0.0, l1 * l1 - along * along))
	_point(a, _sk.get_bone_global_rest(b).origin - _sk.get_bone_global_rest(a).origin, elbow - from)
	_point(b, _sk.get_bone_global_rest(c).origin - _sk.get_bone_global_rest(b).origin, from + dir * d - elbow)


## Swing a bone so that its rest direction `was` points along `want`, both in the skeleton's space.
func _point(bone: int, was: Vector3, want: Vector3) -> void:
	_set_global(bone, Basis(Quaternion(was.normalized(), want.normalized())) * _sk.get_bone_global_rest(bone).basis)


func _turn(bone_name: String, axis: Vector3, angle: float) -> void:
	var bone := _bone(bone_name)
	if bone >= 0 and absf(angle) > 0.0005:
		_set_global(bone, Basis(axis, angle) * _sk.get_bone_global_pose(bone).basis)


func _bone(bone_name: String) -> int:
	if not _ids.has(bone_name):
		_ids[bone_name] = _sk.find_bone(bone_name)
	return _ids[bone_name]


func _set_global(bone: int, model: Basis) -> void:
	var parent := _sk.get_bone_parent(bone)
	var up := Basis.IDENTITY if parent < 0 else _sk.get_bone_global_pose(parent).basis.orthonormalized()
	_sk.set_bone_pose_rotation(bone, (up.inverse() * model.orthonormalized()).get_rotation_quaternion())


func _move(bone: int, by: Vector3) -> void:
	var parent := _sk.get_bone_parent(bone)
	_sk.set_bone_pose_position(bone, _sk.get_bone_pose_position(bone) + (by if parent < 0 else _sk.get_bone_global_pose(parent).basis.inverse() * by))
