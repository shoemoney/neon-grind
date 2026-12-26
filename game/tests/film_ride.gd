extends "res://tests/film_body.gd"
## What lies between the tricks, from the side: coming off a rail, a hop and a big drop, a carve, a manual, standing.
##   godot --fixed-fps 60 --script res://tests/film_ride.gd   OUTDIR=dir [ONLY=exit,hop,drop,carve,manual,stand]
## One picture each 0.1 s; tests/film_body_sheet.py lays an old run over a new one.


func _run() -> void:
	var only := OS.get_environment("ONLY").split(",", false)
	DirAccess.make_dir_recursive_absolute(OS.get_environment("OUTDIR"))
	if not await boot():
		quit(1)
		return
	crowd.set("ambient_gangs", false)
	crowd.set("auto_populate", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_cam)
	_cam.attributes = root.get_camera_3d().attributes
	var all := {"exit": _exit, "hop": _fall.bind(3.0), "drop": _fall.bind(9.0), "carve": _carve, "manual": _roll_manual, "stand": _stand}
	for title: String in all:
		if not only.is_empty() and not title in only:
			continue
		_title = title
		_sheet.clear()
		_ticks = 0
		g.call("add_heat", -5.0)
		g.set("hp", g.get("max_hp"))
		await (all[title] as Callable).call()
		_save()
		await wait(0.5)
	quit()


## Every twelfth tick, without the numbers.
func _see(v: Dictionary) -> void:
	await step(v)
	var at := s.get_global_transform_interpolated().origin
	_cam.look_at_from_position(at + _view + Vector3.UP * 1.25, at + Vector3.UP * 0.8)
	_cam.make_current()
	if _ticks % 12 == 0:
		await _snap()
	_ticks += 1


func _start(speed: float) -> void:
	var fwd := Vector3.FORWARD
	put(center + Vector3(0, 0.2, 12), fwd)
	_side(fwd)
	s.set("velocity", fwd * speed)
	for n in 60:
		await step({})


func _exit() -> void:
	var r := _rail()
	var a: Vector3 = r.call("sample", 0.0)
	var along: Vector3 = r.call("tangent", 0.5)
	put(a + along * 0.3 + Vector3.UP * 0.6, along)
	_side(along, -3.4, 2.0)
	s.set("velocity", along * 6.0)
	s.call("launch", along * 6.0 + Vector3.UP)
	var held := 0.0
	var off := 0
	for n in 500:
		var v := {}
		if _state() == GRIND:
			held += TICK_S
			balance(v)
			if held > 0.7:
				v["ollie"] = 1.0 if held < 0.85 else 0.0
		elif held == 0.0:
			v = {"grind": 1.0}
		else:
			off += 1
		if held > 0.45:
			await _see(v)
		else:
			await step(v)
		if off > 150:
			break


func _fall(up: float) -> void:
	await _start(7.0)
	s.call("launch", Vector3(0, up, -7.0))
	var down := 0
	for n in 500:
		await _see({})
		if _state() != AIR:
			down += 1
		if down > 130:
			break


func _carve() -> void:
	await _start(7.0)
	for n in 420:
		await _see({"fwd": 1.0} if n < 60 else {"left": 1.0} if n < 180 else {"right": 1.0} if n < 300 else {})


func _roll_manual() -> void:
	await _start(6.0)
	for n in 300:
		var v := {}
		if n < 30:
			v["manual"] = 1.0
		if _state() == 3:
			balance(v)
		if n > 200:
			v["ollie"] = 1.0 if n < 220 else 0.0
		await _see(v)


func _stand() -> void:
	await _start(0.0)
	for n in 120 * 6:
		await _see({})
