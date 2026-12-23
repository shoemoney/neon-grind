extends SceneTree
## The HUD in the moments wave 7 changed, over the real city: a mark behind him, a line that ages, a bank, a full special
## beside money and shells, a fight, Voss's bar with his words under it, and the compact HUD.
## Run: RES=1280x720 tools/shot.sh res://tests/shot_ui_calm.gd DIR/last.png OUTDIR=DIR

const LINE := "Tre Flip + 50-50 + 360 Indy + Nosegrab + Boardslide"
var G: Node
var hud: Node
var dir := ""
var at := Vector3.INF


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func frames(n: int) -> void:
	for i in n:
		if at != Vector3.INF: # story clears a mark that is not its own
			hud.minimap.waypoint_active = true
			hud.minimap.waypoint = at
			hud.waypoint_name = "BLACKOUT"
		await process_frame


func rest(sec: float) -> void:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await frames(1)


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [dir, name], 0.92)


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("OUTDIR")
	hud = current_scene.get("hud")
	var menus: Node = current_scene.get("menus")
	await current_scene.call("_on_start", false)
	menus.close_all()
	await rest(2.0)
	hud.reset()
	hud.hints._gap = 99.0
	var here: Vector3 = G.player.global_position
	var back: Vector3 = G.camera.global_basis.z * Vector3(1, 0, 1)
	var side: Vector3 = G.camera.global_basis.x * Vector3(1, 0, 1)
	at = here + back * 60.0 + side * 22.0
	await rest(1.2)
	await shot("1_behind")
	at = here + side * 60.0
	await rest(0.4)
	await shot("1_right")
	at = here - back * 40.0
	await rest(0.4)
	await shot("1_ahead")
	G.emit_signal("combo_updated", "Tre Flip + 50-50", 920, 2)
	await rest(0.3)
	G.emit_signal("combo_updated", LINE, 4577, 5)
	await rest(0.4)
	await shot("2_line")
	await rest(2.2)
	await shot("2_line_read")
	G.emit_signal("combo_banked", 22885, LINE)
	await rest(0.5)
	await shot("3_banked")
	await rest(1.2)
	G.emit_signal("special_changed", 1.0)
	G.add_money(426)
	hud._ammo_t = 9.0
	await rest(0.8)
	await shot("4_full")
	hud._fight_t = 9.0
	G.emit_signal("combo_updated", "Strike x2 + Bowled Over + Uppercut + Strike x3", 1850, 4)
	await rest(0.8)
	await shot("5_fight")
	G.emit_signal("combo_banked", 7400, "")
	await rest(0.4)
	await shot("5_fight_bank")
	await rest(1.4)
	G.emit_signal("hp_changed", 64.0, 100.0)
	G.emit_signal("boss_hp", "BARON VOSS  //  THE THRONE", 0.82)
	await rest(0.6)
	G.emit_signal("subtitle", "VOSS", "I bought this city. I kept the receipt.", 4.8)
	await rest(0.5)
	await shot("6_boss")
	G.emit_signal("boss_hp", "BARON VOSS  //  EVERYTHING BURNS", 0.3)
	G.emit_signal("subtitle", "VOSS", "Every board breaks, Mister Money. So do kneecaps, and nobody in this city will come to pick you up.", 6.0)
	await rest(0.5)
	await shot("6_boss_long")
	G.emit_signal("boss_hp", "", -1.0)
	hud._fight_t = 0.0
	hud.sub_time = 0.0
	menus.set_value("hud_compact", 1)
	at = here + back * 60.0
	await rest(1.0)
	G.emit_signal("combo_updated", LINE, 4577, 5)
	await rest(0.6)
	await shot("7_compact")
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
