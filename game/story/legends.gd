class_name LegendLines
extends Node3D
## Twelve hand-placed gap and grind challenges. Skate through a start mark, hit every point,
## grind the metres, don't bail. Best score is saved per line.
## Rolling over a start only offers it: a prompt with the button. The card, the clock and the marker change when he
## presses it, picked the line on the map, or is half through its grind anyway. Until then `active` stays -1,
## the ride is only counted, and whoever rides the whole line without a word still gets it.

enum { GRIND_STATE = 2, AIR_STATE = 1, BAIL_STATE = 6 }

const CLEAR_CASH := 500
const AGAIN_CASH: Array[int] = [0, 150, 200, 300] ## riding a line he has cleared before, by its medal; half while it is cold
const FIRST_AFTER := "m3" ## before this mission is done nothing but the button starts a line
const OFFER_TIME := 2.5
const Run := preload("res://story/hustle_run.gd")
const MEDAL_NAMES: Array[String] = ["", "bronze", "silver", "gold"]
const MEDAL_CASH: Array[int] = [0, 0, 250, 500] ## on top of CLEAR_CASH
const LINES: Array[Dictionary] = [
	{"name": "Spawn Statement", "start": Vector3(0, 0.2, 29.5), "via": [Vector3(0, -1, -20)], "grind": 20.0, "air": 0.0, "time": 15.0},
	{"name": "Loop Legend", "start": Vector3(49, 0.2, 44), "via": [], "grind": 120.0, "air": 0.0, "time": 30.0},
	{"name": "Mega Drop", "start": Vector3(151, 16.1, -84), "via": [Vector3(122, 0.2, -84)], "grind": 0.0, "air": 0.6, "time": 15.0, "tip": "flip, then grab"},
	{"name": "Drain Surfer", "start": Vector3(-125, -4.9, 132), "via": [Vector3(-125, -5, 0), Vector3(-125, -5, -132)], "grind": 0.0, "air": 0.0, "time": 35.0, "tip": "kickflips on the way"},
	{"name": "Rim Reaper", "start": Vector3(-111, 0.2, 12), "via": [], "grind": 40.0, "air": 0.0, "time": 12.0},
	{"name": "Fourteen Down", "start": Vector3(100, 6.1, -128), "via": [Vector3(100, 3.1, -107)], "grind": 5.0, "air": 0.2, "time": 10.0},
	{"name": "Container Cargo", "start": Vector3(82, 0.2, 100), "via": [], "grind": 8.0, "air": 0.2, "time": 12.0},
	{"name": "Alley Ambassador", "start": Vector3(-25, 6.1, -112), "via": [Vector3(20, 6.1, -114)], "grind": 10.0, "air": 0.0, "time": 15.0},
	{"name": "Shoe HQ Lap", "start": Vector3(-14, 0.2, 116), "via": [Vector3(-6, 0.2, 86), Vector3(14, 0.2, 94), Vector3(6, 0.2, 125)], "grind": 0.0, "air": 0.0, "time": 25.0, "tip": "kickflips on the way"},
	{"name": "Bowl Shark", "start": Vector3(0, 0.2, -9), "via": [Vector3(0, -2, -36)], "grind": 8.0, "air": 0.0, "time": 15.0, "rail_first": true, "lip": Vector3(0, 0.2, -17), "tip": "stay on the lip, then drop in"},
	{"name": "Pipe Dream", "start": Vector3(132, 0.2, 112), "via": [], "grind": 0.0, "air": 2.0, "time": 20.0, "tip": "flip, then grab"},
	{"name": "South Stairs Special", "start": Vector3(0, 2.0, 46), "via": [Vector3(0, 0.2, 29)], "grind": 4.0, "air": 0.0, "time": 10.0, "tip": "flip onto the rail"},
]

signal medal_won(index: int, medal: int)
signal ridden(index: int) ## a line was finished, new or old

var active := -1 ## the line he is on, card and all
var hold := false ## a raid is on: no line starts now
var score := 0.0
var _time := 0.0
var _grind := 0.0
var _air := 0.0
var _via := 0
var _banked := 0
var _armed := -1 ## line whose start we are standing in, so it cannot re-trigger
var _hud_t := 0.0
var _last := Vector3.ZERO
var _trying := -1 ## the line being counted, announced or not
static var on_the_pipe := false ## counting a line that is all swings at one spot: the yard's crew lets him ride it (Combat.hurt)
var _offered := -1 ## the start he has just rolled over
var _offer_left := 0.0
var _was_held := true
var _prompted := false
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

## What the next medal takes: "silver at 4,500, gold at 9,000", or how much is missing once he has a score. "" after gold.
static func next_target(index: int) -> String:
	var had := best(index)
	var m := medal_for(index, had)
	if m >= 3:
		return ""
	var t := targets(index)
	return "%s needs %s more" % [MEDAL_NAMES[m + 1], Missions.commas(t[m] - had)] if m > 0 else "silver at %s, gold at %s" % [Missions.commas(t[1]), Missions.commas(t[2])]

func stop(why: String) -> void:
	_trying = -1
	on_the_pipe = false
	_show_offer(-1)
	if active < 0:
		return
	active = -1
	if why != "":
		G.toast.emit(why, "bad")
	G.mission_objective.emit("", -1.0)
	G.mission_timer.emit(-1.0)

func tick(pos: Vector3, state: int, speed: float, moved: float, delta: float, may_start: bool = true) -> void:
	# a respawn or retry teleport ends the attempt
	if pos.distance_to(_last) > 60.0 * delta + 3.0:
		stop("")
	_last = pos
	var pressed := _pressed()
	var inside := -1
	for i in LINES.size():
		var s: Vector3 = LINES[i]["start"]
		if absf(s.y - pos.y) < 2.5 and Vector2(s.x - pos.x, s.z - pos.z).length_squared() < 6.25:
			inside = i
			break
	if inside < 0:
		_armed = -1
	elif may_start and not hold and active < 0 and inside != _armed and speed > 3.0:
		_armed = inside
		_show_offer(inside)
		if _trying != inside or not _to_and_fro(inside):
			_count(inside if G.missions_done.has(FIRST_AFTER) else -1) # a beginner has one thing to do at a time
		if _picked(inside):
			_begin(inside)
	if _offered >= 0:
		_offer_left -= delta
		if pressed:
			_begin(_offered)
		elif _offer_left <= 0.0 or not may_start or hold:
			_show_offer(-1)
	if _trying < 0:
		return
	var line := LINES[_trying]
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
	if active < 0 and float(line["grind"]) > 0.0 and _grind >= float(line["grind"]) * 0.5:
		_announce() # nobody grinds that far by accident
	if active < 0:
		return
	_hud_t -= delta
	if _hud_t <= 0.0:
		_hud_t = 0.1
		G.mission_objective.emit(checklist(), -1.0)
		G.mission_timer.emit(_time)

## The button went down since the last tick, and nobody else is asking for it here.
func _pressed() -> bool:
	var p := G.player
	var held := false
	if p != null and p.get("use_virtual_input") == true:
		held = float((p.get("virtual_input") as Dictionary).get("interact", 0.0)) > 0.5
	else:
		held = Input.is_action_pressed("interact")
	var now := held and not _was_held
	_was_held = held
	return now and _host_prompt() == ""

## What Missions itself has at the foot of the screen; that button is not ours then.
func _host_prompt() -> String:
	var host := get_parent() as Missions
	return host._prompt if host else ""

## He set the marker on this start from the map.
func _picked(i: int) -> bool:
	var host := get_parent() as Missions
	return host != null and host._pin != Vector3.INF and host._pin.distance_to(LINES[i]["start"]) < 3.0

func _show_offer(i: int) -> void:
	_offered = i
	_offer_left = OFFER_TIME
	if i < 0 and not _prompted:
		return
	var host := get_parent() as Missions
	var hud := host.get_parent().get_node_or_null(^"Hud") if host and host.get_parent() else null
	if hud == null or not hud.has_method("set_prompt") or _host_prompt() != "":
		_prompted = false
		return
	if i >= 0:
		hud.call("set_prompt", "interact", "Legend Line: %s" % LINES[i]["name"])
	elif _prompted:
		hud.call("set_prompt", "", "")
	_prompted = i >= 0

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
	var medal := medal_for(active, best(active))
	if medal in [1, 2]: # cleared before: now it is about the score, so show it growing
		out += "  score %d/%d" % [int(_total()), targets(active)[medal]]
	if medal < 3 and line.has("tip"): # a clean ride alone falls short of silver here
		out += "  %s %s" % ["For silver:" if medal == 1 else "For gold:", tip(active, medal)] if medal > 0 else "  Silver %s: %s" % [Missions.commas(targets(active)[1]), tip(active, 1)]
	if best(active) > 0:
		var next := next_target(active)
		out += "  Best %s%s" % [Missions.commas(best(active)), ", " + next if next != "" else ""]
	return out

## The next marker to pass, or INF.
func next_point() -> Vector3:
	if active < 0:
		return Vector3.INF
	var via: Array = LINES[active]["via"]
	if LINES[active].get("rail_first", false) and _grind < float(LINES[active]["grind"]) and _rail_at != Vector3.INF:
		return _rail_at # past the marker there is no speed left for the lip
	if _via < via.size():
		return via[_via]
	return _rail_at if _grind < float(LINES[active]["grind"]) else Vector3.INF

## The nearest long rail or ledge to the start.
static func _first_rail(line: Dictionary) -> Vector3:
	var best := Vector3.INF
	if float(line["grind"]) <= 0.0 or G.city == null:
		return best
	var from: Vector3 = line.get("lip", line["start"]) # the spawn rail runs right over the start of Bowl Shark
	for r: Rail in G.city.get("rails"):
		if r.kind == "curb" or r.kind == "post" or r.length < 6.0:
			continue
		var at: Vector3 = r.closest(from)["point"]
		if absf(at.y - from.y) < 3.0 and at.distance_to(from) < minf(30.0, best.distance_to(from)):
			best = at
	return best

## All of it is air at one spot: every swing of the half pipe comes back over the start, and that is not a new try.
static func _to_and_fro(i: int) -> bool:
	return (LINES[i]["via"] as Array).is_empty() and float(LINES[i]["grind"]) <= 0.0

## Start counting line `i` from here; -1 counts nothing.
func _count(i: int) -> void:
	_trying = i
	on_the_pipe = i >= 0 and _to_and_fro(i)
	score = 0.0
	_grind = 0.0
	_air = 0.0
	_via = 0
	_banked = 0
	if i >= 0:
		_time = LINES[i]["time"]

## He wants it: full clock, and what he has done since the start still counts.
func _begin(i: int) -> void:
	if _trying != i:
		_count(i)
	_time = LINES[i]["time"]
	_announce()

func _announce() -> void:
	active = _trying
	_show_offer(-1)
	_hud_t = 0.0
	_rail_at = _first_rail(LINES[active])

## Distance, air, seconds left, combos banked on the way and the one still running.
func _total() -> float:
	var tricks: Variant = G.player.get("tricks") if G.player else null
	var running := float(tricks.call("total")) if tricks is Object and (tricks as Object).has_method("total") else 0.0
	return score + _banked + running + _time * 100.0

func _finish() -> void:
	var i := _trying
	var total := int(_total())
	var old := best(i)
	stop("")
	var was := medal_for(i, old)
	var now := medal_for(i, maxi(total, old))
	var cash := CLEAR_CASH if old == 0 else StreetJobs.round_pay(AGAIN_CASH[maxi(1, was)] * Run.rate("line_%d" % i) * Run.bonus())
	for k in range(was + 1, now + 1):
		cash += MEDAL_CASH[k]
	if cash > 0:
		G.add_money(cash)
	G.collectibles["legend_%d" % i] = maxi(total, old)
	var cleared := 0
	for k in LINES.size():
		cleared += 1 if best(k) > 0 else 0
	G.collected.emit("legend", cleared, LINES.size())
	G.toast.emit("%s: %s %s%s%s" % [LINES[i]["name"], Missions.commas(total), MEDAL_NAMES[medal_for(i, total)].to_upper(), "  +$%d" % cash if cash > 0 else "", _missing(i, total)], "good")
	ridden.emit(i)
	medal_won.emit(i, now if now > was else 0)
	G.save_game()

## The simple tricks that bring silver on this line; gold takes a combo that never stops.
static func tip(index: int, medal: int) -> String:
	return "link it all with manuals" if medal >= 2 else str(LINES[index].get("tip", "flip onto the rail"))

## "  Silver needs 940 more: add a flip", from what this ride was short of.
static func _missing(index: int, total: int) -> String:
	var m := medal_for(index, maxi(total, best(index)))
	if m >= 3:
		return ""
	var gap := targets(index)[m] - maxi(total, best(index))
	return ".  %s needs %s more: %s" % [MEDAL_NAMES[m + 1].capitalize(), Missions.commas(gap), tip(index, m)]
