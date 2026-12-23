extends SkeletonModifier3D
## What a blow does to a body in the frame it lands, laid over whatever clip is playing: the trunk gives way along
## the blow at once, head and arms are late, then everything swings back. It is there on the first drawn frame, so the
## stop on impact holds the contact and not a man who has not noticed yet. Also puts a shield man's hand on his grip,
## both hands on a pipe, and the fist or the iron of whoever strikes on what he strikes (touch): the captured blow
## brings it near, two bones and the law of cosines do the last hand's breadth (as intro/limbs.gd does for the film).

const RISE := 0.03 ## seconds from standing to the full give: two frames
const LATE := 0.05 ## head and arms run this far behind the trunk
const BACK := 0.13 ## how fast he comes back from it
const FULL := 0.75 ## radians of trunk at strength 1

const PALM := 0.085 ## from the wrist to the middle of a closed hand
const REACHING := 0.1 ## seconds before contact in which the blow is steered to its mark
const RESTING := 0.045 ## and how long it stays there: as long as the world holds its breath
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
var miss := Vector3.ZERO
var slack := Vector3.ZERO ## how far the grip is out of his reach: the shield comes to him by that much (gangster.gd)
var _way := Vector3.FORWARD ## where the blow pushes, in the skeleton's space
var _hard := 0.0
var _fold := false ## doubled up round the board instead of rocked back
var _chop := false ## from above: the knees give
var _whip := false ## high and hard: head and shoulders snap away with it, the hips and legs come after
var _hook := 0.0 ## round the side: the trunk is wrung this way
var _twist := 0.0
var _t := 10.0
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
	_t = 0.0
	active = true


func clear() -> void:
	_t = 10.0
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
	if t < RISE:
		return 0.6 + 0.4 * t / RISE if late == 0.0 else t / RISE
	t = (t - RISE) / BACK
	return exp(-t) * cos(t * 0.9)


func _process_modification_with_delta(delta: float) -> void:
	_sk = get_skeleton()
	if _sk == null or _bone("hips") < 0:
		return
	if _t < 1.0:
		_bend()
		_t += delta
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
	if _t >= 1.0 and hold == null and not both and _both_w <= 0.0 and not _mark.is_valid() and _gaze_w <= 0.0 and not gaze.is_finite():
		active = false


var _dress_joints: Object ## the bones that keep the hero's elbows round (Humanoid.joints)


## Everything drawn stands between two ticks: a blow measured at the tick would miss by a hand at speed.
static func space(n: Node3D) -> Transform3D:
	return n.get_global_transform_interpolated() if n.is_inside_tree() else n.transform


## The arm is led to its mark, the trunk goes with it when the arm alone is too short.
func _land(delta: float) -> void:
	_went += delta
	var w := smoothstep(_due - REACHING, _due - 0.008, _went) * (1.0 - smoothstep(_due + RESTING, _due + RESTING + LEAVING, _went))
	if _went > _due + RESTING + LEAVING:
		_mark = Callable()
		return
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
	# with a pipe the hand goes where the iron, laid out along the blow, ends on the mark
	var line := (_at - root).normalized()
	var goal := _at - line * _iron if iron else _at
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
		line = (_at - root).normalized()
		goal = _at - line * _iron if iron else _at
		short = maxf(0.0, goal.distance_to(root) - (l1 + l2) * 0.985)
	var later := 0.0 # what the rest of the lean will still bring
	if short > 0.0:
		later = minf(short / 0.4, 0.8) * (1.0 - w) * 0.3 * Vector2(line.x, line.z).length()
		var flat := Vector3(line.x, 0, line.z).normalized()
		var lean := minf(short / 0.4, 0.8) * w
		_turn("spine", Vector3.UP.cross(flat).normalized(), lean * 0.55)
		_turn("chest", Vector3.UP.cross(flat).normalized(), lean * 0.6)
		root = _sk.get_bone_global_pose(a).origin
		line = (_at - root).normalized()
		goal = _at - line * _iron if iron else _at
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
		_turn("spine", axis, now * 0.4)
		_turn("chest", axis, now * 0.5)
		_turn("chest", Vector3.UP, _twist * now * 0.55)
		_turn("neck", axis, late * 0.55 - now * 0.3)
		_turn("head", axis, late * 0.65 - now * 0.35)
		for s: String in [".L", ".R"]:
			_turn("upper_arm" + s, axis, late * 0.6)
			_turn("forearm" + s, axis, late * 0.45)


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
