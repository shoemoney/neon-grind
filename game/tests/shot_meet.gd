extends "res://tests/play_boss.gd"
## What passers-by do when the hero meets them: rolls close by, runs into one, falls beside them. The game's own people with their
## own minds, the hero with his own physics. Twelve stills of each, 0.15 s apart, in one sheet;
## "cheer" is a knot of six, close together, who have just seen a trick.
##   tools/shot.sh res://tests/shot_meet.gd out/m.png [CASE=pass,hit,fall,air,cheer] [SEED=n] [NG_PEOPLE=0]      writes m_pass.jpg ...

const LANE := {"pass": 1.15, "hit": 0.0, "fall": 1.6, "air": 1.3, "cheer": 2.6}


func _run() -> void:
	if OS.get_environment("NG_PEOPLE") == "0":
		(load("res://player/people.gd") as GDScript).set("off", true)
	if not await boot():
		quit(1)
		return
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 46.0
	root.add_child(cam)
	var walk: Rail = null
	var near := Vector3(-121, 0, -57) # the pavement along the Cut: flat, lit and open to one side
	for w: Rail in city.get("walks"):
		if walk == null or float(w.closest(near).gap) < float(walk.closest(near).gap):
			walk = w
	var from: float = walk.closest(near).dist
	var mid := walk.sample(from)
	var along := walk.tangent(from)
	var side := Vector3(-along.z, 0, along.x)
	if side.dot(near - mid) < 0.0:
		side = -side
	var out := OS.get_environment("SHOT").get_basename()
	for case: String in (OS.get_environment("CASE") if OS.has_environment("CASE") else "pass,hit,fall,air").split(","):
		seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 3)
		crowd.call("clear", "")
		for i in 6 if case == "cheer" else 4:
			var p: Vector3 = mid + along * ([-2.4, 0.0, 1.5, 3.4][i]) + side * [-0.2, 0.0, -1.1, 0.2][i] if case != "cheer" else mid + along * (i / 2 * 1.1) + side * (i % 2 * 0.8 - 0.4)
			p.y = (load("res://ai/ai_util.gd") as GDScript).call("ground_y", crowd, p)
			crowd.call("spawn", "ped", p, {"tag": "civ", "post": p, "cluster": 0, "yaw": i * 1.9})
		cam.current = true
		cam.look_at_from_position(mid + side * 7.6 - along * 3.4 + Vector3.UP * 1.9, mid + along * 0.8 + Vector3.UP * 0.8)
		if case == "hit":
			for a: Node3D in crowd.get("actors"):
				a.set("_nerve", 0.0)
		put(mid - along * 40.0 + Vector3.UP * 0.2, along)
		await wait(2.5)
		var at := mid - along * 9.0 + side * float(LANE[case])
		put(at + Vector3.UP * (0.15 if case != "air" else 1.4), along)
		s.set("velocity", along * 8.5 + (Vector3.UP * 6.0 if case == "air" else Vector3.ZERO))
		var sheet: Array[Image] = []
		var t0 := t
		var bailed := false
		while sheet.size() < 12:
			await step({"fwd": 1.0})
			if case == "cheer" and sheet.is_empty() and not bailed:
				bailed = true
				for a: Node3D in crowd.get("actors"):
					a.call("cheer")
			cam.current = true
			var gone := (pos() - mid).dot(along)
			if case == "fall" and not bailed and gone > -2.5:
				bailed = true
				s.call("force_bail", "test")
			if t - t0 > 0.55 + sheet.size() * (0.25 if case in ["fall", "cheer"] else 0.15):
				await RenderingServer.frame_post_draw
				var im := root.get_texture().get_image()
				im.resize(640, 360, Image.INTERPOLATE_LANCZOS)
				sheet.append(im)
		var all := Image.create_empty(640 * 3, 360 * 4, false, sheet[0].get_format())
		for i in 12:
			all.blit_rect(sheet[i], Rect2i(0, 0, 640, 360), Vector2i(i % 3 * 640, i / 3 * 360))
		all.save_jpg("%s_%s.jpg" % [out, case], 0.9)
	Image.create_empty(8, 8, false, Image.FORMAT_RGB8).save_png(OS.get_environment("SHOT"))
	quit()
