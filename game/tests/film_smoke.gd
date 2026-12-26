extends "res://tests/play_boss.gd"
## What the effects of a blow hide. A jab, a heavy blow, a finisher, a blow on the skater, a bail and a blast, on the yard,
## each frame drawn twice, with and without the effects: the share of the skater's and the man's body that they change.
##   SHOT=/abs/dir/x.done godot --path game --resolution 1280x720 --fixed-fps 60 --script res://tests/film_smoke.gd
## writes <dir>/<case>_NN.jpg (half a second from contact) and prints "SMOKE <case> who mean max".

var frames := int(OS.get_environment("FRAMES")) if OS.has_environment("FRAMES") else 30 ## half a second
const CASES := ["jab", "heavy", "finisher", "struck", "bail", "boom"]
## bone pairs and how thick a man is along them, metres
const LIMBS := [["hips", "chest", 0.17], ["chest", "head", 0.13], ["chest", "forearm.L", 0.07], ["forearm.L", "hand.L", 0.06], ["chest", "forearm.R", 0.07],
	["forearm.R", "hand.R", 0.06], ["hips", "shin.L", 0.09], ["shin.L", "foot.L", 0.07], ["hips", "shin.R", 0.09], ["shin.R", "foot.R", 0.07]]

var _out := ""


func _run() -> void:
	if not await boot():
		quit(1)
		return
	_out = OS.get_environment("SHOT").get_base_dir()
	var yard: Vector3 = city.get("marks")["yard"]
	var combat: Node = main.get("combat")
	combat.set("police_enabled", false)
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.set("auto_variants", false)
	g.set("max_hp", 100000.0)
	g.set("hp", 100000.0)
	for which: String in (Array(OS.get_environment("CASES").split(",")) if OS.has_environment("CASES") else CASES):
		await _case(which, yard, combat)
	FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE).store_string("done")
	quit()


func _case(which: String, yard: Vector3, combat: Node) -> void:
	seed(2089)
	crowd.call("clear", "")
	load("res://ai/fx.gd").call("clear")
	var blow := which in ["jab", "heavy", "finisher"]
	put(yard + Vector3(0, 0.2, 2.6 if which == "jab" else (5.0 if blow else 0.8)), Vector3.FORWARD)
	await wait(2.0)
	var man: Node3D = null
	if which != "boom":
		man = crowd.call("spawn", "brawler", yard + Vector3(0.3, 0.2, 0.5 if blow else -0.9), {"tag": "film", "guard": true})
		man.set("guard_radius", 0.0)
		man.set("cool", 60.0)
		man.rotation.y = PI
		await wait(0.6)
	var hp: float = man.get("hp") if man else 0.0
	var pressed := false
	for f in 400:
		if not blow:
			break
		var v := {}
		if not pressed:
			v["fwd"] = 1.0 if which != "jab" and Vector2(s.velocity.x, s.velocity.z).length() < 4.0 else 0.0
			if pos().distance_to(man.global_position) < 3.0:
				pressed = true
				if which != "jab":
					combat.set("_chain_n", 2)
					combat.set("_swing_ms", load("res://ai/ai_util.gd").call("now_ms"))
				if which == "finisher":
					man.set("hp", 1.0)
					hp = 1.0
				v["attack"] = 1.0
		s.set("virtual_input", v)
		await process_frame
		if is_instance_valid(man) and man.get("hp") < hp:
			break
	var chest := pos() + Vector3.UP * 1.2
	if which == "struck": # as ai/gangster.gd lands a blow on him
		var way := (chest - man.global_position - Vector3.UP * 1.2).normalized()
		load("res://ai/fx.gd").call("impact", chest - way * 0.35, way, load("res://ai/ai_util.gd").get("HOSTILE"), 0.8)
	elif which == "bail":
		s.call("force_bail", "film")
	elif which == "boom":
		load("res://ai/blast.gd").call("at", pos() + Vector3(0.6, 0.6, float(OS.get_environment("BOOMZ")) if OS.has_environment("BOOMZ") else -2.5), 1.0) # BOOMZ 3: between him and the lens
	var sum := {"hero": 0.0, "man": 0.0}
	var most := {"hero": 0.0, "man": 0.0}
	for f in frames:
		s.set("virtual_input", {})
		await process_frame
		await RenderingServer.frame_post_draw
		var on := root.get_texture().get_image()
		var hidden := _effects()
		for n: GeometryInstance3D in hidden:
			n.visible = false
		RenderingServer.force_draw(false)
		var off := root.get_texture().get_image()
		for n: GeometryInstance3D in hidden:
			n.visible = true
		on.save_jpg("%s/%s_%02d.jpg" % [_out, which, f], 0.9)
		var bodies := {"hero": load("res://ai/ai_util.gd").call("hero_body").get("skeleton")}
		if is_instance_valid(man):
			bodies["man"] = man.get("vis").get("skeleton")
		on.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		off.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		for who: String in bodies:
			var share := _covered(on, off, bodies[who])
			sum[who] += share
			most[who] = maxf(most[who], share)
			if OS.has_environment("PER_FRAME"):
				print("SMOKE frame %d %.3f s %s %.1f" % [f, f / 60.0, who, 100.0 * share])
	for who: String in sum:
		print("SMOKE %s %s mean %.1f max %.1f" % [which, who, 100.0 * sum[who] / frames, 100.0 * most[who]])
	await wait(1.0)


## Everything the effects draw, of what is showing now.
func _effects() -> Array:
	var fx: GDScript = load("res://ai/fx.gd")
	var blast: GDScript = load("res://ai/blast.gd")
	var hosts: Array = get_nodes_in_group("look_fx")
	for list: Variant in [fx.get("_hits"), fx.get("_spots"), fx.get("_flashes"), fx.get("_stars"), load("res://look/vfx.gd").get("_strikes"), blast.get("_near")]:
		hosts.append_array(list)
	var found: Array = []
	for h: Node in hosts:
		if not is_instance_valid(h):
			continue
		for n: Node in [h] + h.find_children("*", "GeometryInstance3D", true, false):
			if n is GeometryInstance3D and (n as GeometryInstance3D).visible:
				found.append(n)
	return found


## Share of the pixels on his body (640 x 360) that look different with the effects there.
func _covered(on: Image, off: Image, sk: Skeleton3D) -> float:
	var cam := root.get_camera_3d()
	var scale_ := 360.0 / root.get_visible_rect().size.y
	var lens := root.get_visible_rect().size.y * 0.5 * cam.get_camera_projection().y.y * scale_
	var mask := {}
	for limb: Array in LIMBS:
		var i := sk.find_bone(limb[0])
		var j := sk.find_bone(limb[1])
		if i < 0 or j < 0:
			continue
		var a := sk.global_transform * sk.get_bone_global_pose(i).origin
		var b := sk.global_transform * sk.get_bone_global_pose(j).origin
		if cam.is_position_behind(a) or cam.is_position_behind(b):
			continue
		var p := cam.unproject_position(a) * scale_
		var q := cam.unproject_position(b) * scale_
		var r := maxf(1.0, float(limb[2]) * lens / maxf(0.5, cam.global_position.distance_to(a)))
		for y in range(maxi(0, int(minf(p.y, q.y) - r)), mini(359, int(maxf(p.y, q.y) + r)) + 1):
			for x in range(maxi(0, int(minf(p.x, q.x) - r)), mini(639, int(maxf(p.x, q.x) + r)) + 1):
				var c := Vector2(x, y)
				if c.distance_to(Geometry2D.get_closest_point_to_segment(c, p, q)) <= r:
					mask[y * 640 + x] = true
	var changed := 0
	for k: int in mask:
		var u := on.get_pixel(k % 640, k / 640)
		var w := off.get_pixel(k % 640, k / 640)
		if maxf(absf(u.r - w.r), maxf(absf(u.g - w.g), absf(u.b - w.b))) > 0.11:
			changed += 1
	return float(changed) / maxi(1, mask.size())
