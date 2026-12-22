extends SceneTree
## CPU cost per subsystem: runs the real game headless and disables one system at a time.
func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()

## Wall-clock cost of a frame: headless has no vsync, so frames per second is the honest number.
func _fps() -> float:
	var t0 := Time.get_ticks_usec()
	for i in 300:
		await process_frame
	return (Time.get_ticks_usec() - t0) / 300000.0

func _avg(n: int) -> Array:
	var a := 0.0
	var b := 0.0
	for i in n:
		await process_frame
		a += Performance.get_monitor(Performance.TIME_PROCESS)
		b += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	return [a / n * 1000.0, b / n * 1000.0, await _fps()]

func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var m := current_scene
	root.get_node("G").set("missions_done", {"m1": true})
	m.call("_on_start", false)
	await create_timer(6.0).timeout
	print("ALL ", await _avg(90))
	for n in ["traffic", "crowd", "combat", "missions", "hud", "menus", "visual", "rig", "skater", "look", "city"]:
		var node: Node = m.get(n)
		node.process_mode = Node.PROCESS_MODE_DISABLED
		await create_timer(2.2).timeout
		print("-", n, " ", await _avg(90))
	quit()
