extends SceneTree
## Every menu page that shows him, over the real title and the real street: is a panel or a scrim on his face or his chest?
## Run: RES=2560x1080 tools/shot.sh res://tests/shot_ui_him.gd DIR/last.png OUTDIR=DIR   TEXT=2 the largest text.

const Play := preload("res://tests/play.gd")
var G: Node
var menus: Node
var dir := ""


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func rest(sec: float) -> void:
	for i in 3:
		await process_frame
	await create_timer(sec, true, false, true).timeout


func shot(name: String, sec := 0.9) -> void:
	await rest(sec)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [dir, name], 0.92)


func pick(id: String) -> void:
	for i in menus.items.size():
		if menus.items[i].id == id:
			menus.sel = i


func tabs(prefix: String) -> void:
	for t in menus.TABS.size():
		menus.set_tab(t)
		await shot("%s_%d_%s" % [prefix, t, str(menus.TABS[t]).to_lower()])


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("OUTDIR")
	menus = current_scene.get("menus")
	for k: String in Play.MIDGAME:
		if G.get(k) is Dictionary:
			(G.get(k) as Dictionary).merge((Play.MIDGAME[k] as Dictionary).duplicate(true), true)
		else:
			G.set(k, Play.MIDGAME[k])
	menus.has_save_override = 1
	if OS.has_environment("TEXT"):
		menus.set_value("text_size", int(OS.get_environment("TEXT")))
	await shot("01_press", 3.0)
	menus.activate()
	await shot("02_title")
	menus._push("confirm_new")
	await shot("03_new_game")
	menus._push("setup")
	pick("colour_cues")
	await shot("04_setup")
	menus.back()
	menus.back()
	menus._push("confirm_quit")
	await shot("05_quit")
	menus.back()
	menus.set_tab_i = 0
	menus._push("settings")
	await tabs("06")
	for id: String in ["subtitle_size", "colour_cues"]: # the two that need the most room
		pick(id)
		await shot("06_4_" + id)
	menus.set_tab(3)
	pick("rebind")
	menus.activate()
	await shot("07_binds")
	menus.back()
	menus.back()
	menus._push("howto")
	for t in 2:
		menus.set_tab(t)
		await shot("08_howto_%d" % t)
	menus.back()
	await shot("09_title_again")
	await current_scene.call("_on_start", false)
	menus.close_all()
	await rest(2.5)
	menus.open_pause()
	await shot("10_pause")
	pick("settings")
	menus.set_tab_i = 1
	menus.activate()
	await shot("11_pause_settings")
	menus.back()
	menus._push("howto")
	await shot("12_pause_howto")
	menus.back()
	menus._push("shop")
	menus.set_tab(0)
	await shot("13_shop")
	menus.set_tab(1)
	await shot("14_style")
	menus.back()
	pick("quit_title")
	menus.activate()
	await shot("15_quit_title")
	menus.close_all()
	menus.show_results({"id": "m6", "title": "Tailgating", "success": true, "reward": 2500, "slammed": false, "combo": 8200})
	await shot("16_results", 1.8)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
