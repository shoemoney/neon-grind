extends SkeletonModifier3D
## What a blow does to a body in the frame it lands, laid over whatever clip is playing: the trunk gives way along
## the blow at once, head and arms are late, then everything swings back. It is there on the first drawn frame, so the
## stop on impact holds the contact and not a man who has not noticed yet. Also puts a shield man's hand on his grip.

const RISE := 0.03 ## seconds from standing to the full give: two frames
const LATE := 0.05 ## head and arms run this far behind the trunk
const BACK := 0.13 ## how fast he comes back from it
const FULL := 0.75 ## radians of trunk at strength 1

var hold: Node3D ## what the left hand holds on to
var _way := Vector3.FORWARD ## where the blow pushes, in the skeleton's space
var _hard := 0.0
var _fold := false ## doubled up round the board instead of rocked back
var _chop := false ## from above: the knees give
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
	return r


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
	_hook = side if how == "hook" else 0.0
	_t = 0.0
	active = true


func clear() -> void:
	_t = 10.0
	active = hold != null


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
		if _t >= 1.0 and hold == null:
			active = false
	if hold and is_instance_valid(hold) and hold.is_inside_tree():
		_grip()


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
		var drop := 0.3 * _hard * give()
		var knee := acos(clampf(1.0 - drop / 0.85, -1.0, 1.0))
		_move(_bone("hips"), Vector3.DOWN * drop)
		for s: String in [".L", ".R"]:
			_turn("thigh" + s, Vector3.RIGHT, knee)
			_turn("shin" + s, Vector3.RIGHT, -knee * 2.0)
		_turn("spine", Vector3.RIGHT, -now * 0.6)
		_turn("chest", Vector3.RIGHT, -now * 0.5)
		_turn("neck", Vector3.RIGHT, -late * 0.6)
		for s: String in [".L", ".R"]:
			_turn("upper_arm" + s, Vector3.BACK, (late if s == ".R" else -late) * 0.9)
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
