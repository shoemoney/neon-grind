extends "seat.gd"
## What Voss does with his whole upper body before each attack from the throne, laid over however he sits: he gets up with
## his arms flung wide for the crew, brings his fist down on the armrest for the coins, levels both arms for the shots, and
## stands and points for the charge. The floor turns red after it, not instead of it.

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
	"ram_go": [Vector3(-0.8, 0.2, 0.6), Vector3(-0.5, 0.1, 0.7), Vector3(0.15, 0.32, -1.0), Vector3(0.0, 0.3, -1.0), -32.0, 1.0],
}

var _rise := 0.0
var kind := "" ## what he is showing
var _dirs: Array[Vector3] = []
var _back := 0.0
var _w := 0.0
var _going := 0.0


## Up it goes, and stays until let_go() or drop().
func show_(what: String) -> void:
	kind = what
	_going = 0.0
	active = true
	if _w < 0.05:
		_dirs.assign((POSES[what] as Array).slice(0, 4))
		_back = 0.0
		_rise = 0.0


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
	_w = move_toward(_w, 1.0 if kind != "" else 0.0, delta * (7.0 if kind != "" else 3.5))
	if kind != "":
		var pose: Array = POSES[kind + ("_go" if _going > 0.0 else "")]
		var k := 1.0 - exp(-delta * (22.0 if _going > 0.0 else 11.0))
		for i in 4:
			_dirs[i] = _dirs[i].lerp(pose[i], k)
		_back = lerpf(_back, pose[4], k)
		_rise = lerpf(_rise, pose[5], k)
	elif _w <= 0.0:
		active = false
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
	_tilt("spine", _back * 0.5 * w)
	_tilt("chest", _back * 0.6 * w)
	_tilt("head", -_back * 0.5 * w)
	_aim("upper_arm.L", "forearm.L", _dirs[0], w)
	_aim("forearm.L", "hand.L", _dirs[1], w)
	_aim("upper_arm.R", "forearm.R", _dirs[2], w)
	_aim("forearm.R", "hand.R", _dirs[3], w)


func _process_modification() -> void:
	pass
