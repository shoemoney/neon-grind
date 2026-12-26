extends "res://tests/measure_hidden.gd"
## The places the testers lost him in, one after another, the same for any build: set down, rolling, turning once.
## SCRIPT=res://tests/shot_lens.gd m5film.sh <tree> out.mp4 x x   (the log says which film second is which place)

## name, where he is set down, the way he faces (zero: the most open way from there)
const SPOTS: Array = [
	["shutters", Vector3(18.7, 0.2, -73.7), Vector3.ZERO],
	["awning", Vector3(8.9, 0.2, -81.1), Vector3.ZERO],
	["stall", Vector3(12.0, 0.2, -73.7), Vector3.ZERO],
	["hq_door", Vector3(3.0, 0.25, 138.3), Vector3(0.35, 0, -1)],
	["hq_side", Vector3(22.6, 0.25, 150.0), Vector3(1, 0, -0.3)],
	["under_walk", Vector3(-114.0, -6.8, 64.0), Vector3(0, 0, 1)],
	["yard_fence", Vector3(75.4, 0.2, 104.0), Vector3(1, 0, 0.25)],
	["tree_1", Vector3.ZERO, Vector3.ZERO],
	["tree_2", Vector3.ZERO, Vector3.ZERO],
	["booth", Vector3(9.84, 0.2, 138.47), Vector3(1, 0, 0)],
	["hq_in", Vector3(9.87, 0.2, 142.57), Vector3(0, 0, 1)],
	["row_2", Vector3(8.93, 0.2, -87.22), Vector3(0, 0, 1)],
	["row_roof", Vector3(19.0, 0.2, -73.7), Vector3(-1, 0, 0)],
	["cut_2", Vector3(-116.88, -4.95, 11.01), Vector3(0, 0, -1)],
	["post_plaza", Vector3(0, 0, -6), Vector3.ZERO],
	["post_yard", Vector3(73, 0, 115), Vector3.ZERO],
	["wallride", Vector3(95.5, 0.2, 88.4), Vector3(1, 0, -0.42)],
]


func _run() -> void:
	root.size = Vector2i(1280, 720)
	OS.unset_environment("SECS")
	if not await boot():
		quit(1)
		return
	current_scene = main
	cam = (main.get("rig") as Node).get("camera")
	for n: Node in main.find_children("*", "", true, false):
		if n.get_script() != null and (n.get_script() as Script).resource_path == "res://player/rider_visual.gd":
			body = n.get("hero")
	for i in 30:
		await process_frame
	idx = Index.new()
	idx.setup(city)
	while not idx.done():
		idx.build(pos(), 100.0)
	var trees: Array[Vector3] = []
	for n: Node in (city as Node).find_children("*", "CollisionShape3D", true, false):
		var shape := n as CollisionShape3D
		if shape.shape is BoxShape3D and (shape.shape as BoxShape3D).size.is_equal_approx(Vector3(0.22, 2.4, 0.22)):
			trees.append(shape.global_position)
	await _ride_out()
	await _fade(1.0, 1)
	_film_from = Engine.get_process_frames()
	print("FILM cut=%.3f" % (_film_from / 60.0))
	_curtain.color.a = 0.0
	_begin()
	var tree_n := 0
	for spot: Array in SPOTS:
		var at: Vector3 = spot[1]
		var face: Vector3 = spot[2]
		if String(spot[0]).begins_with("tree"):
			var trunk := trees[(3 + tree_n * 11) % trees.size()]
			tree_n += 1
			face = Vector3(-trunk.x, 0, -trunk.z).normalized()
			at = Vector3(trunk.x, trunk.y - 1.1, trunk.z) + face * 2.8
		if String(spot[0]).begins_with("post"): # the nearest thin upright to there, and him just past it
			var best := Vector3(1e6, 0, 0)
			var near: Vector3 = spot[1]
			for n: Node in (city as Node).get_children():
				var kit: Variant = n.get("kit")
				if kit is Object and "uprights" in kit:
					for post: PackedVector3Array in kit.get("uprights"):
						if post[1].y - post[0].y > 2.0 and post[0].y < 1.0 and Vector2(post[0].x - near.x, post[0].z - near.z).length() < Vector2(best.x - near.x, best.z - near.z).length():
							best = post[0]
			face = Vector3(1, 0, 0.12).normalized()
			at = Vector3(best.x, maxf(best.y, 0.15), best.z) + face * 1.5
			print("BOT POST at %s" % str(best.snappedf(0.1)))
		if face == Vector3.ZERO:
			var far := 0.0
			for i in 8:
				var way := Vector3(sin(TAU * i / 8.0), 0, cos(TAU * i / 8.0))
				var reach: float = minf(idx.first(at + Vector3.UP * 1.4, at + Vector3.UP * 1.4 + way * 12.0), 12.0)
				if reach > far:
					far = reach
					face = way
		if spot[0] == "under_walk": # on the drain's floor, whatever its depth there
			var down := (city as Node3D).get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, -1.0, at.z), Vector3(at.x, -20.0, at.z), 1))
			if not down.is_empty():
				at = down.position
		var before: Dictionary = sum.duplicate()
		put(at + Vector3.UP * 0.05, face.normalized())
		var riding: bool = spot[0] == "wallride" # (as in test_camera: at speed, ollie, hold grind)
		if riding:
			s.set("velocity", face.normalized() * 9.0)
			for a: Node in (crowd.get("actors") as Array).duplicate(): # the gang in the yard would make it a fight
				if a.get("hostile") != null:
					a.set("hostile", false)
		var times := PackedStringArray()
		var t := 0.0
		var shots := [0.5, 0.8, 1.1] if riding else [0.5, 1.0, 1.6]
		while t < 2.0:
			await process_frame
			t += 1.0 / 60.0
			if riding:
				s.set("virtual_input", {"fwd": 1.0, "ollie": 1.0 if t < 0.12 else 0.0, "grind": 1.0 if st() in [AIR, WALLRIDE] else 0.0})
			else:
				s.set("virtual_input", {"fwd": 1.0, "right": 1.0 if t > 0.8 and t < 1.3 else 0.0})
			if t > 0.3:
				_look_once(spot[0], t)
			if not shots.is_empty() and t >= shots[0]:
				shots.pop_front()
				times.append("%.2f%s" % [_film_time(), "w" if st() == WALLRIDE else ""])
		for kind: String in run:
			if not (run[kind] as Array).is_empty():
				_end(run[kind], sum)
				run[kind] = []
		var n: int = sum.n - before.n
		print("BOT AT %-10s hidden %.0f%% panel %.0f%% frames %s" % [spot[0], 100.0 * (sum.hidden - before.hidden) / maxf(n, 1.0), 100.0 * (sum.panel - before.panel) / maxf(n, 1.0), " ".join(times)])
	quit()
