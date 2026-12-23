extends "res://tests/play_boss.gd"
## What the people cost: GPU and CPU time of one fixed view on Neon Row with nobody, with 26 of the old four
## bodies and with 26 of everybody in the street cast; memory; and what the first appearance of each kind costs.
## Works on any build of the game: kinds it does not have are left out.
##   tools/shot.sh res://tests/perf_crowd.gd out.png       (about a minute after loading)

const OLD: PackedStringArray = ["ped", "ped2", "ped3", "ped4"]


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	if not await boot():
		quit(1)
		return
	print("PERF loading %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	crowd.set("auto_populate", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	_memory("after loading")
	var all := PackedStringArray(OLD)
	for i in range(5, 14):
		if ResourceLoader.exists("res://assets/models/ped%d.glb" % i):
			all.append("ped%d" % i)
	var at: Vector3 = (city.get("marks") as Dictionary)["neon_row"]
	put(at + Vector3(0, 0.2, 8.0))
	await wait(2.0)
	# first appearance: made the way the game makes them, one at a time, in a running game
	var idle := await _worst(40)
	var made: PackedStringArray = []
	for kind in all:
		var t1 := Time.get_ticks_usec()
		var body: Node3D = load("res://ai/ai_util.gd").call("humanoid", kind)
		crowd.add_child(body)
		body.global_position = at + Vector3(0, 0.1, -5.0)
		var call_ms := (Time.get_ticks_usec() - t1) / 1000.0
		made.append("%s %.1f/%.1f" % [kind, call_ms, await _worst(6)])
		body.queue_free()
		await process_frame
	print("PERF first appearance, call ms / worst frame ms (idle worst %.1f): %s" % [idle, ", ".join(made)])
	_memory("everybody seen once")
	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 62.0
	root.add_child(cam)
	cam.look_at_from_position(at + Vector3(0.3, 2.0, 1.0), at + Vector3(0, 0.9, -6.0))
	cam.current = true
	var groups := {"nobody": [], "26 of the old four": [], "26 of the whole cast": []}
	for i in 26:
		for title: String in groups:
			if title == "nobody":
				continue
			var from := OLD if title.contains("old") else all
			var h := Humanoid.create(from[i % from.size()], i)
			crowd.add_child(h)
			h.global_position = at + Vector3((i % 7 - 3) * 1.1, 0, -3.5 - (i / 7) * 3.0)
			h.visible = false
			h.set_process(false)
			(groups[title] as Array).append(h)
	await wait(1.0)
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu := {}
	var cpu := {}
	var frame := {}
	for title: String in groups:
		gpu[title] = []
		cpu[title] = []
		frame[title] = []
	for round_ in 4:
		for title: String in groups:
			for other: String in groups:
				for h: Humanoid in groups[other]:
					h.visible = other == title
					h.set_process(other == title)
			for i in 45:
				var t2 := Time.get_ticks_usec()
				await process_frame
				if i >= 15:
					(gpu[title] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
					(cpu[title] as Array).append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + Performance.get_monitor(Performance.TIME_PROCESS) * 0.0)
					(frame[title] as Array).append((Time.get_ticks_usec() - t2) / 1000.0)
	for title: String in groups:
		var posing := 0.0
		for n in 60: # scripts alone: one step of everybody
			var t3 := Time.get_ticks_usec()
			for h: Humanoid in groups[title]:
				h.advance(1.0 / 60.0)
			posing += (Time.get_ticks_usec() - t3) / 1000.0 / 60.0
		print("PERF %-22s gpu %.2f ms  render cpu %.2f ms  frame %.2f ms  posing %.2f ms" % [title, _mid(gpu[title]), _mid(cpu[title]), _mid(frame[title]), posing])
	_memory("at the end")
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _memory(when: String) -> void:
	print("PERF memory %s: video %.0f MB (textures %.0f, buffers %.0f), script and engine %.0f MB" % [when,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0,
		OS.get_static_memory_usage() / 1048576.0])


func _mid(v: Array) -> float:
	v.sort()
	return v[v.size() / 2]


func _worst(frames: int) -> float:
	var worst := 0.0
	for i in frames:
		var t1 := Time.get_ticks_usec()
		await process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - t1) / 1000.0)
	return worst
