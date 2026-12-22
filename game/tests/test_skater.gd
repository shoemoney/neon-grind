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

	for test: Callable in [t_speed, t_ollie, t_kickflip, t_grind, t_vert, t_spin, t_wall, t_stairs_and_bank, t_bad_landing, t_manual_revert, t_main_api, t_framing, t_combo, t_overclock, t_fuzz]:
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
	check(not tricks().call("active") and int(g.get("money")) == money + 3, "combo banks after grace, money +3")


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
	run(0.6, {"fwd": 1.0})
	check(st() == BAIL, "fast head-on bails")
	reset(Vector3(Fixture.WALL_X - 2.0, 0, 0), Vector3.RIGHT)
	run(3.0, {"fwd": 1.0})
	check(st() == GROUND and spd() > 1.0, "slow head-on never sticks (%.2f, %d)" % [spd(), st()])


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
	run(0.3)
	run(0.22, {"right": 1.0})
	var t := until(func() -> bool: return st() != AIR, 2.0)
	check(t >= 0.0 and st() == BAIL, "sideways landing bails")
	var back := until(func() -> bool: return st() == GROUND, 2.5)
	check(back >= 0.0, "recovers to GROUND within 2.5 s")
	check((s.get("up_normal") as Vector3).y > 0.99, "upright")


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
	check(rel.x < -3.4 and absf(rel.z) < 0.2, "follow snaps behind the skater (%s)" % str(rel))
	s.call("teleport", Vector3(5, 0, 58), Vector3.LEFT)
	rig.call("_process", DT)
	check((cam.global_position - pos()).x > 3.4, "teleport snaps the camera (%s)" % str(cam.global_position - pos()))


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
	check(smallest >= 0.28, "rider never under 28%% of screen height (%.1f%%)" % (smallest * 100.0))


func t_combo() -> void:
	var t := tricks()
	t.call("lose")
	g.set("special", 0.0)
	g.set("money", 0)
	t.set("double", false)
	t.call("add", "Kickflip", 300)
	t.call("add", "Kickflip", 300)
	t.call("add", "50-50", 220)
	check(int(t.call("base_points")) == 300 + 225 + 220, "repeat decays to 75%% (%d)" % int(t.call("base_points")))
	check(int(t.call("multiplier")) == 3, "multiplier = tricks")
	t.call("spin", 360, 0)
	check(int(t.call("multiplier")) == 5 and (t.call("line") as String) == "360 Kickflip + Kickflip + 50-50", "spin prefix: %s" % t.call("line"))
	t.call("tick", 0.5, false)
	check(t.call("active") == true, "grace holds")
	t.call("tick", 0.3, false)
	check(t.call("active") == false and int(g.get("money")) == 745 * 5 / 100, "banks total, money %d" % int(g.get("money")))
	t.call("add", "Kickflip", 300)
	t.call("lose")
	check(not t.call("active"), "bail loses combo")


func t_overclock() -> void:
	reset(Vector3(0, 0, 60))
	run(0.1)
	g.set("special", 1.0)
	run(DT * 2, {"overclock": 1.0})
	check(s.get("overclock") == true, "overclock on")
	run(6.0)
	check(s.get("overclock") == false and float(g.get("special")) <= 0.0, "drains and ends")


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
