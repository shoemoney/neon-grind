extends "res://tests/play.gd"
## What a frame costs where it hurts: the film bot plays plaza, yard fight, mega drop and Voss for half a minute in real
## time at the 60 cap, one unshown draw a frame as the jury's recorder does, and every frame is written to PERF_LOG
## (JSON lines): wall time, processor work, GPU time and its passes, pipelines compiled, nodes and sounds born in it.
## A res://tp.gd with per-script timers (a scratch copy only) adds where the processor's time went. Both graphics locks:
## Headless with --fixed-fps 60 it measures the processor alone and needs no lock.
##   flock /tmp/ng_gpu.lock flock /tmp/ng_gpu2.lock env PERF_LOG=/tmp/f.jsonl tools/shot.sh res://tests/perf_fight.gd /tmp/f.png NG_GPU_LOCK=/tmp/ng_perf_inner.lock

var _scene_name := ""
var _log: PackedStringArray = []
var _us := 0
var _turn := 0
var _began := 0
var _drawn := 0
var _proc_at := 0 ## where the frame stands: physics done, then scripts done
var _pre := 0
var _ticks := 0
var _born := {}
var _compiled := 0
var _tp: GDScript


func _initialize() -> void:
	super()
	_tp = load("res://tp.gd") if ResourceLoader.exists("res://tp.gd") else null
	process_frame.connect(_frame)
	RenderingServer.frame_pre_draw.connect(func() -> void: _pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _drawn = Time.get_ticks_usec())
	physics_frame.connect(func() -> void:
		_ticks += 1
		if _turn == 0: _turn = Time.get_ticks_usec())
	node_added.connect(func(n: Node) -> void:
		var k := n.get_class()
		_born[k] = int(_born.get(k, 0)) + 1)


## Headless the game skips building the crew's kit at load; a player's does not, so it is done here too.
func boot() -> bool:
	if not await super():
		return false
	var gear := load("res://ai/gear.gd") as GDScript
	if DisplayServer.get_name() == "headless" and gear.has_method("warm"):
		await gear.call("warm")
	return true


func _scene(name_: String, c: Dictionary) -> void:
	var mine := c.duplicate()
	mine.secs = {"plaza": 6.0, "yard": 9.0, "mega": 6.0, "boss": 10.0}.get(name_, 6.0)
	if OS.has_environment("PERF_SECS"):
		mine.secs = float(OS.get_environment("PERF_SECS"))
	mine.erase("finish")
	_scene_name = name_
	OS.set_environment("SECS", str(mine.secs))
	await super(name_, mine)


func _passes(rd: RenderingDevice) -> Dictionary:
	var out := {}
	if rd == null: # headless: the processor alone
		return out
	var n := rd.get_captured_timestamps_count()
	for i in n - 1:
		var k := rd.get_captured_timestamp_name(i)
		out[k] = float(out.get(k, 0.0)) + (rd.get_captured_timestamp_gpu_time(i + 1) - rd.get_captured_timestamp_gpu_time(i)) / 1000000.0
	return out


func _frame() -> void:
	var us := Time.get_ticks_usec()
	var view := root.get_viewport_rid()
	if _us == 0:
		Engine.max_fps = 60
		print("PERF gpu=%s cpu=%s" % [RenderingServer.get_video_adapter_name(), OS.get_processor_name()])
	elif _film_from >= 0:
		if _log.is_empty():
			RenderingServer.viewport_set_measure_render_time(view, true)
			RenderingServer.render_loop_enabled = false
		var rd := RenderingServer.get_rendering_device()
		if rd:
			rd.free_rid(rd.storage_buffer_create(16)) # something waits to be freed, so the engine draws this frame
		var c := 0
		for id: int in [Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
			c += int(Performance.get_monitor(id))
		var on := driving and _curtain.color.a < 0.01
		var row := {"s": _scene_name, "on": on, "f": Engine.get_process_frames(), "ms": (us - _us) / 1000.0, "work": (_drawn - _began) / 1000.0,
			"gpu": RenderingServer.viewport_get_measured_render_time_gpu(view), "rcpu": RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu(),
			"phys": (_proc_at - _began) / 1000.0, "idle": (_pre - _proc_at) / 1000.0, "draw": (_drawn - _pre) / 1000.0, "ticks": _ticks, "comp": c - _compiled, "born": _born, "nodes": get_node_count(),
			"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "vmem": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
			"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), "pass": _passes(rd)}
		if _tp:
			row.tp = (_tp.get("t") as Dictionary).duplicate()
			row.calls = (_tp.get("calls") as Dictionary).duplicate()
		_log.append(JSON.stringify(row))
		_compiled = c
	if _tp:
		(_tp.get("t") as Dictionary).clear()
		(_tp.get("calls") as Dictionary).clear()
	_born = {}
	_ticks = 0
	_us = us
	_proc_at = us
	_began = _turn if _turn > 0 else us
	_turn = 0


func _finalize() -> void:
	var f := FileAccess.open(OS.get_environment("PERF_LOG"), FileAccess.WRITE)
	f.store_string("\n".join(_log) + "\n")
	print("PERF frames=%d" % _log.size())
