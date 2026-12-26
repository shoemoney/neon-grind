extends SceneTree
## The six job phones, each from the front, from behind and from the middle of its place.
##   tools/shot.sh res://tests/shot_phones.gd out/p.png

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("ready_to_play"):
		await process_frame
	main.call("_on_start", true)
	main.get("missions").call("abort")
	main.get("hud").visible = false
	var out := OS.get_environment("SHOT").get_basename()
	var cam := Camera3D.new()
	cam.fov = 60.0
	root.add_child(cam)
	var rows: Array[Image] = []
	for phone: Node3D in main.get("missions").get("phones"):
		var row := Image.create(640 * 3, 360, false, Image.FORMAT_RGB8)
		var ahead := phone.global_basis.z
		var i := 0
		for from: Vector3 in [ahead.rotated(Vector3.UP, 0.5) * 3.0 + Vector3.UP * 1.7, -ahead.rotated(Vector3.UP, 0.4) * 3.0 + Vector3.UP * 1.7, ahead * 24.0 + Vector3.UP * 3.0]:
			cam.look_at_from_position(phone.global_position + from, phone.global_position + Vector3.UP * 1.1)
			cam.make_current()
			main.get("skater").call("teleport", phone.global_position + ahead * 1.6 + Vector3.UP * 0.2, -ahead)
			for f in 40:
				await process_frame
				cam.make_current()
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			row.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(640 * i, 0))
			i += 1
		rows.append(row)
	var sheet := Image.create(1920, 360 * rows.size(), false, Image.FORMAT_RGB8)
	for r in rows.size():
		sheet.blit_rect(rows[r], Rect2i(0, 0, 1920, 360), Vector2i(0, 360 * r))
	sheet.save_jpg(out + "_sheet.jpg", 0.9)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
