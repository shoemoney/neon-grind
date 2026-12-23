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
	if OS.has_environment("LIVE"):
		await _live(hero, sheet, size)
		sheet.save_png(OS.get_environment("SHOT"))
		quit()
		return
	for place: String in ["spawn", "yard"]:
		put((city.get("marks") as Dictionary)[place] + Vector3(0, 0.2, 0))
		await wait(1.5)
		var column := 0
		# distance, side, how much of him the picture shows
		var views: Array = [[1.0, 0.3, 0.36], [1.0, -1.0, 0.36], [3.0, 0.5, 1.1], [8.0, 0.4, 2.6]]
		if OS.has_environment("OVER"): # Overclock, as the chase camera has him: his outline must not swallow him
			views = [[4.0, 2.7, 2.2], [4.0, 0.6, 2.2], [8.0, 2.7, 4.0], [8.0, 3.6, 4.0]]
		for view: Array in views:
			for n in 12:
				if OS.has_environment("OVER"):
					g.set("special", 1.0)
					s.set("overclock", true)
				if hero.face:
					hero.face.gaze(0.0, 0.0) # the same head in every run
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
	if OS.has_environment("COST"):
		await _cost(hero)
	sheet.save_png(OS.get_environment("SHOT"))
	quit()


## LIVE=1: the same lens for eleven seconds while he is left alone, a picture every 1.4 s.
func _live(hero: Humanoid, sheet: Image, size: int) -> void:
	put((city.get("marks") as Dictionary)["spawn"] + Vector3(0, 0.2, 0))
	await wait(2.0)
	var at: Vector3 = hero.face._at.origin
	var ahead: Vector3 = -hero.face._at.basis.z
	ahead = Vector3(ahead.x, 0.05, ahead.z).normalized()
	_cam.fov = rad_to_deg(2.0 * atan(0.5 * 0.5 / 1.6))
	_cam.look_at_from_position(at + ahead.rotated(Vector3.UP, 0.25) * 1.6, at)
	_cam.current = true
	for n in 8:
		await wait(1.4)
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var w := shot.get_height()
		shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(size, size, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shot, Rect2i(0, 0, size, size), Vector2i(n % 4, n / 4) * size)


## What the shade in the hollows and the light through the ears cost on the graphics card, his head filling the picture: on
## and off in turn within one run, so another program on the card weighs on both alike.
func _cost(hero: Humanoid) -> void:
	var skin: Array[BaseMaterial3D] = []
	for mi: MeshInstance3D in hero.find_children("*", "MeshInstance3D", true, false):
		for i in mi.get_surface_override_material_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m and m.resource_name.begins_with("hero_head"):
				skin.append(m)
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	_cam.look_at_from_position(hero.face._at.origin - hero.face._at.basis.z * 0.6, hero.face._at.origin)
	var spent := [[], []]
	for turn in 24:
		for m in skin:
			m.ao_enabled = turn % 2 == 0
			m.backlight_enabled = turn % 2 == 0
		for n in 12:
			await process_frame
		for n in 20:
			await process_frame
			(spent[turn % 2] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(view))
	for list: Array in spent:
		list.sort()
	print("COST head: with %.3f ms, without %.3f ms (medians of the whole picture)" % [spent[0][spent[0].size() / 2], spent[1][spent[1].size() / 2]])
