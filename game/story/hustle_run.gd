extends RefCounted
## The run: every job, line, raid or score attack finished without being dropped adds to it, and each one
## in it pays 5 % more and is a little harder. The same thing twice in a row adds nothing.
## A phone or line that was just done has gone cold for a while and pays half; one phone is hot and pays more.

const STEP := 0.05
const TOP := 10 ## the pay stops growing here, the count does not
const COLD := 420.0 ## seconds of play
const COLD_PAY := 0.5
const HOT_PAY := 1.5
const HOT_FOR := 300.0
const MARKS: Dictionary = {5: 500, 10: 1500, 15: 2500, 20: 4000}

static func state() -> Dictionary:
	var s: Dictionary = G.collectibles.get("run", {})
	if s.is_empty():
		s = {"n": 0, "best": 0, "last": "", "clock": 0.0, "cold": {}, "hot": "", "hot_until": 0.0}
		G.collectibles["run"] = s
	return s

static func length() -> int:
	return int(state()["n"])

static func best() -> int:
	return int(state()["best"])

static func bonus() -> float:
	return 1.0 + STEP * mini(length(), TOP)

## Moves the clock on and the hot phone about. `kinds` are the job types.
static func tick(delta: float, kinds: Array[String]) -> void:
	var s := state()
	s["clock"] = float(s["clock"]) + delta
	if s["hot"] == "" or float(s["clock"]) > float(s["hot_until"]):
		_move_hot(kinds)

static func _move_hot(kinds: Array[String]) -> void:
	var s := state()
	var open := kinds.filter(func(k: String) -> bool: return k != s["hot"] and k != s["last"] and not cold("job_" + k))
	if open.is_empty():
		open = kinds.filter(func(k: String) -> bool: return k != s["hot"])
	s["hot"] = open.pick_random()
	s["hot_until"] = float(s["clock"]) + HOT_FOR

static func hot() -> String:
	return str(state()["hot"])

static func cold(kind: String) -> bool:
	return cold_for(kind) > 0.0

## Seconds until it pays in full again.
static func cold_for(kind: String) -> float:
	var s := state()
	var at: Variant = (s["cold"] as Dictionary).get(kind)
	return 0.0 if at == null else maxf(0.0, float(at) + COLD - float(s["clock"]))

static func rate(kind: String) -> float:
	if cold(kind):
		return COLD_PAY
	return HOT_PAY if kind == "job_" + hot() else 1.0

## Finished one. True when it made the run longer.
static func done(kind: String, kinds: Array[String]) -> bool:
	var s := state()
	var fresh: bool = kind != s["last"]
	(s["cold"] as Dictionary)[kind] = s["clock"]
	s["last"] = kind
	if kind == "job_" + hot():
		_move_hot(kinds)
	if not fresh:
		return false
	s["n"] = int(s["n"]) + 1
	var n := int(s["n"])
	s["best"] = maxi(n, int(s["best"]))
	var prize := int(MARKS.get(n, 4000 if n > 20 and n % 5 == 0 else 0))
	if prize > 0:
		G.add_money(prize)
		G.toast.emit("%d in a row  +$%s" % [n, Missions.commas(prize)], "money")
	elif n >= 2:
		G.toast.emit("%d in a row. The next one pays +%d%%" % [n, roundi((bonus() - 1.0) * 100.0)], "good")
	return true

## Dropped, or a job gone wrong.
static func broken() -> void:
	var s := state()
	if int(s["n"]) >= 2:
		G.toast.emit("Your run ends at %d. Best: %d" % [s["n"], s["best"]], "bad")
	s["n"] = 0
	s["last"] = ""
