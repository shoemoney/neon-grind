extends SceneTree
## Drives every mission through its real triggers with stub player / city / crowd.
## Autoloads are fetched by path: their globals do not exist while a --script main loop compiles.

class StubPlayer extends Node3D:
	signal ollied(power: float)
	signal trick_started(name: String)
	var state := 0
	var speed := 0.0
	var velocity := Vector3.ZERO
	var flip_kind := ""
	var skitch_target: Node3D
	var use_virtual_input := true
	var rail: Rail
	var tricks := StubTricks.new()
	var input_on := true

	func set_input_enabled(b: bool) -> void:
		input_on = b
	var virtual_input: Dictionary = {}

	func teleport(pos: Vector3, _facing: Vector3) -> void:
		position = pos
		state = 0
		speed = 0.0

class StubTricks extends Node:
	var running := false

	func active() -> bool:
		return running

class StubRig extends Node:
	var shots := 0
	var chasing := 0

	func cinematic(_pos: Vector3, _look: Vector3, _seconds: float) -> void:
		shots += 1

	func chase() -> void:
		chasing += 1

class StubCity extends Node3D:
	var rails: Array = []
	var lanes: Array = []
	var marks: Dictionary = {}
	var tag_spots: Array[Dictionary] = []

	func district_at(p: Vector3) -> String:
		if absf(p.x) <= 48.0 and absf(p.z) <= 48.0:
			return "Diamond Plaza"
		if p.x >= 72.0 and p.z >= 72.0:
			return "Razorback Yard"
		if absf(p.x) <= 48.0 and p.z <= -72.0:
			return "Neon Row"
		return ""

	func ground_height(x: float, _z: float) -> float:
		return -5.0 if x < -111.0 and x > -139.0 else 0.15

class StubCrowd extends Node3D:
	var actors: Array = []

	func spawn(kind: String, pos: Vector3, _opts: Dictionary) -> Node3D:
		var n := Node3D.new()
		n.position = pos
		n.set_meta("kind", kind)
		add_child(n)
		actors.append(n)
		return n

	func clear(_tag: String) -> void:
		for a: Node in actors:
			a.queue_free()
		actors.clear()

var G: Node
var m: Node3D
var p: StubPlayer
var city: StubCity
var crowd: StubCrowd
var fails := 0
var results: Array = [] ## [id, success]
var credit_count := 0

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func tick(seconds: float = 0.1, dt: float = 0.1) -> void:
	for i in int(ceil(seconds / dt - 0.001)):
		m.tick(dt)

func put(pos: Vector3, state: int = 0, speed: float = 0.0) -> void:
	p.position = pos
	p.state = state
	p.speed = speed

## Move along in small steps so travelled metres count.
func ride(state: int, metres: float) -> void:
	p.state = state
	p.speed = 10.0
	for i in int(metres) + 1:
		p.position.x += 1.0 if i % 40 < 20 else -1.0
		m.tick(0.1)

func won(id: String) -> bool:
	return results.has([id, true]) and G.missions_done.has(id) and m.active == ""

func lost(id: String) -> bool:
	return results.back() == [id, false] and m.active == ""

func _build() -> void:
	city = StubCity.new()
	city.rails = [
		Rail.new(PackedVector3Array([Vector3(-20, 1, 10), Vector3(20, 1, 10)]), "rail"),
		Rail.new(PackedVector3Array([Vector3(-60, 7.5, -60), Vector3(60, 7.5, -60), Vector3(60, 7.5, 60), Vector3(-60, 7.5, 60)]), "neon", true),
		Rail.new(PackedVector3Array([Vector3(-40, 6.5, -150), Vector3(-40, 6.5, -80)]), "ledge"),
	]
	city.marks = {"spawn": Vector3(0, 0.2, 38), "yard": Vector3(110, 0.2, 110)}
	for s: Array in [[Vector3(-30, 1.5, 30), "Diamond Plaza"], [Vector3(30, 1.5, 30), "Diamond Plaza"], [Vector3(-12, 1.5, -90), "Neon Row"], [Vector3(12, 1.5, -130), "Neon Row"]]:
		city.tag_spots.append({"pos": s[0], "normal": Vector3.BACK, "district": s[1]})
	root.add_child(city)
	p = StubPlayer.new()
	root.add_child(p)
	G.city = city
	G.player = p
	var world := Node3D.new()
	root.add_child(world)
	crowd = StubCrowd.new()
	world.add_child(crowd)
	var script: GDScript = load("res://story/missions.gd")
	m = script.new()
	world.add_child(m)
	m.set_process(false)

func _run() -> void:
	G = root.get_node("G")
	G.save_enabled = false
	G.reset_progress()
	_build()
	G.state = "play"
	G.mission_finished.connect(func(id: String, _t: String, ok: bool, _r: int) -> void: results.append([id, ok]))
	m.credits.connect(func() -> void: credit_count += 1)
	await process_frame
	_test_lines()
	await _test_start_ring()
	_test_m1()
	_test_m2()
	_test_m3()
	_test_m4()
	_test_m5()
	_test_m6()
	_test_m7()
	_test_m8()
	_test_m9()
	_test_m10()
	_test_m11()
	_test_m12()
	_test_story()
	_test_goal_types()
	_test_side()
	_test_map_pages()
	_test_followup()
	print("test_missions: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)

func _test_lines() -> void:
	print("lines.json")
	var lines: Array = JSON.parse_string(FileAccess.get_file_as_string("res://story/lines.json"))
	var ids: Dictionary = {}
	var short := true
	for l: Dictionary in lines:
		ids[l["id"]] = true
		short = short and String(l["text"]).split(" ", false).size() <= 16 and l["speaker"] in ["SHOEMONEY", "DELLA", "RAZORBACK", "VOSS", "NOVA"]
	check(lines.size() >= 56 and lines.size() <= 80 and ids.size() == lines.size() and short, "%d unique lines, valid speakers, <= 16 words" % lines.size())
	var missing: Array = []
	for d: Dictionary in load("res://story/mission_data.gd").missions():
		var used: Array = d["outro"].duplicate()
		used.append(d.get("stakes", ""))
		for s: Dictionary in d["steps"]:
			used.append_array([s.get("say", ""), s.get("then", "")])
		for u: String in used:
			if u != "" and not ids.has(u):
				missing.append(u)
	check(missing.is_empty(), "every mission line id exists %s" % [missing])

func _test_start_ring() -> void:
	print("start ring / waypoint")
	put(Vector3(20, 0.2, 60))
	var way: Array = []
	G.waypoint_changed.connect(func(on: bool, at: Vector3) -> void: way.append([on, at]))
	tick()
	check(way.size() > 0 and way.back() == [true, m.mark("spawn")], "next story mission is waypointed")
	check(m.list().size() == 12 and m.list()[0]["unlocked"] and not m.list()[1]["unlocked"], "list(): 12 missions, only the first unlocked")
	check(m.list()[11]["id"] == "m8", "the boss is last")
	put(m.mark("spawn"))
	tick(1.2)
	check(m.active == "m1", "rolling slowly into the ring starts m1")
	m.abort()
	tick(2.0)
	check(m.active == "", "ring does not restart until the player leaves it")

func _test_m1() -> void:
	print("m1 Fresh Grip")
	put(Vector3(0, 0.2, 30))
	m.start("m1")
	G.player_down.emit()
	m.fail("x")
	check(m.active == "m1", "cannot be failed")
	put(p.position, 0, 6.0)
	tick()
	check(m.step_index == 1, "push")
	p.ollied.emit(1.0)
	tick()
	check(m.step_index == 2, "ollie")
	G.trick_landed.emit("Kickflip", 300)
	tick()
	check(m.step_index == 3, "flip")
	ride(2, 9.0)
	check(m.step_index == 4, "grind long rail")
	p.state = 3
	tick(0.7)
	check(m.step_index == 5, "manual link")
	G.bank(1500, "small")
	tick()
	check(m.active == "m1", "1,500 is not enough")
	G.bank(2100, "big")
	tick()
	check(won("m1") and G.money >= 500, "bank 2,000 wins and pays")

func _test_m2() -> void:
	print("m2 Paint the Town")
	put(Vector3(0, 0.2, 60))
	m.start("m2")
	var spots: PackedVector3Array = m.targets()
	check(spots.size() == 4, "4 tag targets")
	put(spots[0])
	p.virtual_input = {"interact": 1.0}
	tick(0.5)
	check(m.targets().size() == 4, "0.5 s hold is not enough")
	tick(0.5)
	check(m.targets().size() == 3 and crowd.actors.size() == 3, "tagged; first thugs attack")
	G.player_down.emit()
	check(lost("m2"), "fails when dropped")
	m.retry()
	check(m.active == "m2" and m.targets().size() == 4, "retry restarts the one-step tagging cleanly")
	for i in 6:
		if m.active != "m2":
			break
		put(m.targets()[0])
		tick(1.0)
	p.virtual_input = {}
	check(won("m2"), "painting the rest wins")
	check(float(G.turf["Diamond Plaza"]) == 0.25 and float(G.turf["Neon Row"]) == 0.25, "tags raise turf in quarter steps")

func _gates() -> void:
	for i in 12:
		if m.active == "":
			return
		put(m.targets()[0], 0, 12.0)
		tick()

func _test_m3() -> void:
	print("m3 Drainage")
	m.start("m3")
	tick(46.0, 0.5)
	check(lost("m3"), "timer runs out")
	m.retry()
	check(m.active == "m3" and m.time_left == 45.0, "quick retry resets the timer")
	_gates()
	check(won("m3"), "12 gates wins")

func _test_m4() -> void:
	print("m4 Sky Tax")
	m.start("m4")
	G.player_down.emit()
	check(lost("m4"), "fails when dropped")
	m.retry()
	var bags: PackedVector3Array = m.targets()
	for i in 5:
		put(bags[i] - Vector3.UP * 0.9, 1)
		tick()
	check(m.active == "m4", "bags alone are not enough")
	ride(2, 151.0)
	check(won("m4"), "5 bags + 150 m wins")

func _crates() -> Array:
	return m.get_children().filter(func(n: Node) -> bool: return n.has_signal("smashed") and not n.is_queued_for_deletion())

func _test_m5() -> void:
	print("m5 Repo Men")
	put(m.mark("yard"))
	m.start("m5")
	check(crowd.actors.size() == 8 and _crates().size() == 6, "8 thugs, 6 crates")
	G.player_down.emit()
	check(lost("m5"), "fails when dropped")
	m.retry()
	for c: Node in _crates():
		c.take_hit(10.0, Vector3.ZERO, "bash")
	tick()
	check(m.active == "m5", "crates alone are not enough")
	for i in 8:
		G.enemy_downed.emit("thug", m.mark("yard"))
	tick()
	check(won("m5"), "6 crates + 8 downed wins")

func _skitch() -> void:
	var limo: Node3D = get_nodes_in_group("vehicles").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())[0]
	p.skitch_target = limo
	p.state = 5
	p.speed = 9.0
	for i in 200:
		if m.step_index > 0:
			break
		limo.advance(0.1)
		p.position = limo.position + Vector3(0, 0, 1)
		m.tick(0.1)

func _test_m6() -> void:
	print("m6 Hot Wheels")
	put(m.mark("shop"))
	m.start("m6")
	_skitch()
	check(m.step_index == 1 and int(G.heat) == 3, "150 m skitch steals the drive, heat 3")
	G.player_down.emit()
	check(lost("m6") and G.heat == 0.0, "busted during escape fails")
	m.retry()
	check(m.active == "m6" and m.step_index == 1 and int(G.heat) == 3, "retry keeps the drive (current step only)")
	G.add_heat(-3.0)
	tick()
	check(won("m6"), "losing the heat wins")

func _test_m7() -> void:
	print("m7 Special Delivery")
	put(m.mark("yard"))
	m.start("m7")
	tick()
	check(m.step_index == 1 and m.time_left == 90.0, "pickup starts the 90 s clock")
	G.bailed.emit()
	check(absf(m.time_left - 82.0) < 0.01, "bail drops time")
	tick(83.0, 0.5)
	check(lost("m7"), "clock runs out")
	m.retry()
	check(m.step_index == 1 and m.time_left == 90.0, "retry from the delivery step")
	put(m.mark("heights"))
	tick()
	check(won("m7"), "delivered")

func _test_m8() -> void:
	print("m8 Hostile Takeover")
	put(m.mark("heights"))
	m.start("m8")
	put(m.mark("boss_arena"))
	tick()
	tick(20.5, 0.5)
	check(m.step_index == 2 and crowd.actors.any(func(a: Node) -> bool: return a.get_meta("kind") == "boss"), "arena, survive, boss spawns")
	G.player_down.emit()
	check(lost("m8"), "boss can drop you")
	m.retry()
	check(m.step_index == 2, "retry at the boss, not earlier")
	G.enemy_downed.emit("boss", m.mark("boss_arena"))
	tick()
	check(won("m8") and credit_count == 1, "boss down wins, credits signal")

func _test_map_pages() -> void:
	print("menu pages")
	var shape := ["id", "title", "blurb", "reward", "pos", "done", "unlocked", "active"]
	for method: String in ["list_jobs", "legend_lines"]:
		var rows: Array = m.call(method)
		var ok := rows.all(func(r: Dictionary) -> bool: return r.has_all(shape))
		check(ok and rows.size() == (6 if method == "list_jobs" else 12), "%s(): %d rows in the menu shape" % [method, rows.size()])
	G.collectibles["rep"] = 3
	var rep: Dictionary = m.reputation()
	check(rep["level"] == 3 and rep["progress"] > 0.0 and rep["title"] != "", "reputation(): level, title, progress")
	m.set_tint(2)
	var tints: Array = m.list_tints()
	check(tints.size() == 21 and tints[2]["current"] and tints[3]["unlocked"] and not tints[4]["unlocked"], "list_tints()")
	m.set_tint(20)
	check(G.collectibles["tint"] == 3, "set_tint() cannot skip levels")
	put(Vector3(0, 0.2, 60))
	var row: Dictionary = m.legend_lines()[2]
	G.waypoint_changed.emit(true, row["pos"])
	var seen: Array = []
	var spy := func(_on: bool, at: Vector3) -> void: seen.append(at)
	G.waypoint_changed.connect(spy)
	tick(0.5)
	check(seen.is_empty() or seen.back() == row["pos"], "a waypoint set from the map is not overwritten")
	G.waypoint_changed.disconnect(spy)
	G.waypoint_changed.emit(false, Vector3.ZERO)

class StubMenus extends Node:
	var _first_wait := 1.0
	var page := ""

func _jump(from: Vector3, to: Vector3) -> void:
	put(from, 0, 8.0)
	tick()
	put((from + to) * 0.5 + Vector3.UP * 2.0, 1, 8.0)
	tick()
	put(to, 0, 8.0)
	tick()

func _test_followup() -> void:
	print("follow-up")
	# silent legend line
	m.abort()
	var said: Array = []
	var toast := func(t: String, _k: String) -> void:
		if t.begins_with("Legend"):
			said.append(t)
	var clock := func(s: float) -> void:
		if s >= 0.0:
			said.append(s)
	G.toast.connect(toast)
	G.mission_timer.connect(clock)
	var legends: Node = m.legends
	var start: Vector3 = legends.LINES[0]["start"]
	put(start + Vector3(0, 0, 5), 0, 6.0)
	tick()
	put(start, 0, 6.0)
	tick(1.0)
	check(legends.active == 0 and said.is_empty(), "rolling over a Legend Line start shows nothing")
	ride(2, 12.0)
	check(not said.is_empty(), "it appears once the line is being performed")
	legends.stop("")
	G.toast.disconnect(toast)
	G.mission_timer.disconnect(clock)
	# pickups clear of spawn
	var spawn: Vector3 = m.mark("spawn")
	var nearest := INF
	for at: Vector3 in m.logo_points():
		nearest = minf(nearest, Vector2(at.x - spawn.x, at.z - spawn.z).length())
	check(nearest >= 8.0 and Vector2(start.x - spawn.x, start.z - spawn.z).length() >= 8.0, "no pickup within 8 m of spawn (nearest %.1f)" % nearest)
	# named gaps
	_jump(Vector3(113, 2.4, -84), Vector3(96, 1.0, -84))
	check(G.collectibles.get("gaps", {}).has("Mega Gap"), "Mega Gap")
	_jump(Vector3(134, 0.2, -112), Vector3(150, 0.2, -112))
	check(G.collectibles.get("gaps", {}).has("Mirror Pool"), "Mirror Pool")
	# first mission waits for the card
	G.missions_done.clear()
	var menus := StubMenus.new()
	menus.add_to_group("menus")
	root.add_child(menus)
	put(Vector3(30, 0.2, 60))
	m.start("m1")
	tick()
	check(m.active == "", "m1 waits while the card is due")
	menus._first_wait = -1.0
	menus.page = "first"
	tick()
	check(m.active == "", "m1 waits while the card is open")
	menus.page = ""
	tick()
	check(m.active == "m1", "m1 begins once the card closes")
	m.abort()
	menus.free()

func _convoy() -> Array:
	return m.step_nodes().filter(func(n: Node) -> bool: return n is AnimatableBody3D and not n.is_queued_for_deletion())

func _test_m9() -> void:
	print("m9 Rush Hour")
	put(Vector3(0, 0.2, -60))
	m.start("m9")
	var cars := _convoy()
	check(cars.size() == 3, "a convoy of 3")
	p.skitch_target = cars[0]
	put(cars[0].position, 5, 9.0)
	tick(1.2)
	tick(1.2)
	check(m.step_index == 0, "one car counts once")
	p.skitch_target = cars[1]
	tick(1.2)
	put(cars[2].global_transform * Vector3(0, 1.6, 0), 0, 9.0)
	tick()
	check(m.step_index == 1 and m.time_left == 80.0, "two skitched and a roof landing start the chase")
	tick(81.0, 0.5)
	check(lost("m9"), "courier gets away")
	m.retry()
	for i in 60:
		if m.active != "m9":
			break
		put(_convoy()[0].position + Vector3(0, 0, 3), 5, 11.0)
		tick()
	check(won("m9"), "staying on the courier wins")

func _test_m10() -> void:
	print("m10 Blackout")
	var rails_before: int = city.rails.size()
	for x: float in [-30.0, 0.0, 30.0]:
		city.rails.append(Rail.new(PackedVector3Array([Vector3(x, 0.6, -20), Vector3(x, 0.6, 20)]), "rail"))
	var lamp := OmniLight3D.new()
	city.add_child(lamp)
	put(Vector3(0, 0.2, 0))
	m.start("m10")
	var rails: Array = m.pieces.power_rails("Diamond Plaza", 3)
	check(rails.size() == 3, "three power rails")
	for r: Rail in rails:
		p.rail = r
		put(r.sample(0.0), 2, 8.0)
		tick()
		ride(2, 5.0)
	check(m.step_index == 1 and not lamp.visible, "grinding all three kills the district lights")
	var drone: Vector3 = m._goals[0]["drones"][0].position
	for i in 30:
		if m.active == "":
			break
		put(Vector3(m._goals[0]["drones"][0].position.x, 0.2, m._goals[0]["drones"][0].position.z), 0, 2.0)
		tick()
	check(lost("m10") and lamp.visible, "a drone light spots you; lights come back (%s)" % [drone])
	m.retry()
	put(m.mark("hq"))
	tick()
	check(won("m10") and lamp.visible, "reaching HQ wins and restores the lights")
	city.rails.resize(rails_before)
	lamp.free()

func _test_m11() -> void:
	print("m11 Bad Company")
	put(Vector3(0, 0.2, 60))
	m.start("m11")
	for a: Node in crowd.actors:
		a.queue_free()
	tick()
	check(m.step_index == 1, "lieutenant down")
	tick()
	var door: Vector3 = m._goals[0]["door_pos"]
	for a: Node3D in m._goals[0]["raiders"]:
		a.position = door + Vector3(30, 0, 0)
	tick(90.0, 0.5)
	check(m.active == "m11", "raiders away from the door do no harm")
	for a: Node3D in m._goals[0]["raiders"]:
		a.position = door
	tick(60.0, 0.5)
	check(lost("m11"), "shutter buckles if the raiders are left alone")
	m.retry()
	var waves := 0
	for i in 12:
		if m.active != "m11":
			break
		tick()
		if m.active == "m11":
			waves += 1 if not m._goals[0]["raiders"].is_empty() else 0
			for a: Node in m._goals[0]["raiders"]:
				a.queue_free()
	check(won("m11") and waves == 3, "3 waves held (%d)" % waves)

func _test_m12() -> void:
	print("m12 The Long Way Down")
	put(Vector3(0, 0.2, 60))
	m.start("m12")
	put(m.mark("mega_top"))
	tick()
	check(m.step_index == 1, "top of the ramp")
	var points: Array = []
	for s: Dictionary in m._def["steps"].slice(1):
		points.append(s["goals"][0]["pos"])
	put(points[0])
	tick()
	check(m.step_index == 1, "a checkpoint without a combo does not count")
	p.tricks.running = true
	for i in 2:
		put(points[i], 3, 8.0)
		tick()
	check(m.step_index == 3, "two checkpoints in one combo")
	put(points[1] + Vector3(-4, 0, 0), 0, 8.0)
	tick()
	p.tricks.running = false
	tick()
	check(lost("m12"), "banking or dropping the combo fails")
	m.retry()
	check(m.step_index == 3, "retry from the last checkpoint")
	p.tricks.running = true
	for i in [2, 3]:
		put(points[i], 3, 8.0)
		tick()
	p.tricks.running = false
	check(won("m12"), "rolled into The Cut")

func _test_story() -> void:
	print("story: stakes, turf reactions, flyover, economy")
	var heard: Array = []
	var ear := func(who: String, t: String, _d: float) -> void: heard.append([who, t])
	G.subtitle.connect(ear)
	put(Vector3(0, 0.2, 60))
	m.start("m2")
	tick(12.0, 0.5)
	check(heard.size() >= 2 and heard[0][1].begins_with("Every magenta"), "stakes line first, then the intro")
	m.abort()
	var missing: Array = []
	for d: Dictionary in load("res://story/mission_data.gd").missions():
		if d["outro"].is_empty() or not (d.has("stakes") or d["steps"].any(func(s: Dictionary) -> bool: return s.has("say"))):
			missing.append(d["id"])
	check(missing.is_empty(), "every mission opens and closes with a line")
	G.collectibles.erase("voss_turf")
	heard.clear()
	for d: String in G.DISTRICTS:
		G.add_turf(d, 1.0)
	tick(20.0, 0.5)
	check(heard.any(func(h: Array) -> bool: return h[0] == "VOSS"), "Voss reacts to your turf")
	G.subtitle.disconnect(ear)
	var rig := StubRig.new()
	rig.name = "CameraRig"
	m.get_parent().add_child(rig)
	m.start("m3")
	check(m.intro_running() and not p.input_on, "flyover starts and holds the input")
	tick(1.0)
	check(m.time_left == 45.0 and rig.shots > 0, "the mission clock waits")
	tick(2.0)
	check(not m.intro_running() and p.input_on and rig.chasing == 1, "ends after 2.5 s")
	m.start("m3")
	tick(0.2)
	p.virtual_input = {"ollie": 1.0}
	tick()
	check(not m.intro_running() and p.input_on, "ollie skips it")
	p.virtual_input = {}
	m.abort()
	rig.free()
	_economy()

## Income of a 100 % run against the price of everything in the shop.
func _economy() -> void:
	var rewards: Array = []
	for d: Dictionary in load("res://story/mission_data.gd").missions():
		rewards.append(d["reward"])
	var missions_sum: int = rewards.reduce(func(a: int, b: int) -> int: return a + b)
	var jobs_sum := 0
	var script: GDScript = load("res://story/jobs.gd")
	for level in 20:
		var each := 0
		for type: String in script.TYPES:
			each += script.pay(type, level)
		jobs_sum += each / script.TYPES.size()
	var gap_sum := 0
	for gap: Dictionary in m._gaps:
		gap_sum += gap["reward"]
	var income := {
		"missions": missions_sum, "street jobs to rep 20": jobs_sum, "30 logos + bonus": 30 * 100 + 5000,
		"%d wall tags" % 47: 47 * 50, "gaps": gap_sum, "12 legend lines": 12 * load("res://story/legends.gd").CLEAR_CASH,
		"score attack golds": 5 * 1700, "fights, crates, combos (estimate)": 8000,
	}
	var total := 0
	for k: String in income:
		total += income[k]
		print("    %-36s $%d" % [k, income[k]])
	var shop: Array = m.get_script().shop_items()
	var cost := 0
	var cheapest := 1 << 30
	for item: Dictionary in shop:
		cheapest = mini(cheapest, item["cost"].call(0))
		for level in 5:
			cost += item["cost"].call(level)
	print("    income $%d, all 30 upgrades $%d, cheapest first upgrade $%d" % [total, cost, cheapest])
	check(cheapest > rewards[0] and cheapest <= rewards[0] + rewards[1], "first upgrade lands after mission 1-2")
	check(cost > total * 0.85 and cost < total * 1.1, "everything maxed around 100 %% completion (%.0f %%)" % (100.0 * cost / total))

func _test_goal_types() -> void:
	print("tricks list / deliver with combo alive")
	put(Vector3(0, 0.2, 0))
	m.start_def({"id": "x", "title": "x", "reward": 1, "steps": [{"goals": [{"type": "tricks", "list": ["kickflip", "melon"], "text": "t"}]}]})
	G.trick_landed.emit("Kickflip", 1)
	tick()
	G.trick_landed.emit("Melon Grab", 1)
	tick()
	check(won("x"), "trick list")
	m.start_def({"id": "y", "title": "y", "reward": 1, "steps": [{"combo_alive": true, "goals": [{"type": "goto", "at": "yard", "radius": 3.0, "text": "t"}]}]})
	G.combo_lost.emit()
	check(lost("y"), "combo dropped fails a combo delivery")

func _test_side() -> void:
	print("side activities")
	put(Vector3(0, 0.2, 0))
	m.score_attack("Diamond Plaza")
	G.bank(30000, "x")
	tick(121.0, 0.5)
	var rec: Dictionary = G.collectibles.get("sa_Diamond Plaza", {})
	check(rec.get("medal", 0) == 2 and m.score_district == "", "score attack: silver at 30,000")
	var logos: PackedVector3Array = m.logo_points()
	check(logos.size() == 30 and logos == m.logo_points() and logos[0].y > 8.0, "30 deterministic logos, highest rails first")
	var cash: int = G.money
	put(logos[0] - Vector3.UP * 0.9, 1)
	tick()
	check(G.collectibles["logos"].size() >= 1 and G.money > cash, "logo collected and saved")
	put(Vector3(-20, 6, -100), 0, 8.0)
	tick()
	put(Vector3(0, 8, -100), 1, 8.0)
	tick()
	put(Vector3(20, 6, -100), 0, 8.0)
	tick()
	check(G.collectibles.get("gaps", {}).has("Alley Oop"), "gap bonus across the alley")
	G.add_turf("Razorback Yard", 1.0)
	cash = G.money
	put(Vector3(200, 0, 200), 0, 5.0)
	tick(31.0, 0.5)
	check(G.collectibles.has("owned_Razorback Yard") and G.money >= cash + 50, "owned district pays income")
	var shop: Script = m.get_script()
	var items: Array = shop.shop_items()
	G.money = 1000
	check(items.size() == 6 and items[0]["cost"].call(1) == 2000, "shop items with cost(level)")
	check(shop.buy("pop") and G.upgrades["pop"] == 1 and G.money == 0 and not shop.buy("pop"), "buy() spends and refuses when broke")
	m.start("m3")
	m.abort()
	check(m.active == "" and m.time_left < 0.0, "abort()")
