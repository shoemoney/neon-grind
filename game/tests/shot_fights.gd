extends "res://tests/shot_moves.gd"
## Every free fighting clip on a slim and on a broad body, 15 pictures a second, one sheet per clip; the blow lands in the picture
## with the red floor. Half-metre stripes.
##   tools/shot.sh res://tests/shot_fights.gd /abs/out/f.png [ONLY=jab,bat_over]
## writes <out>_<clip>.png.

const COLS := 15


func _run() -> void:
	_scene()
	var out := OS.get_environment("SHOT").get_basename()
	var only := OS.get_environment("ONLY").split(",", false)
	for id in Moves.fights():
		if only.is_empty() or id in only:
			await _fight(id, "%s_%s.png" % [out, id])
	var log := FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE)
	log.store_string("done")
	quit()


func _fight(id: String, path: String) -> void:
	var info := Moves.blow(id)
	var frames := mini(ceili(Moves.length(id) * 15.0) + 3, 45)
	var rows := ceili(frames / float(COLS))
	var sheet := Image.create_empty(CELL.x * COLS, CELL.y * rows * 2, false, Image.FORMAT_RGB8)
	var mark := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.5
	disc.bottom_radius = 0.5
	disc.height = 0.01
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.9, 0.1, 0.1)
	disc.material = red
	mark.mesh = disc
	root.add_child(mark)
	for body in 2: # gear.gd is loaded here and not above: it needs the autoloads
		var h := _person(["gunner", "brute"][body], 3 + body, Transform3D.IDENTITY)
		var pipe: Node3D = load("res://ai/gear.gd").pipe(h, h, Color.WHITE) if str(info.kind) == "bat" or id == "guard_bat" else null
		if pipe: # bare metal takes the colour of an empty stage
			var loud := StandardMaterial3D.new()
			loud.albedo_color = Color(1.0, 0.85, 0.2)
			loud.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			(pipe as MeshInstance3D).material_override = loud
		for n in 20:
			h.advance(1.0 / 60.0)
		Moves.fight(h, id)
		_camera.position = Vector3(-4.6, 1.5, -1.9)
		_camera.fov = 34.0
		_camera.look_at(Vector3(0, 0.95, -0.25))
		for f in frames:
			if f > 0:
				for n in 4:
					h.advance(1.0 / 60.0)
			mark.visible = absf(f / 15.0 - float(info.at)) < 0.034
			await process_frame
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var w := int(image.get_height() * float(CELL.x) / CELL.y)
			image = image.get_region(Rect2i((image.get_width() - w) / 2, 0, w, image.get_height()))
			image.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
			image.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(image, Rect2i(Vector2i.ZERO, CELL), Vector2i(f % COLS, f / COLS + body * rows) * CELL)
		h.free()
	mark.free()
	sheet.save_png(path)
	print("STRIP ", id, " ", frames)
