extends "res://tests/play_boss.gd"
## One street blow as the player sees it, from the chase camera: every picture from 0.2 s before contact to 0.8 s after, and
## what the bodies do in it, in numbers.
##   CASE=light|heavy|back|crowd SHOT=/abs/dir/x.done godot --path game --resolution 1600x900 --fixed-fps 60 --script res://tests/film_hits.gd
## writes <dir>/<case>_NN.jpg, one every 1/30 s, and <dir>/<case>.json; crowd: a picture a second and the ring in numbers.

const BEFORE := 12 ## frames of sixty
const AFTER := 48


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_base_dir()
	var which := OS.get_environment("CASE") if OS.has_environment("CASE") else "heavy"
	var yard: Vector3 = city.get("marks")["yard"]
	var combat: Node = main.get("combat")
	combat.set("police_enabled", false)
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	if which == "crowd":
		await _crowd(out, yard)
		return
	put(yard + Vector3(0, 0.2, 2.6 if which == "light" else 5.0), Vector3.FORWARD)
	await wait(1.0)
	var man: Node3D = crowd.call("spawn", "brawler", yard + Vector3(0.3, 0.2, 0.5), {"tag": "film", "guard": true})
	man.set("guard_radius", 0.0)
	man.set("cool", 60.0)
	man.rotation.y = PI
	await wait(0.6)
	var heavy := which != "light"
	if which == "back":
		man.rotation.y = 0.0
	var ring: Array[Image] = []
	var rows: Array = []
	var frame := 0
	var hit_at := -1
	var pressed := false
	var hp: float = man.get("hp")
	var sk: Skeleton3D = man.get("vis").get("skeleton")
	var hero: Skeleton3D = load("res://ai/ai_util.gd").call("hero_body").get("skeleton")
	var seen := {}
	sk.skeleton_updated.connect(func() -> void:
		var here := sk.global_transform
		for n: String in ["hips", "chest", "head", "foot.L", "foot.R"]:
			seen[n] = here * sk.get_bone_global_pose(sk.find_bone(n)).origin
		var model := func(n: String) -> Basis:
			var i := sk.find_bone(n)
			return sk.get_bone_global_pose(i).basis.orthonormalized() * sk.get_bone_global_rest(i).basis.orthonormalized().inverse()
		seen.bend = rad_to_deg((model.call("hips") as Basis).y.angle_to((model.call("chest") as Basis).y))
		seen.lean = rad_to_deg((here.basis.orthonormalized() * (model.call("chest") as Basis).y).angle_to(Vector3.UP)))
	var way := Vector3.FORWARD
	var start := Vector3.ZERO
	while frame < 400 and (hit_at < 0 or frame - hit_at <= AFTER):
		var v := {}
		if not pressed:
			v["fwd"] = 1.0 if heavy and Vector2(s.velocity.x, s.velocity.z).length() < 4.0 else 0.0
			if pos().distance_to(man.global_position) < 3.0:
				pressed = true
				if heavy:
					combat.set("_chain_n", 2)
					combat.set("_swing_ms", load("res://ai/ai_util.gd").call("now_ms"))
				v["attack"] = 1.0
		s.set("virtual_input", v)
		await process_frame
		await RenderingServer.frame_post_draw
		frame += 1
		var img := root.get_texture().get_image()
		ring.append(img)
		if hit_at < 0 and is_instance_valid(man) and man.get("hp") < hp:
			hit_at = frame
			start = seen.get("hips", man.global_position)
			way = ((man.global_position - pos()) * Vector3(1, 0, 1)).normalized()
		if hit_at < 0 and ring.size() > BEFORE + 1:
			ring.pop_front()
		var cam := root.get_camera_3d()
		var row := {"speed": Vector2(s.velocity.x, s.velocity.z).length(), "man": [man.global_position.x, man.global_position.z] if is_instance_valid(man) else [0, 0], "hp": man.get("hp"), "blow": man.get("_blow"), "fall": man.get("_fall"), "mode": man.get("mode"), "f": frame, "scale": snappedf(Engine.time_scale, 0.01), "hero": [pos().x, pos().z]}
		if not seen.is_empty():
			var at: Vector3 = seen.hips
			var p := cam.unproject_position(seen.chest)
			row.merge({"hips_y": at.y - man.global_position.y, "chest_y": seen.chest.y - man.global_position.y, "bend": seen.bend, "lean": seen.lean,
				"moved": ((at - start) * Vector3(1, 0, 1)).dot(way), "screen": [p.x, p.y], "feet": [seen["foot.L"].y - man.global_position.y, seen["foot.R"].y - man.global_position.y]})
		if hero:
			var h := hero.global_transform
			var c := h * hero.get_bone_global_pose(hero.find_bone("chest")).origin
			var fist := h * hero.get_bone_global_pose(hero.find_bone("hand.L")).origin - c
			row["fist"] = [fist.dot(way), fist.y, fist.dot(way.cross(Vector3.UP))]
		rows.append(row)
	var first := hit_at - BEFORE
	var base := frame - ring.size() + 1
	var n := 0
	for i in ring.size():
		var f := base + i
		if f >= first and (f - first) % 2 == 0:
			ring[i].save_jpg("%s/%s_%02d.jpg" % [out, which, n], 0.92)
			n += 1
	var j := FileAccess.open("%s/%s.json" % [out, which], FileAccess.WRITE)
	j.store_string(JSON.stringify({"hit": hit_at, "rows": rows.filter(func(r: Dictionary) -> bool: return r.f >= first)}))
	j.close()
	FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE).store_string("done")
	print("HITFILM ", which, " contact frame ", hit_at, " pictures ", n)
	quit()


## Eight men round a skater who stands: a picture every second for eight, and ten times a second who stands how near, who
## has the turn and who of the waiting ones covers the skater on screen.
func _crowd(out: String, yard: Vector3) -> void:
	put(yard + Vector3(0, 0.2, 2.0), Vector3.FORWARD)
	await wait(1.0)
	var men: Array = []
	for i in 8:
		var a := i * TAU / 8.0
		men.append(crowd.call("spawn", ["brawler", "thug", "brawler", "brute"][i % 4] if i != 5 else "gunner", pos() + Vector3(sin(a), 0.1, cos(a)) * (3.5 + (i % 3)), {"tag": "film"}))
	for m: Node3D in men:
		m.call("alert", false)
	var pics := 0
	var stats := {"n": 0, "near_max": 0, "near3": 0, "covered": 0, "marked": [], "lead": []}
	var first: Dictionary = {} ## man -> clock at which he was first marked for this turn
	var was: Dictionary = {}
	for f in 900:
		g.set("hp", g.get("max_hp"))
		s.set("virtual_input", {})
		await process_frame
		for m: Variant in men:
			if not is_instance_valid(m) or not m.alive:
				continue
			var winds: bool = m.winding()
			if was.get(m, false) and not winds and first.has(m): # the blow has gone
				stats.lead.append(snappedf((f - int(first[m])) / 60.0, 0.01))
				first.erase(m)
			elif not winds and m.engage_t < 0.0:
				first.erase(m)
			if (winds or m.engage_t >= 0.0) and not first.has(m):
				first[m] = f
			was[m] = winds
		if f < 120 or f % 6 != 0:
			continue
		var cam := root.get_camera_3d()
		var hero := _box(cam, pos())
		var near := 0
		var covers := 0
		var who: PackedStringArray = []
		for m: Variant in men:
			if not is_instance_valid(m) or not m.alive:
				continue
			near += int((m.global_position - pos()).length() < 2.5)
			if (m.global_position - pos()).length() < 2.5:
				who.append("%s mode%d engage%.1f bit=%s d%.1f" % [m.variant, m.mode, m.engage_t, m.bit, (m.global_position - pos()).length()])
			if m.engage_t < 0.0 and not m.winding() and float(m.get("_fade")) < 0.5 and cam.global_position.distance_to(m.global_position) < cam.global_position.distance_to(pos()) + 0.3:
				covers += int(hero.intersects(_box(cam, m.global_position)))
				if hero.intersects(_box(cam, m.global_position)):
					print("HITFILM cover t=%.1f %s mode%d bit=%s d%.1f" % [f / 60.0, m.variant, m.mode, m.bit, (m.global_position - pos()).length()])
		if near > 2:
			print("HITFILM near t=%.1f %s" % [f / 60.0, " | ".join(who)])
		stats.n += 1
		stats.near_max = maxi(stats.near_max, near)
		stats.near3 += int(near > 2)
		stats.covered += int(covers > 0)
		if f % 60 == 0:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/crowd_%02d.jpg" % [out, pics], 0.92)
			pics += 1
	print("HITFILM crowd samples %d, most within 2.5 m %d, more than two there %d, a waiting man over the skater %d; marked to blow (s) %s" % [stats.n, stats.near_max, stats.near3, stats.covered, str(stats.lead)])
	FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE).store_string("done")
	quit()


func _box(cam: Camera3D, at: Vector3) -> Rect2:
	var a := cam.unproject_position(at + Vector3.UP * 1.7)
	var b := cam.unproject_position(at)
	var h := absf(b.y - a.y)
	return Rect2((a.x + b.x) * 0.5 - h * 0.16, minf(a.y, b.y), h * 0.32, h)
