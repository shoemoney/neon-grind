extends SceneTree
## tools/shot.sh res://tests/shot_cars.gd out/c.png
## The four cars on the wet road at speed, braking and indicating: from three quarters ahead, the side and behind.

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
	cam.fov = 55.0
	cam.far = 900.0
	root.add_child(cam)
	cam.current = true
	var CarT: GDScript = load("res://ai/car.gd")
	var kinds := ["car_muscle", "car_van", "car_cop", "car_lux"]
	var sheet := Image.create(1920, 1440, false, Image.FORMAT_RGB8)
	for i in 60:
		await process_frame
	for r in 4:
		var car: Node3D = CarT.new()
		car.call("setup", kinds[r])
		root.add_child(car)
		var at := Vector3(56.5, 0.0, -20.0)
		car.call("set_pose", at, Vector3(0, 0, -1))
		var views := [[Vector3(-2.0, 1.9, -5.4), false, 0], [Vector3(-6.5, 1.6, 0.2), false, 0], [Vector3(-3.0, 2.3, 6.8), true, 1]]
		for k in 3:
			car.set("speed", 11.0)
			car.set("blink", views[k][2])
			cam.look_at_from_position(at + views[k][0], at + Vector3(0, 0.8, 0))
			for i in 58:
				if views[k][1]:
					car.set("speed", maxf(2.0, 11.0 - i * 0.2))
				car.call("animate", 1.0 / 60.0)
				car.call("set_pose", at, Vector3(0, 0, -1))
				await process_frame
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			img.resize(640, 360, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(640 * k, 360 * r))
		car.free()
	sheet.save_jpg(OS.get_environment("SHOT").get_basename() + "_sheet.jpg", 0.92)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
