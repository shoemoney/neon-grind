extends "res://tests/play_boss.gd"
## Faces in the real game, 12 pictures a second: the hero riding, falling, landing something big and talking; then
## Voss on his throne, talking. Writes <out>_<part>.jpg strips.   tools/shot.sh res://tests/film_faces.gd out/f.png [ONLY=voss]
## FAR metres from the face (default 2.2 for the hero, 4 for Voss); the picture always shows about 0.45 m.

var _cam := Camera3D.new()
var _frames: Array[Image] = []


func _run() -> void:
	if not await boot():
		quit(1)
		return
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_cam)
	var out := OS.get_environment("SHOT").get_basename()
	var only := OS.get_environment("ONLY")
	var far := float(OS.get_environment("FAR")) if OS.has_environment("FAR") else 0.0
	if only in ["", "hero"]:
		crowd.set("auto_populate", false)
		var hero: Humanoid = null
		for n: Node in main.find_children("*", "Node3D", true, false):
			if n is Humanoid and (n as Humanoid).kind == "hero" and (n as Node3D).is_visible_in_tree() and n.get_viewport() == root:
				hero = n
		var d := far if far > 0.0 else 2.2
		put((city.get("marks") as Dictionary)["spawn"] + Vector3(0, 0.2, 0))
		await wait(0.6)
		await _part(hero, d, 24, {"fwd": 1.0}, 0.35)
		_save(out + "_ride.jpg")
		s.call("force_bail", "hit")
		await _part(hero, d, 24, {}, 0.35)
		_save(out + "_bail.jpg")
		await wait(2.0)
		put((city.get("marks") as Dictionary)["spawn"] + Vector3(0, 0.2, 0))
		await wait(0.5, {"fwd": 1.0})
		g.emit_signal("air_ended", 1.6, 3.4)
		await _part(hero, d, 24, {"fwd": 1.0}, -0.3)
		_save(out + "_grin.jpg")
		await wait(1.0)
		(main.get("missions") as Node).call("say", "m8_reply")
		await _part(hero, d, 36, {}, 0.3)
		_save(out + "_talk.jpg")
	if only in ["", "voss"]:
		var d := far if far > 0.0 else 4.0
		put(center + Vector3(0, 0.2, 9))
		spawn_boss()
		await wait(2.0)
		var voss := boss.get("vis") as Humanoid
		(main.get("missions") as Node).call("say", "m8_intro")
		await _part(voss, d, 36, {}, 0.25)
		_save(out + "_voss.jpg")
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _part(who: Humanoid, far: float, count: int, v: Dictionary, side: float) -> void:
	for i in count:
		for n in 10:
			await step(v.duplicate())
		await process_frame
		# from in front of the way he goes, or of his face when he stands; the lens leads him by the frame it is late
		var sk := who.skeleton
		var b := sk.find_bone("head")
		var at := who.face._at.origin + Vector3.UP * 0.02
		var ahead: Vector3 = -who.face._at.basis.z
		ahead = Vector3(ahead.x, clampf(ahead.y, -0.3, 0.3), ahead.z).normalized()
		var lead := (flat(s.get("velocity")) if who.kind == "hero" else Vector3.ZERO) * 0.0
		_cam.fov = rad_to_deg(2.0 * atan(0.23 * who.global_basis.get_scale().y / far))
		_cam.look_at_from_position(at + lead + ahead.rotated(Vector3.UP, side) * far, at + lead)
		_cam.current = true
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		var w := shot.get_height()
		shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(320, 320, Image.INTERPOLATE_LANCZOS)
		_frames.append(shot)


func _save(path: String) -> void:
	var sheet := Image.create_empty(320 * 12, 320 * ceili(_frames.size() / 12.0), false, Image.FORMAT_RGB8)
	for i in _frames.size():
		sheet.blit_rect(_frames[i], Rect2i(0, 0, 320, 320), Vector2i(i % 12, i / 12) * 320)
	sheet.save_jpg(path, 0.9)
	_frames.clear()
