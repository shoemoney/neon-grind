extends "res://tests/play_boss.gd"
## People waiting along the edge of the Cut while the hero goes by in the air: the crowd's own passers-by, eight at one go,
## with their real minds. Eight stills, 0.7 s apart, from the skater's camera height, and once close up.
##   tools/shot.sh res://tests/shot_passers.gd out/w.png [SEED=n] [HELD=1: everybody carries something] [NG_PEOPLE=0]      writes w_0.jpg .. w_9.jpg

func _run() -> void:
	if OS.get_environment("NG_PEOPLE") == "0":
		(load("res://player/people.gd") as GDScript).set("off", true)
	if not await boot():
		quit(1)
		return
	seed(int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 3)
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var at := Vector3(-121, 0, -57)
	var walk: Rail = null
	for w: Rail in city.get("walks"):
		if walk == null or float(w.closest(at).gap) < float(walk.closest(at).gap):
			walk = w
	var from: float = walk.closest(at).dist
	var along := walk.tangent(from)
	var side := along.cross(Vector3.UP)
	if side.dot(at - walk.sample(from)) < 0.0:
		side = -side # towards the Cut
	put(walk.sample(from) + side * 9.0 + Vector3.UP * 0.3)
	await wait(1.0)
	for i in 8:
		var p: Vector3 = walk.sample(from + (i - 3.5) * 1.35) + side * [0.3, -0.5, 0.6, -0.2, 0.4, -0.7, 0.5, 0.0][i]
		p.y = (load("res://ai/ai_util.gd") as GDScript).call("ground_y", crowd, p)
		if OS.has_environment("HELD"): # one after the other of what they can carry
			(load("res://ai/ped.gd") as GDScript).set("_habits", 5 * i + 2)
		crowd.call("spawn", "ped", p, {"tag": "civ", "post": p, "cluster": 0, "yaw": atan2(-side.x, -side.z) + sin(i * 2.3) * 0.9})
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 50.0
	root.add_child(cam)
	cam.current = true
	crowd.call("_tidy_street", city.get("walks"))
	var mid := walk.sample(from)
	var out := OS.get_environment("SHOT").get_basename()
	cam.look_at_from_position(mid + side * 6.5 + along * 1.5 + Vector3.UP * 1.3, mid + Vector3.UP * 1.0)
	await wait(4.0)
	var shot := 0
	var t0 := t
	while shot < 10:
		var k := t - t0
		if k > 1.3 and k < 3.2: # there he goes
			put(mid + side * 2.6 + along * (k - 2.2) * 9.0 + Vector3.UP * 2.6)
			s.set("velocity", along * 9.0)
			s.set("state", 1)
		elif k > 3.2:
			put(mid + side * 9.0 + along * 12.0 + Vector3.UP * 0.3)
		if shot >= 8:
			cam.look_at_from_position(mid + side * 3.0 + along * (shot - 8.5) * 4.0 + Vector3.UP * 1.5, mid + along * (shot - 8.5) * 5.0 + Vector3.UP * 1.25)
		await step()
		if k > 0.7 * (shot + 0.5):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s_%d.jpg" % [out, shot], 0.92)
			shot += 1
	Image.create_empty(8, 8, false, Image.FORMAT_RGB8).save_png(OS.get_environment("SHOT"))
	quit()
