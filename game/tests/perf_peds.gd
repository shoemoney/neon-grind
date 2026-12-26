extends "res://tests/play_boss.gd"
## What the living crowd costs: CPU and GPU time of one fixed view of the plaza stands and the street under them, with the
## real audience and walkers in it (perf_crowd.gd draws bodies that nobody drives).   tools/shot.sh res://tests/perf_peds.gd out.png


func _run() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("ambient_gangs", false)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	cam.look_at_from_position(Vector3(-10.0, 3.5, -52.0), Vector3(-23.6, 4.0, -56.4))
	put(Vector3(-6, 0.3, -52), Vector3.LEFT)
	var aud: Node3D = crowd.get("audience")
	var t0 := t
	while (aud.get("spot") != 0 or (aud.get("fans") as Array).size() < aud.get("wanted")) and t - t0 < 15.0:
		await wait(0.2)
	await wait(6.0)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu: Array = []
	var frame: Array = []
	var work: Array = []
	for i in 900:
		cam.current = true
		var t1 := Time.get_ticks_usec()
		await process_frame
		frame.append((Time.get_ticks_usec() - t1) / 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		work.append((Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
	for a: Array in [gpu, frame, work]:
		a.sort()
	print("PERF live: gpu %.2f ms  frame %.2f ms  scripts %.2f ms  (%d fans, %d actors)" % [gpu[450], frame[450], work[450], (aud.get("fans") as Array).size(), (crowd.get("actors") as Array).size()])
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
