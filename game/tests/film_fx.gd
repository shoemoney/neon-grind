extends "res://tests/play_boss.gd"
## Every effect in the real street: blows (light, heavy, knock-out), coin shots, a rifle burst into a wall, a fire
## bottle that burns out, an explosion near and one up the street.
##   SCRIPT=res://tests/film_fx.gd LIMIT=600 tools/film.sh out.mp4 fx 1

var _cam := Camera3D.new()
var _fps := 60.0
var _cut := 0


func _run() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.set("auto_variants", false)
	crowd.call("clear", "")
	g.set("max_hp", 100000.0)
	g.set("hp", 100000.0)
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = 58.0
	root.add_child(_cam)
	var home: Vector3 = (city.get("marks") as Dictionary)[OS.get_environment("MARK") if OS.has_environment("MARK") else "spawn"]
	put(home + Vector3(0, 0.2, 0))
	await wait(2.0)
	home = pos()
	var to_wall := Vector3(-0.866, 0.0, 0.5) # open ground before the plaza's steps: nothing stands in front of the lens
	var side := to_wall.cross(Vector3.UP).normalized()
	print("BOT home ", home)
	put(home, to_wall)
	await wait(1.0)
	_shoot_from(home - to_wall * 0.6 + side * 3.6 + Vector3.UP * 1.7, home + to_wall * 0.9 + Vector3.UP * 0.9)
	await wait(0.3)
	_cut = Engine.get_process_frames()
	print("FILM cut=%.2f" % (_cut / _fps))
	await _blows(home, to_wall)
	# shots want a wall that stands: the market street's, ten metres to each side of its mark
	var street: Vector3 = (city.get("marks") as Dictionary)["neon_row"]
	var into := Vector3.RIGHT
	put(street + Vector3(0, 0.2, 0), into)
	await wait(2.5)
	street = pos()
	await _coins(street, into, into.cross(Vector3.UP).normalized(), 10.0)
	await _rifle(street, into, into.cross(Vector3.UP).normalized(), 10.0)
	put(home, to_wall)
	await wait(2.0)
	await _bottle(home, to_wall, side)
	await _near(home, to_wall, side)
	await _far(home, to_wall, side)
	_at("end")
	print("FILM done")
	quit()


func _at(what: String) -> void:
	print("BOT t ", what, " ", "%.2f" % ((Engine.get_process_frames() - _cut) / _fps))


func _shoot_from(at: Vector3, look: Vector3) -> void:
	_cam.look_at_from_position(at, look)
	_cam.current = true
	g.set("camera", _cam)


func _man(at: Vector3, facing: Vector3, hp: float = 1000.0, kind := "thug", opts := {}) -> Node3D:
	var a: Node3D = crowd.call("spawn", kind, at, opts.merged({"tag": "film"}))
	a.set("hp", hp)
	a.set("max_hp", hp)
	a.rotation.y = atan2(-facing.x, -facing.z)
	return a


func _blows(home: Vector3, ahead: Vector3) -> void:
	_at("blows")
	var combat: Node = main.get("combat")
	for row: Array in [["light", 14.0, 1000.0], ["heavy", 55.0, 1000.0], ["knockout", 200.0, 30.0]]:
		crowd.call("clear", "film")
		put(home, ahead)
		var man := _man(home + ahead * 1.35 + Vector3(0, 0.1, 0), -ahead, row[2])
		await wait(0.9)
		man.global_position = home + ahead * 1.35
		_at("hit_" + str(row[0]))
		combat.set("strike", "light" if row[0] == "light" else "heavy")
		var push := ahead * (4.0 if row[0] == "light" else 9.0) + Vector3.UP * 2.0
		man.call("take_hit", row[1], push, "bash")
		# what Actor.take_hit asks for when the board is really swung (there is no swing here to give it a fist)
		load("res://ai/fx.gd").call("impact", man.global_position + Vector3.UP * 1.25 - ahead * 0.3, push, Color("19b5ff"), clampf(0.45 + float(row[1]) / 160.0, 0.55, 1.0))
		await wait(1.3)
	# and the board itself, as it is played
	for i in 2:
		crowd.call("clear", "film")
		put(home, ahead)
		_man(home + ahead * 1.6 + Vector3(0, 0.1, 0), -ahead, 1000.0 if i < 1 else 20.0)
		await wait(0.5)
		_at("bash%d" % i)
		await step({"attack": true})
		await wait(0.75)
	crowd.call("clear", "film")


func _coins(home: Vector3, ahead: Vector3, side: Vector3, reach: float) -> void:
	_at("coins")
	put(home, ahead)
	var combat: Node = main.get("combat")
	_shoot_from(home - ahead * 0.8 + side * 3.4 + Vector3.UP * 1.9, home + ahead * 2.4 + Vector3.UP * 0.9)
	await wait(0.5)
	# into the wall: ricochets and coins left lying
	for i in 5:
		combat.set("ammo", 12)
		_at("coin_wall%d" % i)
		combat.call("do_blast")
		await wait(0.32)
	await wait(0.8)
	var man := _man(home + ahead * 6.0 + side * -0.4, -ahead, 60.0)
	await wait(0.4)
	for i in 4:
		combat.set("ammo", 12)
		_at("coin_man%d" % i)
		combat.call("do_blast")
		await wait(0.34)
	await wait(0.9)
	crowd.call("clear", "film")


func _rifle(home: Vector3, ahead: Vector3, side: Vector3, reach: float) -> void:
	_at("rifle")
	var combat: Node = main.get("combat")
	var struck := home + ahead * reach
	var muzzle_at := struck - ahead * 4.6 + side * 2.0 + Vector3.UP * 1.4
	_shoot_from(struck - ahead * 7.0 - side * 1.6 + Vector3.UP * 2.2, struck - ahead * 2.4 + side * 1.1 + Vector3.UP * 0.9)
	put(home - ahead * 2.0, ahead)
	var gunner := _man(muzzle_at - Vector3.UP * 1.3, ahead - side * 0.4, 1000.0, "thug", {"variant": "gunner"})
	await wait(1.0)
	for burst in 2:
		for i in 5:
			var from: Vector3 = gunner.call("muzzle") if is_instance_valid(gunner) else muzzle_at
			var aim := home + ahead * reach + side * (-1.1 + i * 0.45 + burst * 0.2) + Vector3.UP * (0.7 + 0.28 * (i % 3) + burst * 0.3)
			_at("shot%d_%d" % [burst, i])
			combat.call("fire_enemy", from, aim, 0.0, 30.0, Color("ff2e88"), "film")
			await wait(0.13)
		await wait(0.9)
	await wait(0.6)
	crowd.call("clear", "film")


func _bottle(home: Vector3, ahead: Vector3, side: Vector3) -> void:
	_at("bottle")
	put(home - ahead * 3.0, ahead)
	var at := home + ahead * 1.6
	_shoot_from(home - ahead * 2.0 + side * 3.8 + Vector3.UP * 2.1, at + Vector3.UP * 0.6)
	await wait(0.6)
	_at("thrown")
	load("res://ai/bottle.gd").call("throw", crowd, at + ahead * 5.0 - side * 2.0 + Vector3.UP * 1.6, at, "film")
	await wait(5.4)


func _near(home: Vector3, ahead: Vector3, side: Vector3) -> void:
	_at("near")
	put(home - ahead * 3.0 + side * 2.0, ahead)
	var at := home + ahead * 2.0 + Vector3.UP * 0.6
	_shoot_from(home - ahead * 5.5 + side * 2.5 + Vector3.UP * 2.3, at + Vector3.UP * 0.9)
	await wait(0.8)
	_at("boom")
	VFX.burst(at, "explosion")
	main.get("missions").call("play_sfx", "explosion")
	await wait(4.0)


func _far(home: Vector3, ahead: Vector3, side: Vector3) -> void:
	_at("far")
	# the longest clear view from here
	var best := ahead
	var most := 0.0
	for i in 24:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / 24.0)
		var from := home + Vector3.UP * 5.0
		var q := PhysicsRayQueryParameters3D.create(from, from + d * 120.0 + Vector3.UP * 6.0, 1)
		var hit := root.get_world_3d().direct_space_state.intersect_ray(q)
		var m: float = 120.0 if hit.is_empty() else (hit.position as Vector3).distance_to(from)
		if m > most:
			most = m
			best = d
	var spot := home + best * clampf(most - 4.0, 55.0, 75.0) + Vector3.UP * 9.0
	print("BOT far view clear for ", most, " m, blast at ", spot)
	_shoot_from(home - best * 2.0 + Vector3.UP * 3.0, spot + Vector3.UP * 2.0)
	_cam.fov = 45.0
	await wait(0.8)
	_at("farboom")
	VFX.burst(spot, "explosion")
	await wait(3.0)
