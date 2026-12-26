extends "res://tests/play.gd"
## What the view round the city costs: the card with the hole in the city's materials and without it, turn about, at
## five places; and the processor time of the camera's looking. Needs a picture and a quiet card.
## On the card take both lanes; on the M5 (m5film.sh) only the processor line means anything.

const Hole := preload("res://look/lens_hole.gd")


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if not await boot():
		quit(1)
		return
	current_scene = main
	var rig: Node = main.get("rig")
	var view := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(view, true)
	var dressed := {} # material -> the copy with the hole
	var was := {} # copy -> the shader it was made from
	for from: Shader in Hole._made:
		if Hole._made[from] != null:
			was[Hole._made[from]] = from
	for n: Node in (city as Node).find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = n.mesh if n is MeshInstance3D else (n.multimesh.mesh if n is MultiMeshInstance3D and n.multimesh else null)
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var m: Material = n.get_active_material(i) if n is MeshInstance3D else (n.material_override if n.material_override else mesh.surface_get_material(i))
			if m is ShaderMaterial and was.has(m.shader):
				dressed[m] = m.shader
	print("BOT PERF materials dressed: %d, shaders: %d" % [dressed.size(), was.size()])
	var marks: Dictionary = city.get("marks")
	var on := PackedFloat32Array()
	var off := PackedFloat32Array()
	for mark: String in ["spawn", "neon_row", "cut", "yard", "heights", "hq"]:
		put(marks[mark] + Vector3.UP * 0.2, Vector3.FORWARD)
		for i in 240:
			await process_frame
		for turn in 6:
			var with := turn % 2 == 0
			for m: ShaderMaterial in dressed:
				m.shader = dressed[m] if with else was[dressed[m]]
			for i in 20:
				await process_frame
			for i in 60:
				await process_frame
				(on if with else off).append(RenderingServer.viewport_get_measured_render_time_gpu(view))
	for m: ShaderMaterial in dressed:
		m.shader = dressed[m]
	on.sort()
	off.sort()
	print("BOT PERF card ms median: with %.2f without %.2f; worst tenth: with %.2f without %.2f" % [on[on.size() / 2], off[off.size() / 2], on[on.size() * 9 / 10], off[off.size() * 9 / 10]])
	# the processor: the same calls the camera makes each picture, riding about the stalls
	var cam: Camera3D = rig.get("camera")
	var spent := PackedFloat32Array()
	put(Vector3(12, 0.25, -73.7), Vector3(1, 0, 0))
	for i in 600:
		s.set("virtual_input", {"fwd": 1.0, "left": 1.0 if (i / 90) % 2 == 0 else 0.0})
		await process_frame
		var pos_ := pos()
		var us := Time.get_ticks_usec()
		rig.call("_veiled", cam.global_position, s)
		rig.call("_walled", cam.global_position, pos_)
		rig.call("_walled", cam.global_position, pos_ + Vector3(1, 0, 0))
		if i % 4 == 0:
			rig.call("_sheeted", cam.global_position, pos_)
		spent.append((Time.get_ticks_usec() - us) / 1000.0)
	spent.sort()
	print("BOT PERF processor ms a picture: median %.3f, worst tenth %.3f, worst %.3f" % [spent[spent.size() / 2], spent[spent.size() * 9 / 10], spent[-1]])
	var sight: RefCounted = rig.get("_sight")
	print("BOT PERF index done %s" % sight.done())
	quit()
