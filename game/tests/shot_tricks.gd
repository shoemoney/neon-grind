extends "res://tests/play_boss.gd"
## The tricks the filming bot rarely reaches, in the real city, entered through real inputs, eight pictures
## a second from the game's own camera. One contact sheet per trick in OUTDIR.
##   tools/shot.sh res://tests/shot_tricks.gd x.png OUTDIR=dir [ONLY=smith,rock] [SIDE=1]   ("title" = close-ups)

const CELL := 400
const TICK_S := 1.0 / 120.0
const EVERY := 15 ## physics ticks between pictures: 8 a second
const HALFPIPE := Vector3(132, 0.2, 112)

class Driver extends Node:
	var car: Node3D
	var lane: RefCounted
	var along := 0.0

	func _physics_process(delta: float) -> void:
		along += float(car.get("speed")) * delta
		car.call("set_pose", lane.call("sample", along), lane.call("tangent", along))
		car.call("animate", delta)


var _sheet: Array[Image] = []
var _side: Camera3D


func _run() -> void:
	var only := OS.get_environment("ONLY").split(",", false)
	DirAccess.make_dir_recursive_absolute(OS.get_environment("OUTDIR"))
	if "title" in only:
		await _title()
		quit()
		return
	if not await boot():
		quit(1)
		return
	crowd.call("clear", "")
	var all := {"diamond_drop": _diamond, "wallride": _wallride, "skitch": _skitch, "slow_turn": _slow_turn, "spin": _spin, "stumble_pop": _stumble_pop, "push": _push, "grabs": _grabs, "vert_grabs": _vert_grabs,
		"powerslide": _powerslide, "stumble_yaw": _stumble.bind("yaw"), "stumble_flip": _stumble.bind("flip")}
	for kind: String in ["50-50", "nosegrind", "5-0", "smith", "feeble", "boardslide", "payday"]:
		all[kind] = _grind.bind(kind)
	for kind: String in ["axle_stall", "nose_stall", "tail_stall", "rock", "disaster", "natas"]:
		all[kind] = _stall.bind(kind)
	for title: String in all:
		if not only.is_empty() and not title in only:
			continue
		_sheet.clear()
		g.call("add_heat", -5.0)
		g.set("hp", g.get("max_hp"))
		await (all[title] as Callable).call()
		_save(title)
		await wait(0.2)
	quit()


func _save(title: String) -> void:
	print("%s: %d pictures" % [title, _sheet.size()])
	if _sheet.is_empty():
		return
	var out := Image.create(CELL * 5, CELL * ceili(_sheet.size() / 5.0), false, Image.FORMAT_RGB8)
	for i in _sheet.size():
		out.blit_rect(_sheet[i], Rect2i(0, 0, CELL, CELL), Vector2i(i % 5 * CELL, i / 5 * CELL))
	out.save_png(OS.get_environment("OUTDIR") + "/%s.png" % title)
	out.save_png(OS.get_environment("SHOT"))


func _snap() -> void:
	if OS.has_environment("GRABS"):
		_tell_grab()
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var cam := root.get_camera_3d()
	var at := cam.unproject_position(s.global_position + Vector3.UP * 0.9) * (Vector2(img.get_size()) / root.get_visible_rect().size)
	var side := int(img.get_height() * 0.72)
	img = img.get_region(Rect2i(clampi(int(at.x) - side / 2, 0, img.get_width() - side), clampi(int(at.y) - side / 2, 0, img.get_height() - side), side, side))
	img.resize(CELL, CELL, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	_sheet.append(img)
	if OS.has_environment("TRACE"):
		print("  %d speed %.1f slide %.2f lean %.2f" % [_sheet.size(), s.get("speed"), s.get("slide_angle"), main.get("visual").get("_skid")])


## What the lens gets of a grab: deck length across the picture, how far the board is from the chest.
func _tell_grab() -> void:
	var v: Node3D = main.get("visual")
	var cam := root.get_camera_3d()
	var board: Node3D = v.get("board")
	var across := (board.global_basis.z.normalized() * 0.8)
	var sight := (board.global_position - cam.global_position).normalized()
	var chest: Vector3 = (v.get("hero") as Node3D).get("skeleton").global_transform * ((v.get("hero") as Node3D).get("skeleton") as Skeleton3D).get_bone_global_pose(2).origin
	var apart := board.global_position - chest
	print("  STATE %s t %.2f w %.2f length %.2f apart %.2f give %.2v shift %.2v lean_in %.2f eye %.2v side %.1f tipped %.1f" % [s.get("grab_kind"), v.get("_grab_time"), v.get("_grab"),
		across.slide(sight).length(), apart.slide(sight).length(), v.get("_board_give"), v.get("_reach_shift"), v.get("_lean_in"), v.get("_eye"), v.get("_grab_side"), v.get("_tipped")])


## Drive with `inputs` and take `count` pictures, starting once `begin` says so.
func _film(count: int, inputs: Callable, begin: Callable, limit := 6.0) -> void:
	var ticks := 0
	var end := t + limit
	while _sheet.size() < count and t < end:
		var v: Dictionary = inputs.call()
		await step(v)
		if ticks == 0 and not begin.call():
			continue
		if ticks % EVERY == 0:
			await _snap()
		ticks += 1


func _state() -> int:
	return s.get("state")


## The longest straight, level rail near the plaza that is not up in the sky.
func _rail() -> RefCounted:
	var best: RefCounted = null
	var score := 0.0
	for r: RefCounted in city.get("rails"):
		var a: Vector3 = r.call("sample", 0.0)
		var b: Vector3 = r.call("sample", r.get("length"))
		if r.get("closed") or a.y > 2.5 or absf(a.y - b.y) > 0.3 or a.y < 0.3 or String(r.get("kind")) != "rail":
			continue
		if a.distance_to(b) < float(r.get("length")) * 0.98 or absf(a.x) > 46.0 or absf(a.z) > 46.0:
			continue
		if a.distance_to(b) > score:
			score = a.distance_to(b)
			best = r
	return best


func _grind(kind: String) -> void:
	var r := _rail()
	var a: Vector3 = r.call("sample", 0.0)
	var along: Vector3 = r.call("tangent", 0.5)
	var side := along.cross(Vector3.UP)
	# drop in from just above the end of the rail, across it for a slide
	put(a + along * 1.5 + Vector3.UP * 0.6 - (side * 0.5 if kind == "boardslide" else Vector3.ZERO), along)
	g.call("add_special", 1.0)
	s.set("velocity", along * 8.0 + (side * 1.0 if kind == "boardslide" else Vector3.ZERO))
	s.call("launch", (along + side * 1.6).normalized() * 8.0 + Vector3.UP if kind == "boardslide" else along * 8.0 + Vector3.UP * 1.0)
	var key: String = {"nosegrind": "fwd", "5-0": "back", "smith": "left", "feeble": "right", "payday": "grab"}.get(kind, "")
	await _film(10, func() -> Dictionary:
		var v := {}
		if _state() == GRIND:
			balance(v)
		else:
			v = {"grind": 1.0}
			if key != "":
				v[key] = 1.0
		return v, func() -> bool: return _state() == GRIND, 3.0)
	print("  ", kind, " -> ", s.get("grind_kind"))


func _stall(kind: String) -> void:
	if kind == "natas":
		for r: RefCounted in city.get("rails"):
			if String(r.get("kind")) == "post":
				var p: Vector3 = r.call("sample", 0.0)
				put(p + Vector3(0, 0.9, 1.0), Vector3.FORWARD)
				s.call("launch", Vector3(0, 0.5, -3.0))
				await _film(10, func() -> Dictionary: return {"grind": 1.0}, func() -> bool: return _state() == GRIND, 3.0)
				print("  natas -> ", s.get("grind_kind"))
				return
		print("  no post in the city")
		return
	put(HALFPIPE, Vector3.RIGHT)
	var key: String = {"nose_stall": "fwd", "tail_stall": "back", "rock": "left", "disaster": "right"}.get(kind, "")
	await _film(10, func() -> Dictionary:
		if _state() == GRIND:
			var v := {}
			balance(v)
			v["grind"] = 1.0
			return v
		if s.get("vert"):
			if key == "fwd":
				s.set("_fwd_tap", 0.0)
			return {"grind": 1.0, key: 1.0} if key != "" else {"grind": 1.0}
		return {"fwd": 1.0}, func() -> bool: return _state() == GRIND, 8.0)
	print("  ", kind, " -> ", s.get("grind_kind"))


func _diamond() -> void:
	put(Vector3(0, 0.2, 20), Vector3.FORWARD)
	g.call("add_special", 1.0)
	s.call("launch", Vector3(0, 9, -6))
	await wait(0.15)
	await _film(10, func() -> Dictionary:
		return {"grab": 1.0, "flip": 1.0} if s.get("flip_kind") == "" and _sheet.is_empty() else {}, func() -> bool: return s.get("flip_kind") != "", 3.0)


func _wallride() -> void:
	var dir := Vector3(1, 0, -0.42).normalized()
	put(Vector3(95.5, 0.2, 88.4), dir)
	s.set("velocity", dir * 9.0)
	var start := t
	await _film(10, func() -> Dictionary:
		var v := {"fwd": 1.0}
		if t - start < 0.12:
			v["ollie"] = 1.0
		if _state() == AIR or _state() == 4:
			v["grind"] = 1.0
		return v, func() -> bool: return _state() == 4, 4.0)


## Towed by each kind of car, crawling and flat out, on an empty road: traffic is paused and the one car
## is driven down its lane here. CARS=car_muscle,car_van,car_lux. Also a close-up of the hand.
func _skitch() -> void:
	var picked: PackedStringArray = (OS.get_environment("CARS") if OS.has_environment("CARS") else "car_muscle").split(",")
	var traffic: Node = main.get("traffic")
	traffic.set_physics_process(false)
	for c: Node3D in traffic.get("cars"):
		c.global_position.y = -60.0
		c.reset_physics_interpolation()
	var lane: RefCounted = (city.get("lanes") as Array)[0]
	for type in picked:
		var car: Node3D = load("res://ai/car.gd").new()
		car.call("setup", type)
		traffic.add_child(car)
		for pace: float in [1.5, 17.0]:
			car.set("speed", pace)
			var driver := Driver.new() # moves in the car's own turn of the tick, like the real traffic
			driver.car = car
			driver.lane = lane
			driver.along = 20.0
			car.add_child(driver)
			driver._physics_process(TICK_S)
			car.reset_physics_interpolation()
			var fwd: Vector3 = car.get("forward")
			var at := (car.get("bumper") as Node3D).global_position
			put(Vector3(at.x, 0.15, at.z) - fwd * 0.5, fwd)
			s.set("velocity", fwd * pace)
			for n in 90:
				await step({"interact": 1.0} if n > 1 else {})
			var want := _sheet.size() + 5
			await _film(want, func() -> Dictionary: return {"interact": 1.0}, func() -> bool: return true, 3.0)
			var visual: Node3D = main.get("visual")
			if OS.has_environment("TRACE"):
				for n in 12:
					await step({"interact": 1.0})
					var drawn := car.get_global_transform_interpolated().affine_inverse() * s.get_global_transform_interpolated().origin
					print("  skitch trace %s %.0f: tick gap %.3f, drawn gap %.3f, crouch %.2f bob %.2f shift %s hips %s" % [type, pace, car.to_local(s.global_position).z - float(s.get("_skitch_tail")), drawn.z - float(s.get("_skitch_tail")), s.get("crouch"), visual.get("_bob"), (visual.get("_tow_shift") as Vector3).snappedf(0.01), (visual.get("hero").call("bone_position", "hips") as Vector3).snappedf(0.01)])
			var hero: Node3D = visual.get("hero")
			var hand: Vector3 = hero.global_transform * (hero.call("bone_position", "hand.L") as Vector3)
			var head: Vector3 = car.to_local(hero.global_transform * (hero.call("bone_position", "head") as Vector3))
			var gap: float = car.to_local(s.global_position).z - float(s.get("_skitch_tail"))
			print("  skitch %s at %.1f m/s, state %d: board %.2f m and face %.2f m behind the tail, wrist %.2f m from the ledge at %s" % [type, pace, _state(), gap, head.z - 0.13 - float(s.get("_skitch_tail")), hand.distance_to(visual.get("_grip")), car.to_local(visual.get("_grip")).snappedf(0.01)])
			var close := Camera3D.new()
			close.fov = 40.0
			root.add_child(close)
			close.make_current()
			for n in 6:
				await step({"interact": 1.0})
				var hold: Vector3 = visual.get("_grip")
				var ahead: Vector3 = car.get("forward")
				close.global_position = hold - ahead * 0.6 - ahead.cross(Vector3.UP) * 0.8 + Vector3.UP * 0.4
				close.look_at(hold)
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/hand_%s_%d.png" % [OS.get_environment("OUTDIR"), type, int(pace)])
			close.queue_free()
			(g.get("camera") as Camera3D).make_current()
			driver.free()
			await wait(0.1)
		put(Vector3(0, 0.2, 30))
		await wait(0.1)
		car.queue_free()
	traffic.set_physics_process(true)


## Both saved bad landings: sideways, and with the deck still turning.
func _stumble(reason: String) -> void:
	put(center + Vector3(0, 0.2, 8), Vector3.FORWARD)
	s.set("velocity", Vector3(0, 0, -8))
	s.set("_stumble_at", -99.0)
	await wait(0.2)
	s.call("launch", Vector3(0, 4.5, -8))
	if reason == "yaw":
		s.set("spin_deg", 70.0)
		s.set("heading", Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(70.0)))
	var pressed := [false]
	await _film(10, func() -> Dictionary:
		var down: bool = (s.get("velocity") as Vector3).y < 0.2 # so the deck is a little over half round at touchdown
		if reason == "flip" and down and not pressed[0]:
			pressed[0] = true
			s.call("_start_flip_key", "")
		return {}, func() -> bool: return _state() != AIR or (s.get("velocity") as Vector3).y < (0.2 if reason == "flip" else -3.0), 3.0)
	print("  stumble ", reason, " state ", _state(), " saved ", float(s.get("_stumble_at")) > 0.0)


## A full turn with a flip in it, left then right: who turns first?
func _spin() -> void:
	for way: String in ["left", "right"]:
		put(center + Vector3(0, 0.2, 10), Vector3.FORWARD)
		s.set("velocity", Vector3(0, 0, -8))
		await wait(0.2)
		await wait(0.3, {"ollie": 1.0, way: 1.0})
		s.call("launch", Vector3(0, 9.0, -8))
		var want := _sheet.size() + 10
		var flipped := [false]
		await _film(want, func() -> Dictionary:
			if not flipped[0] and way == "right" and _sheet.size() > want - 8:
				flipped[0] = true
				s.call("_start_flip_key", "")
			return {way: 1.0} if _sheet.size() < want - 4 else {}, func() -> bool: return true, 3.0)


## Every grab off the flat, straight and while turning, two pictures each from the game's own camera.
func _grabs() -> void:
	for turn: String in ["", "right"]:
		for key: String in ["", "right", "left", "fwd", "back"]:
			put(center + Vector3(0, 0.2, 12), Vector3.FORWARD)
			s.set("velocity", Vector3(0, 0, -9))
			await wait(0.5)
			s.call("launch", Vector3(0, 8.0, -9))
			await wait(0.04)
			s.set("_fwd_tap", 0.0)
			await wait(0.02, {"grab": 1.0, key: 1.0} if key != "" else {"grab": 1.0})
			await wait(0.34, {"grab": 1.0, turn: 1.0} if turn != "" else {"grab": 1.0})
			await _snap()
			await wait(0.14, {"grab": 1.0, turn: 1.0} if turn != "" else {"grab": 1.0})
			await _snap()
			await wait(0.5)


## The same over the halfpipe, where he is tipped right over.
func _vert_grabs() -> void:
	for key: String in ["", "right", "left", "fwd", "back"]:
		put(HALFPIPE, Vector3.RIGHT)
		var held := [0.0]
		var want := _sheet.size() + 3
		await _film(want, func() -> Dictionary:
			if s.get("vert") and float(s.get("air_time")) > 0.12:
				if key == "fwd" and held[0] == 0.0:
					s.set("_fwd_tap", 0.0)
				held[0] += TICK_S
				return {"grab": 1.0, key: 1.0} if key != "" and held[0] < 0.05 else {"grab": 1.0}
			return {"fwd": 1.0}, func() -> bool: return held[0] > 0.2, 7.0)


## Popping straight out of a stumble into a grab: the stumble must let go of him.
func _stumble_pop() -> void:
	put(center + Vector3(0, 0.2, 8), Vector3.FORWARD)
	s.set("velocity", Vector3(0, 0, -8))
	await wait(0.2)
	s.set("stumble_t", 1.0)
	s.emit_signal("stumbled", "yaw")
	await wait(0.12)
	s.call("launch", Vector3(0, 7.0, -8))
	await _film(10, func() -> Dictionary: return {"grab": 1.0, "back": 1.0}, func() -> bool: return true, 3.0)


func _powerslide() -> void:
	put(center + Vector3(0, 0.2, 12), Vector3.FORWARD)
	s.set("velocity", Vector3(0, 0, -10))
	await wait(0.2)
	await _film(15, func() -> Dictionary: return {"back": 1.0, "right": 0.6 if _sheet.size() < 2 else 0.0}, func() -> bool: return true, 4.0)


## Seen from beside him, where a deep stance shows.
func _slow_turn() -> void:
	_side = Camera3D.new()
	_side.fov = 45.0
	root.add_child(_side)
	_side.make_current()
	for way: String in ["left", "right"]:
		put(center + Vector3(0, 0.2, 6), Vector3.FORWARD)
		s.set("velocity", Vector3(0, 0, -3.5))
		var want := _sheet.size() + 10
		await _film(want, func() -> Dictionary:
			var side := (s.get("heading") as Vector3).cross(Vector3.UP).normalized()
			_side.global_position = s.global_position + side * (3.0 if way == "left" else -3.0) + Vector3.UP * 1.0
			_side.look_at(s.global_position + Vector3.UP * 0.85)
			return {way: 0.8, "fwd": 1.0 if _sheet.size() % 10 > 5 else 0.0}, func() -> bool: return true, 4.0)
	_side.queue_free()
	(g.get("camera") as Camera3D).make_current()


func _push() -> void:
	put(Vector3(0, 0.2, 30), Vector3.FORWARD)
	await _film(15, func() -> Dictionary: return {"fwd": 1.0}, func() -> bool: return true, 4.0)


## The title screen over time, then the hero's face, hands and jacket up close under its lights.
func _title() -> void:
	await process_frame
	root.get_node("G").set("save_enabled", false)
	change_scene_to_file("res://main.tscn")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	await create_timer(1.0).timeout
	var dir := OS.get_environment("OUTDIR")
	var player: Node3D = root.get_node("G").get("player")
	for i in 12:
		await create_timer(1.3).timeout
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png(dir + "/title_%d.png" % i)
	var game := root.get_camera_3d()
	var cam := Camera3D.new()
	cam.fov = 24.0
	root.add_child(cam)
	cam.attributes = game.attributes
	for layer: Node in current_scene.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false # nothing between the lens and his face
	for view: Array in [["face", Vector3(-0.25, 1.68, 1.5), 1.62], ["chest", Vector3(0.1, 1.35, 2.0), 1.3], ["hands", Vector3(0.0, 1.0, 2.4), 0.95], ["legs", Vector3(0.2, 0.5, 2.8), 0.35]]:
		cam.global_position = player.global_position + view[1]
		cam.look_at(player.global_position + Vector3(0, view[2], 0))
		cam.make_current()
		for n in 10:
			await process_frame
		cam.make_current()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(dir + "/close_%s.png" % view[0])
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
