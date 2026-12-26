extends "res://tests/play.gd"
## Watches the play bot and lists where the rider's pose moves faster than a body can: joints in the rider's own frame,
## frame by frame. Also how long he holds still while riding.
##   godot --headless --fixed-fps 60 --script res://tests/measure_snaps.gd   SCENES=cut,mega,loop SECS=12
## TRACE=8 also prints the frames round anything over that many times the limit.
## Prints "SNAP .." per burst (worst joint over its limit), "WORST .." totals per kind of blend, "HELD .." still spells.

const JOINTS := {"head": 0.075, "hips": 0.065, "hand.L": 0.17, "hand.R": 0.17, "foot.L": 0.13, "foot.R": 0.13, "shin.L": 0.11, "shin.R": 0.11}
const KNEE := 16.0 ## degrees a frame
const BACK := 9.0
const NAMES := ["ground", "air", "grind", "manual", "wall", "skitch", "bail"]

var _was := {}
var _ring: Array = []
var _after := 0
var _frame := 0
var _hist: Array = [] ## [frame, state] of each change
var _burst := {}
var _bursts: Array = []
var _still_n := 0
var _last_state := 0
var _from := 0
var _since := 999


var _scene_name := ""


func _scene(name: String, c: Dictionary) -> void:
	_scene_name = name
	await super(name, c)


func _run() -> void:
	process_frame.connect(_look)
	await super()


func _look() -> void:
	if s == null or not is_instance_valid(s) or not driving or paused or clock < 1.0:
		_was = {}
		return
	var v: Node3D = main.get("visual")
	var hero: Node3D = v.get("hero")
	var state: int = s.get("state")
	_frame += 1
	_since += 1
	if state != _last_state:
		_from = _last_state
		_last_state = state
		_since = 0
	var inv := Transform3D(Basis.IDENTITY, -v.global_position) # world axes: a turn of the frame with him in it is no move
	var now := {"at": s.global_position}
	var p := {}
	for n: String in ["head", "neck", "hips", "hand.L", "hand.R", "foot.L", "foot.R", "shin.L", "shin.R", "thigh.L", "thigh.R"]:
		p[n] = inv * (hero.global_transform * (hero.call("bone_position", n) as Vector3))
	for n: String in JOINTS:
		now[n] = p[n]
	for side: String in ["L", "R"]:
		now["knee" + side] = rad_to_deg((p["shin." + side] - p["thigh." + side]).angle_to(p["foot." + side] - p["shin." + side]))
	now["back"] = rad_to_deg((p.neck - p.hips).angle_to(v.global_basis.y))
	if _was.is_empty() or (now.at as Vector3).distance_to(_was.at) > 1.0:
		_was = now
		return
	var line := "  p%d f %d %s %.1f|%s land %.2f pop %.2f air %.2f sk %.2f bail %.2f act '%s' back %.0f knees %.0f %.0f" % [Engine.get_process_frames(), _frame, NAMES[state], clock, _scene_name, v.get("_land_t"), v.get("_pop_t"), v.get("_air_clock"), v.get("_sk_w"), v.get("_bail"), v.get("_act"), now.back, now.kneeL, now.kneeR]
	for n: String in ["head", "hips", "shin.L", "foot.L", "foot.R", "hand.L"]:
		line += "  %s %.2v" % [n, now[n]]
	_ring.append(line + " up %.2v z %.2v" % [v.global_basis.y, v.global_basis.z])
	if _ring.size() > 4:
		_ring.pop_front()
	if _after > 0:
		_after -= 1
		print(_ring.back())
	var worst := 0.0
	var what := ""
	var moved := 0.0
	for n: String in JOINTS:
		var d: float = (now[n] as Vector3).distance_to(_was[n])
		moved = maxf(moved, d)
		if d / JOINTS[n] > worst:
			worst = d / JOINTS[n]
			what = "%s %.2fm" % [n, d]
	for k: Array in [["kneeL", KNEE], ["kneeR", KNEE], ["back", BACK]]:
		var d: float = absf(now[k[0]] - _was[k[0]])
		if d / k[1] > worst:
			worst = d / k[1]
			what = "%s %.0fdeg" % [k[0], d]
	_was = now
	if moved < 0.004 and state != 6:
		_still_n += 1
	else:
		if _still_n > 30:
			print("HELD %.1fs %s ended frame %d" % [_still_n / 60.0, NAMES[_last_state], _frame])
		_still_n = 0
	if worst > 1.0:
		var kind: String = "%s>%s" % [NAMES[_from], NAMES[state]] if _since < 45 else "in " + NAMES[state]
		if not _burst.is_empty() and _frame - int(_burst.frame) < 12:
			_burst.frame = _frame
			if worst <= float(_burst.worst):
				return
		else:
			_burst = {}
			_bursts.append(_burst)
		if OS.has_environment("TRACE") and worst > float(OS.get_environment("TRACE")):
			_after = 3
			print("TRACE x%.1f %s\n%s" % [worst, what, "\n".join(PackedStringArray(_ring))])
		_burst.merge({"worst": worst, "what": what, "kind": kind, "frame": _frame, "since": _since, "clock": clock, "scene": _scene_name,
			"note": "%s|%s land %.2f" % [s.get("flip_kind"), s.get("grind_kind"), v.get("_land_t")]}, true)


func _finalize() -> void:
	_bursts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.worst > b.worst)
	var kinds := {}
	for b: Dictionary in _bursts:
		var k: Array = kinds.get_or_add(b.kind, [0, 0.0])
		k[0] += 1
		k[1] = maxf(k[1], b.worst)
	for b: Dictionary in _bursts.slice(0, 30):
		print("SNAP x%.2f %-14s %-16s since %3d %s t %.1f f %d %s" % [b.worst, b.kind, b.what, b.since, b.scene, b.clock, b.frame, b.note])
	for k: String in kinds:
		print("WORST %-16s n=%d max x%.2f" % [k, kinds[k][0], kinds[k][1]])
	print("TOTAL bursts=%d frames=%d" % [_bursts.size(), _frame])
