extends "res://tests/play_boss.gd"
## What the set of the Voss fight costs, on and off by turns in one run (other work on the card cancels out): the live
## screens with their second camera, cables and barrier. Also draws the terrace costs with no fight at all.
##   NG_GPU_LOCK=/tmp/ng_gpu.lock flock /tmp/ng_gpu2.lock tools/shot.sh res://tests/perf_voss.gd out.png


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if not await boot():
		quit(1)
		return
	put(center + Vector3(0, 0.2, 12))
	g.set("max_hp", 100000.0)
	g.set("hp", 100000.0)
	await wait(2.0)
	var calls := 0.0
	for i in 60:
		await process_frame
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	print("PERF terrace, no fight: %.0f draw calls, %.2f ms" % [calls / 60.0, await _median(240)])
	spawn_boss()
	await wait(2.0)
	var arena: Node3D = boss.get("arena")
	if arena.get("dressing") == null:
		print("PERF fight: %.2f ms" % await _median(600))
		quit()
		return
	boss.process_mode = Node.PROCESS_MODE_DISABLED # held still: both sides see the same picture
	for n: Node in arena.get_children():
		if n.get("_view") != null:
			await _broadcast(n)
	var sides := {"screens": arena.get_children().filter(func(n: Node) -> bool: return n.get("_view") != null), "cables and barrier": [arena.get("dressing")]}
	for what: String in sides:
		var on: Array[float] = []
		var off: Array[float] = []
		for round_ in 8:
			for shown: bool in [true, false]:
				for n: Node3D in sides[what]:
					n.visible = shown
					n.process_mode = Node.PROCESS_MODE_ALWAYS if shown else Node.PROCESS_MODE_DISABLED
				await _median(20)
				(on if shown else off).append(await _median(120))
		for n: Node3D in sides[what]:
			n.visible = true
			n.process_mode = Node.PROCESS_MODE_INHERIT
		on.sort()
		off.sort()
		print("PERF %s: on %.3f ms, off %.3f ms, costs %.3f ms" % [what, on[4], off[4], on[4] - off[4]])
	quit()


## Milliseconds the engine itself measured for one frame of the main picture (processor plus card): the window of a
## script run is paced by the desktop, so the clock on the wall says nothing.
func _median(frames: int) -> float:
	var rid := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var ms: Array[float] = []
	for i in frames:
		await process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid) + RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
	ms.sort()
	return ms[ms.size() / 2]


## One picture of the broadcast, the same way. It is drawn 12 times a second, so a sixtieth of a second pays a fifth.
func _broadcast(screen: Node) -> void:
	var view: SubViewport = screen.get("_view")
	var rid := view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var ms: Array[float] = []
	for i in 200:
		view.render_target_update_mode = SubViewport.UPDATE_ONCE
		await process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid) + RenderingServer.viewport_get_measured_render_time_cpu(rid))
	ms.sort()
	print("PERF broadcast: %.3f ms a picture (card and processor), %.3f ms a frame at 12 a second" % [ms[100], ms[100] / 5.0])
