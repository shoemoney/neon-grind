extends SceneTree
## The corner of the score in the real city: a target behind him before, while and after a line starts, a fight, an offer.
## Every picture is one frame of play with everything on. TEXT=2 for the largest text.
## Run: RES=1600x900 tools/shot.sh res://tests/shot_ui_zone.gd DIR/last.png OUTDIR=DIR

const LINE := "Tre Flip + 50-50 + 50-50 + 360 Indy + Nosegrab + Boardslide + Kickflip + 50-50 + Heelflip + 50-50"
var G: Node
var dir := ""
var at := Vector3.INF


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func frames(n: int) -> void:
	for i in n:
		hold_mark()
		await process_frame


## Story clears a mark that is not its own.
func hold_mark() -> void:
	if at != Vector3.INF:
		var hud: Node = current_scene.get("hud")
		hud.minimap.waypoint_active = true
		hud.minimap.waypoint = at
		hud.waypoint_name = "BLACKOUT"


func shot(name: String) -> void:
	await frames(12 if name.begins_with("5") else 1)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%s.jpg" % [dir, name], 0.9)


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("OUTDIR")
	var hud: Node = current_scene.get("hud")
	var menus: Node = current_scene.get("menus")
	if OS.has_environment("TEXT"):
		menus.set_value("text_size", int(OS.get_environment("TEXT")))
	await current_scene.call("_on_start", false)
	menus.close_all()
	await create_timer(2.0).timeout
	var here: Vector3 = G.player.global_position
	var back: Vector3 = G.camera.global_basis.z * Vector3(1, 0, 1)
	var side: Vector3 = G.camera.global_basis.x * Vector3(1, 0, 1)
	hud.reset()
	at = here + back * 60.0 + side * 22.0
	hud.hints._gap = 99.0
	await frames(20)
	await shot("1_behind")
	hud.set_prompt("interact", "Legend Line: Spawn Statement")
	await frames(20)
	await shot("2_offer")
	hud.set_prompt("", "")
	G.emit_signal("combo_updated", "Tre Flip + 50-50", 920, 2)
	for i in 3:
		await frames(2)
		await shot("3_start_%d" % i)
	G.emit_signal("subtitle", "VOSS", "Half my city thinks it's yours. Correct them, boys.", 5.0)
	G.emit_signal("combo_updated", LINE, 4577, 10)
	await frames(30)
	await shot("4_line")
	await create_timer(1.6).timeout
	await shot("5_line_later")
	hud._fight_t = 9.0
	await frames(40)
	hud._fight_t = 9.0
	await shot("6_fight")
	G.emit_signal("combo_banked", 45770, LINE)
	hud._fight_t = 0.0
	await create_timer(1.6).timeout
	hud.toasts.clear()
	hud.toast = {}
	hud._cash_t = 0.0
	hud._money_delta_t = 0.0
	hud.sub_time = 0.0
	await create_timer(0.6).timeout
	G.emit_signal("toast", "LEGEND  3 / 12", "good")
	await frames(15)
	G.add_money(426)
	for i in 4:
		await frames(5)
		await shot("7_money_%d" % i)
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
