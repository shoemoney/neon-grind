extends "seat.gd"
## What Voss does with his whole upper body before each attack from the throne, laid over however he sits: he gets up with
## his arms flung wide for the crew, brings his fist down on the armrest for the coins, levels both arms for the shots, and
## stands and points for the charge. The floor turns red after it, not instead of it.
## On foot, with the wind knocked out of him: reels, goes down on a knee, reaches for the nearest lamp to pull himself up
## by, gets half way and drops back. And what he does with his body before each blow of the duel.

const L := 0
const R := 1
## [upper arm L, forearm L, upper arm R, forearm R] in his own space (-z is ahead of him), then how far the trunk leans back (+)
## and last how far he gets up from his seat: from across the terrace a man on his feet is a man who is about to do something
const POSES := {
	"crew": [Vector3(-0.95, 0.55, 0.1), Vector3(-0.5, 0.95, -0.1), Vector3(0.95, 0.55, 0.1), Vector3(0.5, 0.95, -0.1), 14.0, 1.0],
	"crew_go": [Vector3(-0.5, -0.1, -0.9), Vector3(-0.2, -0.2, -1.0), Vector3(0.5, -0.1, -0.9), Vector3(0.2, -0.2, -1.0), -20.0, 1.0],
	"coins": [Vector3(-0.55, -0.75, -0.1), Vector3(-0.1, -0.5, -0.9), Vector3(0.3, 1.0, 0.15), Vector3(-0.1, 1.0, -0.15), 16.0, 0.45],
	"coins_go": [Vector3(-0.55, -0.75, -0.1), Vector3(-0.1, -0.5, -0.9), Vector3(0.45, -0.75, -0.35), Vector3(0.1, -0.75, -0.7), -26.0, 0.0],
	"aim": [Vector3(-0.3, -0.1, -0.9), Vector3(0.6, 0.15, -0.8), Vector3(0.2, 0.14, -1.0), Vector3(-0.08, 0.06, -1.0), -16.0, 0.0],
	"aim_go": [Vector3(-0.3, -0.05, -0.9), Vector3(0.6, 0.25, -0.8), Vector3(0.25, 0.45, -0.9), Vector3(0.0, 0.75, -0.7), 8.0, 0.0],
	"ram": [Vector3(-0.8, 0.1, 0.55), Vector3(-0.5, -0.1, 0.6), Vector3(0.15, 0.32, -1.0), Vector3(0.0, 0.3, -1.0), -22.0, 1.0],
	"reel": [Vector3(-0.9, 0.35, 0.35), Vector3(-0.6, 0.75, 0.2), Vector3(0.95, 0.1, 0.4), Vector3(0.7, 0.55, 0.35), 24.0, 0.0, 0.12],
	"knee": [Vector3(-0.35, -0.8, -0.45), Vector3(0.1, -0.85, -0.5), Vector3(0.3, -0.85, -0.4), Vector3(0.0, -1.0, -0.15), -34.0, 0.0, 1.0],
	"lamp": [Vector3(-0.35, -0.8, -0.45), Vector3(0.1, -0.85, -0.5), Vector3(0.3, 0.35, -0.9), Vector3(0.1, 0.45, -0.9), -8.0, 0.0, 0.8],
	"up": [Vector3(-0.4, -0.75, -0.5), Vector3(-0.05, -0.8, -0.6), Vector3(0.45, -0.7, -0.5), Vector3(0.05, -0.85, -0.5), -26.0, 0.0, 0.35],
	"bull": [Vector3(-0.75, -0.45, 0.5), Vector3(-0.55, -0.55, -0.6), Vector3(0.75, -0.45, 0.5), Vector3(0.55, -0.55, -0.6), -36.0, 0.0, 0.3],
	# both fists drawn in to the chest, then flung out: the blades grow from them, and he turns with them
	"beam": [Vector3(-0.45, -0.6, -0.6), Vector3(0.75, 0.25, -0.6), Vector3(0.45, -0.6, -0.55), Vector3(-0.75, 0.35, -0.6), -14.0, 0.0, 0.3],
	"beam_low": [Vector3(-0.8, -0.65, -0.1), Vector3(-0.6, -0.95, 0.0), Vector3(0.8, -0.65, -0.1), Vector3(0.6, -0.95, 0.0), -16.0, 0.0, 1.0],
	"beam_high": [Vector3(-0.85, -0.62, 0.0), Vector3(-0.9, -0.5, 0.0), Vector3(0.85, -0.62, 0.0), Vector3(0.9, -0.5, 0.0), -8.0, 0.0, 0.8],
	# down into his knees with the gauntlet hauled back over his shoulder, up with it, and all of him down on the ring
	"slam": [Vector3(-0.45, -0.6, -0.65), Vector3(0.0, -0.2, -1.0), Vector3(0.75, 0.1, 0.65), Vector3(0.1, 0.9, 0.4), -24.0, 0.0, 0.75],
	"slam_up": [Vector3(-0.55, -0.5, -0.65), Vector3(-0.15, -0.25, -0.95), Vector3(0.3, 0.95, 0.15), Vector3(-0.1, 0.75, 0.65), 22.0, 0.0, 0.85],
	"slam_down": [Vector3(-0.75, -0.45, 0.35), Vector3(-0.55, -0.7, -0.3), Vector3(0.25, -0.8, -0.6), Vector3(0.0, -1.0, -0.2), -46.0, 0.0, 1.0],
	"charge": [Vector3(-0.3, -0.2, -0.95), Vector3(0.75, 0.1, -0.6), Vector3(0.6, -0.55, 0.6), Vector3(0.3, -0.7, 0.55), -30.0, 0.0],
	"ram_go": [Vector3(-0.8, 0.2, 0.6), Vector3(-0.5, 0.1, 0.7), Vector3(0.15, 0.32, -1.0), Vector3(0.0, 0.3, -1.0), -32.0, 1.0],
}

var _rise := 0.0
var _kneel := 0.0
var turn := 0.0 ## the reach goes this way round, radians to his left
var kind := "" ## what he is showing
var _dirs: Array[Vector3] = []
var _back := 0.0
var _w := 0.0
var _going := 0.0
var bow := 0.0 ## degrees he puts his chest ahead of his feet: how a heavy man runs
var _bow := 0.0


## Up it goes, and stays until let_go() or drop().
func show_(what: String) -> void:
	kind = what
	_going = 0.0
	active = true
	if _w < 0.05:
		_dirs.assign((POSES[what] as Array).slice(0, 4))
		_back = 0.0
		_rise = 0.0
		_kneel = 0.0


## The attack itself: the arm comes down with it.
func let_go() -> void:
	if kind != "" and _going <= 0.0:
		_going = 0.4


func drop() -> void:
	kind = ""
	_going = 0.0


func _process_modification_with_delta(delta: float) -> void:
	_sk = get_skeleton()
	if _sk == null or _sk.find_bone("hips") < 0:
		return
	if _going > 0.0:
		_going -= delta
		if _going <= 0.0:
			kind = ""
	_bow = lerpf(_bow, bow, 1.0 - exp(-9.0 * delta))
	if _bow > 0.3:
		_tilt("spine", -_bow * 0.6)
		_tilt("chest", -_bow * 0.5)
		_tilt("head", _bow * 0.8)
	_w = move_toward(_w, 1.0 if kind != "" else 0.0, delta * ((12.0 if kind.begins_with("slam") else 7.0) if kind != "" else 3.5))
	if kind != "":
		var pose: Array = POSES[kind + ("_go" if _going > 0.0 and POSES.has(kind + "_go") else "")]
		var quick := kind.begins_with("slam") or kind.begins_with("beam_") # he has a third of a second to get down and up
		var k := 1.0 - exp(-delta * (22.0 if _going > 0.0 or quick else 11.0))
		for i in 4:
			_dirs[i] = _dirs[i].lerp((pose[i] as Vector3).rotated(Vector3.UP, turn) if kind == "lamp" and i > 1 else pose[i], k)
		_back = lerpf(_back, pose[4], k)
		_rise = lerpf(_rise, pose[5], k)
		_kneel = lerpf(_kneel, pose[6] if pose.size() > 6 else 0.0, k * (0.9 if quick else 0.6))
	elif _w <= 0.0:
		active = bow > 0.0 or _bow > 0.3
		return
	var w := smoothstep(0.0, 1.0, _w)
	var up := _rise * w
	if up > 0.01:
		var size := _sk.get_bone_global_rest(_sk.find_bone("head")).origin.y / 1.6
		var hips := _sk.find_bone("hips")
		_sk.set_bone_pose_position(hips, _sk.get_bone_pose_position(hips) + _local_offset(hips, Vector3(0, 0.36, -0.3) * size * up))
		for side: String in ["L", "R"]:
			var out := -0.16 if side == "L" else 0.16
			_aim("thigh." + side, "shin." + side, Vector3(out, -1.0, -0.12), up)
			_aim("shin." + side, "foot." + side, Vector3(out * 0.3, -1.0, 0.1), up)
	var down := _kneel * w
	if down > 0.01: # one knee on the floor, the other foot planted
		var size := _sk.get_bone_global_rest(_sk.find_bone("head")).origin.y / 1.6
		var hips := _sk.find_bone("hips")
		_sk.set_bone_pose_position(hips, _sk.get_bone_pose_position(hips) + _local_offset(hips, Vector3(0, -0.42, 0.04) * size * down))
		var k2 := smoothstep(0.0, 0.35, down)
		_aim("thigh.L", "shin.L", Vector3(-0.14, -1.0, 0.0).lerp(Vector3(-0.2, -0.25, -1.0), down), k2)
		_aim("shin.L", "foot.L", Vector3(-0.05, -1.0, 0.05), k2)
		_aim("thigh.R", "shin.R", Vector3(0.14, -1.0, 0.0).lerp(Vector3(0.14, -1.0, 0.05), down), k2)
		_aim("shin.R", "foot.R", Vector3(0.05, -1.0, 0.1).lerp(Vector3(0.05, -0.12, 1.0), down), k2)
	_tilt("spine", _back * 0.5 * w)
	_tilt("chest", _back * 0.6 * w)
	_tilt("head", -_back * 0.5 * w)
	_aim("upper_arm.L", "forearm.L", _dirs[0], w)
	_aim("forearm.L", "hand.L", _dirs[1], w)
	_aim("upper_arm.R", "forearm.R", _dirs[2], w)
	_aim("forearm.R", "hand.R", _dirs[3], w)


func _process_modification() -> void:
	pass
