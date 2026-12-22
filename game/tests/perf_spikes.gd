extends "res://tests/play_boss.gd"
## Which frames are slow in real play, and what happened in them. Skates twelve seconds down Neon Row and through the
## yard, and prints the worst frames with what grew in that frame. The third part saves a picture every 1.6 s the way
## tests/play.gd does, its time left out, to see what a picture does to the frame after it.   tools/shot.sh res://tests/perf_spikes.gd out.png

func _run() -> void:
	if not await boot():
		quit(1)
		return
	var util := load("res://ai/ai_util.gd") as GDScript
	for place: Array in [["neon_row", Vector3(0, 0, 1)], ["yard", Vector3(0, 0, 1)], ["neon_row", Vector3(0, 0, 1), true]]:
		put((city.get("marks") as Dictionary)[place[0]] + Vector3(0, 0.2, 0), place[1])
		var rows: Array = []
		var was := _count(util)
		var t0 := Time.get_ticks_usec()
		var start := t0
		s.set("virtual_input", {"fwd": 1.0})
		var next := 0.7
		var after_picture := false
		var pictures: PackedFloat32Array = []
		while Time.get_ticks_usec() - start < 12000000:
			if int((Time.get_ticks_usec() - start) / 1000000.0) % 3 == 2:
				s.set("virtual_input", {"fwd": 1.0, "left": 0.6})
			else:
				s.set("virtual_input", {"fwd": 1.0})
			await process_frame
			var now := Time.get_ticks_usec()
			var c := _count(util)
			rows.append([(now - t0) / 1000.0, (now - start) / 1000000.0, c, was, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
			if after_picture:
				pictures.append((now - t0) / 1000.0)
			after_picture = place.size() > 2 and (now - start) / 1000000.0 >= next
			t0 = now
			was = c
			if after_picture:
				next += 1.6
				root.get_texture().get_image().save_jpg("user://spike.jpg", 0.9)
				t0 = Time.get_ticks_usec()
		var all: Array = rows.map(func(r: Array) -> float: return r[0])
		all.sort()
		print("SPIKE %s: %d frames, middle %.1f ms, 99 of 100 under %.1f, worst %.1f" % [place[0], all.size(), all[all.size() / 2], all[int(all.size() * 0.99)], all[-1]])
		if not pictures.is_empty():
			print("SPIKE frames right after a picture, ms: ", ", ".join(Array(pictures).map(func(v: float) -> String: return "%.1f" % v)))
		rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for r: Array in rows.slice(0, 7):
			var grew: PackedStringArray = []
			for k: String in r[2]:
				if r[2][k] != r[3][k]:
					grew.append("%s %+d" % [k, r[2][k] - r[3][k]])
			print("SPIKE   %.1f ms at %.1f s, scripts %.1f, physics %.1f: %s" % [r[0], r[1], r[4], r[5], ", ".join(grew) if not grew.is_empty() else "nothing new"])
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _count(util: GDScript) -> Dictionary:
	return {"pipelines": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE) + RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH)),
		"bodies built live": int(util.get("made_live")), "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"video MB": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0)}
