class_name Dailies
extends Node
## Three challenges a day, picked from the date alone: no server, the same for everyone, and never a
## penalty for a missed day. Each one feeds another system (turf, heat, jobs, lines).

const BONUS := 1000
const STREAK_LOOK := 3 ## days in a row for the "Regular" look
## One of each group a day. kind: what add() counts. "best" keeps the highest single value instead of a sum.
const POOL: Array = [
	[
		{"id": "combo_5k", "kind": "combo", "need": 5000, "best": true, "reward": 400, "text": "Bank one 5,000 combo"},
		{"id": "combo_12k", "kind": "combo", "need": 12000, "best": true, "reward": 700, "text": "Bank one 12,000 combo"},
		{"id": "grind_400", "kind": "grind", "need": 400, "reward": 500, "text": "Grind 400 metres"},
		{"id": "air_2", "kind": "air", "need": 2, "best": true, "reward": 500, "text": "Stay in the air for 2 seconds"},
		{"id": "manual_40", "kind": "manual", "need": 40, "reward": 400, "text": "Manual for 40 seconds in all"},
	],
	[
		{"id": "down_12", "kind": "down", "need": 12, "reward": 500, "text": "Drop 12 of Voss's people"},
		{"id": "hot_600", "kind": "hot", "need": 600, "best": true, "reward": 600, "text": "Get away with $600 of hot money"},
		{"id": "escape_2", "kind": "escape", "need": 2, "reward": 500, "text": "Shake off Nova twice"},
	],
	[
		{"id": "job_2", "kind": "job", "need": 2, "reward": 500, "text": "Finish 2 street jobs"},
		{"id": "medal_1", "kind": "medal", "need": 1, "reward": 500, "text": "Win a medal", "where": "On a Legend Line or in a score attack. "},
		{"id": "tag_3", "kind": "tag", "need": 3, "reward": 400, "text": "Paint 3 walls, or beat off a raid"},
	],
]

signal streak_grew(days: int)

var day_number := -1 ## tests set this; -1 reads the clock
var _picked: Array[Dictionary] = []
var _picked_day := -1

func today() -> int:
	if day_number >= 0:
		return day_number
	var zone: int = Time.get_time_zone_from_system()["bias"]
	return int((Time.get_unix_time_from_system() + zone * 60) / 86400.0)

func _state() -> Dictionary:
	var day := today()
	var s: Dictionary = G.collectibles.get("daily", {})
	if int(s.get("day", -1)) != day:
		s = {"day": day, "have": [0, 0, 0], "done": [false, false, false], "streak": s.get("streak", 0), "last": s.get("last", -1)}
		G.collectibles["daily"] = s
	return s

func picks() -> Array[Dictionary]:
	var day := today()
	if day != _picked_day:
		_picked_day = day
		_picked.clear()
		for i in POOL.size():
			var group: Array = POOL[i]
			# a plain walk through the group: nothing repeats until everything has been up once
			_picked.append(group[(day + i) % group.size()])
	return _picked

func streak() -> int:
	var s := _state()
	return int(s["streak"]) if int(s["last"]) >= today() - 1 else 0

func add(kind: String, amount: float) -> void:
	if amount <= 0.0 or G.missions_done.is_empty(): # nothing pops up during the tutorial
		return
	var list := picks()
	for i in list.size():
		var c := list[i]
		if c["kind"] != kind:
			continue
		var s := _state()
		if s["done"][i]:
			continue
		var have: float = s["have"][i]
		s["have"][i] = maxf(have, amount) if c.get("best", false) else have + amount
		if float(s["have"][i]) >= float(c["need"]):
			_finish(s, i, c)

func _finish(s: Dictionary, i: int, c: Dictionary) -> void:
	s["done"][i] = true
	G.add_money(int(c["reward"]))
	G.toast.emit("Today: %s  +$%d" % [c["text"], c["reward"]], "good")
	var count: int = (s["done"] as Array).count(true)
	G.collected.emit("today", count, 3)
	if count == 3:
		s["streak"] = int(s["streak"]) + 1 if int(s["last"]) == today() - 1 else 1
		s["last"] = today()
		G.add_money(BONUS)
		G.toast.emit("All three today  +$%d  Streak %d" % [BONUS, s["streak"]], "money")
		streak_grew.emit(int(s["streak"]))
	G.save_game()

## Rows for the map's JOBS page.
func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var s := _state()
	var list := picks()
	for i in list.size():
		var c := list[i]
		var have := mini(int(s["have"][i]), int(c["need"]))
		out.append({"id": "daily_%d" % i, "title": "Today: " + str(c["text"]), "blurb": "%s of %s. %sAll three pay $%s more.%s" % [Missions.commas(have), Missions.commas(c["need"]), c.get("where", ""), Missions.commas(BONUS), " Streak: %d days." % streak() if streak() > 0 else ""],
			"reward": c["reward"], "done": s["done"][i], "unlocked": true, "active": false})
	return out
