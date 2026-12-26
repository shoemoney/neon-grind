extends "res://tests/play_boss.gd"
## The arena without HUD from fixed places: <out>/top.png, north.png, east.png, south.png, rim.png
##   tools/shot.sh res://tests/shot_arena.gd out/arena.png      BOSS=1: with the fight's furniture
## Filmed (m5film.sh, no SHOT) it prints "FILM at=<s> <name>" for each view instead; cut the stills from the movie.


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_base_dir()
	var from := Engine.get_process_frames()
	print("FILM cut=%.3f" % (from / 60.0))
	put(center + Vector3(0, 0.2, 9))
	if OS.has_environment("BOSS"):
		spawn_boss()
		g.set("max_hp", 100000.0)
		g.set("hp", 100000.0)
	await wait(2.5)
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	cam.current = true
	g.set("camera", cam)
	for v: Array in [["top", Vector3(0, 62, 8), Vector3(0, 0, -1), 50.0], ["gallery", Vector3(2, 4.5, -6), Vector3(-1, 2.5, -20), 62.0], ["north", Vector3(0, 5.5, 13), Vector3(0, 2.5, -10), 72.0], ["east", Vector3(-13, 5.5, 2), Vector3(12, 2.0, -3), 72.0], ["west", Vector3(13, 5.5, 2), Vector3(-12, 2.0, -3), 72.0], ["south", Vector3(0, 5.5, -13), Vector3(0, 2.0, 12), 72.0], ["rim", Vector3(4, 2.6, -8), Vector3(-6, 2.0, -20), 65.0]]:
		cam.fov = v[3]
		cam.look_at_from_position(center + v[1], center + v[2])
		cam.current = true
		await wait(0.5)
		cam.current = true
		print("FILM at=%.2f %s" % [(Engine.get_process_frames() - from) / 60.0, v[0]])
		if out != "":
			await save("%s/%s.png" % [out, v[0]])
		await wait(0.2)
	quit()
