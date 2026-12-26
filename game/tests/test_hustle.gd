extends SceneTree
## What a player does between and after missions, with the real main scene, skater, crowd and city: jobs, the run,
## raids, the till at HQ, Legend Lines and the goods in the shop.
## godot --headless --path . --script res://tests/test_hustle.gd   (ONLY=raids to run one part)

const GRIND := 2
const PARTS: Array[String] = ["till", "raids", "raid_spill", "raid_lost", "jobs", "run", "purse", "offer", "lines", "goods", "save"]

var g: Node
var main: Node
var s: CharacterBody3D
var city: Node3D
var m: Node3D
var crowd: Node3D
var turf: Node
var Goods: GDScript ## loaded late: a --script file is compiled before the autoloads exist
var Run: GDScript
var Raids: GDScript
var Jobs: GDScript
var fails := 0
var won: Dictionary = {}
var t := 0.0
var _correct := 0.0

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	# a fixed frame time makes every run the same, whatever else the machine is doing
	if not OS.get_cmdline_user_args().has("pinned"):
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "120", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_hustle.gd", "--", "pinned"], out, true)
		print(out[0] if not out.is_empty() else "")
		quit(code)
		return
	_main.call_deferred()

func check(ok: bool, what: String) -> void:
	print("%s %s" % ["  ok  " if ok else "  FAIL", what])
	fails += 0 if ok else 1

func C() -> Dictionary:
	return g.get("collectibles")

func pos() -> Vector3:
	return s.global_position

func step(v: Dictionary = {}) -> void:
	s.set("virtual_input", v)
	g.set("hp", g.get("max_hp"))
	await physics_frame
	t += 1.0 / 120.0

func play(limit: float, drive: Callable, done: Callable) -> bool:
	var end := t + limit
	while t < end:
		await step(drive.call())
		if done.call():
			return true
	return false

func wait(seconds: float, v: Dictionary = {}) -> void:
	await play(seconds, func() -> Dictionary: return v.duplicate(), func() -> bool: return false)

func put(at: Vector3, facing: Vector3 = Vector3.FORWARD, speed: float = 0.0) -> void:
	s.set("virtual_input", {})
	s.call("teleport", at, facing)
	s.set("_invuln", 1.0)
	s.set("velocity", facing * speed)

func balance(v: Dictionary) -> Dictionary:
	if fmod(t, 0.1) < 1.0 / 120.0:
		var b: float = s.get("balance")
		_correct = -signf(b) if absf(b) > 0.18 else 0.0
	if _correct > 0.0:
		v["right"] = 1.0
	elif _correct < 0.0:
		v["left"] = 1.0
	return v

func raiders() -> Array:
	return (crowd.get("actors") as Array).filter(func(a: Node) -> bool: return a.get("tag") == "raid" and a.get("alive"))

func smack(a: Node) -> void:
	a.call("take_hit", 9999.0, Vector3(0, 3, 0), "bash")

## Drops him onto a rail from the run-up side and grinds until done() or `limit` seconds.
func ride_rail(r: Object, limit: float, done: Callable) -> bool:
	var end := t + limit
	while t < end:
		var way: Vector3 = ((r.call("sample", 1.5) as Vector3) - (r.call("sample", 0.5) as Vector3)).normalized()
		put((r.call("sample", 0.6) as Vector3) + Vector3.UP * 0.35, (way * Vector3(1, 0, 1)).normalized(), 7.0)
		if await play(3.0, func() -> Dictionary: return balance({"grind": 1.0, "fwd": 1.0}), done):
			return true
	return false

## Right behind a car with interact held.
func hang_on(what: Node3D, limit: float, done: Callable) -> bool:
	var id := what.get_instance_id()
	return await play(limit, func() -> Dictionary:
		var car: Node3D = instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
		if car and (int(s.get("state")) != 5 or s.get("skitch_target") != car):
			var fwd: Vector3 = car.get("forward")
			var at: Vector3 = (car.get("bumper") as Node3D).global_position - fwd * 0.9
			put(Vector3(at.x, car.global_position.y + 0.05, at.z), fwd)
		return {"interact": 1.0}, done)

func hold(districts: int) -> void:
	for i in 5:
		var d: String = g.get("DISTRICTS")[i]
		C().erase("owned_" + d)
		g.get("turf")[d] = 0.0
		if i < districts:
			C()["owned_" + d] = true
			g.get("turf")[d] = 1.0

func _main() -> void:
	await process_frame
	seed(4)
	g = root.get_node("G")
	g.set("save_enabled", false)
	g.call("reset_progress")
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("ready_to_play"):
		await process_frame
	s = main.get("skater")
	city = main.get("city")
	m = main.get("missions")
	crowd = main.get("crowd")
	turf = m.get("turf")
	Goods = load("res://story/hustle_goods.gd")
	Run = load("res://story/hustle_run.gd")
	Raids = load("res://story/hustle_raids.gd")
	Jobs = load("res://story/jobs.gd")
	m.set("flyovers", false)
	m.get("dailies").set("day_number", 3)
	s.set("use_virtual_input", true)
	g.set("missions_done", {"m1": true, "m2": true})
	g.set("upgrades", {"pop": 1, "speed": 1, "balance": 1, "armor": 1, "blaster": 1, "overclock": 1})
	main.call("_on_start", false)
	g.connect("mission_finished", func(id: String, _t: String, ok: bool, _r: int) -> void:
		won[id] = ok)
	process_frame.connect(_read_on)
	await wait(0.5)
	var only := OS.get_environment("ONLY").split(",", false)
	for part in PARTS:
		if only.is_empty() or part in only:
			print(part)
			turf.set("raid_wait", 1.0e9)
			await call("_" + part)
			m.call("abort")
			turf.call("end_raid")
			g.call("add_heat", -5.0)
			await wait(1.2) # a results page still on its way opens now, not in the next part
	print("test_hustle: %d failures" % fails)
	process_frame.disconnect(_read_on)
	main.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)

## The page after a mission comes up a moment later, once he has landed, and stops the game until he presses on.
func _read_on() -> void:
	var menus: Node = main.get("menus")
	if menus.get("page") in ["results", "down"]:
		menus.call_deferred("_resume")

# ---------------------------------------------------------------- parts

func _till() -> void:
	hold(5)
	C()["till"] = 0.0
	put(city.get("marks")["spawn"])
	await wait(0.3)
	var cash: int = g.get("money")
	for i in 1000: # over sixteen minutes of standing still
		turf.call("_tick_till", 1.0, true)
	check(g.get("money") == cash and turf.call("till") == 1000, "standing still pays nothing; the till stops at $%d" % turf.call("till"))
	put((city.get("marks")["hq"] as Vector3) + Vector3(-14, 0.2, 0), Vector3.RIGHT, 5.0)
	await play(6.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return int(turf.call("till")) < 50)
	check(int(g.get("money")) - cash == 1000 and int(turf.call("till")) < 50, "rolling up to HQ collects it, once")
	hold(1)
	put(city.get("marks")["spawn"]) # away from the till, or he keeps emptying it
	await wait(0.2)
	C()["till"] = 0.0
	for i in 1000:
		turf.call("_tick_till", 1.0, true)
	check(turf.call("till") == 200, "one district fills a fifth of it")
	C()["till"] = 0.0

func _raids() -> void:
	var gap: Vector2 = turf.get_script().get_script_constant_map()["RAID_GAP"]
	check(gap.x == 480.0 and gap.y == 720.0, "raids are 8 to 12 minutes apart")
	for row: Array in [[1, 4], [3, 6], [5, 8]]:
		hold(row[0])
		put(city.get("marks")["hq"])
		turf.call("start_raid", "Diamond Plaza", "crew")
		await wait(0.4)
		var men := raiders()
		check(men.size() == row[1], "%d districts held: %d raiders" % [row[0], men.size()])
		if row[0] == 5:
			check(men.any(func(a: Node) -> bool: return float(a.get("max_hp")) >= 200.0), "with a lieutenant among them")
		var cash: int = g.get("money")
		await play(20.0, func() -> Dictionary:
			for a: Node in raiders():
				smack(a)
			return {}, func() -> bool: return turf.get("raid") == "")
		check(turf.call("owned", "Diamond Plaza") and int(g.get("money")) - cash >= 300 * int(row[0]), "beaten: the district is back and pays $%d" % (int(g.get("money")) - cash))
	# walls
	put(city.get("marks")["hq"])
	turf.call("start_raid", "Neon Row", "paint")
	await wait(0.2)
	var walls: Array = (turf.get("raids").get("_walls") as Array).duplicate()
	check(walls.size() >= 4 and walls.all(func(w: Array) -> bool: return not m.get("_tags")[w[0]]["done"]), "a paint raid turns %d walls" % walls.size())
	for w: Array in walls:
		put((m.call("_tag_front", m.get("_tags")[w[0]]) as Vector3) + Vector3.UP * 0.1)
		await play(4.0, func() -> Dictionary: return {"interact": 1.0}, func() -> bool: return m.get("_tags")[w[0]]["done"])
	await wait(0.2)
	check(turf.get("raid") == "" and turf.call("owned", "Neon Row"), "painting them back wins it, guards or not")
	# rails
	put(city.get("marks")["hq"])
	turf.call("start_raid", "Diamond Plaza", "wired")
	await wait(0.2)
	var rails: Array = (turf.get("raids").get("_rails") as Array).duplicate()
	check(rails.size() == 3, "a wired raid lights three rails")
	for r: Array in rails:
		await ride_rail(r[0], 25.0, func() -> bool: return turf.get("raid") == "" or not (r[1] as Node3D).visible)
	await wait(0.2)
	check(turf.get("raid") == "" and turf.call("owned", "Diamond Plaza"), "grinding them clean wins it")
	# collector
	turf.call("start_raid", "Chrome Heights", "collector")
	await wait(0.2)
	await hang_on(turf.get("raids").get("_car"), 12.0, func() -> bool: return turf.get("raid") == "")
	check(turf.get("raid") == "" and turf.call("owned", "Chrome Heights"), "four seconds on the collector's bumper wins it")
	var last := ""
	var twice := false
	for i in 12:
		put(city.get("marks")["hq"])
		turf.set("raid_wait", 0.0)
		await wait(0.1)
		twice = twice or turf.get("_last_kind") == last or turf.get("raid") == ""
		last = turf.get("_last_kind")
		turf.call("end_raid")
	check(not twice, "never the same kind twice running")

## Whatever starts, the raid goes home and nothing is lost.
func _raid_spill() -> void:
	hold(5)
	for kind: String in Raids.get_script_constant_map()["KINDS"]:
		for start: String in ["m9", "job_bet", "score"]:
			put(city.get("marks")["plaza"])
			turf.call("start_raid", "Diamond Plaza", kind)
			await wait(0.3)
			var walls: Array = (turf.get("raids").get("_walls") as Array).duplicate(true)
			if start == "score":
				m.call("score_attack", "Diamond Plaza")
			else:
				m.call("start", start)
			await wait(0.2)
			var clean: bool = turf.get("raid") == "" and raiders().is_empty() and turf.call("owned", "Diamond Plaza") and g.get("turf")["Diamond Plaza"] == 1.0
			for w: Array in walls:
				clean = clean and m.get("_tags")[w[0]]["done"] == w[1]
			var nodes: int = turf.get("raids").get_child_count()
			await wait(0.1)
			check(clean and nodes <= 3 and turf.get("raids").get_child_count() == 0, "%s starts: the %s raid is over, nothing lost" % [start, kind])
			m.call("abort")
			g.call("add_heat", -5.0)
			crowd.call("clear", "mission")
	put((m.get("legends").get("LINES")[0]["start"] as Vector3) + Vector3(0, 0, 6), Vector3.FORWARD, 6.0)
	turf.call("start_raid", "Neon Row", "crew")
	await wait(1.4, {"fwd": 1.0})
	check(m.get("legends").get("active") < 0 and turf.get("raid") == "Neon Row", "a line does not start in the middle of a raid")

func _raid_lost() -> void:
	hold(3)
	C()["till"] = 500.0
	for tag: Dictionary in m.get("_tags"):
		tag["done"] = true
	put(city.get("marks")["spawn"])
	C()["run"] = {"n": 4, "best": 4, "last": "x", "clock": 0.0, "cold": {}, "hot": "bet", "hot_until": 999.0}
	turf.call("start_raid", "Diamond Plaza", "crew")
	turf.get("raids").set("time_left", 0.2)
	await wait(0.5)
	var theirs: int = (m.get("_tags") as Array).filter(func(x: Dictionary) -> bool: return x["district"] == "Diamond Plaza" and not x["done"]).size()
	check(turf.get("raid") == "" and not turf.call("owned", "Diamond Plaza") and g.get("turf")["Diamond Plaza"] == 0.75, "a lost raid costs the district and a quarter of its control")
	check(int(turf.call("till")) < 5 and int(Run.call("length")) == 0 and theirs == 4, "and the till, the run and four walls")
	g.call("add_money", -int(g.get("money")))
	for i in 2: # two of the walls are worth the missing quarter
		for k in (m.get("_tags") as Array).size():
			if m.get("_tags")[k]["district"] == "Diamond Plaza" and not m.get("_tags")[k]["done"]:
				m.call("_paint", k)
				break
	check(turf.call("owned", "Diamond Plaza"), "two walls win it back")

func _jobs() -> void:
	hold(0)
	C()["run"] = {}
	var kinds := {}
	for type: String in ["collect", "hit"]:
		var def: Dictionary = Jobs.call("make", type, m, m.call("phone_pos", 0))
		kinds[type] = (def["steps"] as Array).map(func(x: Dictionary) -> String: return x["goals"][0]["type"])
	check(kinds["collect"] == ["power"] and kinds["hit"] == ["chase", "takedown"], "Collect is a grind, Hit a chase and then a fight: %s" % kinds)
	# the lieutenant climbs out where his car was stopped
	put((m.call("phone_pos", 1) as Vector3) + Vector3(0, 0.2, 0))
	m.call("start_job", "hit", m.call("phone_pos", 1))
	await wait(0.2)
	var car: Node3D = m.get("_goals")[0]["car"]
	var at := [Vector3.ZERO]
	var id := car.get_instance_id()
	await hang_on(car, 20.0, func() -> bool:
		if is_instance_id_valid(id) and m.get("step_index") == 0:
			at[0] = (instance_from_id(id) as Node3D).global_position
		return m.get("step_index") == 1)
	await wait(0.4)
	var boss: PackedVector3Array = m.call("targets")
	check(m.get("step_index") == 1 and not boss.is_empty() and boss[0].distance_to(at[0]) < 14.0, "the lieutenant stands %.0f m from the wreck" % (boss[0].distance_to(at[0]) if not boss.is_empty() else -1.0))
	await play(10.0, func() -> Dictionary:
		for a: Node in (crowd.get("actors") as Array).duplicate():
			if a.get("tag") == "mission" and a.get("alive"):
				smack(a)
		return {}, func() -> bool: return m.get("active") == "")
	check(m.get("active") == "" and won.get("job_hit", false), "beaten: job done")
	# Collect with real grinding
	put((m.call("phone_pos", 1) as Vector3) + Vector3(0, 0.2, 0))
	m.call("start_job", "collect", m.call("phone_pos", 1))
	await wait(0.2)
	var goal: Dictionary = m.get("_goals")[0]
	for i in 3:
		var glow: int = (goal["marks"][i] as Node3D).get_instance_id() # by id: it is freed with its step
		await ride_rail(goal["rails"][i], 25.0, func() -> bool: return m.get("active") == "" or not is_instance_id_valid(glow) or not (instance_from_id(glow) as Node3D).visible)
	await wait(0.3)
	check(m.get("active") == "" and won.get("job_collect", false), "three rails ground loose: job done")

func _run() -> void:
	hold(0)
	C().erase("run")
	C()["rep"] = 0
	Run.call("tick", 0.1, Jobs.get("TYPES"))
	var hot: String = Run.call("hot")
	var other: String = "bet" if hot != "bet" else "run"
	var base: int = Jobs.call("pay", other, 0, 0)
	check(Jobs.call("offer", other) == base and int(Jobs.call("offer", hot)) > int(Jobs.call("pay", hot, 0, 0)), "one phone is hot and pays more")
	g.emit_signal("mission_finished", "job_" + other, "", true, 1)
	check(int(Run.call("length")) == 1 and int(Jobs.call("offer", other)) < base * 0.6 and String(Jobs.call("note", other)).contains("cold"), "a phone just rung is cold and pays about half")
	g.emit_signal("mission_finished", "job_" + other, "", true, 1)
	check(int(Run.call("length")) == 1, "the same job twice does not make the run longer")
	(Run.call("state") as Dictionary)["clock"] = 500.0
	check(not Run.call("cold", "job_" + other), "seven minutes later it is warm again")
	var cash: int = g.get("money")
	for id: String in ["line_1", "raid", "line_2", "job_hit"]:
		Run.call("done", id, Jobs.get("TYPES"))
	check(int(Run.call("length")) == 5 and int(g.get("money")) - cash == 500 and is_equal_approx(float(Run.call("bonus")), 1.25), "five different things in a row: +25 % and a prize")
	var easy: Dictionary = Jobs.call("make", "bet", m, m.call("phone_pos", 5))
	(Run.call("state") as Dictionary)["n"] = 12
	var hard: Dictionary = Jobs.call("make", "bet", m, m.call("phone_pos", 5))
	check(float(Run.call("bonus")) == 1.5 and float(hard["steps"][0]["time"]) < 30.0 + 60.0 and not easy.is_empty(), "the pay stops at +50 %, the clock keeps getting tighter")
	check(String(Jobs.call("run_row")["title"]).contains("12 in a row"), "the map can show it: %s" % Jobs.call("run_row")["title"])
	g.emit_signal("player_down")
	check(int(Run.call("length")) == 0 and int(Run.call("best")) == 5, "getting dropped ends it, the best stays")
	g.set("hp", 100.0)
	# walking out of a job is losing it
	Run.call("done", "raid", Jobs.get("TYPES"))
	put((m.call("phone_pos", 1) as Vector3) + Vector3(0, 0.2, 0))
	m.call("start_job", "bet", m.call("phone_pos", 1))
	await wait(0.2)
	m.call("abort")
	await wait(0.1)
	check(int(Run.call("length")) == 0, "so does walking out of a job")

## A score attack he has already won pays a purse by the medal of that district's own table.
func _purse() -> void:
	hold(0)
	var tables: Dictionary = m.get_script().get_script_constant_map()["DISTRICT_MEDALS"]
	for d: String in g.get("DISTRICTS"):
		C()["sa_" + d] = {"best": 999999, "medal": 3}
		var paid: Array = []
		for medal in 3:
			C()["run"] = {}
			put((m.call("mark", m.get_script().get_script_constant_map()["DISTRICT_MARKS"][d]) as Vector3) + Vector3(7, 0.3, 0))
			await wait(0.1)
			m.call("score_attack", d)
			m.set("score", tables[d][medal])
			m.set("time_left", 0.01)
			var cash: int = g.get("money")
			await wait(0.2)
			paid.append(int(g.get("money")) - cash)
		check(paid == [150, 300, 450], "%s: bronze, silver and gold again pay %s" % [d, paid])

## Rolling over a start takes nothing away from somebody who is on his way to a mission.
func _offer() -> void:
	hold(0)
	var L: Node = m.get("legends")
	var line: Dictionary = L.get("LINES")[0]
	var start: Vector3 = line["start"]
	var hud: Node = main.get("hud")
	g.set("missions_done", {"m1": true, "m2": true})
	put(city.get("marks")["plaza"])
	await wait(0.5)
	var third: Vector3 = m.get("_waypoint")
	var stolen: Array = []
	var card := func(text: String, _p: float) -> void:
		if text.begins_with("Legend"):
			stolen.append(text)
	var clock := func(left: float) -> void:
		if left >= 0.0:
			stolen.append(left)
	g.connect("mission_objective", card)
	g.connect("mission_timer", clock)
	var asked := 0
	for i in 3:
		put(start + Vector3(0, 0.1, 7), Vector3.FORWARD, 6.0)
		var seen := [false]
		await play(2.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool:
			seen[0] = seen[0] or str(hud.get("_manual_prompt")).contains(line["name"])
			if m.get("_waypoint") != third:
				stolen.append(m.get("_waypoint"))
			return false)
		asked += 1 if seen[0] else 0
	check(stolen.is_empty() and L.get("active") < 0, "three times over the start before mission 3: marker, card and clock stay with the mission %s" % [stolen])
	check(asked == 3, "each time a prompt offers the line (%d)" % asked)
	if asked < 3:
		print("       game %s, heat %.1f, hold %s, raid '%s', mission '%s', attack '%s', boss %s, foot of the screen '%s', at %s doing %d" % [g.get("state"), g.get("heat"), L.get("hold"), turf.get("raid"), m.get("active"), m.get("score_district"), m.call("boss_here"), m.get("_prompt"), s.global_position.snappedf(0.1), s.get("state")])
	await wait(3.0)
	check(not str(hud.get("_manual_prompt")).contains(line["name"]), "and it goes away by itself")
	put(start + Vector3(0, 0.1, 7), Vector3.FORWARD, 6.0)
	await play(3.0, func() -> Dictionary:
		return {"fwd": 1.0, "interact": 1.0} if L.get("_offered") == 0 else {"fwd": 1.0}, func() -> bool: return L.get("active") == 0)
	await wait(0.1)
	check(L.get("active") == 0 and stolen.size() >= 2 and m.get("_waypoint") != third, "the button starts it: card, clock and marker")
	L.call("stop", "")
	await step({})
	await step({})
	check(m.get("_waypoint") == third, "ended: the marker is back on the mission at once")
	# picked on the map
	put(city.get("marks")["plaza"])
	m.call("start", "legend_0")
	put(start + Vector3(0, 0.1, 7), Vector3.FORWARD, 6.0)
	await play(3.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return L.get("active") == 0)
	check(L.get("active") == 0, "a line picked on the map starts without a button")
	L.call("stop", "")
	# later in the game: nobody has to read anything
	g.set("missions_done", {"m1": true, "m2": true, "m3": true})
	stolen.clear()
	put(start + Vector3(0, 0.1, 7), Vector3.FORWARD, 6.0)
	await wait(1.6, {"fwd": 1.0})
	check(L.get("active") < 0 and stolen.is_empty(), "after mission 3 rolling over it still changes nothing")
	C().erase("legend_0")
	var at := [-1.0]
	for attempt in 6:
		await _ride_first_line(func() -> void:
			if at[0] < 0.0 and L.get("active") == 0:
				at[0] = L.get("_grind"))
		if C().has("legend_0"):
			break
	check(at[0] >= 10.0 and at[0] < 12.0, "just riding it brings the card at half the grind (%.1f m)" % at[0])
	check(C().has("legend_0"), "and the line counts, with no button pressed")
	g.disconnect("mission_objective", card)
	g.disconnect("mission_timer", clock)

## Spawn Statement as a player rides it: roll, pop onto the rail, hold it.
func _ride_first_line(look: Callable) -> void:
	put(Vector3(0, 0.25, 38), Vector3.FORWARD, 3.0)
	await play(16.0, func() -> Dictionary:
		var v := {"fwd": 1.0}
		look.call()
		if int(s.get("state")) == GRIND:
			return balance(v)
		if pos().z < 33.0 and pos().z > 30.2 and int(s.get("state")) == 0:
			v["ollie"] = 1.0
		if int(s.get("state")) == 1 and pos().z > 0.0:
			v["grind"] = 1.0
		return v, func() -> bool: return C().has("legend_0"))

func _lines() -> void:
	hold(0)
	C().erase("legend_0")
	var L: Node = m.get("legends")
	g.set("missions_done", {"m1": true, "m2": true, "m3": true})
	var seen := {"plain": 0.0, "whole": 0.0}
	var spy := func(_i: int) -> void: seen["whole"] = float(C()["legend_0"])
	L.connect("ridden", spy)
	for attempt in 6:
		await _ride_first_line(func() -> void:
			if L.get("_trying") == 0:
				seen["plain"] = float(L.get("score")) + float(L.get("_banked")) + float(L.get("_time")) * 100.0)
		if C().has("legend_0"):
			break
	L.disconnect("ridden", spy)
	check(seen["whole"] > seen["plain"] + 300.0, "Spawn Statement, really ridden: the combo he is in counts (%d, %d without it)" % [seen["whole"], seen["plain"]])
	C()["legend_0"] = 5000
	check(L.call("next_target", 0) == "gold needs 3,500 more", "the card names the gap: %s" % L.call("next_target", 0))
	# Bowl Shark points at the lip first
	put((L.get("LINES")[9]["start"] as Vector3) + Vector3(0, 0.1, 4), Vector3.FORWARD, 6.0)
	await play(2.5, func() -> Dictionary:
		return {"fwd": 1.0, "interact": 1.0} if L.get("_offered") == 9 else {"fwd": 1.0}, func() -> bool: return L.get("active") == 9)
	var first: Vector3 = L.call("next_point")
	C().erase("legend_9")
	check(String(L.call("checklist")).contains("Silver %s: stay on the lip, then drop in" % load("res://story/missions.gd").call("commas", L.call("targets", 9)[1])), "the card says what silver takes: %s" % L.call("checklist"))
	L.set("_grind", 9.0)
	check(first.distance_to(Vector3(0, 0.2, -17)) < 1.0, "and that is the rim of the bowl, not the rail overhead: %s" % first)
	check(L.get("active") == 9 and first != L.get("LINES")[9]["via"][0] and L.call("next_point") == L.get("LINES")[9]["via"][0], "Bowl Shark: the lip first, then the marker")
	L.call("stop", "")
	# Pipe Dream without the button: every swing comes back over the start
	C().erase("legend_10")
	put(Vector3(126, 0.25, 112), Vector3.RIGHT, 7.0)
	await play(20.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return C().has("legend_10"))
	check(C().has("legend_10"), "Pipe Dream counts for somebody who just rides the pipe (%d)" % C().get("legend_10", 0))
	# the yard's own crew stands beside that pipe: they let him ride it, and only while he does
	L.call("stop", "")
	put(Vector3(126, 0.25, 112), Vector3.RIGHT, 7.0)
	var man: Node3D = crowd.call("spawn", "thug", Vector3(126, 0.2, 108), {"tag": "ambient"})
	var fight: Node = get_first_node_in_group("combat")
	await wait(1.2)
	L.call("_count", 10)
	var spared: bool = not fight.call("hurt", 30.0, man.global_position, "heavy")
	L.call("stop", "")
	check(spared and fight.call("hurt", 30.0, man.global_position, "heavy"), "on the pipe the yard's crew holds off, off it they do not")
	man.queue_free()
	await wait(2.5)

func _goods() -> void:
	C().erase("goods")
	C().erase("worn")
	var before: Dictionary = (g.get("upgrades") as Dictionary).duplicate()
	var rows: Array = Goods.call("rows")
	var total: int = Goods.call("total")
	g.set("money", 100)
	check(rows.size() == 14 and not Goods.call("buy", "gold") and g.get("money") == 100, "14 things on the shelf, none for free")
	g.set("money", total)
	var visual: Node3D = main.get("visual")
	var board: Node3D = visual.get("board")
	var art: StandardMaterial3D = board.get("_art")
	var plain: Texture2D = art.albedo_texture
	put(city.get("marks")["plaza"])
	var shown := true
	for d: Dictionary in Goods.get_script_constant_map()["BOARDS"]:
		Goods.call("buy", d["id"])
		await wait(0.35)
		shown = shown and art.albedo_texture == Goods.call("texture", d["id"]) and art.albedo_texture != plain and art.albedo_texture != null
	check(shown, "every board shows its own art on the deck he rides")
	shown = true
	var bones: Skeleton3D = visual.get("hero").get("skeleton")
	for d: Dictionary in Goods.get_script_constant_map()["PRINTS"]:
		Goods.call("buy", d["id"])
		await wait(0.35)
		var hold_ := bones.get_node_or_null(^"BackPrint") as Node3D
		shown = shown and hold_ != null and hold_.visible and (hold_.get_child(0) as Decal).texture_albedo == Goods.call("texture", d["id"])
		if shown:
			# the model faces -z: the print has to sit behind the spine and look away from him
			var at := bones.get_bone_global_rest(bones.find_bone("chest")) * (hold_.get_child(0) as Node3D).transform
			shown = at.origin.z > 0.05 and at.basis.y.normalized().z > 0.95
	check(shown, "every print lies on his back")
	Goods.call("wear", "gold")
	await wait(0.35)
	check(art.albedo_texture == plain and Goods.call("worn", "board") == "", "picking the worn board again puts the old one back")
	var rails: int = (city.get("rails") as Array).size()
	main.get("menus").call("open_shop") # with the game paused behind the page
	for i in 3:
		Goods.call("buy", "hq")
		var from := Time.get_ticks_usec()
		turf.get("hq").call("refresh")
		print("       stage %d built in %d ms" % [i + 1, (Time.get_ticks_usec() - from) / 1000])
		await wait(0.4)
	check(paused and turf.get("hq").get_node_or_null(^"Stage3") != null, "it is built behind the shop page")
	main.get("menus").call("_resume")
	await wait(0.1)
	var hq: Node3D = turf.get("hq")
	check(Goods.call("hq_stage") == 3 and hq.get_node_or_null(^"Stage1") and hq.get_node_or_null(^"Stage2") and hq.get_node_or_null(^"Stage3"), "HQ stands in all three stages")
	check(g.get("money") == 0 and int(Goods.call("price", "hq")) == -1 and (Goods.call("rows") as Array).all(func(r: Dictionary) -> bool: return r["price"] == -1), "the whole shelf costs $%d and then it is empty" % total)
	check(g.get("upgrades") == before, "and none of it makes him stronger")
	var mine: Array = hq.get("_rails")
	check(mine.size() == 2 and (city.get("rails") as Array).size() > rails, "the roof drop brings %d rails" % mine.size())
	for r: Object in mine:
		var clear := true # his body over the whole length, but for the first metre over the roof
		var body := PhysicsShapeQueryParameters3D.new()
		body.shape = CapsuleShape3D.new()
		(body.shape as CapsuleShape3D).radius = 0.3
		(body.shape as CapsuleShape3D).height = 1.6
		body.collision_mask = s.get("collision_mask")
		body.exclude = [s.get_rid()]
		for d in range(1, int(r.get("length"))):
			body.transform.origin = (r.call("sample", float(d)) as Vector3) + Vector3.UP * 1.05
			var hit := s.get_world_3d().direct_space_state.intersect_shape(body, 1)
			if not hit.is_empty():
				clear = false
				print("       in the way at %s: %s" % [body.transform.origin.snappedf(0.1), (hit[0]["collider"] as Node).get_path()])
		var low := [100.0, 0.0]
		await ride_rail(r, 6.0, func() -> bool:
			if s.get("rail") == r and int(s.get("state")) == GRIND:
				low[0] = minf(low[0], s.global_position.y)
				low[1] = maxf(low[1], s.global_position.y)
			return low[0] < 1.4)
		check(clear and low[1] > 7.0 and low[0] < 1.4, "he grinds it from the roof (%.1f m) to the plaza (%.1f m), nothing in the way" % [low[1], low[0]])
	# the rent grows in steps, the medals follow the save
	var piles: Array = []
	for cash: float in [0.0, 60.0, 300.0, 600.0, 800.0, 1000.0]:
		C()["till"] = cash
		hq.call("refresh")
		piles.append((hq.get("_pile") as MultiMesh).visible_instance_count)
	check(piles == [0, 7, 20, 40, 60, 84], "five sizes of pile up to $1,000: %s" % [piles])
	C()["till"] = 0.0
	C()["medals"] = {"m1": 7, "m2": 1}
	g.set("missions_done", {"m1": true, "m2": true})
	C()["legend_0"] = 99999
	C().erase("legend_1")
	hq.call("refresh")
	var hung: PackedInt32Array = hq.get("_metals")
	check([hung[0], hung[1], hung[2], hung[12], hung[13]] == [3, 1, 0, 3, 0], "gold, bronze and empty sockets, missions first, then the lines: %s" % hung)
	put(Vector3(0, 0.2, 60))
	C()["goods"] = {}
	await wait(0.4)
	check(not (hq.get_node(^"Stage2") as Node3D).visible and (mine[0].call("sample", 1.0) as Vector3).y < -20.0, "a new game starts with the bare house and no ghost rails")
	C()["goods"] = {"hq_1": true, "hq_2": true}
	await wait(0.4)
	check((hq.get_node(^"Stage2") as Node3D).visible and (mine[0].call("sample", 1.0) as Vector3).y > 0.0, "and a loaded save brings them back")

func _save() -> void:
	hold(2)
	C()["till"] = 321.5
	C()["goods"] = {"static": true, "hq_1": true}
	C()["worn"] = {"board": "static"}
	C()["run"] = {"n": 3, "best": 8, "last": "raid", "clock": 100.0, "cold": {"job_run": 90.0}, "hot": "hit", "hot_until": 300.0}
	turf.call("start_raid", "The Cut", "collector")
	var text: String = g.call("save_text")
	turf.call("end_raid")
	g.call("reset_progress")
	await wait(0.3)
	check(Goods.call("worn", "board") == "" and int(Run.call("length")) == 0 and int(turf.call("till")) == 0, "a new game has none of it")
	check(g.call("apply_save", text), "the save reads back")
	await wait(0.3)
	check(turf.call("owned", "The Cut") and turf.get("raid") == "", "a save made during a raid gives the district back")
	check(int(turf.call("till")) >= 321 and Goods.call("has", "static") and Goods.call("worn", "board") == "static" and Goods.call("hq_stage") == 1, "till, goods and what he wears are kept")
	check(int(Run.call("length")) == 3 and int(Run.call("best")) == 8 and Run.call("cold", "job_run") and Run.call("hot") == "hit", "and so is the run")
