extends "res://tests/play_boss.gd"
## Boots, waits for the title-ready moment and quits. With NG_LOADLOG=1 the log says where the time went;
## FRAMES=1 adds what a frame cost in each second: how many, milliseconds, of which GPU and render thread.

var _rows: Dictionary = {} ## second -> [frames, ms, gpu ms, render ms]
var _last := 0


func _tick() -> void:
	var now := Time.get_ticks_usec()
	var v := root.get_viewport_rid()
	var row: Array = _rows.get_or_add(now / 1000000, [0, 0.0, 0.0, 0.0])
	row[0] += 1
	row[1] += (now - _last) / 1000.0
	row[2] += RenderingServer.viewport_get_measured_render_time_gpu(v)
	row[3] += RenderingServer.viewport_get_measured_render_time_cpu(v)
	_last = now


func _run() -> void:
	root.child_entered_tree.connect(func(n: Node) -> void:
		if n.scene_file_path == "res://main.tscn":
			set_deferred("current_scene", n))
	if OS.has_environment("FRAMES"):
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
		_last = Time.get_ticks_usec()
		process_frame.connect(_tick)
	if await boot():
		print("LOAD done")
	for s_: int in _rows:
		var r: Array = _rows[s_]
		print("FRAMES %3d s: %3d frames, %6.1f ms each, gpu %5.1f, render cpu %5.1f" % [s_, r[0], r[1] / r[0], r[2] / r[0], r[3] / r[0]])
	quit()
