extends SkeletonModifier3D
## The small things that tell a person from a shop dummy, laid over whatever clip he is in: shoulders that rise with his
## breath, a trunk that is never quite upright, two elbows on a rail, a chest that comes round after his head has, and the
## tip of the body into a first step. Upper body only, so planted feet stay planted. Nothing here runs past NEAR.

const NEAR := 24.0

var seed_ := 0.0
var lean := false ## he has a rail in front of him and nothing better to do
var turn := 0.0 ## radians his chest is asked to come round, + to his left
var tip := 0.0 ## degrees forward: setting off and pulling up
var _sk: Skeleton3D
var _t := 0.0
var _lean := 0.0
var _turn := 0.0
var _bone := {}


static func give(vis: Node3D) -> SkeletonModifier3D:
	var h := vis as Humanoid
	if h == null or h.skeleton == null:
		return null
	var a: SkeletonModifier3D = (load("res://ai/alive.gd") as GDScript).new()
	a.name = "Alive"
	a.set("seed_", randf() * 100.0)
	h.skeleton.add_child(a)
	return a


func _process_modification_with_delta(delta: float) -> void:
	_sk = get_skeleton()
	if _sk == null:
		return
	if _bone.is_empty():
		for n: String in ["spine", "chest", "neck", "head", "upper_arm.L", "forearm.L", "hand.L", "upper_arm.R", "forearm.R", "hand.R"]:
			_bone[n] = _sk.find_bone(n)
		_t = seed_
	_t += delta
	_lean = move_toward(_lean, 1.0 if lean else 0.0, delta * 1.3)
	_turn = lerpf(_turn, turn, 1.0 - exp(-3.5 * delta))
	var w := smoothstep(0.0, 1.0, _lean)
	var rate := 1.5 + 0.5 * fposmod(seed_ * 0.37, 1.0) # nobody breathes with his neighbour
	var breath := sin(_t * rate)
	var sway := sin(_t * TAU / (7.0 + fposmod(seed_, 4.0))) * (1.0 - w)
	_add("spine", Vector3(-tip * 0.5 - 20.0 * w, rad_to_deg(_turn) * 0.3, sway * 2.6))
	_add("chest", Vector3(breath * 2.2 - tip * 0.5 - 12.0 * w, rad_to_deg(_turn) * 0.3, sway * 1.4))
	_add("neck", Vector3(-breath * 1.2 + 10.0 * w, 0.0, -sway * 1.8))
	_add("head", Vector3(18.0 * w, 0.0, -sway * 1.5))
	if w > 0.001:
		_aim("upper_arm.L", "forearm.L", Vector3(-0.22, -0.72, -0.66), w)
		_aim("forearm.L", "hand.L", Vector3(0.62, 0.0, -0.78), w)
		_aim("upper_arm.R", "forearm.R", Vector3(0.22, -0.72, -0.66), w)
		_aim("forearm.R", "hand.R", Vector3(-0.55, 0.06, -0.83), w)


func _add(bone_name: String, degrees: Vector3) -> void:
	var bone: int = _bone[bone_name]
	if bone < 0 or degrees.length_squared() < 0.01:
		return
	var model := Basis.from_euler(degrees * (PI / 180.0)) * _sk.get_bone_global_pose(bone).basis.orthonormalized()
	_set_model(bone, model, 1.0)


func _aim(bone_name: String, child_name: String, dir: Vector3, weight: float) -> void:
	var bone: int = _bone[bone_name]
	var child: int = _bone[child_name]
	if bone < 0 or child < 0:
		return
	var rest := _sk.get_bone_global_rest(bone)
	var along := (_sk.get_bone_global_rest(child).origin - rest.origin).normalized()
	_set_model(bone, Basis(Quaternion(along, dir.normalized())) * rest.basis.orthonormalized(), weight)


func _set_model(bone: int, model: Basis, weight: float) -> void:
	var parent := _sk.get_bone_parent(bone)
	var up := Basis.IDENTITY if parent < 0 else _sk.get_bone_global_pose(parent).basis.orthonormalized()
	var want := (up.inverse() * model.orthonormalized()).get_rotation_quaternion()
	_sk.set_bone_pose_rotation(bone, _sk.get_bone_pose_rotation(bone).slerp(want, weight))
