extends SceneTree
## Boots main.tscn and completes every mission with the real Skater, Crowd, Traffic, Combat and City:
## teleports and virtual_input for movement, take_hit() for kills.
## godot --headless --path . --script res://tests/test_campaign.gd   (ONLY=m6 to run one part)

const GROUND := 0
const AIR := 1
const GRIND := 2
const BAIL := 6
const SPEED := 4.0

var g: Node
var main: Node
var s: CharacterBody3D
var city: Node3D
var m: Node3D
var crowd: Node3D
var fails := 0
var results: Dictionary = {}
var t := 0.0
var _correct := 0.0

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	# On the wall clock a busy machine gives long frames, and the skater falls behind the mission timers.
	# With a fixed frame time every run is the same, whatever else is going on.
	if not OS.get_cmdline_user_args().has("pinned"):
		var out: Array = []
		var code := OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "120", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/test_campaign.gd", "--", "pinned"], out, true)
		print(out[0] if not out.is_empty() else "")
		quit(code)
		return
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("%s %s  (%.0f s wall)" % ["  ok  " if ok else "  FAIL", what, Time.get_ticks_msec() / 1000.0])
	if not ok and s:
		var goals: Array = m.get("_goals")
		print("      state=%s player=%d %s goals=%s" % [g.get("state"), st(), pos().snappedf(0.1),
			goals.map(func(x: Dictionary) -> String: return "%s %.1f/%.0f" % [x.type, x.have, x.need])])
	if not ok:
		fails += 1

## One physics tick with these inputs.
func step(v: Dictionary = {}) -> void:
	s.set("virtual_input", v)
	g.set("hp", g.get("max_hp")) # this test is about completing objectives, not surviving
	await physics_frame
	t += 1.0 / 120.0

## Drive until done() or `limit` simulated seconds pass.
func play(limit: float, drive: Callable, done: Callable) -> bool:
	var end := t + limit
	while t < end:
		await step(drive.call())
		if done.call():
			return true
	return false

func wait(seconds: float, v: Dictionary = {}) -> void:
	await play(seconds, func() -> Dictionary: return v.duplicate(), func() -> bool: return false)

func st() -> int:
	return s.get("state")

func pos() -> Vector3:
	return s.global_position

func put(at: Vector3, facing: Vector3 = Vector3.FORWARD) -> void:
	s.set("virtual_input", {})
	s.call("teleport", at, facing)
	s.set("_invuln", 1.0)

func balance(v: Dictionary) -> Dictionary:
	if fmod(t, 0.1) < 1.0 / 120.0:
		var b: float = s.get("balance")
		_correct = -signf(b) if absf(b) > 0.18 else 0.0
	if _correct > 0.0:
		v["right"] = 1.0
	elif _correct < 0.0:
		v["left"] = 1.0
	return v

func goal_step() -> int:
	return m.get("step_index")

func is_won(id: String) -> bool:
	return results.get(id, false)

func targets() -> PackedVector3Array:
	return m.call("targets")

func actors(tag: String) -> Array:
	return (crowd.get("actors") as Array).filter(func(a: Node) -> bool: return a.get("tag") == tag and a.get("alive"))

## Start a mission and skip its flyover with the real skip button.
func begin(id: String) -> void:
	m.call("start", id)
	if m.call("intro_running"):
		await wait(0.15)
		await wait(0.15, {"ollie": 1.0})
	await wait(0.6)

## Keep the skater on a car's rear bumper with interact held until done() is true.
func hang_on(car: Node3D, limit: float, done: Callable) -> void:
	await play(limit, func() -> Dictionary:
		if st() != 5 or s.get("skitch_target") != car:
			var fwd: Vector3 = car.get("forward")
			var at: Vector3 = (car.get("bumper") as Node3D).global_position - fwd * 0.9
			put(Vector3(at.x, car.global_position.y + 0.05, at.z), fwd)
		return {"interact": 1.0}, done)

func goals() -> Array:
	return m.get("_goals")

func c_m9() -> void:
	await begin("m9")
	var cars: Array = (m.call("step_nodes") as Array).filter(func(n: Node) -> bool: return n is AnimatableBody3D)
	check(cars.size() == 3, "m9 convoy on the road")
	for car: Node3D in cars:
		var before: float = goals()[0]["have"]
		await hang_on(car, 8.0, func() -> bool: return goal_step() == 1 or float(goals()[0]["have"]) > before)
	check(goal_step() == 1, "m9 skitched three convoy cars")
	var courier: Node3D = goals()[0]["car"]
	await hang_on(courier, 30.0, func() -> bool: return is_won("m9"))
	check(is_won("m9"), "m9 complete: courier run down")

func c_m10() -> void:
	await begin("m10")
	var rails: Array = goals()[0]["rails"]
	check(rails.size() == 3, "m10 three power rails in the real city")
	for i in rails.size():
		var r: Object = rails[i]
		var marker: Node3D = goals()[0]["marks"][i]
		var mid := marker.get_instance_id()
		for attempt in 4:
			if goal_step() == 1 or not marker.visible:
				break
			var length: float = r.get("length")
			var from := 0.5 + attempt * length * 0.2
			var along: Vector3 = r.call("tangent", from)
			put(r.call("sample", from) + Vector3.UP * 0.5, along)
			s.call("launch", along * 9.0)
			await play(3.0, func() -> Dictionary: return balance({"grind": 1.0}), # by id: the marker is freed with its step
				func() -> bool: return goal_step() == 1 or not is_instance_id_valid(mid) or not (instance_from_id(mid) as Node3D).visible)
	check(goal_step() == 1, "m10 power rails ground for real")
	check(int(m.get("pieces").call("dark_count")) > 0, "m10 darkness volume up, %d nodes switched" % m.get("pieces").call("dark_count"))
	var drone: Node3D = goals()[0]["drones"][0]
	await play(6.0, func() -> Dictionary:
		if is_instance_valid(drone):
			put(Vector3(drone.position.x, 0.3, drone.position.z))
		return {}, func() -> bool: return results.get("m10") == false)
	check(results.get("m10") == false and m.get("pieces").call("dark_count") == 0, "m10 drones spot you, lights return")
	m.call("retry")
	await wait(0.3)
	put(city.get("marks")["hq"])
	await wait(0.4)
	check(is_won("m10") and m.get("pieces").call("dark_count") == 0, "m10 complete: reached HQ")

func c_m11() -> void:
	await begin("m11")
	put(city.get("marks")["yard"] + Vector3(0, 0, 3))
	await wait(0.3)
	for i in 20:
		if goal_step() == 1:
			break
		for a: Node in actors("mission"):
			smack(a)
		await wait(0.4)
	check(goal_step() == 1, "m11 lieutenant down")
	put(city.get("marks")["hq"] + Vector3(0, 0, -4))
	for i in 40:
		if is_won("m11"):
			break
		await wait(0.8)
		for a: Node in actors("mission"):
			smack(a)
	check(is_won("m11"), "m11 complete: three waves held")

func c_m12() -> void:
	await begin("m12")
	put(city.get("marks")["mega_top"])
	await wait(0.3)
	check(goal_step() == 1, "m12 top of the Mega Ramp")
	for k in 4:
		var want: Vector3 = goals()[0]["pos"]
		# the last one is inside The Cut: come at it off the rim road
		put(Vector3(-106, 0.3, want.z) if k == 3 else want + Vector3(7, 0.3, 0), Vector3.LEFT)
		s.set("velocity", Vector3(-7, 0, 0))
		var at_step := goal_step()
		await wait(0.05)
		await play(3.0, func() -> Dictionary: return {"manual": 1.0}, func() -> bool: return is_won("m12") or goal_step() > at_step)
	check(is_won("m12"), "m12 complete: four checkpoints in a live combo")

func smack(a: Node, source: String = "bash") -> void:
	a.call("take_hit", 60.0, Vector3(2, 2, 2), source)

## Digital-ish steering toward a point.
func steer(v: Dictionary, at: Vector3) -> void:
	var f := Vector3((s.get("velocity") as Vector3).x, 0, (s.get("velocity") as Vector3).z)
	if f.length() < 0.5:
		f = s.get("heading")
	f.y = 0.0
	var to := at - pos()
	to.y = 0.0
	var a := f.signed_angle_to(to, Vector3.UP)
	if a > 0.04:
		v["left"] = clampf(a * 4.0, 0.35, 1.0)
	elif a < -0.04:
		v["right"] = clampf(-a * 4.0, 0.35, 1.0)

## Spawn kicker onto the plaza's long S rail, holding balance.
func rail_run(until: Callable) -> bool:
	put(Vector3(0, 0.25, 38))
	await wait(0.2, {})
	return await play(14.0, func() -> Dictionary:
		var v := {"fwd": 1.0}
		if st() == GRIND:
			return balance(v)
		if pos().z > 29.0:
			steer(v, Vector3(0, 0, 26))
		if st() == GROUND and pos().z < 33.0 and pos().z > 30.2:
			v["ollie"] = 1.0
		if st() == AIR and pos().z > 0.0:
			v["grind"] = 1.0
		return v, until)

func _run() -> void:
	await process_frame
	seed(2089)
	g = root.get_node("G")
	g.set("save_enabled", false)
	g.call("reset_progress")
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	if not main.has_method("_on_start"):
		print("test_campaign: main.gd did not load (parse error above)")
		quit(1)
		return
	var waited := 0
	while not main.get("ready_to_play"):
		await process_frame
		waited += 1
		if waited > 6000:
			print("test_campaign: the game never finished loading (script error above?)")
			quit(1)
			return
	seed(2089) # loading takes a different number of frames each time
	s = main.get("skater")
	city = main.get("city")
	m = main.get("missions")
	crowd = main.get("crowd")
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second = int(120 * SPEED)
	Engine.max_physics_steps_per_frame = 4 # logic frames must keep up with physics on slow machines
	s.set("use_virtual_input", true)
	# the results screen pauses the game until a button is pressed
	var menus: Object = main.get("menus")
	for c: Dictionary in g.get_signal_connection_list("mission_finished"):
		if (c.callable as Callable).get_object() == menus:
			g.disconnect("mission_finished", c.callable)
	g.connect("mission_finished", func(id: String, _t: String, ok: bool, _r: int) -> void: results[id] = ok)
	m.connect("mission_failed", func(id: String, _t: String) -> void: results[id] = false)
	main.call("_on_start", true)
	await play(3.0, func() -> Dictionary: return {}, func() -> bool: return m.get("active") == "m1")
	var only := OS.get_environment("ONLY")
	for part: Callable in [c_m1, c_m2, c_m3, c_m4, c_m9, c_m5, c_m6, c_m10, c_m7, c_m11, c_m12, c_m8, c_restart, c_push, c_spot, c_shop_door, c_heal, c_flyover, c_leaks, c_legends, c_jobs, c_turf]:
		var name := String(part.get_method()).trim_prefix("c_")
		if only != "" and name != only:
			continue
		var began := t
		await part.call()
		print("    %s: %.0f simulated s" % [name, t - began])
		m.call("abort")
		g.call("add_heat", -5.0)
		crowd.call("clear", "police")
	print("test_campaign: %d failure(s), %.0f s wall" % [fails, Time.get_ticks_msec() / 1000.0])
	main.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)

func c_m1() -> void:
	if m.get("active") != "m1":
		m.call("start", "m1")
	put(Vector3(0, 0.25, 38))
	check(await play(4.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return goal_step() == 1), "m1 push")
	await wait(0.25, {"ollie": 1.0})
	check(await play(2.0, func() -> Dictionary: return {}, func() -> bool: return goal_step() == 2), "m1 ollie")
	await play(3.0, func() -> Dictionary: return {}, func() -> bool: return st() == GROUND)
	await wait(0.25, {"ollie": 1.0, "fwd": 1.0})
	await wait(0.1)
	check(await play(2.0, func() -> Dictionary: return {"flip": 1.0}, func() -> bool: return goal_step() == 3), "m1 flip")
	check(await rail_run(func() -> bool: return goal_step() == 4), "m1 grind the long rail")
	await play(8.0, func() -> Dictionary: return balance({}) if st() == GRIND else {}, func() -> bool: return st() == GROUND)
	put(Vector3(0, 0.25, 38), Vector3.RIGHT)
	s.set("velocity", Vector3(6, 0, 0))
	await wait(0.2, {"fwd": 1.0})
	check(await play(2.0, func() -> Dictionary: return {"manual": 1.0, "fwd": 0.0}, func() -> bool: return goal_step() == 5), "m1 manual")
	await wait(1.5)
	# a long grind plus a flip off the end of the rail, then ride it out so the combo banks
	for attempt in 3:
		if is_won("m1"):
			break
		await rail_run(func() -> bool: return st() == GRIND)
		await play(10.0, func() -> Dictionary: return balance({}) if st() == GRIND else {}, func() -> bool: return st() != GRIND)
		await wait(0.05, {"flip": 1.0})
		await play(6.0, func() -> Dictionary: return {}, func() -> bool: return is_won("m1"))
	check(is_won("m1"), "m1 complete (best combo %d)" % g.get("best_combo"))

func c_m2() -> void:
	await begin("m2")
	for i in 8:
		if goal_step() == 1 or targets().is_empty():
			break
		put(targets()[0] + Vector3.UP * 0.1)
		await wait(1.3, {"interact": 1.0})
	check(goal_step() == 1, "m2 4 walls tagged")
	for attempt in 4:
		if is_won("m2"):
			break
		await rail_run(func() -> bool: return st() == GRIND)
		await play(10.0, func() -> Dictionary: return balance({}) if st() == GRIND else {}, func() -> bool: return st() != GRIND)
		await wait(0.05, {"flip": 1.0})
		await play(6.0, func() -> Dictionary: return {}, func() -> bool: return is_won("m2"))
	check(is_won("m2"), "m2 complete: signed with a real combo")

## Skated for real, start to finish, ahead of the water.
func c_m3() -> void:
	put(city.get("marks")["hq"]) # started from the map, across town
	await begin("m3")
	var fails_seen := [0]
	var count := func(_id: String, _t: String) -> void: fails_seen[0] += 1
	m.connect("mission_failed", count)
	await play(90.0, func() -> Dictionary:
		var v := {"fwd": 1.0}
		if st() == GROUND and not targets().is_empty():
			steer(v, targets()[0])
		if OS.has_environment("TRACE") and fmod(t, 0.5) < 1.0 / 120.0:
			print("    %.1f %s v %.1f st %d target %s flood %s" % [t, pos().snappedf(0.1), (s.get("velocity") as Vector3).length(), st(), targets()[0].snappedf(0.1) if not targets().is_empty() else Vector3.INF, m.get("pieces").get("_flood_gap")])
		return v, func() -> bool: return is_won("m3"))
	m.disconnect("mission_failed", count)
	check(is_won("m3"), "m3 complete: 12 gates outrun the flood (%d restarts)" % fails_seen[0])

func c_m4() -> void:
	await begin("m4")
	put(Vector3(0, 7.8, 60))
	for i in 7:
		s.set("global_position", Vector3(0, 7.8, 60)) # from up there the targets are the bags themselves
		var bags := targets()
		if bags.is_empty() or bags[0].y < 6.0:
			break
		put(bags[0] - Vector3.UP * 0.7)
		await wait(0.1)
	var fwd := Basis(Vector3.UP, -deg_to_rad(20.0)) * Vector3(0, 0, -1)
	put(city.get("marks")["loop_b"] - fwd * 2.0, fwd)
	await play(45.0, func() -> Dictionary:
		var v := {"fwd": 1.0}
		return balance(v) if st() == GRIND else v, func() -> bool: return is_won("m4"))
	check(is_won("m4"), "m4 complete: bags and 150 m of grind")

func c_m5() -> void:
	await begin("m5")
	put(city.get("marks")["yard"])
	await wait(0.3)
	for c: Node in m.get_children():
		if c.has_signal("smashed"):
			smack(c)
	for i in 30:
		if is_won("m5"):
			break
		for a: Node in actors("mission") + actors("ambient"):
			smack(a)
		await wait(0.6)
	check(is_won("m5"), "m5 complete: crates and gang down")

func c_m6() -> void:
	await begin("m6")
	await wait(0.3)
	var limo: Node3D
	for v: Node in get_nodes_in_group("vehicles"):
		if v.get_parent() == m:
			limo = v
	check(limo != null, "m6 limo exists")
	await play(60.0, func() -> Dictionary:
		if st() != 5:
			var fwd: Vector3 = limo.get("forward")
			var at: Vector3 = (limo.get("bumper") as Node3D).global_position - fwd * 0.9
			put(Vector3(at.x, limo.global_position.y + 0.05, at.z), fwd)
		return {"interact": 1.0}, func() -> bool: return goal_step() == 1)
	check(goal_step() == 1, "m6 skitched the limo 150 m")
	await _lose_heat(func() -> bool: return is_won("m6"))
	check(is_won("m6"), "m6 complete: heat lost")

## Keep jumping to the far side of the map until Nova gives up.
func _lose_heat(done: Callable) -> void:
	var spots: Array[Vector3] = [Vector3(-150, 0.3, 150), Vector3(150, 0.3, 40), Vector3(-150, 0.3, -150), Vector3(30, 0.3, 150)]
	var next := [0.0, 0]
	await play(80.0, func() -> Dictionary:
		if t > next[0]:
			next[0] = t + 4.0
			next[1] += 1
			put(spots[next[1] % spots.size()])
		return {}, done)

func c_m7() -> void:
	await begin("m7")
	put(city.get("marks")["yard"])
	await wait(0.3)
	check(goal_step() == 1, "m7 picked up at the Yard")
	put(city.get("marks")["heights"])
	await wait(0.3)
	check(is_won("m7"), "m7 complete: delivered")

func c_m8() -> void:
	await begin("m8")
	var arena: Vector3 = city.get("marks")["boss_arena"]
	put(arena + Vector3(0, 0.2, 8))
	await wait(0.5)
	check(goal_step() == 1, "m8 reached the arena")
	await play(30.0, func() -> Dictionary: return {}, func() -> bool: return goal_step() == 2)
	check(goal_step() == 2, "m8 survived the bodyguards")
	var boss: Array = actors("mission").filter(func(a: Node) -> bool: return a.get("kind") == "boss")
	check(boss.size() == 1, "m8 the real boss is there")
	for i in 200:
		if is_won("m8") or boss.is_empty() or not is_instance_valid(boss[0]):
			break
		smack(boss[0], "coin")
		await wait(0.15)
	check(is_won("m8"), "m8 complete: Voss down")

func c_legends() -> void:
	m.call("abort")
	for row: Dictionary in m.call("list"):
		g.get("missions_done")[row["id"]] = true # story markers stand on some of these spots
	var legends: Node = m.get("legends")
	var bad: Array = []
	for line: Dictionary in legends.get_script().get("LINES"):
		var at: Vector3 = line["start"]
		put(at + Vector3.UP * 0.3)
		await wait(0.5)
		if absf(pos().y - at.y) > 1.0 or st() == BAIL:
			bad.append("%s %s" % [line["name"], pos()])
	check(bad.is_empty(), "12 Legend Line starts stand on solid ground %s" % [bad])
	var rails: Array = m.get("pieces").call("power_rails", "Diamond Plaza", 3)
	check(rails.size() == 3 and rails.all(func(r: Object) -> bool:
		var mid: Vector3 = r.call("sample", float(r.get("length")) * 0.5)
		return absf(mid.x) < 50.0 and absf(mid.z) < 50.0), "power rails in the plaza: %s" % [rails.map(func(r: Object) -> String: return "%s %.0f m" % [(r.call("sample", float(r.get("length")) * 0.5) as Vector3).snappedf(1.0), r.get("length")])])
	var logos: PackedVector3Array = m.call("logo_points")
	var where: Dictionary = {}
	for at in logos:
		var d: String = city.call("district_at", at)
		where[d] = int(where.get(d, 0)) + 1
	var stray: Array = []
	for i in logos.size():
		var gap := INF
		for r: Object in city.get("rails"):
			if r.get("kind") != "curb":
				gap = minf(gap, r.call("closest", logos[i] + Vector3.DOWN * 1.4)["gap"])
		if gap > 1.0:
			stray.append("%d %s is %.1f m off" % [i, logos[i], gap])
	check(logos.size() == 30 and where.size() >= 4, "30 logo coins over the districts: %s" % where)
	check(stray.is_empty(), "every logo floats over a rail or ledge: %s" % [stray])
	for gap: Array in [["Mega Gap", "mega"], ["Through the Halo", "none"], ["Mirror Pool", "pool"]]:
		if gap[1] == "mega":
			put(city.get("marks")["mega_top"], Vector3.LEFT)
		elif gap[1] == "pool":
			put(Vector3(134, 0.5, -112), Vector3.RIGHT)
			await wait(0.3)
			s.call("launch", Vector3(19, 9, 0))
		await play(8.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return g.get("collectibles").get("gaps", {}).has(gap[0]))
		check(g.get("collectibles").get("gaps", {}).has(gap[0]), "gap '%s' jumped for real" % gap[0])
	await rail_run(func() -> bool: return g.get("collectibles").has("legend_0"))
	await play(6.0, func() -> Dictionary: return balance({"fwd": 1.0}) if st() == GRIND else {"fwd": 1.0},
		func() -> bool: return g.get("collectibles").has("legend_0"))
	check(g.get("collectibles").has("legend_0"), "Legend Line 'Spawn Statement' skated for real: %s" % g.get("collectibles").get("legend_0", 0))

## m5 opens with eight thugs around him while the camera shows the Yard.
func c_flyover() -> void:
	put(city.get("marks")["yard"])
	m.call("start", "m5")
	g.set("hp", 100.0)
	var low := 100.0
	var fell := false
	check(m.call("intro_running"), "the Yard flyover runs")
	while m.call("intro_running"):
		await physics_frame
		low = minf(low, g.get("hp"))
		fell = fell or st() == BAIL
	check(low == 100.0 and not fell, "nobody hits him while the flyover holds his controls")
	m.call("abort")

## One scuff per foot plant, however long he rolls about.
func c_push() -> void:
	m.call("abort")
	put(city.get("marks")["plaza"])
	var before: int = main.get("pushes")
	var visual: Node = main.get("visual")
	var plants := [0, false]
	await play(25.0, func() -> Dictionary:
		var down: bool = visual.call("is_push_planted")
		plants[0] += 1 if down and not plants[1] else 0
		plants[1] = down
		# laps of the square with a brake check every four seconds; in between he hovers at cruising speed
		var brake := fmod(t, 4.0) > 3.3
		return {"fwd": 0.0 if brake else 1.0, "back": 1.0 if brake else 0.0, "left": 0.35}, func() -> bool: return false)
	var heard: int = int(main.get("pushes")) - before
	check(heard >= 5 and heard <= 25.0 / 0.45 and heard <= plants[0], "%d push sounds for %d foot plants in 25 s" % [heard, plants[0]])

## "Restart from last spot" is the last spot; a score attack starts over at its ring.
func c_spot() -> void:
	m.call("abort")
	g.get("missions_done")["m1"] = true
	put(Vector3(-66, 0.3, 20))
	await wait(1.0, {"fwd": 1.0})
	var here := pos()
	main.call("_respawn")
	await wait(0.2)
	check(pos().distance_to(here) < 6.0, "restart: %.1f m from where he was" % pos().distance_to(here))
	m.call("score_attack", "Diamond Plaza")
	await wait(2.0, {"fwd": 1.0})
	main.call("_respawn")
	await wait(0.1)
	check(m.get("score_district") == "Diamond Plaza" and float(m.get("time_left")) > 118.0 and city.call("district_at", pos()) == "Diamond Plaza", "a score attack restarts at its ring with a full clock")
	m.call("abort")

## Recovery starts four seconds after the last hit, and never in front of Voss.
func c_heal() -> void:
	m.call("abort")
	put(Vector3(20, 0.3, 60))
	g.call("add_heat", -5.0)
	g.set("hp", 60.0)
	g.emit_signal("hp_changed", 60.0, 100.0)
	for i in int(3.0 * 120):
		await physics_frame
	check(g.get("hp") == 60.0, "no healing three seconds after a hit")
	for i in int(3.0 * 120):
		await physics_frame
	check(g.get("hp") > 65.0, "it starts after four")
	var voss: Node = crowd.call("spawn", "boss", city.get("marks")["boss_arena"], {"tag": "bot"})
	await physics_frame
	var before: float = g.get("hp")
	for i in 240:
		await physics_frame
	check(g.get("hp") <= before, "none while Voss is there")
	crowd.call("clear", "bot")
	g.set("hp", 100.0)

## The shop's button is the shop's: no story mission may take it, or start under him on the way in.
func c_shop_door() -> void:
	m.call("abort")
	var marks: Dictionary = city.get("marks")
	var shop: Vector3 = marks["shop"]
	print("    shop to HQ ring %.1f m" % shop.distance_to(marks["hq"]))
	for next in ["m2", "m6"]:
		var done := {}
		for i in int(String(next).substr(1)) - 1:
			done["m%d" % (i + 1)] = true
		g.set("missions_done", done)
		g.set("upgrades", {})
		g.set("money", 1000)
		for from: Vector3 in [shop, marks["hq"]]:
			put(Vector3(30, 0.3, 50)) # rings arm once he is outside them
			for i in 20:
				await physics_frame
			put(from)
			for i in 120:
				await physics_frame
			check(m.get("active") == "", "%s waits while he has a first upgrade to buy" % next)
			m.call("abort")
	g.set("upgrades", {"pop": 1})
	put(Vector3(30, 0.3, 50))
	for i in 20:
		await physics_frame
	put(shop)
	for i in 120:
		await physics_frame
	check(m.get("active") == "", "m6 does not start on the shop's doorstep")
	m.call("abort")
	g.set("money", 0)

func _count(tag: String) -> int:
	return actors(tag).size()

## Quit, start over, get slammed: nothing leaks from one into the next.
func c_leaks() -> void:
	var boss: GDScript = load("res://ai/boss.gd")
	boss.set("checkpoint", 3)
	m.call("start", "m8")
	check(boss.get("checkpoint") == 1, "a fresh start of the finale meets all of Voss")
	m.call("abort")
	# quitting mid-chase
	put(Vector3(20, 0.3, 60))
	g.call("add_heat", 4.0)
	await wait(6.0)
	m.get("hot").set("pot", 1234)
	var cash: int = g.get("money")
	main.call("_to_title")
	check(g.get("heat") == 0.0 and _count("police") == 0 and m.get("hot").get("pot") == 0 and g.get("money") == cash, "quitting ends the chase without paying the pot")
	for i in 600:
		await physics_frame
	check(_count("police") == 0 and g.get("heat") == 0.0, "nobody comes for him on the title screen")
	# a new game in the same session
	g.set("money", 4321)
	g.call("add_heat", 3.0)
	m.get("hot").set("pot", 99)
	g.emit_signal("waypoint_changed", true, Vector3(9, 0, 9))
	var shown := {}
	var on_money := func(n: int, _d: int) -> void: shown["money"] = n
	var on_heat := func(n: int) -> void: shown["heat"] = n
	var on_pin := func(on: bool, _at: Vector3) -> void: shown["pin"] = on
	g.connect("money_changed", on_money)
	g.connect("heat_changed", on_heat)
	g.connect("waypoint_changed", on_pin)
	main.call("_on_start", true)
	check(shown == {"money": 0, "heat": 0, "pin": false} and m.get("hot").get("pot") == 0, "New Game shows a clean slate: %s" % shown)
	g.disconnect("money_changed", on_money)
	g.disconnect("heat_changed", on_heat)
	g.disconnect("waypoint_changed", on_pin)
	await wait(1.5)
	# the tutorial cannot be failed, so it cannot cost anything either
	check(m.get("active") == "m1", "the tutorial is running")
	g.set("money", 1000)
	g.set("hp", 1.0)
	s.set("virtual_input", {})
	g.call("damage_player", 50.0, pos() + Vector3.RIGHT)
	for i in 600:
		await physics_frame
	check(g.get("money") == 1000 and g.get("state") == "play" and main.get("menus").get("page") != "down", "0 HP in the tutorial: up again, no bill, no page")
	m.call("abort")
	g.set("missions_done", {"m1": true, "m2": true})
	# slammed during a raid
	var turf: Node = m.get("turf")
	turf.call("add", "Neon Row", 1.0)
	put(Vector3(-20, 0.3, 60))
	await wait(0.2)
	turf.call("start_raid", "Neon Row")
	g.set("money", 0)
	main.call("_respawn")
	await wait(0.5)
	check(turf.get("raid") == "Neon Row" and _count("raid") == 4 and g.get("money") < 400, "a slam does not win the raid")
	# he stands on a marker now
	await wait(3.0)
	check(m.get("active") == "", "and standing up on a marker starts nothing")
	crowd.call("clear", "raid")

## Dropped in the middle of a mission: how long until he is rolling again?
func c_restart() -> void:
	await begin("m9")
	var from := pos()
	s.set("_invuln", 0.0)
	g.set("hp", 1.0)
	var began := t
	s.set("virtual_input", {})
	g.call("damage_player", 50.0, pos() + Vector3.RIGHT)
	while m.get("active") == "" and t < began + 10.0:
		await physics_frame
		t += 1.0 / 120.0
	# the wait is 0.7 s of real time in main.gd; the test clock runs SPEED times as fast
	check(m.get("active") == "m9" and (t - began) / SPEED < 2.0 and pos().distance_to(from) < 3.0, "dropped: back at the checkpoint in %.1f s" % ((t - began) / SPEED))
	check(float(g.get("hp")) == float(g.get("max_hp")) and g.get("state") == "play", "on full health, no menu")

func c_jobs() -> void:
	var rep: int = g.get("collectibles").get("rep", 0)
	for type: String in ["collect", "run", "rush", "hit", "heat", "bet"]:
		results.erase("job_" + type)
		put(city.get("marks")["hq"])
		await wait(0.2)
		m.call("start_job", type)
		var id := "job_" + type
		for i in 60:
			if results.has(id):
				break
			match type:
				"collect", "hit":
					for a: Node in actors("mission"):
						smack(a)
					await wait(0.3)
				"run", "rush":
					if not targets().is_empty():
						put(targets()[0] + Vector3.UP * 0.3)
					await wait(0.25)
				"heat":
					if goal_step() == 0:
						for a: Node in actors("mission"):
							a.call("take_hit", 5.0, Vector3.ZERO, "bash")
						await wait(0.5)
					else:
						await _lose_heat(func() -> bool: return results.has(id))
				"bet":
					var want: Dictionary = (m.get("_goals") as Array)[0]
					put(want["pos"])
					g.emit_signal("trick_landed", want["trick"], 100)
					await wait(0.3)
		check(results.get(id, false), "street job '%s' completes" % type)
		m.call("abort")
		g.call("add_heat", -5.0)
		crowd.call("clear", "police")
	check(int(g.get("collectibles").get("rep", 0)) == rep + 6, "six jobs, six reputation levels")

func c_turf() -> void:
	var turf: Node = m.get("turf")
	turf.call("add", "The Cut", 1.0)
	check(turf.call("owned", "The Cut"), "The Cut owned")
	turf.call("start_raid", "The Cut")
	await wait(0.3)
	check(turf.get("raid") == "The Cut" and actors("raid").size() == 4, "Razorbacks counter-attack")
	for i in 20:
		for a: Node in actors("raid"):
			smack(a)
		await wait(0.3)
		if turf.get("raid") == "":
			break
	check(turf.get("raid") == "" and turf.call("owned", "The Cut"), "raid beaten off, district back")
