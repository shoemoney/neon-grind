extends SceneTree
## Headless physics tests for the skater. Ticks are stepped by hand, so runs are deterministic and fast.
## godot --headless --path . --script res://tests/test_skater.gd

const Fixture := preload("res://tests/skate_fixture.gd")
const DT := 1.0 / 120.0
const GROUND := 0
const AIR := 1
const GRIND := 2
const MANUAL := 3
const BAIL := 6

var g: Node
var city: Node3D
var s: CharacterBody3D
var rig: Node3D
var fails := 0
var checks := 0
var seen_states: Dictionary = {}


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	await process_frame
	g = root.get_node("G")
	g.set("save_enabled", false)
	var skater_script: GDScript = load("res://player/skater.gd")
	var rig_script: GDScript = load("res://player/camera_rig.gd")
	if skater_script == null or rig_script == null or not skater_script.can_instantiate() or not rig_script.can_instantiate():
		print("FAIL: scripts did not load")
		quit(1)
		return
	city = Fixture.build()
	root.add_child(city)
	g.set("city", city)
	s = skater_script.new()
	s.set("use_virtual_input", true)
	root.add_child(s)
	s.set_physics_process(false)
	rig = rig_script.new()
	root.add_child(rig)
	for i in 4:
		await physics_frame

	for test: Callable in [t_speed, t_ollie, t_kickflip, t_grind, t_vert, t_vert_edge, t_spin, t_wall, t_stairs_and_bank, t_bad_landing, t_tap_bash, t_scout, t_skitch, t_kerb, t_stumble, t_over_floor, t_manual_revert, t_main_api, t_framing, t_scoring, t_flip_tricks, t_manuals, t_lip, t_spine_acid, t_rail_tricks, t_posts, t_flow, t_camera, t_grind_camera, t_company, t_bails, t_weight, t_weight_air, t_carve, t_glance, t_step, t_snap, t_flip_sense, t_flip_capture, t_new_tricks, t_highlight, t_moment, t_props, t_combo, t_overclock, t_slow_names, t_upgrades, t_wall_brawl, t_head_on, t_corner, t_fuzz]:
		if OS.has_environment("ONLY") and not test.get_method() in OS.get_environment("ONLY").split(","):
			continue
		var before := fails
		rig.set_process(false)
		await test.call()
		print("%s %s" % ["ok  " if fails == before else "FAIL", test.get_method()])
		await process_frame

	print("%d checks, %d failed" % [checks, fails])
	print("ALL PASS" if fails == 0 else "FAILED")
	for node: Node in [rig, s, city]:
		node.queue_free()
	await process_frame
	await process_frame
	quit(0 if fails == 0 else 1)


# --- helpers ------------------------------------------------------------------

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("  FAIL: " + what)


func reset(pos: Vector3, facing := Vector3.FORWARD) -> void:
	input({})
	s.call("step", DT)
	s.call("teleport", pos, facing)
	g.set("special", 0.0)
	s.set("_invuln", 0.0)


func input(v: Dictionary) -> void:
	s.set("virtual_input", v)


func run(seconds: float, v: Dictionary = {}) -> void:
	input(v)
	for i in int(round(seconds / DT)):
		s.call("step", DT)
		seen_states[int(s.get("state"))] = true


## Step until the predicate holds; returns elapsed seconds or -1.
func until(pred: Callable, limit: float, v: Dictionary = {}) -> float:
	input(v)
	for i in int(round(limit / DT)):
		s.call("step", DT)
		if pred.call():
			return (i + 1) * DT
	return -1.0


func st() -> int:
	return s.get("state")


func pos() -> Vector3:
	return s.global_position


func spd() -> float:
	return s.get("speed")


func tricks() -> Node:
	return s.get("tricks")


func ollie(hold: float, extra: Dictionary = {}) -> void:
	var v := extra.duplicate()
	v["ollie"] = 1.0
	run(hold, v)
	v.erase("ollie")
	run(DT, v)


func apex(limit := 3.0) -> float:
	var top := pos().y
	var start := top
	input({})
	for i in int(limit / DT):
		s.call("step", DT)
		top = maxf(top, pos().y)
		if st() == GROUND:
			break
	return top - start


# --- tests --------------------------------------------------------------------

func t_speed() -> void:
	reset(Vector3(0, 0, 60))
	run(0.05, {"fwd": 1.0})
	check(spd() > 2.0, "instant start, speed after 50 ms = %.2f" % spd())
	var t := until(func() -> bool: return spd() >= 8.5, 2.5, {"fwd": 1.0})
	check(t >= 0.0, "reaches 8.5 m/s within 2.5 s (got %.2f)" % spd())
	run(2.0, {"fwd": 1.0})
	check(spd() > 8.6 and spd() < 9.4, "cruises near 9 (got %.2f)" % spd())
	var before := spd()
	run(0.5, {"fwd": 1.0, "right": 1.0})
	check(spd() > before - 0.5, "carving keeps speed (%.2f -> %.2f)" % [before, spd()])
	check((s.get("heading") as Vector3).x > 0.5, "right turns right")
	run(1.2, {"back": 1.0})
	check(spd() < 1.0, "braking stops (%.2f)" % spd())


func t_ollie() -> void:
	reset(Vector3(0, 0, 60))
	run(0.3)
	ollie(DT)
	check(st() == AIR, "tap pops at once on release")
	var low := apex()
	check(low >= 0.6 and low < 1.1, "tap ollie apex %.2f in 0.6..1.1" % low)
	run(0.3)
	ollie(0.6)
	var high := apex()
	check(high >= 1.7 and high < 2.4, "full ollie apex %.2f in 1.7..2.4" % high)
	check(st() == GROUND, "lands")


func t_kickflip() -> void:
	reset(Vector3(0, 0, 60))
	run(1.0, {"fwd": 1.0})
	ollie(0.4, {"fwd": 1.0})
	run(0.1)
	run(DT * 3, {"flip": 1.0})
	check(s.get("flip_kind") == "kickflip", "flip starts, got '%s'" % s.get("flip_kind"))
	var t := until(func() -> bool: return st() != AIR, 2.0)
	check(t >= 0.0 and st() == GROUND, "kickflip lands, state %d reason %s" % [st(), s.get("bail_reason")])
	check(tricks().call("line") == "Kickflip", "combo line: %s" % tricks().call("line"))
	var money: int = g.get("money")
	run(1.0)
	check(not tricks().call("active") and int(g.get("money")) == money + 9, "combo banks after grace, money +9 (%d)" % (int(g.get("money")) - money))


func t_grind() -> void:
	reset(Vector3(0.4, 0, 0))
	run(0.62, {"fwd": 1.0})
	ollie(0.2, {"fwd": 1.0})
	var t := until(func() -> bool: return st() == GRIND, 1.0, {"grind": 1.0})
	check(t >= 0.0, "snaps to rail (pos %s)" % str(pos()))
	var last := pos()
	var biggest := 0.0
	input({})
	var slowest := 99.0
	for i in int(4.0 / DT):
		s.call("step", DT)
		if st() != GRIND:
			break
		biggest = maxf(biggest, pos().distance_to(last))
		last = pos()
		slowest = minf(slowest, spd())
	check(biggest < 0.3, "no teleport pop while blending (%.2f)" % biggest)
	check(st() == AIR and pos().z < -25.0, "rides to the end and launches, state %d z %.1f %s" % [st(), pos().z, s.get("bail_reason")])
	check(slowest >= 8.0, "grind keeps >= 8 m/s (%.2f)" % slowest)
	until(func() -> bool: return st() != AIR, 2.0)
	check(st() == GROUND and spd() >= 7.0, "lands rolling >= 7 (%.2f, state %d)" % [spd(), st()])


func t_vert() -> void:
	reset(Vector3(Fixture.QP_X, 0, -8))
	var left := until(func() -> bool: return st() == AIR, 4.0, {"fwd": 1.0})
	check(left >= 0.0, "leaves the lip (pos %s speed %.1f)" % [str(pos()), spd()])
	check(s.get("vert") == true, "is vert air")
	var top := pos().y
	var lip_z := Fixture.QP_Z - Fixture.QP_R
	input({})
	for i in int(3.0 / DT):
		s.call("step", DT)
		rig.call("_process", DT)
		top = maxf(top, pos().y)
		if st() != AIR:
			break
	check(top - Fixture.QP_R >= 1.0, "air %.2f m over coping" % (top - Fixture.QP_R))
	check(st() == GROUND, "lands back without bail, state %d %s" % [st(), s.get("bail_reason")])
	check(absf(pos().z - lip_z) < 0.8 and pos().y < Fixture.QP_R, "back on the transition (%s)" % str(pos()))
	run(1.0)
	check(st() == GROUND and pos().y < 0.1 and spd() > 6.0, "rolls away (%s speed %.1f)" % [str(pos()), spd()])
	check((s.get("heading") as Vector3).z > 0.7, "faces back out of the pipe")


## Riding up a quarter pipe while drifting toward its edge: he comes back down on it. With nothing
## under him any more he is upright long before the ground, and lands.
func t_vert_edge() -> void:
	var aired := 0
	for drift: float in [-5.0, -3.0, 3.0, 5.0]:
		for off: float in [0.0, 2.5, 3.6]:
			reset(Vector3(Fixture.QP_X + off * signf(drift) - drift * 0.25, 0, -17.5))
			s.set("velocity", Vector3(drift, 0, -10))
			s.set("heading", Vector3(drift, 0, -10).normalized())
			until(func() -> bool: return st() == AIR, 1.5, {"fwd": 1.0})
			if s.get("vert") != true:
				continue # rolled off the side before the lip
			aired += 1
			var out := until(func() -> bool: return st() != AIR, 4.0)
			check(out > 0.0 and st() == GROUND and absf(pos().x - Fixture.QP_X) < 4.05 and pos().y > 0.3, "drift %.0f from %.1f m off centre: back on the ramp (state %d %s, %s)" % [drift, off, st(), s.get("bail_reason"), str(pos().snappedf(0.1))])
			until(func() -> bool: return pos().y < 0.05 or st() == BAIL, 2.0)
			check(st() == GROUND, "and rides out")
	check(aired >= 6, "%d drifting airs" % aired)
	reset(Vector3(Fixture.QP_X, 0, -8))
	until(func() -> bool: return s.get("vert") == true, 4.0, {"fwd": 1.0})
	run(0.1)
	s.global_position += Vector3(7.0, 7.0, 0)
	var upright := until(func() -> bool: return (s.get("up_normal") as Vector3).y > 0.95, 2.0)
	check(st() == AIR and pos().y > 4.0, "no ramp below: upright %.1f m above the ground" % pos().y)
	until(func() -> bool: return st() != AIR, 4.0)
	check(st() == GROUND and upright > 0.0, "a long flat drop is a stumble at worst (state %d %s)" % [st(), s.get("bail_reason")])


func t_spin() -> void:
	reset(Vector3(0, 0, 60))
	run(1.2, {"fwd": 1.0})
	ollie(0.45, {"fwd": 1.0})
	input({"right": 1.0})
	for i in 200:
		s.call("step", DT)
		if absf(float(s.get("spin_deg"))) >= 335.0:
			break
	check(st() == AIR, "still airborne when 360 done")
	until(func() -> bool: return st() != AIR, 2.0)
	check(st() == GROUND, "360 lands, state %d %s" % [st(), s.get("bail_reason")])
	check((tricks().call("line") as String).begins_with("360"), "spin named: %s" % tricks().call("line"))
	check(int(tricks().call("multiplier")) >= 2, "spin multiplies")


func t_wall() -> void:
	var dir := Vector3(sin(deg_to_rad(30.0)), 0, -cos(deg_to_rad(30.0)))
	reset(Vector3(Fixture.WALL_X - 7.0, 0, 10), dir)
	s.set("velocity", dir * 9.0)
	run(2.0, {"fwd": 1.0})
	check(pos().x < Fixture.WALL_X - 0.2, "did not pass the wall (%.2f)" % pos().x)
	check(st() == GROUND and spd() >= 6.3, "glance keeps >= 70%% (%.2f state %d)" % [spd(), st()])
	check(absf((s.get("heading") as Vector3).x) < 0.2, "heading slides along the wall")
	reset(Vector3(Fixture.WALL_X - 5.0, 0, 0), Vector3.RIGHT)
	s.set("velocity", Vector3.RIGHT * 14.0)
	g.set("special", 1.0)
	run(0.6, {"fwd": 1.0, "boost": 1.0})
	check(st() == BAIL, "boosting square into a wall bails")
	# without boost he peels off along the wall, to the side the stick picks
	for side: String in ["left", "right"]:
		reset(Vector3(Fixture.WALL_X - 6.0, 0, 0), Vector3.RIGHT)
		s.set("velocity", Vector3.RIGHT * 14.0)
		run(0.1, {"fwd": 1.0})
		run(0.6, {"fwd": 1.0, side: 0.4})
		var z: float = (s.get("velocity") as Vector3).z
		check(st() == GROUND and spd() > 8.0 and (z < -6.0 if side == "left" else z > 6.0), "peels off to the %s with speed (%.1f, z %.1f)" % [side, spd(), z])
	# a wall right behind a landing is a bounce, not a slam
	reset(Vector3(Fixture.WALL_X - 2.6, 0.6, 0), Vector3.RIGHT)
	s.call("launch", Vector3(14, 0, 0))
	run(0.5, {"fwd": 1.0})
	check(st() != BAIL, "no slam straight out of a landing")
	# the front of a low box is not a landing: the board stays level and he rolls up onto it
	var box := Node3D.new()
	Fixture._box(box, Vector3(0, 0.45, 30), Vector3(6, 0.9, 6))
	root.add_child(box)
	await physics_frame
	await physics_frame
	reset(Vector3(0, 0.75, 34), Vector3.FORWARD)
	s.call("launch", Vector3(0, 0.6, -9))
	var level := [1.0]
	until(func() -> bool:
		level[0] = minf(level[0], (s.get("up_normal") as Vector3).y)
		return pos().z < 31.0, 1.0)
	check(level[0] > 0.97 and pos().y > 0.85 and spd() > 8.0, "clipped edge: rolls up onto it (up.y %.2f, y %.2f, %.1f m/s)" % [level[0], pos().y, spd()])
	box.free()
	# an inside corner lets him out with speed in hand
	var nook := Node3D.new()
	Fixture._box(nook, Vector3(0, 1, 30), Vector3(12, 2, 0.5))
	Fixture._box(nook, Vector3(6, 1, 33), Vector3(0.5, 2, 6))
	root.add_child(nook)
	await physics_frame
	await physics_frame
	reset(Vector3(2, 0, 32), Vector3(1, 0, -0.5).normalized())
	s.set("velocity", Vector3(1, 0, -0.5).normalized() * 8.0)
	var slowest := [99.0]
	input({"fwd": 1.0, "left": 1.0})
	for i in 180:
		s.call("step", DT)
		slowest[0] = minf(slowest[0], spd())
	check(st() == GROUND and slowest[0] > 2.0, "corner never swallows him (slowest %.1f)" % slowest[0])
	nook.free()
	reset(Vector3(Fixture.WALL_X - 2.0, 0, 0), Vector3.RIGHT)
	run(3.0, {"fwd": 1.0})
	check(st() == GROUND and spd() > 1.0, "slow head-on never sticks (%.2f, %d)" % [spd(), st()])



## In a brawl his own swing carries him into the wall: one stumble for half the line, then a fall like any other.
func t_wall_brawl() -> void:
	var src := GDScript.new()
	src.source_code = "extends Node\nvar on := true\nvar swung := 0.3\nfunc brawling() -> bool:\n\treturn on\nfunc since_swing() -> float:\n\treturn swung\n"
	src.reload()
	var combat: Node = src.new()
	combat.add_to_group("combat")
	root.add_child(combat)
	var said := []
	var hear := func(why: String) -> void: said.append(why)
	s.connect("stumbled", hear)
	# brawl, seconds since his swing, a stumble within the last three seconds or none, does he fall
	for row: Array in [[true, 0.3, 1.0, false], [true, 0.3, 0.0, true], [true, 5.0, 1.0, true], [false, 0.3, 1.0, true]]:
		combat.set("on", row[0])
		combat.set("swung", row[1])
		said.clear()
		var last: float = s.get("_stumble_at") if row[2] == 0.0 else -9.0
		reset(Vector3(Fixture.WALL_X - 7.0, 0, 0), Vector3.RIGHT)
		s.set("_stumble_at", last) # being put somewhere forgets it; he comes back to the wall about a second later
		g.set("special", 1.0)
		s.set("velocity", Vector3.RIGHT * 14.0)
		tricks().call("add", "Line", 1000)
		var had: float = tricks().get("entries")[0].points
		until(func() -> bool: return st() == BAIL or said.size() > 0, 0.6, {"fwd": 1.0, "boost": 1.0})
		var what := "%s, %.1f s after his swing, %s" % ["in a brawl" if row[0] else "with nobody there", row[1], "the first" if row[2] > 0.0 else "the second in three seconds"]
		if row[3]:
			check(st() == BAIL and said.is_empty() and not tricks().call("active"), "%s: the wall throws him (state %d, %s)" % [what, st(), said])
		else:
			var left: Array = tricks().get("entries")
			check(st() == GROUND and said == ["wall"] and left.size() == 1 and is_equal_approx(left[0].points, had * 0.5), "%s: one stumble and half the line (state %d, %s, %s of %.0f)" % [what, st(), said, left.map(func(e: Variant) -> float: return e.points), had])
	s.disconnect("stumbled", hear)
	combat.free()
	reset(Vector3(0, 0.1, 100))


## Dropped out of an air almost square into a flat wall he stumbles off it; at a slant he is turned along it and rolls on.
func t_head_on() -> void:
	var said := []
	var hear := func(why: String) -> void: said.append(why)
	s.connect("stumbled", hear)
	# degrees off head-on, m/s, height of the air, metres short of the wall
	for row: Array in [[0, 9.0, 0.6, 2.6], [15, 11.0, 0.6, 2.6], [-25, 10.0, 0.6, 2.6], [10, 9.0, 1.8, 2.4], [0, 14.0, 0.4, 2.0], [20, 9.0, 0.1, 1.6]]:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(row[0]))
		reset(Vector3(Fixture.WALL_X - row[3], row[2], 0), dir)
		said.clear()
		s.set("_stumble_at", -9.0)
		s.call("launch", dir * float(row[1]))
		tricks().call("add", "Line", 1000)
		var had: float = tricks().get("entries")[0].points
		until(func() -> bool: return said.size() > 0 or st() == BAIL, 1.2, {"fwd": 1.0})
		var kept: Array = tricks().get("entries")
		var cost: bool = kept.size() == 1 and is_equal_approx(kept[0].points, had * 0.5)
		run(0.7, {"fwd": 1.0})
		var what := "%d off square at %.0f m/s from %.1f m up" % [row[0], row[1], row[2]]
		check(st() == GROUND and said == ["wall"] and cost, "%s: one stumble, half the line (state %d, %s, %d entries)" % [what, st(), said, kept.size()])
		check(Fixture.WALL_X - pos().x > 1.0 and spd() > 2.5, "%s: off the wall and rolling 0.7 s later, not scraping it (%.2f m off, %.1f m/s)" % [what, Fixture.WALL_X - pos().x, spd()])
	for off: int in [50, 65, -55]:
		var dir := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(off))
		reset(Vector3(Fixture.WALL_X - 2.4, 0.6, 0), dir)
		said.clear()
		s.set("_stumble_at", -9.0)
		s.call("launch", dir * 11.0)
		run(1.2, {"fwd": 1.0})
		check(st() == GROUND and said.is_empty() and spd() > 5.0 and pos().x < Fixture.WALL_X - 0.2, "%d off square: turned along it and rolls on, no stumble (state %d, %s, %.1f m/s)" % [off, st(), said, spd()])
	# a gentle one costs nothing
	reset(Vector3(Fixture.WALL_X - 2.0, 0.5, 0), Vector3.RIGHT)
	said.clear()
	s.set("_stumble_at", -9.0)
	s.call("launch", Vector3(5, 0, 0))
	run(1.0)
	check(st() == GROUND and said.is_empty(), "5 m/s square is no stumble (%d, %s)" % [st(), said])
	# and a wallride still starts as before, at a slant
	var slant := Vector3(sin(deg_to_rad(35.0)), 0, -cos(deg_to_rad(35.0)))
	reset(Vector3(Fixture.WALL_X - 3.0, 0.6, 0), slant)
	said.clear()
	s.call("launch", slant * 10.0 + Vector3.UP * 3.0)
	var rode := until(func() -> bool: return st() == 4, 1.0, {"grind": 1.0})
	check(rode >= 0.0 and said.is_empty(), "holding grind at a slant is a wallride (state %d, %s)" % [st(), said])
	s.disconnect("stumbled", hear)
	reset(Vector3(0, 0.1, 100))


## A brick wall with a crate against it: run into the corner and left alone, he is not left standing there.
func t_corner() -> void:
	var nook := Node3D.new()
	Fixture._box(nook, Vector3(0, 1.5, 30), Vector3(8, 3, 0.5))
	Fixture._box(nook, Vector3(2.0, 0.6, 30.9), Vector3(1.2, 1.2, 1.2))
	root.add_child(nook)
	await physics_frame
	await physics_frame
	var stood := []
	for row: Array in [[-1.0, -60, 2.0], [-1.0, 40, 2.0], [0.0, -40, 2.0], [0.0, 60, 2.0], [0.8, 40, 2.0], [0.8, 60, 2.0], [1.0, 40, 2.0], [1.4, 40, 2.0], [1.8, 40, 2.0], [2.4, 20, 2.0], [2.8, -40, 2.0], [2.8, 0, 2.0]]:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(row[1]))
		reset(Vector3(row[0], 0, 30.6) - dir * 3.0, dir)
		s.set("velocity", dir * float(row[2]))
		input({})
		var still := 0.0
		var worst := 0.0
		for i in 600:
			s.call("step", DT)
			var near := false
			for k in 8:
				var from := pos() + Vector3.UP * 0.4
				near = near or not (s.call("_cast", from, from + Vector3.FORWARD.rotated(Vector3.UP, TAU * k / 8.0)) as Dictionary).is_empty()
			still = still + DT if near and spd() < 1.2 else 0.0
			worst = maxf(worst, still)
		if worst > 1.0:
			stood.append("x %.1f, %d deg: %.1f s" % [row[0], row[1], worst])
	check(stood.is_empty(), "left standing at the corner: %s" % str(stood))
	# who brakes to a stop beside it stays there
	reset(Vector3(-1.0, 0, 33.0), Vector3.FORWARD)
	s.set("velocity", Vector3.FORWARD * 4.0)
	run(3.0, {"back": 1.0})
	var at := pos()
	run(1.0, {"back": 1.0})
	check(pos().distance_to(at) < 0.3, "braking by the wall is left alone (%.2f m)" % pos().distance_to(at))
	nook.free()
	reset(Vector3(0, 0.1, 100))


func t_stairs_and_bank() -> void:
	reset(Vector3(-60, 1.1, -9.9))
	run(1.0, {"fwd": 1.0})
	check(st() != BAIL and pos().y < 0.3, "down the stairs (%s)" % str(pos()))
	reset(Vector3(20, 0, -2))
	var t := until(func() -> bool: return st() == AIR, 3.0, {"fwd": 1.0})
	check(t >= 0.0 and pos().y > 1.0, "rides up the bank and leaves the crest (%s)" % str(pos()))


func t_bad_landing() -> void:
	reset(Vector3(0, 0, 60))
	run(1.2, {"fwd": 1.0})
	ollie(0.45, {"fwd": 1.0})
	run(0.25)
	run(0.18, {"right": 1.0})
	s.set("_stumble_at", s.get("_clock")) # the free stumble is spent
	var t := until(func() -> bool: return st() != AIR, 2.0)
	check(t >= 0.0 and st() == BAIL, "sideways landing bails")
	var back := until(func() -> bool: return st() == GROUND, 2.5)
	check(back >= 0.0, "recovers to GROUND within 2.5 s")
	check((s.get("up_normal") as Vector3).y > 0.99, "upright")


## Pad B (grab): a tap bashes rolling or in a manual; held into a rail with a full meter it is still Payday Slide.
func t_tap_bash() -> void:
	var hits := [0]
	var count := func() -> void: hits[0] += 1
	s.connect("attacked", count)
	reset(Vector3(0, 0, 60))
	run(1.0, {"fwd": 1.0})
	run(0.4, {"manual": 1.0})
	run(0.1, {"manual": 1.0, "grab": 1.0})
	run(DT, {"manual": 1.0})
	check(st() == MANUAL and int(hits[0]) == 1, "grab tap bashes in a manual (state %d, %d)" % [st(), hits[0]])
	reset(Vector3(0, 0, -6))
	g.set("special", 1.0)
	s.call("launch", Vector3(0, 3, -9))
	until(func() -> bool: return st() == GRIND, 1.0, {"grind": 1.0, "grab": 1.0})
	run(0.05, {"grind": 1.0})
	check(String(s.get("grind_kind")) == "payday" and int(hits[0]) == 1, "grab held into a rail is Payday Slide, no bash (%s)" % s.get("grind_kind"))
	s.disconnect("attacked", count)


func t_scout() -> void:
	var cam: Camera3D = rig.get("camera")
	# a 5-0 asked for from the ground: held back is a powerslide until the trucks lock
	reset(Vector3(0, 0, -4))
	s.set("velocity", Vector3(0, 0, -9))
	run(0.25, {"back": 1.0})
	check(absf(float(s.get("slide_angle"))) > 0.4, "sliding toward the rail")
	until(func() -> bool: return st() == GRIND, 1.0, {"back": 1.0, "grind": 1.0})
	run(0.3, {"back": 1.0, "grind": 1.0})
	var off := rad_to_deg((-s.global_basis.z).angle_to(Vector3(0, 0, -1)))
	check(st() == GRIND and String(s.get("grind_kind")) == "5-0" and off < 8.0, "5-0 from the ground sits along the rail (%s, %.0f deg)" % [s.get("grind_kind"), off])
	# R in the middle of a gap brings the lens home
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	await _camera_run(0.5)
	var home := cam.global_position.distance_to(pos())
	s.call("launch", Vector3(0, 12, -14))
	s.set("wide_shot", true)
	await _camera_run(0.6)
	await _camera_run(DT, {"respawn": 1.0})
	await _camera_run(1.0)
	check(not bool(s.get("wide_shot")) and absf(cam.global_position.distance_to(pos()) - home) < 0.3, "respawn mid-gap: camera home again (%.2f, was %.2f)" % [cam.global_position.distance_to(pos()), home])
	# free look: holds while idle time is short or he stands still, then eases home without a jerk
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	await _camera_run(0.6, {"fwd": 1.0})
	rig.set("_mouse", Vector2(400, 0))
	await _camera_run(DT, {"fwd": 1.0})
	var turned := float(rig.get("_orbit_yaw"))
	check(absf(turned) > 1.0, "the mouse swings the view (%.2f rad)" % turned)
	await _camera_run(1.0, {"fwd": 1.0})
	check(is_equal_approx(turned, float(rig.get("_orbit_yaw"))), "free look holds for a second")
	var fastest := 0.0
	var last := turned
	var first := 0.0
	for i in 40:
		await _camera_run(0.05, {"fwd": 1.0})
		var now := float(rig.get("_orbit_yaw"))
		var rate := absf(now - last) / 0.05
		if first == 0.0 and rate > 0.0:
			first = rate
		fastest = maxf(fastest, rate)
		last = now
	check(absf(last) < 0.05 and first < fastest * 0.8 and fastest < 3.5, "then eases home (starts %.1f, peaks %.1f rad/s, ends %.2f)" % [first, fastest, last])
	# the lowest ollie there is still has room for a kickflip
	reset(Vector3(0, 0, 60))
	run(1.0, {"fwd": 1.0})
	ollie(DT)
	run(0.03)
	run(DT, {"flip": 1.0})
	land()
	var book: Array = tricks().get("entries")
	check(st() == GROUND and book.size() == 1 and float(book[0].points) == 300.0, "tap ollie, kickflip: landed clean (%s)" % str(book))


## Straight down onto a 45-degree kerb bevel, from the road, from the pavement and along it.
func t_kerb() -> void:
	var kerb := Node3D.new()
	Fixture._box(kerb, Vector3(3.0, 0.075, 60), Vector3(5.7, 0.15, 40))
	Fixture._mesh(kerb, PackedVector3Array([
		Vector3(0, 0, 40), Vector3(0.15, 0.15, 40), Vector3(0.15, 0.15, 80),
		Vector3(0, 0, 40), Vector3(0.15, 0.15, 80), Vector3(0, 0, 80)]))
	root.add_child(kerb)
	await physics_frame
	await physics_frame
	var drops := 0
	var on_bevel := 0
	var bad: PackedStringArray = []
	for v: float in [2.5, 4.0, 6.0, 9.0, 14.0]:
		for turn in range(0, 360, 30):
			for fall: float in [2.0, 4.0, 6.0, 9.0]:
				for x: float in [0.03, 0.075, 0.12]:
					var dir := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn))
					reset(Vector3(x, x, 60), dir)
					# one tick above the bevel, already falling
					s.call("launch", dir * v + Vector3.DOWN * fall)
					s.set("_no_land", 0.0)
					s.global_position = Vector3(x, x + 0.03, 60) - dir * v * DT * 0.5
					var slowest := v
					input({"fwd": 1.0})
					for i in 40:
						s.call("step", DT)
						if i == 0 and st() == GROUND:
							on_bevel += 1
						slowest = minf(slowest, Vector2(vel_x(), (s.get("velocity") as Vector3).z).length())
					drops += 1
					if slowest < v * 0.7 or st() == BAIL:
						bad.append("%.1f m/s %d deg fall %.0f x %.2f: %.1f" % [v, turn, fall, x, slowest])
	check(on_bevel > drops / 2, "drops land on the bevel (%d of %d)" % [on_bevel, drops])
	check(bad.is_empty(), "%d of %d kerb landings lost the roll: %s" % [bad.size(), drops, "; ".join(bad.slice(0, 4))])
	kerb.free()


## Towed at walking pace and flat out: hand's reach behind the tail, never bumped off, slung clear.
func t_skitch() -> void:
	var script := GDScript.new()
	script.source_code = "extends AnimatableBody3D\nvar forward := Vector3.FORWARD\nvar speed := 2.0\nvar hit_cool := 0.0\nvar bumper: Marker3D\n"
	script.reload()
	for v: float in [1.6, 21.0]:
		for how: String in ["plain", "ollie"]:
			var first := how == "ollie" # one car that moves before him in the tick, one after
			var car: AnimatableBody3D = script.new()
			car.collision_layer = 2
			car.sync_to_physics = false
			car.set("speed", v)
			var cs := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(2.0, 1.1, 5.0)
			cs.shape = shape
			cs.position.y = 0.85
			car.add_child(cs)
			var bumper := Marker3D.new()
			bumper.position = Vector3(0, 0.6, 2.65)
			car.add_child(bumper)
			car.set("bumper", bumper)
			car.add_to_group("vehicles")
			root.add_child(car)
			if first:
				root.move_child(car, 0)
			reset(Vector3(8, 0, 90))
			car.global_position = Vector3(8, 0, 90 - 3.6)
			s.set("velocity", Vector3(0, 0, -v))
			await physics_frame
			var lap := [0.0]
			var drive := func(seconds: float, held: Dictionary) -> void:
				input(held)
				for i in int(seconds / DT):
					await physics_frame
					if first:
						car.global_position.z -= v * DT
					s.call("step", DT)
					if not first:
						car.global_position.z -= v * DT
					lap[0] = maxf(lap[0], 0.0 if st() != BAIL else 1.0)
			await drive.call(1.5, {"interact": 1.0})
			var gap := pos().z - (car.global_position.z + 2.5)
			check(st() == 5 and gap > 0.36 and gap < 0.44, "towed at %.0f m/s: %.2f m behind the tail (state %d)" % [v, gap, st()])
			if how == "ollie":
				await drive.call(0.2, {"interact": 1.0, "ollie": 1.0})
			await drive.call(0.6, {"right": 1.0} if how == "plain" else {})
			check(lap[0] == 0.0, "let go (%s) at %.0f m/s without a slam" % [how, v])
			if how == "plain":
				check(pos().x > 9.0, "and slung out to the side he leans (%.1f)" % (pos().x - 8.0))
			check(car.get("hit_cool") > 1.0, "the car he left does not count as a hit")
			car.free()


func t_stumble() -> void:
	var said: Array = []
	var lost := [0]
	var hear := func(text: String, _kind: String) -> void: said.append(text)
	var count := func() -> void: lost[0] += 1
	g.connect("toast", hear)
	g.connect("combo_lost", count)
	reset(Vector3(0, 0, 60))
	for i in 2:
		s.call("launch", Vector3(0, 6, -8))
		s.set("_no_land", 0.0)
		run(0.3)
		tricks().call("add", "Test", 1000)
		s.set("heading", Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(76.0)))
		s.set("spin_deg", 76.0)
		s.global_position.y = 0.02
		s.set("velocity", Vector3(0, -5, -8))
		s.call("step", DT)
		if i == 0:
			check(st() == GROUND and float(s.get("stumble_t")) > 0.9, "first crooked landing is a stumble (state %d)" % st())
			check(int(lost[0]) == 0 and bool(tricks().call("active")) and spd() < 6.0, "it costs speed and points, not the combo (%.1f m/s)" % spd())
			check(said.size() == 1 and String(said[0]).begins_with("Stumble"), "and says why (%s)" % str(said))
	check(st() == BAIL and int(lost[0]) == 1, "the next one inside 3 s throws him")
	check(said.has("Landed sideways"), "a lost combo names its cause (%s)" % str(said))
	until(func() -> bool: return st() == GROUND, 2.0)
	tricks().call("add", "Test", 1000)
	s.call("teleport", Vector3(0, 0, 60), Vector3.FORWARD)
	check(int(lost[0]) == 1 and not bool(tricks().call("active")), "a teleport banks the combo, never loses it")
	g.disconnect("toast", hear)
	g.disconnect("combo_lost", count)


## The lens stays above ramps and boxes behind the rider.
func t_over_floor() -> void:
	var cam: Camera3D = rig.get("camera")
	var deck := Node3D.new()
	Fixture._box(deck, Vector3(0, 0.6, 93.5), Vector3(5, 1.2, 5))
	root.add_child(deck)
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	await _camera_run(1.0)
	check(cam.global_position.y > 1.2 + 0.7, "lens clears the box behind him (%.2f over it)" % (cam.global_position.y - 1.2))
	var h := cam.get_viewport().get_visible_rect().size.y
	var at := cam.unproject_position(pos() + Vector3.UP * 0.9).y / h
	check(at > 0.35 and at < 0.85, "and he is still well inside the frame (%.2f down)" % at)
	deck.free()


func t_manual_revert() -> void:
	reset(Vector3(0, 0, 60))
	run(1.2, {"fwd": 1.0})
	run(1.0, {"manual": 1.0})
	check(st() == MANUAL, "manual holds, state %d" % st())
	run(1.0)
	check(st() == GROUND, "manual release")
	reset(Vector3(Fixture.QP_X, 0, -8))
	until(func() -> bool: return st() == AIR, 4.0, {"fwd": 1.0})
	run(0.1)
	run(0.05, {"grab": 1.0})
	until(func() -> bool: return st() != AIR, 3.0)
	run(0.05, {"manual": 1.0})
	check((tricks().call("line") as String).contains("Melon") and (tricks().call("line") as String).contains("Revert"), "revert keeps combo: %s" % tricks().call("line"))


## The calls main.gd makes: setup / reveal / follow, input lockout, camera snap on teleport.
func t_main_api() -> void:
	reset(Vector3(0, 0, 60))
	rig.call("setup", s)
	run(1.5, {"fwd": 1.0})
	run(0.2, {"fwd": 1.0, "ollie": 1.0})
	s.call("set_input_enabled", false)
	run(DT * 3, {"fwd": 1.0})
	check(st() == GROUND, "disabling input while crouched does not pop")
	run(3.0, {"fwd": 1.0, "ollie": 1.0})
	check(st() == GROUND and spd() < 0.05 and float(s.get("crouch")) == 0.0, "coasts to a stop and idles (%.2f)" % spd())
	s.call("set_input_enabled", true)
	var cam: Camera3D = rig.get("camera")
	rig.call("reveal", s, 4.2, 1.5, 0.12)
	rig.call("_process", DT)
	var d := Vector2(cam.global_position.x - pos().x, cam.global_position.z - pos().z).length()
	check(absf(d - 4.2) < 0.05, "reveal orbits at 4.2 m (%.2f)" % d)
	s.call("teleport", Vector3(3, 0, 58), Vector3.RIGHT)
	rig.call("follow")
	rig.call("_process", DT)
	var rel := cam.global_position - pos()
	check(rel.x < -2.8 and absf(rel.z) < 0.2, "follow snaps behind the skater (%s)" % str(rel))
	s.call("teleport", Vector3(5, 0, 58), Vector3.LEFT)
	rig.call("_process", DT)
	check((cam.global_position - pos()).x > 2.8, "teleport snaps the camera (%s)" % str(cam.global_position - pos()))


## On the ground the rider fills at least 28% of the screen height, flat out included.
func t_framing() -> void:
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	g.set("special", 1.0)
	var cam: Camera3D = rig.get("camera")
	var smallest := 1.0
	input({"fwd": 1.0, "boost": 1.0})
	s.set_physics_process(true)
	for i in 480:
		await physics_frame
		rig.call("_process", DT)
		var depth := (pos() + Vector3.UP * 0.9 - cam.global_position).dot(-cam.global_basis.z)
		smallest = minf(smallest, 1.75 / (2.0 * depth * tan(deg_to_rad(cam.fov) * 0.5)))
	s.set_physics_process(false)
	check(spd() > 14.0, "boosting (%.1f)" % spd())
	check(smallest >= 0.32, "standing rider never under 32%% of screen height (%.1f%%)" % (smallest * 100.0))
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	await _camera_run(1.0)
	var out := func() -> float: return Vector2(cam.global_position.x - pos().x, cam.global_position.z - pos().z).length()
	var share := 1.75 / (2.0 * float(out.call()) * tan(deg_to_rad(cam.fov) * 0.5))
	check(share > 0.38, "and about two fifths standing still (%.1f%%)" % (share * 100.0))
	var calm: float = out.call()
	s.call("launch", Vector3(0, 13, 0))
	await _camera_run(0.75)
	check(float(out.call()) > calm + 0.6, "air opens the shot (%.2f -> %.2f)" % [calm, out.call()])
	# a gap launch: big in frame all the way, closer still once a grab starts
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	s.set("velocity", Vector3(0, 0, -16))
	await _camera_run(0.3, {"fwd": 1.0})
	s.call("launch", Vector3(0, 13, -16))
	s.set("wide_shot", true)
	var least := [1.0, 1.0]
	var size := func() -> float: return 1.75 / (2.0 * cam.global_position.distance_to(pos() + Vector3.UP * 0.9) * tan(deg_to_rad(cam.fov) * 0.5))
	for i in 6:
		await _camera_run(0.1)
		least[0] = minf(least[0], size.call())
	for i in 3:
		await _camera_run(0.12, {"grab": 1.0})
	least[1] = size.call()
	check(st() == AIR and least[0] > 0.27, "gap shot keeps him over a quarter of the frame (%.2f)" % least[0])
	check(least[1] > least[0] + 0.04, "and tightens on the grab (%.2f)" % least[1])
	land()


func line() -> String:
	return tricks().call("line")


func t_lose() -> void:
	tricks().call("lose")


func airborne(height := 12.0) -> void:
	reset(Vector3(0, 0, 60))
	s.call("launch", Vector3(0, height, -4))
	run(0.2)


func land() -> void:
	until(func() -> bool: return st() == GROUND or st() == BAIL, 3.0)


func t_scoring() -> void:
	var t := tricks()
	t.call("lose")
	for n in ["Kickflip", "50-50", "50-50", "50-50", "50-50", "50-50"]:
		t.call("add", n, 1000)
	var entries: Array = t.get("entries")
	var decays: Array = entries.map(func(e: Dictionary) -> int: return roundi(float(e.decay) * 100.0))
	check(decays == [100, 100, 60, 35, 15, 15], "decay 100/60/35/15: %s" % str(decays))
	check(int(t.call("multiplier")) == 3, "a repeat stops multiplying after its 2nd use (x%d)" % int(t.call("multiplier")))
	check(entries[0].has_all(["name", "points", "decay", "special"]), "entry fields")
	t.call("lose")
	# the same rail again within 4 s is one trick carried on
	reset(Vector3(0.0, 0, -6))
	s.call("launch", Vector3(0, 3, -9))
	until(func() -> bool: return st() == GRIND, 1.0, {"grind": 1.0})
	ollie(0.1)
	var t2 := until(func() -> bool: return st() == GRIND, 1.5, {"grind": 1.0})
	check(t2 >= 0.0 and line() == "50-50", "back on the same rail continues: %s" % line())


func t_flip_tricks() -> void:
	airborne()
	run(DT * 3, {"flip": 1.0})
	run(0.05)
	run(DT * 3, {"flip": 1.0})
	land()
	check(line() == "Double Kickflip" and st() == GROUND, "double flip: %s" % line())
	airborne()
	run(0.55)
	run(DT * 3, {"flip": 1.0, "left": 1.0})
	land()
	check(line() == "Late Heelflip" and st() == GROUND, "late flip: %s %s" % [line(), s.get("bail_reason")])
	airborne()
	run(0.2, {"grab": 1.0})
	run(DT * 3, {"grab": 1.0, "flip": 1.0})
	check(String(s.get("grab_kind")).ends_with("_tweak"), "tweak pose kind: %s" % s.get("grab_kind"))
	run(0.2, {"grab": 1.0})
	run(0.2)
	land()
	check(line() == "Tweaked Melon" and st() == GROUND, "grab tweak: %s" % line())
	# popped right in front of a bank, still going up when it meets him: no flip, and no fall
	var bank := Node3D.new()
	Fixture._mesh(bank, PackedVector3Array([Vector3(-6, 0, 50), Vector3(6, 0, 50), Vector3(6, 3, 47), Vector3(-6, 0, 50), Vector3(6, 3, 47), Vector3(-6, 3, 47)]))
	root.add_child(bank)
	await physics_frame
	await physics_frame
	for from: float in [51.9, 52.2, 52.6]:
		t_lose()
		reset(Vector3(0, 0, from))
		s.call("launch", Vector3(0, 5.5, -10.8))
		run(0.08)
		var press := pos()
		run(DT * 2, {"flip": 1.0})
		var met := until(func() -> bool: return st() != AIR, 1.0)
		check(met >= 0.0 and met < 0.2 and st() == GROUND and line() == "" and float(s.get("stumble_t")) == 0.0, "a flip cut short by a bank from %s: state %d, line '%s', after %.2f s" % [press, st(), line(), met])
	# dropped straight into it: the bank does not stop him dead
	for v: Vector3 in [Vector3(0, 0, -7.6), Vector3(3, 0, -7), Vector3(-2, 1, -8)]:
		t_lose()
		reset(Vector3(0, 0, 52.4))
		s.call("launch", v + Vector3(0, 4.0, 0))
		until(func() -> bool: return st() != AIR, 1.5)
		run(DT * 3)
		var met := pos()
		check(st() == GROUND and (s.get("velocity") as Vector3).length() > 2.8 and (s.get("velocity") as Vector3).y > 0.0, "a bank met from the air at %s is ridden up: %.1f m/s, %s, %s" % [v, (s.get("velocity") as Vector3).length(), met, s.get("bail_reason")])
	bank.queue_free()
	await physics_frame
	airborne()
	run(DT * 3, {"boost": 1.0, "flip": 1.0, "right": 1.0})
	check(float(s.get("body_varial_t")) > 0.0, "varial runs")
	land()
	check(line() == "Backside Body Varial", "body varial: %s" % line())


func t_manuals() -> void:
	reset(Vector3(0, 0, 60))
	run(1.2, {"fwd": 1.0})
	run(0.4, {"fwd": 1.0, "manual": 1.0})
	check(line() == "Manual" and s.get("manual_kind") == "manual", "manual: %s" % line())
	reset(Vector3(0, 0, 60))
	run(1.2, {"fwd": 1.0})
	run(0.05)
	run(0.3, {"fwd": 1.0, "manual": 1.0})
	check(line() == "Nose Manual" and s.get("manual_kind") == "nose", "tap fwd for a nose manual: %s" % line())


func t_lip() -> void:
	for pick: Array in [["", "Axle Stall"], ["back", "Tail Stall"], ["left", "Rock to Fakie"], ["right", "Disaster"]]:
		reset(Vector3(Fixture.QP_X, 0, -8))
		until(func() -> bool: return pos().y > 1.0, 4.0, {"fwd": 1.0})
		until(func() -> bool: return pos().y > 2.7, 2.0, {"fwd": 1.0, "grind": 1.0})
		var v := {"grind": 1.0, "fwd": 1.0}
		if pick[0] != "":
			v[pick[0]] = 1.0
			v.erase("fwd")
		var on := until(func() -> bool: return st() == GRIND, 2.0, v)
		check(on >= 0.0 and line() == pick[1], "lip trick %s: %s (state %d %s)" % [pick[1], line(), st(), str(pos())])
		run(1.4, v)
		check(st() == GRIND, "%s: the stick that picked it does not tip it (state %d)" % [pick[1], st()])
		run(0.1, {"grind": 1.0})
		check(st() == GRIND and pos().y > 2.9 and spd() < 0.1, "holds on the coping")
		run(DT * 3)
		land()
		run(0.8)
		check(st() == GROUND and pos().y < 0.2, "%s drops back in (%s %s)" % [pick[1], str(pos()), s.get("bail_reason")])


func t_spine_acid() -> void:
	# spine: two transitions back to back at x = 55
	var spine := Node3D.new()
	var tris := PackedVector3Array()
	for side: float in [1.0, -1.0]:
		for i in 16:
			var a := acos(1.0 - 1.3 / 1.5) * i / 16.0
			var b := acos(1.0 - 1.3 / 1.5) * (i + 1) / 16.0
			var run_a := 1.5 * sin(a)
			var run_b := 1.5 * sin(b)
			var top := 1.5 * sin(acos(1.0 - 1.3 / 1.5))
			var za := 30.0 + side * (top - run_a)
			var zb := 30.0 + side * (top - run_b)
			var ya := 1.5 - 1.5 * cos(a)
			var yb := 1.5 - 1.5 * cos(b)
			var quad := PackedVector3Array([Vector3(52, ya, za), Vector3(52, yb, zb), Vector3(58, yb, zb), Vector3(52, ya, za), Vector3(58, yb, zb), Vector3(58, ya, za)])
			if side < 0.0:
				quad.reverse() # mirrored side: keep the faces pointing up
			tris.append_array(quad)
	Fixture._mesh(spine, tris)
	root.add_child(spine)
	await physics_frame
	await physics_frame
	reset(Vector3(55, 0, 42))
	until(func() -> bool: return pos().y > 0.5, 4.0, {"fwd": 1.0})
	run(DT * 2)
	until(func() -> bool: return st() == AIR, 2.0, {"fwd": 1.0})
	land()
	check(line().contains("Spine Transfer") and st() == GROUND, "spine transfer: %s state %d %s %s" % [line(), st(), s.get("bail_reason"), str(pos())])
	run(1.0)
	check(pos().z < 30.0, "comes down the far side (%s)" % str(pos()))
	# acid drop: ollie off a ledge into the same transition
	var ledge := Node3D.new()
	Fixture._box(ledge, Vector3(55, 1.0, 33), Vector3(6, 2, 3))
	root.add_child(ledge)
	await physics_frame
	await physics_frame
	reset(Vector3(55, 2.0, 32.4), Vector3.FORWARD)
	s.set("velocity", Vector3(0, 0, -2.7))
	run(0.2, {"ollie": 1.0})
	run(DT)
	land()
	check(line().contains("Acid Drop") and st() == GROUND, "acid drop: %s state %d %s %s" % [line(), st(), s.get("bail_reason"), str(pos())])
	spine.free()
	ledge.free()


func t_rail_tricks() -> void:
	reset(Vector3(0.0, 0, -6))
	s.call("launch", Vector3(0, 3, -9))
	until(func() -> bool: return st() == GRIND, 1.0, {"grind": 1.0})
	run(0.1, {"right": 1.0, "ollie": 1.0})
	run(DT, {"right": 1.0})
	var on := until(func() -> bool: return st() == GRIND, 2.0, {"right": 1.0})
	check(on >= 0.0 and absf((s.get("rail").call("sample", 0.0) as Vector3).x - 2.6) < 0.1, "rail switch lands the parallel rail (%s)" % str(pos()))
	check(line().contains("Rail Switch"), "rail switch named: %s" % line())
	var post: RefCounted = Fixture.RailScript.new(PackedVector3Array([Vector3(0, 0.9, 70), Vector3(0, 0.9, 70.05)]), "post")
	city.rails.append(post)
	reset(Vector3(0, 0, 71.5))
	s.call("launch", Vector3(0, 3, -3))
	var spun := until(func() -> bool: return st() == GRIND, 1.5, {"grind": 1.0})
	var h: Vector3 = s.get("heading")
	run(0.2)
	check(spun >= 0.0 and line() == "Natas Spin" and h.angle_to(s.get("heading")) > 0.8, "natas spin on a post: %s" % line())
	ollie(0.1)
	check(st() == AIR, "pops off the post")
	# Grind held all the way through the spin and the hop off: one catch, then the ground.
	reset(Vector3(0, 0, 71.5))
	s.call("launch", Vector3(0, 3, -3))
	until(func() -> bool: return st() == GRIND, 1.5, {"grind": 1.0})
	var left := until(func() -> bool: return st() != GRIND, 4.0, {"grind": 1.0})
	check(left >= 0.0 and st() == AIR, "the spin times out into a hop")
	# drop it back down over the same post
	s.global_position = Vector3(0, 1.4, 70)
	s.set("velocity", Vector3(0, -0.5, -0.5))
	var again := until(func() -> bool: return st() != AIR, 2.0, {"grind": 1.0})
	check(again >= 0.0 and st() != GRIND, "no re-catch before landing (state %d)" % st())
	until(func() -> bool: return st() == GROUND, 3.0)
	reset(Vector3(0, 0, 71.5))
	s.call("launch", Vector3(0, 3, -3))
	check(until(func() -> bool: return st() == GRIND, 1.5, {"grind": 1.0}) >= 0.0, "catches it again after touching down")
	ollie(0.1)
	city.rails.erase(post)


## A lamp post is slipped around; a wall is not.
func t_posts() -> void:
	var n := Node3D.new()
	Fixture._box(n, Vector3(0.05, 1.2, 70), Vector3(0.3, 2.4, 0.3))
	root.add_child(n)
	await physics_frame
	await physics_frame
	reset(Vector3(0, 0, 76))
	s.set("velocity", Vector3(0, 0, -9))
	run(1.0, {"fwd": 1.0})
	check(st() == GROUND and pos().z < 69.6 and spd() > 6.0, "round the post (%s %.1f)" % [str(pos()), spd()])
	n.free()


func t_flow() -> void:
	reset(Vector3(0, 0, 90))
	check(int(s.get("flow")) == 0, "starts cold")
	for i in 3:
		s.call("launch", Vector3(0, 6, -6))
		run(0.1)
		run(DT * 3, {"flip": 1.0})
		land()
	check(int(s.get("flow")) == 1, "three clean tricks make Flow 1 (%d)" % int(s.get("flow")))
	run(4.0, {"fwd": 1.0})
	check(spd() > 9.3 and spd() < 9.6, "5%% faster (%.2f)" % spd())
	s.call("force_bail", "test")
	check(int(s.get("flow")) == 0, "bail loses Flow")


func t_camera() -> void:
	var crowd_script := GDScript.new()
	crowd_script.source_code = "extends Node3D\nvar actors: Array = []\n"
	crowd_script.reload()
	var foe_script := GDScript.new()
	foe_script.source_code = "extends Node3D\nvar kind := \"thug\"\nvar hp := 40.0\n"
	foe_script.reload()
	var crowd: Node3D = crowd_script.new()
	crowd.add_to_group("crowd")
	root.add_child(crowd)
	reset(Vector3(0, 0, 90))
	rig.call("setup", s)
	var cam: Camera3D = rig.get("camera")
	var settle := func() -> Vector3:
		s.reset_physics_interpolation()
		for i in 240:
			await physics_frame
			rig.call("_process", DT)
		return cam.global_position - pos()
	var calm: Vector3 = await settle.call()
	var near: Array = []
	var add_foe := func(offset: Vector3) -> Node3D:
		var foe: Node3D = foe_script.new()
		crowd.add_child(foe)
		foe.global_position = pos() + offset
		near.append(foe)
		crowd.set("actors", near)
		return foe
	add_foe.call(Vector3(4, 0, -6))
	var one: Vector3 = await settle.call()
	check(one.distance_to(calm) < 0.05, "one straggler is not a fight")
	add_foe.call(Vector3(6, 0, -7))
	# Combat's HUD arrow list must not be mistaken for the roster
	var combat_script := GDScript.new()
	combat_script.source_code = "extends Node\nvar threats: Array[Dictionary] = []\n"
	combat_script.reload()
	var combat: Node = combat_script.new()
	combat.add_to_group("combat")
	root.add_child(combat)
	var fight: Vector3 = await settle.call()
	# (since wave 6 the lens looks for its own side of a fight: what counts is who is in the picture, how big he is, and that it does not swing for nothing)
	var share := absf(cam.unproject_position(pos()).y - cam.unproject_position(pos() + Vector3.UP * 1.75).y) / cam.get_viewport().get_visible_rect().size.y
	check(Vector2(fight.x, fight.z).length() > Vector2(calm.x, calm.z).length() + 0.5 and share > 0.18, "a fight is filmed from further off, he keeps his size (%.2f m, %.2f of the height)" % [Vector2(fight.x, fight.z).length(), share])
	for foe: Node3D in near:
		check(not cam.is_position_behind(foe.global_position) and cam.get_viewport().get_visible_rect().has_point(cam.unproject_position(foe.global_position + Vector3.UP)), "each of the pack is in the picture (%s)" % str((foe.global_position - pos()).snappedf(0.1)))
	check(absf(atan2(fight.x, fight.z)) < 0.63, "and the lens turned no more than 35 degrees for it (%.0f)" % rad_to_deg(atan2(fight.x, fight.z)))
	for foe: Node3D in near:
		foe.global_position = pos() + Vector3(1, 0, 8)
	await settle.call()
	var rect := cam.get_viewport().get_visible_rect()
	var on_screen := func(at: Vector3) -> bool: return not cam.is_position_behind(at) and rect.has_point(cam.unproject_position(at))
	var nearest: Vector3 = (near[0] as Node3D).global_position
	check(on_screen.call(nearest + Vector3.UP) and on_screen.call(pos() + Vector3.UP), "an attacker behind is brought on screen with the hero")
	# a wall at the rider's back must not bring the lens into their neck
	var wall := Node3D.new()
	Fixture._box(wall, Vector3(0, 2.0, 91.2), Vector3(12, 4, 0.4))
	root.add_child(wall)
	for foe: Node3D in near:
		foe.global_position = pos() + Vector3(1, 0, -7)
	await settle.call()
	var range_m := cam.global_position.distance_to(pos() + Vector3.UP)
	check(range_m >= 3.39, "fight camera never closer than 3.4 m (%.2f)" % range_m)
	check(on_screen.call(pos() + Vector3.UP) and on_screen.call((near[0] as Node3D).global_position + Vector3.UP), "both on screen against the wall (cam %s hero %s foe %s fov %.0f)" % [str((cam.global_position - pos()).snappedf(0.1)), str(cam.unproject_position(pos() + Vector3.UP).snappedf(1)), str(cam.unproject_position((near[0] as Node3D).global_position + Vector3.UP).snappedf(1)), cam.fov])
	wall.free()
	# boss: rider low in frame, the boss's upper body above
	for foe: Node3D in near:
		foe.free()
	near.clear()
	crowd.set("actors", near)
	var boss: Node3D = add_foe.call(Vector3(0, 0, -12))
	boss.set("kind", "boss")
	await settle.call()
	var feet: Vector2 = cam.unproject_position(pos() + Vector3.UP * 0.9)
	var head: Vector2 = cam.unproject_position(boss.global_position + Vector3.UP * 1.8)
	var h := cam.get_viewport().get_visible_rect().size.y
	var top: Vector2 = cam.unproject_position(boss.global_position + Vector3.UP * 2.4)
	check(feet.y / h > 0.66 and feet.y < h and top.y / h > 0.06 and head.y < feet.y, "boss framing: rider low (%.2f), boss top at %.2f" % [feet.y / h, top.y / h])
	combat.free()
	g.set("state", "title")
	crowd.free()
	reset(Vector3(0, 0, 90))
	check(rig.call("action_shot", s) == false, "no side angle when the landing is not ahead in time")
	s.call("launch", Vector3(0, 9, -5))
	check(rig.call("action_shot", s) == true, "side angle over a safe flat landing")
	check(float(rig.get("_action_t")) <= 0.9, "no longer than 0.9 s")
	land()
	rig.call("_process", DT)
	check(float(rig.get("_action_t")) == 0.0, "ends on touchdown")


func _camera_run(seconds: float, v: Dictionary = {}) -> void:
	input(v)
	s.set_physics_process(true)
	for i in int(seconds / DT):
		await physics_frame
		rig.call("_process", DT)
	s.set_physics_process(false)


func t_grind_camera() -> void:
	var cam: Camera3D = rig.get("camera")
	reset(Vector3(2.6, 0, -6))
	rig.call("follow")
	await _camera_run(0.1)
	s.call("launch", Vector3(0, 3, -9))
	await _camera_run(0.9, {"grind": 1.0})
	check(st() == GRIND, "grinding")
	var rel := cam.global_position - pos()
	check(absf(rel.y - 1.0) < 0.15 and Vector2(rel.x, rel.z).length() < 2.3, "first second: low and close (%.2f up, %.2f out)" % [rel.y, Vector2(rel.x, rel.z).length()])
	var off := rad_to_deg(atan2(absf(rel.x), absf(rel.z)))
	check(off > 20.0 and off < 33.0, "%.0f degrees off axis" % off)
	await _camera_run(1.2)
	rel = cam.global_position - pos()
	check(rel.y > 1.15 and Vector2(rel.x, rel.z).length() < 2.5, "then rises, still close to his feet (%.2f %.2f)" % [rel.y, Vector2(rel.x, rel.z).length()])
	reset(Vector3(0, 0, 90))
	g.get("settings")["camera_distance"] = 1.3
	rig.call("follow")
	await _camera_run(1.0)
	rel = cam.global_position - pos()
	check(absf(Vector2(rel.x, rel.z).length() - 3.0 * 1.3) < 0.15, "camera_distance scales the chase (%.2f)" % Vector2(rel.x, rel.z).length())
	g.get("settings").erase("camera_distance")


func t_moment() -> void:
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	g.set("state", "play")
	var juice: Node = root.get_node("Juice")
	g.call("bank", 4000, "small")
	check(float(rig.get("_moment")) == 0.0, "small banks pass quietly")
	g.call("bank", 12000, "big")
	check(float(rig.get("_moment")) == 0.8 and absf(float(juice.get("_slow_target")) - 0.6) < 0.01, "10k bank: 0.8 s at 0.6x")
	rig.call("_process", DT)
	input({"right": 1.0})
	for i in 12:
		s.call("step", DT)
		rig.call("_process", DT)
	check(float(rig.get("_moment")) == 0.0 and float(juice.get("_slow_target")) == 1.0, "steering skips it")
	input({})
	s.call("step", DT)
	g.call("bank", 12000, "big")
	for i in 400:
		rig.call("_process", DT)
	check(float(rig.get("_moment")) == 0.0 and float(juice.get("_slow_target")) == 1.0, "ends by itself")
	g.call("bank", 12000, "big")
	s.call("teleport", Vector3(0, 0, 80), Vector3.FORWARD)
	rig.call("snap")
	check(float(juice.get("_slow_target")) == 1.0, "a teleport restores time")
	g.set("state", "title")
	Engine.time_scale = 1.0


## A statue-sized prop between lens and rider: step round it, do not zoom through.
func t_props() -> void:
	var cam: Camera3D = rig.get("camera")
	var prop := Node3D.new()
	Fixture._box(prop, Vector3(0, 2.0, 92), Vector3(1.0, 4.0, 0.3))
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	await _camera_run(0.3)
	root.add_child(prop)
	await _camera_run(1.2)
	var rel := cam.global_position - pos()
	check(absf(rel.x) > 0.8 and Vector2(rel.x, rel.z).length() > 2.6, "slides sideways round a prop without zooming (%s)" % str(rel.snappedf(0.01)))
	prop.free()
	# a visual-only set piece (no collider) in the "occluders" group counts too
	var sign_post := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 4.0, 0.3)
	sign_post.mesh = mesh
	sign_post.add_to_group("occluders")
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	rig.set("_props_city", null)
	rig.get("_props").clear()
	root.add_child(sign_post)
	sign_post.global_position = Vector3(0, 2.0, 92)
	await _camera_run(1.2)
	rel = cam.global_position - pos()
	check(absf(rel.x) > 0.8, "slides round a prop that has no collider (%s)" % str(rel.snappedf(0.01)))
	sign_post.free()
	rig.get("_props").clear()


## No grind close-up with hostiles about.
func t_company() -> void:
	var cam: Camera3D = rig.get("camera")
	var script := GDScript.new()
	script.source_code = "extends Node3D\nvar kind := \"thug\"\nvar hostile := true\nvar alive := true\n"
	script.reload()
	var foe: Node3D = script.new()
	foe.add_to_group("npcs")
	root.add_child(foe)
	foe.global_position = Vector3(2.6, 0, -16)
	reset(Vector3(2.6, 0, -6))
	rig.call("follow")
	await _camera_run(0.3)
	s.call("launch", Vector3(0, 3, -9))
	await _camera_run(0.8, {"grind": 1.0})
	var rel := cam.global_position - pos()
	check(st() == GRIND and rel.y > 1.15 and rel.y < 1.7 and Vector2(rel.x, rel.z).length() > 2.4, "no close-up with a hostile near (%.2f up, %.2f out)" % [rel.y, Vector2(rel.x, rel.z).length()])
	foe.free()


func t_bails() -> void:
	var cam_was: Camera3D = g.get("camera")
	g.set("camera", null)
	# beside the wall: eased clear of it, still sliding along
	reset(Vector3(Fixture.WALL_X - 0.35, 0, 0), Vector3.FORWARD)
	s.set("velocity", Vector3(1.5, 0, -7))
	s.call("force_bail", "test")
	run(0.35)
	check(pos().x <= Fixture.WALL_X - 0.68, "tumbling body kept 0.7 m off the wall (%.2f)" % (Fixture.WALL_X - pos().x))
	check(pos().z < -1.0, "and slides along it (%.2f)" % pos().z)
	var up := until(func() -> bool: return st() == GROUND, 2.0)
	check(up >= 0.0 and up + 0.35 < 1.54 and up + 0.35 > 1.4, "up in 1.5 s, long enough for the fall to be seen (%.2f)" % (up + 0.35))
	# a direction held while getting up is where he goes, at once
	reset(Vector3(0, 0, 60), Vector3.FORWARD)
	s.set("velocity", Vector3(0, 0, -6))
	s.call("force_bail", "test")
	run(0.3)
	run(DT, {"fwd": 1.0, "right": 1.0})
	check((s.get("heading") as Vector3).x > 0.5, "new direction applies immediately (%s)" % str(s.get("heading")))
	until(func() -> bool: return st() == GROUND, 2.0, {"fwd": 1.0})
	check(vel_x() > 2.0, "and sets off that way (%.1f)" % vel_x())
	g.set("camera", cam_was)


func vel_x() -> float:
	return (s.get("velocity") as Vector3).x


func flat_angle(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))


func t_weight() -> void:
	reset(Vector3(0, 0, 90))
	run(2.0, {"fwd": 1.0})
	var h: Vector3 = s.get("heading")
	run(DT, {"fwd": 1.0, "right": 1.0})
	check(absf(flat_angle(h, s.get("heading"))) > 0.001 and float(s.get("turn_input")) > 0.2, "the board answers on the first tick")
	run(0.5, {"fwd": 1.0, "right": 1.0})
	var lag := absf(flat_angle(s.get("velocity"), s.get("heading")))
	var before: Vector3 = s.get("heading")
	run(0.1, {"fwd": 1.0, "right": 1.0})
	var rate := absf(flat_angle(before, s.get("heading"))) / 0.1
	var late := lag / maxf(rate, 0.01)
	check(late > 0.04 and late < 0.11, "velocity trails the board by 60-90 ms (%.0f ms)" % (late * 1000.0))
	check(float(s.get("carve_g")) > 0.8, "carve load in g (%.2f)" % float(s.get("carve_g")))
	# powerslide: board across the travel line, then recovers
	var v0 := spd()
	run(0.3, {"back": 1.0, "left": 1.0})
	var slid := float(s.get("slide_angle"))
	var nose := -s.global_basis.z
	check(absf(slid) > 0.7 and absf(flat_angle(s.get("velocity"), nose)) > 0.6 and spd() < v0, "powerslide: board %.0f deg across the line" % rad_to_deg(slid))
	run(0.5, {"fwd": 1.0})
	check(absf(float(s.get("slide_angle"))) < 0.02, "slide recovers")
	# all the way down: bites harder once across, stops side on, and stands there
	reset(Vector3(0, 0, 90))
	run(2.0, {"fwd": 1.0})
	var rates: Array[float] = []
	for bite: Array in [[0.0, 0.03], [0.17, 0.05]]:
		run(bite[0], {"back": 1.0})
		var was := spd()
		run(bite[1], {"back": 1.0, "left": 1.0} if rates.is_empty() else {"back": 1.0})
		rates.append((was - spd()) / float(bite[1]))
	check(rates[1] > rates[0] * 1.3, "the slide bites once across (%.1f then %.1f m/s2)" % rates)
	run(1.0, {"back": 1.0})
	check(spd() < 0.5 and absf(float(s.get("slide_angle"))) > 0.35, "stops side on (%.2f m/s, %.0f deg)" % [spd(), rad_to_deg(float(s.get("slide_angle")))])
	run(0.5)
	check(absf(float(s.get("slide_angle"))) < 0.02, "and straightens when let go")
	# a heavy landing swallows speed and hands it back
	reset(Vector3(0, 0, 90))
	s.call("launch", Vector3(0, 9, -9))
	until(func() -> bool: return st() == GROUND, 3.0)
	var dipped := spd()
	check(float(s.get("land_impact")) > 0.5 and dipped < 8.5, "landing dips (%.2f m/s, impact %.2f)" % [dipped, s.get("land_impact")])
	run(0.5)
	check(spd() > 8.6, "and rebounds (%.2f)" % spd())
	check(String(s.get("surface_kind")) == "concrete", "surface %s" % s.get("surface_kind"))
	# pumping a transition gains real speed
	var speeds: Array = []
	for pump: bool in [false, true]:
		reset(Vector3(Fixture.QP_X, 0, -15))
		s.set("velocity", Vector3(0, 0, -7))
		var top := [0.0, false]
		input({"ollie": 1.0} if pump else {})
		for i in int(2.5 / DT):
			s.call("step", DT)
			if pos().y > 0.6:
				top[1] = true
			top[0] = maxf(top[0], pos().y)
			if top[1] and pos().y < 0.05:
				break
		speeds.append([spd(), top[0]])
	check(float(speeds[1][0]) > float(speeds[0][0]) + 1.2, "pumping gains speed (%.1f -> %.1f out of the ramp)" % [speeds[0][0], speeds[1][0]])
	# two frames of squash, then snap
	reset(Vector3(0, 0, 90))
	ollie(DT)
	check(float(s.get("crouch")) == 1.0 and float(s.get("pop_squash")) == 1.0 and st() == AIR, "pop: airborne at once, squashed")
	run(0.1)
	check(float(s.get("crouch")) < 0.4, "then snaps (%.2f)" % float(s.get("crouch")))
	check((s.get("look_target") as Vector3).z < pos().z - 2.0, "eyes down the line")


## A carve: weight first, then the board, then the path. Hard and fast it costs speed and gives part of it back.
## Slowly it is as nimble as ever, or nobody would get through the first minute.
func t_carve() -> void:
	reset(Vector3(0, 0, 90))
	run(0.2)
	s.set("velocity", Vector3(0, 0, -12))
	run(DT)
	check(float(s.get("turn_input")) == 0.0, "rolls straight")
	run(DT, {"right": 1.0})
	check(float(s.get("turn_input")) > 0.05, "the very first tick answers the stick (%.2f)" % s.get("turn_input"))
	var when := {"lean": -1.0, "board": -1.0, "path": -1.0}
	for i in 60:
		run(DT, {"right": 1.0})
		var vel: Vector3 = s.get("velocity")
		for k: Array in [["lean", float(s.get("lean")) > 0.6], ["board", float(s.get("turn_input")) > 0.6], ["path", absf(vel.signed_angle_to(Vector3.FORWARD, Vector3.UP)) > 0.1]]:
			if k[1] and when[k[0]] < 0.0:
				when[k[0]] = (i + 2) * DT
	check(when.lean + 0.02 < when.board and when.board < when.path and when.path < 0.25, "his weight goes over, then the board, then the path (%s)" % str(when))
	# a hard turn flat out
	reset(Vector3(0, 0, 90))
	run(0.2)
	s.set("velocity", Vector3(0, 0, -14))
	run(0.8)
	var plain: float = 14.0 - float(s.get("speed"))
	reset(Vector3(0, 0, 90))
	run(0.2)
	s.set("velocity", Vector3(0, 0, -14))
	run(0.8, {"right": 1.0})
	var least: float = s.get("speed")
	check(float(s.get("carve_load")) > 0.5, "it loads up (%.2f)" % s.get("carve_load"))
	run(0.35)
	var after: float = s.get("speed")
	check(14.0 - least > plain + 1.2 and 14.0 - least < 4.0, "a hard turn costs %.1f m/s" % (14.0 - least))
	check(after > least + 0.5 and after < 14.0 - plain, "and springs him out of it with %.1f of them" % (after - least))
	# a beginner's corner
	for v: float in [3.0, 5.0]:
		reset(Vector3(0, 0, 90))
		run(0.2)
		s.set("velocity", Vector3(0, 0, -v))
		var t := 0.0
		while t < 2.0 and absf((s.get("velocity") as Vector3).signed_angle_to(Vector3.FORWARD, Vector3.UP)) < PI * 0.5:
			run(DT, {"right": 1.0, "fwd": 1.0})
			t += DT
		check(t < 0.75 and float(s.get("speed")) >= v, "at %.0f m/s a corner takes %.2f s and costs nothing (%.1f)" % [v, t, s.get("speed")])


## Nothing jumps: the board swings round after a glancing wall, and a wallride closes on its wall.
func t_glance() -> void:
	reset(Vector3(Fixture.WALL_X - 2.5, 0, 6))
	run(0.1)
	s.set("velocity", Vector3(6, 0, -8))
	s.set("heading", Vector3(6, 0, -8).normalized())
	run(DT * 2)
	var path := 0.0
	var board := 0.0
	for i in 60:
		var h: Vector3 = s.get("heading")
		var b := s.global_basis.z
		run(DT)
		path = maxf(path, rad_to_deg(h.angle_to(s.get("heading"))))
		board = maxf(board, rad_to_deg(b.angle_to(s.global_basis.z)))
	check(st() == GROUND and path > 25.0 and board < 12.0, "a wall turns his path %.0f degrees at once, the board at most %.0f a tick" % [path, board])
	run(0.3)
	check((-s.global_basis.z).angle_to(s.get("heading")) < 0.06, "and it is round in half a second (%.2f)" % (-s.global_basis.z).angle_to(s.get("heading")))
	reset(Vector3(Fixture.WALL_X - 1.0, 0, 6))
	s.call("launch", Vector3(1.0, 5.0, -9.0))
	var most := 0.0
	var rode := false
	for i in 90:
		var was := pos()
		var v: Vector3 = s.get("velocity")
		run(DT, {"grind": 1.0})
		most = maxf(most, was.distance_to(pos()) - maxf(v.length(), (s.get("velocity") as Vector3).length()) * DT)
		rode = rode or st() == 4 # wallride
	check(rode and most < 0.08, "a wallride does not pull him over in one tick (%.2f m)" % most)


## A ledge he rolls up in one tick: the wheels are seen to climb it.
func t_step() -> void:
	var ledge := Node3D.new()
	Fixture._box(ledge, Vector3(0, 0.15, 60), Vector3(6, 0.3, 12))
	root.add_child(ledge)
	await physics_frame
	await physics_frame
	for way: float in [1.0, -1.0]:
		reset(Vector3(0, 0.3 if way < 0.0 else 0.0, 60.0 if way < 0.0 else 70.0))
		s.set("velocity", Vector3(0, 0, -8))
		run(DT)
		var jumped := 0.0
		var seen := 0.0
		for i in 120:
			var was := pos().y
			var shown := was - float(s.get("step_lag"))
			run(DT, {"fwd": 1.0})
			jumped = maxf(jumped, absf(pos().y - was))
			seen = maxf(seen, absf(pos().y - float(s.get("step_lag")) - shown))
		check(seen < 0.09, "%s a ledge: he moves %.2f m in a tick, is seen to move %.2f" % ["up" if way > 0.0 else "off", jumped, seen])
		if way > 0.0:
			check(jumped > 0.2 and pos().y > 0.29, "and he did climb it (%.2f m)" % pos().y)
		check(absf(float(s.get("step_lag"))) < 0.01, "and it is gone soon after (%.3f)" % float(s.get("step_lag")))
	ledge.queue_free()
	await physics_frame
	# coming down on the near rim of a box, a hand too low: up onto it with his speed, not a stop in mid air
	var box := Node3D.new()
	Fixture._box(box, Vector3(0, 0.6, 60), Vector3(6, 1.2, 12))
	root.add_child(box)
	await physics_frame
	await physics_frame
	for high: float in [1.6, 1.7, 1.8, 1.9, 2.0]:
		reset(Vector3(0, high, 67.2))
		s.call("launch", Vector3(0, -1.0, -6.2))
		s.set("_no_land", 0.0)
		var slowest := 9.0
		for i in 60:
			run(DT, {"fwd": 1.0})
			slowest = minf(slowest, -(s.get("velocity") as Vector3).z)
		check(slowest > 3.5 and pos().y > 1.15, "onto a box from %.1f m: never under %.1f m/s, ends at %.2f m" % [high, slowest, pos().y])
	box.queue_free()
	await physics_frame


## Which way the board turns: a quarter into a kickflip the heel edge is down, into a heelflip the toe edge
## is; a shove-it's tail goes to his heels. In switch all of it is the mirror image, doubles are the same way.
func t_flip_sense() -> void:
	for mirrored: bool in [false, true]:
		var toe := Vector3.LEFT if mirrored else Vector3.RIGHT # chest side
		for want: Array in [["", "heel"], ["left", "toe"], ["back", "scoop"], ["fwd", "both"], ["right", "stand"]]:
			reset(Vector3(0, 0, 90))
			s.set("switch_stance", mirrored)
			s.call("launch", Vector3(0, 7, -6))
			run(DT * 2)
			var v := {"flip": 1.0}
			if want[0] != "":
				v[want[0]] = 1.0
			run(DT, v)
			run(DT * 3)
			var axis: Vector3 = s.get("flip_axis")
			var kind: String = s.get("flip_kind")
			var turn := Basis(axis.normalized(), 0.6)
			var toe_up := (turn * toe).y
			var tail := (turn * Vector3.BACK).dot(toe)
			var ok := false
			match want[1]:
				"heel": ok = toe_up > 0.3
				"toe": ok = toe_up < -0.3
				"scoop": ok = tail < -0.3
				"both": ok = toe_up > 0.2 and (tail > 0.2 if mirrored else tail < -0.2) # rolling fakie the scoop goes the other way
				"stand": ok = toe_up > 0.2 and (turn * Vector3.FORWARD).y > 0.2
			check(ok, "%s%s turns the right way (axis %s)" % ["switch " if mirrored else "", kind, str(axis)])
			if want[0] == "":
				run(DT, {"flip": 1.0})
				run(DT)
				check(int(s.get("_flip_turns")) == 2 and s.get("flip_axis") == axis, "and so does the double")
			land()


## One entry of the line, off a flat run at 7 m/s. `script` is a list of [seconds, held].
func trick(script: Array, switched := false) -> String:
	reset(Vector3(0, 0, 90))
	s.set("switch_stance", switched)
	run(0.5, {"fwd": 1.0})
	for step: Array in script:
		run(step[0], step[1])
	until(func() -> bool: return st() == GROUND or st() == BAIL, 3.0)
	var name := line()
	run(0.1)
	return name if st() == GROUND else "bailed: %s" % s.get("bail_reason")


## The tricks that came with the captured clips: told apart by what he already does, never by a new button.
func t_new_tricks() -> void:
	var up := {"ollie": 1.0}
	var tap := {"flip": 1.0}
	var ollie_tap := {"ollie": 1.0, "flip": 1.0}
	for switched: bool in [false, true]:
		var who := "switch" if switched else "regular"
		var front := "right" if switched else "left"
		var heel := "left" if switched else "right"
		for want: Array in [
			["No Comply", [[0.1, up], [0.03, ollie_tap], [0.25, up], [0.1, {}]], true],
			["Boneless", [[0.1, up], [0.03, {"ollie": 1.0, "flip": 1.0, "back": 1.0}], [0.25, up], [0.1, {}]], false],
			["FS Pop Shove-It", [[0.4, up], [0.05, {}], [0.03, {front: 1.0}], [0.03, {"flip": 1.0, "back": 1.0}]], false],
			["FS Pop Shove-It", [[0.4, up], [0.05, {}], [0.09, {front: 1.0}], [0.03, {"flip": 1.0, "back": 1.0}]], false],
			["FS Pop Shove-It", [[0.4, up], [0.05, {}], [0.05, {front: 1.0}], [0.04, {}], [0.03, {"flip": 1.0, "back": 1.0}]], false],
			["Bigspin", [[0.4, up], [0.05, {}], [0.03, {"flip": 1.0, "back": 1.0}], [0.03, {}], [0.2, {heel: 1.0}]], true],
			["FS Bigspin", [[0.4, up], [0.05, {}], [0.2, {front: 1.0}], [0.03, {"flip": 1.0, "back": 1.0}]], true],
			["FS Bigspin", [[0.4, up], [0.05, {}], [0.05, {front: 1.0}], [0.03, {"flip": 1.0, "back": 1.0}], [0.25, {front: 1.0}]], true],
			["360 Shove-It", [[0.4, up], [0.05, {}], [0.03, {"flip": 1.0, "back": 1.0}]], false],
			["Fakie Flip" if switched else "Kickflip", [[0.4, up], [0.05, {}], [0.03, tap]], false],
			["Halfcab Flip" if switched else "180 Kickflip", [[0.4, up], [0.05, {}], [0.03, tap], [0.05, {}], [0.36, {heel: 1.0}]], true],
			["Halfcab Flip" if switched else "180 Kickflip", [[0.4, up], [0.05, {}], [0.03, tap], [0.05, {}], [0.36, {front: 1.0}]], true],
			["Fakie Tre Flip" if switched else "Tre Flip", [[0.4, up], [0.05, {}], [0.03, {"flip": 1.0, "fwd": 1.0}]], false],
			["180 Fakie Tre Flip" if switched else "Big Flip", [[0.4, up], [0.05, {}], [0.03, {"flip": 1.0, "fwd": 1.0}], [0.03, {}], [0.38 if switched else 0.2, {heel: 1.0}]], true],
			["Heelflip", [[0.4, up], [0.05, {}], [0.03, {"flip": 1.0, "left": 1.0}]], false],
			["Hardflip", [[0.4, up], [0.05, {}], [0.03, {"flip": 1.0, "right": 1.0}]], false],
			# pressed a little early it was always a flip off the pop, and still is
			["Fakie Flip" if switched else "Kickflip", [[0.4, up], [0.03, ollie_tap], [0.1, up], [0.05, {}]], false],
		]:
			var got := trick(want[1], switched)
			check(got == want[0], "%s: %s, got %s" % [who, want[0], got])
			check(bool(s.get("switch_stance")) == (switched != want[2]), "%s %s ends up %s" % [who, want[0], "the other way round" if want[2] else "as he was"])
			check(float(s.get("stumble_t")) == 0.0, "%s %s is landed clean" % [who, want[0]])

	# the half turn is always finished, however short the air
	for hold: float in [0.02, 0.15, 0.3, 0.45]:
		var got := trick([[0.02, up], [0.02, ollie_tap], [maxf(hold, 0.16), up], [0.1, {}]])
		check(got == "No Comply", "no comply after %.2f s of crouch: %s" % [hold, got])
	# foot down first, for less than a tenth of a second, and he is off
	reset(Vector3(0, 0, 90))
	run(0.5, {"fwd": 1.0})
	run(0.1, up)
	run(DT * 2, ollie_tap)
	run(0.2, up)
	check(s.get("plant_kind") == "no_comply" and st() == GROUND, "armed while he waits")
	run(DT)
	check(s.get("flip_kind") == "no_comply" and float(s.get("plant_t")) > 0.0 and st() == GROUND, "the foot goes down on the ground")
	var gone := until(func() -> bool: return st() == AIR, 0.3)
	check(gone >= 0.0 and gone < 0.09 and float(s.get("plant_t")) == 0.0, "and he is off %.3f s later" % gone)
	# and nothing hangs over if the board is taken from him
	run(0.05)
	s.call("force_bail", "hit")
	check(s.get("flip_kind") == "" and s.get("plant_kind") == "" and float(s.get("_spin_goal")) == 0.0, "a fall ends it")
	# back is held for a moment before the tap: that is no brake
	reset(Vector3(0, 0, 90))
	run(0.8, {"fwd": 1.0})
	var pace: float = s.get("speed")
	run(0.15, up)
	run(0.26, {"ollie": 1.0, "back": 1.0})
	run(0.03, {"ollie": 1.0, "back": 1.0, "flip": 1.0})
	run(0.2, {"ollie": 1.0, "back": 1.0})
	check(s.get("plant_kind") == "boneless" and float(s.get("speed")) > pace - 0.6 and absf(float(s.get("slide_angle"))) < 0.05, "he rolls into a boneless: %.1f m/s of %.1f, board %.2f across" % [s.get("speed"), pace, s.get("slide_angle")])
	# nor when back comes a moment before ollie
	reset(Vector3(0, 0, 90))
	run(0.8, {"fwd": 1.0})
	run(0.04, {"back": 1.0})
	run(0.26, {"ollie": 1.0, "back": 1.0})
	run(0.03, {"ollie": 1.0, "back": 1.0, "flip": 1.0})
	run(0.2, {"ollie": 1.0, "back": 1.0})
	check(s.get("plant_kind") == "boneless" and float(s.get("speed")) > pace - 1.2 and absf(float(s.get("slide_angle"))) < 0.05, "back first, and still a boneless: %.1f m/s of %.1f, board %.2f across" % [s.get("speed"), pace, s.get("slide_angle")])
	# a trick that becomes another one while it turns says so: the pose and the list go by it
	var said: PackedStringArray = []
	var hear := func(what: String) -> void: said.append(what)
	s.connect("trick_started", hear)
	for late: Array in [["Bigspin", {"flip": 1.0, "back": 1.0}, "right", false], ["Big Flip", {"flip": 1.0, "fwd": 1.0}, "right", false], ["Halfcab Flip", {"flip": 1.0}, "left", true]]:
		said.clear()
		trick([[0.4, up], [0.05, {}], [0.03, late[1]], [0.03, {}], [0.25, {late[2]: 1.0}]], late[3])
		check(said.has(late[0]), "a late spin announces %s (%s)" % [late[0], ", ".join(said)])
	s.disconnect("trick_started", hear)
	reset(Vector3(0, 0, 90))
	run(0.8, {"fwd": 1.0})
	run(1.2, {"ollie": 1.0, "back": 1.0})
	check(float(s.get("speed")) < pace * 0.4, "held on, back is still the brake (%.1f)" % float(s.get("speed")))
	# straight into the next thing
	check(trick([[0.4, up], [0.03, ollie_tap], [0.2, up], [0.12, {}], [0.03, tap]]).begins_with("No Comply + "), "a flip out of a no comply: %s" % line())
	var held := trick([[0.1, up], [0.03, {"ollie": 1.0, "flip": 1.0, "back": 1.0}], [0.3, up], [0.12, {}], [0.2, {"grab": 1.0}]])
	check(held == "Boneless + Melon", "a grab out of a boneless: %s" % held)
	# a no comply's own half turn is no free multiplier, a whole one more is
	trick([[0.1, up], [0.03, ollie_tap], [0.25, up], [0.1, {}]])
	check(int(tricks().call("multiplier")) == 1, "no comply counts once: x%d" % int(tricks().call("multiplier")))
	var book: Object = tricks()
	book.call("lose")
	book.call("add", "Halfcab Flip", 450)
	book.call("spin", 360, 0, true)
	check(line() == "Full Cab Flip", "all the way round: %s" % line())
	book.call("lose")
	for pair: Array in [["Late Fakie Flip", "Kickflip", true], ["FS Bigspin", "360 Shove-It", true], ["Big Flip", "Tre Flip", true], ["No Comply", "Kickflip", false], ["180 Heelflip", "Heelflip", true], ["Halfcab Flip", "Heelflip", false]]:
		check(book.call("counts", pair[0], pair[1]) == pair[2], "%s %s a %s" % [pair[0], "counts as" if pair[2] else "is not", pair[1]])


## The same against real skating: how the board turned in the captured tricks, and in ours. The clips are not in
## the public repo; without them only t_flip_sense stands guard.
func t_flip_capture() -> void:
	if SkateClip.open("res://assets/mocap_skate", "kickflip") == null:
		print("  (no captured clips here: flips checked by geometry only)")
		return
	for want: Array in [["", "kickflip", false], ["left", "nollie_heel", true], ["back", "shove", false], ["front", "fs_shove", false], ["fwd", "tre_flip", false],
			["", "fakie_flip", false], ["fwd", "fakie_tre", false]]:
		var clip := SkateClip.open("res://assets/mocap_skate", want[1])
		if want[2]:
			clip = clip.reversed() # popped off the nose: turned round it is ours
		for switched: bool in [false, true]:
			if (want[0] == "" or want[0] == "fwd") and switched != (want[1] as String).begins_with("fakie"):
				continue # riding switch these two are the fakie ones
			var real := clip.mirrored() if switched else clip
			var from := real.event("flip_start")
			var to := real.event("flip_end")
			var took := _board_turns(func(p: float) -> Basis: return real.board(lerpf(from, to, p)).basis)
			for double: bool in [false, true]:
				reset(Vector3(0, 0, 90))
				s.set("switch_stance", switched)
				s.call("launch", Vector3(0, 9, -6))
				run(DT * 2)
				var v := {"flip": 1.0}
				if want[0] == "front":
					run(DT * 2, {"right" if switched else "left": 1.0})
					v["back"] = 1.0
				elif want[0] != "":
					v[want[0]] = 1.0
				run(DT, v)
				run(DT * 3)
				if double:
					run(DT, {"flip": 1.0})
					run(DT)
				var axis: Vector3 = s.get("flip_axis").normalized()
				var turns: int = s.get("_flip_turns")
				var share: float = s.get("flip_board")
				var ours := _board_turns(func(p: float) -> Basis: return Basis(axis, p * TAU * turns * share))
				var ok := turns == (2 if double else 1)
				var parts := [real.info.flip, real.info.shove] # a board that flips nose high also creeps round: not a shove
				for k in 2:
					ok = ok and (absf(ours[k]) < 0.2 if absf(parts[k]) < 0.25 else signf(ours[k]) == signf(took[k]) and absf(ours[k]) > 0.45)
				check(ok, "%s%s%s turns like the captured %s (flip %+.1f, shove %+.1f; captured %+.1f, %+.1f)" % ["switch " if switched else "", "double " if double else "", s.get("flip_kind"), want[1], ours.x, ours.y, took.x, took.y])
				land()


## Whole turns of a board over 0..1: x about its own nose, y flat round.
func _board_turns(at: Callable) -> Vector2:
	var sum := Vector2.ZERO
	var was: Quaternion = (at.call(0.0) as Basis).get_rotation_quaternion()
	for i in 60:
		var now: Quaternion = (at.call((i + 1) / 60.0) as Basis).get_rotation_quaternion()
		if now.dot(was) < 0.0:
			now = -now
		var own := was.inverse() * now
		var flat := now * was.inverse()
		sum += Vector2(own.get_axis().z * own.get_angle(), flat.get_axis().y * flat.get_angle()) / TAU
		was = now
	return sum


## Ollies are flown faster than the clock, along the very same path: quick down, no hover, and every gap
## still cleared. Heights, lengths and the old times were measured before the change, at 9 m/s.
func t_snap() -> void:
	for was: Array in [[DT, 0.66, 5.35, 0.592], [0.25, 1.30, 7.20, 0.800], [0.6, 2.00, 8.76, 0.975]]:
		reset(Vector3(0, 0, 90))
		run(0.3)
		run(was[0], {"ollie": 1.0})
		s.set("velocity", Vector3(0, 0, -9))
		var from := pos()
		run(DT)
		var top := 0.0
		var ys: Array[float] = []
		while st() == AIR and ys.size() < 300:
			run(DT)
			ys.append(pos().y - from.y)
			top = maxf(top, ys[-1])
		var fall := 0.0
		for i in ys.size():
			if i > ys.find(top) and ys[i] < top * 0.9:
				fall += DT
		var time := (ys.size() + 1) * DT
		check(absf(top - was[1]) < 0.06 and absf(from.distance_to(pos()) - was[2]) < 0.15, "same height and length: %.2f m up, %.2f m along (was %.2f, %.2f)" % [top, from.distance_to(pos()), was[1], was[2]])
		check(time < was[3] * 0.88 and fall < time * 0.3, "but %.2f s in the air (was %.2f), down in %.2f" % [time, was[3], fall])
	check(float(s.get("land_impact")) > 0.6, "and it lands hard (%.2f)" % s.get("land_impact"))
	# and no trick got harder: the last moment to press after the pop of a tapped ollie, as before the change
	for late: Array in [[0.15, "", "kickflip"], [0.1, "fwd", "tre flip"], [0.19, "back", "shove-it"]]:
		reset(Vector3(0, 0, 90))
		run(0.3)
		run(DT, {"ollie": 1.0})
		s.set("velocity", Vector3(0, 0, -9))
		run(DT + float(late[0]))
		var v := {"flip": 1.0}
		if late[1] != "":
			v[late[1]] = 1.0
		run(DT, v)
		var part := 0.0
		while st() == AIR:
			part = maxf(part, s.get("_flip_p"))
			run(DT)
		check(st() == GROUND and part > 0.87 and float(s.get("stumble_t")) == 0.0, "a %s pressed %.2f s after the pop is caught in time (%.2f)" % [late[2], late[0], part])
	# the lens drops with his knees, and is back within half a second
	var cam: Camera3D = rig.get("camera")
	reset(Vector3(0, 0, 90))
	rig.call("setup", s)
	await _camera_run(0.5)
	var calm := cam.global_position.y
	s.call("launch", Vector3(0, 8, 0))
	while st() == AIR:
		await _camera_run(DT)
	var least := 9.0
	for i in 60:
		await _camera_run(DT)
		if i > 8:
			least = minf(least, cam.global_position.y)
	check(least < calm - 0.04 and least > calm - 0.25, "the camera dips on a landing (%.2f m)" % (calm - least))
	check(absf(cam.global_position.y - calm) < 0.06, "and is back at once (%.2f)" % (cam.global_position.y - calm))


func t_weight_air() -> void:
	reset(Vector3(0, 0, 90))
	s.call("launch", Vector3(0, 6, 0))
	var apex_time := 0.0
	var up_t := 0.0
	var down_t := 0.0
	input({})
	for i in 200:
		s.call("step", DT)
		if st() != AIR:
			break
		var vy: float = (s.get("velocity") as Vector3).y
		if absf(vy) < 1.0:
			apex_time += DT
		elif vy > 0.0:
			up_t += DT
		else:
			down_t += DT
	check(apex_time > 2.0 / 17.0 * 1.15, "hang at the top (%.3f s inside 1 m/s)" % apex_time)
	check(down_t < up_t * 0.95, "falls faster than it rose (%.2f up, %.2f down)" % [up_t, down_t])
	reset(Vector3(0, 0, 90))
	s.call("launch", Vector3(0, 12, 0))
	run(0.05)
	run(DT, {"right": 1.0})
	var first := absf(float(s.get("spin_deg")))
	run(0.3, {"right": 1.0})
	var held := absf(float(s.get("spin_deg")))
	run(0.25)
	var after := absf(float(s.get("spin_deg")))
	check(first > 0.0, "spin starts on the first tick")
	check(after - held > 25.0 and after - held < 60.0, "and carries on %.0f deg after release" % (after - held))


func t_highlight() -> void:
	var cam: Camera3D = rig.get("camera")
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	rig.set("_cut_cool", 0.0)
	await _camera_run(0.3)
	s.call("launch", Vector3(0, 12, -6))
	await _camera_run(0.1)
	tricks().call("add", "Test Big", 9000)
	check(rig.call("highlight", s) == true, "8k combo: highlight cut")
	await _camera_run(0.1)
	var rel := cam.global_position - pos()
	check(Vector2(rel.x, rel.z).length() < 3.4 and absf(rel.x) > 2.0 and cam.fov == 62.0, "hard cut to the side (%s)" % str(rel.snappedf(0.1)))
	check(rig.call("highlight", s) == false, "not again within 20 s")
	await _camera_run(0.8)
	check(float(rig.get("_cut_t")) <= 0.0 and cam.fov != 62.0, "and straight back")
	tricks().call("lose")
	# grounded feet stay clear of the combo read-out at any speed
	reset(Vector3(0, 0, 90))
	rig.call("follow")
	g.set("special", 1.0)
	var lowest := [0.0]
	input({"fwd": 1.0, "boost": 1.0})
	s.set_physics_process(true)
	for i in 480:
		await physics_frame
		rig.call("_process", DT)
		if i > 30 and i % 10 == 0:
			var h := cam.get_viewport().get_visible_rect().size.y
			lowest[0] = maxf(lowest[0], cam.unproject_position(pos()).y / h)
	s.set_physics_process(false)
	check(float(lowest[0]) > 0.66 and float(lowest[0]) < 0.83, "rider on the lower third, above the combo text (feet %.2f)" % lowest[0])


func t_combo() -> void:
	var t := tricks()
	t.call("lose")
	g.set("special", 0.0)
	g.set("money", 0)
	t.set("double", false)
	t.call("add", "Kickflip", 300)
	t.call("add", "Kickflip", 300)
	t.call("add", "50-50", 220)
	check(int(t.call("base_points")) == 300 + 180 + 220, "repeat decays to 60%% (%d)" % int(t.call("base_points")))
	check(int(t.call("multiplier")) == 3, "multiplier = tricks")
	t.call("spin", 360, 0)
	check(int(t.call("multiplier")) == 5 and (t.call("line") as String) == "360 Kickflip + Kickflip + 50-50", "spin prefix: %s" % t.call("line"))
	t.call("tick", 0.5, false)
	check(t.call("active") == true, "grace holds")
	t.call("tick", 0.3, false)
	check(t.call("active") == false and int(g.get("money")) == 105, "banks total, money %d" % int(g.get("money")))
	# riding well pays: 3 % up to 10,000 points, and a monster combo still more than a big one
	var paid: Array[int] = []
	for points: int in [100, 1000, 10000, 60000]:
		var before: int = g.get("money")
		t.call("add", "Test %d" % points, points)
		var sum: int = t.call("total")
		t.call("bank")
		paid.append(int(g.get("money")) - before)
		check(paid[-1] == int(g.call("combo_cash", sum)), "a combo of %d pays $%d" % [sum, paid[-1]])
	check(paid[0] > 0 and paid[1] >= paid[0] * 9 and paid[2] >= 300 and paid[3] > paid[2] * 1.5, "bigger combos pay more (%s)" % str(paid))
	t.call("add", "Kickflip", 300)
	t.call("lose")
	check(not t.call("active"), "bail loses combo")


## Overclock and a finisher overlap: whichever ends first, the other keeps its pace.
func t_slow_names() -> void:
	var juice: Node = root.get_node("Juice")
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	combat.set_process(false)
	for overclock_first: bool in [true, false]:
		reset(Vector3(0, 0, 60))
		g.set("special", 1.0)
		run(DT * 2, {"overclock": 1.0})
		check(is_equal_approx(juice.get("_slow_target"), 0.45), "Overclock runs at 0.45")
		combat.call("slowmo", 0.22, 5.0 if overclock_first else 0.05)
		check(is_equal_approx(juice.get("_slow_target"), 0.22), "a finisher inside it at 0.22")
		if overclock_first:
			g.set("special", 0.0)
			run(DT * 2)
			check(s.get("overclock") == false and is_equal_approx(juice.get("_slow_target"), 0.22), "Overclock runs out, the finisher keeps its speed (%.2f)" % juice.get("_slow_target"))
			juice.call("set_slow", 1.0, "combat")
			(combat.get("_slows") as Dictionary).clear()
		else:
			await create_timer(0.1, true, false, true).timeout
			check(s.get("overclock") == true and is_equal_approx(juice.get("_slow_target"), 0.45), "the finisher ends, Overclock keeps its own (%.2f)" % juice.get("_slow_target"))
			s.call("_end_overclock")
		check(is_equal_approx(juice.get("_slow_target"), 1.0), "then full speed (%.2f)" % juice.get("_slow_target"))
	combat.free()


## Everything the shop sells changes a number he can feel, at every level.
func t_upgrades() -> void:
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	var feel := {
		"pop": func() -> float: # metres up from a tapped ollie
			reset(Vector3(0, 0, 60))
			ollie(DT)
			var top := 0.0
			while st() == AIR:
				run(DT)
				top = maxf(top, pos().y)
			return top,
		"speed": func() -> float: # m/s at best in four seconds of pushing
			reset(Vector3(0, 0, 90))
			var best := 0.0
			for i in 480:
				run(DT, {"fwd": 1.0})
				best = maxf(best, s.get("speed"))
			return best,
		"balance": func() -> float: # seconds until a leaning manual tips over
			reset(Vector3(0, 0, 60))
			(s.get("_rng") as RandomNumberGenerator).seed = 7
			s.set("balance", 0.2)
			s.set("_balance_vel", 0.0)
			var ticks := 0
			while ticks < 4000 and not s.call("_balance", DT, 0.0, 6.0):
				ticks += 1
			return ticks * DT,
		"armor": func() -> float: # hits of 10 he can take
			g.set("hp", 100.0)
			g.set("state", "play")
			g.call("damage_player", 10.0)
			return 100.0 / maxf(0.01, 100.0 - float(g.get("hp"))),
		"blaster": func() -> float: # coins in the blaster
			combat.call("_process", 0.0)
			return combat.get("max_ammo"),
		"overclock": func() -> float: # seconds of one full meter
			reset(Vector3(0, 0, 60))
			g.set("special", 1.0)
			run(DT, {"overclock": 1.0})
			var ticks := 0
			while s.get("overclock") and ticks < 6000:
				run(DT)
				ticks += 1
			return ticks * DT / Engine.time_scale,
	}
	var bought: Dictionary = g.get("upgrades")
	for id: String in bought:
		check(feel.has(id), "the %s upgrade has a check here" % id)
		if not feel.has(id):
			continue
		var was: int = bought[id]
		var got: Array[float] = []
		for level in 6:
			bought[id] = level
			got.append(snappedf(feel[id].call(), 0.01))
		bought[id] = was
		var rising := true
		for i in 5:
			rising = rising and got[i + 1] > got[i]
		check(rising, "%s: every level does something (%s)" % [id, str(got)])
		if id == "overclock":
			check(absf(got[0] - 5.0) < 0.3 and absf(got[5] - 10.0) < 0.5, "a full Overclock is 5 s, and 10 s with the whole core (%.1f, %.1f)" % [got[0], got[5]])
	g.set("hp", g.get("max_hp"))
	combat.free()
	g.set("state", "title")
	reset(Vector3(0, 0, 60))


func t_overclock() -> void:
	reset(Vector3(0, 0, 60))
	run(0.1)
	g.set("special", 1.0)
	run(DT * 2, {"overclock": 1.0})
	check(s.get("overclock") == true, "overclock on")
	run(6.0)
	check(s.get("overclock") == false and float(g.get("special")) <= 0.0, "drains and ends")
	# nothing but tricks, a good player's worth and an absurd amount: about 6 to 8 s, never endless
	for rate: float in [300.0, 700.0, 5000.0]:
		reset(Vector3(0, 0, 60))
		g.set("special", 1.0)
		Engine.time_scale = 0.45
		run(DT * 2, {"overclock": 1.0})
		input({})
		var ticks := 0
		while s.get("overclock") and ticks < 3000:
			ticks += 1
			if ticks % 27 == 0: # twice a second on the clock on the wall
				tricks().call("add", "T%d" % ticks, int(rate * 0.5))
				if rate > 500.0:
					g.call("add_special", 0.08) # a takedown on top
			s.call("step", DT)
		Engine.time_scale = 1.0
		var seconds := ticks * DT / 0.45
		check(seconds > (5.9 if rate > 500.0 else 5.0) and seconds < 8.0, "Overclock lasts %.1f s at %.0f points a second" % [seconds, rate])
		tricks().call("lose")


func t_fuzz() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var actions: PackedStringArray = s.get_script().get_script_constant_map()["ACTIONS"]
	seen_states.clear()
	var spots: Array[Vector3] = [Vector3(0, 0, 3), Vector3(Fixture.QP_X, 0, -10), Vector3(20, 0, -3), Vector3(Fixture.WALL_X - 4.0, 0, 0)]
	reset(spots[0])
	var v := {}
	var bad_nan := 0
	var lowest := 99.0
	var facings: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3(0.5, 0, -0.86)]
	for i in int(60.0 / DT):
		if i % 600 == 0:
			var k := (i / 600) % spots.size()
			s.call("teleport", spots[k], facings[k])
		if i % 24 == 0:
			v = {}
			for a in actions:
				var chance := 0.75 if a == "fwd" else 0.18
				if a == "respawn":
					chance = 0.005
				elif a == "back":
					chance = 0.07
				if rng.randf() < chance:
					v[a] = 1.0
			if i % 1800 == 0:
				g.set("special", 1.0)
		input(v)
		s.call("step", DT)
		seen_states[st()] = true
		if not (pos().is_finite() and (s.get("velocity") as Vector3).is_finite() and (s.get("heading") as Vector3).is_finite() and (s.get("up_normal") as Vector3).is_finite()):
			bad_nan += 1
		lowest = minf(lowest, pos().y)
		if i % 4 == 0:
			rig.call("_process", DT * 4)
			if not (rig.get("camera") as Camera3D).global_transform.is_finite():
				bad_nan += 1
	check(bad_nan == 0, "no NaN in 60 s of fuzzing (%d)" % bad_nan)
	check(lowest > -0.15, "never falls through the floor (lowest %.2f)" % lowest)
	check(seen_states.size() >= 4, "fuzz visits states: %s" % str(seen_states.keys()))
	print("  fuzz states %s lowest %.3f" % [str(seen_states.keys()), lowest])
