extends "res://tests/play_boss.gd"
## What happens to somebody who comes between the lens and the rider: a brute with his box and shield, a girl with her swords, a
## passer-by under an umbrella, each put in the line and photographed while they go.   tools/shot.sh res://tests/shot_melt.gd out/m.png


func _run() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	put((city.get("marks") as Dictionary)["yard"] + Vector3(0, 0.2, 0))
	await wait(1.2)
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	cam.fov = 62.0
	var hero := pos()
	var eye := hero + Vector3(0.0, 2.3, 6.2)
	cam.look_at_from_position(eye, hero + Vector3.UP * 0.9)
	cam.current = true
	var w := 300
	var sheet := Image.create_empty(w * 8, w * 3, false, Image.FORMAT_RGB8)
	var row := 0
	for kind: String in ["brute", "rider", "ped"]:
		var it: Node3D = _find(kind)
		if it == null:
			print("MELT nobody for ", kind)
			row += 1
			continue
		it.set_physics_process(false)
		it.global_position = hero + Vector3(3.2, 0.0, 2.6)
		it.rotation.y = 0.6
		it.reset_physics_interpolation()
		await wait(0.8)
		Engine.time_scale = float(OS.get_environment("SLOW")) if OS.has_environment("SLOW") else 0.2
		for n in 8:
			# off to the side in the first, then in the line, a frame or two at a time while he goes
			if n > 0:
				it.global_position = hero + Vector3(0.45, 0.0, 2.6)
				it.reset_physics_interpolation()
			for f in 1:
				await process_frame
			await RenderingServer.frame_post_draw
			var shot := root.get_texture().get_image()
			var h := int(shot.get_height() * 0.8)
			var at := cam.unproject_position(it.global_position + Vector3.UP * 1.25) * (shot.get_height() / root.get_visible_rect().size.y)
			var mid := Vector2i(at) - Vector2i(h, h) / 2
			shot = shot.get_region(Rect2i(mid.clamp(Vector2i.ZERO, shot.get_size() - Vector2i(h, h)), Vector2i(h, h)))
			shot.convert(Image.FORMAT_RGB8)
			shot.resize(w, w, Image.INTERPOLATE_LANCZOS)
			print("MELT ", kind, " ", n, " fade ", snappedf(it.get("_fade"), 0.01))
			sheet.blit_rect(shot, Rect2i(0, 0, w, w), Vector2i(n * w, row * w))
		Engine.time_scale = 1.0
		it.queue_free()
		await process_frame
		row += 1
	sheet.save_png(OS.get_environment("SHOT"))
	quit()


## Somebody of the kind who wears what is asked for.
func _find(kind: String) -> Node3D:
	for n in 40:
		var it: Node3D = crowd.call("spawn", kind, pos() + Vector3(3, 0, 2), {"tag": "shot"})
		if it == null:
			return null
		var gear: Array = it.find_children("*", "MeshInstance3D", true, false).map(func(m: Node) -> String: return m.name)
		var brolly: bool = not it.find_children("Brolly", "", true, false).is_empty()
		if kind == "brute" and gear.has("Worn_stacks") and gear.has("Worn_hood") or kind == "rider" and gear.has("Worn_batons") or kind == "ped" and brolly:
			return it
		# kept, out of the way: whoever is freed is dealt again
		it.process_mode = Node.PROCESS_MODE_DISABLED
		it.visible = false
		it.position.y -= 60.0
	return null
