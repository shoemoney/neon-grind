extends "res://tests/play.gd"
## Stills of the HUD and every menu at one screen size, as the player's window shows them.
##   SIZE=1280x800 OUTDIR=/tmp/out tools/shot.sh res://tests/shot_ui_fit.gd

var _name := 0


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	var sizes := OS.get_environment("SIZE").split("x")
	DisplayServer.window_set_size(Vector2i(int(sizes[0]), int(sizes[1])))
	root.size = Vector2i(int(sizes[0]), int(sizes[1]))
	_load_story("")
	var menus: Node = main.get("menus")
	menus.call("close_all")
	g.call("set_state", "play")
	crowd.call("spawn_wave", "thug", 6, pos() + Vector3(0, 0, -8), 4.0, "bot")
	g.emit_signal("combo_updated", "Tre Flip + 50-50 + Manual", 2920, 6)
	g.emit_signal("subtitle", "DELLA", "Behind you. Mind the brute.", 30.0)
	g.emit_signal("toast", "Stumble: hit the wall", "bad")
	await _snap("fight")
	crowd.call("clear", "bot")
	for page: String in ["pause", "map", "shop", "settings", "howto"]:
		menus.call("close_all")
		g.call("set_state", "play")
		menus.call("_open", page)
		await _snap(page)
	menus.call("close_all")
	g.call("set_state", "play")
	g.set("missions_done", {"m1": true})
	menus.call("_open", "map")
	var items: Array = menus.get("items")
	for i in items.size():
		if not (items[i] as Dictionary).get("row", {}).get("unlocked", true):
			menus.set("sel", i)
			break
	await _snap("locked")
	menus.call("close_all")
	g.call("set_state", "title")
	menus.call("_open", "title")
	await _snap("title")
	quit()


func _snap(what: String) -> void:
	await create_timer(1.2, true, false, true).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [OS.get_environment("OUTDIR"), OS.get_environment("SIZE"), what], 0.9)
