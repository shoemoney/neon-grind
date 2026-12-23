extends SkeletonModifier3D
## A few captured falls end in a few poses, and three men felled alike would lie like stencils. Once a beaten man is on the
## floor his arms and legs flop their own way: every turn is about the upright, so whatever lies on the floor stays on it.

const OVER := 0.3 ## seconds it takes them to come to rest

var _w := 0.0
var _arm: Array[float] = [] ## from along his side (0) to over his head (PI), left and right
var _elbow: Array[float] = []
var _leg: Array[float] = []
var _knee: Array[float] = []
var _head := 0.0


static func on(vis: Node3D) -> void:
	var sk: Variant = vis.get("skeleton") if vis else null
	if not sk is Skeleton3D or (sk as Skeleton3D).has_node("Slump"):
		return
	var s: SkeletonModifier3D = (load("res://ai/slump.gd") as GDScript).new()
	s.name = "Slump"
	(sk as Skeleton3D).add_child(s)


func _init() -> void:
	for i in 2:
		_arm.append(randf_range(0.35, 2.7))
		_elbow.append(randf_range(-0.9, 1.3))
		_leg.append(randf_range(0.0, 0.55))
		_knee.append(randf_range(0.0, 0.9) if randf() < 0.6 else 0.0)
	_head = randf_range(-0.6, 0.6)


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or sk.find_bone("chest") < 0:
		return
	_w = minf(1.0, _w + delta / OVER)
	var w := smoothstep(0.0, 1.0, _w)
	var up := (sk.global_basis.orthonormalized().inverse() * Vector3.UP).normalized()
	var hips := sk.get_bone_global_pose(sk.find_bone("hips")).origin
	var chest := sk.get_bone_global_pose(sk.find_bone("chest")).origin
	var along := (chest - hips).slide(up)
	if along.length() < 0.12: # he sits against something
		return
	along = along.normalized()
	for i in 2:
		var side: String = [".L", ".R"][i]
		var a := sk.find_bone("upper_arm" + side)
		var b := sk.find_bone("forearm" + side)
		var out := (sk.get_bone_global_pose(a).origin - chest).slide(up)
		out = out.slide(along)
		var reach := (sk.get_bone_global_pose(b).origin - sk.get_bone_global_pose(a).origin).slide(up)
		var turn := signf((-along).cross(out).dot(up)) # this way round from his side to over his head
		if out.length() > 0.06 and reach.length() > 0.08: # flat on back or belly: on his side one shoulder is under him
			var now := wrapf((-along).signed_angle_to(reach, up) * turn, -0.6, TAU - 0.6)
			_turn(sk, a, up, (_arm[i] - now) * turn * w * 0.85)
		_turn(sk, b, up, _elbow[i] * turn * w)
		_turn(sk, sk.find_bone("thigh" + side), up, _leg[i] * turn * w)
		_turn(sk, sk.find_bone("shin" + side), up, -_knee[i] * turn * w)
	_turn(sk, sk.find_bone("head"), up, _head * w)


func _turn(sk: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0 or absf(angle) < 0.001:
		return
	var parent := sk.get_bone_parent(bone)
	var over := Basis.IDENTITY if parent < 0 else sk.get_bone_global_pose(parent).basis.orthonormalized()
	sk.set_bone_pose_rotation(bone, (over.inverse() * Basis(axis, angle) * sk.get_bone_global_pose(bone).basis.orthonormalized()).get_rotation_quaternion())
