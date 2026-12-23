extends SceneTree
## Cost of every UI page in the real game: draw calls split into 3D, shadow and canvas, and script time per frame.
## Run windowed: tools/shot.sh res://tests/perf_ui.gd out.png

var G: Node


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _info(type: int) -> int:
	return RenderingServer.viewport_get_render_info(root.get_viewport_rid(), type, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)


## One frame with the display out of the picture: the engine's own drawing is off and we ask for it here,
## so vsync and a busy screen do not hide what the game costs. Returns [script ms, draw ms].
func _frame() -> Array:
	var a := Time.get_ticks_usec()
	await process_frame
	var b := Time.get_ticks_usec()
	RenderingServer.force_draw(false)
	return [(b - a) / 1000.0, (Time.get_ticks_usec() - b) / 1000.0]


func _median(rows: Array, i: int) -> float:
	var v := rows.map(func(r: Array) -> float: return r[i])
	v.sort()
	return v[v.size() / 2]


func _measure(name: String) -> void:
	for i in 25:
		await _frame()
	var rows := []
	for i in 30:
		rows.append(await _frame())
	print("PERF %-22s total=%d 3d=%d shadow=%d canvas=%d script=%.2fms draw=%.2fms" % [name, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), _info(0), _info(1), _info(2), _median(rows, 0), _median(rows, 1)])


## The slowest frames right after `act`, as script + draw.
func _spike(name: String, act: Callable, frames: int = 60) -> void:
	act.call()
	var rows := []
	for i in frames:
		var r: Array = await _frame()
		rows.append([r[0] + r[1], r[0], r[1], i])
	rows.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var out := ""
	for r: Array in rows.slice(0, 4):
		out += "  #%d %.0f (script %.0f, draw %.0f)" % [r[3], r[0], r[1], r[2]]
	print("PERF worst after %-12s%s" % [name, out])


func _run() -> void:
	G = root.get_node("G")
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	var menus: Node = main.get("menus")
	var hud: Node = main.get("hud")
	var from := Time.get_ticks_msec()
	while (menus.get("loader") as CanvasItem).visible:
		await process_frame
	print("PERF loading screen stayed %d ms after the game was ready" % (Time.get_ticks_msec() - from))
	RenderingServer.render_loop_enabled = false
	print("PERF map picture taken before play: %s" % (menus.get("view").get("map") as Object).call("ready_for", G.get("city")))
	await _measure("title")
	G.set("missions_done", {"m1": true})
	await _spike("start", func() -> void: main.call("_on_start", false))
	await _measure("play")
	hud.set("visible", false)
	await _measure("play, no hud")
	hud.set("visible", true)
	for page: String in ["pause", "map", "shop"]:
		await _spike(page, func() -> void: menus.call("open_" + page), 20)
		await _measure(page)
		menus.get("view").call("hide")
		await _measure(page + ", view hidden")
		menus.get("view").call("show")
		menus.call("close_all")
		G.call("set_state", "play")
	menus.call("open_pause")
	menus.call("_push", "photo")
	menus.get("photo").call("enter")
	await _measure("photo")
	menus.get("photo").call("orbit", 0.0, 0.3, 6.0)
	await _measure("photo, high and far")
	RenderingServer.render_loop_enabled = true
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
