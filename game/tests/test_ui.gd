extends SceneTree
## Headless UI checks: every menu opens and closes by ui actions, focus holds, settings write, signals reach widgets.

var G: Node
var hud: CanvasLayer
var menus: CanvasLayer
var fails := 0
var checks := 0
var emitted: Array[String] = []
var Kit: GDScript
var Bind: GDScript


class FakeMissions extends Node:
	var started := ""
	var retried := false
	var waypoint_label := ""
	var shop: GDScript = load("res://story/missions.gd")
	func list() -> Array[Dictionary]:
		return [{"id": "m1", "title": "Homecoming", "blurb": "Get your legs back.", "reward": 500, "done": true, "unlocked": true, "pos": Vector3(0, 0, 20)}, {"id": "m2", "title": "Redecorate", "blurb": "Paint over it.", "reward": 900, "done": false, "unlocked": true, "pos": Vector3(116, 0, 116)}]
	func start(id: String) -> void:
		started = id
	func retry() -> void:
		retried = true
	func list_jobs() -> Array:
		return [{"id": "j1", "title": "Courier Run", "district": "The Cut", "reward": 250, "pos": Vector3(-125, 0, 0)}]
	func legend_lines() -> Array:
		return [{"name": "Loop Line", "district": "Diamond Plaza", "pos": Vector3(60, 7.5, 0)}]
	func reputation() -> Dictionary:
		return {"level": 3, "title": "Local", "xp": 40, "next": 100}
	var tint := 0
	func list_tints() -> Array:
		return [{"color": "#19B5FF", "unlocked": true, "current": tint == 0}, {"color": "#3CFFB4", "unlocked": true, "current": tint == 1}, {"color": "#8A6CFF", "unlocked": false}]
	func set_tint(i: int) -> void:
		tint = i
	func shop_items() -> Array:
		return shop.call("shop_items")
	func buy(id: String) -> bool:
		return shop.call("buy", id)


class FakeCombat extends Node:
	var ammo := 7
	var max_ammo := 12
	var aim_target: Node3D


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("FAIL: ", what, "  (page=", menus.page if menus else "", " sel=", menus.sel if menus else -1, ")")


func frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func press(action: String) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		e.strength = 1.0 if down else 0.0
		root.push_input(e)
		await process_frame


func key(code: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code as Key
		e.pressed = down
		root.push_input(e)
		await process_frame


func pad(button: int) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		root.push_input(e)
		await process_frame


func click(id: String, button: int = MOUSE_BUTTON_LEFT) -> void:
	await frames(3)
	var at := Vector2(-1, -1)
	for i in menus.items.size():
		if menus.items[i].id == id and i < menus.view.rects.size():
			at = menus.view.rects[i].get_center()
	check(at.x >= 0.0, "no clickable rect for " + id)
	var move := InputEventMouseMotion.new()
	move.position = at
	root.push_input(move, true)
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.position = at
		e.pressed = down
		root.push_input(e, true)
		await process_frame
	await frames()


func _tilt(v: float) -> void:
	var m := InputEventJoypadMotion.new()
	m.axis = JOY_AXIS_LEFT_Y
	m.axis_value = v
	root.push_input(m)
	await process_frame


func focus_ok(where: String) -> void:
	check(menus.sel >= 0 and menus.sel < menus.items.size() and menus.items[menus.sel].enabled, "focus lost " + where)


func goto_tint(id: String) -> void:
	for i in 30:
		if menus.selected_id() == id:
			return
		await press("ui_right")
	check(false, "could not reach " + id)


## Move to an item by id using only ui_down.
func goto(id: String) -> void:
	for i in menus.items.size() * 2:
		if menus.selected_id() == id:
			return
		await press("ui_down")
		focus_ok("while moving to " + id)
	check(false, "could not reach item " + id)


func pick(id: String) -> void:
	await goto(id)
	await press("ui_accept")
	await frames()


func _run() -> void:
	await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	for key: String in ["setup_done", "hints_seen", "binds"]:
		G.settings.erase(key)
	Kit = load("res://ui/ui_kit.gd")
	Bind = load("res://ui/bindings.gd")
	var missions := FakeMissions.new()
	missions.add_to_group("missions")
	root.add_child(missions)
	var combat := FakeCombat.new()
	combat.add_to_group("combat")
	root.add_child(combat)
	menus = load("res://ui/menus.gd").new()
	hud = load("res://ui/hud.gd").new()
	root.add_child(menus)
	root.add_child(hud)
	for s: String in ["start_game", "resume", "restart", "quit_title"]:
		if s == "start_game":
			menus.start_game.connect(func(n: bool) -> void: emitted.append("start_game:%s" % n))
		else:
			menus.connect(s, func() -> void: emitted.append(s))
	await frames()
	await menus.warm_up()
	await frames()
	check(menus.page == "" and menus.stack.is_empty(), "warm-up leaves no page open")
	var kept: Array = Kit.rail_lines
	Kit.rail_lines = [{"points": PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 5)])}, {"points": PackedVector2Array([Vector2(0, 0), Vector2(2, 0)])}] as Array[Dictionary]
	var rails: GDScript = load("res://ui/rail_layer.gd")
	var all: ArrayMesh = rails.call("_make", 0.0)
	var long: ArrayMesh = rails.call("_make", 8.0)
	check(all.surface_get_array_len(0) == 10 and long.surface_get_array_len(0) == 6, "rails become one mesh, short ones left off the minimap")
	Kit.rail_lines = kept
	await _test_menus(missions)
	await _test_hud()
	print("%d checks, %d failed" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _test_menus(missions: FakeMissions) -> void:
	# Loading blocks input, then fades out.
	menus.show_loading(0.4, "tip")
	await press("pause")
	check(menus.loader.visible and menus.page == "", "loading screen visible and input blocked")
	menus.show_loading(1.0, "")
	await create_timer(0.5).timeout
	check(not menus.loader.visible, "loading fades at progress 1")

	# Title, no save.
	menus.has_save_override = 0
	G.set_state("title")
	menus.show_title()
	await frames()
	check(menus.page == "title_press", "title_press shown")
	await press("ui_accept")
	check(menus.page == "title", "any key opens title list")
	check(menus.selected_id() == "new", "NEW GAME preselected without a save")
	await press("ui_up")
	focus_ok("title wrap up")
	await press("ui_cancel")
	check(menus.page == "title_press", "Esc goes back to press any key")
	await press("ui_accept")
	await pick("howto")
	check(menus.page == "howto", "how to play opens")
	focus_ok("howto")
	await press("ui_cancel")
	check(menus.page == "title" and menus.selected_id() == "howto", "back returns to the same title row")
	await pick("new")
	check(menus.page == "setup" and menus.selected_id() == "begin", "first new game offers the setup page with START chosen")
	await press("ui_cancel")
	check(menus.page == "title" and emitted.is_empty(), "setup can be left")
	await pick("new")
	await goto("text_size")
	await press("ui_right")
	check(G.settings.text_size == 1 and Kit.text_k > 1.1, "text size applies at once")
	await press("ui_left")
	await pick("begin")
	check("start_game:true" in emitted and menus.page == "" and G.settings.setup_done, "START SKATING starts the game")
	G.set_state("play")
	await create_timer(1.8).timeout
	check(menus.page == "" and not menus.first_card_due(), "nothing interrupts the first seconds")
	menus.show_title()
	await press("ui_accept")
	emitted.clear()
	await pick("new")
	check("start_game:true" in emitted and menus.page == "", "setup is asked only once")

	# Title with save: continue preselected, new game confirms.
	menus.has_save_override = 1
	menus.show_title()
	await press("ui_accept")
	check(menus.selected_id() == "continue" and menus.items[0].id == "continue" and menus.items[0].recommended, "CONTINUE first, preselected and recommended with a save")
	G.collectibles["last_district"] = "Neon Row"
	G.collectibles["play_time"] = 4350.0
	G.money = 2450
	check(menus.save_line() == "NEON ROW  ·  $2,450  ·  1 h 12 min", "CONTINUE shows district, money and play time: " + menus.save_line())
	await pick("quit")
	check(menus.page == "confirm_quit" and menus.selected_id() == "stay", "QUIT asks, staying is chosen")
	await press("ui_accept")
	check(menus.page == "title", "KEEP PLAYING returns")
	await pick("new")
	check(menus.page == "confirm_new" and menus.selected_id() == "keep", "confirm defaults to keeping the save")
	await press("ui_cancel")
	check(menus.page == "title", "confirm cancels")
	await pick("new")
	emitted.clear()
	await pick("erase")
	check("start_game:true" in emitted, "erase starts a new game")
	menus.show_title()
	await press("ui_accept")
	emitted.clear()
	await pick("continue")
	check("start_game:false" in emitted, "continue emits start_game(false)")

	# Settings from title write G.settings.
	menus.show_title()
	await press("ui_accept")
	await pick("settings")
	check(menus.page == "settings", "settings open")
	for tab in menus.TABS.size():
		while menus.set_tab_i != tab:
			await key(KEY_E)
		check(menus.items.size() > 1 and menus.items.back().id == "back", "every tab has options and a way out")
		for row: Dictionary in menus.items.duplicate():
			if row.kind == "button":
				continue
			await goto(row.id)
			var before: Variant = G.settings.get(row.id)
			await press("ui_left" if row.kind == "slider" else "ui_right")
			var changed: Variant = G.settings.get(row.id)
			if row.kind == "slider" and changed == before:
				await press("ui_right")
				changed = G.settings.get(row.id)
			check(changed != before and typeof(changed) == typeof(before) or before is float or before is int, "writes " + row.id)
			check(changed != before, "changes " + row.id)
			menus.set_value(row.id, before)
	await key(KEY_Q)
	check(menus.set_tab_i == menus.TABS.size() - 2, "Q goes back a tab")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(menus.set_tab_i == menus.TABS.size() - 1, "RB goes on a tab")
	await _test_access()
	await _test_binds()
	await key(KEY_E)
	await goto("back")
	await press("ui_accept")
	check(menus.page == "title", "settings BACK returns")

	# Pause and every child page.
	menus.close_all()
	G.set_state("play")
	await press("pause")
	check(menus.page == "pause" and G.state == "pause" and paused, "pause action pauses")
	check(menus.selected_id() == "resume", "resume preselected")
	for child: String in ["map", "shop", "howto", "settings"]:
		await pick(child)
		check(menus.page == child, "pause opens " + child)
		focus_ok(child)
		await press("ui_cancel")
		check(menus.page == "pause" and G.state == "pause", child + " backs out to pause")
	emitted.clear()
	await press("ui_cancel")
	check(menus.page == "" and G.state == "play" and not paused and "resume" in emitted, "Esc resumes")

	# Pad: a stick held through RESUME must not scroll the next menu.
	await _tilt(0.0)
	await press("pause")
	await _tilt(1.0)
	var first_row: int = menus.sel
	await press("ui_cancel")
	await press("pause")
	await create_timer(1.2).timeout
	check(menus.sel == 0 and first_row == 1, "no scrolling after resuming with the stick held: row %d" % menus.sel)
	menus._axis_wait[1] = true
	await _tilt(0.9)
	check(menus.sel == 0, "a stick already pushed when the menu opens is ignored")
	await _tilt(0.0)
	await _tilt(1.0)
	check(menus.sel == 1, "after the middle it works again")
	await _tilt(0.0)
	await press("ui_cancel")
	# Pad: Back toggles the map, Start leaves from any depth.
	await pad(JOY_BUTTON_BACK)
	check(menus.page == "map", "pad Back opens the map")
	await pad(JOY_BUTTON_BACK)
	check(menus.page == "" and G.state == "play", "pad Back closes the map")
	await press("pause")
	await pick("settings")
	await pad(JOY_BUTTON_START)
	check(menus.page == "" and G.state == "play", "pad Start leaves a nested page")

	# Gamepad: start pauses, d-pad and stick move, A accepts, B backs out.
	var start := InputEventJoypadButton.new()
	start.button_index = JOY_BUTTON_START
	start.pressed = true
	root.push_input(start)
	await frames()
	check(menus.page == "pause", "pad Start pauses")
	await pad(JOY_BUTTON_DPAD_DOWN)
	check(menus.selected_id() == "map", "d-pad moves")
	for v: float in [1.0, 0.0]:
		var m := InputEventJoypadMotion.new()
		m.axis = JOY_AXIS_LEFT_Y
		m.axis_value = v
		root.push_input(m)
		await process_frame
	check(menus.selected_id() == "shop", "stick moves once")
	await pad(JOY_BUTTON_A)
	check(menus.page == "shop", "pad A accepts")
	await pad(JOY_BUTTON_B)
	check(menus.page == "pause", "pad B goes back")
	await pad(JOY_BUTTON_B)
	check(menus.page == "", "pad B resumes")

	# Shop buying, recommendation, grid movement.
	# Only the cheapest upgrade is affordable, whatever the current prices are.
	var cheapest := 1 << 30
	for item: Dictionary in missions.shop_items():
		cheapest = mini(cheapest, int((item.cost as Callable).call(0)))
	G.money = cheapest + 100
	G.upgrades.balance = 0
	menus.open_shop()
	await frames()
	check(G.state == "shop" and menus.selected_id() == "buy:balance", "cheapest affordable is preselected")
	check(menus.items[menus.sel].recommended, "recommended is marked")
	await press("ui_accept")
	check(G.upgrade("balance") == 1 and G.money == 100, "buy spends money and levels up")
	focus_ok("after buy")
	for dir: String in ["ui_up", "ui_down", "ui_down", "ui_down", "ui_left", "ui_right", "ui_right"]:
		await press(dir)
		focus_ok("shop grid " + dir)
	await press("ui_accept")
	focus_ok("unaffordable buy")
	await goto_tint("tint:1")
	await press("ui_accept")
	check(missions.tint == 1 and menus.selected_id() == "tint:1", "unlocked glow is picked")
	await press("ui_right")
	await press("ui_accept")
	check(missions.tint == 1, "locked glow stays locked")
	await press("ui_cancel")
	check(menus.page == "" and G.state == "play", "shop opened in world returns to play")

	# Map: map action, waypoint, start.
	var waypoints: Array = []
	G.waypoint_changed.connect(func(on: bool, p: Vector3) -> void: waypoints.append([on, p]))
	await press("map")
	check(menus.page == "map" and menus.selected_id() == "mission:m2", "Tab opens map on the next mission")
	await press("ui_accept")
	check(menus.page == "mission" and menus.selected_id() == "start", "mission choice defaults to start")
	await press("ui_cancel")
	check(menus.page == "map", "mission choice cancels")
	await press("ui_accept")
	await pick("waypoint")
	check(menus.page == "" and waypoints.size() == 1 and waypoints[0][1] == Vector3(116, 0, 116), "waypoint set")
	await press("map")
	await press("ui_accept")
	await press("ui_accept")
	check(missions.started == "m2" and menus.page == "" and G.state == "play", "mission starts")
	await press("map")
	await pick("clear_waypoint")
	check(waypoints.back()[0] == false, "waypoint cleared")
	await press("map")
	check(menus.page == "", "map action closes the map")

	# Mouse: hover selects, click activates, right click goes back, sliders take the clicked value.
	await press("pause")
	menus.set_tab_i = 0
	await click("settings")
	check(menus.page == "settings", "click opens settings")
	await click("music")
	check(menus.selected_id() == "music", "click on a slider keeps the page")
	await click("back")
	check(menus.page == "pause", "click BACK returns")
	await click("shop")
	await click("back", MOUSE_BUTTON_RIGHT)
	check(menus.page == "pause", "right click goes back")
	await click("resume")
	check(menus.page == "" and G.state == "play", "click resumes")

	# Photo mode.
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	await press("pause")
	await pick("photo")
	check(menus.page == "photo" and menus.photo.active() and menus.photo.camera.current and paused, "photo mode takes the camera")
	var before: float = menus.photo.yaw
	menus.photo.orbit(0.5, 0.1)
	check(menus.photo.yaw != before and not hud.visible, "camera orbits, hud hidden")
	await pad(JOY_BUTTON_B)
	check(menus.page == "pause" and cam.current and not menus.photo.active(), "leaving restores the camera")
	await press("ui_cancel")
	cam.queue_free()

	# Map pan and zoom; locked rows name their gate.
	await press("map")
	menus.view.map.zoom_by(2.0)
	check(menus.view.map.zoom == 2.0, "map zooms")
	await frames(120) # the glide to the chosen pin settles
	var drawn: int = menus.view.map.still_draws
	await frames(20)
	check(menus.view.map.still_draws == drawn, "an untouched map is not redrawn")
	menus.view.map.zoom_by(1.2)
	await frames(3)
	check(menus.view.map.still_draws == drawn + 1, "zooming redraws it once")
	menus.view.map.zoom_by(1.0 / 1.2)
	menus.view.map.pan(Vector2(100, 0))
	check(menus.view.map.focus.x > 0.0, "map pans")
	menus.view.map.zoom_by(0.01)
	check(menus.view.map.zoom == 1.0 and menus.view.map.focus == Vector2.ZERO, "map zoom clamps and recentres")
	check(menus.unlocked_by(menus.mission_rows[1]) == "Homecoming", "locked mission names what unlocks it")
	await press("ui_cancel")

	# Map tabs for jobs, legend lines and reputation.
	await press("map")
	check(menus.map_tabs.size() == 3 and menus.map_tab == 0, "jobs and lines tabs appear")
	await press("ui_right")
	check(menus.map_tab == 1 and menus.selected_id() == "mission:j1", "jobs tab lists jobs")
	await press("ui_accept")
	check(menus.page == "mission" and menus.selected_id() == "waypoint", "a job offers a waypoint")
	await press("ui_cancel")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(menus.map_tab == 2 and menus.selected_id() == "mission:0", "RB reaches legend lines")
	check(menus.reputation().level == 3, "reputation read")
	await press("ui_left")
	await press("ui_left")
	await press("ui_cancel")

	# Restart and quit to title.
	await press("pause")
	emitted.clear()
	await pick("restart")
	check("restart" in emitted and G.state == "play" and menus.page == "", "restart emits")
	await press("pause")
	await pick("quit_title")
	check(menus.page == "confirm_title" and menus.selected_id() == "stay" and not "quit_title" in emitted, "quit to title asks first")
	await pick("leave")
	check("quit_title" in emitted and menus.page == "title_press" and G.state == "title", "quit to title")

	# Results and slammed.
	menus.close_all()
	G.set_state("play")
	G.mission_started.emit("m2", "Redecorate")
	G.combo_banked.emit(12000, "Kickflip")
	G.mission_finished.emit("m2", "Redecorate", true, 900)
	await create_timer(1.1).timeout
	check(menus.page == "results" and G.state == "pause" and menus.selected_id() == "continue_play", "results open on success")
	await key(KEY_SPACE)
	await press("ui_down")
	check(menus.page == "results" and menus.selected_id() == "continue_play", "the keys he rode with do nothing at first")
	await create_timer(0.7).timeout
	var echo := InputEventKey.new()
	echo.physical_keycode = KEY_S
	echo.pressed = true
	echo.echo = true
	root.push_input(echo)
	await process_frame
	check(menus.selected_id() == "continue_play", "a key still held from play does not move the choice")
	await key(KEY_S)
	check(menus.selected_id() == "retry", "a new press does")
	await key(KEY_S)
	check(menus.results.combo == 12000, "results carry the best combo")
	await press("ui_cancel")
	check(menus.page == "" and G.state == "play", "results close")
	G.mission_finished.emit("m2", "Redecorate", true, 900)
	await create_timer(0.3).timeout
	await press("pause")
	await create_timer(2.0).timeout
	check(menus.page == "pause", "results do not barge into the pause menu")
	await press("ui_cancel")
	await frames(3)
	check(menus.page == "results" and menus.results.reward == 900, "pausing on the win keeps the results")
	await create_timer(0.7).timeout
	await press("ui_cancel")
	G.toast.emit("You bailed with the package  Retry: hold [C] / (L3)", "bad")
	G.mission_finished.emit("m2", "Redecorate", false, 0)
	await create_timer(1.6).timeout
	check(menus.results.reason == "You bailed with the package" and not hud.has_toast("You bailed with the package  Retry: hold [C] / (L3)"), "the page says why, the toast does not repeat it")
	check(menus.selected_id() == "retry", "retry preselected on failure")
	await press("ui_accept")
	check(missions.retried, "retry calls the mission")
	emitted.clear()
	G.mission_finished.emit("m2", "Redecorate", false, 0)
	G.money = 1000
	G.player_down.emit()
	G.add_money(-52)
	menus.show_down()
	await create_timer(1.6).timeout
	check(menus.down_bill == 52 and menus.view._down_line().contains("-$52"), "slammed shows the bill")
	check(menus.page == "down" and menus.selected_id() == "get_up", "slammed holds while results wait")
	await press("pause")
	focus_ok("down")
	menus.open_pause()
	check(menus.page == "down", "pause cannot replace slammed")
	await press("ui_accept")
	check("restart" in emitted and menus.page == "results", "get up emits restart, then shows results")
	await create_timer(0.7).timeout
	await press("ui_cancel")
	# A win in the air waits for the landing, but not for ever.
	var rider := FakeSkater.new()
	root.add_child(rider)
	rider.state = 1
	G.player = rider
	G.mission_finished.emit("m2", "Redecorate", true, 900)
	await create_timer(1.6).timeout
	check(menus.page == "", "results wait while he is in the air")
	rider.state = 0
	await frames(3)
	check(menus.page == "results", "and open when he is down")
	await create_timer(0.7).timeout
	await press("ui_cancel")
	rider.state = 2
	G.mission_finished.emit("m2", "Redecorate", true, 900)
	await create_timer(3.6).timeout
	check(menus.page == "results", "an endless grind does not hold them back")
	await create_timer(0.7).timeout
	await press("ui_cancel")
	G.player = null
	rider.free()
	# A locked mission or a daily challenge has no waypoint to offer.
	menus.map_pick = {"id": "m2", "unlocked": false, "pos": Vector3.ZERO}
	check(menus._build("mission").size() == 1 and menus._build("mission")[0].id == "back", "a locked mission offers only the way back")


func _test_access() -> void:
	var razor: Color = Kit.MAGENTA
	menus.set_value("colour_cues", 1)
	check(Kit.MAGENTA != razor, "colour cues change faction colours")
	menus.set_value("colour_cues", 0)
	menus.set_value("reduce_motion", true)
	menus.set_value("reduce_flash", true)
	check(Kit.motion == 0.0 and Kit.flash < 0.5, "reduced motion and flashes reach the UI")
	menus.set_value("reduce_motion", false)
	menus.set_value("reduce_flash", false)
	check(Kit.fs(12) >= 20 and Kit.fs(66) == 66, "small text has a floor, headlines keep their size")
	# Button marks in game text.
	check(Kit.rich_text("Tag walls: hold [C] / (L3)") == "Tag walls: hold " + Kit.MARK + "interact" + Kit.MARK_END, "[C] / (L3) becomes the skitch glyph")
	check(Kit.rich_text("Hold L3: ShoeMoney's shop").contains(Kit.MARK + "interact"), "Hold L3: becomes a glyph")
	check(Kit.rich_text("grind [L]/(Y), manual [Ctrl]/(RB)").count(Kit.MARK) == 2, "several marks in one line")
	check(Kit.rich_text("Hold [C] or (L3) behind it") == "Hold " + Kit.MARK + "interact" + Kit.MARK_END + " behind it", "[C] or (L3) in a caption is one glyph")
	Kit.using_pad = false
	check(Kit.rich_text("Brake [S]").contains("brake") and Kit.key_label("brake") == "S", "[S] is the brake key, not the menu's Esc")
	check(Kit.rich_text("HP 3 [x9]") == "HP 3 [x9]", "other brackets stay")
	# Labels follow the device and the pad layout.
	Kit.using_pad = false
	check(Kit.key_label("ollie") == "SPACE" and Kit.key_label("grind") == "L", "keyboard labels")
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_A
	b.pressed = true
	check(Kit.watch_device(b) and Kit.using_pad, "one pad press switches the glyphs")
	check(Kit.key_label("ollie") == "A" and Kit.key_label("boost") == "RT" and Kit.key_label("attack") == Kit.key_label("grab"), "pad labels, bash is a tap of grab")
	menus.set_value("pad_icons", 2)
	check(Kit.key_label("ollie") == "cross" and Kit.key_label("boost") == "R2", "shape layout")
	menus.set_value("pad_icons", 0)
	var nudge := InputEventMouseMotion.new()
	nudge.relative = Vector2(1, 0)
	Kit.watch_device(nudge)
	check(Kit.using_pad, "a resting mouse does not steal the glyphs")
	nudge.relative = Vector2(20, 0)
	Kit.watch_device(nudge)
	check(not Kit.using_pad, "a moved mouse does")
	# Hold or toggle.
	G.set_state("play")
	G.special = 1.0
	G.settings["toggle_boost"] = true
	for step: Array in [[true, true], [false, true], [true, true], [false, false]]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_SHIFT
		e.keycode = KEY_SHIFT
		e.pressed = step[0]
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		check(Input.is_action_pressed("boost") == step[1], "toggle boost: key %s gives %s" % step)
		await process_frame
	G.settings["toggle_boost"] = false
	G.set_state("title")
	await press("ui_accept")
	await pick("settings")


func _test_binds() -> void:
	menus.set_tab(3)
	await frames()
	Kit.using_pad = false
	await pick("rebind")
	check(menus.page == "binds" and not menus.bind_pad and menus.selected_id() == "bind:fwd", "rebind page opens on the keyboard column")
	await goto("bind:flip")
	await press("ui_accept")
	check(menus.listening == "flip", "waits for a key")
	await key(KEY_K)
	check(menus.listening == "" and Bind.code(Bind.primary("flip", false)) == "k%d" % KEY_K, "flip takes K")
	check(Bind.code(Bind.primary("grab", false)) == "k%d" % KEY_J, "grab trades to J")
	await press("ui_accept")
	await key(KEY_ESCAPE)
	check(menus.listening == "" and menus.page == "binds", "Esc only cancels the wait")
	await press("ui_accept")
	await create_timer(7.0).timeout
	check(menus.listening == "", "the wait ends by itself")
	await press("ui_right")
	check(menus.bind_pad, "right picks the pad column")
	await press("ui_accept")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	check(Bind.code(Bind.primary("flip", true)) == "b%d" % JOY_BUTTON_LEFT_SHOULDER and Bind.code(Bind.primary("overclock", true)) == "b%d" % JOY_BUTTON_X, "pad button trades with overclock")
	for row: Array in Bind.ROWS:
		check(Bind.primary(row[0], false) != null, row[0] + " still has a key")
	var saved: Variant = JSON.parse_string(JSON.stringify(G.settings))
	InputMap.load_from_project_settings()
	Bind.apply(saved)
	check(Bind.code(Bind.primary("flip", false)) == "k%d" % KEY_K, "bindings survive the save file")
	await pick("bind_reset")
	check(Bind.code(Bind.primary("flip", false)) == "k%d" % KEY_J and Bind.code(Bind.primary("overclock", true)) == "b%d" % JOY_BUTTON_LEFT_SHOULDER, "reset restores")
	menus.set_value("swap_sticks", true)
	check(InputMap.action_get_events("fwd").any(func(e: InputEvent) -> bool: return e is InputEventJoypadMotion and e.axis == JOY_AXIS_RIGHT_Y), "sticks swap")
	menus.set_value("swap_sticks", false)
	await press("ui_cancel")
	check(menus.page == "settings", "back to settings")


class FakeThreats extends Node:
	var threats: Array[Dictionary] = []


class FakeTricks extends RefCounted:
	var entries: Array[Dictionary] = []


class FakeSkater extends Node3D:
	var state := 0
	var balance := 0.0
	var flow := 0
	var tricks := FakeTricks.new()


func _test_hud() -> void:
	var skater := FakeSkater.new()
	root.add_child(skater)
	G.player = skater
	G.set_state("play")
	await frames()
	check(hud.visible, "hud visible in play")
	G.combo_updated.emit("Kickflip + 50-50", 900, 2)
	check(hud.combo.tricks.size() == 2 and hud.combo.points == 900 and hud.combo.mult == 2, "combo_updated")
	G.combo_banked.emit(1800, "Kickflip + 50-50")
	check(hud.combo.mode == "bank" and hud.combo.banked_total == 1800, "combo_banked")
	G.combo_updated.emit("Kickflip + 360 Kickflip + Diamond Drop + Kickflip", 6000, 4)
	var segs: Array = hud.combo.segments()
	check(segs[0].factor == 1.0 and segs[1].factor == 0.75 and segs[3].factor == 0.5625, "repeat decay, spin prefix ignored")
	check(segs[2].special and not segs[0].special, "special tricks marked")
	check(hud.callout == "FILTHY", "score milestone at 20k total")
	skater.tricks.entries = [{"name": "Indy", "points": 100, "decay": 0.42, "special": true}]
	G.combo_updated.emit("Indy", 300, 1)
	check(hud.combo.segments()[0].factor == 0.42 and hud.combo.segments()[0].special, "decay and special come from Tricks.entries")
	skater.flow = 2
	await frames()
	check(hud.flow == 2, "flow pips follow the skater")
	G.combo_lost.emit()
	check(hud.combo.mode == "shatter", "combo_lost shatters")
	G.combo_updated.emit("Method", 300, 1)
	G.bailed.emit()
	check(hud.combo.mode == "shatter", "bailed shatters")
	G.money = 0
	G.add_money(1234)
	check(hud.money == 1234 and hud.money_delta == 1234, "money_changed")
	G.hp_changed.emit(40.0, 100.0)
	check(is_equal_approx(hud.hp_frac, 0.4), "hp_changed")
	G.special_changed.emit(0.75)
	check(is_equal_approx(hud.special, 0.75), "special_changed")
	G.overclock_changed.emit(true)
	check(hud.overclock, "overclock_changed")
	G.overclock_changed.emit(false)
	G.heat_changed.emit(3)
	check(hud.heat == 3, "heat_changed")
	G.toast.emit("hello", "info")
	check(hud.has_toast("hello"), "toast")
	hud.combo.mode = "idle"
	G.subtitle.emit("DELLA", "Welcome home.", 2.0)
	check(hud.sub_speaker == "DELLA" and hud.sub_time > 0.0, "subtitle")
	await frames(4)
	G.combo_updated.emit("Indy", 100, 1)
	await frames(40)
	check(hud.sub_time > 0.5 and hud._sub_y > 100.0, "a caption stays and moves above the combo")
	hud.combo.mode = "idle"
	await frames(4)
	G.mission_started.emit("m1", "Homecoming")
	G.mission_objective.emit("Push", 0.5)
	G.mission_timer.emit(42.0)
	check(hud.mission_title == "Homecoming" and hud.objective == "Push" and hud.objective_progress == 0.5 and hud.timer == 42.0, "mission start, objective, timer")
	G.boss_hp.emit("Baron Voss", 0.6)
	check(hud.boss_frac == 0.6 and hud.boss_title == "Baron Voss", "boss_hp")
	G.boss_hp.emit("", -1.0)
	check(hud.boss_frac < 0.0, "boss hidden")
	G.waypoint_changed.emit(true, Vector3(116, 0, 116))
	check(hud.waypoint_name == "REDECORATE", "marker named after an open mission")
	G.waypoint_changed.emit(true, Vector3(0, 0, 20))
	check(hud.waypoint_name != "HOMECOMING", "never after a finished or locked one")
	get_first_node_in_group("missions").waypoint_label = "Money bag"
	G.waypoint_changed.emit(true, Vector3(116, 0, 116))
	check(hud.waypoint_name == "MONEY BAG", "the label Missions supplies wins")
	get_first_node_in_group("missions").waypoint_label = ""
	G.waypoint_changed.emit(true, Vector3(1, 0, 2))
	check(hud.minimap.waypoint_active and hud.minimap.waypoint == Vector3(1, 0, 2), "waypoint_changed")
	G.turf_changed.emit("The Cut", 0.5)
	check(hud.has_toast("THE CUT  50% YOURS"), "turf_changed")
	G.collected.emit("logo", 2, 10)
	check(hud.has_toast("LOGO  2 / 10"), "collected")
	G.collected.emit("logo", 3, 10)
	check(hud.has_toast("LOGO  3 / 10") and not hud.has_toast("LOGO  2 / 10"), "toasts that differ by numbers merge")
	G.enemy_downed.emit("boss", Vector3.ZERO)
	check(hud.has_toast("BOSS DOWN"), "enemy_downed")
	G.air_ended.emit(2.0, 3.0)
	check(hud.has_toast("AIR 2.0s   3.0 m"), "air_ended")
	_test_cards()
	check(hud.toast.text == "hello" and hud.toasts.size() <= 5, "one toast on screen, the rest queued")
	await frames(5)
	check(hud.ammo == 7 and hud.max_ammo == 12, "ammo read from combat")
	var combat := get_first_node_in_group("combat")
	var doomed := Node3D.new()
	root.add_child(doomed)
	combat.aim_target = doomed
	var view_cam := Camera3D.new()
	root.add_child(view_cam)
	G.camera = view_cam
	await frames()
	doomed.free()
	await frames(4)
	G.camera = null
	view_cam.free()
	G.mission_started.emit("m1", "Homecoming")
	G.mission_objective.emit("", -1.0)
	G.mission_timer.emit(-1.0)
	check(hud.mission_title == "" and hud.objective == "" and hud.timer < 0.0, "abort clears the panel")
	G.mission_started.emit("m1", "Homecoming")
	G.hp_changed.emit(100.0, 100.0)
	G.heat_changed.emit(0)
	hud._fight_t = 0.0
	await create_timer(3.0).timeout
	check(not hud.in_combat() and hud._hp_a == 0.0 and hud._heat_a == 0.0, "free skating hides full HP and zero heat")
	hud._fight_t = 2.0
	G.hp_changed.emit(99.5, 100.0)
	await create_timer(0.4).timeout
	check(hud._hp_a == 0.0, "full HP stays hidden in free skate")
	check(hud._cash_a == 0.0, "idle money steps out")
	await _test_toast_and_hints(skater)
	hud._money_delta_t = 0.0
	G.boss_hp.emit("Baron Voss", 0.5)
	await create_timer(0.6).timeout
	check(hud.in_combat() and hud._hp_a == 1.0 and hud._cash_a == 0.0, "boss fight shows HP and drops idle money")
	G.add_money(5)
	await create_timer(0.6).timeout
	check(hud._cash_a == 0.0, "money waits while the fight lasts")
	G.add_money(7)
	G.boss_hp.emit("", -1.0)
	hud._fight_t = 0.0
	await create_timer(0.6).timeout
	check(hud._cash_a == 1.0 and hud.money_delta == 12, "then shows the whole take: %d" % hud.money_delta)
	var fighting := get_first_node_in_group("combat")
	var other := FakeThreats.new()
	fighting.remove_from_group("combat")
	other.add_to_group("combat")
	root.add_child(other)
	other.threats = [{"pos": Vector3(0, 0, 30), "urgency": 0.9}]
	await frames(4)
	check(hud.threats.size() == 1 and hud.in_combat(), "threats read from combat")
	other.free()
	fighting.add_to_group("combat")
	G.mission_finished.emit("m1", "Homecoming", true, 1)
	check(hud.mission_title == "" and hud.objective == "" and hud.timer < 0.0, "mission_finished clears the panel")
	menus.close_all()
	menus.show_down()
	await frames()
	check(not hud.root.visible, "hud widgets hidden under a menu page")
	menus.close_all()
	await frames()
	check(hud.root.visible, "hud widgets return")
	G.set_state("pause")
	check(not hud.visible, "hud hidden while paused")
	G.set_state("title")
	check(hud.toasts.is_empty() and hud.toast.is_empty(), "title resets the hud")


func _test_cards() -> void:
	var line: Dictionary = hud.parse_objective("", "Legend Line: Spawn Statement  grind 23/20 m  points 0/1")
	check(line.title == "Spawn Statement" and line.rows.size() == 2, "Legend Line splits into a title and rows")
	check(line.rows[0].text == "Grind" and line.rows[0].count == "20 m" and line.rows[0].done, "a passed target reads as done: %s" % line.rows[0])
	check(line.rows[1].count == "0 / 1" and not line.rows[1].done, "an open target shows progress")
	line = hud.parse_objective("", "Legend Line: Spawn Statement  grind 12/20 m  best 6,240, gold at 8,500")
	check(line.rows.size() == 1 and line.note == "Best 6,240  ·  Gold at 8,500", "the best score is a note, not a goal")
	line = hud.parse_objective("", "Legend Line: Mega  air 0.8/0.6 s")
	check(line.rows.back().text.contains("Land it"), "all targets met says what is left")
	var two: Dictionary = hud.parse_objective("Repo Men", "Smash crates  2/6\nDown gang members  8/8")
	check(two.title == "Repo Men" and two.rows[0].count == "2 / 6" and two.rows[1].done, "two goals make two rows")
	check(hud.parse_objective("X", "Push   [W]  /  (Left Stick Up)").rows[0].text.contains("[W]"), "button text stays whole")
	var queued: int = hud.toasts.size()
	G.toast.emit("Legend Line: Spawn Statement  best 0", "info")
	check(hud.toasts.size() == queued and hud.card_note == "First run", "best score goes on the card, not in a toast")
	check(hud._best_note("1,200, silver at 4,500") == "Best 1,200  ·  Silver at 4,500", "best and next target read right: " + hud._best_note("1,200, silver at 4,500"))
	for s: String in ["Legend Line: Spawn Statement best 0", "BLOCKED - hit him from behind or from the air"]:
		var lines: PackedStringArray = hud.balanced(s, 380, 24)
		check(lines[lines.size() - 1].length() > 6, "no orphan on the last line: %s" % lines)


func _test_toast_and_hints(skater: FakeSkater) -> void:
	hud.toasts.clear()
	hud.toast = {}
	hud.combo.mode = "idle"
	# A real enemy from the real crowd: a dummy here once hid that enemies never reached the HUD.
	var crowd: Node3D = load("res://ai/crowd.gd").new()
	crowd.set("auto_variants", false)
	root.add_child(crowd)
	var foe: Node3D = crowd.call("spawn", "thug", Vector3(0, 0, 2), {"tag": "ui"})
	foe.set_physics_process(false)
	foe.set_process(false)
	check(foe in Kit.npcs(self), "a spawned enemy is on the minimap's list")
	check(hud.hints._nearest_foe(Vector3.ZERO) < 3.0, "and the tips can see it")
	G.toast.emit("BLOCKED - hit him from behind or from the air", "info")
	await create_timer(1.6).timeout
	check(not hud.toast.is_empty(), "the block tip holds in melee range")
	hud.toast_t = 0.2
	foe.global_position = Vector3(0, 0, 20)
	await create_timer(1.5).timeout
	check(hud.toast.is_empty(), "and goes within 1.5 s of leaving it")
	foe.set("alive", false)
	check(not foe in Kit.npcs(self), "a downed enemy leaves the list")
	crowd.free()
	hud._fight_t = 0.0
	G.combo_updated.emit("Indy", 100, 1)
	G.toast.emit("Turf income", "money")
	check(hud.toast.is_empty(), "small talk waits for the combo")
	G.toast.emit("Bail! -8 seconds", "bad")
	check(hud.toast.get("text", "") == "Bail! -8 seconds", "a warning does not")
	hud.combo.mode = "idle"
	await create_timer(3.2).timeout
	check(hud.toast.get("text", "") == "Turf income", "the rest follows")
	# Tips: appear on need, once.
	G.settings["hints_seen"] = {}
	hud.hints.current = ""
	hud.hints._gap = 0.0
	hud.hints._mission = ""
	skater.state = 3
	await create_timer(0.1).timeout
	check(hud.hints.current == "level" and Kit.key_label("level") == "W S", "the first manual names W and S at once: %s %s" % [hud.hints.current, Kit.key_label("level")])
	skater.state = 2
	hud.hints.current = ""
	skater.balance = 0.8
	await create_timer(0.4).timeout
	check(hud.hints.current == "balance", "a tipping grind brings the balance tip: " + hud.hints.current)
	await create_timer(6.0).timeout
	check(hud.hints.current == "" and hud.hints.seen().has("balance"), "it leaves")
	hud.hints._gap = 0.0
	await create_timer(0.5).timeout
	check(hud.hints.current == "", "and never returns")
	skater.state = 0
	skater.balance = 0.0
	hud.hints.learn("boost")
	G.special = 0.6
	hud.hints._gap = 0.0
	await create_timer(0.5).timeout
	check(hud.hints.current != "boost", "a move already used gets no tip")
	G.settings.hints = false
	await create_timer(0.3).timeout
	check(hud.hints.current == "", "hints can be off")
	G.settings.hints = true
	hud.hints.current = ""
	hud.hints._gap = 99.0
