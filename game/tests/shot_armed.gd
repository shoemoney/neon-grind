extends "res://tests/play_boss.gd"
## Real fighters of the crew with what they hold, close enough to see whether it sits in the hand and on the back:
## upper row standing, lower row in the middle of a blow.   tools/shot.sh res://tests/shot_armed.gd out/a.png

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
	_cam.fov = 34.0
	var at: Vector3 = (city.get("marks") as Dictionary)["yard"]
	put(at + Vector3(0, 0.2, 9.0))
	await wait(1.0)
	var kinds: PackedStringArray = ["brawler", "brawler", "brawler", "brawler", "brawler", "brawler", "gunner", "gunner", "gunner", "gunner", "brute", "brute"]
	var cell := Vector2i(400, 560)
	var sheet := Image.create_empty(cell.x * kinds.size() / 2, cell.y * 4, false, Image.FORMAT_RGB8)
	for i in kinds.size():
		var a: Node3D = crowd.call("spawn", kinds[i], at + Vector3(0, 0.1, -3.0), {"tag": "armed"})
		a.rotation.y = PI
		a.set_physics_process(false)
		a.set_process(false)
		var h := a.get("vis") as Humanoid
		for row in 2:
			if row == 1:
				h.play_action("shoot" if kinds[i] == "gunner" else ["swing_a", "swing_b"][i % 2])
			await wait(0.6 if row == 0 else 0.34)
			var middle := a.global_position + Vector3(0, 1.05 * h.scale.y, 0)
			_cam.look_at_from_position(middle + Vector3(0.9, 0.35, 4.1 if kinds[i] != "brute" else 5.0), middle)
			_cam.current = true
			await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var tall := shot.get_height()
			var wide := tall * cell.x / cell.y
			shot = shot.get_region(Rect2i((shot.get_width() - wide) / 2, 0, wide, tall))
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
			sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, cell), Vector2i(i % 6, i / 6 * 2 + row) * cell)
		a.set("tag", "gone") # he keeps his look, or the next one would get it again
		a.position.y -= 30.0
	sheet.save_png(OS.get_environment("SHOT"))
	quit()
