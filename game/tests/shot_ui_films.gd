extends SceneTree
## Both films from the title page to their own end, in real time: a picture every STEP seconds, then the title that follows.
## Prints how long each ran. Run: LIMIT=400 tools/shot.sh res://tests/shot_ui_films.gd DIR/last.png OUTDIR=DIR

const STEP := 2.0
const CELL := Vector2i(640, 360)


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func grab(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
	img.save_jpg(path, 0.9)


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	root.get_node("G").save_enabled = false
	var dir := OS.get_environment("OUTDIR")
	var menus: Node = current_scene.get("menus")
	menus.has_save_override = 1
	menus.activate()
	for row: String in ["intro", "intro_long"]:
		await create_timer(1.5, true, false, true).timeout
		for i in menus.items.size():
			if menus.items[i].id == row:
				menus.sel = i
		print("FILM %s: page %s, chosen %s" % [row, menus.page, menus.selected_id()])
		menus.activate()
		var began := Time.get_ticks_msec()
		var next := 0.0
		var n := 0
		var last: Array[Image] = [] # the seam: the last frames of the film and the first of the title
		while menus.get("_intro_on") and Time.get_ticks_msec() - began < 150000:
			var t := (Time.get_ticks_msec() - began) / 1000.0
			if t >= next:
				next += STEP
				await grab("%s/%s_%02d.jpg" % [dir, row, n])
				n += 1
			elif t > (37.0 if row == "intro" else 77.0):
				await RenderingServer.frame_post_draw
				last.append(root.get_texture().get_image())
				if last.size() > 4:
					last.pop_front()
			else:
				await process_frame
		print("FILM %s: over after %.1f s, page %s, state %s" % [row, (Time.get_ticks_msec() - began) / 1000.0, menus.page, root.get_node("G").state])
		for i in 4:
			await RenderingServer.frame_post_draw
			last.append(root.get_texture().get_image())
		for i in last.size():
			last[i].convert(Image.FORMAT_RGB8)
			last[i].resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
			last[i].save_jpg("%s/seam_%s_%d.jpg" % [dir, row, i], 0.9)
		await create_timer(1.0, true, false, true).timeout
		await grab("%s/%s_z.jpg" % [dir, row])
		if menus.page == "title_press":
			menus.activate()
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
