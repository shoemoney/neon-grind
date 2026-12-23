class_name HeroJoints
extends RefCounted
## Turns the bones tools/hero_joints.py added, bend_<bone>, half as far as the joint they sit in, whenever the body has been
## posed. A closed knee or elbow also stands out a little further than its two bones say, and a folded hip carries flesh.

const PUSH := {"shin": 0.02, "thigh": 0.014, "forearm": 0.01, "upper_arm": 0.0} ## metres outward of the bend, when closed

var _bend: PackedInt32Array = []
var _of: PackedInt32Array = []
var _rest: Array[Quaternion] = []
var _at: PackedVector3Array = []
var _out: PackedFloat32Array = []


static func of(skeleton: Skeleton3D) -> HeroJoints:
	if skeleton.find_bone("bend_shin.L") < 0:
		return null
	var j := HeroJoints.new()
	for bone in skeleton.get_bone_count():
		var title := String(skeleton.get_bone_name(bone))
		if title.begins_with("bend_"):
			var joint := skeleton.find_bone(title.trim_prefix("bend_"))
			var rest := skeleton.get_bone_rest(joint)
			j._bend.append(bone)
			j._of.append(joint)
			j._rest.append(rest.basis.get_rotation_quaternion())
			j._at.append(rest.origin)
			j._out.append(float(PUSH[title.trim_prefix("bend_").get_basename()]))
	return j


func apply(skeleton: Skeleton3D) -> void:
	for n in _bend.size():
		var turned := skeleton.get_bone_pose_rotation(_of[n])
		skeleton.set_bone_pose_rotation(_bend[n], _rest[n].slerp(turned, 0.5))
		if _out[n] > 0.0:
			var way := _rest[n] * Vector3.UP - turned * Vector3.UP # bones run along their y
			skeleton.set_bone_pose_position(_bend[n], _at[n] + way.normalized() * _out[n] * smoothstep(0.5, 1.8, way.length()))
