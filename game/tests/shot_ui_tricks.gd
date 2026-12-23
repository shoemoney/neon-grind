extends SceneTree
## The trick list over the real city: both tabs, with keys and with a pad, at the normal and the largest text size.
## Run: RES=1280x720 tools/shot.sh res://tests/shot_ui_tricks.gd DIR/last.png OUTDIR=DIR


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	root.get_node("G").save_enabled = false
	var menus: Node = current_scene.get("menus")
	await current_scene.call("_on_start", false)
	await create_timer(1.0).timeout
	menus.open_pause()
	menus._push("howto")
	for text: int in [0, 2]:
		menus.set_value("text_size", text)
		for pad: bool in [false, true]:
			for tab in 2:
				(load("res://ui/ui_kit.gd") as GDScript).set("using_pad", pad)
				menus.set_tab(tab)
				await create_timer(0.8, true, false, true).timeout
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%s_text%d.png" % [OS.get_environment("OUTDIR"), ["basics", "tricks"][tab], "pad" if pad else "keys", text])
	quit()
