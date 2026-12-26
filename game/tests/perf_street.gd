extends SceneTree
## tools/shot.sh res://tests/perf_street.gd out/x.png
## Frame cost at five places with scenes and traffic: median GPU and render-CPU ms, and the script time of the new parts.

const VIEWS := {
	"row": [Vector3(-2.0, 2.3, -92), Vector3(-8, 1.2, -99)],
	"plaza": [Vector3(-26, 2.3, 50), Vector3(-31, 1.2, 43)],
	"yard": [Vector3(67, 2.3, 28), Vector3(73, 1.0, 20)],
	"road": [Vector3(52.0, 3.0, 30), Vector3(60, 0.5, 0)],
	"cut": [Vector3(-108, 2.3, -45), Vector3(-115, 1.2, -52)],
}

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("ready_to_play"):
		await process_frame
	main.call("_on_start", true)
	main.get("missions").call("abort")
	main.get("crowd").set("ambient_gangs", false)
	var cam := Camera3D.new()
	cam.fov = 72.0
	root.add_child(cam)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	for n: String in VIEWS:
		var v: Array = VIEWS[n]
		cam.look_at_from_position(v[0], v[1])
		main.get("skater").call("teleport", (v[0] as Vector3) * Vector3(1, 0, 1) + Vector3(0, 0.3, 0), Vector3.FORWARD)
		for i in 90:
			cam.make_current()
			await process_frame
		var gpu := PackedFloat32Array()
		var cpu := PackedFloat32Array()
		for i in 240:
			cam.make_current()
			await process_frame
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.sort()
		cpu.sort()
		print("MS %s gpu %.2f cpu %.2f draws %d" % [n, gpu[120], cpu[120], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
		var street: Variant = main.get("city").get("_blocks").get("life").get("street")
		if street != null:
			var t := Time.get_ticks_usec()
			for i in 200:
				street.set("_owed", 1.0 / 30.0)
				street.call("_process", 0.0)
			print("MS %s street script %.3f ms a tick (30 a second)" % [n, (Time.get_ticks_usec() - t) / 200000.0])
		var cars: Array = get_first_node_in_group("traffic").get("cars")
		var t := Time.get_ticks_usec()
		for i in 100:
			for c: Node in cars:
				c.call("animate", 1.0 / 60.0)
		print("MS %s cars animate %.3f ms for all %d" % [n, (Time.get_ticks_usec() - t) / 100000.0, cars.size()])
	quit()
