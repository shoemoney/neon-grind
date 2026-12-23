extends "res://tests/play_boss.gd"
## The people of the street in the game's own light: all of them at 5 m, then faces at 1 m, hands at 0.8 m, and groups at 3 and 8 m
## in the plaza, on Neon Row and in The Cut. Everybody is dealt as the crowd deals him.
##   tools/shot.sh res://tests/shot_people.gd out/p.png [ONLY=all,faces,hands,plaza,row,cut] [COATS=1: only heads on coats] [NG_PEOPLE=0: our own sculpts]
## writes <base>_<group>.png

var _cam := Camera3D.new()


func _run() -> void:
	var U: GDScript = load("res://ai/ai_util.gd") # not a preload, see shot_street.gd
	if OS.get_environment("NG_PEOPLE") == "0":
		(load("res://player/people.gd") as GDScript).set("off", true)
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
	var each: Array = [] # [kind, person], every body once
	var seen := {}
	for person in range(0, 6) if OS.get_environment("COATS") != "1" else range(0, 15):
		for k in Humanoid.STREET:
			var who := People.cast(k, person)
			if not seen.has(k + who) and (person == 0 or who != "") and (OS.get_environment("COATS") != "1" or People.COATS.has(who)):
				seen[k + who] = true
				each.append([k, person])
	var here := ""
	for group: Array in [["all", "spawn", 0.0], ["faces", "spawn", 0.0], ["hands", "spawn", 0.0], ["plaza", "spawn", 0.0], ["row", "neon_row", PI * 0.5], ["cut", "cut", 0.0]]:
		if (only != "" and not group[0] in only.split(",")) or not marks.has(group[1]):
			continue
		var turn := Basis(Vector3.UP, group[2])
		var at: Vector3 = marks[group[1]] + (Vector3(-5.0, 0, 2.0) if group[1] == "spawn" else Vector3.ZERO)
		if here != group[1]:
			put(at + turn * Vector3(0, 0.2, 7.0))
			await wait(1.2)
			here = group[1]
		var people: Array[Humanoid] = []
		var close: bool = group[0] in ["faces", "hands"]
		var line: bool = group[0] == "all" or close
		var list: Array = each if line else []
		var place := ["plaza", "row", "cut"].find(group[0])
		for i in (0 if line else 13): # other people in every place
			list.append([Humanoid.STREET[(i + place * 5) % Humanoid.STREET.size()], 3 + place * 4 + i])
		for i in list.size():
			var h := Humanoid.create(list[i][0], list[i][1])
			crowd.add_child(h)
			var spot := Vector3((i % 7 - 3) * 1.05 + i / 7 * 0.5, 0.5, -3.2 - i / 7 * 1.7)
			if not line: # a pair in front, a few behind, the rest down the street
				spot = Vector3([-0.75, 0.8, -1.9, 0.1, 2.0, -2.8, -0.9, 1.1, 3.1, -3.6, -1.6, 0.6, 2.4][i], 0.5, [-1.9, -2.3, -3.9, -4.4, -4.1, -6.4, -7.0, -6.6, -7.2, -9.5, -10.0, -9.4, -10.3][i])
			spot = at + turn * spot
			spot.y = U.call("ground_y", crowd, spot)
			h.global_transform = Transform3D(turn * Basis(Vector3.UP, PI + sin(i * 2.3) * (0.45 if line else 0.8)), spot)
			h.reset_physics_interpolation()
			var doing: String = "" if line else ["talk", "laugh", "idle_phone", "", "talk", "crossed", "", "drink", "talk", "", "laugh", "", "crossed"][i]
			if doing == "idle_phone":
				Phone.give(h)
			if doing != "":
				h.play_action(doing)
			people.append(h)
		_cam.fov = 62.0
		_cam.look_at_from_position(at + turn * Vector3(0.2, 1.7, 0.9), at + turn * Vector3(0, 1.0, -4.0))
		_cam.current = true
		await wait(1.6)
		if not close:
			await save("%s_%s.png" % [out, group[0]])
		else:
			var sheet: Array[Image] = []
			for h in people:
				var what := h.global_transform * (h.bone_position("head") + Vector3(0, 0.06, 0) if group[0] == "faces" else h.bone_position("hand.R") + Vector3(0, -0.05, 0))
				_cam.fov = 24.0 if group[0] == "faces" else 22.0
				_cam.look_at_from_position(what - h.global_basis.z * 1.0 + h.global_basis.x * (0.3 if group[0] == "faces" else 0.5) + Vector3(0, 0.03, 0), what)
				for other in people:
					other.visible = other == h
				if group[0] == "faces": # they look at whoever comes close
					h.set_look(_cam.global_position)
				await wait(0.7 if group[0] == "faces" else 0.18)
				var im := root.get_texture().get_image()
				sheet.append(im.get_region(Rect2i((im.get_width() - im.get_height()) / 2, 0, im.get_height(), im.get_height())))
			var side := 480
			var all := Image.create_empty(side * 5, side * ((sheet.size() + 4) / 5), false, sheet[0].get_format())
			for i in sheet.size():
				sheet[i].resize(side, side, Image.INTERPOLATE_LANCZOS)
				all.blit_rect(sheet[i], Rect2i(0, 0, side, side), Vector2i(i % 5 * side, i / 5 * side))
			all.save_png("%s_%s.png" % [out, group[0]])
		for h in people:
			h.free()
	Image.create_empty(8, 8, false, Image.FORMAT_RGB8).save_png(OS.get_environment("SHOT"))
	quit()
