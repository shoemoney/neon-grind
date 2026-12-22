class_name LegendLines
extends Node3D
## Twelve hand-placed gap and grind challenges. Skate through a start mark, hit every point,
## grind the metres, don't bail. Best score is saved per line.

enum { GRIND_STATE = 2, AIR_STATE = 1, BAIL_STATE = 6 }

const CLEAR_CASH := 500
const MEDAL_NAMES: Array[String] = ["", "bronze", "silver", "gold"]
const MEDAL_CASH: Array[int] = [0, 0, 250, 500] ## on top of CLEAR_CASH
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

signal medal_won(index: int, medal: int)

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
var _shown := false
var _mine := false ## he is really riding it, not just passing through the start
var _rail_at := Vector3.INF ## where the grinding starts, for lines without markers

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

## Points for bronze (the clear itself), silver and gold.
static func targets(index: int) -> Array[int]:
	var l: Dictionary = LINES[index]
	var par := float(l["grind"]) * 100.0 + float(l["air"]) * 500.0 + float(l["time"]) * 40.0
	return [0, int(ceilf((par + 1500.0) / 500.0) * 500.0), int(ceilf((par * 1.25 + 5000.0) / 500.0) * 500.0)]

static func medal_for(index: int, points: int) -> int:
	if points <= 0:
		return 0
	var t := targets(index)
	return 3 if points >= t[2] else (2 if points >= t[1] else 1)

## "silver at 4,500", or "" once gold is in.
static func next_target(index: int) -> String:
	var m := medal_for(index, best(index))
	if m >= 3:
		return ""
	var t := targets(index)
	return "%s at %s" % [MEDAL_NAMES[m + 1], Missions.commas(t[m])] if m > 0 else "silver at %s, gold at %s" % [Missions.commas(t[1]), Missions.commas(t[2])]

func stop(why: String) -> void:
	if active < 0:
		return
	active = -1
	if not _shown:
		return
	_shown = false
	if why != "" and _mine:
		G.toast.emit(why, "bad")
	G.mission_objective.emit("", -1.0)
	G.mission_timer.emit(-1.0)

func tick(pos: Vector3, state: int, speed: float, moved: float, delta: float, may_start: bool = true) -> void:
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
	elif may_start and inside != active and inside != _armed and speed > 3.0:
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
	_mine = _mine or _committed(line)
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.1
		G.mission_objective.emit(checklist(), -1.0)
		G.mission_timer.emit(_time)

## The HUD (Hud.parse_objective) makes a card of this: the name, a ticked row per part, then what it is worth.
func checklist() -> String:
	var line := LINES[active]
	var out := "Legend Line: %s" % line["name"]
	if float(line["grind"]) > 0.0:
		out += "  grind %d/%d m" % [mini(int(_grind), int(line["grind"])), int(line["grind"])]
	if float(line["air"]) > 0.0:
		out += "  air %.1f/%.1f s" % [minf(_air, line["air"]), float(line["air"])]
	var marks: int = (line["via"] as Array).size()
	if marks > 0:
		out += "  points %d/%d" % [_via, marks]
	if best(active) > 0:
		var next := next_target(active)
		out += "  Best %s%s" % [Missions.commas(best(active)), ", " + next if next != "" else ""]
	return out

## The next marker to pass, or INF.
func next_point() -> Vector3:
	if active < 0 or not _shown:
		return Vector3.INF
	var via: Array = LINES[active]["via"]
	if _via < via.size():
		return via[_via]
	return _rail_at if _grind < float(LINES[active]["grind"]) else Vector3.INF

## The nearest long rail or ledge to the start.
static func _first_rail(line: Dictionary) -> Vector3:
	var best := Vector3.INF
	if float(line["grind"]) <= 0.0 or G.city == null:
		return best
	var from: Vector3 = line["start"]
	for r: Rail in G.city.get("rails"):
		if r.kind == "curb" or r.kind == "post" or r.length < 6.0:
			continue
		var at: Vector3 = r.closest(from)["point"]
		if absf(at.y - from.y) < 3.0 and at.distance_to(from) < minf(30.0, best.distance_to(from)):
			best = at
	return best

func _begin(i: int) -> void:
	active = i
	score = 0.0
	_grind = 0.0
	_air = 0.0
	_via = 0
	_banked = 0
	_time = LINES[i]["time"]
	_shown = true
	_hud_t = 0.0
	_mine = false
	_rail_at = _first_rail(LINES[i])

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
	var was := medal_for(i, old)
	var now := medal_for(i, maxi(total, old))
	var cash := CLEAR_CASH if old == 0 else 0
	for k in range(was + 1, now + 1):
		cash += MEDAL_CASH[k]
	if cash > 0:
		G.add_money(cash)
	G.collectibles["legend_%d" % i] = maxi(total, old)
	var cleared := 0
	for k in LINES.size():
		cleared += 1 if best(k) > 0 else 0
	G.collected.emit("legend", cleared, LINES.size())
	var next := next_target(i)
	G.toast.emit("%s: %s %s%s%s" % [LINES[i]["name"], Missions.commas(total), MEDAL_NAMES[medal_for(i, total)].to_upper(), "  +$%d" % cash if cash > 0 else "", ".  " + next.left(1).to_upper() + next.substr(1) if next != "" else ""], "good")
	medal_won.emit(i, now if now > was else 0)
	G.save_game()
