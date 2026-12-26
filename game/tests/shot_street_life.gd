extends SceneTree
## tools/shot.sh res://tests/shot_street_life.gd out/s.png [ONLY=food,weld]
## Each street scene from the route it is seen from, two moments side by side: <out>_sheet.jpg.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	city.call("build")
	var look: Node = (load("res://look/look.gd") as GDScript).new()
	root.add_child(look)
	look.call("set_mood", "play")
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	var street: Node = city.get_node("CityBlocks").get("life").get("street")
	var only := OS.get_environment("ONLY")
	var list: Array = (street.get("scenes") as Array).filter(func(s: Dictionary) -> bool: return only == "" or str(s.id) in only.split(","))
	var sheet := Image.create(1280, 360 * list.size(), false, Image.FORMAT_RGB8)
	for i in 60:
		await process_frame
	for r in list.size():
		var n: Node3D = list[r].node
		var at := n.global_position
		cam.look_at_from_position(at + n.global_basis * Vector3(1.6, 2.0, 4.6), at + Vector3(0, 1.1, 0))
		for k in 2:
			for i in 80:
				await process_frame
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(640 * k, 360 * r))
	sheet.save_jpg(OS.get_environment("SHOT").get_basename() + "_sheet.jpg", 0.9)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
