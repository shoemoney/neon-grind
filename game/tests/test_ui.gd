extends SceneTree
## Headless UI checks: every menu opens and closes by ui actions, focus holds, settings write, signals reach widgets.

var G: Node
var hud: CanvasLayer
var menus: CanvasLayer
var fails := 0
var checks := 0
var _orphans: Array = [] ## orphan nodes that existed before the UI did
var emitted: Array[String] = []
var Kit: GDScript
var Bind: GDScript


class FakeMissions extends Node:
	var score := 0
	func medals_in(district: String) -> Array:
		return shop.call("medals_in", district)
	func medal_labels(_id: String) -> PackedStringArray:
		return PackedStringArray(["CLEARED", "NEVER SLAMMED", "UNDER 75 SECONDS"])
	func medals_of(_id: String) -> Array[bool]:
		return [true, false, true]
	var lock_third := false
	var started := ""
	var retried := false
	var waypoint_label := ""
	var waypoint_foe: Node3D = null
	var combo_goal := 0
	var combo_row := 0
	var shop: GDScript = load("res://story/missions.gd")
	func list() -> Array[Dictionary]:
		var out: Array[Dictionary] = [{"id": "m1", "title": "Homecoming", "blurb": "Get your legs back.", "reward": 500, "done": true, "unlocked": true, "pos": Vector3(0, 0, 20)}, {"id": "m2", "title": "Redecorate", "blurb": "Paint over it.", "reward": 900, "done": false, "unlocked": true, "pos": Vector3(116, 0, 116)}]
		if lock_third:
			out.append({"id": "m3", "title": "Drainage", "blurb": "Outrun the flood.", "reward": 1200, "done": false, "unlocked": false, "pos": Vector3(-120, 0, 60)})
		return out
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
		return [{"color": "#19B5FF", "unlocked": true, "current": tint == 0}, {"color": "#3CFFB4", "unlocked": true, "current": tint == 1}, {"color": "#8A6CFF", "suit": "#FFFFFF", "unlocked": false, "name": "Landlord", "how": "own all five districts"}]
	func set_tint(i: int) -> void:
		tint = i
	func shop_items() -> Array:
		return shop.call("shop_items")
	func buy(id: String) -> bool:
		return shop.call("buy", id)


class FakeMan extends Node3D:
	var alive := true


class FakeMain extends Node:
	var left := 0

	func leave() -> void:
		left += 1


class FakeCombat extends Node:
	var threats: Array[Dictionary] = []
	var ammo := 7
	var max_ammo := 12
	var aim_target: Node3D
	func is_down() -> bool:
		return false
	func can_hurt() -> bool:
		return true


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("FAIL: ", what, "  (page=", menus.page if menus else "", " sel=", menus.sel if menus else -1, ")")


## Nodes outside the tree that were not there at the start. Left alone, 3D ones outlive the renderer and crash the quit.
func _strays() -> Array:
	return Node.get_orphan_node_ids().filter(func(id: int) -> bool: return not id in _orphans).map(func(id: int) -> String:
		var n := instance_from_id(id) as Node
		return "%s %s" % [n.get_class(), n.name])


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
	_orphans = Node.get_orphan_node_ids()
	menus = load("res://ui/menus.gd").new()
	hud = load("res://ui/hud.gd").new()
	root.add_child(menus)
	root.add_child(hud)
	await frames()
	check(_strays().is_empty(), "nothing the UI makes is left without a parent: %s" % str(_strays()))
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
	await _test_every_page(missions)
	await _test_save_offer()
	await _test_hud()
	await _test_device(missions)
	await _test_score_page(missions)
	await _test_marker()
	await _test_zone()
	await _test_banners()
	await _test_calm()
	await _test_signs()
	await _test_foe()
	await _test_goal()
	await _test_cheer()
	await _test_style()
	await _test_one_voice()
	await frames(5)
	check(_strays().is_empty(), "nor after every page was opened and closed: %s" % str(_strays()))
	menus.free()
	hud.free()
	await frames()
	check(_strays().is_empty(), "nor once menus and HUD are gone: %s" % str(_strays()))
	_test_overlap()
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
	check(menus.page == "howto" and menus.howto_tab == 0, "how to play opens on the basics")
	menus.set_tab(1)
	check(menus.howto_tab == 1 and menus.tab_names()[1] == "TRICKS", "and has the tricks one tab on")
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
	check(menus.page == "", "nothing interrupts the first seconds")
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
	# Quitting goes through main.leave(), once, says so, and takes no second press.
	var scene := FakeMain.new()
	root.add_child(scene)
	var had: Node = current_scene
	current_scene = scene
	await pick("quit")
	await pick("leave")
	var said: Array = menus.items.map(func(i: Dictionary) -> String: return i.label)
	await press("ui_accept")
	await press("ui_cancel")
	menus.call("_leave")
	await frames()
	check(scene.left == 1 and "SAVING" in said and menus.page == "confirm_quit", "quit calls leave() once and shows SAVING: %d %s %s" % [scene.left, said, menus.page])
	current_scene = had
	scene.queue_free()
	menus.leaving = false
	await press("ui_cancel")
	check(menus.page == "title", "and the menu answers again")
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
	check(menus.view._glow_line(menus.shop_rows.size(), menus.tint_rows.size()) == "Landlord: To earn it, own all five districts.", "and says how to earn it")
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
	for big in [0, 2]:
		menus.set_value("text_size", big)
		await frames(3)
		var placed: Array = menus.view.map._placed
		var clash := ""
		for i in placed.size():
			for j in range(i + 1, placed.size()):
				# Two pins may share a street corner; a label may cover neither a pin nor a label.
				if (placed[j] as Rect2).size.x > 41.0 and (placed[i] as Rect2).intersects(placed[j]):
					clash += "%s on %s; " % [placed[j], placed[i]]
		check(placed.size() > 5 and clash.is_empty(), "map labels keep clear at text size %d: %s" % [big, clash])
	menus.set_value("text_size", 0)
	await frames(2)
	var map: Control = menus.view.map
	var want: Dictionary = menus.next_mission()
	check(map.has_method("next_row") and str(map.next_row().get("title", "-")) == str(want.get("title", "")), "the map says what to do next")
	await frames(3)
	var covered: Array = map._placed.filter(func(o: Rect2) -> bool: return o.size.x > 39.0 and o.intersects(map.get("next_plate")))
	check(map.get("next_plate") != null and covered.is_empty(), "NEXT covers no district and not him: %s on %s" % [map.get("next_plate"), covered])
	check(map.has_method("names_landmarks") and not map.names_landmarks(), "zoomed out the landmarks keep their names to themselves")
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
	var locked: Array = menus._build("mission")
	check(locked.size() == 2 and locked[0].id == "go_next" and locked[0].recommended and locked[1].id == "back", "a locked mission points at the one that is open, and back: %s" % [locked])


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
	check(segs[0].factor == 1.0 and is_equal_approx(segs[1].factor, 0.6) and is_equal_approx(segs[3].factor, 0.35), "repeat decay, spin prefix ignored")
	check(segs[2].special and not segs[0].special, "special tricks marked")
	check(hud.callout == "SOLID" and hud.callout_step == 1, "24k is one step up the ladder: %s" % hud.callout)
	hud.callout_t = 0.0
	G.combo_banked.emit(100, "")
	G.combo_updated.emit("Kickflip", 12000, 1)
	check(hud.callout_t == 0.0, "the same step says nothing again so soon")
	G.combo_updated.emit("Kickflip + 50-50", 13000, 2)
	check(hud.callout_t > 0.0 and hud.callout == "FILTHY" and hud.callout_step == 2, "a higher one does")
	hud.callout_t = 0.0
	hud._peak_t = 0.0
	G.combo_banked.emit(100, "")
	G.combo_updated.emit("Kickflip", 12000, 1)
	check(hud.callout_t > 0.0 and hud.callout == "SOLID", "and after a rest the first step counts again")
	G.combo_banked.emit(100, "")
	hud.callout_t = 0.0
	G.combo_updated.emit("Kickflip", 6000, 1)
	check(hud.callout_t == 0.0, "an ordinary combo is left alone")
	var record: int = G.best_combo
	G.best_combo = 7000
	G.combo_updated.emit("Kickflip + 50-50", 7100, 1)
	check(hud.callout_t > 0.0 and hud.callout == "NEW BEST", "passing the record is news")
	hud.callout_t = 0.0
	G.combo_updated.emit("Kickflip + 50-50 + Indy", 7300, 1)
	check(hud.callout_t == 0.0, "once per line")
	G.best_combo = record
	G.combo_updated.emit("Kickflip + 360 Kickflip + Diamond Drop + Kickflip", 6000, 4)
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
	_test_stars(hud)
	G.toast.emit("hello", "info")
	check(hud.has_toast("hello"), "toast")
	hud.combo.mode = "idle"
	G.subtitle.emit("DELLA", "Welcome home.", 2.0)
	check(hud.sub_speaker == "DELLA" and hud.sub_time > 0.0, "subtitle")
	await frames(4)
	G.combo_updated.emit("Indy", 100, 1)
	await frames(40)
	check(hud.sub_time > 0.5, "a caption stays while the combo runs")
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
	_test_combo_line()
	check(not hud.toast.is_empty() and not hud.toast in hud.toasts and hud.toasts.size() <= 5, "one toast on screen, the rest queued")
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
	await _test_layout(skater)
	await _test_fight_calm()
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
	# the score row has three states, each with its own words
	var run := func(s_: String) -> Dictionary: return hud.parse_objective("", "Legend Line: Mega  grind 1/20 m  score " + s_).rows[1]
	var open_: Dictionary = run.call("900/8500")
	var held: Dictionary = run.call("9527/8500")
	var done: Dictionary = held.duplicate()
	done.done = true
	check([hud.row_state(open_), hud.row_state(held), hud.row_state(done)] == ["open", "held", "done"], "the score row has no three states: %s %s %s" % [open_, held, done])
	check([hud.row_label(open_), hud.row_label(held), hud.row_label(done)] == ["This run", "Not banked", "Banked"], "the score row does not say whether it is safe: %s %s %s" % [hud.row_label(open_), hud.row_label(held), hud.row_label(done)])
	var owed := {"text": "Land a 2,500 combo", "count": "", "done": false}
	check(hud.row_state(owed, {"now": 1834, "need": 2500}) == "open" and hud.row_state(owed, {"now": 2600, "need": 2500}) == "held", "a combo worth enough but not landed reads like one that is not")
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
	# Fighting Voss: income waits for the end, and never takes the place of the news that came after it.
	hud.toasts.clear()
	hud.toast = {}
	hud.boss_frac = 0.8
	G.toast.emit("Turf income +$50", "money")
	check(hud.toast.is_empty(), "income waits while he fights")
	G.toast.emit("COUPLING CUT 2/3", "good")
	check(hud.toast.get("text", "") == "COUPLING CUT 2/3" and hud.has_toast("Turf income +$50"), "fight news passes it at once: %s" % str(hud.toast))
	hud.boss_frac = -1.0
	hud.toasts.clear()
	hud.toast = {}
	# Tips: appear on need, once.
	G.settings["hints_seen"] = {}
	hud.hints.current = ""
	hud.hints._gap = 0.0
	hud.hints._mission = ""
	skater.state = 3
	await create_timer(0.1).timeout
	check(hud.hints.current == "level" and Kit.key_label("level") == "W S", "the first manual names W and S at once: %s %s" % [hud.hints.current, Kit.key_label("level")])
	check(Kit.key_label("nav") == "W S" and Kit.key_label("adjust") == "A D" and Kit.key_label("tabs") == "Q E" and Kit.key_at(KEY_CTRL) == "CTRL", "menu hints name their keys")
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
	hud.hints.current = "map"
	G.mission_started.emit("m2", "Paint the Town")
	check(hud.hints.current == "", "the tip to pick a mission goes when one starts")
	hud.mission_title = ""
	hud.hints._mission = ""
	G.settings.hints = false
	await create_timer(0.3).timeout
	check(hud.hints.current == "", "hints can be off")
	G.settings.hints = true
	hud.hints.current = ""
	hud.hints._gap = 99.0


func _test_combo_line() -> void:
	var c: Control = hud.combo
	c.mode = "idle"
	c.set_combo("Kickflip + 50-50 + Bowled Over + Bowled Over + Bowled Over + Manual + Tre Flip", 1000, 7)
	var names := func() -> Array: return c.rows().map(func(r: Dictionary) -> String: return r.label)
	check(names.call() == ["Tre Flip", "Manual", "Bowled Over ×3", "50-50"], "the last four, newest first, the same move in a row as one: %s" % [names.call()])
	# Why it pays less: every row says what it was paid, from Tricks itself when the skater hands it over.
	c.set_combo("Kickflip + Kickflip + 50-50 + Kickflip + Indy + Kickflip", 1000, 7)
	check(c.rows().map(func(r: Dictionary) -> int: return r.share) == [15, 100, 35, 100], "shares fall 100, 60, 35, 15: %s" % [c.rows()])
	c.set_combo("Indy + Melon", 300, 2, [{"name": "Indy", "decay": 0.6}, {"name": "Melon", "decay": 0.35, "special": true}])
	check(c.rows()[0].share == 35 and c.rows()[0].special and c.rows()[1].share == 60, "and follow Tricks.entries: %s" % [c.rows()])
	check(c.share_ink(100) != c.share_ink(60) and c.share_ink(60) != c.share_ink(35) and c.share_ink(35) != c.share_ink(15), "each step has its colour")
	# A long line says how many it holds; a short one needs no number.
	c.set_combo("A + B + C + D", 100, 1)
	check(c.has_method("count_shown") and c.count_shown() == 0, "four tricks are all on the list: no count")
	c.set_combo("A + B + C + D + E + F + G + H + I + J + K + L", 999999, 99)
	check(c.has_method("count_shown") and c.count_shown() == 12, "a long line says how many")
	c.queue_redraw()
	await frames(20)
	check(c.zone().encloses(c.bounds), "and the number stays in the score's corner: %s of %s" % [c.bounds, c.zone()])
	c.mode = "idle"
	# The ticker: a fifth trick pushes the first out, a repeat of the newest moves nothing.
	c._room = float(c.ROWS) # whatever fight came before
	c.mode = "idle"
	c.set_combo("A + B + C + D", 100, 1)
	c._snap = 1.0
	c.set_combo("A + B + C + D + E", 100, 1)
	check(c._rolls and c._gone.name == "A" and names.call() == ["E", "D", "C", "B"], "the oldest rolls away: %s" % [names.call()])
	# While they ride up no two rows are printed over each other.
	c.set_combo("A + B + C + D + E + F", 120, 1)
	var over := 0
	for n in 21:
		c._snap = n / 20.0
		for a in c.rows().size():
			for b in range(a + 1, c.rows().size()):
				var apart: float = absf((c.row_push(a) - c._step() * a) - (c.row_push(b) - c._step() * b))
				over += int(apart < c._step() - 3.0 and c.row_ink(a) > 0.02 and c.row_ink(b) > 0.02)
	check(over == 0 and is_equal_approx(c.row_ink(0), 1.0), "the list rides up without printing one row over another: %d" % over)
	c.set_combo("A + B + C + D + E", 100, 1)
	c._snap = 1.0
	c.set_combo("A + B + C + D + E", 180, 1)
	check(c._snap == 1.0, "points alone move nothing")
	c.set_combo("A + B + C + D + E + E", 200, 1)
	check(not c._rolls and names.call()[0] == "E ×2", "the same again counts up in its own row")
	# A share has its own column; a name never reaches it, at any text size.
	for text: float in [1.0, 1.15, 1.3]:
		Kit.text_k = text
		var room: float = c.list_width() - c.share_width() - 34.0
		check(room >= Kit.text_size("360 Shove-It Late", c.ROW_SIZE, Kit.NUM).x, "usual names fit unsqueezed at %.2f: %d" % [text, room])
		check(c.share_width() - 14.0 >= Kit.text_size("100%", c.ROW_SIZE, Kit.NUM).x, "100% fits its column")
		# The card under the list of jobs: each of the daily tasks, whatever today's date picks.
		for group: Array in load("res://story/dailies.gd").get("POOL"):
			for d: Dictionary in group:
				var full := 497.0
				var pay: String = "PAYS " + Kit.money_str(int(d["reward"]))
				var left: float = full if load("res://ui/menu_view.gd").card_split(d["text"], pay, full) else full - Kit.text_size(pay, 28, Kit.NUM).x - 24.0
				check(float(Kit.text_size(d["text"], Kit.fit(d["text"], 32, left, Kit.NUM), Kit.NUM).x) <= left, "the daily task keeps off its pay at %.2f: %s" % [text, d["text"]])
	Kit.text_k = 1.0
	var sizes := {}
	for n in 400:
		c.points = n * n
		c.mult = 1
		sizes[c._big_size()] = true
	check(sizes.keys() == [66, 76, 86, 96], "the score has four sizes, all made before play: %s" % str(sizes.keys()))
	var kids: int = root.get_child_count()
	Kit.warm_glyphs(root)
	check(root.get_child_count() == kids + 1, "letters are made behind the loading screen")
	c.mode = "idle"
	for pair: Array in [[0, "0"], [999, "999"], [1000, "1,000"], [18494, "18,494"], [100000, "100,000"], [1234567, "1,234,567"]]:
		check(Kit.num_str(pair[0]) == pair[1], "digit groups %d" % pair[0])


## A file with only settings in it is no game to continue.
func _test_save_offer() -> void:
	var path: String = G.save_path
	G.save_path = "user://test_ui.save"
	FileAccess.open(G.save_path, FileAccess.WRITE).store_string("{}")
	var kept := [G.money, G.total_score, G.missions_done, menus.has_save_override]
	menus.has_save_override = -1
	G.money = 0
	G.total_score = 0
	G.missions_done = {}
	check(not menus.has_save() and menus._build("title")[0].id == "new", "settings alone are no save: NEW GAME comes first")
	G.total_score = 300
	check(menus.has_save() and menus._build("title")[0].id == "continue", "one banked trick is")
	G.money = kept[0]
	G.total_score = kept[1]
	G.missions_done = kept[2]
	menus.has_save_override = kept[3]
	DirAccess.remove_absolute(G.save_path)
	G.save_path = path


## The STYLE tab: reached and left on both devices, prices against money, trying on, wearing, a finished HQ.
func _test_style() -> void:
	menus.close_all()
	G.set_state("play")
	var kept: Dictionary = G.collectibles.duplicate(true)
	var cash: int = G.money
	G.collectibles.erase("goods")
	G.collectibles.erase("worn")
	G.money = 7000
	menus.shop_tab = 0
	menus.open_shop()
	menus._guard_t = 0.0
	await frames(20)
	await key(KEY_E)
	check(menus.shop_tab == 1 and menus.selected_id() == "good:lone_star", "E opens STYLE on the cheapest thing: %s" % menus.selected_id())
	await key(KEY_Q)
	check(menus.shop_tab == 0, "Q goes back")
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	check(menus.shop_tab == 1 and Kit.key_label("tabs") == "TABS", "RB opens it on a pad, and the page shows LB RB")
	await pad(JOY_BUTTON_LEFT_SHOULDER)
	await pad(JOY_BUTTON_RIGHT_SHOULDER)
	# Every card can be reached and every step down or up lands on the nearest one.
	for size_ in [0, 2]:
		menus.set_value("text_size", size_)
		await frames(20)
		for i in menus.items.size():
			var r: Rect2 = menus.view.rects[i]
			check(Rect2(Vector2.ZERO, menus.view.size).encloses(r) and not r.intersects(menus.view._back_rect), "style card %d on screen at text %d" % [i, size_])
	menus.set_value("text_size", 0)
	await frames(5)
	for i in menus.items.size() - 1:
		menus.sel = i
		var x: float = menus.view.rects[i].get_center().x
		menus.move(0, 1)
		var far: float = absf(menus.view.rects[menus.sel].get_center().x - x)
		check(menus.sel == menus.items.size() - 1 or far <= 160.0, "down from %d stays in line (%.0f px)" % [i, far])
	# Trying on, too dear, bought, off and on again.
	menus.sel = 7
	await frames(3)
	check(menus.items[7].row.id == "gold" and menus.view.hero.deck == "gold" and menus.view.hero.pose == "board", "the chosen board is tried on before it is paid for")
	menus.activate()
	check(G.money == 7000 and menus.view._deny > 0.0 and not menus.items[7].row.owned, "too dear: nothing happens to his money")
	menus.sel = 0
	menus.activate()
	check(G.money == 4000 and menus.items[0].row.worn and menus.selected_id() == "good:lone_star", "bought, worn, and still chosen")
	menus.activate()
	check(menus.items[0].row.worn, "a hasty second press does not take the new board off")
	menus.fresh_until = 0
	menus.activate()
	check(G.money == 4000 and menus.items[0].row.owned and not menus.items[0].row.worn, "the same press takes it off, for free")
	menus.sel = 8
	await frames(3)
	check(menus.view.hero.pose == "jacket" and menus.view.hero.jacket == "tusk", "a print turns him round")
	menus.sel = 13
	await frames(3)
	check(menus.view.hero.pose == "" and menus.view.hero.jacket == "" and menus.view.hero.deck == "", "nothing tried on stays on him")
	# Everything owned: a finished house is not a failed purchase, and there is still a suggested way out.
	G.money = 1000000
	for i in 13:
		menus.sel = i
		menus.activate()
	for i in 3:
		menus.sel = 13
		menus.activate()
	menus.view._deny = 0.0
	var left: int = G.money
	menus.sel = 13
	menus.activate()
	check(G.money == left and menus.view._deny == 0.0 and menus.items[13].row.price < 0, "a finished HQ is not a failed purchase")
	check(menus.items[-1].get("recommended", false), "with everything bought, BACK is suggested")
	menus.shop_tab = 0
	menus.close_all()
	G.collectibles = kept
	G.money = cash
	G.set_state("play")


## In a fight the marker stays: on the man the goal is about, fainter on a place, and never on somebody who is down.
func _test_foe() -> void:
	menus.close_all()
	G.set_state("play")
	hud.reset()
	var m: Node = get_first_node_in_group("missions")
	var before: Node3D = G.player
	var had: Camera3D = G.camera
	var skater := Node3D.new()
	var man := FakeMan.new()
	var cam := Camera3D.new()
	for n: Node3D in [skater, man, cam]:
		root.add_child(n)
	G.player = skater
	G.camera = cam
	cam.make_current()
	cam.position = Vector3(0, 2.4, 4.8)
	G.mission_started.emit("m2", "Paint the Town")
	G.mission_objective.emit("Drop the crew", 0.0)
	G.waypoint_changed.emit(true, Vector3(0, 0, -40))
	hud._fight_t = 9.0
	await frames(60)
	check(hud._way_a == 0.0 and not hud.boxes.has("waypoint"), "a place is not marked in a fight: %.2f" % hud._way_a)
	m.waypoint_foe = man
	m.waypoint_label = "3 left"
	man.position = Vector3(1.5, 0, -7)
	hud._fight_t = 9.0
	await frames(60)
	check(hud._way_a == 1.0 and not hud.way.edge and hud.way.lines == PackedStringArray(["3 LEFT"]), "the man is marked, with how many are left: %.2f %s" % [hud._way_a, hud.way])
	man.position = Vector3(0, 0, 14)
	hud._fight_t = 9.0
	await frames(3)
	check(hud.way.edge and hud.way.behind and hud.minimap.waypoint == man.position, "it follows him without a signal, also behind the player: %s" % [hud.way])
	man.alive = false
	await frames(2)
	check(hud.foe == null, "nobody who is down is marked")
	man.free()
	await frames(2)
	check(hud.foe == null, "a man taken away does no harm")
	m.waypoint_foe = null
	m.waypoint_label = ""
	hud._fight_t = 0.0
	G.waypoint_changed.emit(false, Vector3.ZERO)
	G.player = before
	G.camera = had
	skater.queue_free()
	cam.queue_free()
	hud.reset()
	await frames(2)


## "Bank a 2,500 combo": the row runs with the combo, says how much was missing and keeps the best try.
func _test_goal() -> void:
	var m: Node = get_first_node_in_group("missions")
	hud.reset()
	G.mission_started.emit("m2", "Paint the Town")
	G.mission_objective.emit("Bank a combo and the Plaza turns blue", 0.0)
	m.combo_goal = 2500
	await frames(3)
	check(hud.goal.get("need") == 2500 and hud.goal_line(hud.goal) == "In one line", "before the first try: %s" % [hud.goal])
	var tall: float = (hud.boxes.card as Rect2).size.y
	G.combo_updated.emit("Kickflip + 50-50", 917, 2)
	await frames(3)
	check(hud.goal.now == 1834 and hud.goal_line(hud.goal) == "666 to go", "the number runs with the combo: %s" % [hud.goal])
	G.combo_banked.emit(1834, "Kickflip + 50-50")
	await frames(3)
	check(hud.goal_line(hud.goal) == "1,834. 666 short", "a miss says by how much: " + hud.goal_line(hud.goal))
	check(is_equal_approx((hud.boxes.card as Rect2).size.y, tall), "the card keeps its height")
	hud._miss_t = 0.01
	await frames(3)
	check(hud.goal_line(hud.goal) == "Your best" and hud.goal_sum(hud.goal) == "1,834 / 2,500", "then the best try stays: " + hud.goal_sum(hud.goal))
	m.combo_goal = 2000
	await frames(3)
	check(hud.goal.need == 2000 and hud.goal.best == 1834, "a lower goal keeps the best try")
	G.combo_updated.emit("Kickflip + 50-50 + Heelflip", 700, 3)
	await frames(3)
	check(hud.goal_line(hud.goal) == "Land it clean", "enough: land it")
	G.combo_lost.emit()
	await frames(3)
	check(hud.goal.now == 0 and hud.goal.best == 1834, "a lost line counts for nothing")
	menus.set_value("text_size", 2)
	for g: Array in [[0, 0, 0], [9999, 0, 0], [0, 9999, 9999], [0, 9999, 0], [12850, 0, 0]]:
		var full := {"need": 10000, "row": 0, "now": g[0], "best": g[1], "missed": g[2]}
		var wide: float = Kit.text_size(hud.goal_line(full), 22, Kit.BODY).x + Kit.text_size(hud.goal_sum(full), 24, Kit.NUM).x
		check(wide <= 470.0 - 74.0 - 12.0, "largest text, 10,000 to bank: \"%s\" and \"%s\" fit side by side: %d" % [hud.goal_line(full), hud.goal_sum(full), wide])
	menus.set_value("text_size", 0)
	m.combo_goal = 0
	await frames(3)
	check(hud.goal.is_empty() and hud._goal_best == 0, "closed: the row is plain again")
	hud.reset()


## A first ollie: the goal is ticked and stands half a second, the word stands where the score does, a combo takes its place.
func _test_cheer() -> void:
	hud.reset()
	G.mission_started.emit("m1", "Homecoming")
	G.mission_objective.emit("Ollie: hold, then let go", 0.0)
	await frames(2)
	hud.cheer("OLLIE", "Back on the board")
	G.mission_objective.emit("Flip it in the air", 0.0)
	await frames(2)
	check(hud.card_rows[0].done and str(hud.card_rows[0].text).begins_with("Ollie"), "the old goal stands, ticked: %s" % [hud.card_rows])
	check(hud.combo.mode == "cheer" and hud.combo.bounds.size.x > 0.0, "the word is there")
	await create_timer(0.8).timeout
	check(str(hud.card_rows[0].text).begins_with("Flip") and not hud.card_rows[0].done, "then the next one comes: %s" % [hud.card_rows])
	G.combo_updated.emit("Kickflip", 300, 1)
	await frames(2)
	check(hud.combo.mode == "live", "a combo takes the place")
	hud.cheer("AGAIN")
	check(hud.combo.mode == "live", "and is never covered")
	hud.reset()


## The wanted stars empty bit by bit, the last lit one blinks while he gets away, and the row stays until all are out.
func _test_stars(h: Node) -> void:
	var was: float = G.heat
	var level: int = h.heat
	var t: float = h._time
	G.heat = 2.4
	var a: Array = range(5).map(func(i: int) -> float: return snappedf(h.badge_alpha(i, 0.0), 0.01))
	check(a == [1.0, 1.0, 0.4, 0.0, 0.0], "2.4 stars: two full, the third at 40 percent: %s" % [a])
	var low := [9.0, 9.0, 9.0]
	var high := [0.0, 0.0, 0.0]
	for step in 60:
		h._time = step / 60.0
		for i in 3:
			low[i] = minf(low[i], h.badge_alpha(i, 1.0))
			high[i] = maxf(high[i], h.badge_alpha(i, 1.0))
	check(low[0] == 1.0 and low[1] == 1.0 and low[2] < 0.16 and high[2] > 0.38, "only the last lit star blinks: %s %s" % [low, high])
	G.heat = 3.0
	h._time = 1.0 / 3.0
	check(h.badge_alpha(2, 0.5) < 0.5 and h.badge_alpha(3, 0.5) == 0.0, "three whole stars: the third blinks, the fourth is out")
	h.heat = 0
	G.heat = 0.5
	check(h._heat_shown(), "the row stays while the last star empties")
	G.heat = 0.0
	check(not h._heat_shown(), "no heat, no row")
	G.heat = was
	h.heat = level
	h._time = t


## The way marker, all round him and with the camera level, up, down and straight down: on the target when it is in view,
## else a large arrow on the rim that points the way to turn.
func _test_marker() -> void:
	menus.close_all()
	G.set_state("play")
	hud.reset()
	var was: Vector2i = root.size
	var skater := Node3D.new()
	root.add_child(skater)
	var before: Node3D = G.player
	G.player = skater
	skater.position = Vector3(12, 0, -7)
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	cam.current = true
	G.camera = cam
	var seen := {"edge": 0, "open": 0, "behind": 0}
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(3840, 2160)]:
		root.size = res
		await frames(2)
		var view: Vector2 = hud.overlay.size
		for turned in 4:
			for pitch: float in [0.0, 14.0, -25.0, -60.0, -89.0]:
				var yaw := TAU * turned / 4.0 + 0.3
				cam.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
				cam.position = skater.position + Vector3(0, 2.4, 0) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 4.8)
				for i in 24:
					var round_him := TAU * i / 24.0 # 0 ahead of the camera, clockwise
					var target := skater.position + Basis(Vector3.UP, yaw - round_him) * Vector3(0, 0, -30)
					var m: Dictionary = hud.aim_marker(target)
					var name := "%d wide, turned %d, pitch %d, target at %d°" % [res.x, turned * 90, pitch, roundi(rad_to_deg(round_him))]
					var inside := not cam.is_position_behind(target + Vector3.UP * 2.0) and Rect2(Vector2.ZERO, view).grow(-hud.WAY_INSET).has_point(cam.unproject_position(target + Vector3.UP * 2.0))
					if inside != (not m.edge):
						check(false, name + ": in view or not")
					if inside:
						seen.open += 1
						if (m.at as Vector2).distance_to(cam.unproject_position(target + Vector3.UP * 2.0)) > 1.0:
							check(false, name + ": stands on its target")
						continue
					seen.edge += 1
					var dir: Vector2 = m.dir
					var at: Vector2 = m.at
					var rim := minf(minf(at.x, view.x - at.x), minf(at.y, view.y - at.y))
					if absf(rim - hud.WAY_INSET) > 1.0:
						check(false, "%s: on the rim (%s)" % [name, at])
					if absf(sin(round_him)) > 0.35 and (signf(dir.x) != signf(sin(round_him)) or signf(at.x - view.x * 0.5) != signf(sin(round_him))):
						check(false, "%s: points to the side he has to turn to (%s)" % [name, dir])
					if cos(round_him) < -0.5 and (dir.y <= 0.0 or not m.behind):
						check(false, "%s: down and BEHIND YOU (%s)" % [name, m])
					if cos(round_him) > 0.0 and m.behind:
						check(false, name + ": nothing ahead is behind him")
					seen.behind += int(m.behind)
	check(seen.open > 60 and seen.edge > 400 and seen.behind > 200, "every kind of place was tried: %s" % seen)
	check(hud.WAY_ARROW >= 32.0, "the arrow is at least 32 px at 1080p")
	# Drawn: words, size and a place clear of everything, all round him, with a line of twelve on screen.
	root.size = Vector2i(1280, 720)
	cam.basis = Basis.IDENTITY
	cam.position = skater.position + Vector3(0, 2.4, 4.8)
	menus.set_value("text_size", 2)
	hud._fight_t = 0.0
	hud.threats = []
	get_first_node_in_group("combat").threats.clear()
	hud.timer = 99.0
	G.combo_updated.emit("360 Shove-It + Nosegrab + Wallride + Nose Manual + Tre Flip + 50-50 + Rail Switch + Hardflip + 180 Air", 88888, 14)
	G.subtitle.emit("DELLA", "The long rail is behind you. Turn round and lock on.", 30.0)
	var card := {}
	for i in 16:
		var a := TAU * i / 16.0
		G.waypoint_changed.emit(true, skater.position + Vector3(sin(a), 0, -cos(a)) * 30.0)
		hud.waypoint_name = "RAIL"
		await frames(20)
		var bad := _touching(cam, skater)
		check(bad.is_empty(), "marker at %d°: %s" % [roundi(rad_to_deg(a)), bad])
		if not hud.way.is_empty() and hud.way.edge:
			card[hud.way.drawn.position.x] = true
			check(hud.way.drawn.end.y == hud.overlay.size.y - hud.M and hud.way.drawn.position.x > hud.M + hud.MAP_SIZE, "beside the map, at the foot: %s" % hud.way.drawn)
		check(not hud.way.is_empty() and ("BEHIND YOU" in hud.way.lines) == (cos(a) < -0.4), "marker at %d° says it: %s" % [roundi(rad_to_deg(a)), hud.way])
	check(card.size() == 1, "out of view it has one place, wherever the target is: %s" % [card.keys()])
	menus.set_value("text_size", 0)
	G.combo_lost.emit()
	G.waypoint_changed.emit(false, Vector3.ZERO)
	hud.reset()
	root.size = was
	G.player = before
	G.camera = null
	cam.free()
	skater.free()


## The corner of the score is nobody else's: with a line, without one, while it starts and while he turns, at every text
## size and on every shape of screen. The marker is measured where it is drawn, not where it wants to be.
func _test_zone() -> void:
	menus.close_all()
	G.set_state("play")
	hud.reset()
	var was: Vector2i = root.size
	var before: Node3D = G.player
	var skater := Node3D.new()
	var cam := Camera3D.new()
	root.add_child(skater)
	root.add_child(cam)
	cam.fov = 70.0
	cam.position = Vector3(0, 2.4, 4.8)
	cam.current = true
	G.player = skater
	G.camera = cam
	hud._fight_t = 0.0
	hud.threats = []
	var fighter := get_first_node_in_group("combat")
	fighter.threats.clear()
	var line := "360 Shove-It + Nosegrab + Wallride + Nose Manual + Tre Flip + 50-50 + Rail Switch + Hardflip + 180 Air"
	var measured := 0
	for text in 3:
		menus.set_value("text_size", text)
		for res: Vector2i in [Vector2i(1280, 720), Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(1024, 768), Vector2i(3840, 2160)]:
			root.size = res
			await frames(2)
			var name := "%dx%d, text %d" % [res.x, res.y, text]
			var bad := ""
			G.waypoint_changed.emit(true, Vector3(0, 0, 30))
			hud.waypoint_name = "RAZORBACK YARD"
			hud.timer = 99.0 # with a clock running the marker stays up in a line
			hud._manual_prompt = ["interact", "Legend Line: Spawn Statement"]
			# Once round him in 64 frames, a line starting, growing, banked and gone meanwhile.
			for i in 64:
				var a := TAU * i / 64.0
				hud.minimap.waypoint = Vector3(sin(a), 0, cos(a)) * 30.0
				hud.waypoint_name = "RAZORBACK YARD"
				match i:
					6: G.combo_updated.emit("Kickflip + 50-50", 1850, 2)
					14: G.combo_updated.emit(line, 88888, 14)
					30: G.combo_banked.emit(1244432, line)
					42: G.combo_updated.emit(line, 9000, 9)
					46: G.combo_lost.emit()
				fighter.threats.assign([{"pos": Vector3(sin(a + 0.6), 0, cos(a + 0.6)) * 30.0, "urgency": 1.0}] if i % 2 == 0 else [])
				await frames(1)
				var zone: Rect2 = hud.combo.zone()
				if hud.combo.bounds.has_area() and not zone.encloses(hud.combo.bounds):
					bad += "%d: the score leaves its corner %s of %s; " % [i, hud.combo.bounds, zone]
				for id: String in ["waypoint", "tip", "threat1", "map", "card", "callout"]:
					var r: Rect2 = hud.way.get("drawn", Rect2()) if id == "waypoint" else hud.boxes.get(id, Rect2())
					measured += int(id == "waypoint" and r.has_area())
					if r.has_area() and r.intersects(zone):
						bad += "%d: %s %s; " % [i, id, r]
			check(bad.is_empty(), name + ": " + bad)
	check(measured > 21 * 50, "the marker was up nearly all the time: %d of %d" % [measured, 21 * 64])
	hud._manual_prompt = []
	hud.timer = -1.0
	fighter.threats.clear()
	menus.set_value("text_size", 0)
	G.waypoint_changed.emit(false, Vector3.ZERO)
	hud.reset()
	root.size = was
	G.player = before
	G.camera = null
	cam.free()
	skater.free()


## Two announcements at once at most. The rest waits its turn or lets it be; warnings never wait.
func _test_banners() -> void:
	hud.reset()
	hud.hints.current = ""
	hud._fight_t = 0.0
	hud.threats = []
	hud.minimap.district_t = 0.0
	hud._peak = 0
	await frames(30)
	check(hud.banners("") == 0, "quiet to begin with: %d" % hud.banners(""))
	G.subtitle.emit("VOSS", "Half my city thinks it is yours.", 1.2)
	G.toast.emit("Turf income +$50", "money")
	var best: int = G.best_combo
	G.best_combo = 1 << 40
	G.combo_updated.emit("Kickflip + 50-50", 12000, 1)
	G.best_combo = best
	check(hud.callout_t == 0.0 and hud._praise.get("text", "") == "SOLID", "praise waits behind a voice and a note: %s" % hud._praise)
	hud.minimap.district_t = 3.4
	var most := 0
	var said := false
	hud.combo.mode = "idle"
	for i in 420:
		await frames(1)
		most = maxi(most, hud.banners(""))
		said = said or hud.callout_t > 0.0
	check(most == 2, "never more than two: %d" % most)
	check(said, "it is said once there is room")
	G.subtitle.emit("VOSS", "Half my city thinks it is yours.", 3.0)
	hud.callout_t = 1.0
	G.toast.emit("AIR 2.0s   3.0 m", "info")
	check(hud.toast.is_empty() and hud.has_toast("AIR 2.0s   3.0 m"), "a third one waits")
	G.toast.emit("Bail! -8 seconds", "bad")
	check(hud.toast.get("text", "") == "Bail! -8 seconds", "a warning does not")
	# No news comes up beside the word of praise.
	hud.reset()
	hud.callout_t = 1.0
	hud.sub_time = 0.0
	G.toast.emit("Turf income +$50", "money")
	check(hud.toast.is_empty() and hud.has_toast("Turf income +$50"), "small talk waits while the praise is up")
	hud.callout_t = 0.0
	hud.combo.mode = "idle"
	# Money or stars coming up over a note: the note moves first, and they never share a pixel.
	hud.reset()
	hud._cash_t = 0.0
	hud._money_delta_t = 0.0
	G.heat = 0.0
	G.heat_changed.emit(0)
	hud._heat_flash = 0.0
	await frames(150)
	check(hud._cash_a == 0.0 and hud._heat_a == 0.0, "the corner is empty")
	G.toast.emit("LEGEND  3 / 12", "good")
	await frames(20)
	var high: float = (hud.boxes.toast as Rect2).position.y
	var hit := ""
	for i in 150:
		if i == 2:
			G.add_money(426)
		if i == 30:
			G.heat = 2.0
			G.heat_changed.emit(2)
		if i == 100:
			G.heat = 0.0
			G.heat_changed.emit(0)
			hud._heat_flash = 0.0
		hud.toast_t = 1.0
		await frames(1)
		for pair: Array in [["toast", "money"], ["toast", "heat"], ["money", "heat"]]:
			if hud.boxes.has(pair[0]) and hud.boxes.has(pair[1]) and (hud.boxes[pair[0]] as Rect2).intersects(hud.boxes[pair[1]]):
				hit += "%d %s on %s; " % [i, pair[0], pair[1]]
	check(hit.is_empty(), "note, money and stars keep apart in every frame: " + hit)
	check((hud.boxes.toast as Rect2).position.y > high and hud.boxes.has("money"), "and the note made room")
	hud.reset()


## Offers, the way marker and the signs over the street wait until he only rolls.
func _test_calm() -> void:
	menus.close_all()
	G.set_state("play")
	hud.reset()
	var before: Node3D = G.player
	var sk := FakeSkater.new()
	root.add_child(sk)
	G.player = sk
	hud._fight_t = 0.0
	hud.threats = []
	get_first_node_in_group("combat").threats.clear()
	hud.set_prompt("interact", "Legend Line: Spawn Statement")
	hud.hints.current = ""
	await frames(120)
	check(hud.calm == 1.0 and hud.prompt_text != "" and hud._way_goal(false) == 1.0, "rolling: offers and marker are there: %.2f" % hud.calm)
	for step: Array in [["a trick", 1, false, false], ["a grind", 2, false, false], ["a line that waits for the next trick", 0, true, false], ["a fight", 0, false, true]]:
		sk.state = step[1]
		if step[2]:
			G.combo_updated.emit("Kickflip", 100, 1)
		hud._fight_t = 5.0 if step[3] else 0.0
		await frames(20)
		check(hud.calm == 0.0 and hud.prompt_text == "" and hud._prompt_a == 0.0 and hud._way_goal(hud.in_combat()) == 0.0, "%s: all three are gone within 20 frames: %.2f %s %.2f" % [step[0], hud.calm, hud.prompt_text, hud._prompt_a])
		sk.state = 0
		hud._fight_t = 0.0
		if step[2]:
			G.combo_lost.emit()
		await frames(int(hud.CALM_AFTER * 60.0) - 10)
		check(hud.prompt_text == "", "%s: and not back at once" % step[0])
		await frames(120)
		check(hud.calm == 1.0 and hud.prompt_text != "", "%s: but once he rolls" % step[0])
	sk.state = 1
	hud.timer = 30.0
	await frames(5)
	check(hud._way_goal(false) == 1.0, "a running clock keeps the marker") # it used to be fainter; faint words over paint could not be read
	hud.timer = -1.0
	# In a fight: no map, no praise, no note of what the trick list has just said, no flow, and only what is left to do.
	hud._fight_t = 9.0
	G.mission_started.emit("m2", "Paint the Town")
	G.mission_objective.emit("Paint 3 walls  3/3\nDrop the crew  1/4", 0.0)
	hud._peak = 0
	G.combo_updated.emit("Strike x3", 30000, 2)
	G.toast.emit("STRIKE X3", "good")
	G.toast.emit("Knocked down", "bad")
	check(not hud.has_toast("STRIKE X3") and not hud.has_toast("Knocked down"), "nothing is said twice")
	G.turf_changed.emit("Razorback Yard", 0.77)
	check(hud.toast.is_empty(), "turf won is told after the fight")
	G.toast.emit("BLOCKED: GO OVER OR BEHIND", "info")
	check(hud.toast.get("text", "") == "BLOCKED: GO OVER OR BEHIND", "advice on the fight comes at once")
	hud._fresh = 0.0
	hud._row_flash.clear()
	await frames(100)
	hud._fight_t = 9.0
	hud.mission.queue_redraw()
	await frames(2)
	var small: float = (hud.boxes.card as Rect2).size.y
	check(not hud.minimap.visible and hud.callout_t == 0.0 and not hud.boxes.has("map"), "no map and no praise in a fight")
	hud._fight_t = 0.0
	G.combo_lost.emit()
	hud.mission.queue_redraw()
	await frames(60)
	check((hud.boxes.card as Rect2).size.y > small and hud.minimap.visible, "after it the whole card and the map are back")
	hud.set_prompt("", "")
	G.player = before
	sk.queue_free()
	hud.reset()
	await frames(2)


## A sign over the street never lies over anybody, and fades towards the rim of the picture.
func _test_signs() -> void:
	var Markers: GDScript = load("res://story/markers.gd")
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 2, 0)
	var ring: Node3D = Markers.side_ring("score")
	root.add_child(ring)
	ring.position = Vector3(0, 0, -14)
	await frames(2)
	var plate: Node3D = ring.get_node("logo")
	Markers.turn_sign(ring, cam.position, Vector3(0, 0, -4))
	var spot := plate.global_position
	check(Markers.room_for(cam, spot, Markers.SIGN_REACH, [] as Array[Rect2]) == 1.0, "a free sign shows")
	var at: Vector2 = cam.unproject_position(spot)
	var last := 1.0
	for off in [300, 200, 120, 60, 0]:
		var a: float = Markers.room_for(cam, spot, Markers.SIGN_REACH, [Rect2(at.x + off, at.y - 40, 60, 160)] as Array[Rect2])
		check(a <= last, "somebody walks in front, %d px away: %.2f" % [off, a])
		last = a
	check(last == 0.0, "over a person there is none")
	check(Markers.room_for(cam, spot, Markers.SIGN_REACH, [Rect2(at.x, at.y - 10, 12, 30)] as Array[Rect2]) == 1.0, "somebody small, far behind it, does not count")
	last = 1.0
	for turn in 89:
		cam.rotation.y = deg_to_rad(turn)
		cam.reset_physics_interpolation()
		await frames(1)
		var a: float = Markers.room_for(cam, spot, Markers.SIGN_REACH, [] as Array[Rect2])
		check(a <= last + 0.001 and last - a < 0.75, "turning away: it goes softly, %d degrees, %.2f after %.2f" % [turn, a, last])
		last = a
	check(last == 0.0, "and is gone at the rim: %.2f, picture %s" % [last, cam.get_viewport().get_visible_rect().size])
	for i in 30:
		plate.visible = true
		Markers.fade_sign(plate, 1.0, 1.0 / 60.0)
	check(plate.visible and (plate.get_node("word") as Label3D).modulate.a == 1.0, "a sign fades in")
	Markers.fade_sign(plate, 0.0, 1.0 / 60.0)
	check(plate.visible and (plate.get_node("word") as Label3D).modulate.a > 0.8, "and out over some frames")
	for i in 30:
		Markers.fade_sign(plate, 0.0, 1.0 / 60.0)
	check(not plate.visible, "to nothing")
	ring.free()
	cam.free()


## A score attack tells the score and the marks it is measured by, won or lost.
func _test_score_page(missions: FakeMissions) -> void:
	for pair: Array in [[71240, true], [9000, false]]:
		menus.close_all()
		G.set_state("play")
		missions.score = pair[0]
		G.collectibles["sa_The Cut"] = {"best": 88120}
		menus._on_mission_finished("score:The Cut", "Score Attack: The Cut", pair[1], 750 if pair[1] else 0)
		check(menus._pending_t == menus.RESULTS_DELAY, "the page waits its usual moment")
		menus.hold_results(1.7)
		check(menus._pending_t == 1.7, "and longer when a last shot asks for it")
		menus._pending_t = 0.0
		menus._tick_results(0.1)
		menus._guard_t = 0.0
		await frames(90)
		check(menus.page == "results" and menus.results.score == pair[0] and menus.results.steps == missions.medals_in("The Cut") and menus.results.best == 88120, "score attack page: %s" % menus.results)
		check(menus.selected_id() == ("continue_play" if pair[1] else "retry") and menus.view.rects[1].end.y < menus.view._back_rect.position.y, "its choices are on screen")
	G.collectibles.erase("sa_The Cut")
	# Every district has marks of its own, and the page shows those.
	var kinds := {}
	for district: String in G.DISTRICTS:
		menus._on_mission_finished("score:" + district, "Score Attack: " + district, true, 0)
		var real: Array = missions.medals_in(district)
		kinds[real] = true
		check(real.size() == 3 and menus._pending.steps == real, "%s shows its own marks: %s, %s" % [district, menus._pending.steps, real])
	check(kinds.size() > 1, "and they do differ")
	menus._pending = {}
	check(menus.view._mission_medals("m3", {"slammed": false, "combo": 0}) == [["CLEARED", true], ["NEVER SLAMMED", false], ["UNDER 75 SECONDS", true]], "a mission shows the medals Missions has for it")
	menus.close_all()
	G.set_state("play")


## Prompts change in the frame the hands change, whoever saw the event first; pulling the pad out pauses the ride.
func _test_device(missions: FakeMissions) -> void:
	menus.close_all()
	G.set_state("play")
	G.mission_started.emit("m1", "Homecoming")
	G.mission_objective.emit("Push   [W]  /  (Left Stick Up)", -1.0)
	await key(KEY_F9)
	await frames(3)
	var drawn := [0]
	hud.mission.draw.connect(func() -> void: drawn[0] += 1)
	for on_pad: bool in [true, false, true]:
		drawn[0] = 0
		if on_pad:
			var e := InputEventJoypadButton.new()
			e.button_index = JOY_BUTTON_X
			e.pressed = true
			root.push_input(e)
		else:
			var e := InputEventKey.new()
			e.physical_keycode = KEY_F9
			e.pressed = true
			root.push_input(e)
		await frames(1)
		check(Kit.using_pad == on_pad and drawn[0] >= 1, "the objective card redraws its keys at once for the %s (%d)" % ["pad" if on_pad else "keyboard", drawn[0]])
	# A held d-pad arm walks down a list like the stick does.
	menus.open_pause()
	menus._guard_t = 0.0
	var e := InputEventJoypadButton.new()
	e.button_index = JOY_BUTTON_DPAD_DOWN
	e.pressed = true
	root.push_input(e)
	check(menus.sel == 1, "the d-pad moves at once")
	for i in 12:
		menus._process(0.05)
	check(menus.sel >= 2, "and keeps moving while held (%d)" % menus.sel)
	menus._on_pad(0, false)
	var at: int = menus.sel
	for i in 12:
		menus._process(0.05)
	check(menus.sel == at and not Kit.using_pad and Kit.key_label("back") == "ESC", "unplugged: nothing stays held, prompts go to the keyboard")
	check(menus.page == "pause" and menus.view._note.contains("unplugged"), "and the page says so")
	menus._on_pad(0, true)
	check(Kit.using_pad and menus.view._note.contains("back"), "plugged in again: pad prompts come back")
	menus.close_all()
	G.set_state("play")
	menus._on_pad(0, false)
	check(menus.page == "pause" and G.state == "pause", "unplugging in the middle of a ride pauses it")
	# Rebinding for the pad cannot hang on a pad that is gone.
	menus._on_pad(0, true)
	menus._push("binds")
	menus.bind_pad = true
	menus._listen("ollie")
	menus._on_pad(0, false)
	check(menus.listening == "" and menus.bind_note.contains("unplugged"), "a rebind stops when its pad goes")
	menus.close_all()
	Kit.using_pad = false
	menus._pad_gone = false
	G.mission_objective.emit("", -1.0)
	# The intro has a place in the menu exactly when it exists.
	var there := ResourceLoader.exists(menus.INTRO)
	check(menus._build("title").any(func(i: Dictionary) -> bool: return i.id == "intro") == there, "WATCH INTRO is offered when there is one (%s)" % there)
	if there:
		check((load(menus.INTRO) as GDScript).get_script_method_list().any(func(m: Dictionary) -> bool: return m.name == "play"), "and it has play()")
	G.set_state("play")


## Every pair of widgets that touch, "" when none do.
func _touching(cam: Camera3D, skater: Node3D) -> String:
	var all: Dictionary = {}
	for id: String in hud.boxes:
		if (hud.boxes[id] as Rect2).size.x > 0.0:
			all[id] = hud.boxes[id]
	var feet: Vector2 = hud._screen(skater.global_position)
	var head: Vector2 = hud._screen(skater.global_position + Vector3.UP * 1.85)
	var tall := absf(feet.y - head.y)
	all["hero"] = Rect2(feet.x - tall * 0.3, minf(feet.y, head.y), tall * 0.6, tall)
	var out := ""
	var ids := all.keys()
	var screen := Rect2(Vector2.ZERO, hud.root.size)
	for i in ids.size():
		if ids[i] != "hero" and not screen.encloses(all[ids[i]]):
			out += "%s leaves the screen %s; " % [ids[i], all[ids[i]]]
		for j in range(i + 1, ids.size()):
			if (all[ids[i]] as Rect2).intersects(all[ids[j]]):
				out += "%s on %s (%s, %s); " % [ids[i], ids[j], all[ids[i]], all[ids[j]]]
	return out


## Everything on at once, largest text, three screens: nothing may touch anything.
func _test_layout(skater: FakeSkater) -> void:
	var was: Vector2i = root.size
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	cam.current = true
	G.camera = cam
	skater.position = Vector3.ZERO
	menus.set_value("text_size", 2)
	menus.set_value("subtitle_size", 2)
	hud.banner_max = 9 # everything at once: more than play ever shows
	var fighter := get_first_node_in_group("combat")
	for res: Vector2i in [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(3840, 2160)]:
		root.size = res
		for shot: Array in [["wide", Vector3(0, 2.4, 6.5)], ["close", Vector3(0.4, 2.3, 3.3)], ["grind", Vector3(-1.2, 1.9, 4.4)]]:
			cam.look_at_from_position(shot[1], Vector3(0, 1.3, -1.0) if shot[0] != "close" else Vector3(0, 2.3, -1.0))
			hud.reset()
			skater.state = 2
			skater.balance = 0.9
			skater.flow = 3
			G.special_changed.emit(1.0)
			G.hp_changed.emit(100.0, 100.0)
			G.hp_changed.emit(64.0, 100.0)
			G.heat = 5.0
			G.heat_changed.emit(5)
			G.mission_started.emit("m1", "Hostile Takeover")
			G.mission_objective.emit("Smash the loot crates in the yard  2/6\nDown gang members near the warehouse  3/8\nBank a big combo before Nova turns up  0/1", 0.4)
			G.mission_timer.emit(64.3)
			G.boss_hp.emit("Baron Voss // The Throne", 0.7)
			G.combo_updated.emit("360 Shove-It + Nosegrab + Wallride + Nose Manual + Tre Flip + 50-50 + Rail Switch + Hardflip + Kickflip + 50-50 + Rampage x4 + Board to Death + Bowled Over + 360 Shove-It", 88888, 14)
			hud.toasts.clear()
			hud.toast = {}
			G.toast.emit("BLOCKED - hit him from behind or from the air", "bad")
			G.subtitle.emit("BARON VOSS", "Unregistered skateboard detected. Dismount now and put your hands where every last drone can see them, boy.", 9.0)
			hud.hints.current = "level"
			hud.hints.age = 0.0
			await frames(45)
			var name := "%dx%d %s" % [res.x, res.y, shot[0]]
			for id: String in ["special", "key", "hp", "row3", "card", "boss", "heat", "toast", "speech", "combo", "tip", "balance"]:
				check((hud.boxes.get(id, Rect2()) as Rect2).size.x > 0.0, "%s: %s is on screen" % [name, id])
			var bad := _touching(cam, skater)
			check(bad.is_empty(), "%s, fight: %s" % [name, bad])
			# Danger from every side, one at a time: the arrow never lands on a widget.
			for i in 16:
				var from := Vector2.from_angle(TAU * i / 16.0) * 40.0
				fighter.threats.assign([{"pos": Vector3(from.x, 0, from.y), "urgency": 1.0}])
				await frames(2)
				bad = _touching(cam, skater)
				check(bad.is_empty(), "%s, threat %d: %s" % [name, i, bad])
			check(hud.boxes.has("threat1"), name + ": the arrow is on screen")
			fighter.threats.clear()
			await frames(2)
			# The score holds its place wherever he goes.
			var at: float = hud.combo.bounds.get_center().x
			skater.position = Vector3(0, 6, -20)
			await frames(20)
			check(absf(hud.combo.bounds.get_center().x - at) < 0.5, name + ": the score never moves")
			# Wherever the camera has him behind the score, the score turns to glass.
			var mid: Vector2 = hud.combo.bounds.get_center()
			skater.position = cam.project_position(mid, 9.0) - Vector3.UP * 0.9
			await frames(30)
			check(hud.combo.self_modulate.a < 0.5 or not hud._behind(hud.combo.bounds), name + ": the score is glass over him")
			check(hud._behind(hud.combo.bounds), name + ": and the test had him there")
			skater.position = Vector3.ZERO
			await frames(30)
			check(hud.combo.self_modulate.a == 1.0, name + ": and solid again")
			G.combo_lost.emit()
			await frames(6)
			bad = _touching(cam, skater)
			check(bad.is_empty(), "%s, combo lost: %s" % [name, bad])
			# Free skating: money, waypoint and the banked score.
			G.boss_hp.emit("", -1.0)
			hud._fight_t = 0.0
			hud.hints.current = "skitch"
			G.waypoint_changed.emit(true, Vector3(2, 0, -60))
			G.add_money(1234567)
			hud._peak = 0
			G.combo_updated.emit("360 Shove-It + Nosegrab + Wallride + Nose Manual + Tre Flip", 88888, 14)
			await frames(20)
			check((hud.boxes.get("callout", Rect2()) as Rect2).size.x > 0.0 and hud.boxes.has("map") and hud.boxes.has("tip"), name + ": praise, tip and map are on screen")
			bad = _touching(cam, skater)
			check(bad.is_empty(), "%s, praise: %s" % [name, bad])
			G.combo_banked.emit(1234567, "")
			await frames(50)
			bad = _touching(cam, skater)
			check(hud.boxes.has("money") and hud.boxes.has("waypoint"), name + ": money and waypoint are on screen")
			check(bad.is_empty(), "%s, free: %s" % [name, bad])
			G.add_money(-1234567)
			await create_timer(1.0).timeout
			hud.minimap.district_t = 3.0
			hud.minimap.district = "Razorback Yard"
			await frames(20)
			bad = _touching(cam, skater)
			check(bad.is_empty(), "%s, district: %s" % [name, bad])
	# He is aiming: the marker gives way to the enemy he has locked.
	var enemy := Node3D.new()
	root.add_child(enemy)
	enemy.position = Vector3(2, 0, -50)
	fighter.aim_target = enemy
	await frames(40)
	check(hud.boxes.has("reticle") and not hud.boxes.has("waypoint"), "the waypoint yields to the reticle")
	fighter.aim_target = null
	await frames(40)
	check(hud.boxes.has("waypoint") and not hud.boxes.has("reticle"), "and comes back")
	enemy.free()
	# Speech: two rows at most, every word shown once.
	var said := "Unregistered skateboard detected. Dismount now and put your hands where every last drone can see them, boy. That is your only warning tonight."
	G.subtitle.emit("NOVA", said, 9.0)
	var words := ""
	for page: Array in hud._sub_pages:
		check(page.size() <= hud.SPEECH_LINES, "a page of speech is two rows")
		words += " ".join(page) + " "
	check(hud._sub_pages.size() >= 2 and words.strip_edges() == said, "pages carry the whole line: %s" % words)
	# An offer waits until the line is banked.
	hud.hints.current = ""
	hud._manual_prompt = ["interact", "Replay: Fresh Grip"]
	skater.state = 0
	await frames(100)
	check(not hud._context_prompt().is_empty(), "an offer shows while free")
	G.combo_updated.emit("Kickflip", 100, 1)
	await frames(2)
	check(hud._context_prompt().is_empty(), "an offer waits while a combo is live")
	G.combo_lost.emit()
	hud._manual_prompt = []
	menus.set_value("text_size", 0)
	menus.set_value("subtitle_size", 0)
	hud.banner_max = 2
	root.size = was
	skater.state = 0
	skater.position = Vector3.ZERO
	hud.reset()
	G.camera = null
	cam.free()


## A fight leaves two tricks on screen, a trick that has been read goes, Voss speaks in one line under his bar and his words
## go when his voice does. The compact HUD keeps one trick and a smaller map.
## In a brawl one voice at a time; the three bars read the same riding and fighting.
func _test_one_voice() -> void:
	menus.close_all()
	G.set_state("play")
	hud.reset()
	var combat := get_first_node_in_group("combat")
	G.hp = G.max_hp
	G.hp_changed.emit(G.max_hp, G.max_hp)
	hud._fight_t = 0.0
	await frames(30)
	check(hud.boxes.has("hp") and hud.boxes.has("special"), "health stands there riding, full or not")
	var man := Node3D.new()
	root.add_child(man)
	combat.threats.append({"pos": Vector3(0, 0, -5), "urgency": 0.5})
	await frames(2)
	G.subtitle.emit("DELLA", "Behind you.", 3.0)
	check(hud._sub_strip, "speech in a brawl is one small line")
	hud.push_toast("BRUTE DOWN", "good")
	await frames(2)
	check(hud.toast.is_empty(), "news waits while somebody talks in a brawl: %s" % hud.toast)
	hud.push_toast("Stumble: hit the wall", "bad")
	check(str(hud.toast.get("text", "")) == "Stumble: hit the wall", "a warning does not")
	combat.threats.clear()
	man.free()
	hud.reset()


## The film bot plays two minutes and more with every word written down (tests/play_overlap.gd): none on another.
func _test_overlap() -> void:
	var out: Array = []
	OS.set_environment("SECS", "8")
	OS.execute(OS.get_executable_path(), ["--headless", "--fixed-fps", "120", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/play_overlap.gd"], out, true)
	OS.unset_environment("SECS")
	var said := str(out[0]) if not out.is_empty() else ""
	var found := Array(said.split("\n")).filter(func(l: String) -> bool: return l.begins_with("OVERLAP ") or l.begins_with("LOOKED"))
	check(said.contains("OVERLAP none") and not said.contains("SCRIPT ERROR"), "no two words on the screen lie on each other over the bot's run:\n%s" % "\n".join(PackedStringArray(found)))


func _test_fight_calm() -> void:
	menus.close_all()
	G.set_state("play")
	hud.reset()
	hud._fight_t = 0.0
	hud.threats = []
	get_first_node_in_group("combat").threats.clear()
	var c: Control = hud.combo
	c.mode = "idle"
	G.combo_updated.emit("Kickflip", 100, 1)
	G.combo_updated.emit("Kickflip + Indy", 200, 2)
	G.combo_updated.emit("Kickflip + Indy + Manual", 300, 3)
	await frames(30)
	check(c.row_alpha(0) == 1.0 and c.row_alpha(2) == 1.0, "three fresh tricks are listed: %s" % [c._ages])
	hud._fight_t = 9.0
	await frames(45)
	check(c.row_alpha(0) == 0.0 and c.row_alpha(1) == 0.0 and c._big_size() == 66, "no trick rows in a fight, the small score alone: %s" % c._room)
	G.combo_banked.emit(900, "")
	await frames(20)
	check(c.bounds.size.x > 0.0 and c.bounds.size.y < 90.0, "and no bank plate, only the number and its word: %s" % c.bounds)
	G.combo_updated.emit("Kickflip", 100, 1)
	G.combo_updated.emit("Kickflip + Indy", 200, 2)
	G.combo_updated.emit("Kickflip + Indy + Manual", 300, 3)
	hud._fight_t = 0.0
	await frames(60)
	await create_timer(2.0).timeout
	check(c.row_alpha(0) == 1.0 and c.row_alpha(1) == 0.0, "the newest stays, the others have been read: %s" % [c._ages])
	G.combo_banked.emit(900, "")
	check(c._sum == "300 × 3", "the bank says what it was made of: %s" % c._sum)
	await frames(20)
	check(c.zone().encloses(c.bounds), "inside its corner: %s of %s" % [c.bounds, c.zone()])
	check(c.bounds.size.x <= c.list_width() + 40.0, "the bank plate is no wider than the trick list: %s" % c.bounds)
	c.mode = "idle"
	G.combo_updated.emit("Kickflip + Indy", 200, 2)
	c._ages[1] = c.OLD_TIME + 0.1
	c._snap = 1.0
	check(c.row_ink(1) < 0.4, "a row on its way out is faint, never a full second line: %.2f" % c.row_ink(1))
	c.mode = "idle"
	var line: Dictionary = hud.parse_objective("", "Legend Line: Spawn Statement  grind 20/20 m  points 0/1  score 9100/8500  Best 6,240, gold needs 2,260 more")
	var run: Dictionary = line.rows[-1]
	check(run.text == "This run" and run.count == "9,100 / 8,500" and not run.done, "a running score is named and never ticked: %s" % run)
	check(line.note == "Best 6,240  ·  Gold at 8,500", "best and target by name: " + str(line.note))
	G.subtitle.emit("DELLA", "Three couplings feed the shield. Grind them. Red lane: get out of it.", 5.0)
	check(not hud._sub_strip, "speech has its own plate as long as nobody has a bar")
	G.boss_hp.emit("Baron Voss  //  The Throne", 0.7)
	check(hud._sub_strip and hud._sub_pages.all(func(p: Array) -> bool: return p.size() == 1), "and goes on in the strip when his bar comes up")
	check(hud._sub_pages.map(func(p: Array) -> String: return p[0]) == ["Three couplings feed the shield. Grind them.", "Red lane: get out of it."], "whole sentences to a line: %s" % [hud._sub_pages])
	G.subtitle.emit("VOSS", "I bought this city. I kept the receipt.", 4.8)
	await frames(20)
	var strip: Rect2 = hud.boxes.speech
	check(strip.position.y >= (hud.boxes.boss as Rect2).end.y and strip.end.y < 150.0 and hud._sub_pages.size() == 1, "one line under his bar: %s" % strip)
	hud.toasts.clear()
	hud.toast = {}
	G.toast.emit("ONE MORE: THE OTHER RAMP", "good")
	await frames(20)
	var task: Rect2 = hud.boxes.toast
	var talk: Rect2 = hud.boxes.speech
	var bar_end: float = (hud.boxes.boss as Rect2).end.y
	check(absf(task.get_center().x - hud.feed.size.x * 0.5) < 2.0 and task.position.y >= bar_end + 8.0, "the task of the boss fight stands in the middle under his bar: %s" % task)
	check(talk.position.y >= task.end.y and talk.position.y >= bar_end + 8.0, "and his words hang below it: %s" % talk)
	hud.toast = {}
	G.subtitle.emit("BARON VOSS", "Unregistered skateboard detected. Dismount now and put your hands where every last drone can see them, boy.", 9.0)
	check(hud._sub_pages.all(func(p: Array) -> bool: return p.size() == 1), "a long speech is cut into single lines")
	var sfx := root.get_node_or_null(^"Sfx")
	check(sfx != null, "the mixer is there")
	(sfx.get("_lines_waiting") as Array).clear() # nobody else has anything to say here
	sfx.set("_voice_left", 0.0)
	G.subtitle.emit("VOSS", "Go.", 4.0)
	sfx.set("_shout_left", 0.6)
	await frames(20)
	check(hud.sub_time > 2.0, "the words stay while he speaks: %.2f" % hud.sub_time)
	sfx.set("_shout_left", 0.0)
	await create_timer(0.6).timeout
	check(hud.sub_time <= 0.0, "and are gone half a second after him: %.2f (voice %.2f, shout %.2f, waiting %s)" % [hud.sub_time, sfx.get("_voice_left"), sfx.get("_shout_left"), sfx.get("_lines_waiting")])
	G.boss_hp.emit("", -1.0)
	hud._fight_t = 0.0
	menus.set_value("hud_compact", 1)
	G.combo_updated.emit("Kickflip + Indy", 200, 2)
	await frames(60)
	check(c.row_alpha(0) == 1.0 and c.row_alpha(1) == 0.0 and c._big_size() == 66, "compact: one trick, the small score")
	G.combo_lost.emit()
	await create_timer(1.2).timeout
	check((hud.boxes.map as Rect2).size.x < hud.MAP_SIZE * 0.75 and hud.root.get_rect().encloses(hud.boxes.map), "and a smaller map: %s" % hud.boxes.map)
	menus.set_value("hud_compact", 0)
	hud.reset()
	await frames(2)


## Every page: something recommended and chosen, a way back on screen, and hints that follow the hands.
func _test_every_page(missions: FakeMissions) -> void:
	menus.close_all()
	G.set_state("play")
	menus.results = {"id": "m1", "title": "Homecoming", "success": true, "reward": 100, "combo": 0, "slammed": false}
	missions.lock_third = true
	menus.set_value("text_size", 0)
	for text in [0, 2]:
		menus.set_value("text_size", text)
		for page: String in ["title", "confirm_new", "setup", "confirm_quit", "confirm_title", "binds", "pause", "settings", "howto", "tricks", "map", "mission", "shop", "style", "photo", "results", "down"]:
			menus.close_all()
			menus.shop_tab = int(page == "style")
			menus.howto_tab = int(page == "tricks")
			page = {"style": "shop", "tricks": "howto"}.get(page, page)
			if page in ["mission", "binds"]:
				menus._open("map" if page == "mission" else "settings")
				menus.map_pick = menus.mission_rows[1] if page == "mission" else {}
				menus._push(page)
			else:
				menus._open(page)
			menus._guard_t = 0.0
			await frames(100)
			var name := "%s at text %d" % [page, text]
			var picks: Array = menus.items.filter(func(i: Dictionary) -> bool: return i.get("recommended", false))
			if page in ["settings", "binds"]:
				check(page == "binds" or menus.suggested(menus.selected_id()) != null, name + ": the row says what we recommend")
			else:
				check(picks.size() >= 1 and menus.items[menus.sel].get("recommended", false), name + ": the recommended choice is chosen")
			check(menus.view._back_rect.size.x > 0.0, name + ": the way back is on screen")
			var screen := Rect2(Vector2.ZERO, menus.view.size)
			for i in menus.view.rects.size():
				var r: Rect2 = menus.view.rects[i]
				check(r.size.x <= 0.0 or screen.encloses(r) and not r.intersects(menus.view._back_rect), "%s: row %d is on screen and clear of the hints %s" % [name, i, r])
			for on_pad: bool in [true, false]:
				if on_pad:
					var e := InputEventJoypadMotion.new()
					e.axis = JOY_AXIS_RIGHT_X
					e.axis_value = 0.9
					root.push_input(e)
				else:
					await key(KEY_F9)
				await frames(2)
				var way: String = Kit.key_label("back")
				check(Kit.using_pad == on_pad and way != "" and (way == "ESC") == not on_pad, "%s: hints follow the %s: %s" % [name, "pad" if on_pad else "keyboard", way])
	menus.shop_tab = 0
	menus.set_value("text_size", 0)
	# Settings: the panel has a sentence for every row.
	for tab: String in menus.SETTINGS:
		for s: Array in menus.SETTINGS[tab]:
			check(menus.ABOUT.has(s[0]), "%s is explained" % s[0])
			check(s[2] == "button" or menus.suggested(s[0]) != null, "%s has a recommended value" % s[0])
	# A locked mission: card in the list, and one press to the mission that opens it.
	menus.close_all()
	menus.map_tab = 0
	menus._open("map")
	var at := 0
	for i in menus.items.size():
		if menus.items[i].id == "mission:m3":
			at = i
	menus.sel = at
	check(at > 0 and menus.unlocked_by(menus.items[at].row) == "Redecorate" and menus.steps_to(menus.items[at].row) == 1, "locked row knows what opens it and how far off it is")
	await frames(30)
	menus.activate()
	for i in 6:
		check(menus.view.shown(menus.view._ui) == 1.0 and menus.view._map_a == 1.0, "a mission opens beside the map: map and header never dim, frame %d" % i)
		await frames(1)
	check(menus.selected_id() == "go_next", "locked: the open mission is suggested")
	menus.activate()
	check(menus.page == "mission" and menus.map_pick.id == "m2" and menus.selected_id() == "start", "and one press shows it")
	menus.back()
	check(menus.page == "map", "back returns to the list")
	# Pointing at a pin shows its card.
	await frames(3)
	var pin: Vector2 = menus.view.map.global_position + menus.view.map.to_map(Vector2(-120, 60))
	var move := InputEventMouseMotion.new()
	move.position = pin
	move.relative = Vector2(5, 0)
	root.push_input(move, true)
	check(menus.selected_id() == "mission:m3", "pointing at a pin chooses its row: %s" % menus.selected_id())
	missions.lock_third = false
	# Page changes are one short crossfade (wave 7; hard cuts read as jumps): the two share a few frames, never both readable,
	# and the picture is never without a page. The bar is on its row before the page can be seen and does not travel.
	var view: Control = menus.view
	view.set_process(false)
	for way: Array in [["pause", "map"], ["map", "pause"], ["pause", "shop"], ["pause", "settings"]]:
		menus.close_all()
		menus._open(way[0])
		for i in 40:
			view._process(1.0 / 60.0)
		view.pressed(menus.sel)
		menus._open(way[1])
		var both := 0.0
		var dark := 0
		var shared := 0
		var half := 0
		var ran := ""
		for i in 15:
			view._process(1.0 / 60.0)
			var old: float = view.shown(view._ghost)
			var now: float = view.shown(view._ui)
			view._draw_page()
			if now > 0.0 and way[1] != "shop" and (not view._hl_set or view._hl != view.rects[menus.sel]):
				ran += "%d " % i
			both = maxf(both, minf(old, now))
			dark += int(maxf(old, now) < 0.3)
			shared += int(minf(old, now) > 0.0)
			half += int(now < 0.5)
		check(ran.is_empty(), "%s to %s: the bar stands on its row from the first frame: %s" % [way[0], way[1], ran])
		check(both == 0.0 and shared == 0, "%s to %s: never two pages at once (%.2f, %d frames shared)" % [way[0], way[1], both, shared])
		check(dark <= 1 and half <= 6, "%s to %s: dark for %d frames, readable after %d" % [way[0], way[1], dark, half])
		check(view.shown(view._ui) == 1.0 and view._row_in(menus.items.size() - 1) == 1.0, "%s to %s: settled within a quarter of a second" % [way[0], way[1]])
	# The logo is one thing on both title pages: it glides up and back, never twice on screen, never dimmer.
	menus.close_all()
	menus._open("title_press")
	for i in 30:
		view._process(1.0 / 60.0)
		check(view._ui.position.x == 0.0, "the page after the film stands still, frame %d" % i)
	check(view._mark_k == 0.0 and view._mark_a == 1.0, "the logo starts where the intro leaves it")
	menus._open("title")
	var last := 0.0
	for i in 20:
		view._process(1.0 / 60.0)
		check(view._mark_a == 1.0 and view._mark_k >= last, "it glides up in one piece, frame %d" % i)
		last = view._mark_k
	check(last > 0.99, "and has arrived within a third of a second (%.2f)" % last)
	menus._push("settings")
	for i in 7: # as long as its page takes to go: 90 ms
		view._process(1.0 / 60.0)
	check(view._mark_a == 0.0, "and leaves with the title page")
	view.set_process(true)
	menus.close_all()
	G.set_state("play")
	await frames(20)
