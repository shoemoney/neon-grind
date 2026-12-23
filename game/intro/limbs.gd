extends RefCounted
## Hands, forearms and feet put exactly where the director wants them, after a body has been posed by its clip: two bones
## and the law of cosines, written straight into the skeleton. Everything in world space. What has to touch touches.

const PALM := 0.085 ## metres from the wrist to the middle of a closed hand
const ELBOW := Vector3(0, -1.0, -0.25) ## where elbows go when nobody says otherwise, in his own space


static func at(h: Humanoid, bone: String) -> Vector3:
	return h.skeleton.global_transform * h.skeleton.get_bone_global_pose(h.skeleton.find_bone(bone)).origin


## The middle of his closed hand.
static func fist(h: Humanoid, side: String) -> Vector3:
	var a := at(h, "forearm." + side)
	var b := at(h, "hand." + side)
	return b + (b - a).normalized() * PALM * _size(h)


## His chin, from the front.
static func jaw(h: Humanoid) -> Vector3:
	var sk := h.skeleton
	var i := sk.find_bone("head")
	return sk.global_transform * (sk.get_bone_global_pose(i) * (sk.get_bone_global_rest(i).affine_inverse().basis * Vector3(0, -0.015, -0.10)))


static func _size(h: Humanoid) -> float:
	return h.skeleton.global_transform.basis.get_scale().y


## Brings the middle of his hand to `target`, elbow toward `pole` (a direction in the world). Answers where it is now.
static func reach(h: Humanoid, side: String, target: Vector3, pole: Vector3, weight: float = 1.0) -> Vector3:
	if weight > 0.001:
		_two(h, "upper_arm." + side, "forearm." + side, "hand." + side, target, pole, PALM, weight)
	return fist(h, side)


## Lays the forearm against `point`: elbow and hand on both sides of it, along `way`.
static func ward(h: Humanoid, side: String, point: Vector3, way: Vector3, weight: float = 1.0) -> void:
	if weight <= 0.001:
		return
	var sk := h.skeleton
	var inv := sk.global_transform.affine_inverse()
	var a := sk.find_bone("upper_arm." + side)
	var b := sk.find_bone("forearm." + side)
	var c := sk.find_bone("hand." + side)
	var root := sk.get_bone_global_pose(a).origin
	var l1 := sk.get_bone_global_pose(b).origin.distance_to(root)
	var l2 := sk.get_bone_global_pose(c).origin.distance_to(sk.get_bone_global_pose(b).origin)
	var p := inv * point
	var u := (inv.basis * way).normalized()
	# the elbow is on a ball round his shoulder and the forearm goes through the point: turn it until both hold
	var elbow := root + (p - u * l2 * 0.55 - root).normalized() * l1
	for n in 6:
		elbow = root + (p + (elbow - p).normalized() * l2 * 0.55 - root).normalized() * l1
	_point(sk, a, sk.get_bone_global_pose(b).origin - root, elbow - root, weight)
	var from := sk.get_bone_global_pose(b).origin
	_point(sk, b, sk.get_bone_global_pose(c).origin - from, p - from, weight)
	_dress(h)


## Half way along the forearm, and which way it runs.
static func arm(h: Humanoid, side: String) -> Array[Vector3]:
	return [at(h, "forearm." + side), at(h, "hand." + side)]


## Sinks him into his knees by `drop` metres and moves his hips by `shift` (world); his feet stay where they are.
static func sink(h: Humanoid, drop: float, shift: Vector3 = Vector3.ZERO) -> void:
	var sk := h.skeleton
	var inv := sk.global_transform.affine_inverse()
	var feet: Array[Vector3] = [at(h, "foot.L"), at(h, "foot.R")]
	var turn: Array[Basis] = []
	for s: String in ["foot.L", "foot.R"]:
		turn.append(sk.get_bone_global_pose(sk.find_bone(s)).basis)
	var hips := sk.find_bone("hips")
	var up := Transform3D.IDENTITY if sk.get_bone_parent(hips) < 0 else sk.get_bone_global_pose(sk.get_bone_parent(hips))
	var now := sk.get_bone_global_pose(hips)
	now.origin += inv.basis * (shift + Vector3.DOWN * drop)
	sk.set_bone_pose_position(hips, up.affine_inverse() * now.origin)
	var ahead := -h.global_basis.z.normalized()
	for n in 2:
		var s: String = ["L", "R"][n]
		_two(h, "thigh." + s, "shin." + s, "foot." + s, feet[n], ahead + h.global_basis.x.normalized() * (0.35 if n == 1 else -0.35), 0.0, 1.0)
		var i := sk.find_bone("foot." + s)
		sk.set_bone_pose_rotation(i, (sk.get_bone_global_pose(sk.get_bone_parent(i)).basis.orthonormalized().inverse() * turn[n].orthonormalized()).get_rotation_quaternion())


## Turns one bone, with all that hangs on it, about an axis of the world.
static func turn(h: Humanoid, bone: String, axis: Vector3, degrees: float) -> void:
	if absf(degrees) < 0.01:
		return
	var sk := h.skeleton
	var i := sk.find_bone(bone)
	var by := Basis((sk.global_basis.orthonormalized().inverse() * axis).normalized(), deg_to_rad(degrees))
	_put(sk, i, by * sk.get_bone_global_pose(i).basis.orthonormalized())


## His head toward a point, at most `most` degrees from where the clip has it.
static func look(h: Humanoid, point: Vector3, most: float = 60.0, weight: float = 1.0) -> void:
	var sk := h.skeleton
	var i := sk.find_bone("head")
	var now := (sk.global_basis.orthonormalized() * sk.get_bone_global_pose(i).basis.orthonormalized()) * sk.get_bone_global_rest(i).basis.orthonormalized().inverse() * Vector3.FORWARD
	var want := (point - at(h, "head")).normalized()
	var angle := rad_to_deg(now.angle_to(want))
	var axis := now.cross(want)
	if axis.length() > 0.001:
		turn(h, "neck", axis.normalized(), minf(angle, most) * 0.4 * weight)
		turn(h, "head", axis.normalized(), minf(angle, most) * 0.6 * weight)


static func _two(h: Humanoid, first: String, second: String, last: String, target: Vector3, pole: Vector3, more: float, weight: float) -> void:
	var sk := h.skeleton
	var inv := sk.global_transform.affine_inverse()
	var a := sk.find_bone(first)
	var b := sk.find_bone(second)
	var c := sk.find_bone(last)
	var root := sk.get_bone_global_pose(a).origin
	var mid := sk.get_bone_global_pose(b).origin
	var l1 := mid.distance_to(root)
	var l2 := sk.get_bone_global_pose(c).origin.distance_to(mid) + more
	var to := inv * target - root
	var far := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var way := to.normalized()
	var side := (inv.basis * pole).normalized()
	side = (side - way * side.dot(way)).normalized()
	var cos_ := clampf((l1 * l1 + far * far - l2 * l2) / (2.0 * l1 * far), -1.0, 1.0)
	var knee := way * cos_ * l1 + side * sqrt(1.0 - cos_ * cos_) * l1
	_point(sk, a, mid - root, knee, weight)
	var from := sk.get_bone_global_pose(b).origin
	_point(sk, b, sk.get_bone_global_pose(c).origin - from, root + way * far - from, weight)
	if more > 0.0: # the hand goes on where the forearm points
		sk.set_bone_pose_rotation(c, sk.get_bone_pose_rotation(c).slerp(sk.get_bone_rest(c).basis.get_rotation_quaternion(), weight))
	_dress(h)


static func _point(sk: Skeleton3D, i: int, from: Vector3, to: Vector3, weight: float) -> void:
	if from.length() < 0.0001 or to.length() < 0.0001:
		return
	var by := Quaternion(from.normalized(), to.normalized())
	_put(sk, i, Basis(Quaternion.IDENTITY.slerp(by, weight)) * sk.get_bone_global_pose(i).basis.orthonormalized())


static func _put(sk: Skeleton3D, i: int, model: Basis) -> void:
	var parent := sk.get_bone_parent(i)
	var above := Basis.IDENTITY if parent < 0 else sk.get_bone_global_pose(parent).basis.orthonormalized()
	sk.set_bone_pose_rotation(i, (above.inverse() * model).get_rotation_quaternion())


## The bones that keep his elbows round follow.
static func _dress(h: Humanoid) -> void:
	if h.joints:
		h.joints.apply(h.skeleton)
