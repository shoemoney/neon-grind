extends "res://tests/play_boss.gd"
## Every look of the crew in the yard's own light, and the added street people in the plaza's: rows at 5 m, faces at 1 m.
##   tools/shot.sh res://tests/shot_crew.gd out/c.png [ONLY=brawler,gunner,rider,brute,civil,faces,hero]
## writes <base>_<group>.png

var _cam := Camera3D.new()


func _run() -> void:
	var U: GDScript = load("res://ai/ai_util.gd") # not a preload, see shot_street.gd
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
	var out := OS.get_environment("SHOT").get_basename()
	var only := OS.get_environment("ONLY")
	var marks: Dictionary = city.get("marks")
	var here := ""
	for group: Array in [["brawler", "yard", "brawler"], ["gunner", "yard", "gunner"], ["rider", "yard", "rider"], ["brute", "yard", "brute"],
			["mixed", "yard", ""], ["backs", "yard", ""], ["faces", "yard", "brawler"], ["civil", "spawn", ""], ["street", "spawn", ""], ["civilfaces", "spawn", ""]]:
		if only != "" and not group[0] in only.split(","):
			continue
		var at: Vector3 = marks[group[1]] + (Vector3(7.5, 0, 0) if group[1] == "spawn" else Vector3.ZERO) # beside the job sign
		if here != group[1]:
			put(at + Vector3(0, 0.2, 7.0))
			await wait(1.2)
			here = group[1]
		var list: Array = []
		match group[0]:
			"mixed": # as a wave of eight comes in: every body dealt by the game
				for k: String in ["brawler", "gunner", "rider", "thug", "brute", "brawler", "brawler", "gunner"]:
					list.append([k, -1])
			"backs": # what hangs on them, from behind
				for k: String in ["gunner", "rider"]:
					for i in 8:
						list.append([k, i])
			"civil", "civilfaces":
				for k: String in ["ped13", "ped3", "ped4", "ped2"]:
					var crew := load("res://player/crew.gd") as GDScript # by name only: the other groups run on older versions too
					for i in int(crew.call("size", k)):
						if not (crew.call("look", k, i) as Dictionary).is_empty():
							list.append([k, i])
			"street":
				for k in Humanoid.STREET:
					list.append([k, 3])
			_:
				for i in (12 if group[2] == "brawler" else 8):
					list.append([group[2], i])
		var people: Array[Humanoid] = []
		var wide: int = 15 if String(group[0]).ends_with("faces") else (6 if list.size() == 12 else (8 if list.size() == 16 else (7 if list.size() > 12 else 4)))
		for i in list.size():
			var h := Humanoid.create(list[i][0], list[i][1])
			crowd.add_child(h)
			var row := i / wide
			var spot := at + Vector3((i % wide - (wide - 1) * 0.5) * (1.15 if wide > 4 else 1.5) + row * 0.5, 0.5, -3.2 - row * 1.9)
			spot.y = U.call("ground_y", crowd, spot)
			h.global_transform = Transform3D(Basis(Vector3.UP, (0.0 if group[0] == "backs" else PI) + sin(i * 2.3) * 0.45), spot)
			h.reset_physics_interpolation()
			people.append(h)
		_cam.fov = 62.0
		_cam.look_at_from_position(at + Vector3(0.3, 1.9, 1.6), at + Vector3(0, 0.95, -4.0))
		_cam.current = true
		await wait(1.4)
		if String(group[0]).ends_with("faces"):
			var sheet: Array[Image] = []
			for h in people:
				var head := h.global_transform * (h.bone_position("head") + Vector3(0, 0.06, 0))
				_cam.fov = 15.5
				var far := 1.75
				var way := (h.skeleton.global_basis * h.skeleton.get_bone_global_pose(h.skeleton.find_bone("head")).basis * h.skeleton.get_bone_global_rest(h.skeleton.find_bone("head")).basis.inverse()).orthonormalized() * Vector3(-0.35, 0.05, -1.0).normalized()
				_cam.look_at_from_position(head + way * far, head)
				await wait(0.12)
				await RenderingServer.frame_post_draw
				var shot := root.get_texture().get_image()
				var w := shot.get_height()
				shot = shot.get_region(Rect2i((shot.get_width() - w) / 2, 0, w, w))
				shot.resize(540, 540, Image.INTERPOLATE_LANCZOS)
				shot.convert(Image.FORMAT_RGB8)
				sheet.append(shot)
			var cols := 5 if sheet.size() > 12 else 4
			var all := Image.create_empty(540 * cols, 540 * ceili(sheet.size() / float(cols)), false, Image.FORMAT_RGB8)
			for i in sheet.size():
				all.blit_rect(sheet[i], Rect2i(0, 0, 540, 540), Vector2i(i % cols, i / cols) * 540)
			all.save_png("%s_%s.png" % [out, group[0]])
		else:
			await save("%s_%s.png" % [out, group[0]])
		for h in people:
			h.free()
	Image.create_empty(8, 8, false, Image.FORMAT_RGB8).save_png(OS.get_environment("SHOT"))
	quit()
