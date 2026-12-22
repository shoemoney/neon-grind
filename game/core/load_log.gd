extends RefCounted
## Where loading time goes. Set NG_LOADLOG=<file or 1>: every mark() writes seconds since the engine started, frames drawn
## and materials compiled so far. Silent otherwise.

static var _last := 0.0


static func mark(what: String) -> void:
	if not OS.has_environment("NG_LOADLOG"):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var p: Array[int] = []
	for id: int in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		p.append(int(Performance.get_monitor(id)))
	var line := "LOAD %6.2f  +%5.2f  frame %4d  canvas %d mesh %d surface %d draw %d special %d  %s" % [now, now - _last, Engine.get_process_frames(), p[0], p[1], p[2], p[3], p[4], what]
	_last = now
	print(line)
