class_name Menus
extends CanvasLayer
## Title, pause, map, shop, settings, how to play, results, slammed and loading.
## One selection index drives keyboard, mouse and gamepad, so focus cannot be lost.

signal start_game(new_game: bool)
signal resume
signal restart
signal quit_title

const Kit := preload("res://ui/ui_kit.gd")
const View := preload("res://ui/menu_view.gd")
const Loader := preload("res://ui/loader.gd")
const Stage := preload("res://ui/title_stage.gd")
const Photo := preload("res://ui/photo_mode.gd")
const FIRST_DELAY := 1.3 ## after a new game starts, so the first mission is already posted
const FIRST_STEPS := 3
const QUALITY: PackedStringArray = ["LOW", "MEDIUM", "HIGH"]
## Shown when the Missions node is absent: the shop stays readable but cannot sell.
const UPGRADES: Array[Dictionary] = [
	{"id": "pop", "name": "Pop Deck", "desc": "Higher ollies.", "max": 5},
	{"id": "speed", "name": "Hot Bearings", "desc": "Faster top speed.", "max": 5},
	{"id": "balance", "name": "Gyro Trucks", "desc": "Easier grinds and manuals.", "max": 5},
	{"id": "armor", "name": "Ballistic Techwear", "desc": "Take less damage.", "max": 5},
	{"id": "blaster", "name": "Coin Blaster", "desc": "Harder hitting coins.", "max": 5},
	{"id": "overclock", "name": "Overclock Core", "desc": "Longer Overclock.", "max": 5},
]
const RESULTS_DELAY := 0.8
const BIG_COMBO := 10000

var page := "" ## "" when closed
var items: Array[Dictionary] = [] ## {id, label, kind, enabled, ...}
var sel := 0
var stack: Array[Dictionary] = [] ## {page, sel}
var results: Dictionary = {}
var shop_rows: Array[Dictionary] = []
var tint_rows: Array[Dictionary] = [] ## {index, color, unlocked, current}
var mission_rows: Array = []
var map_pick: Dictionary = {}
var has_save_override := -1 ## tests: -1 reads the disk, 0 or 1 forces

var view: Control = View.new()
var loader: Control = Loader.new()
var stage: Node3D = Stage.new()
var photo: Node = Photo.new()
var map_tab := 0
var map_tabs: PackedStringArray = ["MISSIONS"]
var first_step := 0
var _first_wait := -1.0
var _capturing := false

var _queued_results: Dictionary = {}
var _run := {"slammed": false, "combo": 0}
var _axis_dir := Vector2i.ZERO
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _repeat_t := 0.0


func _ready() -> void:
	layer = 10
	add_to_group("menus")
	process_mode = Node.PROCESS_MODE_ALWAYS
	view.menus = self
	view.visible = false
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(stage)
	add_child(photo)
	loader.visible = false
	add_child(loader)
	loader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	G.game_state_changed.connect(_on_state)
	G.mission_started.connect(func(_id: String, _title: String) -> void: _run = {"slammed": false, "combo": 0})
	G.combo_banked.connect(func(total: int, _line: String) -> void: _run.combo = maxi(_run.combo, total))
	G.player_down.connect(func() -> void: _run.slammed = true)
	G.mission_finished.connect(_on_mission_finished)
	for key: String in ["fullscreen", "vsync"]:
		if not G.settings.has(key):
			G.settings[key] = key == "vsync"
	if not G.settings.has("camera_distance"):
		G.settings["camera_distance"] = 1.0
	_apply_video()


# ---------------------------------------------------------------- public API

func is_open() -> bool:
	return page != ""


func show_title() -> void:
	if page in ["title_press", "title"]:
		return
	stack.clear()
	_queued_results = {}
	_first_wait = -1.0
	_open("title_press")
	stage.start()


func open_pause() -> void:
	if page != "" or _loading_blocks():
		return
	stack.clear()
	_open("pause")
	_set_state("pause")


func open_shop() -> void:
	if page == "shop":
		return
	if page != "":
		_push("shop")
	else:
		stack.clear()
		_open("shop")
	_set_state("shop")


func open_map() -> void:
	if page != "" or _loading_blocks():
		return
	stack.clear()
	_open("map")
	_set_state("pause")


## The SLAMMED page.
func show_down() -> void:
	stack.clear()
	_open("down")


## data: {id, title, success, reward, slammed?, combo?}
func show_results(data: Dictionary) -> void:
	results = data.duplicate()
	results["slammed"] = data.get("slammed", _run.slammed)
	results["combo"] = data.get("combo", _run.combo)
	stack.clear()
	_open("results")
	_set_state("pause")


## progress >= 1 fades the screen out.
func show_loading(progress: float, tip: String) -> void:
	loader.show_progress(progress, tip)


func hide_loading() -> void:
	loader.show_progress(1.0, "")


func close_all() -> void:
	stage.stop()
	if photo.active():
		photo.exit()
	if page != "":
		Input.mouse_mode = _mouse_before
	stack.clear()
	page = ""
	items = []
	sel = 0
	view.visible = false


func has_save() -> bool:
	if has_save_override >= 0:
		return has_save_override == 1
	return FileAccess.file_exists(G.SAVE_PATH)


# ---------------------------------------------------------------- pages

func _loading_blocks() -> bool:
	return loader.visible and loader.target < 1.0


func _open(id: String, select: int = -1) -> void:
	if page == "":
		_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	page = id
	items = _build(id)
	if select < 0:
		select = _default_sel()
	sel = clampi(select, 0, maxi(0, items.size() - 1))
	_fix_sel()
	view.visible = true
	view.opened()


func _push(id: String) -> void:
	stack.append({"page": page, "sel": sel})
	_open(id)


func _pop() -> void:
	if stack.is_empty():
		return
	var prev: Dictionary = stack.pop_back()
	_open(prev.page, prev.sel)
	if page == "pause":
		_set_state("pause")


func refresh() -> void:
	if page == "":
		return
	var keep := selected_id()
	items = _build(page)
	for i in items.size():
		if items[i].id == keep:
			sel = i
	sel = clampi(sel, 0, maxi(0, items.size() - 1))
	_fix_sel()


func selected_id() -> String:
	return items[sel].id if sel >= 0 and sel < items.size() else ""


func _fix_sel() -> void:
	if items.is_empty() or items[sel].get("enabled", true):
		return
	for i in items.size():
		if items[i].get("enabled", true):
			sel = i
			return


func _item(id: String, label: String, extra: Dictionary = {}) -> Dictionary:
	var d := {"id": id, "label": label, "kind": "button", "enabled": true}
	d.merge(extra, true)
	return d


func _build(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match id:
		"title_press":
			out.append(_item("press", "PRESS ANY KEY"))
		"title":
			if has_save():
				out.append(_item("continue", "CONTINUE"))
			out.append(_item("new", "NEW GAME"))
			out.append(_item("settings", "SETTINGS"))
			out.append(_item("howto", "HOW TO PLAY"))
			out.append(_item("quit", "QUIT"))
		"confirm_new":
			out.append(_item("keep", "KEEP MY SAVE", {"recommended": true}))
			out.append(_item("erase", "ERASE AND START OVER"))
		"pause":
			out.append(_item("resume", "RESUME", {"recommended": true}))
			out.append(_item("map", "MAP & MISSIONS"))
			out.append(_item("shop", "SHOP"))
			out.append(_item("howto", "TRICK LIST"))
			out.append(_item("photo", "PHOTO MODE"))
			out.append(_item("settings", "SETTINGS"))
			out.append(_item("restart", "RESTART FROM LAST SPOT"))
			out.append(_item("quit_title", "QUIT TO TITLE"))
		"settings":
			for s: Array in [["music", "MUSIC", "slider", 0.0, 1.0, 0.1], ["sfx", "SOUND FX", "slider", 0.0, 1.0, 0.1], ["voice", "VOICE", "slider", 0.0, 1.0, 0.1], ["shake", "CAMERA SHAKE", "slider", 0.0, 1.0, 0.1], ["sensitivity", "CAMERA SENSITIVITY", "slider", 0.2, 2.0, 0.1], ["camera_distance", "CAMERA DISTANCE", "slider", 0.8, 1.3, 0.05]]:
				out.append(_item(s[0], s[1], {"kind": s[2], "min": s[3], "max": s[4], "step": s[5]}))
			out.append(_item("invert_y", "INVERT CAMERA Y", {"kind": "toggle"}))
			out.append(_item("quality", "QUALITY", {"kind": "choice"}))
			out.append(_item("subtitles", "SUBTITLES", {"kind": "toggle"}))
			out.append(_item("fullscreen", "FULLSCREEN", {"kind": "toggle"}))
			out.append(_item("vsync", "VSYNC", {"kind": "toggle"}))
			out.append(_item("back", "BACK"))
		"howto":
			out.append(_item("back", "GOT IT", {"recommended": true}))
		"map":
			_read_map()
			if stack.is_empty() and page == "map" and items.is_empty():
				view.map.reset_view()
			for row: Dictionary in mission_rows:
				out.append(_item("mission:" + str(row.id), str(row.title), {"kind": "mission", "row": row}))
			out.append(_item("clear_waypoint", "CLEAR WAYPOINT"))
			out.append(_item("back", "BACK"))
		"first":
			out.append(_item("next", "LET'S SKATE" if first_step == FIRST_STEPS - 1 else "NEXT", {"recommended": true}))
			out.append(_item("skip", "SKIP"))
		"photo":
			out.append(_item("capture", "SAVE PHOTO"))
		"mission":
			if map_tab == 0 and map_pick.get("unlocked", true):
				out.append(_item("start", "REPLAY MISSION" if map_pick.get("done", false) else "START MISSION", {"recommended": true}))
			out.append(_item("waypoint", "SET WAYPOINT"))
			out.append(_item("back", "CANCEL"))
		"shop":
			_read_shop()
			var best := _recommended_upgrade()
			for row in shop_rows:
				out.append(_item("buy:" + str(row.id), str(row.name), {"kind": "upgrade", "row": row, "recommended": row.id == best}))
			_read_tints()
			for row in tint_rows:
				out.append(_item("tint:%d" % row.index, "", {"kind": "tint", "row": row}))
			out.append(_item("back", "BACK"))
		"results":
			var ok: bool = results.get("success", false)
			if ok:
				out.append(_item("continue_play", "CONTINUE", {"recommended": true}))
				out.append(_item("retry", "RETRY"))
			else:
				out.append(_item("retry", "RETRY", {"recommended": true}))
				out.append(_item("continue_play", "CONTINUE"))
		"down":
			out.append(_item("get_up", "GET BACK UP", {"recommended": true}))
			out.append(_item("quit_title", "QUIT TO TITLE"))
	return out


func _default_sel() -> int:
	if page == "shop":
		for i in items.size():
			if items[i].get("recommended", false):
				return i
	if page == "map":
		for i in items.size():
			var row: Dictionary = items[i].get("row", {})
			if not row.is_empty() and row.get("unlocked", true) and not row.get("done", false):
				return i
	return 0


## Rows for the current map tab, all in one shape: id, title, blurb, pos, reward, done, unlocked, note.
func _read_map() -> void:
	var m := _missions()
	map_tabs = PackedStringArray(["MISSIONS"])
	if m and m.has_method("list_jobs"):
		map_tabs.append("JOBS")
	if m and m.has_method("legend_lines"):
		map_tabs.append("LINES")
	map_tab = clampi(map_tab, 0, map_tabs.size() - 1)
	var src: Array = []
	match map_tabs[map_tab]:
		"MISSIONS": src = m.call("list") if m and m.has_method("list") else []
		"JOBS": src = m.call("list_jobs")
		"LINES": src = m.call("legend_lines")
	mission_rows = []
	for i in src.size():
		if not src[i] is Dictionary:
			continue
		var row: Dictionary = (src[i] as Dictionary).duplicate()
		row["id"] = str(row.get("id", i))
		row["title"] = str(row.get("title", row.get("name", "Untitled")))
		row["blurb"] = str(row.get("blurb", row.get("desc", row.get("district", ""))))
		row["unlocked"] = row.get("unlocked", not row.get("locked", false))
		row["done"] = row.get("done", row.get("completed", false))
		mission_rows.append(row)


## Reputation as {level, title, progress} when Missions offers it, else empty.
func reputation() -> Dictionary:
	var m := _missions()
	if m == null or not m.has_method("reputation"):
		return {}
	var v: Variant = m.call("reputation")
	if v is Dictionary:
		var d: Dictionary = v
		var progress: float = d.get("progress", -1.0)
		var next: float = d.get("next", 0.0)
		if progress < 0.0 and next > 0.0:
			progress = float(d.get("xp", d.get("points", 0.0))) / next
		return {"level": int(d.get("level", 0)), "title": str(d.get("title", d.get("name", ""))), "progress": progress}
	if v is int or v is float:
		return {"level": int(v), "title": "", "progress": -1.0}
	return {}


func set_tab(i: int) -> void:
	if page != "map" or map_tabs.size() < 2:
		return
	view.map.reset_view()
	map_tab = posmod(i, map_tabs.size())
	_sfx("ui_move")
	_open("map")


func _missions() -> Node:
	return get_tree().get_first_node_in_group("missions")


func _read_shop() -> void:
	var m := _missions()
	var src: Array = m.call("shop_items") if m and m.has_method("shop_items") else UPGRADES
	shop_rows = []
	for raw: Dictionary in src:
		var row := raw.duplicate()
		var level: int = G.upgrade(str(row.id))
		var top: int = int(row.get("max", 5))
		var cost := -1
		var c: Variant = row.get("cost", -1)
		if level < top:
			cost = int((c as Callable).call(level)) if c is Callable else int(c)
		row["level"] = level
		row["max"] = top
		row["price"] = cost
		row["can_buy"] = m != null and m.has_method("buy") and cost >= 0 and G.money >= cost
		row["online"] = m != null and m.has_method("buy")
		shop_rows.append(row)


## Board glow choices, when Missions can set them. Reputation unlocks them.
func _read_tints() -> void:
	tint_rows = []
	var m := _missions()
	if m == null or not m.has_method("set_tint"):
		return
	var src: Array = []
	if m.has_method("list_tints"):
		src = m.call("list_tints")
	elif ResourceLoader.exists("res://story/jobs.gd"):
		var jobs: Script = load("res://story/jobs.gd")
		src = jobs.get_script_constant_map().get("TINTS", [])
	var rep: int = int(G.collectibles.get("rep", 0))
	var current: int = int(G.collectibles.get("tint", 0))
	for i in src.size():
		var d: Dictionary = src[i] if src[i] is Dictionary else {"color": src[i]}
		var index: int = int(d.get("index", i))
		tint_rows.append({"index": index, "color": Color(d.get("color", "19b5ff")), "unlocked": bool(d.get("unlocked", index <= rep)), "current": bool(d.get("current", d.get("selected", index == current)))})


## Cheapest affordable upgrade, else the cheapest one still to save for.
func _recommended_upgrade() -> String:
	var best := ""
	var best_score := 1 << 40
	for row in shop_rows:
		if row.price < 0:
			continue
		var score: int = row.price + (0 if G.money >= row.price else 1 << 30)
		if score < best_score:
			best_score = score
			best = row.id
	return best


# ---------------------------------------------------------------- actions

func move(dx: int, dy: int) -> void:
	if page == "title_press" or items.is_empty():
		return
	var it := items[sel]
	if page == "map" and dx != 0:
		set_tab(map_tab + dx)
		return
	if page == "photo":
		return
	if dx != 0 and it.kind in ["slider", "toggle", "choice"]:
		adjust(dx)
		return
	var next := sel
	if page == "shop":
		if dy != 0:
			# Rows: two rows of upgrade cards, the glow swatches, then BACK.
			var n := shop_rows.size()
			var rows: Array = [range(0, mini(3, n)), range(mini(3, n), n), range(n, items.size() - 1), [items.size() - 1]]
			rows = rows.filter(func(r: Array) -> bool: return not r.is_empty())
			var at := 0
			var col := 0
			for i in rows.size():
				if sel in rows[i]:
					at = i
					col = (rows[i] as Array).find(sel)
			var to: Array = rows[posmod(at + dy, rows.size())]
			next = to[mini(col, to.size() - 1)]
		else:
			next = posmod(sel + dx, items.size())
	elif page in ["results", "confirm_new", "down", "first"]:
		next = posmod(sel + dx + dy, items.size())
	else:
		if dy == 0:
			return
		next = posmod(sel + dy, items.size())
	if next != sel:
		sel = next
		_sfx("ui_move")


func adjust(dir: int) -> void:
	var it := items[sel]
	var key: String = it.id
	match it.kind:
		"slider":
			var v: float = G.settings.get(key, 1.0)
			set_value(key, clampf(snappedf(v + dir * it.step, it.step), it.min, it.max))
		"toggle":
			set_value(key, not bool(G.settings.get(key, false)))
		"choice":
			set_value(key, posmod(int(G.settings.get(key, 2)) + dir, QUALITY.size()))


func set_value(key: String, v: Variant) -> void:
	if G.settings.get(key) == v:
		return
	G.settings[key] = v
	if key in ["fullscreen", "vsync"]:
		_apply_video()
	elif key == "quality":
		var look := get_parent().get_node_or_null("Look")
		if look and look.has_method("apply_quality"):
			look.call("apply_quality")
	G.stat_changed.emit()
	_sfx("ui_move")


func _apply_video() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var full: bool = G.settings.get("fullscreen", false)
	var is_full := DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN
	if full != is_full:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if G.settings.get("vsync", true) else DisplayServer.VSYNC_DISABLED)


func activate() -> void:
	if items.is_empty() or not items[sel].get("enabled", true):
		return
	var id := selected_id()
	if id.begins_with("mission:"):
		map_pick = items[sel].row
		_sfx("ui_ok")
		_push("mission")
		return
	if id.begins_with("buy:"):
		_buy(id.trim_prefix("buy:"))
		return
	if id == "back":
		back()
		return
	if id.begins_with("tint:"):
		if items[sel].row.unlocked:
			_missions().call("set_tint", int(id.trim_prefix("tint:")))
			_sfx("ui_ok")
			refresh()
		else:
			_sfx("ui_back")
		return
	var it := items[sel]
	if it.kind != "button":
		adjust(1)
		return
	_sfx("ui_ok")
	match id:
		"press": _open("title")
		"continue": _start(false)
		"new":
			if has_save():
				_push("confirm_new")
			else:
				_start(true)
		"keep": _pop()
		"erase": _start(true)
		"settings", "howto", "map": _push(id)
		"shop": open_shop()
		"photo":
			_push("photo")
			photo.enter()
		"capture": _capture()
		"next":
			if first_step < FIRST_STEPS - 1:
				first_step += 1
				_open("first")
			else:
				_resume()
		"skip": _resume()
		"quit":
			G.save_game()
			get_tree().quit()
		"resume": _resume()
		"restart":
			close_all()
			_set_state("play")
			restart.emit()
		"quit_title": _quit_to_title()
		"start": _start_mission(str(map_pick.id))
		"waypoint":
			G.waypoint_changed.emit(true, map_pick.get("pos", Vector3.ZERO))
			G.toast.emit("Waypoint set: %s" % map_pick.title, "info")
			_resume()
		"clear_waypoint":
			G.waypoint_changed.emit(false, Vector3.ZERO)
		"retry": _retry()
		"continue_play": _resume()
		"get_up": _get_up()


func back() -> void:
	match page:
		"", "title_press":
			return
		"title":
			_sfx("ui_back")
			_open("title_press")
		"pause", "results":
			_sfx("ui_back")
			_resume()
		"down":
			_sfx("ui_back")
			_get_up()
		"first":
			_sfx("ui_back")
			if first_step > 0:
				first_step -= 1
				_open("first")
			else:
				_resume()
		"photo":
			_sfx("ui_back")
			photo.exit()
			_pop()
		_:
			_sfx("ui_back")
			if page == "settings":
				G.save_game()
			if stack.is_empty():
				_resume()
			else:
				_pop()


func _capture() -> void:
	if _capturing:
		return
	_capturing = true
	view.visible = false
	await get_tree().process_frame
	var file: String = await photo.save_frame() if DisplayServer.get_name() != "headless" else ""
	view.visible = page != ""
	_capturing = false
	if not file.is_empty():
		_sfx("money")


func _start(new_game: bool) -> void:
	close_all()
	first_step = 0
	_first_wait = FIRST_DELAY if new_game else -1.0
	start_game.emit(new_game)


func _resume() -> void:
	close_all()
	_set_state("play")
	resume.emit()


func _quit_to_title() -> void:
	G.save_game()
	close_all()
	quit_title.emit()
	_set_state("title")
	show_title()


func _get_up() -> void:
	close_all()
	restart.emit()
	if not _queued_results.is_empty():
		var q := _queued_results
		_queued_results = {}
		show_results(q)


func _start_mission(id: String) -> void:
	_resume()
	var m := _missions()
	if m and m.has_method("start"):
		m.call("start", id)


func _retry() -> void:
	var id: String = results.get("id", "")
	var ok: bool = results.get("success", false)
	_resume()
	var m := _missions()
	if m == null:
		return
	if id.begins_with("score:") and m.has_method("score_attack"):
		m.call("score_attack", id.trim_prefix("score:"))
	elif not ok and m.has_method("retry"):
		m.call("retry")
	elif m.has_method("start"):
		m.call("start", id)


func _buy(id: String) -> void:
	var m := _missions()
	if m and m.has_method("buy") and m.call("buy", id):
		_sfx("money")
		view.bought(id)
		refresh()
	else:
		_sfx("ui_back")
		view.denied()


func _on_mission_finished(id: String, title: String, success: bool, reward: int) -> void:
	var data := {"id": id, "title": title, "success": success, "reward": reward, "slammed": _run.slammed, "combo": _run.combo}
	await get_tree().create_timer(RESULTS_DELAY, true, false, true).timeout
	if page == "down" or G.hp <= 0.0:
		_queued_results = data
	elif page == "" and G.state == "play":
		show_results(data)


# ---------------------------------------------------------------- state and input

func _set_state(s: String) -> void:
	if G.state != s:
		G.set_state(s)


## States set by other systems open or close the matching page.
func _on_state(s: String) -> void:
	match s:
		"title": show_title()
		"pause":
			if page == "":
				_open("pause")
		"shop":
			if page == "":
				_open("shop")
		"play":
			if page != "" and page != "down":
				close_all()


func _sfx(id: String) -> void:
	var s := get_node_or_null("/root/Sfx")
	if s and s.has_method("play"):
		s.call("play", id)


func _input(event: InputEvent) -> void:
	Kit.watch_device(event)
	if _loading_blocks():
		if page != "" or event.is_action("pause"):
			get_viewport().set_input_as_handled()
		return
	if page == "":
		if G.state == "play" and event.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			_sfx("ui_ok")
			open_pause()
		elif G.state == "play" and event.is_action_pressed("map"):
			get_viewport().set_input_as_handled()
			_sfx("ui_ok")
			open_map()
		return
	if event is InputEventMouse:
		_mouse(event)
		return
	get_viewport().set_input_as_handled()
	if page == "title_press":
		if (event is InputEventKey or event is InputEventJoypadButton or event is InputEventAction) and event.is_pressed() and not event.is_echo():
			activate()
		return
	if event is InputEventJoypadMotion:
		if page != "photo":
			_stick(event as InputEventJoypadMotion)
		return
	var dir := Vector2i.ZERO
	var accept := false
	var cancel := false
	if event is InputEventJoypadButton:
		if not event.is_pressed():
			return
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_UP: dir.y = -1
			JOY_BUTTON_DPAD_DOWN: dir.y = 1
			JOY_BUTTON_DPAD_LEFT: dir.x = -1
			JOY_BUTTON_DPAD_RIGHT: dir.x = 1
			JOY_BUTTON_A: accept = true
			JOY_BUTTON_LEFT_SHOULDER: set_tab(map_tab - 1)
			JOY_BUTTON_RIGHT_SHOULDER: set_tab(map_tab + 1)
			JOY_BUTTON_B: cancel = true
			JOY_BUTTON_START: cancel = page == "pause"
	else:
		var key: int = (event as InputEventKey).physical_keycode if event is InputEventKey else 0
		var down := event.is_pressed()
		if page == "map" and down and not event.is_echo() and (key == KEY_Q or key == KEY_E):
			set_tab(map_tab + (1 if key == KEY_E else -1))
			return
		if page == "photo":
			# Movement keys orbit the camera; only accept and cancel reach the menu.
			if event.is_action_pressed("ui_accept"):
				activate()
			elif event.is_action_pressed("ui_cancel") or (down and key == KEY_BACKSPACE):
				back()
		elif event.is_action_pressed("ui_up", true) or (down and key == KEY_W):
			dir.y = -1
		elif event.is_action_pressed("ui_down", true) or (down and key == KEY_S):
			dir.y = 1
		elif event.is_action_pressed("ui_left", true) or (down and key == KEY_A):
			dir.x = -1
		elif event.is_action_pressed("ui_right", true) or (down and key == KEY_D):
			dir.x = 1
		elif event.is_action_pressed("ui_accept"):
			accept = true
		elif event.is_action_pressed("ui_cancel") or (down and key == KEY_BACKSPACE):
			cancel = true
		elif page == "map" and event.is_action_pressed("map"):
			cancel = true
	if dir != Vector2i.ZERO:
		move(dir.x, dir.y)
	elif accept:
		activate()
	elif cancel:
		back()


func _stick(e: InputEventJoypadMotion) -> void:
	if e.axis != JOY_AXIS_LEFT_X and e.axis != JOY_AXIS_LEFT_Y:
		return
	var i := 0 if e.axis == JOY_AXIS_LEFT_X else 1
	var d := int(signf(e.axis_value)) if absf(e.axis_value) > 0.55 else 0
	if d == _axis_dir[i]:
		return
	_axis_dir[i] = d
	_repeat_t = 0.4
	if d != 0:
		move(d if i == 0 else 0, d if i == 1 else 0)


func _mouse(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion or event is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled()
	var at: Vector2 = (event as InputEventMouse).position
	var hit: int = view.item_at(at)
	if page == "map" and view.map.get_global_rect().has_point(at):
		_map_mouse(event, at - view.map.global_position)
		return
	if page == "photo" and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT and hit < 0:
			photo.orbit(-mm.relative.x * 0.006, mm.relative.y * 0.006)
		return
	if event is InputEventMouseMotion:
		if hit >= 0 and hit != sel and items[hit].get("enabled", true):
			sel = hit
			_sfx("ui_move")
		if (event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT and hit >= 0 and items[hit].kind == "slider":
			view.drag_slider(hit, at)
		return
	var b := event as InputEventMouseButton
	if not b.pressed:
		return
	if page == "photo" and b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		photo.orbit(0.0, 0.0, -0.5 if b.button_index == MOUSE_BUTTON_WHEEL_UP else 0.5)
		return
	if page == "map" and b.button_index == MOUSE_BUTTON_LEFT and view.tab_at(at) >= 0:
		set_tab(view.tab_at(at))
		return
	if page == "title_press":
		activate()
	elif b.button_index == MOUSE_BUTTON_RIGHT or (b.button_index == MOUSE_BUTTON_LEFT and view.back_hit(at)):
		back()
	elif b.button_index == MOUSE_BUTTON_LEFT and hit >= 0:
		sel = hit
		if items[hit].kind == "slider":
			view.drag_slider(hit, at)
		else:
			activate()


## Wheel zooms about the cursor, drag pans, clicking a marker picks its row.
func _map_mouse(event: InputEvent, local: Vector2) -> void:
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if m.button_mask & MOUSE_BUTTON_MASK_LEFT:
			view.map.pan(-m.relative)
		return
	var b := event as InputEventMouseButton
	if not b.pressed:
		return
	match b.button_index:
		MOUSE_BUTTON_WHEEL_UP: view.map.zoom_by(1.2, local)
		MOUSE_BUTTON_WHEEL_DOWN: view.map.zoom_by(1.0 / 1.2, local)
		MOUSE_BUTTON_RIGHT: back()
		MOUSE_BUTTON_LEFT:
			var id: String = view.map.poi_at(local)
			for i in items.size():
				if items[i].id == "mission:" + id:
					sel = i
					activate()
					return


## Title of the mission that has to be finished before `row` opens.
func unlocked_by(row: Dictionary) -> String:
	for i in range(1, mission_rows.size()):
		if mission_rows[i].id == row.get("id"):
			return mission_rows[i - 1].title
	return ""


func _process(delta: float) -> void:
	if G.city and not loader.visible:
		view.map.capture()
	if page == "map":
		var dt := minf(delta, 0.05)
		var stick := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
		if stick != Vector2.ZERO:
			view.map.pan(stick * 620.0 * dt)
		var z := Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) - Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT)
		z += float(Input.is_physical_key_pressed(KEY_X)) - float(Input.is_physical_key_pressed(KEY_Z))
		if absf(z) > 0.2:
			view.map.zoom_by(1.0 + z * dt * 1.8)
	if _first_wait >= 0.0 and page == "" and G.state == "play" and not _loading_blocks():
		_first_wait -= delta
		if _first_wait < 0.0:
			stack.clear()
			_open("first")
			_set_state("pause")
	if page == "" or _axis_dir == Vector2i.ZERO:
		return
	_repeat_t -= delta / maxf(0.02, Engine.time_scale)
	if _repeat_t <= 0.0:
		_repeat_t = 0.12
		move(_axis_dir.x, _axis_dir.y)
