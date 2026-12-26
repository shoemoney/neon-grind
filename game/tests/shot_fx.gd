extends "res://tests/play_boss.gd"
## His steel hand and the blaster at 1 m, in the street's own light: from his outside, his front and behind.
##   tools/shot.sh res://tests/shot_fx.gd out.png
## VIEW=perf measures instead what drawing the effects costs the card: in an ordinary fight and in a staged worst
## moment they are switched off and on every 8 frames, so that whatever else the box is doing cancels out. Run it on
## the old tree too: what matters is the difference. Hold both card locks while measuring.

var _cam := Camera3D.new()


func _run() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_cam)
	put((city.get("marks") as Dictionary)["spawn"] + Vector3(0, 0.2, 0))
	await wait(2.0)
	if OS.get_environment("VIEW") == "perf":
		await _perf()
		quit()
		return
	# a copy of him standing at rest, his arms clear of his body: in play one hand is as often as not over the other
	var at_rest: Node3D = (load("res://assets/models/hero.glb") as PackedScene).instantiate()
	root.add_child(at_rest)
	at_rest.global_position = pos() + Vector3(2.0, 0.0, 0.0)
	var hero_body: GDScript = load("res://player/hero_body.gd")
	hero_body.call("dress", at_rest)
	if ResourceLoader.exists("res://assets/models/blaster/blaster.gd"):
		load("res://assets/models/blaster/blaster.gd").call("fit", at_rest)
	var sk: Skeleton3D = at_rest.find_children("*", "Skeleton3D", true, false)[0]
	hero_body.call("pose_hands", sk, 0.25, 0.25)
	var size := 640
	var sheet := Image.create_empty(size * 4, size, false, Image.FORMAT_RGB8)
	var column := 0
	# metres out, round him (0: straight ahead of him), up, how much the picture shows
	for view: Array in [[1.0, 1.57, 0.1, 0.5], [1.0, 0.7, 0.2, 0.5], [1.0, 1.57, 0.1, 0.28], [1.0, 2.5, 0.35, 0.5]]:
		for i in 6:
			await step({})
		await process_frame
		var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand.L")).origin
		var elbow: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("forearm.L")).origin
		at = at.lerp(elbow, 0.3 if view[3] > 0.3 else -0.15)
		# out from his body through the hand, level: straight ahead of that is in front of him
		var outward: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hips")).origin
		outward = Vector3(at.x - outward.x, 0.0, at.z - outward.z).normalized()
		var ahead := outward.rotated(Vector3.UP, -PI * 0.5)
		var from := at + (ahead.rotated(Vector3.UP, view[1]) + Vector3.UP * float(view[2])).normalized() * float(view[0])
		_cam.fov = rad_to_deg(2.0 * atan(float(view[3]) * 0.5 / float(view[0])))
		_cam.look_at_from_position(from, at)
		_cam.current = true
		for i in 3:
			await process_frame
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var w := shot.get_height()
		shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
		shot.resize(size, size, Image.INTERPOLATE_LANCZOS)
		shot.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(shot, Rect2i(0, 0, size, size), Vector2i(size * column, 0))
		column += 1
	sheet.save_png(OS.get_environment("SHOT"))
	quit()


## Everything that an effect has put into the world: pools and one-off nodes beside the game, and VFX bursts.
func _effects() -> Array:
	var out: Array = root.get_children().filter(func(n: Node) -> bool: return n is Node3D and n != main and n != _cam)
	return out + get_nodes_in_group("look_fx")


## ms the card takes more with the effects drawn than without, block by block, and the processor's share of drawing.
func _cost(seconds: float, every: Callable) -> Array:
	var view := root.get_viewport_rid()
	var blocks: Array[float] = []
	var on := 0.0
	var cpu := 0.0
	for i in int(seconds * 60.0):
		every.call(i)
		var phase := i % 16
		var shown := phase < 8
		var hidden: Array = []
		if not shown:
			for n: Node3D in _effects():
				if n.visible:
					n.visible = false
					hidden.append(n)
		await process_frame
		await RenderingServer.frame_post_draw
		for n: Variant in hidden:
			if is_instance_valid(n):
				(n as Node3D).visible = true
		var ms := RenderingServer.viewport_get_measured_render_time_gpu(view)
		if phase == 0:
			on = 0.0
		if phase % 8 >= 3: # the figure lags the frame: the first of a block still belong to the one before
			on += ms / 5.0 * (1.0 if shown else -1.0)
		if phase == 15:
			blocks.append(on)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(view)
	return [blocks, cpu / int(seconds * 60.0)]


func _perf() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var fx: GDScript = load("res://ai/fx.gd")
	var combat: Node = main.get("combat")
	var home := pos()
	g.set("max_hp", 100000.0)
	g.set("hp", 100000.0)
	_cam.look_at_from_position(home + Vector3(5.5, 2.6, 4.5), home + Vector3(-1.0, 0.8, -1.5))
	_cam.current = true
	g.set("camera", _cam)
	if fx.has_method("warm"):
		fx.call("warm", home + Vector3(-1, 1, -2))
		await wait(1.0)
		fx.call("clear")
	# the old effects, made once before they are timed
	for kind in VFX.KINDS:
		VFX.burst(home + Vector3(-1, 1, -2), kind)
	await wait(4.0)
	var brawl: Array[float] = []
	var worst: Array[float] = []
	var cpu := 0.0
	for round_ in 5:
		# an ordinary brawl: a blow twice a second, two men shooting
		var a: Array = await _cost(4.0, func(i: int) -> void:
			if i % 30 == 0:
				fx.call("impact", home + Vector3(-1, 1.2, -2), Vector3(1, 0.3, 0), Color("19b5ff"), 1.0 if i % 60 == 0 else 0.55)
			if i % 12 == 0:
				combat.call("fire_enemy", home + Vector3(-5, 1.4, -5), home + Vector3(3, 1.0, -7), 0.0, 30.0, Color("ff2e88"), "perf"))
		brawl.append_array(a[0])
		await wait(2.0)
		# the worst moment: a blast, burning fuel, four blows and a volley together
		VFX.burst(home + Vector3(-2.0, 0.8, -3.0), "explosion")
		load("res://ai/bottle.gd").call("throw", crowd, home + Vector3(0, 1.6, -6), home + Vector3(-3.5, 0, -1.0), "perf")
		var b: Array = await _cost(2.4, func(i: int) -> void:
			if i % 8 == 0 and i < 60:
				fx.call("impact", home + Vector3(-1, 1.2, -2), Vector3(1, 0.3, 0), Color("19b5ff"), 1.0)
				combat.call("fire_enemy", home + Vector3(-5, 1.4, -5), home + Vector3(3, 1.0, -7), 0.0, 30.0, Color("ff2e88"), "perf"))
		worst.append_array(b[0])
		cpu += b[1] / 5.0
		await wait(7.0)
	brawl.sort()
	worst.sort()
	var mid := func(v: Array[float]) -> float: return v[v.size() / 2]
	print("PERF card ms added by drawing effects: brawl median %.2f p90 %.2f | worst moment median %.2f p90 %.2f (%d, %d blocks); processor drawing in the worst moment %.2f ms" % [
		mid.call(brawl), brawl[int(brawl.size() * 0.9)], mid.call(worst), worst[int(worst.size() * 0.9)], brawl.size(), worst.size(), cpu])
