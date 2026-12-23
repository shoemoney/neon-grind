extends SkeletonModifier3D
## How a man goes down who has been hit: not like a plank. The blow folds him where it lands, his knees give, one foot
## drags along the floor for as long as his leg reaches it, his arms come after him, he sits down on his hips, and only then
## back, shoulders and head follow into the lying pose of the captured fall. All heights are measured from the real floor,
## so the little arc his body flies never shows as a man hanging in the air.

const IN := 0.05 ## seconds from the blow to the full fold
const OVER := 0.24 ## from the hips on the floor to lying flat
const TIP := 0.42 ## how much of the way over he has gone when his hips are down
const REACH := 0.88 ## of his leg: it never pulls straight

var man: Node3D ## the actor: fall_left() says how long until the floor
var way := Vector3.BACK ## where the blow sends him, in the world
var high := false ## struck on the head: it snaps back before he folds
var heavy := 0.0 ## 0 to 1, a brute: less fold, lower and slower
var _t := 0.0
var _down := -1.0 ## seconds since his hips met the floor
var _wait := 0.0 ## and since the floor stopped him
var _u := 0.0
var _w := 0.0
var _sk: Skeleton3D
var _from := Basis.IDENTITY ## his pelvis as it was, upright
var _tall := 0.0
var _feet: Array[Vector3] = [Vector3.INF, Vector3.INF] ## in the world, left and right
var _drag := 0 ## the foot that stays down
var _size := 1.0


static func on(vis: Node3D, who: Node3D, push: Vector3, head_blow: bool, weight: float) -> void:
	var sk: Variant = vis.get("skeleton") if vis else null
	if not sk is Skeleton3D or push.length_squared() < 0.01:
		return
	var f: SkeletonModifier3D = (sk as Skeleton3D).get_node_or_null("Fold")
	if f == null:
		f = (load("res://ai/fold.gd") as GDScript).new()
		f.name = "Fold"
		(sk as Skeleton3D).add_child(f)
	f.call("begin", who, push.normalized(), head_blow, weight)


func begin(who: Node3D, push: Vector3, head_blow: bool, weight: float) -> void:
	man = who
	way = push
	high = head_blow
	heavy = weight
	_t = 0.0
	_down = -1.0
	_wait = 0.0
	_u = 0.0
	_tall = 0.0
	_drag = int(who.get_instance_id() >> 3) % 2 # no dice: the fight rolls the same ones as before
	active = true


func _process_modification_with_delta(delta: float) -> void:
	_sk = get_skeleton()
	if _sk == null or not is_instance_valid(man) or _sk.find_bone("chest") < 0:
		return
	_t += delta
	var flies: Vector3 = man.get("knock") * Vector3(1, 0, 1)
	if _down < 0.0 and flies.length_squared() > 1.0: # the last of a crew is sent another way than the fist went
		way = flies.normalized()
	var left: float = man.call("fall_left")
	var hips := _sk.find_bone("hips")
	var here := _sk.global_transform
	var back := here.affine_inverse()
	_size = here.basis.get_scale().y
	var up := (back.basis * Vector3.UP).normalized()
	var clip := _model(hips)
	var at := _sk.get_bone_global_pose(hips).origin
	var floor_: float = man.call("fall_floor")
	var ground := back * Vector3(man.global_position.x, floor_, man.global_position.z)
	if _tall <= 0.0:
		_from = _upright(clip, up)
		_tall = maxf(0.5, (at - ground).dot(up))
		for i in 2:
			_feet[i] = here * _sk.get_bone_global_pose(_sk.find_bone(["foot.L", "foot.R"][i])).origin
	if _down < 0.0:
		_u = maxf(_u, _t / maxf(_t + left, 0.05))
		if left <= 0.0:
			_down = 0.0
	else:
		_u = 1.0
		_wait += delta
		if _wait > 0.16 or float(man.call("fall_late")) <= 0.0: # he sits until the captured fall lies
			_down += delta
	if _down > OVER + 0.16:
		active = false
		return
	_w = smoothstep(0.0, IN, _t)
	# who lets go when, once the hips are down: legs and pelvis first, then the back, the shoulders, the arms and the head
	var rest := func(late: float) -> float: return _w * (1.0 - smoothstep(late, OVER + late, _down)) if _down >= 0.0 else _w
	var low: float = rest.call(0.0)
	var over := TIP * smoothstep(0.2, 1.0, _u)
	if _down >= 0.0:
		over = lerpf(TIP, 1.0, smoothstep(0.0, OVER, _down))
	var pelvis := Basis(_from.get_rotation_quaternion().slerp(clip.get_rotation_quaternion(), over))
	# down he goes, faster and faster, and a little ahead of what the blow does to the rest of him
	var seat := 0.115 / _size + 0.02
	var tall := lerpf(_tall * (1.0 - 0.1 * smoothstep(0.0, 0.25, _u)), seat, pow(_u, 1.5 - 0.3 * heavy))
	var dir := (back.basis * way).slide(up).normalized()
	var spot := at.slide(up) + ground.project(up) + up * tall + dir * 0.14 * sin(minf(_u, 1.0) * PI)
	_put(hips, _w_mix(clip, pelvis, low), at.lerp(spot, low))
	# the back: folded round the fist, or the head thrown back first and the fold after it
	var bend := lerpf(0.95, 0.7, heavy) * smoothstep(0.0, 0.3, _u)
	var head := -0.35 * smoothstep(0.1, 0.5, _u)
	if high:
		var snap := 1.0 - smoothstep(0.25, 0.6, _u)
		bend = lerpf(0.7 * smoothstep(0.3, 0.7, _u), -0.3, snap)
		head = lerpf(-0.3, 0.75, snap)
	var spine: float = rest.call(0.04)
	_lay("spine", pelvis * Basis(Vector3.RIGHT, -bend * 0.5), spine)
	var chest := pelvis * Basis(Vector3.RIGHT, -bend)
	_lay("chest", chest, spine)
	_lay("neck", chest * Basis(Vector3.RIGHT, head * 0.5), rest.call(0.08))
	_lay("head", chest * Basis(Vector3.RIGHT, head), rest.call(0.1))
	_above("chest", "neck", up, ground.dot(up) + 0.1)
	_above("neck", "head", up, ground.dot(up) + 0.1)
	# the arms are where he was a moment ago
	var arms: float = rest.call(0.09) * 0.85
	for i in 2:
		var side: String = [".L", ".R"][i]
		var out := chest * Vector3(-1.0 if i == 0 else 1.0, 0, 0)
		var lag := -dir * 0.8 + up * lerpf(-0.45, 0.35, _u) + out * 0.55
		_aim("upper_arm" + side, "forearm" + side, lag, arms)
		_aim("forearm" + side, "hand" + side, -dir + up * lerpf(-0.1, 0.3, _u) + out * (0.1 if i == _drag else 0.5), arms * 0.8)
		_above("upper_arm" + side, "forearm" + side, up, ground.dot(up) + 0.06)
		_above("forearm" + side, "hand" + side, up, ground.dot(up) + 0.06)
	_legs(here, back, up, ground, dir, pelvis, low)
	var joints: Variant = man.vis.get("joints") if "vis" in man and man.vis else null
	if joints is Object and (joints as Object).has_method("apply"):
		joints.call("apply", _sk)


## The one foot stays where it stood until the leg drags it; the other comes off the floor with the knee bent.
func _legs(here: Transform3D, back: Transform3D, up: Vector3, ground: Vector3, dir: Vector3, pelvis: Basis, w: float) -> void:
	var ahead := pelvis * Vector3.FORWARD
	for i in 2:
		var side: String = [".L", ".R"][i]
		var a := _sk.find_bone("thigh" + side)
		var b := _sk.find_bone("shin" + side)
		var c := _sk.find_bone("foot" + side)
		if a < 0 or b < 0 or c < 0:
			return
		var l1 := _sk.get_bone_global_rest(a).origin.distance_to(_sk.get_bone_global_rest(b).origin)
		var l2 := _sk.get_bone_global_rest(b).origin.distance_to(_sk.get_bone_global_rest(c).origin)
		var root := _sk.get_bone_global_pose(a).origin
		var sole := _sk.get_bone_global_rest(c).origin.y - 0.05 * smoothstep(0.45, 0.95, _u) # on the heel he lies lower than on the sole
		var level := ground.dot(up) + sole
		var lift := 0.0
		var stretch := REACH
		if i != _drag:
			lift = (0.3 - 0.12 * heavy) * sin(clampf(_u, 0.0, 1.0) * PI) + 0.06 * _u
			stretch = 0.68
		var height := root.dot(up) - level - lift
		var far := sqrt(maxf(0.01, pow((l1 + l2) * stretch, 2.0) - minf(height * height, pow((l1 + l2) * stretch, 2.0) - 0.01)))
		var foot := (back * _feet[i]).slide(up)
		var off := foot - root.slide(up)
		if off.length() > far:
			off = off.normalized() * far
		foot = root.slide(up) + off
		_feet[i] = here * (foot + up * level)
		var goal := foot + up * (level + lift)
		var to := goal - root
		var d := clampf(to.length(), absf(l1 - l2) + 0.05, (l1 + l2) * stretch)
		var line := to.normalized()
		var pole := ahead + up * 0.6 - dir * 0.4
		pole = (pole - line * pole.dot(line)).normalized()
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var knee := line * along + pole * sqrt(maxf(0.0, l1 * l1 - along * along))
		_swing(a, _sk.get_bone_global_pose(b).origin - root, knee, w)
		var from := _sk.get_bone_global_pose(b).origin
		_swing(b, _sk.get_bone_global_pose(c).origin - from, root + line * d - from, w)
		if i == _drag: # the whole sole while he can, then the heel
			var name_ := "foot" + side
			_lay(name_, _upright(pelvis, up), w * (1.0 - 0.8 * smoothstep(0.45, 0.95, _u)))


## Rolling over, an elbow, a hand or his head must not go through the floor.
func _above(bone_name: String, next: String, up: Vector3, floor_: float) -> void:
	var a := _sk.find_bone(bone_name)
	var b := _sk.find_bone(next)
	if a < 0 or b < 0:
		return
	var from := _sk.get_bone_global_pose(a).origin
	var to := _sk.get_bone_global_pose(b).origin - from
	var low := floor_ - (from + to).dot(up)
	if low <= 0.0:
		return
	var length := to.length()
	var rise := clampf(to.dot(up) + low, -length * 0.98, length * 0.98)
	var flat := to.slide(up)
	flat = flat.normalized() if flat.length() > 0.02 else Vector3.RIGHT.slide(up).normalized()
	_swing(a, to, flat * sqrt(length * length - rise * rise) + up * rise, 1.0)


func _upright(b: Basis, up: Vector3) -> Basis:
	var ahead := (b * Vector3.FORWARD).slide(up)
	if ahead.length() < 0.1:
		ahead = Vector3.FORWARD.slide(up)
	return Basis.looking_at(ahead.normalized(), up)


## How far a bone is turned from the way it stands at rest, in the skeleton's space.
func _model(bone: int) -> Basis:
	return _sk.get_bone_global_pose(bone).basis.orthonormalized() * _sk.get_bone_global_rest(bone).basis.orthonormalized().inverse()


func _w_mix(a: Basis, b: Basis, w: float) -> Basis:
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), w))


func _put(bone: int, model: Basis, at: Vector3) -> void:
	_turn_to(bone, model * _sk.get_bone_global_rest(bone).basis.orthonormalized())
	var parent := _sk.get_bone_parent(bone)
	_sk.set_bone_pose_position(bone, at if parent < 0 else _sk.get_bone_global_pose(parent).affine_inverse() * at)


func _lay(bone_name: String, model: Basis, w: float) -> void:
	var bone := _sk.find_bone(bone_name)
	if bone >= 0:
		_turn_to(bone, _w_mix(_model(bone), model, w) * _sk.get_bone_global_rest(bone).basis.orthonormalized())


func _aim(bone_name: String, next: String, dir: Vector3, w: float) -> void:
	var bone := _sk.find_bone(bone_name)
	var end := _sk.find_bone(next)
	if bone >= 0 and end >= 0:
		_swing(bone, _sk.get_bone_global_pose(end).origin - _sk.get_bone_global_pose(bone).origin, dir, w)


func _swing(bone: int, now: Vector3, want: Vector3, w: float) -> void:
	if now.length_squared() < 0.000001 or want.length_squared() < 0.000001:
		return
	_turn_to(bone, Basis(Quaternion.IDENTITY.slerp(Quaternion(now.normalized(), want.normalized()), w)) * _sk.get_bone_global_pose(bone).basis.orthonormalized())


func _turn_to(bone: int, model: Basis) -> void:
	var parent := _sk.get_bone_parent(bone)
	var over := Basis.IDENTITY if parent < 0 else _sk.get_bone_global_pose(parent).basis.orthonormalized()
	_sk.set_bone_pose_rotation(bone, (over.inverse() * model.orthonormalized()).get_rotation_quaternion())
