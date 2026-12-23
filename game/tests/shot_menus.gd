extends SceneTree
## Every menu page over the real city, then every transition as a strip of 20 frames at an exact 60 fps.
## Run: RES=1920x1080 tools/shot.sh res://tests/shot_menus.gd DIR/last.png OUTDIR=DIR   STRIPS=0 leaves the strips out, ONLY=strips the single pages, MOVES=b,p only the strips whose name starts with one of these letters, PAD=1 draws pad buttons, TEXT=2 the largest text.

const CELL := Vector2i(512, 288)
const Play := preload("res://tests/play.gd")

var G: Node
var menus: Node
var hud: Node
var dir := ""


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func rest(sec: float) -> void:
	for i in 3:
		await process_frame
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func shot(name: String, sec: float = 0.5) -> void:
	if OS.get_environment("ONLY") == "strips":
		await rest(0.1)
		return
	await rest(sec)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [dir, name])


func pick(id: String) -> void:
	for i in menus.items.size():
		if menus.items[i].id == id:
			menus.sel = i
	menus.view._process(0.4)


func strip(name: String, act: Callable) -> void:
	if OS.get_environment("STRIPS") == "0" or OS.has_environment("MOVES") and not name.left(1) in OS.get_environment("MOVES").split(","):
		act.call()
		return
	menus.view.set_process(false)
	for i in 40:
		menus.view._process(1.0 / 60.0)
	var sheet := Image.create(CELL.x * 5, CELL.y * 4, false, Image.FORMAT_RGB8)
	await process_frame
	act.call()
	for i in 20:
		if i > 0:
			menus.view._process(1.0 / 60.0)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % 5, i / 5) * CELL)
		await process_frame
	sheet.save_jpg("%s/move_%s.jpg" % [dir, name], 0.9)
	menus.view.set_process(true)


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("OUTDIR")
	menus = current_scene.get("menus")
	hud = current_scene.get("hud")
	for k: String in Play.MIDGAME:
		if G.get(k) is Dictionary:
			(G.get(k) as Dictionary).merge((Play.MIDGAME[k] as Dictionary).duplicate(true), true)
		else:
			G.set(k, Play.MIDGAME[k])
	G.collectibles["last_district"] = "Diamond Plaza"
	G.collectibles["play_time"] = 11520.0
	menus.has_save_override = 1
	if OS.has_environment("TEXT"):
		menus.set_value("text_size", int(OS.get_environment("TEXT")))
	var kit: GDScript = load("res://ui/ui_kit.gd")
	kit.using_pad = OS.has_environment("PAD")
	await shot("01_press", 2.0)
	await strip("a_press_to_title", func() -> void: menus.activate())
	await shot("02_title")
	await strip("z_select_down", func() -> void: menus.move(0, 1))
	pick("new")
	await strip("m_title_to_new_game", func() -> void: menus.activate())
	await shot("03_new_game")
	pick("erase")
	await strip("n_new_game_to_setup", func() -> void: menus._push("setup"))
	pick("colour_cues")
	await shot("04_setup")
	menus.back()
	await strip("o_new_game_back", func() -> void: menus.back())
	pick("settings")
	await strip("b_title_to_settings", func() -> void: menus.activate())
	await strip("p_settings_back", func() -> void: menus.back())
	pick("howto")
	await strip("q_title_to_howto", func() -> void: menus.activate())
	await shot("05_howto")
	await current_scene.call("_on_start", false)
	menus.close_all()
	await rest(2.5)
	for step: Array in [["h0_twelve", "360 Shove-It + Nosegrab + Wallride + Nose Manual + Tre Flip + 50-50 + Rail Switch + Hardflip + 180 Air + Manual + Heelflip + Tailgrab", 7400, 12], ["h0_repeats", "Rampage x2 + 50-50 + Rampage x3 + Manual + 50-50 + Kickflip + Indy + Melon + Indy + Kickflip", 5400, 9], ["h1_solid", "Kickflip + 50-50 + Indy", 4000, 3], ["h2_diamond", "Kickflip + 50-50 + Indy + Manual + Tre Flip", 9000, 7], ["h3_best", "Kickflip + 50-50 + Indy + Manual + Tre Flip + Melon", 12000, 9]]:
		if step[0] != "h3_best":
			hud.set("_best_said", true)
		G.emit_signal("combo_updated", step[1], step[2], step[3])
		if step[0] == "h2_diamond":
			hud.set("_best_said", false)
		await shot(step[0], 0.35)
	G.emit_signal("combo_lost")
	await rest(1.2)
	await strip("c_pause_open", func() -> void: menus.open_pause())
	await shot("06_pause")
	pick("map")
	await strip("d_pause_to_map", func() -> void: menus.activate())
	await shot("07_map")
	for i in menus.items.size():
		if menus.items[i].kind == "mission" and not menus.items[i].row.unlocked:
			menus.sel = mini(i + 1, menus.mission_rows.size() - 1)
			break
	await shot("08_map_locked")
	await strip("e_map_to_mission", func() -> void: menus.activate())
	await shot("09_mission_locked")
	menus.activate()
	await shot("10_mission")
	await strip("f_mission_back", func() -> void: menus.back())
	await strip("g_map_tab", func() -> void: menus.set_tab(1))
	await shot("11_jobs")
	menus.sel = mini(3, menus.items.size() - 1)
	menus.activate()
	await shot("11b_job")
	menus.back()
	menus.set_tab(2)
	await shot("12_lines")
	menus.set_tab(0)
	await strip("r_map_back", func() -> void: menus.back())
	pick("shop")
	await strip("h_pause_to_shop", func() -> void: menus.activate())
	await shot("13_shop")
	pick("tint:9")
	await shot("14_shop_glow")
	await strip("s_shop_back", func() -> void: menus.back())
	pick("settings")
	menus.set_tab_i = 0
	menus.activate()
	await shot("15_sound")
	await strip("i_settings_tab", func() -> void: menus.set_tab(1))
	await shot("16_display")
	menus.set_tab(3)
	pick("pad_icons")
	await shot("17_controls")
	pick("rebind")
	await strip("t_settings_to_binds", func() -> void: menus.activate())
	pick("bind:flip")
	await shot("18_binds")
	menus.activate()
	await shot("18b_listening")
	menus._stop_listening("")
	menus.back()
	menus.set_tab(4)
	pick("subtitle_size")
	await shot("19_access")
	menus.back()
	pick("photo")
	await strip("u_pause_to_photo", func() -> void: menus.activate())
	menus.photo.orbit(0.7, 0.05)
	await shot("20_photo")
	await strip("v_photo_back", func() -> void: menus.back())
	pick("quit_title")
	await strip("w_pause_to_quit", func() -> void: menus.activate())
	await shot("21_quit")
	menus.back()
	await strip("j_resume", func() -> void: menus.back())
	await rest(0.6)
	await strip("k_results", func() -> void: menus.show_results({"id": "m6", "title": "Tailgating", "success": true, "reward": 2500, "slammed": false, "combo": 8200}))
	await shot("22_results", 1.6)
	await strip("x_results_close", func() -> void: menus.back())
	menus.show_results({"id": "score:The Cut", "title": "Score Attack: The Cut", "success": true, "reward": 750, "slammed": false, "combo": 18200, "score": 71240, "steps": [15000, 60000, 150000], "best": 88120})
	await shot("22b_score_attack", 1.6)
	menus.close_all()
	menus.show_results({"id": "job_courier_1", "title": "Courier Run", "success": true, "reward": 250, "slammed": false, "combo": 5200})
	await shot("22c_job", 1.6)
	menus.close_all()
	menus.show_results({"id": "m10", "title": "Blackout", "success": false, "reward": 0, "reason": "The drones saw you."})
	await shot("23_failed", 1.2)
	menus.close_all()
	G.set_state("play")
	await rest(0.4)
	menus.down_cause = "Nova"
	menus.down_bill = 52
	await strip("l_slammed", func() -> void: menus.show_down())
	await shot("24_slammed", 1.2)
	await strip("y_get_up", func() -> void: menus.activate())
	menus.close_all()
	menus.show_loading(0.65, "Waxing every ledge in Dallas")
	await shot("25_loading", 0.3)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
