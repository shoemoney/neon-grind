extends "res://tests/play_boss.gd"
## The frame-time cuts that a picture cannot show, held in place: what is drawn as one piece stays one piece, what nobody
## sees is put away and comes back, and whoever dozes wakes. Headless, a few seconds.
##   godot --headless --fixed-fps 60 --path . --script res://tests/perf_guard.gd

var _bad := 0


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var sight: Object = (main.get("rig") as Node).get("_sight")
	_check(sight != null and sight.call("done"), "the camera has learned the whole city before anybody plays")
	for i in 120:
		await process_frame
	var live := root.find_children("*", "PhysicalBoneSimulator3D", true, false).filter(func(n: Node) -> bool: return (n as PhysicalBoneSimulator3D).active)
	_check(live.is_empty(), "no idle ragdoll simulator runs (%d do)" % live.size())

	var traffic: Node = main.get("traffic")
	var car: Node3D = (traffic.get("cars") as Array)[0]
	var meshes := car.find_children("*", "MeshInstance3D", true, false).size()
	_check(meshes <= 14, "a car is at most 14 meshes (%d)" % meshes)
	var hottest := 0.0
	for n: Node in car.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var m := (mi.material_override if mi.material_override else mi.mesh.surface_get_material(i)) as StandardMaterial3D
			if m:
				hottest = maxf(hottest, m.albedo_color.r)
	_check(hottest > 0.5 and hottest < 3.0, "welded lamps are still dimmed like the parts they were (red %.2f, uncapped 6)" % hottest)

	var phones := (main.get("missions") as Node).find_children("*", "Node3D", true, false).filter(func(n: Node) -> bool: return n.has_node(^"post/lamps"))
	var parts := (phones[0] as Node).get_node(^"post").find_children("*", "MeshInstance3D", true, false).size() if not phones.is_empty() else -1
	_check(parts > 0 and parts <= 10, "a fixer's phone is a handful of meshes (%d)" % parts)

	var cam := root.get_camera_3d()
	traffic.set_physics_process(false)
	var rig: Node = cam.get_parent()
	rig.set_process(false)
	cam.look_at_from_position(Vector3(0, 3, 0), Vector3(0, 3, -10))
	car.global_position = Vector3(40, 0.1, 40) # behind, and well away from him (he stands at the spawn)
	await process_frame
	await process_frame
	var away := car.visible
	car.global_position = Vector3(0, 0.1, -20)
	await process_frame
	await process_frame
	_check(not away and car.visible, "a car behind the lens is not drawn, one in front is (behind %s, ahead %s)" % [away, car.visible])

	var fans: Array = (crowd.get("audience") as Node).get("fans")
	for i in 1200:
		if not fans.is_empty():
			break
		await physics_frame
	for i in 240:
		await physics_frame
	var asleep := fans.filter(func(f: Node) -> bool: return not f.is_physics_processing())
	_check(not asleep.is_empty(), "calm fans further off doze (%d of %d)" % [asleep.size(), fans.size()])
	if not asleep.is_empty():
		var fan: Node3D = asleep[0]
		fan.call("take_hit", 1.0, Vector3(3, 0, 0), "player")
		await physics_frame
		await physics_frame
		_check(fan.is_physics_processing(), "a knock wakes him (mode %s)" % fan.get("mode"))

	print("RESULT: ", "all passed" if _bad == 0 else "FAIL (%d)" % _bad)
	quit(mini(_bad, 1))


func _check(ok: bool, what: String) -> void:
	_bad += int(not ok)
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
