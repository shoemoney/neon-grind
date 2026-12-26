extends "res://tests/play.gd"
## Five moments of settings going back to the title. --fixed-fps 60 makes them the same every run.
##   OUTDIR=/tmp/out ... --fixed-fps 60 --script res://tests/shot_ui_turn.gd


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	var menus: Node = main.get("menus")
	menus.call("close_all")
	g.call("set_state", "title")
	menus.call("_open", "title")
	await create_timer(1.0).timeout
	menus.call("_push", "settings")
	await create_timer(1.5).timeout
	menus.call("back")
	var n := 0
	for frame in 16:
		await process_frame
		if frame in [0, 2, 4, 7, 15]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/turn_%d.jpg" % [OS.get_environment("OUTDIR"), n], 0.9)
			n += 1
	quit()
