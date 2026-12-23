extends "seat.gd"
## What Voss does with his whole upper body before each attack from the throne, laid over however he sits: arms flung wide
## for his crew, an arm cocked and thrown for the coins, both arms levelled for the shots, a fist rammed forward for the
## charge. The floor turns red after it, not instead of it.

const L := 0
const R := 1
## [upper arm L, forearm L, upper arm R, forearm R] in his own space (-z is ahead of him), then how far the trunk leans back (+)
const POSES := {
	"crew": [Vector3(-0.9, 0.5, 0.15), Vector3(-0.6, 0.85, -0.1), Vector3(0.9, 0.5, 0.15), Vector3(0.6, 0.85, -0.1), 12.0],
	"crew_go": [Vector3(-0.5, -0.2, -0.85), Vector3(-0.2, -0.3, -1.0), Vector3(0.5, -0.2, -0.85), Vector3(0.2, -0.3, -1.0), -12.0],
	"coins": [Vector3(-0.35, 0.05, -0.9), Vector3(-0.1, 0.15, -1.0), Vector3(0.75, 0.6, 0.4), Vector3(0.15, 0.8, 0.7), 10.0],
	"coins_go": [Vector3(-0.5, -0.6, 0.35), Vector3(-0.2, -0.5, -0.8), Vector3(0.1, 0.05, -1.0), Vector3(-0.3, -0.35, -0.9), -18.0],
	"aim": [Vector3(-0.3, -0.1, -0.9), Vector3(0.6, 0.15, -0.8), Vector3(0.2, 0.14, -1.0), Vector3(-0.08, 0.06, -1.0), -10.0],
	"aim_go": [Vector3(-0.3, -0.05, -0.9), Vector3(0.6, 0.25, -0.8), Vector3(0.25, 0.45, -0.9), Vector3(0.0, 0.75, -0.7), 6.0],
	"ram": [Vector3(-0.5, -0.5, 0.7), Vector3(-0.1, -0.4, -0.9), Vector3(0.15, 0.3, -1.0), Vector3(0.0, 0.28, -1.0), -20.0],
	"ram_go": [Vector3(-0.5, -0.5, 0.7), Vector3(-0.1, -0.4, -0.9), Vector3(0.15, 0.3, -1.0), Vector3(0.0, 0.28, -1.0), -26.0],
}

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
	elif _w <= 0.0:
		active = false
		return
	var w := smoothstep(0.0, 1.0, _w)
	_tilt("spine", _back * 0.5 * w)
	_tilt("chest", _back * 0.6 * w)
	_tilt("head", -_back * 0.5 * w)
	_aim("upper_arm.L", "forearm.L", _dirs[0], w)
	_aim("forearm.L", "hand.L", _dirs[1], w)
	_aim("upper_arm.R", "forearm.R", _dirs[2], w)
	_aim("forearm.R", "hand.R", _dirs[3], w)


func _process_modification() -> void:
	pass
