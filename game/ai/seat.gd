extends SkeletonModifier3D
## Voss at ease on his throne: lounging with an ankle on his knee and his chin on his fist, then both
## boots down and elbows on his knees as he picks his moment. Runs after his motion clips, so waves,
## pointing and laughter still come through from the waist up.

var lean := 0.0 ## 0 lounging back, 1 leaning in over his knees
var arms := 1.0 ## 0 leaves both arms to the clip that is playing
var _sk: Skeleton3D


func _process_modification() -> void:
	_sk = get_skeleton()
	if _sk == null or _sk.find_bone("hips") < 0:
		return
	var size := _sk.get_bone_global_rest(_sk.find_bone("head")).origin.y / 1.6
	var hips := _sk.find_bone("hips")
	_sk.set_bone_pose_position(hips, _sk.get_bone_rest(hips).origin + _local_offset(hips, Vector3(0, -0.4, 0.02) * size))
	_tilt("hips", lerpf(9.0, -6.0, lean), true)
	_tilt("spine", lerpf(4.0, -14.0, lean))
	_tilt("chest", lerpf(3.0, -14.0, lean))
	_tilt("neck", lerpf(-8.0, 12.0, lean))
	_tilt("head", lerpf(-6.0, 12.0, lean))
	_aim("thigh.L", "shin.L", Vector3(-0.32, -0.04, -1.0), 1.0)
	_aim("shin.L", "foot.L", Vector3(-0.02, -1.0, 0.02), 1.0)
	_aim("thigh.R", "shin.R", Vector3(0.62, 0.16, -0.8).lerp(Vector3(0.34, -0.04, -1.0), lean), 1.0)
	_aim("shin.R", "foot.R", Vector3(-0.95, 0.0, -0.28).lerp(Vector3(0.02, -1.0, 0.02), lean), 1.0)
	_aim("upper_arm.L", "forearm.L", Vector3(-0.55, -0.8, 0.1).lerp(Vector3(-0.3, -0.7, -0.62), lean), arms)
	_aim("forearm.L", "hand.L", Vector3(-0.1, -0.18, -1.0).lerp(Vector3(0.35, -0.3, -0.85), lean), arms)
	_aim("upper_arm.R", "forearm.R", Vector3(0.5, -0.8, -0.3).lerp(Vector3(0.3, -0.7, -0.62), lean), arms)
	_aim("forearm.R", "hand.R", Vector3(-0.5, 0.84, -0.3).lerp(Vector3(-0.35, -0.3, -0.85), lean), arms)


func _local_offset(bone: int, move: Vector3) -> Vector3:
	var parent := _sk.get_bone_parent(bone)
	return move if parent < 0 else _sk.get_bone_global_pose(parent).basis.inverse() * move


func _apply(bone: int, model: Basis, weight: float) -> void:
	var parent := _sk.get_bone_parent(bone)
	var up := Basis.IDENTITY if parent < 0 else _sk.get_bone_global_pose(parent).basis.orthonormalized()
	var want := (up.inverse() * model.orthonormalized()).get_rotation_quaternion()
	_sk.set_bone_pose_rotation(bone, _sk.get_bone_pose_rotation(bone).slerp(want, weight))


## Nod a bone forward (negative) or back, on top of the clip, or from rest.
func _tilt(bone_name: String, degrees: float, from_rest: bool = false) -> void:
	var bone := _sk.find_bone(bone_name)
	if bone < 0:
		return
	var base := (_sk.get_bone_global_rest(bone) if from_rest else _sk.get_bone_global_pose(bone)).basis
	_apply(bone, Basis(Vector3.RIGHT, deg_to_rad(degrees)) * base, 1.0)


## Swing a limb so that it points along `dir`, whatever way its own axes run.
func _aim(bone_name: String, child_name: String, dir: Vector3, weight: float) -> void:
	var bone := _sk.find_bone(bone_name)
	var child := _sk.find_bone(child_name)
	if bone < 0 or child < 0 or weight <= 0.001:
		return
	var rest := _sk.get_bone_global_rest(bone)
	var along := (_sk.get_bone_global_rest(child).origin - rest.origin).normalized()
	_apply(bone, Basis(Quaternion(along, dir.normalized())) * rest.basis, weight)
