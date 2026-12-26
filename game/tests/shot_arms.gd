extends "res://tests/play_boss.gd"
## His two arms, big: title, standing, a grind, a push, a grab, close on each hand, and the chase camera at 640x360.
## Runs on any build of the game, so two of them can be laid side by side.
##   OUTDIR=folder tools/shot.sh res://tests/shot_arms.gd folder/done.png     (ONLY=title,stand,close,chase,push,grind,grab,punch,coats,hero)

const X := -129.5

var _cam := Camera3D.new()
var _dir := ""
var _frames := 3 ## drawn before a picture is taken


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
	if _want("title"):
		await _shot("title")
	s = main.get("skater")
	city = main.get("city")
	crowd = main.get("crowd")
	s.set("use_virtual_input", true)
	g.set("missions_done", {"m1": true})
	await main.call("_on_start", false)
	(main.get("menus") as Node).call("close_all")
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_cam)
	var spawn: Vector3 = (city.get("marks") as Dictionary)["spawn"] + Vector3(0, 0.2, 0)
	put(spawn)
	await wait(5.0)
	if _want("chase"):
		await _shot("chase_stand")
		await wait(0.9, {"fwd": 1.0})
		await _shot("chase_push")
		var small := root.get_texture().get_image()
		small.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		small.save_png("%s/chase_small.png" % _dir)
		put(spawn)
		await wait(5.0)
	_hud(false)
	if _want("stand"):
		await _look("stand_front", "chest", 0.35, 2.1, 1.05, -0.08)
		await _look("stand_right", "chest", -1.25, 2.1, 1.05, -0.08)
		await _look("stand_left", "chest", 1.35, 2.1, 1.05, -0.08)
		await _look("stand_back", "chest", 2.75, 2.1, 1.05, -0.08)
		await _look("whole", "hips", 0.45, 3.0, 2.0, 0.0)
	if _want("close"):
		await _look("hand_r", "hand.R", -0.9, 0.9, 0.46, 0.04)
		await _look("hand_r_back", "hand.R", -2.0, 0.9, 0.46, 0.04)
		await _look("elbow_r", "forearm.R", -1.4, 0.9, 0.62, -0.05)
		await _look("hand_l", "hand.L", 0.9, 0.9, 0.46, 0.04)
		await _look("elbow_l", "forearm.L", 1.4, 0.9, 0.62, -0.05)
		await _look("hand_l_front", "hand.L", 0.2, 0.9, 0.5, 0.04)
		await _look("arm_l", "forearm.L hand.L", 1.15, 1.1, 0.56, -0.02)
		var arms := _hero().find_children("Blaster", "MeshInstance3D", true, false) # an older build has none
		var chrome: MeshInstance3D = arms[0] if not arms.is_empty() else MeshInstance3D.new()
		var was := root.get_camera_3d()
		_cam.current = true # still on that view; frozen, so that only the arm differs
		paused = true
		await _shot("arm_l_on")
		chrome.visible = false
		await _shot("arm_l_off")
		chrome.visible = true
		paused = false
		was.current = true
		s.emit_signal("blasted") # the gun comes out for this one
		await _look("arm_gun", "forearm.L hand.L", 1.15, 1.1, 0.56, -0.02)
	if _want("coats"):
		var looks: Script = load("res://story/looks.gd")
		var visual: Node = main.get_node("RiderVisual")
		for i: int in [1, 5, 11]:
			visual.call("set_glow", looks.call("suit", i))
			await _look("coat_%02d" % i, "chest", -1.15, 2.1, 1.05, -0.08)
		visual.call("set_glow", looks.call("suit", 0))
	if _want("push"):
		put(Vector3(X, -4.9, 20.0), Vector3.BACK)
		await wait(1.3)
		var n := 0
		var end := t + 2.4
		var next := t + 0.35
		while t < end:
			await step({"fwd": 1.0})
			if t >= next:
				await _look("push_%d" % n, "chest", -0.9 if n % 2 == 0 else 0.8, 2.4, 1.45, -0.12, false)
				n += 1
				next += 0.33
	if _want("grind"):
		put(Vector3(X, -4.9, 71.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.16)
		await wait(0.2, {"ollie": 1.0})
		var n := 0
		var end := t + 2.4
		var next := t + 0.6
		while t < end:
			var v := {}
			if s.get("state") == GRIND:
				balance(v)
			elif pos().z < 84.0:
				v = {"grind": 1.0}
			await step(v)
			if t >= next:
				await _look("grind_%d" % n, "chest", [0.6, -0.7, 0.2, -2.3][n % 4], 2.4, 1.45, -0.05, false)
				n += 1
				next += 0.4
	if _want("grab"):
		put(Vector3(X, -4.9, 20.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.5)
		s.call("launch", Vector3(0, 7.6, 9.0))
		await wait(0.1)
		await wait(0.4, {"grab": 1.0})
		await _look("grab", "chest", -0.8, 2.4, 1.5, -0.15, false)
		await _look("grab_left", "chest", 1.0, 2.4, 1.5, -0.15, false)
		await wait(1.2)
	if _want("punch"):
		put(Vector3(X, -4.9, 20.0), Vector3.BACK)
		await wait(2.0)
		var n := 0
		await step({"attack": 1.0})
		var end := t + 0.7
		var next := t + 0.08
		while t < end:
			await step({})
			if t >= next:
				await _look("punch_%d" % n, "chest", 0.9, 2.4, 1.45, -0.05, false)
				n += 1
				next += 0.11
	if "hero" in OS.get_environment("ONLY").split(","): # one big picture: moments of a grind, each from several sides
		put(Vector3(X, -4.9, 71.0), Vector3.BACK)
		s.set("velocity", Vector3(0, 0, 9.0))
		await wait(0.16)
		await wait(0.2, {"ollie": 1.0})
		var n := 0
		var end := t + 2.6
		var next := t + 0.5
		_frames = 30 # the camera jumps: let the picture stop smearing
		root.content_scale_size = Vector2i(1920, 1080) # 1080 lines, whatever the screen leaves the window
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		while t < end:
			var v := {}
			if s.get("state") == GRIND:
				balance(v)
			elif pos().z < 84.0:
				v = {"grind": 1.0}
			await step(v)
			if t >= next:
				paused = true
				for side: float in [0.3, 0.75, 1.2, 1.65]:
					await _look("hero_%d_%02d" % [n, int(side * 10.0)], "chest forearm.L", side, 2.2, 1.12, -0.04, false)
					paused = true
				paused = false
				n += 1
				next += 0.35
	_hud(true)
	print("ARMS done")
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _want(part: String) -> bool:
	var only := OS.get_environment("ONLY")
	return only == "" or part in only.split(",")


func _hud(on: bool) -> void:
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = on


## A still of him from `side` radians off his front, `high` metres of him tall, round a bone.
func _look(tag: String, bone: String, side: float, far: float, high: float, down: float, settle := true) -> void:
	var was := root.get_camera_3d()
	var hero := _hero()
	var ahead: Vector3 = -hero.global_basis.z
	ahead = Vector3(ahead.x, 0.0, ahead.z).normalized()
	_cam.current = true
	if settle:
		for n in 20:
			if hero.face:
				hero.face.gaze(0.0, 0.0)
			await process_frame
	paused = true # he shifts his weight, and a man at speed is gone before the shutter falls
	var at := Vector3.ZERO # one bone, or half way between two
	for one in bone.split(" "):
		at += hero.global_transform * hero.bone_position(one) / bone.split(" ").size()
	at.y += down
	_cam.fov = rad_to_deg(2.0 * atan(high * 0.5 / far))
	_cam.look_at_from_position(at + ahead.rotated(Vector3.UP, side) * far + Vector3.UP * far * 0.06, at)
	await _shot(tag)
	paused = false
	was.current = true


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
	for n in _frames:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_dir, tag])
