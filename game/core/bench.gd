extends Node
## NG_BENCH=<out.txt>: skates every district with vsync off, writes average and 1%-low fps, then quits.

var main: Node

func _ready() -> void:
	main = get_parent()
	_go()

func _go() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var sk: Node3D = G.player
	sk.set("use_virtual_input", true)
	var marks: Dictionary = G.city.get("marks")
	var lines: PackedStringArray = ["%s, %s, %s, quality %d" % [RenderingServer.get_video_adapter_name(), OS.get_name(), str(get_window().size), int(G.settings.quality)]]
	for id: String in ["spawn", "cut_south", "neon_row", "yard", "heights", "hq", "boss_arena"]:
		if not marks.has(id):
			continue
		sk.call("teleport", marks[id] + Vector3.UP * 0.2, Vector3.FORWARD)
		if id == "yard":
			main.get("crowd").call("spawn_wave", "thug", 6, marks[id], 8.0, "bench")
		sk.set("virtual_input", {"fwd": 1.0})
		await get_tree().create_timer(1.5).timeout
		var ms: PackedFloat32Array = []
		var last := Time.get_ticks_usec()
		var until := last + 4000000
		while last < until:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			ms.append((now - last) / 1000.0)
			last = now
		ms.sort()
		var sum := 0.0
		for v in ms:
			sum += v
		lines.append("%-11s avg %5.0f fps   1%% low %5.0f fps   worst %.1f ms   draws %d" % [id, 1000.0 * ms.size() / sum, 1000.0 / ms[int(ms.size() * 0.99) - 1], ms[ms.size() - 1], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	var f := FileAccess.open(OS.get_environment("NG_BENCH"), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	get_tree().quit()
