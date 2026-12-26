extends "res://tests/play_boss.gd"
## Three street blows from the chase camera, each on a fresh man: a jab that he takes on his feet, a heavy one that puts
## him down, and the finisher that takes him out. Numbers: how far chest and head are tipped with the blow (degrees from
## upright, positive = driven the way it travels) at 0.05, 0.1, 0.2 s after contact, and how far his hips travel.
##   OUT=/abs/dir [CASES=jab,heavy,finish] tools/shot.sh res://tests/film_recoil.gd /abs/dir/x.done   (headless: numbers only)


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("OUT")
	var yard: Vector3 = city.get("marks")["yard"]
	var combat: Node = main.get("combat")
	combat.set("police_enabled", false)
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.set("scenes", false)
	var pictures := out != "" and DisplayServer.get_name() != "headless"
	var cases := (OS.get_environment("CASES") if OS.has_environment("CASES") else "jab,heavy,finish").split(",")
	for which: String in cases:
		# the same man every run, or two builds cannot be compared (SEED picks another)
		seed(int(OS.get_environment("SEED")) * 977 + which.length())
		await _blow(which, out, yard, combat, pictures)
	if OS.get_environment("SHOT") != "":
		FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE).store_string("done")
	quit()


func _blow(which: String, out: String, yard: Vector3, combat: Node, pictures: bool) -> void:
	crowd.call("clear", "")
	g.set("hp", g.get("max_hp"))
	s.set("velocity", Vector3.ZERO)
	put(yard + Vector3(0, 0.2, 2.6 if which == "jab" else 5.0), Vector3.FORWARD)
	await wait(1.2)
	var man: Node3D = crowd.call("spawn", "brawler", yard + Vector3(0.3, 0.2, 0.5), {"tag": "film", "guard": true})
	man.set("guard_radius", 0.0)
	man.set("cool", 60.0)
	man.rotation.y = PI
	await wait(0.7)
	man.set("max_hp", 400.0)
	man.set("hp", 1.0 if which == "finish" else 400.0)
	var hp: float = man.get("hp")
	var sk: Skeleton3D = man.get("vis").get("skeleton")
	var seen := {}
	var keep := func() -> void:
		var here := sk.global_transform
		for n: String in ["hips", "chest", "head"]:
			var i := sk.find_bone(n)
			seen[n] = here * sk.get_bone_global_pose(i).origin
			# which way the part itself stands: its own up, as the pose turns it
			seen[n + "_up"] = (here.basis.orthonormalized() * (sk.get_bone_global_pose(i).basis.orthonormalized() * sk.get_bone_global_rest(i).basis.orthonormalized().inverse()).y).normalized()
	sk.skeleton_updated.connect(keep)
	var frame := 0
	var hit_at := -1
	var pressed := false
	var way := Vector3.FORWARD
	var start := Vector3.ZERO
	var rows: Array = []
	var held := 0
	var ko_at := -1.0
	var clock := 0.0 ## seconds of film since contact
	var cam_at := Vector3.ZERO
	var cam_still := 0
	while frame < 600 and (hit_at < 0 or clock < 1.6):
		var v := {}
		if not pressed:
			v["fwd"] = 1.0 if which != "jab" and Vector2(s.velocity.x, s.velocity.z).length() < 4.0 else 0.0
			if pos().distance_to(man.global_position) < 3.0:
				pressed = true
				if which != "jab":
					combat.set("_chain_n", 2)
					combat.set("_swing_ms", load("res://ai/ai_util.gd").call("now_ms"))
				v["attack"] = 1.0
		s.set("virtual_input", v)
		await process_frame
		if pictures:
			await RenderingServer.frame_post_draw
		frame += 1
		if not is_instance_valid(man):
			break
		if hit_at < 0 and man.get("hp") < hp:
			hit_at = frame
			print("FILM hit %s %.4f" % [which, Engine.get_process_frames() / 60.0])
			start = seen.get("hips", man.global_position)
			# the way the blow sends him
			var sent: Vector3 = (man.get("knock") as Vector3) * Vector3(1, 0, 1)
			way = sent.normalized() if sent.length() > 1.0 else ((man.global_position - pos()) * Vector3(1, 0, 1)).normalized()
		if hit_at >= 0:
			var cam := root.get_camera_3d()
			held += int(Engine.time_scale < 0.2)
			cam_still += int(cam.global_position.distance_to(cam_at) < 0.001)
			cam_at = cam.global_position
			var tilt := func(part: String) -> float:
				var up: Vector3 = seen[part + "_up"]
				return rad_to_deg(atan2(up.dot(way), up.y))
			var moved: float = ((seen.hips - start) * Vector3(1, 0, 1)).length() # over the floor, whichever way
			var label: Variant = load("res://ai/fx.gd").get("_ko")
			if ko_at < 0.0 and which == "finish" and label is Label3D and is_instance_valid(label) and (label as Label3D).visible:
				ko_at = clock
				print("FILM RECOIL ", which, " KO label at %.2f s, hips %.2f m over the floor" % [clock, seen.hips.y - man.global_position.y])
			if OS.has_environment("TRACE") and (frame - hit_at) % 3 == 0 and clock < 1.0:
				var mv: Vector3 = man.get("velocity")
				var kn: Vector3 = man.get("knock")
				var hv: Vector3 = s.velocity
				print("FILM trace %.2f man %.1f knock %.1f skater %.1f gap %.2f moved %.2f mode %d act %s scale %.2f" % [clock, Vector2(mv.x, mv.z).dot(Vector2(way.x, way.z)), Vector2(kn.x, kn.z).length(), Vector2(hv.x, hv.z).length(), ((man.global_position - pos()) * Vector3(1, 0, 1)).length(), moved, man.get("mode"), man.get("vis").call("current_action"), Engine.time_scale])
			rows.append({"t": clock, "chest": tilt.call("chest"), "head": tilt.call("head"), "moved": moved, "hips_y": seen.hips.y - man.global_position.y})
			if pictures and (frame - hit_at) % 2 == 0:
				root.get_texture().get_image().save_jpg("%s/%s_%02d.jpg" % [out, which, (frame - hit_at) / 2], 0.92)
			clock += 1.0 / 60.0
		elif pictures and frame % 2 == 0:
			root.get_texture().get_image().save_jpg("%s/%s_pre.jpg" % [out, which], 0.92)
	if hit_at < 0:
		print("FILM RECOIL ", which, " NEVER LANDED")
		return
	var line := "FILM RECOIL %s strike=%s hp=%.0f" % [which, combat.get("strike"), man.get("hp") if is_instance_valid(man) else -1.0]
	for at: float in [0.0, 0.05, 0.1, 0.2, 0.4]:
		var r: Dictionary = _row(rows, at)
		line += " | %.2f: chest %+.0f head %+.0f at %.2f m" % [at, r.chest, r.head, r.moved]
	print(line)
	var far := 0.0
	var low := 9.0
	for r: Dictionary in rows:
		far = maxf(far, r.moved)
		low = minf(low, r.hips_y)
	print("FILM RECOIL %s slid %.2f m in all, at 0.6 s %.2f, at 1.5 s %.2f; lowest hips %.2f; frames held %d, camera still %d of them" % [which, far, _row(rows, 0.6).moved, _row(rows, 1.5).moved, low, held, cam_still])
	if pictures:
		var j := FileAccess.open("%s/%s.json" % [out, which], FileAccess.WRITE)
		j.store_string(JSON.stringify(rows))
		j.close()
	if is_instance_valid(sk):
		sk.skeleton_updated.disconnect(keep)


func _row(rows: Array, at: float) -> Dictionary:
	for r: Dictionary in rows:
		if r.t >= at - 0.001:
			return r
	return rows[-1]
