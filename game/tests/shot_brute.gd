extends "res://tests/play_boss.gd"
## The brute and the hover-board rider as the game draws them, in the yard's own light, through a lens like the
## game's, at 2, 6 and 20 m. Writes <SHOT>_<kind><look>_<metres>.png.   tools/shot.sh res://tests/shot_brute.gd out/a.png
## BARE=1 takes shields and weapons away, to look at what is under them.
## LOOKS=0,1,2 picks the men (crew looks), DIST=2,6,20 the distances, TURN=25 how far they stand from head-on (degrees).

var _cam := Camera3D.new()


func _run() -> void:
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
	_cam.fov = 60.0
	var at: Vector3 = (city.get("marks") as Dictionary)["yard"]
	put(at + Vector3(0, 0.2, 30.0))
	await wait(1.0)
	var looks := _list("LOOKS", "0,1")
	var turn := deg_to_rad(float(OS.get_environment("TURN")) if OS.get_environment("TURN") != "" else 25.0)
	var out := OS.get_environment("SHOT").trim_suffix(".png")
	for kind: String in ["brute", "rider"]:
		var man := 0
		for i in (looks[looks.size() - 1] + 1):
			var a: Node3D = crowd.call("spawn", kind, at + Vector3(0, 0.1, -3.0), {"tag": "look%d" % i})
			man = i
			a.rotation.y = PI + turn
			a.set_physics_process(false)
			a.set_process(false)
			await wait(0.5)
			if OS.get_environment("BARE") != "":
				for held: String in ["_shield", "_weapon"]:
					var thing: Variant = a.get(held)
					if thing is Node3D:
						(thing as Node3D).visible = false
			if man in looks:
				for metres: int in _list("DIST", "2,6,20"):
					var middle := a.global_position + Vector3(0, 1.25 if metres == 2 else 1.1, 0)
					_cam.look_at_from_position(middle + Vector3(0, 0.35 + metres * 0.04, metres), middle)
					_cam.current = true
					for f in 4:
						await process_frame
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("%s_%s%d_%d.png" % [out, kind, man, metres])
			a.position.y -= 40.0
	quit()


func _list(key: String, other: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	var said := OS.get_environment(key) if OS.get_environment(key) != "" else other
	for word in said.split(","):
		out.append(int(word))
	return out
