extends "res://tests/play_boss.gd"
## The hero in the real light of the plaza and the yard, standing on his board: his head at 1 m from two sides, him at 3 m
## and at 8 m. One sheet, a row per place.   tools/shot.sh res://tests/shot_hero.gd out/h.png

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
	var hero: Humanoid = null
	for n: Node in main.find_children("*", "Node3D", true, false):
		if n is Humanoid and (n as Humanoid).kind == "hero" and (n as Node3D).is_visible_in_tree() and n.get_viewport() == root:
			hero = n
	var size := 720
	var sheet := Image.create_empty(size * 4, size * 2, false, Image.FORMAT_RGB8)
	var row := 0
	for place: String in ["spawn", "yard"]:
		put((city.get("marks") as Dictionary)[place] + Vector3(0, 0.2, 0))
		await wait(1.5)
		var column := 0
		# distance, side, how much of him the picture shows
		for view: Array in [[1.0, 0.3, 0.36], [1.0, -1.0, 0.36], [3.0, 0.5, 1.1], [8.0, 0.4, 2.6]]:
			for n in 12:
				await step({})
			await process_frame
			var at: Vector3 = hero.face._at.origin + Vector3.UP * (0.02 if view[0] < 2.0 else -0.2 * view[2])
			var ahead: Vector3 = -hero.face._at.basis.z
			ahead = Vector3(ahead.x, 0.05, ahead.z).normalized()
			_cam.fov = rad_to_deg(2.0 * atan(view[2] * 0.5 / float(view[0])))
			_cam.look_at_from_position(at + ahead.rotated(Vector3.UP, view[1]) * float(view[0]), at)
			_cam.current = true
			for n in 2:
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var w := shot.get_height()
			shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(size, size, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(shot, Rect2i(0, 0, size, size), Vector2i(column, row) * size)
			column += 1
		row += 1
	sheet.save_png(OS.get_environment("SHOT"))
	quit()
