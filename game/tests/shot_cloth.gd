extends "res://tests/play_boss.gd"
## The hero's clothes where a player sees them: title, shop, riding, every look the shop sells,
## then close up and across the street.  OUTDIR=folder tools/shot.sh res://tests/shot_cloth.gd folder/done.png   (ONLY=title,shop,... for some)

var _cam := Camera3D.new()
var _dir := ""


func _run() -> void:
	_dir = OS.get_environment("OUTDIR")
	DirAccess.make_dir_recursive_absolute(_dir)
	await process_frame
	seed(2089)
	g = root.get_node("G")
	g.set("save_enabled", false)
	g.call("reset_progress")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while not main.get("ready_to_play"):
		await process_frame
	await _sleep(1.5)
	_press("ui_accept")
	await _sleep(3.0)
	await _shot("title")
	s = main.get("skater")
	city = main.get("city")
	crowd = main.get("crowd")
	s.set("use_virtual_input", true)
	g.set("missions_done", {"m1": true})
	await main.call("_on_start", false)
	var menus: Node = main.get("menus")
	menus.call("close_all")
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	await _sleep(1.0)
	menus.call("open_shop")
	await _sleep(2.0)
	await _shot("shop")
	menus.call("close_all")
	await _sleep(0.6)
	root.add_child(_cam)
	await _colours()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for place: String in ["spawn"]:
		put((city.get("marks") as Dictionary)[place] + Vector3(0, 0.2, 0))
		await _sleep(1.0)
		var chase := root.get_camera_3d()
		for n in 70:
			await step({"throttle": 1.0})
		await _shot("ride_%s" % place)
		for n in 520:
			await step({})
		for layer: Node in root.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = false
		var hero: Humanoid = _hero()
		var ahead: Vector3 = -hero.global_basis.z
		ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
		# name, height looked at, distance, side (radians from his front), height of the picture in metres
		for v: Array in [["jacket", 1.25, 1.0, 0.5, 0.62], ["collar", 1.55, 0.7, 0.45, 0.36], ["back", 1.2, 1.0, 2.8, 0.7], ["legs", 0.55, 1.2, 0.8, 0.9], ["shoes", 0.14, 0.9, 0.9, 0.42], ["arm", 1.2, 1.0, -1.3, 0.62], ["whole", 0.9, 3.0, 0.6, 2.0], ["far", 0.9, 6.0, 0.6, 2.6]]:
			var at: Vector3 = hero.global_position + Vector3.UP * float(v[1])
			var bone := {"jacket": "chest", "collar": "neck", "back": "chest", "legs": "shin.L", "shoes": "foot.L", "arm": "forearm.R", "whole": "hips", "far": "hips"}[v[0]] as String
			if hero.skeleton.find_bone(bone) >= 0:
				at = hero.global_transform * hero.bone_position(bone)
			_cam.fov = rad_to_deg(2.0 * atan(float(v[4]) * 0.5 / float(v[2])))
			_cam.look_at_from_position(at + ahead.rotated(Vector3.UP, v[3]) * float(v[2]), at)
			_cam.current = true
			for n in 40:
				if hero.face:
					hero.face.gaze(0.0, 0.0) # the same head in every run
				await process_frame
			await _shot("%s_%s" % [v[0], place])
		if is_instance_valid(chase):
			chase.current = true
		for layer: Node in root.find_children("*", "CanvasLayer", true, false):
			(layer as CanvasLayer).visible = true
	print("CLOTH done")
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


## Every colour set the shop sells and three of its back prints, on him.
func _colours() -> void:
	var looks: Script = load("res://story/looks.gd")
	var wear: Script = load("res://story/hustle_wear.gd")
	var visual: Node = main.get_node("RiderVisual")
	var was := root.get_camera_3d()
	var hero: Humanoid = _hero()
	var layers := root.find_children("*", "CanvasLayer", true, false)
	for layer: Node in layers:
		(layer as CanvasLayer).visible = false
	var back: Vector3 = hero.global_basis.z
	back = Vector3(back.x, 0.0, back.z).normalized()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var frame := func() -> void:
		var at: Vector3 = hero.global_transform * hero.bone_position("chest")
		_cam.fov = rad_to_deg(2.0 * atan(0.45 / 1.3))
		_cam.look_at_from_position(at + back.rotated(Vector3.UP, 0.4) * 1.3, at)
		_cam.current = true
	for i in int(looks.call("total")):
		visual.call("set_glow", looks.call("suit", i))
		frame.call()
		await _shot("colour_%02d" % i)
	visual.call("set_glow", looks.call("suit", 0))
	for id: String in ["tusk", "viper", "crown"]:
		wear.call("dress_back", hero, id)
		frame.call()
		await _shot("print_%s" % id)
	wear.call("dress_back", hero, "")
	was.current = true
	for layer: Node in layers:
		(layer as CanvasLayer).visible = true


func _hero() -> Humanoid:
	for n: Node in main.find_children("*", "Node3D", true, false):
		if n is Humanoid and (n as Humanoid).kind == "hero" and (n as Node3D).is_visible_in_tree() and n.get_viewport() == root:
			return n
	return null


func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)


func _sleep(secs: float) -> void:
	await create_timer(secs, true, false, true).timeout


func _shot(tag: String) -> void:
	for n in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_dir, tag])
