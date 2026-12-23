extends "res://tests/play_boss.gd"
## One long line down the bottom of The Cut, skated through real inputs and filmed by the game's own camera:
## push, ollie, kickflip, tre flip, manual, 50-50, backside 180, switch shove-it, nose manual, heelflip.
## Every trick starts at a place, not at a time, so two builds skate the same line.
##   SCRIPT=res://tests/film_rider.gd tools/film.sh out.mp4 x 0      STRIP=file.png writes 8 pictures a second too

const X := -129.5
const RAIL := Vector2(78.0, 92.0)

var _plan: Array = [] ## [z, seconds of ollie held, what then: Dictionary of inputs for a tick, optional]
var _held := 0.0
var _next := 0
var _after: Dictionary = {}
var _after_t := 0.0
var _spin := 0.0
var _strip: Array[Image] = []
var _ticks := 0


func _run() -> void:
	if OS.get_environment("SECS") in ["4", "6"]: # the same as 3, as a public clone without the clips shows it
		RiderVisual.skate_dir = "res://none/"
	if not await boot():
		quit(1)
		return
	crowd.call("clear", "")
	var hud: CanvasLayer = main.get("hud") as CanvasLayer
	put(Vector3(X, -4.9, 1.0), Vector3.BACK)
	await wait(1.2)
	if hud:
		hud.visible = false
	if OS.get_environment("SECS") == "2":
		await _second_line()
		quit()
		return
	if OS.get_environment("SECS") in ["3", "4"]:
		await _third_line()
		quit()
		return
	if OS.get_environment("SECS") in ["5", "6"]: # 6: the same without the clips
		await _fifth_line()
		quit()
		return
	if OS.get_environment("SECS") == "9":
		await _ninth_line()
		quit()
		return
	if OS.get_environment("SECS") == "10":
		await _tenth_line()
		quit()
		return
	if OS.get_environment("SECS") == "7":
		await _seventh_line()
		quit()
		return
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	_plan = [
		[14.0, 0.22, {}],
		[26.0, 0.34, {"flip": 1.0}],
		[39.5, 0.42, {"flip": 1.0, "fwd": 1.0}],
		[73.0, 0.2, {"grind": 1.0}],
		[101.0, 0.4, {"right": 1.0}],
		[114.0, 0.36, {"flip": 1.0, "back": 1.0}],
		[143.0, 0.4, {"flip": 1.0, "left": 1.0}],
	]
	var end := t + 26.0
	while pos().z < 158.0 and t < end:
		await step(_inputs())
		if s.get("state") == 6:
			print("BOT bailed at %.1f" % pos().z)
			await wait(1.5)
		if OS.has_environment("STRIP") and _ticks % 15 == 0:
			await RenderingServer.frame_post_draw
			_shoot()
		_ticks += 1
	print("FILM done=%.2f at %.1f" % [t, pos().z])
	if not _strip.is_empty():
		_save()
	quit()


var _from := 0.0

func _mark(title: String) -> void:
	print("FILM %5.2f %s" % [t - _from, title])


## What the first line leaves out, one after the other: SECS=2 (tools/film.sh out.mp4 x 2).
func _second_line() -> void:
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	_from = t
	_mark("respawn: runs up and hops on")
	s.call("_respawn")
	await wait(1.1)
	_mark("push, quick tap ollie")
	await wait(1.5, {"fwd": 1.0})
	await wait(0.06, {"fwd": 1.0, "ollie": 1.0})
	await wait(1.3, {"fwd": 1.0})
	_mark("push, ollie with 0.2 s of crouch")
	await wait(0.2, {"fwd": 1.0, "ollie": 1.0})
	await wait(1.3, {"fwd": 1.0})
	for kind: Array in [["nosegrind", "fwd"], ["5-0", "back"], ["smith", "left"], ["feeble", "right"]]:
		put(Vector3(X, -4.9, 71.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.16)
		_mark(kind[0])
		await wait(0.2, {"ollie": 1.0})
		var end := t + 2.3
		while t < end:
			var v := {}
			if s.get("state") == GRIND:
				balance(v)
			elif pos().z < 84.0:
				v = {"grind": 1.0, kind[1]: 1.0}
			await step(v)
		print("  was a ", kind[0])
	for speed: float in [9.0, 9.0]:
		put(Vector3(X, -4.9, 20.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, speed))
		await wait(0.7, {"fwd": 1.0})
		_mark("bail")
		s.call("force_bail", "yaw")
		await wait(2.0, {"fwd": 1.0})
	for grab: Array in [["melon", ""], ["indy", "right"]]:
		put(Vector3(X, -4.9, 20.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.5)
		_mark(grab[0])
		s.call("launch", Vector3(0, 7.6, 9.0))
		await wait(0.05)
		await wait(0.05, {"grab": 1.0, grab[1]: 1.0} if grab[1] != "" else {"grab": 1.0})
		await wait(0.42, {"grab": 1.0})
		await wait(0.9)
	put(Vector3(X, -4.9, 20.0), Vector3.BACK)
	await wait(1.3)
	_mark("turning on the spot")
	await wait(1.9, {"right": 1.0})
	await wait(1.9, {"left": 1.0})
	put(Vector3(X, -4.9, 20.0), Vector3.BACK)
	s.set("velocity", Vector3(0, 0, 2.3))
	await wait(1.4)
	_mark("job done: off the board")
	s.set("velocity", Vector3(0, 0, 2.3))
	(main.get("visual") as Node).call("_on_mission_finished", "film", "", true, 0) # the signal itself would open the results page
	await wait(4.6)
	_mark("and on again")
	await wait(2.2, {"fwd": 1.0})
	print("FILM done=%.2f" % (t - _from))


## The tricks of round 4, each off its own real buttons: SECS=3, with SCENES=x for all or a list of titles. [title, crouch, buttons while crouched, seconds in the
## air before the flip (-1: tapped in the crouch), buttons with the flip, held after it, seconds of that, rides switch]
const NEW: Array = [
	["no comply", 0.5, {}, -1.0, {}, {}, 0.0, false], ["boneless", 0.5, {"back": 1.0}, -1.0, {"back": 1.0}, {}, 0.0, false],
	["bigspin", 0.42, {}, 0.05, {"back": 1.0}, {"right": 1.0}, 0.3, false], ["big flip", 0.42, {}, 0.05, {"fwd": 1.0}, {"right": 1.0}, 0.3, false],
	["fs shove-it", 0.4, {"left": 1.0}, 0.05, {"back": 1.0}, {}, 0.0, false], ["fakie flip", 0.4, {}, 0.05, {}, {}, 0.0, true],
	["fakie tre flip", 0.42, {}, 0.05, {"fwd": 1.0}, {}, 0.0, true], ["halfcab flip", 0.42, {}, 0.05, {}, {"right": 1.0}, 0.3, true],
	["hardflip", 0.42, {}, 0.05, {"right": 1.0}, {}, 0.0, false], ["diamond drop", 0.45, {}, 0.05, {"grab": 1.0}, {}, 0.0, false]]


func _third_line() -> void:
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	_from = t
	var names := {}
	s.connect("trick_started", func(title: String) -> void: names[title] = true)
	var g := root.get_node("G")
	for row: Array in NEW:
		if OS.get_environment("SCENES") != "x" and not String(row[0]) in OS.get_environment("SCENES").split(","):
			continue
		put(Vector3(X, -4.9, 18.0), Vector3.BACK)
		s.set("switch_stance", row[7])
		s.set("velocity", Vector3(0, 0, 8.5))
		names.clear()
		if row[0] == "diamond drop":
			g.set("special", 1.0)
		await wait(0.35)
		_mark(row[0])
		var load: Dictionary = (row[2] as Dictionary).merged({"ollie": 1.0})
		if float(row[3]) < 0.0:
			await wait(0.26, load)
			await wait(0.04, load.merged({"flip": 1.0}))
			await wait(float(row[1]) - 0.3, load)
			await wait(1.15)
		else:
			await wait(float(row[1]) - 0.12, {"ollie": 1.0})
			await wait(0.12, load)
			await wait(row[3])
			if row[0] == "fs shove-it" or (row[4] as Dictionary).has("fwd"):
				s.set("_fwd_tap", 0.0)
			await wait(0.04, (row[4] as Dictionary).merged({"flip": 1.0}))
			if float(row[6]) > 0.0:
				await wait(row[6], row[5])
			await wait(1.15 - float(row[6]))
		print("  was ", names.keys(), " state ", s.get("state"), " switch ", s.get("switch_stance"))
	put(Vector3(X, -4.9, 20.0), Vector3.BACK)
	s.set("velocity", Vector3(0, 0, 6.0))
	await wait(0.5)
	_mark("tap ollie")
	await wait(0.05, {"ollie": 1.0})
	await wait(1.0)
	for speed: float in [5.0, 9.0, 14.0]:
		put(Vector3(X, -4.9, 14.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, speed))
		await wait(0.2)
		_mark("%.0f m/s" % speed)
		var end := t + 1.3
		while t < end:
			s.set("velocity", Vector3(0, 0, speed))
			await step()
	print("FILM done=%.2f" % (t - _from))


## Weight: falls by direction and speed, blows, two flips, a crooked way onto a rail. SECS=5, with SCENES=x for all or a list
## of titles. The same inputs in any build, so two builds can be laid side by side.
func _fifth_line() -> void:
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	_from = t
	var all := OS.get_environment("SCENES") == "x"
	var asked := OS.get_environment("SCENES").split(",")
	# [title, speed along the board, speed across it, speed up, reason]
	for row: Array in [["fast", 10.0, 0.0, 0.0, "yaw"], ["side", 6.5, 3.0, 0.0, "balance"], ["slow", 2.5, 0.0, 0.0, "manual"], ["wall", -4.0, 0.5, 1.0, "wall"], ["high", 9.0, 0.0, 3.0, "flip"]]:
		if not all and not String(row[0]) in asked:
			continue
		put(Vector3(X, -4.9, 20.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, maxf(row[1], 5.0)))
		await wait(0.6, {"fwd": 1.0})
		_mark("fall " + row[0])
		s.set("velocity", Vector3(-float(row[2]), row[3], row[1]))
		s.call("force_bail", row[4])
		await wait(1.9)
	if all or "blow" in asked:
		put(Vector3(X, -4.9, 14.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 8.0))
		await wait(0.5)
		_mark("blows")
		for n in 3:
			await wait(0.05, {"attack": 1.0})
			await wait(0.38)
		await wait(0.5)
		put(Vector3(X, -4.9, 14.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 10.0))
		await wait(0.4)
		_mark("blows on the brakes")
		await wait(0.25, {"back": 1.0})
		for n in 2:
			await wait(0.05, {"back": 1.0, "attack": 1.0})
			await wait(0.38, {"back": 1.0})
		await wait(0.4)
	if all or "flip" in asked:
		for fwd: float in [0.0, 1.0]:
			put(Vector3(X, -4.9, 18.0), Vector3.BACK)
			s.set("velocity", Vector3(0, 0, 8.5))
			await wait(0.35)
			_mark("tre flip" if fwd > 0.0 else "kickflip")
			await wait(0.42, {"ollie": 1.0})
			await wait(0.05)
			s.set("_fwd_tap", 0.0)
			await wait(0.04, {"flip": 1.0, "fwd": fwd} if fwd > 0.0 else {"flip": 1.0})
			await wait(1.1)
	if all or "grab" in asked:
		for row: Array in [["indy", "right"], ["tailgrab", "back"], ["melon", ""]]:
			put(Vector3(X, -4.9, 18.0), Vector3.BACK)
			s.set("velocity", Vector3(0, 0, 8.5))
			await wait(0.3, {"ollie": 1.0})
			s.set("velocity", Vector3(0, 9.5, 8.5))
			s.call("_start_air")
			_mark("grab " + row[0])
			await wait(0.06)
			await wait(0.06, {"grab": 1.0, row[1]: 1.0} if row[1] != "" else {"grab": 1.0})
			await wait(0.72, {"grab": 1.0, "left": 1.0})
			await wait(0.9)
	if all or "rail" in asked:
		for aside: float in [0.7, 0.0]:
			put(Vector3(X + aside, -4.9, 70.0), Vector3.BACK)
			s.set("velocity", Vector3(-aside * 0.4, 0, 9.0))
			await wait(0.2)
			_mark("rail, %.1f m aside" % aside)
			await wait(0.3, {"ollie": 1.0})
			var end := t + 2.4
			while t < end:
				var v := {}
				if s.get("state") == GRIND:
					balance(v)
				elif pos().z < 84.0:
					v = {"grind": 1.0}
				await step(v)
	print("FILM done=%.2f" % (t - _from))


## Changes of state and things in the way: swing after swing on the brakes, a fall past a rail's post, off a bank in the air,
## a boardslide and a shove-it off its end. SECS=9, SCENES as above.
func _ninth_line() -> void:
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	_from = t
	var all := OS.get_environment("SCENES") == "x"
	var asked := OS.get_environment("SCENES").split(",")
	if all or "swings" in asked:
		put(Vector3(X, -4.9, 14.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 11.0))
		await wait(0.4)
		_mark("swing after swing on the brakes")
		await wait(0.2, {"back": 1.0})
		for n in 4:
			await wait(0.05, {"back": 1.0, "attack": 1.0})
			await wait(0.31, {"back": 1.0})
		await wait(0.4)
	if all or "post" in asked:
		for aside: float in [0.0, 0.2]:
			put(Vector3(-5.2, 0.15, 1.7 + aside), Vector3.LEFT) # the post of the high rail stands at (-9.3, 1.7)
			s.set("velocity", Vector3(-7.0, 0, 0.0))
			await wait(0.3)
			_mark("fall past a post, %.1f m aside" % aside)
			s.call("force_bail", "yaw")
			await wait(1.9)
	if all or "bank" in asked:
		put(Vector3(X, -4.9, 20.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 8.0))
		await wait(0.4)
		_mark("thrown off, high up")
		s.set("velocity", Vector3(0, 8.5, 8.0))
		s.call("_start_air")
		await wait(0.3)
		s.call("force_bail", "yaw")
		await wait(2.2)
	if all or "slide" in asked:
		put(Vector3(X, -4.9, 70.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.2)
		_mark("boardslide")
		await wait(0.3, {"ollie": 1.0})
		var end := t + 1.5
		while t < end:
			var v := {}
			if s.get("state") == GRIND:
				balance(v)
			elif pos().z < 84.0:
				v = {"grind": 1.0}
				if float(s.get("reach_t")) == 0.0 and pos().z > 76.0:
					v["right"] = 1.0
			await step(v)
		print("  was a ", s.get("grind_kind"))
		await wait(0.1, {"ollie": 1.0})
		await wait(0.05)
		_mark("shove-it off the rail")
		await wait(0.05, {"flip": 1.0, "back": 1.0})
		await wait(1.2)
	print("FILM done=%.2f" % (t - _from))


## Struck by a car as ai/traffic.gd does it (thrown up and away, then the blow), and coming off a bank and a high ledge. SECS=10.
func _tenth_line() -> void:
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	_from = t
	var all := OS.get_environment("SCENES") == "x"
	var asked := OS.get_environment("SCENES").split(",")
	for row: Array in [["front", Vector3(0.35, 0, 2.2), Vector3(0, 0, -11.0)], ["side", Vector3(1.9, 0, -0.5), Vector3(-11.0, 0, 0)], ["behind", Vector3(-0.3, 0, -2.4), Vector3(0, 0, 13.0)]]:
		if not (all or row[0] in asked):
			continue
		put(Vector3(60.0, 0.1, 46.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.4)
		_mark("a car from the " + String(row[0]) if row[0] != "behind" else "a car from behind")
		await wait(0.12, {"ollie": 1.0})
		await wait(0.2)
		var from: Vector3 = row[1]
		var goes: Vector3 = row[2]
		s.call("launch", goes * 0.8 - from.normalized() * 4.0 + Vector3.UP * 6.0)
		s.call("on_hit", 15.0, pos() + from)
		await wait(2.2)
	if all or "bank" in asked:
		put(Vector3(60.0, 0.1, 46.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 8.0))
		await wait(0.4)
		_mark("thrown off a bank")
		s.set("velocity", Vector3(0, 8.5, 8.0))
		s.call("_start_air")
		await wait(0.3)
		s.call("force_bail", "yaw")
		await wait(2.2)
	if all or "ledge" in asked:
		put(Vector3(60.0, 0.1, 46.0), Vector3.BACK)
		await wait(0.3)
		_mark("slowly off a high ledge")
		s.global_position.y += 3.4
		s.set("velocity", Vector3(0, 0, 2.5))
		s.call("_start_air")
		await wait(0.05)
		s.call("force_bail", "balance")
		await wait(2.2)
	print("FILM done=%.2f" % (t - _from))


## Knocked off a rail and off his wheels, a landing saved, the grinds side by side, a plain jump. SECS=7, SCENES as above.
func _seventh_line() -> void:
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	_from = t
	var all := OS.get_environment("SCENES") == "x"
	var asked := OS.get_environment("SCENES").split(",")
	if all or "hit" in asked:
		for row: Array in [["hit on the rail", Vector3(2, 0, -1)], ["hit from ahead", Vector3(0.2, 0, 3)], ["hit from behind", Vector3(0.5, 0, -3)]]:
			var rail: bool = row[0] == "hit on the rail"
			put(Vector3(X, -4.9, 70.0 if rail else 14.0), Vector3.BACK)
			s.set("velocity", Vector3(0, 0, 9.0))
			await wait(0.2)
			if rail:
				await wait(0.3, {"ollie": 1.0})
				var end := t + 2.0
				while t < end and not (s.get("state") == GRIND and pos().z > 81.0):
					await step({"grind": 1.0})
			_mark(row[0])
			s.set("_invuln", 0.0)
			s.call("on_hit", 30.0, pos() + row[1])
			await wait(2.2)
	if all or "stumble" in asked:
		put(Vector3(X, -4.9, 14.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.2)
		await wait(0.3, {"ollie": 1.0})
		_mark("stumble")
		var end := t + 1.2
		while t < end and s.get("state") != GROUND:
			await step({})
		s.emit_signal("stumbled", "yaw")
		await wait(1.2)
	for row: Array in [["50-50", {}], ["nosegrind", {"fwd": 1.0}], ["5-0", {"back": 1.0}], ["smith", {"left": 1.0}], ["boardslide", {}]]:
		if not all and not row[0] in asked and not "grinds" in asked:
			continue
		put(Vector3(X, -4.9, 70.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 8.0))
		await wait(0.2)
		_mark("grind " + row[0])
		await wait(0.3, {"ollie": 1.0})
		var end := t + 2.6
		while t < end:
			var v := {}
			if s.get("state") == GRIND:
				balance(v)
			elif pos().z < 84.0:
				s.set("_fwd_tap", 0.0)
				v = {"grind": 1.0}.merged(row[1])
				if row[0] == "boardslide" and float(s.get("reach_t")) == 0.0 and pos().z > 76.0:
					var was: Vector3 = s.get("velocity")
					s.set("velocity", Vector3(-7.0, was.y, 4.0)) # across the rail
			await step(v)
	if all or "jump" in asked:
		put(Vector3(X, -4.9, 14.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.2)
		_mark("jump")
		await wait(0.4, {"ollie": 1.0})
		await wait(1.3)
	print("FILM done=%.2f" % (t - _from))


func _inputs() -> Dictionary:
	var v := {}
	var z := pos().z
	var state: int = s.get("state")
	steer(v, Vector3(X, 0, z + 14.0))
	if state == GRIND or state == MANUAL:
		balance(v)
	if state != GROUND:
		v.erase("fwd")
	if state == AIR: # or the steering spins him
		v.erase("left")
		v.erase("right")
	if z > 52.0 and z < 66.0 or z > 126.0 and z < 138.0:
		v["manual"] = 1.0
		if z > 126.0 and state == GROUND:
			s.set("_fwd_tap", 0.0)
			v["fwd"] = 1.0
	if _held > 0.0:
		v["ollie"] = 1.0
		_held -= 1.0 / 120.0
		if _held <= 0.0:
			v.erase("ollie")
			_after = _plan[_next - 1][2]
			_after_t = 0.0
	elif _next < _plan.size() and z >= float(_plan[_next][0]) and state == GROUND:
		_held = _plan[_next][1]
		_next += 1
		v["ollie"] = 1.0
	if not _after.is_empty() and state != GROUND:
		_after_t += 1.0 / 120.0
		if _after.has("grind"):
			v["grind"] = 1.0
			if state == GRIND and z > RAIL.y - 3.0 or z > RAIL.y:
				_after = {}
		elif _after.has("flip"):
			if _after_t > 0.05 and _after_t < 0.09:
				if _after.has("fwd"):
					s.set("_fwd_tap", 0.0)
				v.merge(_after, true)
			elif _after_t > 0.2:
				_after = {}
		else: # a half turn, no more
			if absf(float(s.get("spin_deg"))) < 118.0:
				v.merge(_after, true)
			if _after_t > 0.8:
				_after = {}
	return v


func _shoot() -> void:
	var img := root.get_texture().get_image()
	var cam := root.get_camera_3d()
	var at := cam.unproject_position(s.global_position + Vector3.UP * 0.9) * (Vector2(img.get_size()) / root.get_visible_rect().size)
	var side := int(img.get_height() * 0.72)
	img = img.get_region(Rect2i(clampi(int(at.x) - side / 2, 0, img.get_width() - side), clampi(int(at.y) - side / 2, 0, img.get_height() - side), side, side))
	img.resize(300, 300, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	_strip.append(img)


func _save() -> void:
	var out := Image.create(300 * 12, 300 * ceili(_strip.size() / 12.0), false, Image.FORMAT_RGB8)
	for i in _strip.size():
		out.blit_rect(_strip[i], Rect2i(0, 0, 300, 300), Vector2i(i % 12 * 300, i / 12 * 300))
	out.save_png(OS.get_environment("STRIP"))
