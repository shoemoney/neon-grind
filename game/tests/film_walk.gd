extends "res://tests/play_boss.gd"
## Three walkers side on, the lens low beside the middle one, eight seconds. Feet, arms and pace as a player sees them.
## MOVIE: godot --path . --fixed-fps 60 --write-movie out.avi --script res://tests/film_walk.gd


func _run() -> void:
	seed(4)
	if not await boot():
		quit(1)
		return
	crowd.set("ambient_gangs", false)
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 42.0
	root.add_child(cam)
	var marks: Dictionary = city.get("marks")
	var home: Vector3 = marks["spawn"]
	var walk: Rail = null
	for w: Rail in city.get("walks"):
		if walk == null or float(w.closest(home).gap) < float(walk.closest(home).gap):
			walk = w
	# the longest straight stretch of that pavement
	var best := 0.0
	var run := 0.0
	var from := 0.0
	var at := 0.0
	var start := 0.0
	while at < walk.length:
		if walk.tangent(at).dot(walk.tangent(at + 1.0)) > 0.999:
			if run == 0.0:
				start = at
			run += 1.0
			if run > best:
				best = run
				from = start
		else:
			run = 0.0
		at += 1.0
	put(walk.sample(from + 8.0) + walk.tangent(from + 8.0).cross(Vector3.UP) * 16.0 + Vector3.UP * 0.3)
	await wait(2.0)
	crowd.call("clear", "")
	crowd.set("auto_populate", false)
	# the same three bodies every time, moved as the pavement moves them; no phones: both arms free
	var ahead: Vector3 = walk.tangent(from + 6.0)
	var side := ahead.cross(Vector3.UP).normalized()
	var three: Array[Humanoid] = []
	var paces: Array[float] = []
	for i in 3:
		var h := Humanoid.create(["ped13", "ped", "ped8"][i], 4)
		root.add_child(h)
		h.global_position = walk.sample(from + 2.0 + i * 1.3) + side * (-0.7 if i != 1 else 0.0)
		h.rotation.y = atan2(-ahead.x, -ahead.z)
		three.append(h)
		paces.append(h.call("own_pace", 1.3) if h.has_method("own_pace") else 1.3)
		print("FILM pace %d %.2f" % [i, paces[i]])
	var follow := func() -> void:
		var dt := 1.0 / 60.0
		for i in 3:
			three[i].global_position += ahead * paces[i] * dt
			three[i].locomotion(paces[i], dt)
		var mid := three[1].global_position
		cam.look_at_from_position(mid + side * 4.2 + Vector3.UP * 0.65, mid + Vector3.UP * 0.8)
		cam.make_current()
	process_frame.connect(follow)
	await wait(1.5)
	print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
	await wait(8.2)
	print("FILM done")
	quit()
