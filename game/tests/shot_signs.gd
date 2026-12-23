extends SceneTree
## The signs of the side activities from 20, 8, 3.5 and 1.5 m: a Legend Line, a score attack and a job phone.
##   tools/shot.sh res://tests/shot_signs.gd out/p.png

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("ready_to_play"):
		await process_frame
	root.get_node("G").set("missions_done", {"m1": true, "m2": true})
	await main.call("_on_start", false)
	var m: Node = main.get("missions")
	m.call("abort")
	main.get("hud").offset = Vector2(0, 5000) # out of the picture, but alive: it says when signs may show
	await process_frame
	var line: Node3D = m.get("legends").get_children().filter(func(n: Node) -> bool: return n.has_node(^"logo"))[0]
	var rows := [line, (m.get("_rings") as Dictionary)["sa:Diamond Plaza"], (m.get("phones") as Array)[0]]
	var cam := Camera3D.new()
	cam.fov = 62.0
	root.add_child(cam)
	root.get_node("G").set("camera", cam) # the HUD finds the people in this picture
	var sheet := Image.create(480 * 4, 270 * 3, false, Image.FORMAT_RGB8)
	for r in 3:
		var at: Vector3 = (rows[r] as Node3D).global_position
		var i := 0
		for far: float in [20.0, 8.0, 3.5, 1.5]:
			# he stands between the camera and the sign, a step aside; the camera is three metres behind him
			var out := (rows[r] as Node3D).global_basis.z.normalized() if r == 2 else Vector3.BACK
			main.get("skater").call("teleport", at + out * far + out.cross(Vector3.UP) * minf(1.2, far * 0.3) + Vector3.UP * 0.2, -out)
			var until := Time.get_ticks_msec() + 1800 # a sign waits until he has stood for a moment
			while Time.get_ticks_msec() < until:
				await process_frame
				cam.look_at_from_position(at + out * (far + 3.0) + Vector3.UP * 2.0, at + Vector3.UP * 1.7)
				cam.make_current()
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			if far == 20.0:
				img.save_jpg(OS.get_environment("SHOT").get_basename() + "_%d.jpg" % r, 0.92)
			img.resize(480, 270, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 480, 270), Vector2i(480 * i, 270 * r))
			i += 1
	sheet.save_jpg(OS.get_environment("SHOT").get_basename() + "_sheet.jpg", 0.92)
	quit()
