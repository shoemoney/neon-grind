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
