extends SceneTree
## The early game as pictures: the rail step after its blink, the first fight, the flood at his heels, the coins.
##   tools/shot.sh res://tests/shot_early.gd out/p.png

var main: Node
var m: Node
var s: Node3D

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()

func _save(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg(OS.get_environment("SHOT").get_basename() + "_%s.jpg" % n, 0.9)

func _secs(x: float) -> void:
	await create_timer(x).timeout

func _run() -> void:
	await process_frame
	var g := root.get_node("G")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("ready_to_play"):
		await process_frame
	m = main.get("missions")
	s = main.get("skater")
	main.call("_on_start", true)
	m.set("flyovers", false)
	m.call("start", "m1")
	m.call("_begin_step", 3)
	await _secs(1.3)
	var r: Rail = m.call("_long_rail")
	print("RAIL marked end %s, he stands at %s" % [m.call("_rail_end"), s.position])
	print("RAIL a nearer one in the picture: %s" % m.call("_nearer_rail", r, root.get_camera_3d().global_position, -root.get_camera_3d().global_basis.z, root.get_camera_3d().global_position.distance_to(m.call("_rail_end"))))
	await _save("rail")
	m.call("abort")
	g.set("missions_done", {"m1": true, "m2": true})
	g.set("upgrades", {"pop": 1})
	s.call("teleport", Vector3(-64, 0.3, 64), Vector3(-1, 0, 0.02))
	await _secs(1.0)
	await _save("coins")
	s.call("teleport", m.call("mark", "cut_south"), Vector3.FORWARD)
	m.call("start", "m3")
	s.set("use_virtual_input", true)
	s.set("virtual_input", {"fwd": 1.0})
	var flood: Node3D = m.get("pieces").get("flood")
	for i in 3:
		await _secs(1.0)
		flood.call("place", s.position.z + [14.0, 8.0, 5.0][i])
		await _secs(0.35)
		await _save("flood%d" % i)
	print("FLOOD gap %.1f roar %s" % [flood.call("gap", s.position), (flood.get("_roar") as Array).map(func(p: AudioStreamPlayer3D) -> String: return "%s %.1f dB" % [p.playing, p.volume_db])])
	quit()
