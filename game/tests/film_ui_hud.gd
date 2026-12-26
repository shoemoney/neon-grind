extends SceneTree
## Films the HUD moments and menu changes over the real city: a line that ages and banks, the Legend Line card, the way
## card coming and going, the same in a fight, the boss's bar with task and speech, then pause, map, shop, settings, title.
## Run: SCRIPT=res://tests/film_ui_hud.gd tools/film.sh out.mp4 x 1

const LINE := "Tre Flip + 50-50 + 360 Indy + Nosegrab + Boardslide"
var G: Node
var hud: Node
var menus: Node
var at := Vector3.INF


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func rest(sec: float) -> void:
	for i in int(sec * 60.0):
		if at != Vector3.INF: # story clears a mark that is not its own
			hud.minimap.waypoint_active = true
			hud.minimap.waypoint = at
			hud.waypoint_name = "BLACKOUT"
		await process_frame


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	hud = current_scene.get("hud")
	menus = current_scene.get("menus")
	await current_scene.call("_on_start", false)
	menus.close_all()
	await rest(1.5)
	hud.reset()
	hud.hints._gap = 999.0
	print("FILM cut=%.2f" % (Engine.get_process_frames() / 60.0))
	# a line that grows, ages and banks
	var parts := LINE.split(" + ")
	for i in parts.size():
		G.emit_signal("combo_updated", " + ".join(parts.slice(0, i + 1)), 700 + i * 900, i + 1)
		await rest(0.35 if i < 3 else 0.9)
	await rest(1.6)
	G.emit_signal("combo_banked", 22885, LINE)
	await rest(1.8)
	# the challenge card
	G.mission_started.emit("legend", "Spawn Statement")
	G.mission_objective.emit("Legend Line: Spawn Statement  grind 20/20 m  points 0/1  score 9120/8500  Best 6,240, gold needs 2,260 more", -1.0)
	G.mission_timer.emit(11.0)
	await rest(2.0)
	G.mission_objective.emit("", -1.0)
	G.mission_timer.emit(-1.0)
	# the way card, coming and going
	var back: Vector3 = G.camera.global_basis.z * Vector3(1, 0, 1)
	at = G.player.global_position + back * 60.0
	await rest(1.2)
	at = Vector3.INF
	hud.minimap.waypoint_active = false
	await rest(0.6)
	# the same line in a fight
	for i in parts.size():
		hud._fight_t = 5.0
		G.emit_signal("combo_updated", " + ".join(parts.slice(0, i + 1)), 700 + i * 900, i + 1)
		await rest(0.3)
	G.emit_signal("combo_banked", 22885, LINE)
	await rest(1.8)
	hud._fight_t = 0.0
	# the boss
	G.boss_hp.emit("Baron Voss  //  The Throne", 0.71)
	G.emit_signal("combo_updated", "Boardslide + Ramp Strike", 1066, 4)
	G.toast.emit("ONE MORE: THE OTHER RAMP", "good")
	G.subtitle.emit("SHOEMONEY", "Let's go!", 3.0)
	await rest(2.2)
	G.emit_signal("combo_banked", 4264, "")
	G.toast.emit("JUMP THE BEAM", "bad")
	G.subtitle.emit("VOSS", "I bought this city. I kept the receipt.", 3.0)
	await rest(2.6)
	G.boss_hp.emit("", -1.0)
	hud.reset()
	await rest(0.8)
	# menus
	menus.open_pause()
	await rest(0.9)
	for i in 3:
		menus.move(0, 1)
		await rest(0.4)
	for i in 2:
		menus.move(0, -1)
		await rest(0.3)
	menus.activate() # map
	await rest(1.6)
	menus.back()
	await rest(0.6)
	menus.move(0, 1)
	menus.activate() # shop
	await rest(1.2)
	menus.close_all()
	G.set_state("play")
	await rest(0.6)
	menus.open_map()
	await rest(1.2)
	menus.close_all()
	G.set_state("play")
	await rest(0.6)
	G.set_state("title")
	menus.show_title()
	await rest(0.8)
	if menus.page == "title_press":
		menus.activate()
	await rest(1.0)
	menus.move(0, 1)
	await rest(0.5)
	menus.activate() # settings
	await rest(1.2)
	menus.back()
	await rest(1.2)
	print("FILM done")
	quit()
