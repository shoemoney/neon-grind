extends SceneTree
## The way marker over the real city: a target all round him, the camera level and looking down, then the first step
## of the first mission that sends him somewhere. One picture each.
## Run: RES=1280x720 tools/shot.sh res://tests/shot_ui_way.gd DIR/last.png OUTDIR=DIR

var G: Node
var main: Node
var dir := ""


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func rest(sec: float) -> void:
	await create_timer(sec, true, false, true).timeout


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [dir, name], 0.9)


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	main = current_scene
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("OUTDIR")
	var hud: Node = main.get("hud")
	var missions: Node = main.get("missions")
	var sk: Node3D = main.get("skater")
	# The scout's case: the first mission, from its start, until a step's target is out of view.
	G.missions_done = {}
	await main.call("_on_start", true)
	await rest(2.5)
	var last := ""
	G.connect("mission_objective", func(t: String, _p: float) -> void: last = t)
	sk.use_virtual_input = true
	var hold := func(keys: Dictionary, sec: float) -> void:
		sk.virtual_input = keys
		await rest(sec)
	# Push, ollie, flip: the first three steps, as fast as they come.
	for i in 8:
		if last.contains("rail"):
			break
		await hold.call({"fwd": 1.0}, 0.5)
		await hold.call({"ollie": 1.0}, 0.35)
		await hold.call({}, 0.12)
		await hold.call({"flip": 1.0}, 0.1)
		await hold.call({}, 0.9)
	print("WAY step=%s way=%s" % [last.replace("\n", " | "), hud.way])
	await shot("m1_a_start")
	# Then he turns the wrong way, like somebody lost.
	for i in 5:
		await hold.call({"fwd": 1.0, "left": 1.0}, 0.55)
		print("WAY step=%s way=%s" % [last.replace("\n", " | "), hud.way])
		await shot("m1_b_%d" % i)
	sk.virtual_input = {}
	missions.abort()
	missions.set_process(false)
	missions.set_physics_process(false)
	G.missions_done = {"m1": true}
	for look: String in ["level", "down"]:
		sk.call("teleport", Vector3(0, 0.3, 38), Vector3.FORWARD)
		await rest(1.2)
		if look == "down":
			sk.virtual_input = {"cam_down": 1.0}
			Input.action_press("cam_down")
			await rest(0.6)
		for i in 8:
			var a := TAU * i / 8.0
			var ahead: Vector3 = -G.camera.global_basis.z
			var yaw := atan2(-ahead.x, -ahead.z)
			G.emit_signal("waypoint_changed", true, sk.global_position + Basis(Vector3.UP, yaw - a) * Vector3(0, 0, -30))
			hud.set("waypoint_name", "RAIL")
			await rest(0.45)
			await shot("%s_%03d" % [look, i * 45])
		Input.action_release("cam_down")
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
