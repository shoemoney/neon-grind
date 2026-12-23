class_name StreetJobs
extends RefCounted
## Endless procedural jobs in the same step/goal format as the campaign, plus reputation and tints.
## Collect is a grind, Hit is a car chase that ends in a fight, Run and Rush are riding, Heat is Nova, Bet is one trick,
## and the Long Haul is all of it in one go: the mega jump, Nova on his tail, and the Yard at the end.

const Run := preload("res://story/hustle_run.gd")

const TYPES: Array[String] = ["collect", "run", "rush", "hit", "heat", "bet", "haul"]
const TITLES: Dictionary = {"collect": "Collect", "run": "Run", "rush": "Rush", "hit": "Hit", "heat": "Heat", "bet": "Trick Bet", "haul": "Long Haul"}
const BASE: Dictionary = {"collect": 650, "run": 900, "rush": 700, "hit": 750, "heat": 700, "bet": 450, "haul": 1500}
const MAX_REP := 20
const FIRST: Array[String] = ["Soggy", "Discount", "Lil", "Big", "Greasy", "Two-Stroke", "Gutter", "Expired", "Sideways", "Microwave"]
const LAST: Array[String] = ["Tusk", "Snout", "Bacon Bits", "Mullet", "Pork Chop", "Hubcap", "Sausage", "Trotter", "Gristle", "Kneepads"]
const BET_TRICKS: Array[String] = ["Kickflip", "Heelflip", "360 Shove-It", "Tre Flip", "Manual", "Melon", "Indy"]
const RUN_MARKS: Array[String] = ["plaza", "yard", "heights", "neon_row", "hq", "cut"]
## One fixer phone per job type, in TYPES order.
const PHONE_MARKS: Array[String] = ["hq", "plaza", "yard", "heights", "neon_row", "cut", "mega_top"]
const BLURBS: Dictionary = {"collect": "The money is taped under three rails. Grind it loose.", "run": "Deliver across districts. Every fall costs a third.",
	"rush": "Gate race over rails and ramps.", "hit": "Run a lieutenant's car off the road, then finish it on foot.",
	"heat": "Get to heat 3, then lose Nova.", "bet": "Land the trick they say you can't.",
	"haul": "Fly the Mega Gap with the bag, lose nothing on the way to the Yard, then fight for it. Every fall costs a third."}
const RANKS: Array[String] = ["Nobody", "Runner", "Hustler", "Operator", "Shot Caller", "Legend"]
## Board and jacket glow, one per reputation level (0 is factory blue).
const TINTS: Array[String] = ["#19B5FF", "#3CFFB4", "#FFFFFF", "#8A6CFF", "#FF5A36", "#B6FF3C", "#FF6FD8", "#00E5D0",
	"#FFD23C", "#6C8CFF", "#FF3355", "#9CFFF4", "#C04CFF", "#FF8A00", "#57FF57", "#4CD6FF", "#FFB0C8", "#D8FF00", "#FF00AA", "#A8C4FF", "#FFC400"]

static func rep() -> int:
	return clampi(int(G.collectibles.get("rep", 0)), 0, MAX_REP)

## Every level adds 2 %, every district you own 4 %.
static func pay(type: String, level: int, owned: int = 0) -> int:
	return round_pay(int(BASE[type]) * (1.0 + 0.02 * level) * (1.0 + 0.04 * owned))

static func round_pay(cash: float) -> int:
	return roundi(cash / 10.0) * 10

## What this phone offers right now: hot, cold and how long his run is are all in it.
static func offer(type: String) -> int:
	return round_pay(pay(type, rep(), districts_owned()) * Run.rate("job_" + type) * Run.bonus())

## A word about the phone for the map: why it pays what it pays.
static func note(type: String) -> String:
	if Run.cold("job_" + type):
		return " Gone cold: half pay for %d more minutes." % ceili(Run.cold_for("job_" + type) / 60.0)
	return " HOT: pays half as much again." if type == Run.hot() else ""

## His run as a row for the map's JOBS page.
static func run_row() -> Dictionary:
	var n := Run.length()
	return {"id": "run", "title": "Your run: %d in a row" % n if n > 0 else "Start a run", "reward": 0, "done": false, "unlocked": true, "active": n > 0,
		"blurb": "Jobs, lines, raids and score attacks in a row without getting dropped. The next one pays +%d%%. Best: %d." % [roundi((Run.bonus() - 1.0) * 100.0), Run.best()]}

static func districts_owned() -> int:
	var n := 0
	for d: String in G.DISTRICTS:
		n += 1 if G.collectibles.has("owned_" + d) else 0
	return n

static func nickname() -> String:
	return "%s %s" % [FIRST[randi() % FIRST.size()], LAST[randi() % LAST.size()]]

## `m` is the Missions node (marks and ground height), `from` the phone position.
static func make(type: String, m: Missions, from: Vector3) -> Dictionary:
	var def := {"id": "job_" + type, "job": type, "title": "Street Job: " + str(TITLES[type]), "reward": offer(type), "steps": []}
	var steps: Array = def["steps"]
	var hard := Run.length() # the longer the run, the tighter the job
	var quick := minf(8.0, 6.0 + 0.2 * hard) ## metres a second the clock expects
	match type:
		"collect":
			var where := _district_near(m, from)
			var step := {"goals": [{"type": "power", "count": 3, "metres": 4.0 + mini(hard / 3, 3) * 2.0, "district": where, "label": "The money",
				"text": "Grind the money out from under the rails"}]}
			if hard >= 2: # by now they know he is coming
				step["spawn"] = {"kind": "thug", "count": mini(2 + hard / 4, 5), "pos": m.mark(Missions.DISTRICT_MARKS[where])}
			if hard >= 4:
				step["time"] = maxf(60.0, 120.0 - 5.0 * hard) + from.distance_to(m.mark(Missions.DISTRICT_MARKS[where])) / 6.0
			steps.append(step)
		"run":
			var stops: Array[String] = RUN_MARKS.duplicate()
			stops.shuffle()
			var wanted := 2 + randi() % 2
			var at := from
			for stop in stops:
				var to := m.mark(stop)
				if to.distance_to(at) < 50.0:
					continue
				steps.append({"time": at.distance_to(to) / quick + 15.0, "no_bail": true,
					"goals": [{"type": "goto", "pos": to, "radius": 6.0, "text": "Deliver to %s. It survives two falls" % Missions.PLACES[stop]}]})
				at = to
				if steps.size() == wanted:
					break
		"rush":
			var points := _rail_run(m, from, 8 + mini(hard / 3, 4))
			var length := from.distance_to(points[0])
			for i in range(1, points.size()):
				length += points[i].distance_to(points[i - 1])
			steps.append({"time": length / quick + 15.0, "goals": [{"type": "race", "gates": points.size(), "points": points, "text": "Rush the gates"}]})
		"hit":
			var victim := nickname()
			def["title"] = "Hit: " + victim.substr(victim.find(" ") + 1) # the clock stands beside it
			steps.append({"time": 70.0, "roll": true, "finale": "crash", "goals": [{"type": "chase", "seconds": 3.0 + 0.5 * mini(hard, 6), "label": "The lieutenant", "tag": "LIEUTENANT",
				"text": "%s is getting away. Ride the bumper" % victim}]})
			# where they climb out is not known yet: follow() keeps these two at the car
			steps.append({"spawn": {"kind": "thug", "count": mini(2 + hard / 3, 5), "pos": from}, "goals": [{"type": "takedown", "spots": PackedVector3Array([from]), "kind": "brute",
				"hp": 160.0 + 15.0 * mini(hard, 10), "text": "Take down Lieutenant " + victim}]})
		"heat":
			var at: Vector3 = _spots(m, from, 1)[0]
			var stars := 3 if hard < 6 else 4
			steps.append({"spawn": {"kind": "enforcer", "count": 3, "pos": at}, "goals": [{"type": "heat", "level": stars, "pos": at, "text": "Reach heat %d: rough up Nova" % stars}]})
			steps.append({"goals": [{"type": "escape", "heat": stars, "text": "Now lose them"}]})
		"bet":
			var spot: String = RUN_MARKS[randi() % 5]
			var trick: String = BET_TRICKS[randi() % BET_TRICKS.size()]
			def["stake"] = int(def["reward"]) / 4
			steps.append({"time": maxf(30.0, 60.0 - 3.0 * hard) + from.distance_to(m.mark(spot)) / 6.0, "goals": [{"type": "bet", "trick": trick, "pos": m.mark(spot), "radius": 12.0,
				"text": "Bet: land a %s at %s" % [trick, Missions.PLACES[spot]]}]})
		"haul":
			var yard := m.mark("yard")
			var gap := m.mark("mega_top") * Vector3(1, 0, 1)
			steps.append({"goals": [{"type": "goto", "at": "mega_top", "radius": 6.0, "label": "The bag", "text": "Up the Mega Ramp: the bag is at the top"}]})
			steps.append({"goals": [{"type": "flight", "gap": "Mega Gap", "at": "mega_top", "land": Vector3(gap.x - 58.0, 0.2, gap.z), "text": "Fly the Mega Gap with the bag"}]})
			steps.append({"no_bail": true, "heat": 1.0, "time": Vector3(gap.x - 58.0, 0.2, gap.z).distance_to(yard) / quick + 20.0,
				"goals": [{"type": "goto", "at": "yard", "radius": 16.0, "text": "Nova saw that. Get the bag to the Yard"}]})
			var men := mini(4 + hard / 3, 7)
			steps.append({"duel": true, "finale": "crash", "spawn": {"kind": "thug", "count": men, "at": "yard", "last": "brute"},
				"goals": [{"type": "defeat", "count": men, "text": "The buyers want it for free. Drop them"}]})
	return def

## The lieutenant's crew gets out where the car stops.
static func follow(m: Missions) -> void:
	if m.active != "job_hit" or m.step_index != 0 or m._goals.is_empty() or not is_instance_valid(m._goals[0].get("car")):
		return
	var car: Node3D = m._goals[0]["car"]
	var steps: Array = m._def["steps"]
	# off the lanes, on the side towards the middle of town
	var side := (car.position * Vector3(-1, 0, -1)).normalized()
	var at := car.position + side * 9.0
	at.y = m.floor_near(at)
	steps[1]["spawn"]["pos"] = at + side * 3.0
	steps[1]["goals"][0]["spots"] = PackedVector3Array([at])

## One of the two districts closest to the phone.
static func _district_near(m: Missions, from: Vector3) -> String:
	var all: Array = Missions.DISTRICT_MARKS.keys()
	all.sort_custom(func(a: String, b: String) -> bool: return m.mark(Missions.DISTRICT_MARKS[a]).distance_squared_to(from) < m.mark(Missions.DISTRICT_MARKS[b]).distance_squared_to(from))
	return all[randi() % 2]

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
		if d < 25.0 or d > 90.0 or not m._room_at(p):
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
