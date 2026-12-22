extends SceneTree
## The real title screen, as a player first sees it. SHOT = output png.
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
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
