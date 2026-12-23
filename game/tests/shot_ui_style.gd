extends SceneTree
## The STYLE tab of the shop, worked with keys: every kind of card chosen, too dear, bought and worn, everything owned, and the change of tab as a strip.
## Run: RES=1280x720 tools/shot.sh res://tests/shot_ui_style.gd DIR/last.png OUTDIR=DIR   PAD=1 pad buttons, TEXT=2 largest text

var G: Node
var menus: Node
var dir := ""


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func shot(name: String, sec: float = 0.6) -> void:
	await create_timer(sec, true, false, true).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, name])


func tab(by: int) -> void:
	menus.view.set_process(false)
	var sheet := Image.create(2560, 720, false, Image.FORMAT_RGB8)
	menus.set_tab(menus.tab_index() + by)
	for i in 8:
		if i > 0:
			menus.view._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(0, 0, 640, 360), Vector2i(i % 4 * 640, i / 4 * 360))
		await process_frame
	sheet.save_jpg("%s/tab.jpg" % dir, 0.9)
	menus.view.set_process(true)


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("OUTDIR")
	menus = current_scene.get("menus")
	G.missions_done = {"m1": true, "m2": true}
	await current_scene.call("_on_start", false)
	await create_timer(1.0).timeout
	G.money = 9200
	(load("res://ui/ui_kit.gd") as GDScript).set("using_pad", OS.has_environment("PAD"))
	if OS.has_environment("TEXT"):
		menus.set_value("text_size", int(OS.get_environment("TEXT")))
	menus.open_shop()
	await shot("1_upgrades", 1.0)
	await tab(1)
	await shot("2_first", 1.0)
	menus.sel = 6
	await shot("3_too_dear", 1.0)
	menus.sel = 5
	await shot("4_longest_name", 0.8)
	menus.sel = 1
	menus.activate()
	await shot("5_bought", 1.0)
	menus.sel = 11
	await shot("6_print", 1.2)
	menus.sel = 13
	await shot("7_hq", 1.0)
	G.money = 1000000
	for i in 13:
		if not menus.items[i].row.owned:
			menus.sel = i
			menus.activate()
	for i in 3:
		menus.sel = 13
		menus.activate()
	menus.sel = 13
	menus.activate()
	await shot("8_all", 1.2)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
