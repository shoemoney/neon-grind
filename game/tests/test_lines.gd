extends SceneTree
## Signature lines in the REAL City, driven by the real Skater with pad-like inputs, then a snag hunt.
## godot --headless --path . --script res://tests/test_lines.gd
## Env: LINE=name (run one), TRACE=1 (state log), HUNT=seconds per mark (default 300, 0 skips), SEED=n (hunt seed, default 7).

const DT := 1.0 / 120.0
const GROUND := 0
const AIR := 1
const GRIND := 2
const MANUAL := 3
const WALLRIDE := 4
const BAIL := 6
const CX := -125.0

var g: Node
var city: Node3D
var s: CharacterBody3D
var fails := 0
var checks := 0
var trace := false

# per-run record
var t := 0.0
var bails: Array = []
var grinds: Array = []
var states: Dictionary = {}
var _state := 0
var _ollie_on := false
var _correct := 0.0


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()


func _run() -> void:
	await process_frame
	g = root.get_node("G")
	g.set("save_enabled", false)
	trace = OS.has_environment("TRACE")
	city = load("res://world/city.gd").new()
	root.add_child(city)
	city.call("build")
	s = load("res://player/skater.gd").new()
	s.set("use_virtual_input", true)
	root.add_child(s)
	s.set_physics_process(false)
	for i in 4:
		await physics_frame
	var only := OS.get_environment("LINE")
	for line: Callable in [l_spawn_wow, l_loop_kickers, l_loop_lap, l_mega, l_mega_quarter, l_cut_run, l_cut_airs, l_cut_in_out, l_halfpipe,
			l_roof, l_stairs14, l_containers, l_hq_lap, l_wallride, l_bowl, l_plain, l_marker, l_low_box, l_specials, l_crossings, l_contact, l_wedged, l_upright, l_wall_bend, l_boss_frame, l_fight_frame]:
		var name := line.get_method().trim_prefix("l_")
		if only != "" and only != name:
			continue
		var before := fails
		await line.call()
		print("%s %s" % ["ok  " if fails == before else "FAIL", name])
		await process_frame
	var seconds := float(OS.get_environment("HUNT")) if OS.has_environment("HUNT") else 300.0
	if seconds > 0.0 and (only == "" or only == "hunt"):
		hunt(seconds)
	print("%d checks, %d failed" % [checks, fails])
	print("ALL PASS" if fails == 0 else "FAILED")
	s.queue_free()
	city.queue_free()
	await process_frame
	await process_frame
	quit(0 if fails == 0 else 1)


# --- harness ------------------------------------------------------------------

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("  FAIL: " + what)
	elif trace:
		print("  ok: " + what)


func mark(id: String) -> Vector3:
	return city.get("marks")[id]


func place(at: Vector3, facing: Vector3, speed: float = 0.0, special: float = 0.0) -> void:
	s.set("virtual_input", {})
	s.call("step", DT)
	s.call("teleport", at, facing)
	s.set("velocity", facing.normalized() * speed)
	g.set("special", special)
	s.set("_invuln", 0.0)
	s.set("_rail_cool", 0.0)
	s.set("bail_reason", "")
	t = 0.0
	bails.clear()
	grinds.clear()
	states.clear()
	_state = 0
	_ollie_on = false
	_correct = 0.0


func pos() -> Vector3:
	return s.global_position


func vel() -> Vector3:
	return s.get("velocity")


func st() -> int:
	return s.get("state")


func spd() -> float:
	return vel().length()


func tick(v: Dictionary) -> void:
	s.set("virtual_input", v)
	s.call("step", DT)
	t += DT
	var now := st()
	if now != _state:
		if now == BAIL:
			bails.append("%s at %s" % [s.get("bail_reason"), str(pos().snappedf(0.1))])
		if now == GRIND:
			var rail: RefCounted = s.get("rail")
			grinds.append(rail)
		if trace:
			print("    t %.2f %d->%d pos %s v %s %s" % [t, _state, now, str(pos().snappedf(0.1)), str(vel().snappedf(0.1)), s.get("bail_reason") if now == BAIL else ""])
		_state = now
	states[now] = true


## Run `drive` (returns the input dictionary) until `done` is true or `limit` seconds pass.
func play(limit: float, drive: Callable, done: Callable) -> bool:
	for i in int(limit / DT):
		tick(drive.call())
		if done.call():
			return true
	return false


## Digital-ish steering toward a point.
func steer(v: Dictionary, at: Vector3, dead: float = 0.04) -> Dictionary:
	if st() == AIR:
		return v
	var f := Vector3(vel().x, 0, vel().z)
	if f.length() < 0.5:
		f = s.get("heading")
	f.y = 0.0
	var to := at - pos()
	to.y = 0.0
	var a := f.signed_angle_to(to, Vector3.UP)
	if a > dead:
		v["left"] = clampf(a * 4.0, 0.35, 1.0)
	elif a < -dead:
		v["right"] = clampf(-a * 4.0, 0.35, 1.0)
	return v


## A player's balance correction, re-decided ten times a second.
func balance(v: Dictionary) -> Dictionary:
	if fmod(t, 0.1) < DT:
		var b: float = s.get("balance")
		_correct = -signf(b) if absf(b) > 0.18 else 0.0
	if _correct > 0.0:
		v["right"] = 1.0
	elif _correct < 0.0:
		v["left"] = 1.0
	return v


## Hold ollie while `when` is true (release pops).
func ollie(v: Dictionary, when: bool) -> Dictionary:
	if when:
		v["ollie"] = 1.0
	return v


func no_bails(what: String) -> void:
	check(bails.is_empty(), "%s: bails %s" % [what, str(bails)])


# --- lines ----------------------------------------------------------------------

## Spawn: kicker, long S rail round the statue, drop into the bowl.
func l_spawn_wow() -> void:
	for style: String in ["ollie", "roll"]:
		place(mark("spawn"), Vector3.FORWARD)
		var drive := func() -> Dictionary:
			var v := {"fwd": 1.0}
			if st() == GRIND:
				return balance(v)
			if pos().z > 29.0:
				steer(v, Vector3(0, 0, 26))
			if style == "ollie":
				ollie(v, st() == GROUND and pos().z < 33.0 and pos().z > 30.2)
			if st() == AIR and pos().z > 0.0:
				v["grind"] = 1.0
			return v
		var on := play(5.0, drive, func() -> bool: return st() == GRIND)
		check(on, "%s: onto the long rail (%s)" % [style, str(pos())])
		var off := play(8.0, drive, func() -> bool: return st() != GRIND)
		check(off and pos().z < -13.0, "%s: rides the whole rail, left at %s" % [style, str(pos())])
		play(2.5, drive, func() -> bool: return st() == GROUND and pos().y < -1.5)
		check(pos().y < -1.5 and st() != BAIL, "%s: into the bowl (%s state %d)" % [style, str(pos()), st()])
		play(1.5, drive, func() -> bool: return false)
		check(spd() > 3.0, "%s: still flowing in the bowl (%.1f)" % [style, spd()])
		no_bails(style)


func l_loop_kickers() -> void:
	var ids: Array = ["loop_b", "loop_c", "loop_d", "loop_a"]
	for i in 4:
		var turn := -PI * 0.5 * i
		var yaw := turn - deg_to_rad(20.0)
		var fwd := Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
		place(mark(ids[i]) - fwd * 2.0, fwd)
		var drive := func() -> Dictionary:
			var v := {"fwd": 1.0}
			if st() == GRIND:
				return balance(v)
			return v
		var on := play(5.0, drive, func() -> bool: return st() == GRIND)
		var rail: RefCounted = s.get("rail")
		check(on and rail != null and bool(rail.get("closed")) and pos().y > 6.0, "%s: kicker onto the Loop (%s state %d %s)" % [ids[i], str(pos()), st(), str(bails)])
		play(3.0, drive, func() -> bool: return st() != GRIND)
		check(st() == GRIND, "%s: stays on the Loop" % ids[i])


func l_loop_lap() -> void:
	var fwd := Basis(Vector3.UP, -deg_to_rad(20.0)) * Vector3(0, 0, -1)
	place(mark("loop_b") - fwd * 2.0, fwd)
	var drive := func() -> Dictionary:
		var v := {"fwd": 1.0}
		if st() == GRIND:
			return balance(v)
		return v
	if not play(5.0, drive, func() -> bool: return st() == GRIND):
		check(false, "lap: could not get on")
		return
	var rail: RefCounted = s.get("rail")
	var length: float = rail.get("length")
	var done := [0.0, pos(), 99.0]
	var lapped := play(90.0, drive, func() -> bool:
		done[0] += pos().distance_to(done[1])
		done[1] = pos()
		done[2] = minf(done[2], spd())
		return st() != GRIND or done[0] >= length)
	check(lapped and st() == GRIND, "full lap %.0f of %.0f m in %.0f s, state %d %s" % [done[0], length, t, st(), str(bails)])
	check(done[2] > 7.0, "lap keeps speed (min %.1f)" % done[2])


## Roll in from the tower, clear the 14 m gap, ride the landing into the big quarter.
func l_mega() -> void:
	place(mark("mega_top"), Vector3(-1, 0, 0))
	var seen := {"air": 0.0, "landed_x": 999.0, "vert": false, "from": 0.0}
	var was := [GROUND]
	var drive := func() -> Dictionary:
		return {"fwd": 1.0}
	play(9.0, drive, func() -> bool:
		if st() == AIR and was[0] == GROUND:
			seen.from = pos().x
		if st() == GROUND and was[0] == AIR and seen.landed_x > 900.0:
			if seen.from - pos().x > 13.0:
				seen.landed_x = pos().x
		if s.get("vert"):
			seen.vert = true
		was[0] = st()
		return seen.vert and st() == GROUND)
	check(seen.landed_x < 999.0, "clears the gap (took off x %.1f, landed x %.1f)" % [seen.from, seen.landed_x])
	check(seen.vert, "airs the big quarter (%s)" % str(pos()))
	check(st() == GROUND, "rides away from it (state %d)" % st())
	play(1.5, drive, func() -> bool: return false)
	check(spd() > 5.0 and st() != BAIL, "keeps rolling (%.1f)" % spd())
	no_bails("mega")


## The big quarter after the gap, taken at speed while drifting to either side: back on the ramp he
## left. The lens never looks steeper than about 45 degrees down, and keeps the lip and the horizon.
func l_mega_quarter() -> void:
	root.size = Vector2i(1920, 1080)
	var rig: Node3D = load("res://player/camera_rig.gd").new()
	root.add_child(rig)
	rig.call("setup", s)
	var cam: Camera3D = rig.get("camera")
	cam.make_current()
	place(mark("mega_top"), Vector3(-1, 0, 0))
	play(9.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return s.get("vert"))
	var lip: Vector3 = s.get("_vert_point")
	var foot := Vector3(lip.x + 8.0, 0.2, lip.z)
	var airs := 0
	for drift: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		var dir := Vector3(-14.0, 0, drift)
		place(foot - Vector3(0, 0, drift * 0.3), dir, dir.length())
		rig.call("follow")
		var steepest := 0.0
		var seen := 0
		var framed := 0
		var top := 0.0
		s.set("virtual_input", {"fwd": 1.0})
		s.set_physics_process(true)
		var was_vert := false
		var held := 0
		for i in 720:
			await physics_frame
			rig.call("_process", DT)
			if s.get("vert"):
				was_vert = true
				held += 1
				top = maxf(top, pos().y - lip.y)
				steepest = maxf(steepest, rad_to_deg(asin(clampf(cam.global_basis.z.y, -1.0, 1.0))))
				if held > 60 and i % 6 == 0:
					seen += 1
					var ahead := -Vector3(cam.global_basis.z.x, 0, cam.global_basis.z.z).normalized()
					var view := cam.get_viewport().get_visible_rect().size
					var edge := cam.unproject_position(Vector3(lip.x, lip.y, pos().z)).y / view.y
					var sky := cam.unproject_position(cam.global_position + ahead * 100.0 + Vector3.UP * 4.0).y / view.y
					var him := cam.unproject_position(pos()).y / view.y
					framed += 1 if edge < 1.0 and sky > 0.0 and him > 0.0 and him < 1.0 else 0
			elif was_vert and st() != AIR:
				break
		s.set_physics_process(false)
		if not was_vert:
			continue
		airs += 1
		if trace:
			print("  drift ", drift, " came down at ", pos().snappedf(0.01), " lip ", lip)
		check(st() == GROUND and absf(pos().z - lip.z) < 4.6 and pos().y > 0.6, "drift %.0f: back on the big quarter from %.1f m up (state %d %s at %s)" % [drift, top, st(), s.get("bail_reason"), str(pos().snappedf(0.1))])
		check(steepest < 46.0, "drift %.0f: lens at most %.0f degrees down" % [drift, steepest])
		check(framed >= seen * 0.95 and seen > 0, "drift %.0f: rider, lip and horizon in %d of %d pictures" % [drift, framed, seen])
	check(airs >= 4, "%d airs" % airs)
	rig.free()


func l_cut_run() -> void:
	place(mark("cut_south") + Vector3(0, 0, 20), Vector3.FORWARD)
	var seen := {"e": -5.0, "w": -5.0, "i": 0, "slow": 0.0}
	var drive := func() -> Dictionary:
		var v := {"fwd": 1.0}
		var z := pos().z
		# weave up each wall in turn; run straight past the bridges and roll-in
		var side := 1.0 if int(floorf((152.0 - z) / 26.0)) % 2 == 0 else -1.0
		var x := CX + side * 12.5
		if absf(z + 32.0) < 14.0:
			x = CX
		return steer(v, Vector3(x, -5, z - 11.0))
	var done := play(80.0, drive, func() -> bool:
		if pos().x > CX:
			seen.e = maxf(seen.e, pos().y)
		else:
			seen.w = maxf(seen.w, pos().y)
		if spd() < 2.0 and st() == GROUND:
			seen.slow += DT
		return pos().z < -148.0)
	check(done, "end to end (%s after %.0f s)" % [str(pos()), t])
	check(seen.e > -2.5 and seen.w > -2.5, "rides both banks (east %.1f west %.1f)" % [seen.e, seen.w])
	check(seen.slow < 0.5, "never crawls (%.2f s)" % seen.slow)
	no_bails("cut")


func l_cut_airs() -> void:
	for side: float in [1.0, -1.0]:
		place(Vector3(CX, -5, -108), Vector3(side, 0, 0))
		var top := [-9.0, false]
		var drive := func() -> Dictionary:
			return {"fwd": 1.0, "boost": 1.0}
		g.set("special", 1.0)
		play(6.0, drive, func() -> bool:
			top[0] = maxf(top[0], pos().y)
			if s.get("vert"):
				top[1] = true
			return top[1] and st() == GROUND)
		check(top[1] and top[0] > 0.6, "side %+d: air off the rim (top %.2f)" % [int(side), top[0]])
		check(st() == GROUND and pos().y < 0.2 and absf(pos().x - CX) < 14.1, "side %+d: lands back in (%s)" % [int(side), str(pos())])
		no_bails("cut air")


## Roll in from the street, air the far wall, ride back up and out onto the street.
func l_cut_in_out() -> void:
	for z: float in [-97.0, 15.0, 97.0]:
		place(Vector3(-104, 0.2, z), Vector3(-1, 0, 0))
		var went := [false, false]
		var drive := func() -> Dictionary:
			var v := {"fwd": 1.0}
			if went[1]:
				return steer(v, Vector3(-90, 0, z), 0.01)
			if not went[0]:
				return steer(v, Vector3(CX - 12, -5, z), 0.01)
			return v
		var out := play(12.0, drive, func() -> bool:
			if pos().y < -4.0:
				went[0] = true
			if went[0] and vel().x > 2.0 and st() == GROUND:
				went[1] = true
			return went[1] and pos().x > -107.0 and pos().y > -0.2)
		check(went[0], "z %d: rolls in" % int(z))
		check(out, "z %d: back out onto the street (%s speed %.1f)" % [int(z), str(pos()), spd()])
		no_bails("roll-in %d" % int(z))


func l_halfpipe() -> void:
	place(Vector3(132, 0.2, 112), Vector3.RIGHT)
	var airs: Array = []
	var peak := [0.0, false]
	# a grab in every air: somebody who only pushes is let out over the top after two (l_plain)
	var drive := func() -> Dictionary:
		return {"fwd": 1.0, "grab": 1.0} if s.get("vert") and vel().y > 0.0 else {"fwd": 1.0}
	play(30.0, drive, func() -> bool:
		if s.get("vert"):
			peak[1] = true
			peak[0] = maxf(peak[0], pos().y - 4.15)
		elif peak[1]:
			airs.append(snappedf(peak[0], 0.01))
			peak[0] = 0.0
			peak[1] = false
		return airs.size() >= 5)
	check(airs.size() >= 5, "5 airs in a row: %s" % str(airs))
	if airs.size() >= 5:
		check(float(airs[4]) >= float(airs[0]) - 0.1 and float(airs[0]) > 0.4, "height held or gained: %s" % str(airs))
	no_bails("halfpipe")


## Alley ramp up to the west roof, turn, grind the neon bridge rail to the east roof.
func l_roof() -> void:
	place(Vector3(-7.5, 0.2, -157.5), Vector3.BACK)
	var way: Array[Vector3] = [Vector3(-7.5, 0, -130), Vector3(-7.7, 0, -117), Vector3(-14, 0, -106), Vector3(-23, 0, -106),
			Vector3(-25, 0, -112), Vector3(-19, 0, -114.2), Vector3(-6, 0, -114)]
	var i := [0]
	var drive := func() -> Dictionary:
		var v := {"fwd": 1.0}
		if st() == GRIND:
			return balance(v)
		if i[0] < way.size() - 1 and Vector2(pos().x - way[i[0]].x, pos().z - way[i[0]].z).length() < 2.6:
			i[0] += 1
		if i[0] >= 4:
			ollie(v, st() == GROUND and i[0] >= 6 and pos().x > -18.5 and pos().x < -14.5)
			if st() == AIR:
				v["grind"] = 1.0
		return steer(v, way[i[0]])
	var up := play(9.0, drive, func() -> bool: return pos().y > 5.9)
	check(up, "up the alley ramp (%s)" % str(pos()))
	var on := play(12.0, drive, func() -> bool: return st() == GRIND)
	check(on, "onto the bridge rail (%s way %d state %d)" % [str(pos()), i[0], st()])
	var across := play(6.0, drive, func() -> bool: return st() == GROUND and pos().x > 10.0)
	check(across and pos().y > 5.9, "lands on the east roof (%s state %d)" % [str(pos()), st()])
	no_bails("roof")
	# the gap pair on the west roof: kicker, air, wedge
	place(Vector3(-28, 6.05, -88), Vector3.FORWARD)
	var flown := [0.0]
	play(5.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool:
		flown[0] = maxf(flown[0], float(s.get("air_time")) if st() == AIR else 0.0)
		return pos().z < -120.0)
	check(pos().z < -119.0 and flown[0] > 0.35 and pos().y > 5.9, "roof kicker gap (%s air %.2f)" % [str(pos()), flown[0]])
	no_bails("roof gap")


func l_stairs14() -> void:
	for flight: Array in [[6.0, -130.0, -123.0, -108.0], [3.0, -117.5, -111.0, -96.0]]:
		for x: float in [100.0, 96.0]:
			place(Vector3(x, float(flight[0]) + 0.05, flight[1]), Vector3.BACK)
			var lip: float = flight[2]
			var drive := func() -> Dictionary:
				var v := {"fwd": 1.0}
				if st() == GRIND:
					return balance(v)
				ollie(v, st() == GROUND and pos().z > lip - 2.0 and pos().z < lip + 0.3)
				if st() == AIR:
					v["grind"] = 1.0
				elif st() == GROUND and pos().z < lip:
					steer(v, Vector3(x, 0, lip + 3.0))
				return v
			var on := play(4.0, drive, func() -> bool: return st() == GRIND)
			check(on, "y%d x%d: onto the 14-stair rail (%s)" % [int(flight[0]), int(x), str(pos())])
			var done := play(4.0, drive, func() -> bool: return st() == GROUND and pos().z > float(flight[3]))
			check(done and spd() > 6.0, "y%d x%d: rides it out (%s speed %.1f state %d)" % [int(flight[0]), int(x), str(pos()), spd(), st()])
			no_bails("stairs")


## Up the wedge, grind along the container tops, carry across the gaps.
func l_containers() -> void:
	for run: Array in [[84.0, 1.0], [122.0, 1.0]]:
		var x: float = run[0]
		var dir: float = run[1]
		place(Vector3(x - dir * 4.0, 0.2, 104), Vector3(dir * 0.3, 0, -1))
		var drive := func() -> Dictionary:
			var v := {"fwd": 1.0}
			if st() == GRIND:
				return balance(v)
			if pos().z > 90.0 and st() == GROUND:
				steer(v, Vector3(x + dir * 0.5, 0, 87.0))
			elif st() == GROUND:
				steer(v, Vector3(x + dir * 6.0, 0, 84.2))
			ollie(v, st() == GROUND and pos().z < 88.5 and pos().z > 86.0 and pos().y > 1.4)
			if pos().y > 1.4:
				v["grind"] = 1.0
			return v
		var on := play(5.0, drive, func() -> bool: return st() == GRIND)
		check(on and pos().y > 2.4, "x%d: onto the container edge (%s state %d)" % [int(x), str(pos()), st()])
		var far := [pos().x, 0.0]
		var from := pos().x
		play(3.0, drive, func() -> bool:
			if st() == GRIND:
				far[1] += DT
			far[0] = maxf(far[0], pos().x) if dir > 0.0 else minf(far[0], pos().x)
			return st() == GROUND and pos().y < 0.5)
		check(absf(far[0] - from) > 4.0 and far[1] > 0.35, "x%d: grinds the line (%.1f m, %.2f s, %d grinds)" % [int(x), far[0] - from, far[1], grinds.size()])
		check(st() != BAIL, "x%d: lands it" % int(x))
		no_bails("containers")


func l_hq_lap() -> void:
	place(Vector3(-14, 0.2, 116), Vector3.FORWARD)
	var way: Array[Vector3] = [Vector3(-14, 0, 94), Vector3(-6, 0, 85.5), Vector3(8, 0, 85.5), Vector3(14, 0, 94),
			Vector3(14, 0, 116), Vector3(6, 0, 125), Vector3(-8, 0, 125), Vector3(-14, 0, 116)]
	var i := [0, 0]
	var drive := func() -> Dictionary:
		var v := {"fwd": 1.0}
		var w := way[i[0]]
		if Vector2(pos().x - w.x, pos().z - w.z).length() < 3.5:
			i[0] = (i[0] + 1) % way.size()
			i[1] += 1
		return steer(v, way[i[0]])
	var done := play(40.0, drive, func() -> bool: return i[1] >= way.size() * 2)
	check(done, "two laps of the course (%d of %d gates, %s)" % [i[1], way.size() * 2, str(pos())])
	no_bails("hq")


func l_wallride() -> void:
	var dir := Vector3(1, 0, -0.42).normalized()
	place(Vector3(95.5, 0.2, 88.4), dir, 9.0)
	var rode := [0.0]
	var drive := func() -> Dictionary:
		var v := {"fwd": 1.0}
		ollie(v, t < 0.12)
		if st() == AIR or st() == WALLRIDE:
			v["grind"] = 1.0
		if st() == WALLRIDE and rode[0] > 0.45:
			v["ollie"] = 1.0 if rode[0] < 0.5 else 0.0
		return v
	var on := play(2.0, drive, func() -> bool: return st() == WALLRIDE)
	check(on, "wallride on the containers (%s state %d)" % [str(pos()), st()])
	play(3.0, drive, func() -> bool:
		if st() == WALLRIDE:
			rode[0] += DT
		return st() == GROUND)
	check(rode[0] > 0.3 and st() == GROUND, "rides %.2f s and lands (%s)" % [rode[0], str(pos())])
	check(String(s.get("tricks").call("line")).contains("Wallie") or rode[0] < 0.5, "wallie out: %s" % s.get("tricks").call("line"))
	no_bails("wallride")


## Drop in off the deck and carve round the bowl.
func l_bowl() -> void:
	var c := Vector3(0, 0, -28)
	for from: Array in [[Vector3(0, 0.2, -9), Vector3.FORWARD], [Vector3(13, 0.2, -28), Vector3.LEFT], [Vector3(-9, 0.2, -37), Vector3(1, 0, 1)]]:
		place(from[0], (from[1] as Vector3).normalized(), 7.0)
		var seen := {"slow": 0.0, "out": 0.0, "in": false}
		var drive := func() -> Dictionary:
			var v := {"fwd": 1.0}
			var rel := pos() - c
			rel.y = 0.0
			if pos().y < -0.6:
				seen.in = true
			if not seen.in:
				return v
			var ahead := rel.rotated(Vector3.UP, 0.7).normalized() * 8.6
			return steer(v, c + ahead)
		play(10.0, drive, func() -> bool:
			if seen.in and spd() < 2.0 and st() == GROUND:
				seen.slow += DT
			if seen.in and pos().y > 0.0 and st() == GROUND:
				seen.out += DT
			return false)
		check(seen.in, "drops in from %s" % str(from[0]))
		check(seen.slow < 0.3 and pos().y < 0.3, "carves 10 s without stalling (slow %.2f, %s)" % [seen.slow, str(pos())])
		no_bails("bowl")


## A beginner holds forward and nothing else: from anywhere in a bowl or the pipe he must get out by himself, on his feet.
func l_plain() -> void:
	for hole: Array in [["big bowl", Vector3(0, -2.2, -28), 6.0], ["kidney pool", Vector3(-28.5, -1.0, -29.5), 3.5], ["halfpipe", Vector3(132, 0.5, 112), 3.0]]:
		var middle: Vector3 = hole[1]
		var slowest := 0.0
		for n in 10:
			place(middle + Vector3.RIGHT.rotated(Vector3.UP, n * 0.63 + 0.13) * float(hole[2]) * (0.3 + 0.7 * (n % 4) / 3.0), Vector3.FORWARD.rotated(Vector3.UP, n * 2.4))
			var free := [0.0]
			var out := play(15.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool:
				var clear := pos().distance_to(middle) > 14.0 if hole[0] == "halfpipe" else pos().y > -0.05
				free[0] = free[0] + DT if clear and st() == GROUND and (s.get("up_normal") as Vector3).y > 0.95 else 0.0
				return free[0] > 0.15)
			slowest = maxf(slowest, t)
			check(out and bails.is_empty(), "%s, start %d, only forward held: %s after %.1f s at %s %s" % [hole[0], n, "out" if out else "still in", t, pos().snappedf(0.1), bails])
		if trace:
			print("    %s: slowest %.1f s" % [hole[0], slowest])


## The same beginner looking for the way out: he holds forward and steers at a marker outside, up the walls as well.
## (The scout's player sat in here for six minutes: the stick still over at the lip had counted as a spin on purpose.)
func l_marker() -> void:
	var middle := Vector3(0, -2.2, -23)
	for hands: String in ["lets go in the air", "steers on in the air", "presses anew in the air", "hops on the flat"]:
		var slowest := 0.0
		for n in 8:
			place(middle + Vector3.RIGHT.rotated(Vector3.UP, n * 1.7) * float(n % 3) * 2.0, Vector3.FORWARD.rotated(Vector3.UP, n * 2.4 + 0.4))
			var goal: Vector3 = [Vector3(-10.4, 0.7, 40.0), Vector3(-125, 0, 100), Vector3(13, 0.2, 137.5), Vector3(60, 0.2, -60)][n % 4]
			var was := [{"fwd": 1.0}]
			var free := [0.0]
			var drive := func() -> Dictionary:
				var v := {}
				if st() != AIR:
					v = steer({"fwd": 1.0}, goal)
				elif hands.begins_with("steers"):
					v = was[0]
				elif hands.begins_with("presses"):
					v = {"left": 1.0} if float(s.get("air_time")) > 0.3 and float(s.get("air_time")) < 0.7 else {}
				if hands.begins_with("hops") and st() == GROUND and (s.get("up_normal") as Vector3).y > 0.97 and fmod(t, 1.2) < 0.15:
					v["ollie"] = 1.0
				var late: Dictionary = was[0] # his thumb is a tick behind: the turn he was in goes on into the air
				was[0] = v
				return late
			var out := play(30.0, drive, func() -> bool:
				free[0] = free[0] + DT if pos().y > -0.05 and st() == GROUND and (s.get("up_normal") as Vector3).y > 0.95 else 0.0
				return free[0] > 0.15)
			slowest = maxf(slowest, t)
			check(out, "bowl, start %d, marker at %s, %s: %s after %.1f s at %s" % [n, goal, hands, "out" if out else "still in", t, pos().snappedf(0.1)])
		if trace:
			print("    %s: slowest %.1f s" % [hands, slowest])


## A box as high as his shins, ridden at square with something wanted behind it: he used to roll on the spot against it.
func l_low_box() -> void:
	var worst := 0.0
	for n in 12:
		var goal: Vector3 = [Vector3(41, 0, 75), Vector3(39, 0, 72), Vector3(37, 0, 66)][n / 4]
		var from := Vector3(41.0 + n % 4, 0.2, 85.8)
		place(from, Vector3(goal.x - from.x, 0, goal.z - from.z), 5.0)
		var held := [0.0, 0.0, pos()]
		play(4.0, func() -> Dictionary: return steer({"fwd": 1.0}, goal), func() -> bool:
			held[0] = held[0] + DT if pos().distance_to(held[2]) < spd() * DT * 0.25 and spd() > 2.0 else 0.0
			held[1] = maxf(held[1], held[0])
			held[2] = pos()
			return false)
		worst = maxf(worst, held[1])
		check(held[1] < 0.2, "low box from %s to %s: %.2f s on the spot, ends at %s" % [from, goal, held[1], pos().snappedf(0.1)])
	if trace:
		print("    worst %.2f s" % worst)


## The moves nothing else reaches: Diamond Drop, Payday Slide, balance tip-over, on_hit, launch.
func l_specials() -> void:
	place(Vector3(0, 0.2, 20), Vector3.FORWARD, 0.0, 1.0)
	s.call("launch", Vector3(0, 9, -4))
	check(st() == AIR, "launch() puts the skater in the air")
	play(0.2, func() -> Dictionary: return {}, func() -> bool: return false)
	play(DT * 3, func() -> Dictionary: return {"grab": 1.0, "flip": 1.0}, func() -> bool: return false)
	check(s.get("flip_kind") == "diamond_drop", "Diamond Drop starts (%s)" % s.get("flip_kind"))
	play(3.0, func() -> Dictionary: return {}, func() -> bool: return st() != AIR)
	check(st() == GROUND and String(s.get("tricks").call("line")).contains("Diamond Drop"), "Diamond Drop lands: %s %s" % [s.get("tricks").call("line"), str(bails)])
	check(float(g.get("special")) < 0.9, "Diamond Drop spends special")

	place(mark("loop_b") + Vector3(11.0, 0, 0), Vector3.FORWARD, 0.0, 1.0)
	var rail: RefCounted = null
	for r: RefCounted in city.get("rails"):
		if bool(r.get("closed")) and (rail == null or float(r.get("length")) > float(rail.get("length"))):
			rail = r
	var d: float = rail.call("closest", Vector3(60, 8, 20)).dist
	var at: Vector3 = rail.call("sample", d)
	var along: Vector3 = rail.call("tangent", d)
	place(at + Vector3.UP * 1.2, along, 0.0, 1.0)
	s.call("launch", along * 10.0)
	play(1.5, func() -> Dictionary: return {"grab": 1.0, "grind": 1.0}, func() -> bool: return st() == GRIND)
	check(st() == GRIND and s.get("grind_kind") == "payday", "Payday Slide (%s state %d)" % [s.get("grind_kind"), st()])
	# no corrections: the pendulum must tip
	var tipped := play(14.0, func() -> Dictionary: return {}, func() -> bool: return st() != GRIND)
	check(tipped and st() == BAIL and s.get("bail_reason") == "balance", "uncorrected balance tips over after %.1f s (%s)" % [t, s.get("bail_reason")])
	check(t > 2.0, "but not at once")

	place(Vector3(0, 0.2, 20), Vector3.FORWARD, 6.0)
	s.call("on_hit", 4.0, pos() + Vector3(0, 0, -2))
	check(st() == GROUND and vel().z > -6.0, "light hit only knocks")
	s.call("on_hit", 20.0, pos() + Vector3(0, 0, -2))
	check(st() == BAIL and s.get("bail_reason") == "hit", "heavy hit bails")
	s.call("on_hit", 20.0, pos())
	play(2.0, func() -> Dictionary: return {}, func() -> bool: return st() == GROUND)
	check(st() == GROUND, "gets up")
	s.call("on_hit", 20.0, pos() + Vector3(0, 0, -2))
	check(st() == GROUND, "invulnerable just after getting up")


## The part of the board that rides must sit on the rail top, on every kind of rail in the city.
## The promenade beside the Cut crosses two roads in two lanes. Along it, over both kerbs, both ways.
func l_crossings() -> void:
	for x: float in [-104.4, -107.6]:
		for road: float in [60.0, -60.0]:
			for north: bool in [true, false]:
				var dir := Vector3.FORWARD if north else Vector3.BACK
				var way := [Vector3(x, 0, road) - dir * 7.7, Vector3(x, 0, road) + dir * 7.7]
				place(way[0] - dir * 3.0 + Vector3.UP * 0.4, dir, 8.0)
				var passed := [0]
				var slowest := [99.0]
				play(4.0, func() -> Dictionary: return steer({"fwd": 1.0}, way[1] + dir * 6.0), func() -> bool:
					if passed[0] < 2 and Vector2(pos().x - x, pos().z - way[passed[0]].z).length() < 0.8:
						passed[0] += 1
					slowest[0] = minf(slowest[0], spd())
					return passed[0] == 2)
				check(passed[0] == 2 and bails.is_empty() and slowest[0] > 6.0, "crossing (%.1f, %.0f) going %s: %d of 2 kerbs, slowest %.1f m/s %s" % [x, road, "north" if north else "south", passed[0], slowest[0], str(bails)])


func l_contact() -> void:
	# hand-stepped ticks leave the interpolated transform stale; the rig must read the true one
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var visual: Node3D = load("res://player/rider_visual.gd").new()
	root.add_child(visual)
	visual.call("setup", s)
	visual.set_process(false)
	var board: Node3D = visual.get("board")
	var best := {}
	for r: RefCounted in city.get("rails"):
		var kind: String = r.get("kind")
		var pts: PackedVector3Array = r.get("points")
		for i in pts.size() - 1:
			var seg := pts[i + 1] - pts[i]
			if seg.length() > 2.5 and absf(seg.y) < 0.2 * seg.length() and not best.has(kind):
				best[kind] = [r, float((r.get("cum") as PackedFloat32Array)[i]) + seg.length() * 0.3, seg.normalized()]
	for kind: String in best:
		var rail: RefCounted = best[kind][0]
		var along: Vector3 = best[kind][2]
		for slide: bool in [false, true]:
			var p: Vector3 = rail.call("sample", best[kind][1])
			var dir := along.rotated(Vector3.UP, 1.2) if slide else along
			place(p + Vector3.UP * 0.35 - dir * 0.2, dir, 0.0)
			s.call("launch", dir * 8.0)
			if not play(0.6, func() -> Dictionary: return {"grind": 1.0}, func() -> bool: return st() == GRIND):
				check(false, "%s: no grind" % kind)
				continue
			s.set("_rail_speed", 5.0)
			for i in 24:
				tick({})
				s.set("balance", 0.0)
			if st() != GRIND:
				check(false, "%s: left the rail early" % kind)
				continue
			# hold the skater still and let the rider's pose settle on the rail
			for i in 90:
				visual.call("step", DT * 3.0)
			# board-space height of what rides: the truck hangers, or the deck underside in a slide
			var seat: float = 0.094 if slide else 0.027
			var points: Array = [Vector3(0, seat, 0)] if slide else [Vector3(0, seat, -0.2), Vector3(0, seat, 0.2)]
			var grinding: RefCounted = s.get("rail")
			var worst := 0.0
			for local: Vector3 in points:
				var w: Vector3 = board.global_transform * local
				worst = maxf(worst, absf(w.y - (grinding.call("closest", w).point as Vector3).y))
			check(worst < 0.006, "%s %s: contact %.1f mm off the rail top (%s)" % [kind, s.get("grind_kind"), worst * 1000.0, str(pos().snappedf(0.01))])
	check(best.size() >= 4, "kinds measured: %s" % str(best.keys()))
	visual.free()
	s.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT


## The real boss on the real terrace: rider and boss both wholly in frame while moving about.
func l_boss_frame() -> void:
	root.size = Vector2i(1920, 1080)
	# the real Combat node is present in the game and has its own "threats" list: it must not blind the lens
	var combat: Node = load("res://ai/combat.gd").new()
	root.add_child(combat)
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.set("auto_populate", false)
	root.add_child(crowd)
	var arena: Vector3 = mark("boss_arena")
	var boss: Node3D = crowd.call("spawn", "boss", arena, {"center": arena})
	var rig: Node3D = load("res://player/camera_rig.gd").new()
	root.add_child(rig)
	rig.call("setup", s)
	var cam: Camera3D = rig.get("camera")
	cam.make_current()
	for i in 240:
		await physics_frame
	var total := 0
	var both := 0
	var hero_share := 0.0
	var worst: Array = []
	# six places rolling round the arena, six grinding its ledges and lips
	var spots: Array = []
	for i in 6:
		var a := TAU * i / 6.0
		var at := arena + Vector3(cos(a), 0, sin(a)) * 11.0
		# every other one skates straight away from the middle, with the boss at his back
		spots.append([at, Vector3(-sin(a), 0, cos(a)) if i % 2 == 0 else Vector3(cos(a), 0, sin(a)), false])
	for g_at: Array in [[Vector3(79, 6.55, -148), Vector3.BACK], [Vector3(79, 6.55, -136), Vector3.BACK], [Vector3(117, 6.55, -148), Vector3.BACK],
			[Vector3(117, 6.55, -136), Vector3.BACK], [Vector3(84, 6.15, -158), Vector3.RIGHT], [Vector3(104, 6.15, -158), Vector3.RIGHT]]:
		spots.append([g_at[0], g_at[1], true])
	for spot: Array in spots:
		var at: Vector3 = spot[0]
		var dir: Vector3 = spot[1]
		var grind: bool = spot[2]
		place(at + Vector3.UP * (0.5 if grind else 0.0), dir, 8.0)
		if grind:
			s.call("launch", dir * 8.0 + Vector3.UP)
		rig.call("follow")
		s.set_physics_process(true)
		s.set("virtual_input", {"grind": 1.0} if grind else {"fwd": 1.0})
		var ground_ticks := 0
		for i in 192:
			await physics_frame
			if grind and st() == GRIND:
				s.set("balance", 0.0)
				ground_ticks += 1
			# judge after the lens has had 0.6 s, then ten times a second
			if i < 72 or i % 12 != 0:
				continue
			var tall: float = float(boss.get("height")) * (boss.get("vis") as Node3D).scale.y
			var view := cam.get_viewport().get_visible_rect()
			var hero := [pos() + Vector3.UP * 0.02, pos() + Vector3.UP * 1.75]
			var voss := [boss.global_position, boss.global_position + Vector3.UP * tall]
			var right := cam.global_basis.x
			voss.append_array([voss[0] + Vector3.UP * tall * 0.5 + right * 0.8, voss[0] + Vector3.UP * tall * 0.5 - right * 0.8])
			var inside := true
			for p: Vector3 in hero + voss:
				inside = inside and not cam.is_position_behind(p) and view.has_point(cam.unproject_position(p))
			total += 1
			both += 1 if inside else 0
			if inside:
				hero_share += absf(cam.unproject_position(hero[1]).y - cam.unproject_position(hero[0]).y) / view.size.y
			elif worst.size() < 4:
				worst.append("%s hero %s boss top %s fov %.0f" % [str(pos().snappedf(0.1)), str(cam.unproject_position(hero[0]).snappedf(1)), str(cam.unproject_position(voss[1]).snappedf(1)), cam.fov])
		s.set_physics_process(false)
		if grind:
			check(ground_ticks > 20, "grinding at %s (%d ticks)" % [str(at.snappedf(1)), ground_ticks])
	var share := float(both) / maxf(1.0, total)
	print("  boss framing: both fully inside %d of %d samples (%.0f%%), rider %.0f%% of screen height" % [both, total, share * 100.0, 100.0 * hero_share / maxf(1.0, both)])
	for line: String in worst:
		print("    out: ", line)
	check(share >= 0.95, "boss framing: %.0f%% of samples" % (share * 100.0))
	check(hero_share / maxf(1.0, both) > 0.17 and hero_share / maxf(1.0, both) < 0.32, "rider size %.0f%%" % (100.0 * hero_share / maxf(1.0, both)))
	rig.free()
	crowd.free()
	combat.free()


## Five spots where the hunt found him at speed on the same square metre (9 times in 18 hours of riding), for as long
## as he liked: nose down against the foot of a wall, or into a slot. He hops out.
func l_wedged() -> void:
	for spot: Array in [[Vector3(-71.33, 0.21, 29.71), Vector3(6.2, 0, 0.7), Vector3.UP], [Vector3(8.6, 0.45, -80.65), Vector3(0, -9.7, 0), Vector3.RIGHT],
			[Vector3(48.0, 0.45, 11.48), Vector3(0, -13.3, -0.2), Vector3.RIGHT], [Vector3(105.86, 0.16, -77.43), Vector3(-9, 0, 0), Vector3.UP],
			[Vector3(104.53, 0.16, -77.43), Vector3(9.9, 0, 0), Vector3.UP]]:
		var v: Vector3 = spot[1]
		place(spot[0] - v.normalized() * 0.3, v if spot[2] == Vector3.UP else Vector3.FORWARD, v.length())
		s.set("up_normal", spot[2])
		s.set("heading", v.normalized())
		s.set("velocity", v)
		var held := [0.0, 0.0, pos()]
		play(2.0, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool:
			held[0] = held[0] + DT if pos().distance_to(held[2]) < spd() * DT * 0.25 and spd() > 3.0 and st() == GROUND else 0.0
			held[1] = maxf(held[1], held[0])
			held[2] = pos()
			return false)
		check(held[1] < 0.3 and pos().distance_to(spot[0]) > 1.5, "wedged at %s: %.2f s on the spot, ends at %s" % [spot[0], held[1], pos().snappedf(0.1)])


## Nothing that stands up like a post or a mast can be ground.
func l_upright() -> void:
	var worst := 0.0
	var where := ""
	for r: RefCounted in city.get("rails"):
		var pts: PackedVector3Array = r.get("points")
		for i in pts.size() - 1:
			var d := pts[i + 1] - pts[i]
			if d.length() > 0.05 and absf(d.y) / d.length() > worst:
				worst = absf(d.y) / d.length()
				where = str(pts[i].snappedf(0.1))
	check(worst < 0.77, "the steepest thing to grind stands at %.0f degrees, at %s" % [rad_to_deg(asin(worst)), where])


## A blow struck beside a wall: his line comes off it towards the man who is left. Without a blow it stays where it
## is, and the stick has the last word.
func l_wall_bend() -> void:
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.set("auto_populate", false)
	root.add_child(crowd)
	var man: Node3D = crowd.call("spawn", "thug", Vector3(114, 0.3, 112), {})
	for i in 10:
		await physics_frame
	man.set_physics_process(false)
	var ends := {}
	for how: String in ["rides on", "strikes", "strikes, stick to the wall"]:
		man.global_position = Vector3(114, 0.3, 108)
		place(Vector3(121.7, 0.2, 118), Vector3.FORWARD, 9.0)
		play(1.3, func() -> Dictionary:
			var v := {"fwd": 1.0}
			if how != "rides on" and t > 0.1 and t < 0.15:
				v["attack"] = 1.0
			if how.ends_with("wall"):
				v["right"] = 0.4
			return v, func() -> bool: return false)
		ends[how] = 122.2 - pos().x
	print("    off the wall after 1.3 s: ", ends)
	check(ends["rides on"] < 0.8, "without a blow he rides on along the wall (%.1f m off)" % ends["rides on"])
	check(ends["strikes"] > ends["rides on"] + 1.5, "after a blow his line comes off the wall (%.1f m off)" % ends["strikes"])
	check(ends["strikes, stick to the wall"] < 0.8, "but not against the stick (%.1f m off)" % ends["strikes, stick to the wall"])
	crowd.free()


## Within 12 m the rider, head to board, and the head of whoever he fights are both in the picture:
## Voss from every side, over his arena ramps too, and a brute close enough to swing.
func l_fight_frame() -> void:
	root.size = Vector2i(1920, 1080)
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.set("auto_populate", false)
	root.add_child(crowd)
	var arena: Vector3 = mark("boss_arena")
	var rig: Node3D = load("res://player/camera_rig.gd").new()
	root.add_child(rig)
	rig.call("setup", s)
	var cam: Camera3D = rig.get("camera")
	cam.make_current()
	var wall := StaticBody3D.new()
	var face := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(7.0, 4.0, 0.4)
	face.shape = box
	wall.add_child(face)
	root.add_child(wall)
	for kind: String in ["boss", "brute"]:
		var foe: Node3D = crowd.call("spawn", "boss" if kind == "boss" else "thug", arena, {"center": arena, "variant": "brute"} if kind == "brute" else {"center": arena})
		for i in 30:
			await physics_frame
		foe.set_physics_process(false)
		foe.set_process(false)
		foe.global_position = arena
		var tall: float = float(foe.get("height")) * (foe.get("vis") as Node3D).scale.y if kind == "boss" else 2.3
		var total := 0
		var good := 0
		var worst: PackedStringArray = []
		for away: float in ([2.0, 3.5, 6.0, 9.0, 11.5] if kind == "boss" else [1.4, 2.0, 3.0, 5.0]):
			for turn in range(0, 360, 30):
				for facing: float in [0.0, 1.6, -1.0]: # at him, riding across, and (-1) a wall at his back
					var out := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(turn))
					place(arena + out * away + Vector3.UP * 0.05, (-out).rotated(Vector3.UP, maxf(facing, 0.0)))
					wall.global_transform = Transform3D(Basis.looking_at(out), arena + out * (away + 1.4) + Vector3.UP * (2.0 if facing < 0.0 else -60.0))
					await physics_frame
					s.reset_physics_interpolation()
					rig.call("follow")
					for i in 80:
						await physics_frame
						rig.call("_process", 1.0 / 60.0)
					var view := cam.get_viewport().get_visible_rect()
					var inside := true
					for p: Vector3 in [pos() + Vector3.UP * 0.02, pos() + Vector3.UP * 1.75, foe.global_position + Vector3.UP * tall]:
						inside = inside and not cam.is_position_behind(p) and view.has_point(cam.unproject_position(p))
					var head := cam.unproject_position(foe.global_position + Vector3.UP * tall).y / view.size.y
					var hero := absf(cam.unproject_position(pos()).y - cam.unproject_position(pos() + Vector3.UP * 1.75).y) / view.size.y
					if kind == "boss" and head < 0.085: # his health bar covers the top of the screen
						inside = false
					total += 1
					if inside and hero > 0.14:
						good += 1
					elif worst.size() < 5:
						worst.append("%.1f m, %d deg, facing %.1f: head at %.2f, feet at %.2f, hero %.2f, lens %s" % [away, turn, facing, head, cam.unproject_position(pos()).y / view.size.y, hero, str((cam.global_position - pos()).snappedf(0.1))])
		print("  %s: rider and head in the picture %d of %d" % [kind, good, total])
		check(good == total, "%s framing, %d missed: %s" % [kind, total - good, "\n      ".join(worst)])
		crowd.call("clear", "")
		for i in 4:
			await physics_frame
	wall.free()
	rig.free()
	crowd.free()


# --- snag hunt ------------------------------------------------------------------

## Semi-random skating from every mark: steer to random marks, ollie, flip, grind.
func hunt(seconds: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 7
	var marks: Dictionary = city.get("marks")
	var names: Array = marks.keys()
	var total_bails := {}
	var total_dead: Array = []
	var total_stuck: Array = []
	var total_oob: Array = []
	var bail_count := 0
	var total := 0.0
	var began := Time.get_ticks_msec()
	for name: String in names:
		place(marks[name], Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU))
		var goal: Vector3 = marks[names[rng.randi() % names.size()]]
		var history := PackedFloat32Array()
		var hold := 0.0
		var still := 0.0
		var anchor := pos()
		var anchor_t := 0.0
		var last_bails := 0
		var reach := 0.0
		var trail: PackedStringArray = []
		var spin := 0.0
		for i in int(seconds / DT):
			if i % 960 == 0:
				goal = marks[names[rng.randi() % names.size()]] if rng.randf() < 0.6 else pos() + Vector3(rng.randf_range(-25, 25), 0, rng.randf_range(-25, 25))
			var v := {"fwd": 1.0}
			var state := st()
			if state == GROUND or state == MANUAL:
				steer(v, goal, 0.15)
				if hold <= 0.0 and rng.randf() < DT * 0.45:
					hold = rng.randf_range(0.05, 0.5)
				if hold > 0.0:
					hold -= DT
					if hold > 0.0:
						v["ollie"] = 1.0
				spin = rng.randf()
			elif state == GRIND:
				balance(v)
				v["grind"] = 1.0
				if float(s.get("_rail_t")) > 2.5 and fmod(t, 1.0) < 0.1:
					v["ollie"] = 1.0
			elif state == AIR:
				v["grind"] = 1.0
				var at: float = s.get("air_time")
				if spin < 0.25 and at > 0.08 and at < 0.12 and vel().y > 3.0:
					v["flip"] = 1.0
			elif state == BAIL:
				hold = 0.0
			tick(v)
			total += DT
			var now_spd := spd()
			# falling speed is not forward motion: a drop onto flat ground is not a snag
			history.append(Vector3(vel().x, maxf(vel().y, 0.0), vel().z).length())
			if history.size() > 18:
				history.remove_at(0)
				if history[0] > 6.0 and now_spd < 1.5 and st() != BAIL and bails.size() == last_bails and s.get("_stall") == "":
					total_dead.append("%s %s %.1f->%.1f state %d" % [name, str(pos().snappedf(0.1)), history[0], now_spd, st()])
					if trace:
						print("  DEAD ", total_dead[total_dead.size() - 1], "\n    ", "\n    ".join(trail))
					history.clear()
			trail.append("s%d p %s v %s up %s in %s" % [st(), pos().snappedf(0.01), vel().snappedf(0.1), (s.get("up_normal") as Vector3).snappedf(0.01), ",".join(v.keys())])
			if trail.size() > 24:
				trail.remove_at(0)
			if bails.size() > last_bails:
				last_bails = bails.size()
				var why: String = s.get("bail_reason")
				total_bails[why] = int(total_bails.get(why, 0)) + 1
				bail_count += 1
				if trace:
					print("  bail ", name, " ", bails[bails.size() - 1], "\n    ", "\n    ".join(trail.slice(-8)))
				history.clear()
			if now_spd < 0.6 and st() != BAIL and s.get("_stall") == "":
				still += DT
				if still > 1.5:
					total_stuck.append("%s %s state %d" % [name, str(pos().snappedf(0.1)), st()])
					still = 0.0
					place_again(marks[name])
			else:
				still = 0.0
			anchor_t += DT
			reach = maxf(reach, pos().distance_to(anchor))
			if anchor_t > 8.0:
				if reach < 2.5:
					if trace:
						print("  TRAPPED ", name, " ", pos(), "\n    ", "\n    ".join(trail))
					total_stuck.append("%s circling/trapped %s" % [name, str(pos().snappedf(0.1))])
					place_again(marks[name])
				anchor = pos()
				anchor_t = 0.0
				reach = 0.0
			var p := pos()
			if absf(p.x) > 168.0 or absf(p.z) > 168.0 or p.y < -5.6:
				total_oob.append("%s %s" % [name, str(p.snappedf(0.1))])
				place_again(marks[name])
	var per := total / maxf(1.0, bail_count)
	print("HUNT %.0f s from %d marks in %.1f s wall: %d bails (1 per %.0f s) %s, %d dead stops, %d stuck, %d out of bounds" % [total, names.size(), (Time.get_ticks_msec() - began) / 1000.0, bail_count, per, str(total_bails), total_dead.size(), total_stuck.size(), total_oob.size()])
	for list: Array in [total_dead, total_stuck, total_oob]:
		for line: String in list.slice(0, 12):
			print("    ", line)
	check(per > 40.0, "bot bails under 1 per 40 s (1 per %.0f)" % per)
	check(total_dead.size() <= names.size() / 3, "dead stops near zero (%d)" % total_dead.size())
	check(total_stuck.size() <= 2, "stuck (%d)" % total_stuck.size())
	check(total_oob.is_empty(), "out of bounds (%d)" % total_oob.size())


func place_again(at: Vector3) -> void:
	s.call("teleport", at, Vector3.FORWARD)
