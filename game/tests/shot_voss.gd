extends "res://tests/play_boss.gd"
## Voss on his throne from close by: <out>/voss_1.png ... lounging, gesturing, leaning in.
## FAR=1: standing in the duel instead, the same moment from 1.6, 6, 12 and 20 m, as sharp as the game shows him: <out>/far.png


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_base_dir()
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	if OS.has_environment("FAR"):
		await _far(out)
		return
	await play_for(2.5)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 40.0
	for i in 6:
		await play_for(0.55)
		var b := boss.global_transform
		var side := 0.75 if i % 2 == 0 else -0.6
		cam.look_at_from_position(b.origin + b.basis * Vector3(side * 5.0, 2.6, -7.0), b.origin + Vector3.UP * 1.9)
		cam.current = true
		await process_frame
		await save("%s/voss_%d.png" % [out, i + 1])
	quit()


func _far(out: String) -> void:
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	await wait(0.6)
	boss.call("_resume", 2)
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	var vis: Node3D = boss.get("vis")
	boss.rotation = Vector3(0, PI, 0)
	vis.rotation = Vector3.ZERO
	vis.call("locomotion", 0.0, 0.1)
	for n in 60:
		vis.call("advance", 1.0 / 60.0)
	put(center + Vector3(14, 0.2, -4))
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	cam.fov = 60.0
	var sheet := Image.create_empty(1920, 540, false, Image.FORMAT_RGB8)
	var ahead := -vis.global_basis.orthonormalized().z.rotated(Vector3.UP, 0.35)
	var column := 0
	for far: float in [1.6, 6.0, 12.0, 20.0]:
		var head: Vector3 = vis.global_transform * (vis.call("bone_position", "head") as Vector3)
		var chest: Vector3 = head + Vector3.DOWN * (0.05 if far < 2.0 else 0.85)
		cam.look_at_from_position(chest + ahead * far + Vector3.UP * (0.0 if far < 2.0 else 0.8), chest)
		cam.current = true
		await wait(0.6)
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		var w: int = [600, 360, 200, 124][column] * shot.get_height() / 900
		shot = shot.get_region(Rect2i((shot.get_width() - w * 8 / 9) / 2, (shot.get_height() - w) / 2, w * 8 / 9, w))
		shot.resize(480, 540, Image.INTERPOLATE_CUBIC)
		sheet.blit_rect(shot, Rect2i(0, 0, 480, 540), Vector2i(480 * column, 0))
		column += 1
	sheet.save_png(out + "/far.png")
	quit()
