extends SceneTree
## The real title screen, as a player first sees it. SHOT = output png. PAGE=map|pause|shop opens that page over real play instead.
func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()

func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	await create_timer(1.5).timeout
	var e := InputEventAction.new()
	e.action = "ui_accept"
	e.pressed = true
	Input.parse_input_event(e)
	await create_timer(float(OS.get_environment("WAIT")) if OS.has_environment("WAIT") else 3.0).timeout
	if OS.has_environment("PAGE"):
		root.get_node("G").set("missions_done", {"m1": true})
		current_scene.call("_on_start", false)
		var menus: Node = current_scene.get("menus")
		menus.call("close_all")
		await create_timer(2.0).timeout
		menus.call("open_" + OS.get_environment("PAGE"))
		await create_timer(1.0).timeout
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
