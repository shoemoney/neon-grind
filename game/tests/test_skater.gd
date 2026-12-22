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

	for test: Callable in [t_speed, t_ollie, t_kickflip, t_grind, t_vert, t_spin, t_wall, t_stairs_and_bank, t_bad_landing, t_manual_revert, t_main_api, t_framing, t_scoring, t_flip_tricks, t_manuals, t_lip, t_spine_acid, t_rail_tricks, t_posts, t_flow, t_camera, t_grind_camera, t_company, t_bails, t_weight, t_weight_air, t_highlight, t_moment, t_props, t_combo, t_overclock, t_fuzz]:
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


func line() -> String:
	return tricks().call("line")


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
		run(0.5, {"grind": 1.0})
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
	var yaw := atan2(fight.x, fight.z)
	check(absf(Vector2(fight.x, fight.z).length() - 4.6) < 0.1 and absf((fight.y - calm.y) - 0.3) < 0.1, "fight pulls to 4.6 m and up 0.3 (%.2f %.2f)" % [Vector2(fight.x, fight.z).length(), fight.y - calm.y])
	check(yaw < -0.4 and yaw > -0.63, "yaw leans toward the pack, 35 degrees at most (%.0f)" % rad_to_deg(yaw))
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
	check(absf(rel.y - 1.1) < 0.15 and Vector2(rel.x, rel.z).length() < 3.45, "first second: low and close (%.2f up, %.2f out)" % [rel.y, Vector2(rel.x, rel.z).length()])
	var off := rad_to_deg(atan2(absf(rel.x), absf(rel.z)))
	check(off > 20.0 and off < 33.0, "%.0f degrees off axis" % off)
	await _camera_run(1.2)
	rel = cam.global_position - pos()
	check(rel.y > 1.3 and Vector2(rel.x, rel.z).length() > 3.2, "then settles back (%.2f %.2f)" % [rel.y, Vector2(rel.x, rel.z).length()])
	reset(Vector3(0, 0, 90))
	g.get("settings")["camera_distance"] = 1.3
	rig.call("follow")
	await _camera_run(1.0)
	rel = cam.global_position - pos()
	check(absf(Vector2(rel.x, rel.z).length() - 3.7 * 1.3) < 0.15, "camera_distance scales the chase (%.2f)" % Vector2(rel.x, rel.z).length())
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
	check(absf(rel.x) > 0.8 and Vector2(rel.x, rel.z).length() > 3.3, "slides sideways round a prop without zooming (%s)" % str(rel.snappedf(0.01)))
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
	check(st() == GRIND and rel.y > 1.3 and rel.y < 1.8 and Vector2(rel.x, rel.z).length() > 3.4, "no close-up with a hostile near (%.2f up, %.2f out)" % [rel.y, Vector2(rel.x, rel.z).length()])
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
	check(up >= 0.0 and up + 0.35 < 0.92 and up + 0.35 > 0.8, "up in 0.88 s (%.2f)" % (up + 0.35))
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
	check(t.call("active") == false and int(g.get("money")) == 700 * 5 / 100, "banks total, money %d" % int(g.get("money")))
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
