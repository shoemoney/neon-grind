class_name LegendLines
extends Node3D
## Twelve hand-placed gap and grind challenges. Skate through a start mark, hit every point,
## grind the metres, don't bail. Best score is saved per line.

enum { GRIND_STATE = 2, AIR_STATE = 1, BAIL_STATE = 6 }

const CLEAR_CASH := 1000
const LINES: Array[Dictionary] = [
	{"name": "Spawn Statement", "start": Vector3(0, 0.2, 29.5), "via": [Vector3(0, -1, -20)], "grind": 20.0, "air": 0.0, "time": 15.0},
	{"name": "Loop Legend", "start": Vector3(49, 0.2, 44), "via": [], "grind": 120.0, "air": 0.0, "time": 30.0},
	{"name": "Mega Drop", "start": Vector3(151, 16.1, -84), "via": [Vector3(122, 0.2, -84)], "grind": 0.0, "air": 0.6, "time": 15.0},
	{"name": "Drain Surfer", "start": Vector3(-125, -4.9, 132), "via": [Vector3(-125, -5, 0), Vector3(-125, -5, -132)], "grind": 0.0, "air": 0.0, "time": 35.0},
	{"name": "Rim Reaper", "start": Vector3(-111, 0.2, 12), "via": [], "grind": 40.0, "air": 0.0, "time": 12.0},
	{"name": "Fourteen Down", "start": Vector3(100, 6.1, -128), "via": [Vector3(100, 3.1, -107)], "grind": 5.0, "air": 0.2, "time": 10.0},
	{"name": "Container Cargo", "start": Vector3(82, 0.2, 100), "via": [], "grind": 8.0, "air": 0.2, "time": 12.0},
	{"name": "Alley Ambassador", "start": Vector3(-25, 6.1, -112), "via": [Vector3(20, 6.1, -114)], "grind": 10.0, "air": 0.0, "time": 15.0},
	{"name": "Shoe HQ Lap", "start": Vector3(-14, 0.2, 116), "via": [Vector3(-6, 0.2, 86), Vector3(14, 0.2, 94), Vector3(6, 0.2, 125)], "grind": 0.0, "air": 0.0, "time": 25.0},
	{"name": "Bowl Shark", "start": Vector3(0, 0.2, -9), "via": [Vector3(0, -2, -36)], "grind": 8.0, "air": 0.0, "time": 15.0},
	{"name": "Pipe Dream", "start": Vector3(132, 0.2, 112), "via": [], "grind": 0.0, "air": 2.0, "time": 20.0},
	{"name": "South Stairs Special", "start": Vector3(0, 2.0, 46), "via": [Vector3(0, 0.2, 29)], "grind": 4.0, "air": 0.0, "time": 10.0},
]

var active := -1
var score := 0.0
var _time := 0.0
var _grind := 0.0
var _air := 0.0
var _via := 0
var _banked := 0
var _armed := -1 ## line whose start we are standing in, so it cannot re-trigger
var _hud_t := 0.0
var _last := Vector3.ZERO
var _shown := false ## stays silent until the player is actually performing the line

func _ready() -> void:
	G.combo_banked.connect(func(total: int, _line: String) -> void: _banked += total)
	G.bailed.connect(func() -> void: stop(""))
	for l in LINES:
		var n := Markers.side_ring()
		n.position = l["start"]
		n.scale = Vector3.ONE * 0.7
		add_child(n)

static func best(index: int) -> int:
	return int(G.collectibles.get("legend_%d" % index, 0))

func stop(why: String) -> void:
	if active < 0:
		return
	active = -1
	if not _shown:
		return
	_shown = false
	if why != "":
		G.toast.emit(why, "bad")
	G.mission_objective.emit("", -1.0)
	G.mission_timer.emit(-1.0)

func tick(pos: Vector3, state: int, speed: float, moved: float, delta: float) -> void:
	# a respawn or retry teleport ends the attempt
	if pos.distance_to(_last) > 60.0 * delta + 3.0:
		stop("")
	_last = pos
	var inside := -1
	for i in LINES.size():
		var s: Vector3 = LINES[i]["start"]
		if absf(s.y - pos.y) < 2.5 and Vector2(s.x - pos.x, s.z - pos.z).length_squared() < 6.25:
			inside = i
			break
	if inside < 0:
		_armed = -1
	elif inside != active and inside != _armed and speed > 3.0:
		stop("")
		_armed = inside
		_begin(inside)
	if active < 0:
		return
	var line := LINES[active]
	_time -= delta
	if _time <= 0.0:
		stop("%s: too slow" % line["name"])
		return
	if state == GRIND_STATE:
		_grind += moved
		score += moved * 100.0
	elif state == AIR_STATE:
		_air += delta
		score += delta * 500.0
	var via: Array = line["via"]
	if _via < via.size():
		var v: Vector3 = via[_via]
		if Vector2(v.x - pos.x, v.z - pos.z).length() < 5.0 and absf(v.y - pos.y) < 6.0:
			_via += 1
	if _via >= via.size() and _grind >= float(line["grind"]) and _air >= float(line["air"]) and state != AIR_STATE and state != BAIL_STATE:
		_finish()
		return
	if not _shown:
		if not _committed(line):
			return
		_shown = true
		_hud_t = 0.0
		G.toast.emit("Legend Line: %s  best %d" % [line["name"], best(active)], "info")
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.1
		var need := ""
		if float(line["grind"]) > 0.0:
			need += "  grind %d/%d m" % [int(_grind), int(line["grind"])]
		if float(line["air"]) > 0.0:
			need += "  air %.1f/%.1f s" % [_air, float(line["air"])]
		if not via.is_empty():
			need += "  points %d/%d" % [_via, via.size()]
		G.mission_objective.emit("Legend Line: %s%s" % [line["name"], need], -1.0)
		G.mission_timer.emit(_time)

func _begin(i: int) -> void:
	active = i
	score = 0.0
	_grind = 0.0
	_air = 0.0
	_via = 0
	_banked = 0
	_time = LINES[i]["time"]
	_shown = false

## Half the grind, the whole air, or the first point: rolling over the start is not enough.
func _committed(line: Dictionary) -> bool:
	if float(line["grind"]) > 0.0:
		return _grind >= float(line["grind"]) * 0.5
	if float(line["air"]) > 0.0:
		return _air >= float(line["air"])
	return _via >= 1

func _finish() -> void:
	var i := active
	var total := int(score + _banked + _time * 100.0)
	var old := best(i)
	stop("")
	if old == 0:
		G.add_money(CLEAR_CASH)
	G.collectibles["legend_%d" % i] = maxi(total, old)
	var cleared := 0
	for k in LINES.size():
		cleared += 1 if best(k) > 0 else 0
	G.collected.emit("legend", cleared, LINES.size())
	G.toast.emit("%s: %d%s" % [LINES[i]["name"], total, "  NEW BEST" if total > old else ""], "good")
	G.save_game()
