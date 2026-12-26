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

	var faced := Vector3.ZERO
	func teleport(pos: Vector3, facing: Vector3) -> void:
		faced = facing
		position = pos
		state = 0
		speed = 0.0

class StubTricks extends Node:
	var running := false
	var points := 0

	func total() -> int:
		return points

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

	func spawn(kind: String, pos: Vector3, opts: Dictionary) -> Node3D:
		var n := Node3D.new()
		n.position = pos
		n.set_meta("kind", kind)
		n.set_meta("tag", str(opts.get("tag", "")))
		add_child(n)
		actors.append(n)
		return n

	func clear(tag: String) -> void:
		for a: Variant in actors.duplicate():
			if not is_instance_valid(a) or str((a as Node).get_meta("tag", tag)) == tag:
				actors.erase(a)
				if is_instance_valid(a):
					(a as Node).queue_free()

var G: Node
var m: Node3D
var p: StubPlayer
var city: StubCity
var crowd: StubCrowd
var fails := 0
var results: Array = [] ## [id, success]
var menu_calls := 0 ## failures that went to the results page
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
		_hush(dt)

## These ticks take no real time, so the voice has to be told that they passed: a line that is over is over.
func _hush(dt: float) -> void:
	var sfx := root.get_node_or_null(^"Sfx")
	if sfx == null:
		return
	for left: String in ["_voice_left", "_shout_left"]:
		sfx.set(left, maxf(0.0, float(sfx.get(left)) - dt))
	if sfx.has_method("_update_speech"):
		sfx.call("_update_speech", dt)

func until_lost(limit: float) -> void:
	while m.active != "" and limit > 0.0:
		tick()
		limit -= 0.1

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

## Presses the button a Legend Line offers at its start.
func take_line() -> void:
	p.virtual_input = {"interact": 1.0}
	tick()
	p.virtual_input = {}
	tick()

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
	G.mission_finished.connect(func(id: String, _t: String, ok: bool, _r: int) -> void:
		if ok:
			results.append([id, ok])
		else:
			menu_calls += 1)
	m.mission_failed.connect(func(id: String, _t: String) -> void: results.append([id, false]))
	m.dailies.day_number = 3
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
	await _test_m8()
	_test_m9()
	_test_m10()
	_test_m11()
	_test_m12()
	_test_story()
	_test_goal_types()
	_test_side()
	_test_map_pages()
	_test_followup()
	await _test_restart()
	_test_loops()
	_test_scout()
	_test_onboarding()
	await _test_first_time()
	_test_taunts()
	_test_no_side_business()
	_test_secrets()
	_test_text()
	_test_fits_the_moment()
	_test_save()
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
	check(lines.size() >= 56 and lines.size() <= 130 and ids.size() == lines.size() and short, "%d unique lines, valid speakers, <= 16 words" % lines.size())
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
	check(m.waypoint_label == "Fresh Grip", "and labelled with its name")
	check(way.size() > 0 and way.back() == [true, m.mark("spawn")], "next story mission is waypointed")
	check(m.list().size() == 12 and m.list()[0]["unlocked"] and not m.list()[1]["unlocked"], "list(): 12 missions, only the first unlocked")
	check(m.list()[11]["id"] == "m8", "the boss is last")
	put(m.mark("spawn"))
	tick(1.2)
	check(m.active == "m1", "touching the ring starts m1")
	m.abort()
	put(m.mark("spawn") + Vector3(20, 0, 0))
	tick()
	put(m.mark("spawn") + Vector3(7, 0, 0))
	tick(1.0)
	check(m.active == "", "seven metres off is not a touch")
	p.virtual_input = {"interact": 1.0}
	tick(0.5)
	p.virtual_input = {}
	check(m.active == "m1", "but the button the prompt names works from there")
	m.abort()
	put(m.mark("spawn") + Vector3(20, 0, 0))
	tick()
	put(m.mark("spawn") + Vector3(3, 0, 0), 0, 14.0)
	tick()
	check(m.active == "m1", "at full speed, three metres off its middle, too")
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
	check(m.step_index == 0, "a lesson stands for two seconds")
	tick(2.0)
	check(m.step_index == 1, "push")
	put(p.position, 1, 6.0)
	tick(2.5)
	G.trick_landed.emit("Kickflip", 300)
	check(m.step_index == 1, "thrown off a kicker is not an ollie")
	p.state = 0
	p.ollied.emit(1.0)
	tick(2.1)
	check(m.step_index == 2, "ollie")
	tick(3.0)
	p.trick_started.emit("Kickflip")
	tick()
	check(m.step_index == 2, "a flip off a kicker does not count either")
	p.ollied.emit(1.0)
	G.trick_landed.emit("Kickflip", 300)
	tick(2.1)
	check(m.step_index == 3, "flip")
	ride(2, 9.0)
	check(m.step_index == 4, "grind long rail")
	p.state = 3
	tick(2.1)
	check(m.step_index == 5, "manual link")
	G.bank(1500, "small")
	tick()
	check(m.active == "m1", "1,500 is not enough")
	G.bank(2100, "big")
	tick(2.1)
	check(won("m1") and G.money >= 500, "bank 2,000 wins and pays")
	# somebody who can skate shows it before he is asked
	G.reset_progress()
	put(Vector3(0, 0.2, 30))
	m.start("m1")
	p.ollied.emit(1.0)
	G.trick_landed.emit("Kickflip", 300)
	ride(2, 9.0)
	p.state = 3
	tick(0.6)
	put(p.position, 0, 6.0)
	tick(2.0)
	for i in 5:
		tick(2.1)
	check(m.step_index == 5 and m.active == "m1", "and goes straight through to the first real combo (step %d)" % m.step_index)
	m.abort()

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
	check(m.targets().size() == 3 and crowd.actors.size() == 2, "tagged; the first two attack")
	check(m._goals.size() == 2 and m._goals[1]["type"] == "crew" and m.waypoint_foe != null and m.waypoint_label == "2 LEFT", "the card has a row for them and the marker is on the nearest (%s)" % m.waypoint_label)
	G.player_down.emit()
	check(lost("m2"), "fails when dropped")
	m.retry()
	check(m.active == "m2" and m.targets().size() == 3, "retry keeps the wall that is painted")
	put(m.targets()[0], 0, 9.0)
	tick(0.3)
	check(m.targets().size() == 2, "at speed a wall takes under a third of a second")
	tick(0.2)
	check(m._goals.size() == 2 and m.waypoint_foe != null, "they come back at the next wall after a knockout")
	m._goals[0]["done"] = true
	tick(11.0)
	check(not m._goals[1]["done"] and m.step_index == 0, "with the walls done they still get their fight ...")
	m._goals[0]["done"] = false
	for a in crowd.actors:
		a.queue_free()
	tick(0.2)
	check(m._goals[1]["done"] and m.waypoint_foe == null and m.waypoint_label == "Pink wall", "both down: the row is ticked and the marker goes back to the walls")
	for i in 6:
		if m.step_index != 0:
			break
		put(m.targets()[0])
		tick(1.0)
	p.virtual_input = {}
	check(m.step_index == 1, "four walls lead to the sign-off")
	put(Vector3(0, 0.2, 20))
	tick(0.2)
	check(m.combo_goal == 2500 and m.combo_row == 0, "the HUD knows what the combo has to reach")
	G.bank(1400, "x")
	check("m2_chain" in m._queued, "a miss: Della names a chain")
	tick(0.2)
	check(m._prompt != "" and m.combo_goal == 2000 and m.active == "m2", "he is offered another go, and the goal comes down a step (%d)" % m.combo_goal)
	G.bank(1834, "x")
	tick(0.2)
	check(m.combo_goal == 1500 and "m2_near" in m._queued, "another: now it asks for what he has done already (%d)" % m.combo_goal)
	tick(11.0)
	check(m.combo_goal == 1000 and m.active == "m2", "nothing at all for ten seconds counts as a try (%d)" % m.combo_goal)
	tick(40.0)
	check(m.combo_goal == 600 and m.active == "m2", "the last step is one long grind, and there it stays (%d)" % m.combo_goal)
	G.bank(620, "x")
	tick()
	check(won("m2") and m.combo_goal == 0 and m._prompt == "", "and that wins")
	check(m._tags.all(func(t: Dictionary) -> bool: return t["done"] or t["district"] != "Diamond Plaza"), "and every wall there is ours")
	check(float(G.turf["Diamond Plaza"]) >= 0.25 and fmod(float(G.turf["Diamond Plaza"]), 0.25) == 0.0, "tags raise turf in quarter steps")

func _gates() -> void:
	for i in 12:
		if m.active == "":
			return
		put(m.targets()[0], 0, 12.0)
		tick()

func _test_m3() -> void:
	print("m3 Drainage")
	put(m.mark("cut_south"))
	m.start("m3")
	check(m.pieces.flood != null, "the flood is coming")
	until_lost(8.0)
	check(lost("m3"), "standing still, it takes you")
	m.retry()
	check(m.active == "m3" and m.time_left == 35.0 and p.velocity.length() > 6.0, "retry resets the clock and starts rolling")
	for i in 6:
		put(m.targets()[0], 0, 12.0)
		tick()
	check(m.step_index == 1, "a checkpoint halfway")
	var here := p.position
	G.player_down.emit()
	m.retry()
	check(m.step_index == 1 and p.position.distance_to(here) < 1.0 and m.pieces.flood.gap(p.position) > 15.0, "failing there restarts there, with a head start")
	# Voss flies ahead and drops charges: a circle first, then the bang
	var lane := Vector3(-125, -4.9, -70)
	put(lane, 0, 9.0)
	p.velocity = Vector3(0, 0, -9.0)
	m.pieces.flood.place(200.0)
	var tries := 0
	while m.pieces.dam.bombs.is_empty() and tries < 40:
		tries += 1
		m.pieces.flood.place(200.0)
		tick()
	check(m.pieces.dam.bombs.size() == 1, "a charge on its way after %.1f s" % (tries * 0.1))
	var at: Vector3 = m.pieces.dam.bombs[0]["at"]
	check(at.z < lane.z - 8.0 and m.targets().size() > 0 and absf(at.z - m.targets()[0].z) >= 5.9, "it lands ahead of him and never in a gate (%.0f, gate %.0f)" % [at.z, m.targets()[0].z])
	var had: float = G.hp
	put(at, 0, 9.0)
	p.velocity = Vector3(0, 0, -9.0)
	m.pieces.dam._next = 99.0
	for i in 20:
		m.pieces.flood.place(200.0)
		tick()
	check(G.hp < had and G.hp > had - 20.0 and p.velocity.length() < 6.0 and m.active == "m3", "standing in it costs health and speed, not the mission (%.0f hp)" % (had - G.hp))
	G.heal(100.0)
	m.pieces.dam._next = 0.0
	p.velocity = Vector3(0, 0, -9.0)
	tick()
	put(m.pieces.dam.bombs[0]["at"] + Vector3(4.0, 0, 0), 0, 9.0)
	m.pieces.dam._next = 99.0
	for i in 20:
		m.pieces.flood.place(200.0)
		tick()
	check(G.hp == G.max_hp and m.pieces.dam.bombs.is_empty(), "beside it nothing happens to him")
	m.pieces.flood.place(200.0) # the gates he has jumped over lie behind him, in the water
	_gates()
	check(won("m3") and m.pieces.flood == null and m.pieces.dam.leaving(), "12 gates wins, the water is gone and Voss turns away")
	m.start("m9")
	check(not is_instance_valid(m.pieces.dam) or m.pieces.dam.is_queued_for_deletion(), "nothing of it comes along into the next mission")
	m.abort()

func _test_m4() -> void:
	print("m4 Sky Tax")
	m.start("m4")
	G.player_down.emit()
	check(lost("m4"), "fails when dropped")
	m.retry()
	put(Vector3(0, 7.5, 60))
	var bags: PackedVector3Array = m.targets()
	put(bags[4] - Vector3.UP * 0.9, 1)
	tick()
	G.player_down.emit()
	m.retry()
	put(Vector3(0, 7.5, 60))
	check(m.targets().size() == 5 and int(m._goals[0]["have"]) == 1, "retry keeps the bag already taken") # 4 bags and the grind marker
	for i in 4:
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
	check(crowd.actors.size() < 2, "the crew does not arrive in one frame")
	tick(1.0)
	check(crowd.actors.size() == 8 and _crates().size() == 6, "a crew of 8, 6 crates")
	check(crowd.actors.filter(func(a: Node) -> bool: return a.get_meta("kind") == "brute").size() == 1, "one of them is a big one")
	G.player_down.emit()
	check(lost("m5"), "fails when dropped")
	m.retry()
	var first: Node3D = _crates()[0]
	put(first.position + Vector3(1, 0, 0), 0, 9.0)
	tick()
	check(first.hp <= 0.0, "riding through a crate at speed wrecks it")
	for c: Node in _crates():
		c.take_hit(10.0, Vector3.ZERO, "bash")
	tick()
	check(m.active == "m5", "crates alone are not enough")
	for i in 8:
		G.enemy_downed.emit("thug", m.mark("yard"))
	tick()
	check(m.active == "m5" and m.step_index == 1 and m.time_left == 14.0, "6 crates + 8 downed light the fuse")
	tick(14.5, 0.5)
	check(lost("m5"), "staying for the fireworks fails")
	m.retry()
	check(m.step_index == 1 and m.time_left == 14.0, "back at the fuse, not at the crates")
	put(m.targets()[0], 0, 9.0)
	tick()
	check(won("m5"), "out of the Yard before it goes up")
	tick(2.0)
	check(m.pieces._pop.is_empty(), "the last blasts have gone off")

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
	print("m6 Tailgating")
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
	check(m.step_index == 1 and m.time_left == 60.0 and int(G.heat) == 2, "pickup starts the 60 s clock and Nova's interest")
	G.bailed.emit()
	check(absf(m.time_left - 52.0) < 0.01, "bail drops time")
	G.bank(900, "x")
	check(absf(m.time_left - 55.0) < 0.01, "a combo buys some back")
	m.time_left = 52.0
	tick(53.0, 0.5)
	check(lost("m7"), "clock runs out")
	m.retry()
	check(m.step_index == 1 and m.time_left == 60.0, "retry from the delivery step")
	put(m.mark("heights"))
	tick()
	check(m.step_index == 1, "the short way does not count")
	put(m.targets()[0])
	tick(20.0, 0.5)
	put(m.targets()[0])
	tick()
	check(m.step_index == 3 and absf(m.time_left - 40.0) < 2.0, "one clock over the whole run (%.0f)" % m.time_left)
	m.time_left = 5.0
	put(m.mark("heights") + Vector3(0, 0, 60))
	tick(6.0)
	check(lost("m7"), "late on the last leg fails")
	m.retry()
	check(m.step_index == 3 and m.time_left > 35.0, "that leg again, with the time he came in with")
	m.time_left = 1.0
	m._begin_step(3)
	check(m.time_left == 24.0, "never less than it takes")
	var drone := Hunter.new()
	crowd.actors.append(drone)
	crowd.add_child(drone)
	put(m.mark("heights"))
	tick()
	check(m.step_index == 4 and not drone.alive and G.heat == 0.0 and m.pieces.dark_count() > 0, "the package goes off: dark, and Nova drops out of the sky")
	G.add_heat(2.0)
	check(G.heat == 0.0, "and is not coming back for a while")
	tick(4.5)
	check(won("m7") and m.pieces.dark_count() == 0 and not G.heat_locked, "delivered, lights back on")
	drone.free()
	# a finished job pays once
	put(m.mark("yard"))
	var cash: int = G.money
	var def: Dictionary = m._defs.filter(func(d: Dictionary) -> bool: return d["id"] == "m7")[0]
	m.start_def(def, 4)
	m._run_t = 99.0
	tick(4.5)
	check(G.money - cash == 450 and m.list().filter(func(r: Dictionary) -> bool: return r["id"] == "m7")[0]["reward"] == 450, "a replay pays 15 %% (%d)" % (G.money - cash))

class Hunter extends Node3D:
	var kind := "drone"
	var alive := true

	func take_hit(_damage: float, _impulse: Vector3, _source: String) -> void:
		alive = false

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
	check(m.active == "m8", "his fall is seen before the page")
	G.player_down.emit()
	check(m.active == "m8", "and nothing can lose it any more")
	await create_timer(3.2, true, false, true).timeout
	tick()
	check(won("m8") and credit_count == 1, "boss down wins, credits signal")

func _test_map_pages() -> void:
	print("menu pages")
	var shape := ["id", "title", "blurb", "reward", "done", "unlocked", "active"]
	for method: String in ["list_jobs", "legend_lines"]:
		var rows: Array = m.call(method)
		var ok := rows.all(func(r: Dictionary) -> bool: return r.has_all(shape))
		check(ok and rows.size() == (11 if method == "list_jobs" else 18), "%s(): %d rows in the menu shape" % [method, rows.size()])
	G.collectibles["rep"] = 3
	var rep: Dictionary = m.reputation()
	check(rep["level"] == 3 and rep["progress"] > 0.0 and rep["title"] != "", "reputation(): level, title, progress")
	m.set_tint(2)
	var tints: Array = m.list_tints()
	check(tints.size() == 28 and tints[2]["current"] and tints[3]["unlocked"] and not tints[4]["unlocked"], "list_tints()")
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
	tick()
	check(legends.active < 0 and said.is_empty(), "rolling over a Legend Line changes nothing")
	take_line()
	check(legends.active == 0 and said.any(func(x: Variant) -> bool: return x is float), "the button brings its card and clock at once")
	said.clear()
	tick(20.0, 0.5)
	check(legends.active < 0 and not said.any(func(x: Variant) -> bool: return x is String), "passing through the start is no failure")
	put(start + Vector3(0, 0, 9), 0, 6.0)
	tick()
	put(start, 0, 6.0)
	tick()
	ride(2, 12.0)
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
	# a new game goes straight to the first job, and nothing of the old one is said over it
	G.missions_done.clear()
	m.queue_line("voss_turf_1")
	m.leave()
	check(m._queued.is_empty(), "quitting drops the lines still waiting")
	put(Vector3(30, 0.2, 60))
	m.start("m1")
	check(m.active == "m1", "m1 begins at once")
	m.abort()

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
	check(m.step_index == 1 and m.time_left == 45.0, "two skitched and a roof landing start the chase")
	var courier: Node3D = _convoy()[0]
	put(courier.position + Vector3(0, 0, 60), 0, 9.0)
	tick(1.0)
	check(courier.speed < 7.0, "far behind: the courier gets stuck")
	put(courier.position + Vector3(0, 0, 12), 0, 9.0)
	tick(1.0)
	check(courier.speed < 7.0, "and stays stuck until he is on the bumper")
	put(courier.position + Vector3(0, 0, 4), 0, 9.0)
	tick(1.0)
	check(courier.speed > 6.6 and courier.speed < 8.5, "then he has to pull away from a standstill (%.1f m/s)" % courier.speed)
	for i in 4: # near him, but not near enough for it to count
		put(courier.position + Vector3(0, 0, 12), 0, 9.0)
		tick(1.0)
	check(courier.speed == 11.0, "and makes a run for it")
	put(courier.position + Vector3(0, 0, 60), 0, 9.0)
	put(courier.position + Vector3(0, 0, 20), 0, 9.0)
	for i in 13:
		put(courier.position + Vector3(0, 0, 20), 0, 9.0)
		tick(1.0)
	check(courier.speed < 7.0, "twelve seconds behind him without reaching him: he gets stuck as well")
	put(courier.position + Vector3(0, 0, 60), 0, 9.0)
	until_lost(46.0) # no further: a second later he is rolling again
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
		if r == rails[0]:
			G.player_down.emit()
			m.retry()
			tick()
			check(m.active == "m10" and m.step_index == 0 and not m._goals[0]["done"], "one rail dead and a fall: two are still to do")
	check(m.step_index == 1 and not lamp.visible, "grinding all three kills the district lights")
	var way: Vector3 = m._goals[0]["side"]
	var beat: Vector3 = m._goals[0]["drones"][0].position
	put(beat + way * 60.0)
	tick(2.0)
	var moved_to: float = m._goals[0]["drones"][0].get_meta("off")
	check(moved_to > 5.0 and moved_to < 7.0, "the drones search where he is (%.1f m in 2 s)" % moved_to)
	tick(12.0, 0.5)
	check(float(m._goals[0]["drones"][0].get_meta("off")) <= 24.0 and m.active == "m10", "but not all over town")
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
	print("m11 Bad Business")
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
	until_lost(60.0)
	check(lost("m11"), "shutter buckles if the raiders are left alone")
	m.retry()
	check(m._goals[0]["hp"] == 100.0, "fresh shutter")
	m._goals[0]["hp"] = 40.0
	put(m.mark("hq"))
	G.bank(5000, "x")
	check(m._goals[0]["hp"] == 60.0, "a combo at the door patches it")
	tick()
	for a: Node in m._goals[0]["raiders"]:
		a.queue_free()
	tick()
	check(m.active == "m11" and float(m._goals[0]["have"]) >= 1.0, "one wave is held")
	G.player_down.emit()
	check(lost("m11"), "going down in the second wave loses it")
	m.retry()
	tick()
	check(m.active == "m11" and not m._goals[0]["done"], "and coming back is not a win (%s of %s waves)" % [m._goals[0]["have"] if m.active == "m11" else "?", m._goals[0]["need"] if m.active == "m11" else "?"])
	var waves := 1
	for i in 12:
		if m.active != "m11":
			break
		tick()
		if m.active == "m11":
			waves += 1 if not m._goals[0]["raiders"].is_empty() else 0
			for a: Node in m._goals[0]["raiders"]:
				a.queue_free()
	check(won("m11") and waves == 3, "3 waves held, one before the fall and two after (%d)" % waves)

func _test_m12() -> void:
	print("m12 The Long Way Down")
	put(Vector3(0, 0.2, 60))
	m.start("m12")
	put(m.mark("mega_top"))
	tick()
	check(m.step_index == 1, "top of the ramp")
	m.abort()
	m.start("m12")
	put(m.mark("mega_top") + Vector3(0, 0, 4.5)) # the corner of the tower counts as the top too
	tick()
	G.player_down.emit()
	m.retry()
	check(m.step_index == 1 and p.position.distance_to(m.mark("mega_top")) < 0.5 and p.faced.dot(Vector3.LEFT) > 0.99, "a retry stands him at the drop, facing down it")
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
	check(m.active == "m12", "a thin combo does not end it")
	p.tricks.points = 6000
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
	tick(16.0, 0.5)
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
	check(m.time_left == 35.0 and rig.shots > 0, "the mission clock waits")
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
		"score attack golds": 5 * 1700, "fights, crates, combos (estimate)": 16000,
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
	check(cheapest <= rewards[0], "the first mission pays for the first upgrade")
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
	G.bank(70000, "x")
	tick(121.0, 0.5)
	var rec: Dictionary = G.collectibles.get("sa_Diamond Plaza", {})
	check(rec.get("medal", 0) == 2 and m.score_district == "", "score attack: silver at 70,000")
	var logos: PackedVector3Array = m.logo_points()
	check(logos.size() == 30 and logos == m.logo_points() and logos[0].y > 8.0, "30 logos")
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
	check(G.collectibles.has("owned_Razorback Yard") and G.money >= cash, "a full bar makes the district his")
	var shop: Script = m.get_script()
	var items: Array = shop.shop_items()
	G.money = 1000
	check(items.size() == 6 and items[0]["cost"].call(1) == 2000, "shop items with cost(level)")
	check(shop.buy("pop") and G.upgrades["pop"] == 1 and G.money == 0 and not shop.buy("pop"), "buy() spends and refuses when broke")
	m.start("m3")
	m.abort()
	check(m.active == "" and m.time_left < 0.0, "abort()")

func _test_restart() -> void:
	print("automatic restart")
	put(Vector3(0, 0.2, 60))
	m.start("m9")
	menu_calls = 0
	G.money = 1000
	G.damage_player(0.0)
	m.fail("x")
	var waited := 0.0
	while m.active == "" and waited < 5.0:
		tick()
		waited += 0.1
	check(m.active == "m9" and waited < 2.0 and menu_calls == 0, "rolling again after %.1f s, no menu" % waited)
	m.fail("x")
	tick(1.5)
	m.fail("x")
	check(menu_calls == 1 and not m.restarting(), "the third failure in a row offers the way out")
	# lost by being slammed: getting up is "play" for a moment, then the results page opens
	G.set_state("play")
	G.set_state("pause")
	await process_frame
	G.set_state("play")
	m.retry()
	check(m.active == "m9", "which can still retry, also after getting up from a slam")
	for i in 3:
		m.fail("x")
		tick(1.5)
	G.set_state("pause")
	G.set_state("play") # "continue"
	await process_frame
	await process_frame
	m.retry()
	check(m.active == "", "and closing the page lets it go")
	m.abort()

func _test_loops() -> void:
	print("systems feeding each other")
	m.abort()
	put(Vector3(0, 0.2, 60))
	# hot money
	G.hp = 100.0
	G.heat = 0.0
	G.add_heat(2.0)
	var cash: int = G.money
	G.bank(10000, "x")
	check(m.hot.pot == 400 and G.money == cash, "banking with two stars fills the pot")
	G.add_heat(-2.0)
	check(m.hot.pot == 0 and G.money == cash + 400, "getting away pays it")
	G.add_heat(1.0)
	G.bank(10000, "x")
	cash = G.money
	G.hp = 0.0
	G.add_heat(-1.0) # combat clears the heat when he goes down
	G.player_down.emit()
	check(m.hot.pot == 0 and G.money == cash, "going down loses it")
	G.hp = 100.0
	# dailies
	G.missions_done["m1"] = true
	m.dailies.day_number = 10
	var picks: Array = m.dailies.picks()
	check(picks.size() == 3 and picks == m.dailies.picks(), "three challenges, the same all day")
	var seen := {}
	for d in 15:
		m.dailies.day_number = 100 + d
		for c: Dictionary in m.dailies.picks():
			seen[c["id"]] = true
	check(seen.size() == 11, "every challenge comes up within 15 days")
	for d in 3:
		m.dailies.day_number = 200 + d
		for c: Dictionary in m.dailies.picks():
			m.dailies.add(c["kind"], c["need"])
	check(m.dailies.streak() == 3 and G.collectibles["looks"].has("regular"), "three full days make a streak and a look")
	m.dailies.day_number = 205
	check(m.dailies.streak() == 0 and not m.dailies.rows()[0]["done"], "a missed day starts a new streak, nothing else")
	# looks
	var tints: Array = m.list_tints()
	check(tints[23]["unlocked"] and tints[23]["name"] == "The Regular", "earned looks are in the list")
	m.set_tint(23)
	check(m.tint() == 23, "an earned look can be worn")
	G.collectibles["looks"].erase("regular")
	check(m.tint() == 0, "and not without earning it")
	# medals
	G.missions_done["m1"] = true
	G.collectibles["medals"] = {}
	check(m.medals_of("m1") == [true, false, false], "a 1.0 clear counts as one medal")
	m._best_combo = 12000
	m._slammed = false
	m._save_medals("m1")
	check(m.medal_labels("m1")[2] == "4,000 COMBO" and m.medal_labels("m10")[2] == "UNDER 55 SECONDS", "the third medal is the clock where there is no room for a combo")
	G.missions_done["m10"] = true
	m._run_t = 60.0
	m._save_medals("m10")
	var slow: Array = m.medals_of("m10")
	m._run_t = 40.0
	m._save_medals("m10")
	check(not slow[2] and m.medals_of("m10")[2], "and it is won by the clock")
	G.missions_done.erase("m10")
	check(m.medals_of("m1") == [true, true, true] and String(m.list()[0]["blurb"]).contains("Medals 3/3"), "all three medals are kept and shown")
	# jobs pay more on your own turf
	var jobs: GDScript = load("res://story/jobs.gd")
	check(jobs.pay("run", 0, 5) > jobs.pay("run", 0) * 1.1, "districts raise the pay of every job")

func _test_scout() -> void:
	print("found by the scout")
	m.abort()
	put(Vector3(0, 0.2, 60))
	# failing is not a getaway
	m.dailies.day_number = 1 # "Shake off Nova twice" is up
	check(m.dailies.picks()[1]["id"] == "escape_2", "the day for it")
	for i in 2:
		m.start("m9")
		G.hp = 100.0
		G.add_heat(3.0)
		m.fail("x")
	check(m.dailies.rows()[1]["blurb"].begins_with("0 of 2"), "failing with stars does not count as shaking them off")
	m.abort()
	G.add_heat(2.0)
	G.add_heat(-2.0)
	check(m.dailies.rows()[1]["blurb"].begins_with("1 of 2"), "really losing them does")
	# a raid open in the save
	G.turf["Neon Row"] = 1.0
	G.collectibles["owned_Neon Row"] = true
	m.turf.start_raid("Neon Row")
	var text: String = G.save_text()
	check(not G.collectibles.has("owned_Neon Row"), "raided")
	G.reset_progress()
	G.apply_save(text)
	tick()
	check(m.turf.owned("Neon Row") and G.turf["Neon Row"] == 1.0 and m.turf.raid == "" and not G.collectibles.has("raid"), "loading a save made mid-raid gives the district back")
	# logos keep their numbers
	var logos: PackedVector3Array = m.logo_points()
	check(logos.size() == 30 and logos[0].is_equal_approx(Vector3(150.1, 18.3, -80.15)) and logos[29].is_equal_approx(Vector3(-29.03, 4.52, -44.2)), "logo numbers mean the same spots as in 1.0")
	# a done mission does not start under him
	G.missions_done = {"m1": true, "m2": true}
	put(Vector3(0, 0.2, 140))
	tick(0.2)
	put(m.mark("spawn"))
	tick(2.0)
	check(m.active == "", "a finished mission needs the button")
	p.virtual_input = {"interact": 1.0}
	tick(0.6)
	check(m.active == "m1", "and starts with it")
	p.virtual_input = {}
	m.abort()
	# he finishes where the next mission starts: the results page first
	G.missions_done = {}
	for d: Dictionary in m._defs:
		if d["id"] != "m8":
			G.missions_done[d["id"]] = true
	m.start_def(m._defs.filter(func(d: Dictionary) -> bool: return d["id"] == "m7")[0], 4)
	put(m.mark("heights"))
	tick(4.5)
	check(m.active == "", "the delivery ends")
	tick(6.0)
	check(m.active == "", "standing on the next marker starts nothing")
	put(m.mark("heights") + Vector3(12, 0, 0))
	tick(0.3)
	put(m.mark("heights"))
	tick(0.3)
	check(m.active == "m8", "coming back to it does")
	m.abort()
	# a combo that is still running at the finish counts for the medal
	G.collectibles["medals"] = {}
	p.tricks.running = true
	p.tricks.points = 11000
	m.start("m12")
	m._begin_step(4)
	put(m.targets()[0], 3, 8.0)
	tick()
	p.tricks.running = false
	p.tricks.points = 0
	check(m.medals_of("m12")[2], "the long combo of m12 earns its medal without being banked")
	check(m._defs.map(func(d: Dictionary) -> String: return d["id"]) == ["m1", "m2", "m3", "m4", "m9", "m5", "m10", "m6", "m7", "m11", "m12", "m8"], "Tailgating comes after Blackout")
	# retry never hands a painted wall back
	for t: Dictionary in m._tags:
		t["done"] = false
	m.start("m2")
	p.virtual_input = {"interact": 1.0}
	put(m.targets()[0])
	tick(1.0)
	p.virtual_input = {}
	var mine: int = m._tags.filter(func(t: Dictionary) -> bool: return t["done"]).size()
	G.player_down.emit()
	m.retry()
	check(m._tags.filter(func(t: Dictionary) -> bool: return t["done"]).size() == mine and m.targets().size() == 3, "retrying Paint the Town leaves finished walls alone")
	m.abort()
	m.score_attack("Diamond Plaza")
	tick(1.0)
	G.player_down.emit()
	tick()
	check(m.score_district == "", "a slam ends the score attack")
	G.reset_progress()

func _test_onboarding() -> void:
	print("first ten minutes")
	m.abort()
	G.reset_progress()
	var said: Array = []
	var ear := func(t: String, _p: float) -> void: said.append(t)
	G.mission_objective.connect(ear)
	G.missions_done = {"m1": true}
	G.money = 1020
	put(Vector3(30, 0.2, 60))
	tick(0.3)
	check(not m.wants_shop() and m._waypoint == m.mark("north_gate") and String(said.back()).begins_with("Next: Paint the Town"), "after m1 straight on to the walls across the road")
	G.missions_done = {"m1": true, "m2": true}
	tick(0.3)
	check(m.wants_shop() and m._waypoint == m.mark("shop") and String(said.back()).contains("first upgrade"), "after m2 the marker leads to the shop")
	m.get_script().buy("pop")
	tick(0.3)
	check(not m.wants_shop() and m._waypoint == m.mark("cut_south") and String(said.back()).begins_with("Next: Drainage"), "then to the next mission")
	G.mission_objective.disconnect(ear)
	var tips: Array = []
	var sub := func(_s: String, t: String, _d: float) -> void: tips.append(t)
	G.subtitle.connect(sub)
	G.missions_done = {}
	m.start("m1")
	tick(20.0)
	tick(10.0)
	check(tips.any(func(t: String) -> bool: return t.contains("[W]")), "stuck on a step: told what to press")
	G.subtitle.disconnect(sub)
	m.abort()
	var types := {}
	for d: Dictionary in load("res://story/mission_data.gd").missions():
		for s: Dictionary in d["steps"]:
			for g: Dictionary in s["goals"]:
				types[g["type"]] = true
	var hints: Dictionary = load("res://story/mission_data.gd").HINTS
	check(types.keys().all(func(t: String) -> bool: return hints.has(t)), "every kind of campaign goal has a hint")

func _test_first_time() -> void:
	print("what a first-time player ran into")
	G.reset_progress()
	G.missions_done = {"m1": true}
	G.upgrades["pop"] = 1
	put(Vector3(0, 0.2, 60))
	tick()
	# any rival wall counts for m2
	city.tag_spots.append({"pos": Vector3(200, 1.5, 0), "normal": Vector3.BACK, "district": "Razorback Yard"})
	m._tags.append({"pos": Vector3(200, 1.5, 0), "normal": Vector3.BACK, "district": "Razorback Yard", "done": false, "mission": false, "node": null})
	m.start("m2")
	check(m.targets().size() == 4 and not m.targets().has(m._tag_front(m._tags.back())), "four walls are marked")
	p.virtual_input = {"interact": 1.0}
	put(m._tag_front(m._tags.back()))
	tick(1.0)
	p.virtual_input = {}
	G.last_hit_by = "Nova"
	m.fail("x")
	m.retry()
	check(G.last_hit_by == "", "the name of who hit him goes when he is up again")
	check(int(m._goals[0]["have"]) == 1 and m.targets().size() == 3, "an unmarked rival wall counts, and one marked wall is let off")
	m.abort()
	m._tags.pop_back()
	city.tag_spots.pop_back()
	# labels
	put(Vector3(0, 0.2, 60))
	m.start("m4")
	tick(0.2)
	check(m.waypoint_label == "Ramp to The Loop" and m._waypoint.distance_to(m.mark("loop_a")) < 1.0, "Sky Tax points at the way up first")
	put(Vector3(0, 7.5, 60))
	tick(0.2)
	check(m.waypoint_label == "Money bag", "and at the bags once he is up there")
	m.abort()
	var run: Dictionary = {}
	for i in 30:
		run = load("res://story/jobs.gd").make("run", m, m.mark("plaza"))
		if run["steps"].any(func(x: Dictionary) -> bool: return x["goals"][0]["text"].contains("Shoe HQ")):
			break
	check(run["steps"].any(func(x: Dictionary) -> bool: return x["goals"][0]["text"].contains("Shoe HQ")), "deliveries name the place, not the district")
	m.start_def(run)
	tick(0.2)
	check(m.waypoint_label == "Delivery", "a delivery is labelled as one")
	G.bailed.emit()
	G.bailed.emit()
	check(m.active == "job_run" and m._finish_job(run.duplicate(true)) < int(run["reward"]) / 2, "two falls dent the package and the pay")
	G.bailed.emit()
	check(m.active == "" and m.fail_reason == "The package is in pieces." and not run.has("fallen"), "the third breaks it, and the page can say why")
	G.game_state_changed.emit("play")
	await process_frame
	check(m._failed_id == "", "turning the retry down leaves nothing behind")
	# a pin stays until he has been there
	var row: Dictionary = m.list_jobs()[4]
	G.waypoint_changed.emit(true, row["pos"])
	put(row["pos"] + Vector3(3, 0, 0), 0, 6.0)
	tick()
	check(m._waypoint == row["pos"] and m.waypoint_label == row["title"], "a pin does not vanish on the doorstep")
	put(row["pos"], 0, 6.0)
	tick()
	put(row["pos"] + Vector3(18, 0, 0), 0, 6.0)
	tick()
	check(m._waypoint != row["pos"], "it goes once he has been and gone")
	check(m.dailies.rows().all(func(r: Dictionary) -> bool: return not r.has("pos")), "today's goals have no pin")
	m.score_attack("Diamond Plaza")
	check(m._waypoint == Vector3.INF, "a score attack has no marker pulling him away")
	m.abort()
	# Della is never cut off by herself
	G.missions_done = {}
	var heard: Array = []
	var ear := func(_s: String, t: String, d: float) -> void: heard.append([m._clock, t, d])
	G.subtitle.connect(ear)
	m._queued.clear()
	m._voice_until = 0.0
	put(Vector3(0, 0.2, 70))
	m.start("m1")
	put(p.position, 0, 6.0)
	tick(2.2)
	p.ollied.emit(1.0)
	tick(2.2)
	p.ollied.emit(1.0)
	G.trick_landed.emit("Kickflip", 1)
	tick(12.0)
	var clean := true
	for i in range(1, heard.size()):
		clean = clean and heard[i][0] >= heard[i - 1][0] + heard[i - 1][2] - 0.11
	check(m.step_index == 3 and heard.size() >= 2 and clean, "no line starts before the last one has ended (%d lines)" % heard.size())
	check(String(heard.back()[1]).begins_with("Lock onto that long rail"), "and the last one is about what he is doing now")
	G.subtitle.disconnect(ear)
	m.abort()
	# no jeering from an empty street
	for a: Node in crowd.actors:
		a.free()
	crowd.actors.clear()
	check(m._speaker_at("RAZORBACK") == Vector3.INF, "nobody there, nobody jeers")

## Voss's taunt waits until it can be heard, so no subtitle stands there without a voice.
func _test_taunts() -> void:
	print("taunts wait their turn")
	var sfx := root.get_node(^"Sfx")
	var heard: Array = []
	var ear := func(_s: String, t: String, _d: float) -> void: heard.append(t)
	G.subtitle.connect(ear)
	m._voice_until = 0.0
	m._taunt_t = 0.0
	sfx.set("_level", 3)
	sfx.set("_voice_left", 4.0)
	m._tick_boss(0.1)
	check(heard.is_empty(), "no taunt over a story line, and no silent subtitle")
	sfx.set("_voice_left", 0.0)
	sfx.set("_shout_left", 0.0)
	(sfx.get("_lines_waiting") as Array).clear()
	(sfx.get("_said") as Dictionary).erase("taunt_1") # the drain may have had it: the mixer keeps a line back for minutes
	m._taunt_t = 0.0
	m._tick_boss(0.1)
	check(heard.size() == 1 and m._taunt_t > 10.0, "it comes once the air is clear %s" % [heard])
	G.subtitle.disconnect(ear)

## A job phone in the middle of a brawl folds away, offers nothing, and comes back when it is over.
func _test_phone_in_a_fight(at: Vector3) -> void:
	var booth: Node3D = m.phones[0]
	var high := booth.position.y
	var thug := Voss.new() # hostile and after him, as far as the phone can tell
	crowd.add_child(thug)
	crowd.actors.append(thug)
	crowd.add_to_group("crowd") # as the real one is
	# a brawl across the square: the phone stands, but with its lights out
	thug.global_position = at + Vector3(20, 0, 0)
	for n in 30:
		booth.call("step", 1.0 / 60.0)
	check(booth.visible and booth.get("dark") and not booth.get_node("post/lamps").visible and not booth.get_node("light").visible, "a fight 20 m off puts the phone's lights out")
	thug.global_position = at + Vector3(4, 0, 0)
	for i in 30:
		booth.call("step", 1.0 / 60.0)
	check(not booth.visible, "the phone is gone while they are on him")
	put(at)
	p.virtual_input = {"interact": 1.0}
	tick(1.5)
	check(m.active == "" and m._phone_near < 0, "and offers no job (%s, %d)" % [m.active, m._phone_near])
	p.virtual_input = {}
	crowd.actors.erase(thug)
	thug.free()
	for i in 60:
		booth.call("step", 1.0 / 60.0)
	check(not booth.visible, "not yet: somebody may still get up")
	for i in 90:
		booth.call("step", 1.0 / 60.0)
	var post: Node3D = booth.get_node(^"post")
	check(booth.visible and is_equal_approx(booth.position.y, high) and post.scale == Vector3.ONE and post.position.y == 0.0, "after it, it is back where it was")
	crowd.remove_from_group("crowd")

## Nothing on the side begins while there is something in front of him.
func _test_no_side_business() -> void:
	print("no side business in a fight")
	G.reset_progress()
	for i in 12:
		G.missions_done["m%d" % (i + 1)] = true # no story mission waits beside the phone
	m.abort()
	var legends: Node = m.legends
	var start: Vector3 = legends.LINES[5]["start"]
	var pass_by := func() -> void:
		put(start + Vector3(0, 0, 12), 0, 6.0)
		tick()
		put(start, 0, 6.0)
		tick()
	var voss := Voss.new()
	crowd.add_child(voss)
	crowd.actors.append(voss)
	pass_by.call()
	check(m.boss_here() and legends.active < 0, "Fourteen Down does not start while Voss is there")
	crowd.actors.erase(voss)
	voss.free()
	G.add_heat(2.0)
	pass_by.call()
	check(legends.active < 0, "nor in a police chase")
	var phone: Vector3 = m.phone_pos(0)
	put(phone)
	p.virtual_input = {"interact": 1.0}
	tick(1.5)
	check(m.active == "", "nor a street job (%s, heat %.1f)" % [m.active, G.heat])
	put(m.mark("plaza") + Vector3(7, 0, 0))
	m._ring_armed = true
	tick(1.5)
	check(m.score_district == "", "nor a score attack")
	p.virtual_input = {}
	G.add_heat(-5.0)
	tick()
	put(phone)
	p.virtual_input = {"interact": 1.0}
	tick(1.5)
	check(m.active != "" and not m.active.begins_with("m"), "the same phone gives a job once they are gone (%s)" % m.active)
	p.virtual_input = {}
	m.abort()
	_test_phone_in_a_fight(phone)
	m.start("m7")
	pass_by.call()
	check(m.active == "m7" and legends.active < 0, "nor during a mission")
	m.abort()
	pass_by.call()
	take_line()
	check(legends.active == 5, "with nobody around it does")
	legends.stop("")

class Voss extends Node3D:
	var kind := "boss"
	var alive := true

func _test_secrets() -> void:
	print("secrets")
	G.reset_progress()
	G.missions_done = {"m1": true}
	m.abort()
	var all: Array = m.secrets()
	check(all.size() == 16, "16 secrets in the world")
	var line: Dictionary = all.filter(func(e: Dictionary) -> bool: return e["kind"] != "perch")[0]
	p.tricks.running = false
	put(line["pos"], 2, 6.0)
	tick()
	check(not G.collectibles.has("secrets"), "a line does not count without riding it")
	p.tricks.running = true
	var cash: int = G.money
	tick()
	check(G.collectibles["secrets"].has(line["id"]) and G.money >= cash + 250, "in a live combo it does, and pays")
	cash = G.money
	put(Vector3(300, 0, 300), 0, 6.0)
	tick()
	put(line["pos"], 2, 6.0)
	tick()
	check(G.money == cash, "once")
	var rows: Array = m.secret_rows()
	check(rows.size() == 2 and rows[0]["title"] == "Secrets  1 of 16" and rows[1]["pos"] == line["pos"], "counted, and on the map once found")
	for e: Dictionary in all:
		put(e["pos"], 2, 6.0)
		tick()
	check(G.collectibles["secrets"].size() == 16 and G.collectibles["looks"].has("secrets") and m.secret_rows().size() == 16, "all of them: a bonus and a look")
	p.tricks.running = false

## Nothing the player reads looks like a debug print.
func _test_text() -> void:
	print("objective text")
	G.reset_progress()
	G.missions_done = {"m1": true}
	var said: Array = []
	var toasts: Array = []
	var ear := func(t: String, _p: float) -> void: said.append(t)
	var bell := func(t: String, _k: String) -> void: toasts.append(t)
	G.mission_objective.connect(ear)
	G.toast.connect(bell)
	var legends: Node = m.legends
	put(Vector3(0, 0.2, 35), 0, 6.0)
	tick()
	put(legends.LINES[0]["start"], 0, 6.0)
	tick()
	take_line()
	ride(2, 12.0)
	var hud: GDScript = load("res://ui/hud.gd")
	var card := func(t: String) -> Dictionary: return hud.parse_objective("", t)
	var c: Dictionary = card.call(legends.checklist())
	check(c.title == "Spawn Statement" and c.rows.size() == 2 and not c.rows[0].done and not c.rows[1].done, "a titled card with a row per part: %s" % [c])
	check(toasts.all(func(t: String) -> bool: return not t.contains("best 0")) and not legends.checklist().contains("est 0"), "no best score before there is one")
	check(m._waypoint == legends.LINES[0]["via"][0], "the marker shows the next point of the line")
	ride(2, 12.0)
	c = card.call(legends.checklist())
	check(c.rows[0].done and not c.rows[1].done and legends.checklist().contains("grind 20/20 m"), "a finished part is ticked and stops at 20")
	G.collectibles["legend_0"] = 5000
	c = card.call(legends.checklist())
	check(c.rows.size() >= 2 and str(c.note).begins_with("Best 5,000  ·  Gold"), "the best and the next medal stand under the goals as a note: %s" % [c])
	legends.stop("")
	m.start("m4")
	for g: Dictionary in m._goals:
		m.advance(g, 2.0)
	tick()
	c = card.call(said.back())
	check(c.rows.size() == 2 and c.rows[0].text.begins_with("Bags on The Loop") and c.rows[0].count.contains("2") and c.rows[1].text == "Metres of grind", "mission goals read the same way: %s" % [c.rows])
	m.abort()
	m.score_attack("Diamond Plaza")
	tick()
	check(String(said.back()) == "0 points\nBronze at 12,000", "score attack names the next medal: %s" % [said.back()])
	m.abort()
	G.mission_objective.disconnect(ear)
	G.toast.disconnect(bell)

## A file exactly as 1.0 wrote it (JSON floats, no version, no medals, looks or dailies).
const SAVE_1_0 := """{"best_combo":14250,"collectibles":{"gaps":{"Alley Oop":true},"legend_0":5898,"logos":{"0":true,"7":true},"owned_Neon Row":true,"rep":4,"sa_The Cut":{"best":31000,"medal":2},"tags":{"1":true},"tint":3,"turf_pending":{"The Cut":0.13},"voss_turf":1},"missions_done":{"m1":true,"m2":true,"m3":true},"money":2350,"settings":{"camera_distance":1.1,"fullscreen":true,"invert_y":true,"music":0.4,"quality":1,"sensitivity":1.0,"sfx":0.9,"shake":0.5,"subtitles":true,"voice":1.0,"vsync":true},"total_score":88000,"turf":{"Chrome Heights":0,"Diamond Plaza":0.5,"Neon Row":1,"Razorback Yard":0,"The Cut":0.25},"upgrades":{"armor":0,"balance":1,"blaster":0,"overclock":0,"pop":2,"speed":0}}"""

## Real cars, hints that fit, nothing said about a go that is over, the fuse line with the fuse, water that stays put.
func _test_fits_the_moment() -> void:
	print("fits the moment")
	m.abort()
	G.set_state("play")
	var said: Array = []
	var shown: Array = []
	var ear := func(_s: String, t: String, _d: float) -> void: said.append(t)
	var eye := func(t: String, _k: String) -> void: shown.append(t)
	G.subtitle.connect(ear)
	G.toast.connect(eye)
	put(Vector3(0, 0.2, -60))
	m.start("m9")
	var cars := _convoy()
	for car: Node3D in cars:
		var blocks := car.find_children("*", "MeshInstance3D", true, false).filter(func(n: Node) -> bool: return (n as MeshInstance3D).mesh is BoxMesh or (n as MeshInstance3D).mesh is CapsuleMesh)
		var body := car.find_children("Body", "", true, false)
		check(blocks.is_empty() and body.size() == 1 and not body[0].find_children("*", "MeshInstance3D", true, false).is_empty(), "a convoy car has a car's body and no plain blocks (%d)" % blocks.size())
	p.skitch_target = cars[0]
	put(cars[0].position, 5, 9.0)
	said.clear()
	tick(1.2)
	for i in 400:
		tick(0.1)
		put(cars[0].position, 5, 9.0)
	var hint: String = MissionData.HINTS["hop"]
	check(not said.has(hint), "no word about getting on a car while he is on one")
	check(shown.filter(func(t: String) -> bool: return t.contains("already counts")).size() == 1, "and he is told once that this one has counted")
	p.skitch_target = null
	put(Vector3(0, 0.2, -60), 0, 0.0)
	for i in 400:
		tick(0.1)
	check(said.has(hint), "off the cars the hint comes back")
	said.clear()
	m.queue_line("m3_close")
	m.fail("x")
	check(said.has("") and not said.has("It's right behind you! Push!") and m._queued.is_empty(), "failing takes the words of that go off the screen")
	m.abort()

	m.start("m5")
	said.clear()
	m._voice_until = m._clock + 30.0 # somebody is talking
	put(m.mark("yard") + Vector3(-30, 0, 16), 0, 9.0)
	m._begin_step(1)
	check(m._step_line == "" , "the fuse line is not left waiting behind other talk")
	var from: Vector3 = m.mark("yard")
	put(from + Vector3(-49, 0, 16), 0, 9.0)
	tick()
	check(m.active == "m5", "lit near the edge, two steps are not enough")
	put(m.targets()[0], 0, 9.0)
	check(m.targets()[0].distance_to(from + Vector3(-30, 0, 16)) > 8.0, "the marker asks for a run")
	tick()
	check(m.active == "", "and the run gets him out")
	G.subtitle.disconnect(ear)
	G.toast.disconnect(eye)

	m.abort()
	G.subtitle.connect(ear)
	var hints := func() -> int: return said.count(MissionData.HINTS["goto"])
	put(Vector3(0, 0.2, 40))
	m.start("m7")
	m._told.clear()
	said.clear()
	for i in 1000:
		tick(0.1)
		if m.active != "m7":
			break
	check(hints.call() == 2, "the same hint twice in a hundred seconds, not every half minute (%d)" % hints.call())
	m.abort()
	m.start("m11")
	m._told.clear()
	said.clear()
	put(m.mark("yard") + Vector3(-120, 0, 0))
	for i in 400:
		tick(0.1)
	check(not said.has(MissionData.HINTS["takedown"]), "no talk of hitting a man he has not met")
	put(m.targets()[0] + Vector3(8, 0, 0))
	for i in 200:
		tick(0.1)
	check(said.has(MissionData.HINTS["takedown"]), "near him it is said")
	m.abort()
	m.start("m12")
	put(Vector3(120, 0.2, -90))
	check(m.targets()[0].distance_to(m.mark("mega_foot")) < 0.5, "on the ground the marker is at the foot of the ramp")
	put(Vector3(157, 6.0, -115))
	check(m.targets()[0].distance_to(m.mark("mega_top")) < 0.5, "and on the ramp at the top")
	m.abort()
	m.start("m8")
	m._begin_step(1)
	put(m.mark("boss_arena") + Vector3(-60, -6, 0))
	for i in 300:
		tick(0.1)
	check(m.step_index == 1 and m.targets().size() == 1, "the guards are not survived from down the street, and the marker leads back")
	put(m.mark("boss_arena"))
	for i in 220:
		tick(0.1)
	check(m.step_index == 2, "on the terrace they are")
	m.fail("x")
	m.retry()
	check(p.position.distance_to(m.mark("voss_step")) < 1.0, "dying to Voss starts him again on the terrace (%s)" % p.position)
	m.abort()

	G.subtitle.disconnect(ear)
	var flood_: GDScript = load("res://story/flood.gd") # by path: it names autoloads, which a test cannot compile against
	var wave: ArrayMesh = flood_.call("_build")
	var arrays := wave.surface_get_arrays(0)
	var out := 0.0
	var short := 0.0
	var floored := 0
	for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		if v.y > 0.0:
			out = maxf(out, absf(v.x) - float(flood_.call("bank", v.y)))
		elif absf(v.x) > 10.0:
			floored += 1 # a side that goes down to the floor, inside the bank
	for y: float in [0.5, 2.6, 4.0]:
		short = maxf(short, float(flood_.call("bank", y)) - 13.9 - 0.5)
	check(out < 0.3 and short <= 0.0 and floored > 10, "the wave meets the banks and its sides reach the floor (%.2f past, %d)" % [out, floored])

func _test_save() -> void:
	print("saves")
	G.reset_progress()
	check(G.apply_save(SAVE_1_0), "a 1.0 save loads")
	check(G.money == 2350 and G.best_combo == 14250 and G.upgrade("pop") == 2 and G.missions_done.size() == 3 and G.turf["Neon Row"] == 1.0 and G.settings["quality"] == 1, "money, upgrades, missions, turf and settings are there")
	put(Vector3(0, 0.2, 60))
	tick(1.0)
	check(m.turf.owned("Neon Row") and m.tint() == 3 and m.legends.best(0) == 5898, "districts, glow and line scores are there")
	check(m.list()[3]["unlocked"] and not m.list()[4]["unlocked"] and m.medals_of("m2") == [true, false, false], "the campaign goes on where it was")
	check(m.dailies.rows().size() == 3 and not m.legend_lines()[0]["blurb"].is_empty(), "the new parts start empty")
	var again: String = G.save_text()
	G.reset_progress()
	check(G.apply_save(again) and G.money == 2350 and G.collectibles["legend_0"] == 5898, "and it survives being written by this version")
	# the same through the disk, over an older file
	var was: bool = G.save_enabled
	G.save_enabled = true
	G.save_path = "user://test_missions.save"
	G.money = 1
	G.save_game()
	G.apply_save(again)
	G.save_game()
	var on_disk := FileAccess.get_file_as_string(G.save_path)
	check(JSON.parse_string(on_disk) == JSON.parse_string(again) and not FileAccess.file_exists(G.save_path + ".new"), "the save file holds it, and no half-written one is left")
	G.reset_progress()
	G.apply_save(on_disk)
	check(G.money == 2350, "and it reads back")
	DirAccess.remove_absolute(G.save_path)
	G.save_path = G.SAVE_PATH
	G.save_enabled = was
	check(not G.apply_save("half a fi") and not G.apply_save("[]"), "a broken file is refused")
	check(G.apply_save('{"money": null, "collectibles": 3, "turf": []}') and G.money == 0 and G.collectibles.is_empty() and G.turf.size() == 5, "damaged fields fall back to a fresh start")
