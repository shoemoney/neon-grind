extends SceneTree
## What the people cost, without the city: 26 of the street cast at 1920x1080 on an empty stage, then Voss and the hero
## alone from close by. Prints PERF lines. Runs in half a minute, on older versions of the game too.
##   godot --path . --rendering-driver vulkan --resolution 1920x1080 --script res://tests/perf_cast.gd   [NG_PEOPLE=0: without the bought people]

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_go.call_deferred()


func _mem() -> PackedFloat32Array:
	return PackedFloat32Array([RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0, OS.get_static_memory_usage() / 1048576.0])


func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("8fa3d8")
	env.environment.ambient_light_energy = 0.55
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 150, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 62.0
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0.3, 2.0, 7.0), Vector3(0, 0.9, 0))
	cam.current = true
	for i in 20:
		await process_frame
	var kinds: PackedStringArray = []
	for i in range(1, 14):
		var k := "ped" if i == 1 else "ped%d" % i
		if ResourceLoader.exists("res://assets/models/%s.glb" % k):
			kinds.append(k)
	var groups := {"nobody": [], "26 of the street": [], "Voss at 2.5 m": [], "hero at 2.5 m": []}
	for part: Array in [["street", kinds], ["Voss", ["boss"]], ["hero", ["hero"]]]:
		var before := _mem()
		var t := Time.get_ticks_usec()
		var title: String = {"street": "26 of the street", "Voss": "Voss at 2.5 m", "hero": "hero at 2.5 m"}[part[0]]
		for i in (26 if part[0] == "street" else 1):
			var h := Humanoid.create(part[1][i % part[1].size()], i)
			root.add_child(h)
			if part[0] == "street":
				h.position = Vector3((i % 7 - 3) * 1.1, 0, 2.5 - (i / 7) * 2.4)
			else:
				h.position = Vector3(0, 0.35, 4.5)
			h.rotation.y = PI
			(groups[title] as Array).append(h)
		var made := (Time.get_ticks_usec() - t) / 1000.0
		for i in 8:
			await process_frame
		var after := _mem()
		print("PERF made %-7s %d kinds in %.0f ms: textures +%.1f MB, meshes +%.1f MB, main memory +%.1f MB" % [part[0], part[1].size(), made, after[0] - before[0], after[1] - before[1], after[2] - before[2]])
	var street := _mem()[0] # everybody who can ever be met, not only the 26 at hand
	var all: Array[Node] = []
	for kind in Humanoid.STREET:
		for person in 15:
			all.append(Humanoid.create(kind, person))
	for i in 3:
		await process_frame
	print("PERF the whole street cast: %.1f MB of textures more than those 26" % (_mem()[0] - street))
	for h in all:
		h.free()
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var gpu := {}
	var cpu := {}
	var frame := {}
	for title: String in groups:
		gpu[title] = []
		cpu[title] = []
		frame[title] = []
	for round_ in 3:
		for title: String in groups:
			for other: String in groups:
				for h: Humanoid in groups[other]:
					h.visible = other == title
					h.set_process(other == title)
			for i in 36:
				var t2 := Time.get_ticks_usec()
				await process_frame
				if i >= 12:
					(gpu[title] as Array).append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
					(cpu[title] as Array).append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
					(frame[title] as Array).append((Time.get_ticks_usec() - t2) / 1000.0)
	for title: String in groups:
		var tris := 0
		for h: Humanoid in groups[title]:
			h.visible = true
			for m: MeshInstance3D in h.find_children("*", "MeshInstance3D", true, false):
				if m.is_visible_in_tree() and m.mesh:
					tris += m.mesh.get_faces().size() / 3
			h.visible = false
		var pose := 0.0
		for n in 60:
			var t3 := Time.get_ticks_usec()
			for h: Humanoid in groups[title]:
				h.advance(1.0 / 60.0)
			pose += (Time.get_ticks_usec() - t3) / 60000.0
		print("PERF %-17s gpu %.2f ms  render cpu %.2f ms  frame %.2f ms  posing %.2f ms  %d triangles" % [title, _mid(gpu[title]), _mid(cpu[title]), _mid(frame[title]), pose, tris])
	quit()


func _mid(v: Array) -> float:
	v.sort()
	return v[v.size() / 2]
