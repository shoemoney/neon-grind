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

## Grind each rail of a "power" goal until its marker is gone.
func _grind_loose(rails: Array) -> void:
	var first := goal_step()
	for i in rails.size():
		if goal_step() != first or goals().is_empty():
			return
		var r: Object = rails[i]
		var marker: Node3D = goals()[0]["marks"][i]
		var mid := marker.get_instance_id() # by id: the marker is freed with its step
		var gone := func() -> bool: return goal_step() != first or not is_instance_id_valid(mid) or not (instance_from_id(mid) as Node3D).visible
		for attempt in 4:
			if gone.call():
				break
			var length: float = r.get("length")
			var from := 0.5 + attempt * length * 0.2
			var along: Vector3 = r.call("tangent", from)
			put(r.call("sample", from) + Vector3.UP * 0.5, along)
			s.call("launch", along * 9.0)
			await play(3.0, func() -> Dictionary: return balance({"grind": 1.0}), gone)

func c_m10() -> void:
	await begin("m10")
	var rails: Array = goals()[0]["rails"]
	check(rails.size() == 3, "m10 three power rails in the real city")
	await _grind_loose(rails)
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
		if k == 3:
			s.get("tricks").call("add", "Test", 6000)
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
	for part: Callable in [c_m1, c_m2, c_m3, c_m4, c_m9, c_m5, c_m6, c_m10, c_m7, c_m11, c_m12, c_m8, c_restart, c_push, c_spot, c_shop_door, c_heal, c_flyover, c_boss_checkpoint, c_phones, c_leaks, c_quit_down, c_one_page, c_fuse_quit, c_side_markers, c_paused_start, c_abort_crew, c_secret, c_ending, c_legends, c_jobs, c_turf, c_ring, c_second_wall, c_drain, c_lent, c_clock, c_steer, c_first_wall, c_quiet, c_voss_again]:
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
	await play(3.0, func() -> Dictionary: return {}, func() -> bool: return st() == GROUND)
	await wait(0.1)
	var rail: Object = m.call("_long_rail")
	var ends: Array[Vector3] = [rail.call("sample", 0.0), rail.call("sample", rail.get("length"))]
	ends.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(pos()) < b.distance_to(pos()))
	var ahead := ends[0] - pos()
	var gap := ahead.length()
	check((s.get("heading") as Vector3).dot((ahead * Vector3(1, 0, 1)).normalized()) > 0.95 and gap > 5.0 and gap < 15.0, "the rail lies in front of him when it is asked for (%.0f m)" % gap)
	# holding forward and grind is all it takes from there
	check(await play(9.0, func() -> Dictionary: return balance({"fwd": 1.0, "grind": 1.0}) if st() != GROUND or gap < 0.0 else {"fwd": 1.0, "grind": 1.0, "ollie": 1.0 if fmod(t, 0.8) < 0.3 else 0.0}, func() -> bool: return goal_step() == 4), "straight ahead with hops and the grind button does it")
	check(goal_step() == 4 or await rail_run(func() -> bool: return goal_step() == 4), "m1 grind the long rail")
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
	# he has not touched the two who came for him: they give up once the walls are done
	await play(14.0, func() -> Dictionary: return {}, func() -> bool: return goal_step() == 1)
	check(goal_step() == 1, "m2 4 walls tagged, and nobody has to fight")
	await wait(3.0)
	var lit: Array = (m.get("_step_nodes") as Array).filter(func(n: Variant) -> bool: return is_instance_valid(n) and (n as Node).has_meta("lit_rail") and not (n as Node).is_queued_for_deletion())
	check(lit.size() == 1 and (lit[0] as Node).get_meta("lit_rail") == m.call("_long_rail") and pos().distance_to(m.call("_rail_end")) < 25.0, "m2 he stands in front of one gold rail, the one that is meant")
	for attempt in 4:
		if is_won("m2"):
			break
		await rail_run(func() -> bool: return st() == GRIND)
		await play(10.0, func() -> Dictionary: return balance({}) if st() == GRIND else {}, func() -> bool: return st() != GRIND)
		await wait(0.05, {"flip": 1.0})
		await play(6.0, func() -> Dictionary: return {}, func() -> bool: return is_won("m2"))
	check(is_won("m2"), "m2 complete: signed with a real combo")
	var trail_: Node3D = (load("res://story/coin_trail.gd") as GDScript).new(m, "m3")
	put(Vector3(14, 0.3, 14))
	m.add_child(trail_)
	var lead: Array = trail_.get("extra")
	check(lead.size() >= 3 and pos().distance_to((lead[0] as Node3D).position) < 14.0, "coins lead from where he stands to the ride's first one (%d)" % lead.size())
	trail_.free()

## Skated for real, start to finish, ahead of the water.
func c_m3() -> void:
	# it opens on the sluice going up behind him: he rolls on by himself, and one tap of the ollie ends it
	put(city.get("marks")["hq"])
	m.set("flyovers", true)
	m.call("start", "m3")
	await wait(0.3)
	var from := pos()
	var pieces: Object = m.get("pieces")
	check(pieces.call("rolling_in") and s.get("input_enabled") != true, "m3 opens with him rolling in front of the blast")
	await play(0.6, func() -> Dictionary: return {"fwd": 1.0, "left": 1.0}, func() -> bool: return false)
	check(pos().z < from.z - 0.5 and absf(pos().x - from.x) < 1.0 and is_equal_approx(m.get("time_left"), 35.0), "whatever he presses he rolls straight on, and the clock waits")
	await wait(0.1)
	s.set("virtual_input", {"ollie": 1.0})
	await wait(0.4)
	check(not pieces.call("rolling_in") and m.get("active") == "m3", "the ollie button ends it")
	m.call("abort")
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
		if goal_step() == 1:
			break
	check(goal_step() == 1, "m5 crates and gang down, the fuse is lit")
	put(targets()[0] + Vector3.UP * 0.3)
	await wait(0.4)
	check(is_won("m5"), "m5 complete: out before it blows")

## The hexagons of the score attacks: only in free play, and never in his chest.
func c_side_markers() -> void:
	m.call("abort")
	g.call("set_state", "play")
	var ring: Node3D = (m.get("_rings") as Dictionary)["sa:Diamond Plaza"]
	put(ring.position + Vector3(9, 0.3, 0))
	# a sign shows only where the picture has room for it: look past him at the ring
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(ring.position + Vector3(9, 2.4, 9), ring.position + Vector3.UP * 2.0)
	cam.make_current()
	var had: Variant = g.get("camera")
	g.set("camera", cam)
	await play(20.0, func() -> Dictionary: return {}, func() -> bool: return main.get("hud").get("calm") == 1.0) # once the last fight is over and he only rolls
	crowd.call("clear", "") # a sign never lies over people
	await wait(0.3)
	check(ring.visible and (ring.get_node("logo") as Node3D).visible, "a side marker shows in play")
	put(ring.position + Vector3(1, 0.3, 0))
	await wait(0.2)
	check(ring.visible and not (ring.get_node("logo") as Node3D).visible, "its token steps aside when he is there")
	g.set("camera", had)
	cam.queue_free()
	for state: String in ["title", "pause", "results", "photo"]:
		g.call("set_state", state)
		await process_frame
		await process_frame
		check(not ring.visible, "none on the page '%s'" % state)
	g.call("set_state", "play")
	crowd.call("spawn", "boss", city.get("marks")["boss_arena"], {"tag": "bot"})
	await wait(0.2)
	check(not ring.visible, "none while Voss is there")
	crowd.call("clear", "bot")
	await wait(0.2)
	check(ring.visible, "and back afterwards")

## Quit in the 14 seconds before the Yard goes up, and once more while it does: the next game stays quiet.
func c_fuse_quit() -> void:
	for late: bool in [false, true]:
		await begin("m5")
		m.call("_begin_step", 1)
		await wait(1.5)
		if late:
			put(targets()[0] + Vector3.UP * 0.3)
			for i in 20:
				await process_frame
			check(is_won("m5"), "m5 won, the Yard is going up")
		main.call("_to_title")
		main.get("menus").call("_start", true)
		VFX.clear()
		var heard := 0
		for i in 1200:
			await physics_frame
			for n: Node in get_nodes_in_group("look_fx"):
				heard += 1 if String(n.name).begins_with("FxYard") or String(n.name).begins_with("Fx_explosion") else 0
		check(heard == 0 and (m.get("pieces").get("_pop") as Array).is_empty() and main.get("hud").visible and root.get_node("Juice").get("_slow_target") == 1.0,
			"quit %s, new game: nothing explodes" % ("while it goes up" if late else "before the Yard goes up"))
	m.call("abort")
	g.set("missions_done", {"m1": true, "m2": true})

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
	for i in 3:
		var ground := targets()[0]
		check(absf(ground.y - float(city.call("ground_height", ground.x, ground.z))) < 1.0, "m7 stop %d stands on the ground" % i)
		put(ground + Vector3.UP * 0.2)
		await wait(0.3)
	check(goal_step() == 4 and g.get("heat") == 0.0 and _count("police") == 0, "m7 the package goes off, Nova is gone")
	await wait(4.5)
	check(is_won("m7") and not g.get("heat_locked") and main.get("combat").get("police_enabled"), "m7 complete: delivered, Nova back in business")

func c_m8() -> void:
	await begin("m8")
	var arena: Vector3 = city.get("marks")["boss_arena"]
	put(arena + Vector3(0, 0.2, 8))
	await wait(0.5)
	check(goal_step() == 1, "m8 reached the arena")
	await play(30.0, func() -> Dictionary: return {}, func() -> bool: return goal_step() == 2)
	check(goal_step() == 2, "m8 survived the bodyguards")
	g.call("add_heat", 3.0)
	check(g.get("heat") == 0.0 and _count("police") == 0, "m8 Nova stays out of the duel")
	var boss: Array = actors("mission").filter(func(a: Node) -> bool: return a.get("kind") == "boss")
	check(boss.size() == 1, "m8 the real boss is there")
	for i in 200:
		if is_won("m8") or boss.is_empty() or not is_instance_valid(boss[0]):
			break
		smack(boss[0], "coin")
		await wait(0.15)
	check(not is_won("m8"), "m8 his fall is seen before the page comes")
	g.emit_signal("player_down")
	check(m.get("active") == "m8", "m8 going down after him does not lose it")
	for i in 40:
		if is_won("m8"):
			break
		await create_timer(0.1, true, false, true).timeout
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
	# the red flash follows the size of the hit
	var look: Node = main.get("look")
	var reds: Array[float] = []
	for hurt: float in [8.0, 30.0]:
		look.set("_damage", 0.0)
		g.set("hp", 100.0)
		g.emit_signal("hp_changed", 100.0, 100.0)
		g.set("hp", 100.0 - hurt)
		g.emit_signal("hp_changed", 100.0 - hurt, 100.0)
		reds.append(look.get("_damage"))
	check(reds[0] > 0.0 and reds[0] < 0.65 and reds[1] > reds[0], "a scratch flashes less than a beating %s" % [reds])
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

func _voss() -> Node:
	var found: Array = actors("mission").filter(func(a: Node) -> bool: return a.get("kind") == "boss")
	return found[0] if found.size() == 1 else null

## Dying in the fight keeps the phase he had reached; a new game and a fresh start of the mission do not.
func c_boss_checkpoint() -> void:
	var boss: GDScript = load("res://ai/boss.gd")
	await begin("m8")
	put((city.get("marks")["boss_arena"] as Vector3) + Vector3(0, 0.2, 9))
	m.call("_begin_step", 2)
	await wait(0.5)
	var voss := _voss()
	check(voss != null and voss.get("phase") == 1, "the fight opens on the throne")
	voss.call("_apply", 9999.0)
	await wait(0.5)
	check(voss.get("phase") == 2, "throne down")
	s.set("_invuln", 0.0)
	g.set("hp", 1.0)
	g.call("damage_player", 50.0, pos() + Vector3.RIGHT)
	for i in 1200:
		await physics_frame
		if m.get("active") == "m8" and _voss() != null and _voss() != voss:
			break
	voss = _voss()
	check(boss.get("checkpoint") == 2 and voss != null and voss.get("phase") == 2, "died in the duel: the restart keeps the checkpoint")
	m.call("fail", "test")
	m.call("retry")
	await wait(0.3)
	voss = _voss()
	check(boss.get("checkpoint") == 2 and voss != null and voss.get("phase") == 2, "RETRY keeps it too")
	m.call("start", "m8")
	m.call("_begin_step", 2)
	await wait(0.3)
	voss = _voss()
	check(boss.get("checkpoint") == 1 and voss != null and voss.get("phase") == 1, "starting the mission again meets him on the throne")
	m.call("abort")
	boss.set("checkpoint", 3)
	main.call("_on_start", true)
	check(boss.get("checkpoint") == 1, "so does a new game")
	await wait(1.0)
	m.call("abort")
	g.set("missions_done", {"m1": true, "m2": true})

## The camera knows every job phone, as a slim box and not as the ring on the floor.
func c_phones() -> void:
	crowd.call("clear", "") # a phone with enemies after him is folded away (test_missions has that)
	put((m.get("phones")[0] as Node3D).global_position + Vector3(3, 0.3, 3))
	await wait(2.5)
	var known := 0
	for i in (m.get("phones") as Array).size(): # where it stands, folded away or not
		for box: AABB in main.get("rig").get("_props"):
			var at: Vector3 = m.call("phone_pos", i)
			var mid := box.get_center()
			if box.has_point(Vector3(at.x, mid.y, at.z)) and absf(mid.y - at.y) < 3.0 and box.size.x < 0.8 and box.size.z < 0.8:
				known += 1
				break
	check(known == (m.get("phones") as Array).size() and known > 0, "the camera avoids all %d job phones" % known)
	var close := PackedStringArray()
	for phone: Node3D in m.get("phones"):
		var at := Vector2(phone.position.x, phone.position.z)
		for r: Object in city.get("rails"):
			for i in int(float(r.get("length")) * 2.0) + 1:
				var p: Vector3 = r.call("sample", i * 0.5)
				if at.distance_to(Vector2(p.x, p.z)) < 3.0 and absf(p.y - phone.position.y) < 4.0:
					close.append("%s %.1f m from a rail" % [phone.position.snappedf(0.1), at.distance_to(Vector2(p.x, p.z))])
					break
	check(close.is_empty() and (m.get("phones")[5] as Node3D).position.y > -0.5, "every phone stands clear of the rails %s" % [close])
	# ridden straight at one: he slips round the post, not through it and not onto his face
	for k: int in [0, 2]: # the two with a clear run-up
		var post: Node3D = m.get("phones")[k]
		var on := -post.global_basis.z
		for aim: float in [0.0, 0.12, -0.12]:
			put(post.global_position - on * 4.0 + on.cross(Vector3.UP) * aim + Vector3.UP * 0.2, on)
			s.call("launch", on * 9.0)
			var closest := 9.0
			var fell := false
			for i in 480:
				await step({"fwd": 1.0})
				closest = minf(closest, Vector2(pos().x - post.global_position.x, pos().z - post.global_position.z).length())
				fell = fell or st() == BAIL
				if (pos() - post.global_position).dot(on) > 1.5:
					break
			check(closest > 0.25 and not fell and (pos() - post.global_position).dot(on) > 1.5 and float(s.get("speed")) > 4.0,
				"ridden at phone %d, %.2f m off centre, he slips round it (%.2f m, %.1f m/s)" % [k, aim, closest, s.get("speed")])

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
	check(g.get("money") >= 1000 and g.get("state") == "play" and main.get("menus").get("page") != "down", "0 HP in the tutorial: up again, no bill, no page: $%d of 1000" % g.get("money")) # a coin he rolls over is no bill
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

## Dropped a third time in a mission: one page, MISSION FAILED with RETRY on it, and the bill is written there.
func c_one_page() -> void:
	if main.get("menus").get("page") == "down": # the part before leaves its page up
		main.get("menus").call("_get_up")
		await wait(0.3)
	await begin("m2")
	g.set("money", 1000)
	var menus: Node = main.get("menus")
	var hear := Callable(menus, "_on_mission_finished")
	g.connect("mission_finished", hear) # this run has the pages switched off; this check is about them
	var pages: Array = []
	for i in 3:
		for k in 600:
			if m.get("active") == "m2" and g.get("hp") > 0.0:
				break
			await physics_frame
		if i == 2: # (a coin that flies to him, or a passer-by he falls over, leaves him a few dollars: that is not the bill)
			check(int(g.get("money")) >= 1000, "the first two cost nothing ($%d)" % g.get("money"))
			g.set("money", 1000)
		s.set("_invuln", 0.0)
		main.get("combat").set("_immune", 0.0)
		g.set("hp", 1.0)
		g.call("damage_player", 50.0, pos() + Vector3.RIGHT)
		for k in 300:
			await process_frame
			var page: String = menus.get("page")
			if page != "" and not pages.has(page):
				pages.append(page)
			if page == "results":
				break
	check(pages == ["results"] and g.get("hp") > 0.0, "three knock-outs, one page: %s" % [pages])
	check(g.get("money") == 950 and str(m.get("fail_reason")).contains("Hospital bill -$50"), "the bill is on it ($%d, %s)" % [g.get("money"), m.get("fail_reason")])
	menus.call("_retry")
	await wait(0.5)
	check(m.get("active") == "m2", "and RETRY starts it again")
	g.disconnect("mission_finished", hear)

## Slammed, then straight to the title: no page and no bill over it.
func c_quit_down() -> void:
	g.set("missions_done", {"m1": true})
	put(Vector3(20, 0.3, 60))
	await wait(0.3)
	g.set("money", 1000)
	s.set("_invuln", 0.0)
	g.set("hp", 1.0)
	g.call("damage_player", 50.0, pos() + Vector3.RIGHT)
	await process_frame
	main.call("_to_title")
	var page: String = main.get("menus").get("page")
	for i in 600:
		await physics_frame
	check(g.get("money") == 1000 and main.get("menus").get("page") == page and page != "down", "quit while going down: the title stays, nothing is charged (%s, $%d)" % [main.get("menus").get("page"), g.get("money")])
	# and when he does not quit: both
	main.call("_on_start", false)
	await wait(0.3)
	s.set("_invuln", 0.0)
	g.set("hp", 1.0)
	g.call("damage_player", 50.0, pos() + Vector3.RIGHT)
	for i in 600:
		await physics_frame
	check(g.get("money") == 950 and main.get("menus").get("page") == "down", "slammed in free roam: the page and 5 %% ($%d)" % g.get("money"))
	main.call("_respawn")

## The window loses focus in the first second of a new game: the tutorial still comes.
func c_paused_start() -> void:
	main.get("menus").call("_start", true) # as the button does: it closes the page first
	await process_frame
	main.get("menus").call("open_pause")
	check(paused and g.get("state") != "play", "paused at once")
	for i in 700:
		await physics_frame
	check(m.get("active") == "", "nothing starts behind the pause page")
	main.get("menus").emit_signal("resume")
	paused = false
	await play(3.0, func() -> Dictionary: return {}, func() -> bool: return m.get("active") == "m1")
	check(m.get("active") == "m1", "the tutorial starts after the pause")
	m.call("abort")
	g.set("missions_done", {"m1": true, "m2": true})

## A line secret with the real rider: only in a live combo.
func c_secret() -> void:
	m.call("abort")
	g.get("collectibles").erase("secrets")
	var line: Dictionary = (m.call("secrets") as Array).filter(func(e: Dictionary) -> bool: return e["kind"] != "perch")[0]
	put(line["pos"])
	await wait(0.2)
	check(not g.get("collectibles").has("secrets"), "standing on a line secret finds nothing")
	s.get("tricks").call("add", "Test", 500)
	put(line["pos"])
	s.get("tricks").call("add", "Test", 500)
	await wait(0.2)
	check(g.get("collectibles").get("secrets", {}).has(line["id"]), "in a combo it does")
	g.get("collectibles").erase("secrets")

## The curtain call: five districts, a page, a marker, and everything handed back.
func c_ending() -> void:
	m.call("abort")
	g.call("set_state", "play")
	m.get("_queued").clear()
	m.set("_voice_until", 0.0)
	m.set("ending_due", true)
	m.set("_ending_wait", 0.0)
	await wait(0.3)
	var show_: Node = m.get("ending")
	check(show_ != null and not main.get("hud").visible, "it starts by itself")
	if show_ == null:
		return
	for i in 12000: # the flight runs on the wall clock, four steps of physics to a frame
		await physics_frame
		if show_.get("page"):
			break
	var rows: Array = show_.get("rows")
	check(show_.get("page") and rows.size() == 6 and (show_.call("headline", rows) == "DALLAS IS YOURS") == (int(rows[0]["done"]) == 5) and (rows[show_.get("pick")]["pos"] as Vector3).is_finite(), "after the flight a page, with somewhere to go marked")
	var few := rows.duplicate(true)
	few[0]["done"] = 1
	var all_ := rows.duplicate(true)
	all_[0]["done"] = 5
	check(show_.call("headline", few) == "VOSS IS OUT" and show_.call("recommended", few) == 0 and show_.call("headline", all_) == "DALLAS IS YOURS", "Dallas is only his with all five districts")
	for i in 400: # the page is deaf for its first 0.4 s
		await physics_frame
	show_.call("_choose", show_.get("pick"))
	await wait(0.2)
	check(m.get("ending") == null and main.get("hud").visible and (m.get("_pin") as Vector3).is_finite(), "a choice hands him back with a marker")
	m.set("_pin", Vector3.INF)
	# quitting in the middle of it
	m.call("_begin_ending")
	await wait(0.2)
	m.call("leave")
	await wait(0.2)
	check(m.get("ending") == null and not m.get("ending_due"), "leaving ends it")
	m.call("_begin_ending")
	await wait(0.2)
	m.call("start", "m1")
	await wait(0.2)
	check(m.get("ending") == null and m.get("active") == "m1", "a mission started under it ends it")
	m.call("abort")

## A mission that is given up takes its crew along, and nobody else's.
func c_abort_crew() -> void:
	await begin("m5")
	await wait(1.0)
	var before := _count("mission")
	crowd.call("spawn", "thug", pos() + Vector3(0, 0, 30), {"tag": "bystander"})
	m.call("abort")
	await wait(0.2)
	check(before > 0 and _count("mission") == 0 and _count("bystander") == 1, "given up: its crew of %d is gone, the others stay" % before)
	crowd.call("clear", "bystander")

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
	for type: String in ["collect", "run", "rush", "hit", "heat", "bet", "haul"]:
		results.erase("job_" + type)
		put(city.get("marks")["hq"])
		await wait(0.2)
		m.call("start_job", type)
		var id := "job_" + type
		for i in 60:
			if results.has(id):
				break
			match type:
				"collect":
					await _grind_loose(goals()[0]["rails"])
				"hit":
					if goal_step() == 0:
						await hang_on(goals()[0]["car"], 30.0, func() -> bool: return goal_step() != 0 or results.has(id))
					for a: Node in actors("mission"):
						smack(a)
					await wait(0.3)
				"run", "rush":
					if not targets().is_empty():
						put(targets()[0] + Vector3.UP * 0.3)
					await wait(0.25)
				"heat":
					if goal_step() == 0:
						for a: Node in actors("mission") + actors("police"): # late in a run it takes more than his three
							a.call("take_hit", 5.0, Vector3.ZERO, "bash")
						await wait(0.5)
					else:
						await _lose_heat(func() -> bool: return results.has(id))
				"haul":
					match goal_step():
						0, 2:
							put(targets()[0] + Vector3.UP * 0.3)
							await wait(0.25)
						1: # flown for real: off the top and straight on
							s.call("teleport", (city.get("marks")["mega_top"] as Vector3) + Vector3.UP * 0.1, Vector3.LEFT)
							await play(9.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return goal_step() != 1 or results.has(id))
						3:
							for a: Node in actors("mission"):
								smack(a)
							await wait(0.3)
				"bet":
					var want: Dictionary = (m.get("_goals") as Array)[0]
					put(want["pos"])
					g.emit_signal("trick_landed", want["trick"], 100)
					await wait(0.3)
		check(results.get(id, false), "street job '%s' completes" % type)
		if not results.get(id, false):
			print("      heat=%s locked=%s police=%s crew=%d hunted=%s failed=%s" % [g.get("heat"), g.get("heat_locked"), main.get("combat").get("police_enabled"), actors("mission").size(), m.call("hunted"), results])
		m.call("abort")
		g.call("add_heat", -5.0)
		crowd.call("clear", "police")
	check(int(g.get("collectibles").get("rep", 0)) == rep + 7, "seven jobs, seven reputation levels")

func c_turf() -> void:
	m.call("abort") # no raid while a mission runs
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

## Everybody who is set down stands on the pavement: beside buildings, stalls and cars too.
func c_ring() -> void:
	(m.get("turf") as Object).set("raid_wait", 1.0e9)
	crowd.call("clear", "")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots: Array = (m.get("DISTRICT_MARKS") as Dictionary).values().map(func(id: String) -> Vector3: return city.get("marks")[id])
	for i in 6:
		spots.append(m.call("phone_pos", i))
	var walks: Array = city.get("walks")
	while spots.size() < 120:
		var w: Object = walks[rng.randi() % walks.size()]
		var at: Vector3 = w.call("sample", rng.randf() * float(w.get("length")))
		if m.call("_room_at", at + Vector3.UP * 0.1):
			spots.append(at + Vector3.UP * 0.1)
	var men := 0
	var under := 0
	for at: Vector3 in spots:
		var set_down: Array = []
		for p: Vector3 in m.call("spawn_ring", at, 3):
			set_down.append([crowd.call("spawn", "enforcer", p, {"tag": "ring"}), p.y])
		for i in 12:
			await physics_frame
		for e: Array in set_down:
			if is_instance_valid(e[0]):
				men += 1
				under += 1 if (e[0] as Node3D).global_position.y < float(e[1]) - 0.35 else 0
		crowd.call("clear", "ring")
		await physics_frame
	check(men > 300 and under == 0, "nobody is set down inside a wall: %d of %d under the pavement" % [under, men])

func tips(run: Callable) -> PackedStringArray:
	var said: PackedStringArray = []
	var hear := func(_who: String, text: String, _s: float) -> void: said.append(text)
	g.connect("subtitle", hear)
	await run.call()
	g.disconnect("subtitle", hear)
	return said

## Rides past a pink wall too far out: told so the third time, and the ground shows how close it has to be.
func c_second_wall() -> void:
	await begin("m2")
	await wait(12.0)
	var wall := Vector3.ZERO
	var face := Vector3.ZERO
	for x: Dictionary in m.get("_tags"):
		if x["mission"] and not x["done"]:
			wall = m.call("_tag_front", x)
			face = x["normal"]
			break
	var reach: Node3D = m.get("_reach")
	var lane: Array = (m.get("_wall_coins") as Array).filter(func(c: Node3D) -> bool: return c.position.distance_to(wall) < 10.0)
	check(lane.size() >= 3 and lane.all(func(c: Node3D) -> bool: return absf((c.position - wall).dot(face)) < 3.8), "coins lie in the lane along the paint (%d)" % lane.size())
	m.set("_voice_until", float(m.get("_clock")) + 60.0) # the whole street is shouting
	var said: PackedStringArray = await tips(func() -> void:
		for i in 3:
			put(wall + face * 30.0 + Vector3.UP * 0.2)
			await wait(0.2, {"interact": 1.0})
			put(wall + face * 8.0 + Vector3.UP * 0.2)
			await play(0.6 if i < 2 else 12.0, func() -> Dictionary: return {"interact": 1.0}, func() -> bool: return m.get("_tag_missed") == 0 and i == 2) # not into her own words
			if i < 2:
				check(reach.visible and reach.position.distance_to(wall) < 0.1, "the ground before the wall shows how close, pass %d" % (i + 1)))
	check("|".join(said).contains("Closer"), "third time past the pink wall: told to come closer")
	var before := targets().size()
	put(wall + face * 3.2 + Vector3.UP * 0.1)
	await wait(1.3, {"interact": 1.0})
	check(targets().size() < before, "a lane off the wall is close enough")

## A beginner in The Cut with his goal up in the street: push and steer at the marker is all he needs.
func c_drain() -> void:
	await begin("m2")
	put(Vector3(-124, -4.7, 60), Vector3.LEFT)
	var said: PackedStringArray = await tips(func() -> void: await wait(18.0))
	check("|".join(said).contains("Way out") and m.get("waypoint_label") == "Way out", "The Cut: after a while the marker shows the way out")
	var out := await play(40.0, func() -> Dictionary:
		var to := ((m.get("_waypoint") as Vector3) - pos()) * Vector3(1, 0, 1)
		var turn := (s.get("heading") as Vector3).signed_angle_to(to, Vector3.UP)
		return {"fwd": 1.0, "left": 1.0 if turn > 0.1 else 0.0, "right": 1.0 if turn < -0.1 else 0.0}, func() -> bool: return pos().y > 0.0 and pos().x > -110.0)
	check(out, "following it with push and steer gets him out")
	await wait(0.5)
	check(m.get("waypoint_label") != "Way out", "and then it shows the goal again")

## Paint the Town once more and left half way: the walls are his again.
func c_lent() -> void:
	m.call("abort")
	var mine := {}
	for i in (m.get("_tags") as Array).size():
		mine[str(i)] = true
	g.get("collectibles")["tags"] = mine
	for x: Dictionary in m.get("_tags"):
		x["done"] = true
	var open := func() -> int: return (m.get("_tags") as Array).filter(func(x: Dictionary) -> bool: return not x["done"]).size()
	await begin("m2")
	var lent: int = open.call()
	m.call("abort")
	check(lent == 4 and open.call() == 0, "Paint the Town replayed and left: %d walls lent, %d still rival" % [lent, open.call()])

## Runs have two or three stops, and a banked combo never takes time away.
func c_clock() -> void:
	var jobs: GDScript = load("res://story/jobs.gd")
	var stops := {}
	for i in 400:
		stops[(jobs.call("make", "run", m, city.get("marks")["plaza"])["steps"] as Array).size()] = true
	check(stops.size() == 2 and stops.has(2) and stops.has(3), "400 runs with %s stops" % [stops.keys()])
	await begin("m7")
	put(city.get("marks")["yard"])
	await wait(0.3)
	m.set("time_left", 62.0)
	m.call("_on_banked", 2000, "")
	check(float(m.get("time_left")) >= 62.0, "a combo above the full clock costs nothing (%.1f)" % m.get("time_left"))
	m.set("time_left", 40.0)
	m.call("_on_banked", 2000, "")
	check(absf(float(m.get("time_left")) - 43.0) < 0.1, "and under it brings three seconds")

## Nobody has told him how to steer, and he rides straight on.
func c_steer() -> void:
	m.call("start", "m1")
	put(Vector3(-30, 0.25, -60), Vector3.RIGHT)
	var said: PackedStringArray = await tips(func() -> void:
		for i in 12:
			put(Vector3(-25, 0.25, -60), Vector3.RIGHT)
			await wait(3.0, {"fwd": 1.0}))
	var told := Array(said).filter(func(x: String) -> bool: return x.contains("Steer:"))
	check(told.size() == 1, "steering is said once (%d)" % told.size())
	m.call("start", "m1")
	said = await tips(func() -> void:
		for i in 12:
			put(Vector3(-25, 0.25, -60), Vector3.RIGHT)
			await wait(3.0, {"fwd": 1.0, "left": 1.0 if i == 0 else 0.0}))
	check(not "|".join(said).contains("Steer:"), "and not to somebody who has steered")

## From where the job starts the first wall stands in plain sight, and the four are close together.
func c_first_wall() -> void:
	await begin("m2")
	var at: Vector3 = m.call("mark", "north_gate")
	var space := city.get_world_3d().direct_space_state
	var walls: Array = (m.get("_tags") as Array).filter(func(x: Dictionary) -> bool: return x["mission"])
	var first: Dictionary = walls.reduce(func(a: Dictionary, b: Dictionary) -> Dictionary: return a if (a["pos"] as Vector3).distance_to(at) < (b["pos"] as Vector3).distance_to(at) else b)
	var side: Vector3 = (first["normal"] as Vector3).cross(Vector3.UP)
	var seen := 0
	for k in 9:
		var spot: Vector3 = first["pos"] + (first["normal"] as Vector3) * 0.25 + side * (k % 3 - 1) * 1.4 + Vector3.UP * (floori(k / 3.0) - 1) * 0.5
		seen += 1 if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.9, spot, 1)).is_empty() else 0
	check(seen >= 7 and (first["pos"] as Vector3).distance_to(at) < 40.0, "the first pink wall is seen from the start: %d of 9 points, %.0f m" % [seen, (first["pos"] as Vector3).distance_to(at)])
	check(walls.all(func(a: Dictionary) -> bool: return walls.any(func(b: Dictionary) -> bool: return not is_same(a, b) and (a["pos"] as Vector3).distance_to(b["pos"]) < 50.0)), "and every wall has the next one within 50 m")

## Rolling along with nothing going on: every ten seconds something does.
func c_quiet() -> void:
	m.call("abort")
	g.set("missions_done", {"m1": true})
	var last := {"t": t, "worst": 0.0}
	var mark_ := func(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
		last["worst"] = maxf(last["worst"], t - last["t"])
		last["t"] = t
	for s_: String in ["money_changed", "subtitle", "trick_landed", "toast"]:
		g.connect(s_, mark_)
	await wait(6.0) # what the start had to say
	last["t"] = t
	last["worst"] = 0.0
	put(Vector3(-60, 0.3, 165), Vector3.FORWARD)
	var astray := {"yes": false} # a car can turn him round, and out of town there is no ground for coins: then he rides back
	await play(34.0, func() -> Dictionary:
		var v := {"fwd": 1.0}
		var way := Vector3(-60.0 - pos().x, 0.0, -170.0 - pos().z)
		var off := absf((s.get("heading") as Vector3).slide(Vector3.UP).angle_to(way))
		astray["yes"] = off > (0.25 if astray["yes"] else 0.9)
		if astray["yes"]:
			steer(v, pos() + way)
		return v, func() -> bool: return pos().z < -160.0)
	mark_.call()
	for s_: String in ["money_changed", "subtitle", "trick_landed", "toast"]:
		g.disconnect(s_, mark_)
	check(last["worst"] <= 10.0 and int(m.get("_springs")) > 0, "just rolling: never more than %.1f s without anything (%d times coins sprang up)" % [last["worst"], m.get("_springs")])

## Beaten by Voss twice: back in the ring at once, and told what to do about him.
func c_voss_again() -> void:
	await begin("m8")
	put((city.get("marks")["boss_arena"] as Vector3) + Vector3(0, 0.2, 9))
	m.call("_begin_step", 2)
	await wait(0.5)
	g.set("money", 100)
	var worst := [0.0] # a lambda gets a copy of a number
	var said: PackedStringArray = await tips(func() -> void:
		for i in 2:
			s.set("_invuln", 0.0)
			g.set("hp", 1.0)
			var began := t
			var before := _voss()
			g.call("damage_player", 50.0, pos() + Vector3.RIGHT)
			while (m.get("active") != "m8" or _voss() == null or _voss() == before) and t < began + 40.0:
				await physics_frame
				t += 1.0 / 120.0
			worst[0] = maxf(worst[0], t - began)
			await wait(12.0))
	check(worst[0] > 0.0 and worst[0] < 5.0 and pos().distance_to(city.get("marks")["boss_arena"]) < 25.0, "Voss won: back before him in %.1f s" % worst[0])
	var advice: Dictionary = load("res://story/mission_data.gd").get_script_constant_map()["VOSS_ADVICE"]
	check(Array(said).any(func(x: String) -> bool: return x in advice.values()), "the second time Della says what to do")
	s.set("_invuln", 0.0)
	m.call("fail", "You got dropped.")
	check(String(m.get("fail_reason")).contains("would help"), "the third time the page names what to buy: %s" % m.get("fail_reason"))
