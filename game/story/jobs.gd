class_name StreetJobs
extends RefCounted
## Endless procedural jobs in the same step/goal format as the campaign, plus reputation and tints.

const TYPES: Array[String] = ["collect", "run", "rush", "hit", "heat", "bet"]
const TITLES: Dictionary = {"collect": "Collect", "run": "Run", "rush": "Rush", "hit": "Hit", "heat": "Heat", "bet": "Trick Bet"}
const BASE: Dictionary = {"collect": 600, "run": 700, "rush": 800, "hit": 900, "heat": 1000, "bet": 500}
const MAX_REP := 20
const FIRST: Array[String] = ["Soggy", "Discount", "Lil", "Big", "Greasy", "Two-Stroke", "Gutter", "Expired", "Sideways", "Microwave"]
const LAST: Array[String] = ["Tusk", "Snout", "Bacon Bits", "Mullet", "Pork Chop", "Hubcap", "Sausage", "Trotter", "Gristle", "Kneepads"]
const BET_TRICKS: Array[String] = ["Kickflip", "Heelflip", "360 Shove-It", "Tre Flip", "Manual", "Melon", "Indy"]
const RUN_MARKS: Array[String] = ["plaza", "yard", "heights", "neon_row", "hq", "cut"]
## One fixer phone per job type, in TYPES order.
const PHONE_MARKS: Array[String] = ["hq", "plaza", "yard", "heights", "neon_row", "cut"]
const BLURBS: Dictionary = {"collect": "Shake down three marks.", "run": "Deliver across districts without bailing.",
	"rush": "Gate race over rails and ramps.", "hit": "Take down a Razorback lieutenant.",
	"heat": "Get to heat 3, then lose Nova.", "bet": "Land the trick they say you can't."}
const RANKS: Array[String] = ["Nobody", "Runner", "Hustler", "Operator", "Shot Caller", "Legend"]
## Board and jacket glow, one per reputation level (0 is factory blue).
const TINTS: Array[String] = ["#19B5FF", "#3CFFB4", "#FFFFFF", "#8A6CFF", "#FF5A36", "#B6FF3C", "#FF6FD8", "#00E5D0",
	"#FFD23C", "#6C8CFF", "#FF3355", "#9CFFF4", "#C04CFF", "#FF8A00", "#57FF57", "#4CD6FF", "#FFB0C8", "#D8FF00", "#FF00AA", "#A8C4FF", "#FFC400"]

static func rep() -> int:
	return clampi(int(G.collectibles.get("rep", 0)), 0, MAX_REP)

## Every district you own adds 10 %.
static func pay(type: String, level: int, owned: int = 0) -> int:
	return roundi(int(BASE[type]) * (1.0 + 0.15 * level) * (1.0 + 0.1 * owned))

static func districts_owned() -> int:
	var n := 0
	for d: String in G.DISTRICTS:
		n += 1 if G.collectibles.has("owned_" + d) else 0
	return n

static func nickname() -> String:
	return "%s %s" % [FIRST[randi() % FIRST.size()], LAST[randi() % LAST.size()]]

## `m` is the Missions node (marks and ground height), `from` the phone position.
static func make(type: String, m: Missions, from: Vector3) -> Dictionary:
	var level := rep()
	var def := {"id": "job_" + type, "job": type, "title": "Street Job: " + str(TITLES[type]), "reward": pay(type, level, districts_owned()), "steps": []}
	var steps: Array = def["steps"]
	match type:
		"collect":
			steps.append({"goals": [{"type": "takedown", "spots": _spots(m, from, 3), "hp": 30.0, "text": "Shake down the marks"}]})
		"run":
			var stops: Array[String] = RUN_MARKS.duplicate()
			stops.shuffle()
			var at := from
			for stop in stops:
				var to := m.mark(stop)
				if to.distance_to(at) < 50.0:
					continue
				steps.append({"time": at.distance_to(to) / 6.0 + 15.0, "no_bail": true,
					"goals": [{"type": "goto", "pos": to, "radius": 6.0, "text": "Deliver to %s. No bails." % Missions.PLACES[stop]}]})
				at = to
				if steps.size() == 2 + randi() % 2:
					break
		"rush":
			var points := _rail_run(m, from, 8)
			var length := from.distance_to(points[0])
			for i in range(1, points.size()):
				length += points[i].distance_to(points[i - 1])
			steps.append({"time": length / 6.0 + 15.0, "goals": [{"type": "race", "gates": points.size(), "points": points, "text": "Rush the gates"}]})
		"hit":
			var victim := nickname()
			def["title"] = "Hit: Lieutenant " + victim
			steps.append({"goals": [{"type": "takedown", "spots": _spots(m, from, 1), "hp": 160.0, "text": "Take down Lieutenant " + victim}]})
		"heat":
			var at: Vector3 = _spots(m, from, 1)[0]
			steps.append({"spawn": {"kind": "enforcer", "count": 3, "pos": at}, "goals": [{"type": "heat", "level": 3, "pos": at, "text": "Reach heat 3: rough up Nova"}]})
			steps.append({"goals": [{"type": "escape", "heat": 3, "text": "Now lose them"}]})
		"bet":
			var spot: String = RUN_MARKS[randi() % 5]
			var trick: String = BET_TRICKS[randi() % BET_TRICKS.size()]
			def["stake"] = int(def["reward"]) / 4
			steps.append({"time": 60.0, "goals": [{"type": "bet", "trick": trick, "pos": m.mark(spot), "radius": 12.0,
				"text": "Bet: land a %s at %s" % [trick, Missions.PLACES[spot]]}]})
	return def

## Sidewalk points 25 to 90 m from the phone, well apart.
static func _spots(m: Missions, from: Vector3, count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var walks: Array = []
	if G.city:
		var v: Variant = G.city.get("walks")
		if v != null:
			walks = v
	for i in 200:
		if out.size() >= count or walks.is_empty():
			break
		var w: Rail = walks.pick_random()
		var p := w.sample(randf() * w.length)
		var d := p.distance_to(from)
		if d < 25.0 or d > 90.0:
			continue
		var ok := true
		for o in out:
			ok = ok and o.distance_to(p) > 20.0
		if ok:
			out.append(p + Vector3.UP * 0.1)
	while out.size() < count:
		var a := TAU * out.size() / count
		var p := from + Vector3(cos(a), 0, sin(a)) * 30.0
		p.y = m.ground_at(p)
		out.append(p)
	return out

## Chain of nearby rails and ramps: a gate at the middle of each, hopping to the closest unused one.
static func _rail_run(m: Missions, from: Vector3, count: int) -> PackedVector3Array:
	var pool := PackedVector3Array()
	if G.city:
		for r: Rail in G.city.get("rails"):
			if r.kind == "curb" or r.length < 8.0:
				continue
			var p := r.sample(r.length * 0.5)
			if p.y < 3.0 and p.y > -6.0:
				pool.append(p)
	var out := PackedVector3Array()
	var at := from
	while out.size() < count:
		var best := -1
		var best_d := INF
		for i in pool.size():
			var d := at.distance_to(pool[i])
			# a little noise so no two runs match
			var score := d * randf_range(0.8, 1.4)
			if d > 18.0 and d < 60.0 and score < best_d:
				var taken := false
				for o in out:
					taken = taken or o.distance_to(pool[i]) < 15.0
				if not taken:
					best = i
					best_d = score
		if best < 0:
			break
		at = pool[best]
		out.append(at)
	var k := 0
	while out.size() < 5:
		var p := from + Vector3(cos(k * 1.2), 0, sin(k * 1.2)) * (20.0 + 5.0 * k)
		p.y = m.ground_at(p)
		out.append(p)
		k += 1
	return out
