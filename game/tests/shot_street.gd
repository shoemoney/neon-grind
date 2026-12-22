extends "res://tests/play_boss.gd"
## People at the distance the game is played at, in its own light: six of them at 4, 7 and 11 m in the yard,
## the plaza and on Neon Row. SHOT = any png; writes <base>_<place>.png, and _row for the bystanders.
##   tools/shot.sh res://tests/shot_street.gd out/s.png [ONLY=yard,plaza,row,crowd]

const CAST := {
	"yard": [["thug", -1.7, 4.2, "taunt"], ["brawler", 1.5, 5.2, ""], ["brute", 0.2, 7.5, ""], ["enforcer", -3.1, 7.6, ""], ["gunner", 3.4, 8.4, ""], ["rider", -1.6, 11.5, ""], ["ped", 2.3, 11.5, ""]],
	"plaza": [["ped", -1.8, 4.4, "film"], ["thug", 1.7, 5.4, ""], ["brute", 3.6, 8.0, ""], ["enforcer", -3.4, 7.4, ""], ["ped3", 0.3, 7.6, "crossed"], ["ped4", -1.6, 11.2, "idle_phone"], ["ped2", 2.4, 11.6, ""]],
}


func _run() -> void:
	# not a preload: this script is read before the autoloads exist, and ai_util would stay broken for the whole run
	var U: GDScript = load("res://ai/ai_util.gd")
	if not await boot():
		quit(1)
		return
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	var out := OS.get_environment("SHOT").get_basename()
	var only := OS.get_environment("ONLY")
	var marks: Dictionary = city.get("marks")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	cam.fov = 62.0
	for place: Array in [["yard", "yard", 0.0], ["plaza", "spawn", 0.0], ["row", "neon_row", PI * 0.5], ["crowd", "neon_row", 0.0]]:
		if only != "" and not place[0] in only.split(","):
			continue
		var at: Vector3 = marks[place[1]]
		var turn := Basis(Vector3.UP, place[2])
		# he stands behind the lens: the look of the district follows him
		put(at + turn * Vector3(0, 0.2, 5.0))
		await play_quiet(1.2)
		var group: Array[Node3D] = []
		var list: Array = CAST.get(place[0], [])
		if list.is_empty():
			for i in 14:
				list.append(["bystander", (i % 5 - 2) * 1.5 + (i / 5) * 0.5, 4.6 + (i / 5) * 3.3 + (i % 2) * 0.7, ["film", "", "idle_phone", "crossed", "talk", "", "drink"][i % 7], i])
		for row: Array in list:
			var spot := at + turn * Vector3(row[1], 0, -float(row[2]) + 1.0)
			spot.y = U.call("ground_y", crowd, spot + Vector3.UP * 0.5)
			var h: Humanoid
			if row[0] == "bystander":
				h = Humanoid.create(Humanoid.STREET[row[4] % Humanoid.STREET.size()], row[4] + 1)
			else:
				h = Humanoid.create(row[0], 2)
			crowd.add_child(h)
			h.global_transform = Transform3D(turn * Basis(Vector3.UP, PI + sin(float(row[1]) * 7.0) * 0.5), spot)
			h.reset_physics_interpolation()
			if row[3] in ["film", "idle_phone"]:
				Phone.give(h)
			if row[3] != "":
				h.play_action(row[3])
			group.append(h)
		await play_quiet(1.6)
		cam.look_at_from_position(at + turn * Vector3(0.3, 2.0, 1.0), at + turn * Vector3(0, 0.9, -6.0))
		cam.current = true
		await play_quiet(0.4)
		await save("%s_%s.png" % [out, place[0]])
		for h in group:
			h.free()
	Image.create_empty(8, 8, false, Image.FORMAT_RGB8).save_png(OS.get_environment("SHOT"))
	quit()


func play_quiet(seconds: float) -> void:
	await wait(seconds)
