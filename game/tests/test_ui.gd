extends SceneTree
## Headless UI checks: every menu opens and closes by ui actions, focus holds, settings write, signals reach widgets.

var G: Node
var hud: CanvasLayer
var menus: CanvasLayer
var fails := 0
var checks := 0
var emitted: Array[String] = []


class FakeMissions extends Node:
	var started := ""
	var retried := false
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
	check("start_game:true" in emitted and menus.page == "", "new game emits start_game(true)")
	G.set_state("play")
	await create_timer(1.8).timeout
	check(menus.page == "first" and G.state == "pause" and menus.selected_id() == "next", "first time card opens after a new game")
	await press("ui_accept")
	check(menus.first_step == 1, "card steps forward")
	await press("ui_cancel")
	check(menus.first_step == 0, "card steps back")
	await press("ui_accept")
	await press("ui_accept")
	await press("ui_accept")
	check(menus.page == "" and G.state == "play", "card finishes into play")
	menus._start(true)
	G.set_state("play")
	await create_timer(1.8).timeout
	await pick("skip")
	check(menus.page == "" and G.state == "play", "card can be skipped")

	# Title with save: continue preselected, new game confirms.
	menus.has_save_override = 1
	menus.show_title()
	await press("ui_accept")
	check(menus.selected_id() == "continue", "CONTINUE preselected with a save")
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
	for key: String in ["music", "sfx", "voice", "shake", "sensitivity", "camera_distance"]:
		await goto(key)
		var before: float = G.settings.get(key, 1.0)
		await press("ui_left")
		var down: float = G.settings.get(key)
		await press("ui_right")
		var up: float = G.settings.get(key)
		check(down < before or up > down, "slider writes " + key)
	for key: String in ["invert_y", "subtitles", "fullscreen", "vsync"]:
		await goto(key)
		var before: bool = G.settings.get(key)
		await press("ui_accept")
		check(bool(G.settings.get(key)) != before, "toggle writes " + key)
		await press("ui_right")
		check(bool(G.settings.get(key)) == before, "toggle restores " + key)
	await goto("quality")
	var q: int = int(G.settings.quality)
	await press("ui_left")
	check(int(G.settings.quality) == posmod(q - 1, 3), "quality writes")
	await press("ui_right")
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
	check("quit_title" in emitted and menus.page == "title_press" and G.state == "title", "quit to title")

	# Results and slammed.
	menus.close_all()
	G.set_state("play")
	G.mission_started.emit("m2", "Redecorate")
	G.combo_banked.emit(12000, "Kickflip")
	G.mission_finished.emit("m2", "Redecorate", true, 900)
	await create_timer(1.1).timeout
	check(menus.page == "results" and G.state == "pause" and menus.selected_id() == "continue_play", "results open on success")
	check(menus.results.combo == 12000, "results carry the best combo")
	await press("ui_cancel")
	check(menus.page == "" and G.state == "play", "results close")
	G.mission_finished.emit("m2", "Redecorate", false, 0)
	await create_timer(1.1).timeout
	check(menus.selected_id() == "retry", "retry preselected on failure")
	await press("ui_accept")
	check(missions.retried, "retry calls the mission")
	emitted.clear()
	G.mission_finished.emit("m2", "Redecorate", false, 0)
	menus.show_down()
	await create_timer(1.1).timeout
	check(menus.page == "down" and menus.selected_id() == "get_up", "slammed holds while results wait")
	await press("pause")
	focus_ok("down")
	menus.open_pause()
	check(menus.page == "down", "pause cannot replace slammed")
	await press("ui_accept")
	check("restart" in emitted and menus.page == "results", "get up emits restart, then shows results")
	await press("ui_cancel")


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
	check(hud.sub_time == 0.0, "a shown subtitle goes when the combo takes the slot")
	G.subtitle.emit("VOSS", "Cut him off!", 2.0)
	await frames(4)
	check(hud.sub_time == 2.0, "a new line waits for the slot")
	hud.combo.mode = "idle"
	await frames(4)
	check(hud.sub_time < 2.0 and hud.sub_time > 0.0, "then it plays")
	G.mission_started.emit("m1", "Homecoming")
	G.mission_objective.emit("Push", 0.5)
	G.mission_timer.emit(42.0)
	check(hud.mission_title == "Homecoming" and hud.objective == "Push" and hud.objective_progress == 0.5 and hud.timer == 42.0, "mission start, objective, timer")
	G.boss_hp.emit("Baron Voss", 0.6)
	check(hud.boss_frac == 0.6 and hud.boss_title == "Baron Voss", "boss_hp")
	G.boss_hp.emit("", -1.0)
	check(hud.boss_frac < 0.0, "boss hidden")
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
	G.special_changed.emit(1.0)
	await create_timer(3.4).timeout
	check(hud._ready_t >= hud.READY_TEXT_TIME, "overclock text gives way to the pip")
	G.boss_hp.emit("Baron Voss", 0.5)
	await create_timer(0.6).timeout
	check(hud.in_combat() and hud._hp_a == 1.0 and hud._cash_a == 0.0, "boss fight shows HP and drops idle money")
	G.add_money(5)
	await create_timer(0.6).timeout
	check(hud._cash_a == 1.0, "money returns when it changes")
	G.boss_hp.emit("", -1.0)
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
