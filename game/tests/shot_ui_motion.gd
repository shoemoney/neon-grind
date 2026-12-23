extends "res://tests/shot_ui.gd"
## Contact strips of every UI transition, stepped at an exact 60 fps: 14 frames each, written to $UIDIR/move_<name>.png.

const CELL := Vector2i(480, 270)
const FRAMES := 14


func _strip(name: String, act: Callable) -> void:
	for i in 40:
		_step()
	await process_frame
	act.call()
	var sheet := Image.create(CELL.x * 4, CELL.y * 4, false, Image.FORMAT_RGB8)
	for i in FRAMES + 2:
		if i > 0:
			_step()
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(CELL.x, CELL.y, Image.INTERPOLATE_BILINEAR)
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, CELL), Vector2i(i % 4, i / 4) * CELL)
		await process_frame
	sheet.save_png("%s/move_%s.png" % [dir, name])


func _step() -> void:
	menus.view._process(1.0 / 60.0)
	hud._process(1.0 / 60.0)


func _run() -> void:
	await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("UIDIR")
	_build_world()
	var missions := FakeMissions.new()
	missions.add_to_group("missions")
	root.add_child(missions)
	G.player = player
	G.camera = cam
	G.money = 2450
	menus = load("res://ui/menus.gd").new()
	hud = load("res://ui/hud.gd").new()
	root.add_child(hud)
	root.add_child(menus)
	menus.has_save_override = 1
	menus.view.set_process(false)
	hud.set_process(false)
	G.settings["hints"] = false
	await wait(0.3)
	G.set_state("title")
	menus.show_title()
	await _strip("press_to_title", func() -> void: menus.activate())
	await _strip("select_down", func() -> void: menus.move(0, 1))
	await _strip("title_to_settings", func() -> void:
		menus.move(0, 1)
		menus.activate())
	await _strip("settings_tab", func() -> void: menus.set_tab(1))
	menus.close_all()
	G.set_state("play")
	await _strip("pause_open", func() -> void: menus.open_pause())
	await _strip("pause_to_map", func() -> void:
		menus.move(0, 1)
		menus.activate())
	await _strip("map_back", func() -> void: menus.back())
	await _strip("pause_to_shop", func() -> void:
		menus.move(0, 1)
		menus.activate())
	menus.back()
	await _strip("resume", func() -> void: menus.back())
	await _strip("combo_start", func() -> void: G.combo_updated.emit("Kickflip", 300, 1))
	await _strip("combo_grow", func() -> void: G.combo_updated.emit("Kickflip + 50-50 Grind", 900, 2))
	await _strip("combo_bank", func() -> void: G.combo_banked.emit(1800, ""))
	await _strip("objective", func() -> void:
		G.mission_started.emit("m3", "Drain Race")
		G.mission_objective.emit("Smash crates  2/6\nDown gang members  7/8", 0.4))
	await _strip("goal_done", func() -> void: G.mission_objective.emit("Smash crates  2/6\nDown gang members  8/8", 0.6))
	await _strip("results", func() -> void: menus.show_results({"id": "m3", "title": "Drain Race", "success": true, "reward": 1500, "combo": 8200}))
	menus.close_all()
	G.set_state("play")
	await _strip("slammed", func() -> void: menus.show_down())
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
