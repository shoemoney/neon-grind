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
const Bind := preload("res://ui/bindings.gd")
const Assist := preload("res://ui/assist.gd")
const INTRO := "res://intro/intro.gd" ## see _watch_intro()
const DIRECTORS_CUT := "res://intro/cut_director.gd" ## the long version; its row is there when the file is
const LISTEN_TIME := 6.0 ## a rebind that hears nothing gives up, so nobody is stuck in it
## Settings by tab: [id, label, kind, ...]. slider: min, max, step. choice: names. Every key is written to G.settings.
const SETTINGS := {
	"SOUND": [["music", "MUSIC", "slider", 0.0, 1.0, 0.1], ["sfx", "SOUND FX", "slider", 0.0, 1.0, 0.1], ["voice", "VOICE", "slider", 0.0, 1.0, 0.1]],
	"DISPLAY": [["quality", "QUALITY", "choice", ["LOW", "MEDIUM", "HIGH"]], ["fullscreen", "FULLSCREEN", "toggle"], ["vsync", "VSYNC", "toggle"], ["frame_limit", "FRAME LIMIT", "choice", ["60", "120", "UNLIMITED"]], ["pacing", "FRAME PACING", "choice", ["STEADY", "SAVE POWER"]], ["north_up", "MINIMAP", "choice", ["TURNS WITH YOU", "NORTH UP"]], ["hud_compact", "ON-SCREEN INFO", "choice", ["FULL", "COMPACT"]]],
	"CAMERA": [["sensitivity", "CAMERA SENSITIVITY", "slider", 0.2, 2.0, 0.1], ["camera_distance", "CAMERA DISTANCE", "slider", 0.8, 1.3, 0.05], ["shake", "CAMERA SHAKE", "slider", 0.0, 1.0, 0.1], ["invert_y", "INVERT CAMERA Y", "toggle"]],
	"CONTROLS": [["rebind", "CHANGE KEYS AND BUTTONS", "button"], ["toggle_boost", "BOOST", "choice", ["HOLD", "TOGGLE"]], ["toggle_grab", "GRAB", "choice", ["HOLD", "TOGGLE"]], ["toggle_skitch", "SKITCH", "choice", ["HOLD", "TOGGLE"]], ["swap_sticks", "SWAP STICKS", "toggle"], ["pad_icons", "PAD ICONS", "choice", ["AUTO", "A B X Y", "SHAPES", "B A Y X"]]],
	"ACCESSIBILITY": [["text_size", "TEXT SIZE", "choice", ["NORMAL", "LARGE", "LARGEST"]], ["subtitles", "SUBTITLES", "toggle"], ["subtitle_size", "SUBTITLE SIZE", "choice", ["NORMAL", "LARGE", "LARGEST"]], ["subtitle_back", "SUBTITLE BACKGROUND", "choice", ["SOFT", "SOLID", "NONE"]], ["colour_cues", "COLOUR CUES", "choice", ["STANDARD", "RED-GREEN SAFE", "BLUE-YELLOW SAFE"]], ["reduce_flash", "REDUCE FLASHES", "toggle"], ["reduce_motion", "REDUCE MENU MOTION", "toggle"], ["hints", "HINTS", "toggle"], ["hints_again", "SHOW ALL HINTS AGAIN", "button"]],
}
const TABS: PackedStringArray = ["SOUND", "DISPLAY", "CAMERA", "CONTROLS", "ACCESSIBILITY"]
const DEFAULTS := {"fullscreen": false, "vsync": true, "frame_limit": 2, "pacing": 1, "camera_distance": 1.0, "north_up": false, "hud_compact": false, "toggle_boost": false, "toggle_grab": false, "toggle_skitch": false, "swap_sticks": false, "pad_icons": 0, "text_size": 0, "subtitle_size": 0, "subtitle_back": 0, "colour_cues": 0, "reduce_flash": false, "reduce_motion": false, "hints": true}
## What we suggest for each setting; the page marks it and says so.
const SUGGESTED := {"music": 0.7, "sfx": 0.9, "voice": 1.0, "sensitivity": 1.0, "shake": 1.0, "quality": 2, "invert_y": false, "subtitles": true}
## One plain sentence per setting.
const ABOUT := {
	"music": "How loud the soundtrack plays.", "sfx": "Wheels, grinds, hits and the city.", "voice": "Everybody who talks to you, on the street and on the radio.",
	"quality": "HIGH has every reflection and light. Go down a step if the picture stutters.", "fullscreen": "Fill the whole screen, or stay in a window.",
	"vsync": "Stops the picture tearing. Turn it off only if the controls feel late.", "frame_limit": "The most pictures a second. A limit keeps the machine cooler. With VSYNC on it never goes above what your screen can show.",
	"pacing": "STEADY keeps one processor core awake while you ride, so every picture comes on time. It uses clearly more power and the fan may get louder. SAVE POWER lets the processor rest between pictures; some come a little late.",
	"north_up": "The small map can turn with you or keep north at the top.",
	"hud_compact": "COMPACT keeps a smaller map, the score and your newest trick. No praise, no flow.",
	"sensitivity": "How fast the camera follows the mouse or the stick.", "camera_distance": "How far back the camera rides.", "shake": "How hard landings and hits rattle the camera.",
	"invert_y": "Push up to look down.",
	"rebind": "Give every move the key or button you want.", "toggle_boost": "Keep the button down, or press once to start and again to stop.", "toggle_grab": "Keep the button down, or press once to grab and again to let go.",
	"toggle_skitch": "Keep the button down, or press once to hold the car and again to let go.", "swap_sticks": "Steer with the right stick and look with the left.", "pad_icons": "Which buttons the hints draw. AUTO goes by your pad.",
	"text_size": "Bigger words in every menu and on the street.", "subtitles": "Shows what people say.", "subtitle_size": "Size of the spoken lines.", "subtitle_back": "The plate behind the spoken lines.",
	"colour_cues": "Colours for the gangs, Nova and damage. Each one also has its own shape.", "reduce_flash": "Tones down bright flashes.", "reduce_motion": "Menus fade instead of sliding.",
	"hints": "Shows a button the first time you need it.", "hints_again": "Forget which hints you have seen and show them all again.",
	"retry": "Another go, right away.", "continue_play": "Back to the street. It stays on the map for later.", "get_up": "You get up at the last safe spot.", "quit_title": "Money, upgrades and turf are saved. You are asked first.",
	"begin": "You can change any of this later.", "back": "Back to where you were. Everything is saved.",
}
const SETUP: PackedStringArray = ["text_size", "subtitles", "colour_cues", "hints"] ## asked once, before the first game
## Shown when the Missions node is absent: the shop stays readable but cannot sell.
const UPGRADES: Array[Dictionary] = [
	{"id": "pop", "name": "Pop Deck", "desc": "Higher ollies.", "max": 5},
	{"id": "speed", "name": "Hot Bearings", "desc": "Faster top speed.", "max": 5},
	{"id": "balance", "name": "Gyro Trucks", "desc": "Easier grinds and manuals.", "max": 5},
	{"id": "armor", "name": "Ballistic Techwear", "desc": "Take less damage.", "max": 5},
	{"id": "blaster", "name": "Coin Blaster", "desc": "Harder hits and 3 more shots.", "max": 5},
	{"id": "overclock", "name": "Overclock Core", "desc": "Longer Overclock.", "max": 5},
]
const Goods := preload("res://story/hustle_goods.gd")
const SHOP_TABS: PackedStringArray = ["UPGRADES", "STYLE"]
const STYLE_ROWS := [[0, 4], [4, 8], [8, 14]] ## boards, boards, prints and HQ
const GLOW_COLS := 14 ## looks per row in the shop
const RESULTS_DELAY := 0.8
const LANDING_WAIT := 2.5 ## results wait this much longer for him to come down
const GUARD_TIME := 0.6 ## pages that open mid-ride ignore the keys he was riding with
const GUARDED: PackedStringArray = ["results", "down"]
const BIG_COMBO := 10000

var page := "" ## "" when closed
var items: Array[Dictionary] = [] ## {id, label, kind, enabled, ...}
var sel := 0
var stack: Array[Dictionary] = [] ## {page, sel}
var results: Dictionary = {}
var shop_rows: Array[Dictionary] = []
var shop_tab := 0
var fresh_until := 0 ## ms: a second press right after buying does not take the new thing off again
const HOWTO_TABS: PackedStringArray = ["BASICS", "TRICKS"]
var howto_tab := 0
var tint_rows: Array[Dictionary] = [] ## {index, color, unlocked, current}
var mission_rows: Array = []
var map_pick: Dictionary = {}
var has_save_override := -1 ## tests: -1 reads the disk, 0 or 1 forces

var view: Control = View.new()
var loader: Control = Loader.new()
var stage: Node3D = Stage.new()
var photo: Node = Photo.new()
var assist: Node = Assist.new()
var map_tab := 0
var map_tabs: PackedStringArray = ["MISSIONS"]
var set_tab_i := 0 ## settings tab
var pacer := Pacer.new() ## FRAME PACING
var bind_pad := false ## rebind page: the column in use
var listening := "" ## action waiting for a key or button
var listen_t := 0.0
var bind_note := ""
var _listen_wait := false ## the press that opened the prompt has to end first
var _clock := 0.0
var _warm := false
var _capturing := false

var _queued_results: Dictionary = {}
var _run := {"slammed": false, "combo": 0}
var _axis_dir := Vector2i.ZERO
var _axis_wait := [false, false] ## a stick already pushed when the menu opened has to come back to the middle first
var _pending: Dictionary = {} ## results waiting for their moment
var _pending_t := 0.0
var _hold_results := 0.0
var _guard_t := 0.0
var leaving := false ## on the way out: the menu says SAVING and takes no more presses
var _held: Dictionary = {} ## keys and buttons pressed on this page; anything else that repeats was held from play
var down_bill := 0
var down_cause := ""
var _down_t := 0.0 ## seconds since he went down, while the bill can still arrive
var _hp_seen := 0.0
var _hit_by := ""
var _bad_news := ""
var _bad_t := 0.0
var _mouse_before := Input.MOUSE_MODE_VISIBLE
var _repeat_t := 0.0
var _pad_dir := Vector2i.ZERO ## the d-pad arm held down, so it repeats like the stick
var _pad_gone := false ## the pad in his hands was unplugged
var _intro_on := false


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
	add_child(assist)
	loader.visible = false
	add_child(loader)
	loader.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	G.game_state_changed.connect(_on_state)
	G.mission_started.connect(func(_id: String, _title: String) -> void:
		_run = {"slammed": false, "combo": 0}
		_pending = {})
	G.combo_banked.connect(func(total: int, _line: String) -> void: _run.combo = maxi(_run.combo, total))
	G.player_down.connect(func() -> void:
		_run.slammed = true
		down_bill = 0
		_down_t = 2.0
		down_cause = _hit_by)
	G.money_changed.connect(func(_amount: int, delta: int) -> void:
		if _down_t > 0.0 and delta < 0:
			down_bill -= delta)
	G.hp_changed.connect(func(hp: float, _mx: float) -> void:
		if hp < _hp_seen:
			_hit_by = _who_hit()
		_hp_seen = hp)
	# A failure says why in a toast, in the same frame as mission_finished.
	G.toast.connect(func(t: String, kind: String) -> void:
		if kind == "bad":
			_bad_news = t.get_slice("  Retry:", 0)
			_bad_t = 0.1)
	G.mission_finished.connect(_on_mission_finished)
	Input.joy_connection_changed.connect(_on_pad)
	for key: String in DEFAULTS:
		if not G.settings.has(key):
			G.settings[key] = DEFAULTS[key]
	Bind.apply(G.settings)
	Kit.apply_settings(G.settings)
	_apply_video()
	if Pacer.limit(G.settings) > 0:
		_apply_limit()
	add_child(pacer)


# ---------------------------------------------------------------- public API

func is_open() -> bool:
	return page != ""


func show_title() -> void:
	if page in ["title_press", "title"]:
		stage.start() # the page came up with the state; since then main has sent the camera elsewhere
		return
	stack.clear()
	_queued_results = {}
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
	if progress >= 1.0 and loader.visible and not _warm and DisplayServer.get_name() != "headless":
		# Nobody called warm_up(): do the slow part now, while the loading screen still covers it.
		_finish_loading()
		return
	loader.show_progress(progress, tip)


## Everything the UI does slowly the first time: the map picture, the posing hero, every page once.
## Await it at the end of loading, behind the loading screen, when the city is built and no test crowd is left.
func warm_up() -> void:
	if _warm:
		return
	_warm = true
	await view.map.capture()
	await view.hero.warm()
	if page != "" or DisplayServer.get_name() == "headless":
		return
	for id: String in ["pause", "map", "shop", "settings", "results"]:
		stack.clear()
		_open(id)
		for i in 2:
			await get_tree().process_frame
	close_all()
	view.finish()


func _finish_loading() -> void:
	await warm_up()
	loader.show_progress(1.0, "")


## Keeps the results page away for this long, for a last shot after the win. Call it in the frame of the win, before or after it.
func hold_results(seconds: float) -> void:
	if _pending.is_empty():
		_hold_results = seconds
	else:
		_pending_t = maxf(_pending_t, seconds)


func close_all() -> void:
	stage.stop()
	if photo.active():
		photo.exit()
	if page != "":
		Input.mouse_mode = _mouse_before
		view.leaving()
	listening = ""
	_axis_dir = Vector2i.ZERO
	_pad_dir = Vector2i.ZERO
	stack.clear()
	page = ""
	items = []
	sel = 0


## "NEON ROW  ·  $2,450  ·  1 h 12 min": what CONTINUE goes back to.
func save_line() -> String:
	var parts: PackedStringArray = []
	var where := str(G.collectibles.get("last_district", ""))
	if not where.is_empty():
		parts.append(where.to_upper())
	parts.append(Kit.money_str(G.money))
	var mins := int(float(G.collectibles.get("play_time", 0.0)) / 60.0)
	parts.append("%d h %02d min" % [mins / 60, mins % 60] if mins >= 60 else ("%d min" % mins if mins > 0 else "Just started"))
	return "  ·  ".join(parts)


func has_save() -> bool:
	if has_save_override >= 0:
		return has_save_override == 1
	# Settings are saved too: a file alone does not mean there is a game to go back to.
	var played: bool = G.total_score > 0 or G.money > 0 or not G.missions_done.is_empty()
	return played and FileAccess.file_exists(G.save_path)


# ---------------------------------------------------------------- pages

## main.leave() saves and waits for the shader compiler first: Godot can hang for ever when it quits in the middle.
func _leave() -> void:
	if leaving:
		return
	leaving = true
	refresh()
	await get_tree().process_frame # so SAVING is on the screen before the wait
	var main := get_tree().current_scene
	if main and main.has_method("leave"):
		main.call("leave")
	else:
		G.save_game()
		get_tree().quit()


func _loading_blocks() -> bool:
	return loader.visible and loader.target < 1.0


## `back` only sets which way the page slides.
func _open(id: String, select: int = -1, back: bool = false) -> void:
	var from := page
	if page == "":
		_mouse_before = Input.mouse_mode
		for i in 2:
			_axis_wait[i] = Input.get_connected_joypads().any(func(pad: int) -> bool: return absf(Input.get_joy_axis(pad, i as JoyAxis)) > 0.4)
	page = id
	_guard_t = GUARD_TIME if id in GUARDED and from != id else 0.0
	if from == "":
		_held.clear()
	_show_cursor()
	items = _build(id)
	if select < 0:
		select = _default_sel()
	sel = clampi(select, 0, maxi(0, items.size() - 1))
	_fix_sel()
	view.visible = true
	view.opened(from, back)


## The pointer goes away while a pad is in use.
func _show_cursor() -> void:
	var want := Input.MOUSE_MODE_HIDDEN if Kit.using_pad else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _push(id: String) -> void:
	stack.append({"page": page, "sel": sel})
	_open(id)


func _pop() -> void:
	if stack.is_empty():
		return
	var prev: Dictionary = stack.pop_back()
	_open(prev.page, prev.sel, true)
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


func _setting(id: String) -> Dictionary:
	for tab: String in SETTINGS:
		for s: Array in SETTINGS[tab]:
			if s[0] != id:
				continue
			match s[2]:
				"slider": return _item(id, s[1], {"kind": "slider", "min": s[3], "max": s[4], "step": s[5]})
				"choice": return _item(id, s[1], {"kind": "choice", "opts": s[3]})
			return _item(id, s[1], {"kind": s[2]})
	return {}


func _build(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match id:
		"title_press":
			out.append(_item("press", "PRESS ANY KEY"))
		"title":
			if has_save():
				out.append(_item("continue", "CONTINUE", {"recommended": true, "note": save_line()}))
			out.append(_item("new", "NEW GAME", {} if has_save() else {"recommended": true}))
			out.append(_item("settings", "SETTINGS"))
			out.append(_item("howto", "HOW TO PLAY"))
			if ResourceLoader.exists(INTRO):
				out.append(_item("intro", "WATCH INTRO"))
			if ResourceLoader.exists(DIRECTORS_CUT):
				out.append(_item("intro_long", "WATCH THE DIRECTOR'S CUT"))
			out.append(_item("quit", "QUIT"))
		"confirm_new":
			out.append(_item("keep", "KEEP MY SAVE", {"recommended": true}))
			out.append(_item("erase", "ERASE AND START OVER"))
		"setup":
			out.append(_item("begin", "START SKATING", {"recommended": true}))
			for id_: String in SETUP:
				out.append(_setting(id_))
			out.append(_item("back", "BACK"))
		"confirm_quit":
			out.append(_item("stay", "KEEP PLAYING", {"recommended": not leaving, "enabled": not leaving}))
			out.append(_item("leave", "SAVING" if leaving else "SAVE AND QUIT"))
		"confirm_title":
			out.append(_item("stay", "KEEP SKATING", {"recommended": true}))
			out.append(_item("leave", "SAVE AND QUIT TO TITLE"))
		"binds":
			for row: Array in Bind.ROWS:
				out.append(_item("bind:" + row[0], row[1], {"kind": "bind"}))
			out.append(_item("bind_reset", "RESET TO DEFAULT"))
			out.append(_item("back", "BACK"))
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
			for s: Array in SETTINGS[TABS[set_tab_i]]:
				out.append(_setting(s[0]))
			out.append(_item("back", "BACK"))
		"howto":
			out.append(_item("back", "GOT IT", {"recommended": true}))
		"map":
			_read_map()
			for row: Dictionary in mission_rows:
				out.append(_item("mission:" + str(row.id), str(row.title), {"kind": "mission", "row": row, "recommended": row.id == _recommended_row()}))
			out.append(_item("clear_waypoint", "CLEAR WAYPOINT"))
			out.append(_item("back", "BACK"))
		"photo":
			out.append(_item("capture", "SAVE PHOTO", {"recommended": true}))
			out.append(_item("back", "EXIT"))
		"mission":
			if not map_pick.get("unlocked", true):
				# Never a dead end: the one that opens the way is one press away.
				var next := next_mission()
				if not next.is_empty():
					out.append(_item("go_next", "SHOW \"%s\"" % str(next.title).to_upper(), {"recommended": true}))
				out.append(_item("back", "BACK", {"recommended": out.is_empty()}))
				return out
			if not map_pick.has("pos"):
				out.append(_item("back", "BACK", {"recommended": true}))
				return out
			if map_tab == 0:
				out.append(_item("start", "REPLAY MISSION" if map_pick.get("done", false) else "START MISSION", {"recommended": true}))
			out.append(_item("waypoint", "SET WAYPOINT", {"recommended": out.is_empty()}))
			out.append(_item("back", "CANCEL"))
		"shop" when shop_tab == 1:
			_read_style(out)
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
	for i in items.size():
		if items[i].get("recommended", false):
			return i
	return 0


## Id of the row to try on this tab: the first one open and not finished, else the first with a medal left, else the first.
func _recommended_row() -> String:
	for row: Dictionary in mission_rows:
		if row.unlocked and not row.done:
			return row.id
	for row: Dictionary in mission_rows:
		if row.has("medals") and int(row.medals) < 3:
			return row.id
	return "" if mission_rows.is_empty() else str(mission_rows[0].id)


## The story mission that is open now, or {} when the story is over.
func next_mission() -> Dictionary:
	var m := _missions()
	if m == null or not m.has_method("list"):
		return {}
	for row: Dictionary in m.call("list"):
		if row.get("unlocked", true) and not row.get("done", false):
			return row
	return {}


## What we suggest for a setting, or null when it is not one.
func suggested(id: String) -> Variant:
	if id == "pacing":
		return pacer.suits()
	return SUGGESTED.get(id, DEFAULTS.get(id))


## How many missions have to be finished before `row` opens.
func steps_to(row: Dictionary) -> int:
	var n := 0
	for r: Dictionary in mission_rows:
		if r.id == row.get("id"):
			return n
		if not r.get("done", false):
			n += 1
	return n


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
		if row["id"].begins_with("daily_"):
			row.erase("pos") # a challenge is done anywhere: nowhere to send him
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
	if page == "settings":
		set_tab_i = posmod(i, TABS.size())
	elif page == "map" and map_tabs.size() > 1:
		view.map.reset_view()
		map_tab = posmod(i, map_tabs.size())
	elif page == "shop":
		shop_tab = posmod(i, SHOP_TABS.size())
	elif page == "howto":
		howto_tab = posmod(i, HOWTO_TABS.size())
	else:
		return
	_sfx("ui_move")
	_open(page)


func tab_names() -> PackedStringArray:
	if page == "shop":
		return SHOP_TABS
	if page == "howto":
		return HOWTO_TABS
	return TABS if page == "settings" else (map_tabs if page == "map" else PackedStringArray())


func tab_index() -> int:
	if page == "shop":
		return shop_tab
	if page == "howto":
		return howto_tab
	return set_tab_i if page == "settings" else map_tab


func _missions() -> Node:
	return get_tree().get_first_node_in_group("missions")


## Boards, prints and HQ. The cheapest thing he does not have yet is preselected.
func _read_style(out: Array[Dictionary]) -> void:
	var best := ""
	var least := 1 << 40
	var rows: Array[Dictionary] = Goods.rows()
	for row in rows:
		if row.price >= 0 and row.price < least:
			least = row.price
			best = row.id
	for row in rows:
		out.append(_item("good:" + str(row.id), str(row.name), {"kind": "good", "row": row, "recommended": row.id == best}))
	out.append(_item("back", "BACK", {"recommended": best.is_empty()}))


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
		var board := Color(d.get("color", "19b5ff"))
		tint_rows.append({"index": index, "color": board, "suit": Color(d.get("suit", board)), "name": str(d.get("name", "")), "how": str(d.get("how", "")), "unlocked": bool(d.get("unlocked", index <= rep)), "current": bool(d.get("current", d.get("selected", index == current)))})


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
		set_tab(tab_index() + dx)
		return
	if page == "binds" and dx != 0:
		if it.kind == "bind":
			bind_pad = dx > 0
			_sfx("ui_move")
		return
	if dx != 0 and it.kind in ["slider", "toggle", "choice"]:
		adjust(dx)
		return
	if page == "photo":
		return
	var next := sel
	if page == "shop":
		if dy != 0:
			# Rows: two rows of upgrade cards, the looks, then BACK.
			var n := shop_rows.size()
			var rows: Array = [range(0, mini(3, n)), range(mini(3, n), n)]
			for from in range(n, items.size() - 1, GLOW_COLS):
				rows.append(range(from, mini(from + GLOW_COLS, items.size() - 1)))
			if shop_tab == 1:
				rows = STYLE_ROWS.map(func(r: Array) -> Array: return range(r[0], r[1]))
			rows.append([items.size() - 1])
			rows = rows.filter(func(r: Array) -> bool: return not r.is_empty())
			var at := 0
			var col := 0
			for i in rows.size():
				if sel in rows[i]:
					at = i
					col = (rows[i] as Array).find(sel)
			var to: Array = rows[posmod(at + dy, rows.size())]
			next = to[mini(col, to.size() - 1)]
			# Rows of three, four and six: go to the card that is really above or below.
			if view.rects.size() == items.size() and at < rows.size() - 1:
				var x: float = view.rects[sel].get_center().x
				for i: int in to:
					if absf(view.rects[i].get_center().x - x) < absf(view.rects[next].get_center().x - x) - 1.0:
						next = i
		else:
			next = posmod(sel + dx, items.size())
	elif page in ["results", "confirm_new", "confirm_quit", "confirm_title", "down"]:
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
			set_value(key, posmod(int(G.settings.get(key, 0)) + dir, (it.opts as Array).size()))


func set_value(key: String, v: Variant) -> void:
	if DEFAULTS.get(key) is bool:
		v = bool(v)
	if G.settings.get(key) == v:
		return
	G.settings[key] = v
	if key in ["fullscreen", "vsync"]:
		_apply_video()
	elif key == "frame_limit":
		_apply_limit()
	elif key == "pacing":
		G.settings["pacing_chosen"] = true # from now on the plug has no say
	elif key == "quality":
		var look := get_parent().get_node_or_null("Look")
		if look and look.has_method("apply_quality"):
			look.call("apply_quality")
	elif key == "swap_sticks":
		Bind.apply(G.settings)
	Kit.apply_settings(G.settings)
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


func _apply_limit() -> void:
	Engine.max_fps = Pacer.limit(G.settings)


func activate() -> void:
	if items.is_empty() or not items[sel].get("enabled", true):
		return
	var id := selected_id()
	view.pressed(sel)
	if id.begins_with("bind:"):
		_listen(id.trim_prefix("bind:"))
		return
	if id.begins_with("mission:"):
		map_pick = items[sel].row
		_sfx("ui_ok")
		_push("mission")
		return
	if id.begins_with("buy:"):
		_buy(id.trim_prefix("buy:"))
		return
	if id.begins_with("good:"):
		_good(id.trim_prefix("good:"))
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
			elif not G.settings.get("setup_done", false):
				_push("setup")
			else:
				_start(true)
		"begin": _begin()
		"rebind":
			bind_pad = Kit.using_pad
			bind_note = ""
			_push("binds")
		"bind_reset":
			Bind.reset(G.settings)
			Kit.rev += 1
			bind_note = "Back to the default keys and buttons."
			G.save_game()
		"hints_again":
			G.settings["hints_seen"] = {}
			G.settings["hints"] = true
			view.note("Hints will show again as you need them.")
		"stay": _pop() if not stack.is_empty() else _resume()
		"leave":
			if page == "confirm_title":
				_quit_to_title()
			else:
				_leave()
		"keep": _pop()
		"erase":
			if G.settings.get("setup_done", false):
				_start(true)
			else:
				_push("setup")
		"howto":
			howto_tab = 0 if G.state == "title" else 1 # "how to play" on the title, "trick list" in play
			_push(id)
		"settings", "map": _push(id)
		"intro": _watch_intro(INTRO)
		"intro_long": _watch_intro(DIRECTORS_CUT)
		"shop": open_shop()
		"photo":
			_push("photo")
			photo.enter()
		"capture": _capture()
		"quit": _push("confirm_quit")
		"resume": _resume()
		"restart":
			close_all()
			_set_state("play")
			restart.emit()
		"quit_title": _push("confirm_title")
		"go_next":
			map_pick = next_mission()
			_open("mission")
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
			_open("title_press", -1, true)
		"pause", "results":
			_sfx("ui_back")
			_resume()
		"down":
			_sfx("ui_back")
			_get_up()
		"photo":
			_sfx("ui_back")
			photo.exit()
			_pop()
		_:
			_sfx("ui_back")
			if page in ["settings", "setup", "binds"]:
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
		view.shutter()


## main plays it, and the title follows in the same frame. While it runs no page is open,
## so every key reaches the intro, which has its own way to skip.
func _watch_intro(which: String) -> void:
	if _intro_on:
		return
	_intro_on = true
	close_all()
	var main := get_parent()
	if main.has_method("play_intro") and main.get_method_argument_count("play_intro") > 0:
		await main.call("play_intro", which)
	elif main.has_method("play_intro") and which == INTRO:
		await main.call("play_intro")
	else:
		var intro: Node = (load(which) as GDScript).new()
		main.add_child(intro)
		intro.call("play")
		await Signal(intro, "finished") # at its end, and when it is skipped
	_intro_on = false
	if main.has_method("_to_title"):
		main.call("_to_title")
	else:
		show_title()


## A pad pulled out in the middle of a ride pauses the game, and nothing it held stays held.
func _on_pad(_device: int, connected: bool) -> void:
	if connected:
		if _pad_gone:
			_pad_gone = false
			Kit.using_pad = true
			Kit.rev += 1
			view.note("Your pad is back.")
		return
	_axis_dir = Vector2i.ZERO
	_pad_dir = Vector2i.ZERO
	if not Kit.using_pad or not Input.get_connected_joypads().is_empty():
		return
	Kit.using_pad = false
	Kit.rev += 1
	_pad_gone = true
	if listening != "" and bind_pad:
		_stop_listening("The pad was unplugged. Nothing changed.")
	if page == "" and G.state == "play":
		open_pause()
	if page != "":
		view.note("Your pad was unplugged. Plug it in again, or play on with the keyboard.", 60.0)


func _begin() -> void:
	G.settings["setup_done"] = true
	_start(true)


## Waits for the next key, mouse button or pad button and gives it to `action`.
func _listen(action: String) -> void:
	listening = action
	listen_t = LISTEN_TIME
	bind_note = ""
	_listen_wait = true
	_sfx("ui_ok")


func _hear(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	var down := event.is_pressed()
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if m.axis < JOY_AXIS_TRIGGER_LEFT:
			return
		down = m.axis_value > 0.6
	if not down:
		_listen_wait = false
		return
	if event.is_echo() or _listen_wait and event is InputEventAction:
		return
	var is_pad := event is InputEventJoypadButton or event is InputEventJoypadMotion
	var stop := event is InputEventKey and (event as InputEventKey).physical_keycode == KEY_ESCAPE or event is InputEventJoypadButton and (event as InputEventJoypadButton).button_index == JOY_BUTTON_START
	if stop and listening != "pause":
		_stop_listening("Nothing changed.")
		_sfx("ui_back")
		return
	if is_pad != bind_pad:
		bind_note = "That is the other device. Use the %s." % ("pad" if bind_pad else "keyboard or mouse")
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	var done: Dictionary = Bind.rebind(G.settings, listening, Bind.event(Bind.code(event)))
	if not done.ok:
		_stop_listening("%s already uses that and has nothing to trade." % Bind.label(done.clash).capitalize())
		_sfx("ui_back")
		return
	var note := "%s changed." % Bind.label(listening).capitalize()
	if done.clash != "":
		note = "%s changed. %s took the old one." % [Bind.label(listening).capitalize(), Bind.label(done.clash).capitalize()]
	_stop_listening(note)
	Kit.rev += 1
	_sfx("ui_ok")
	G.save_game()


func _stop_listening(note: String) -> void:
	listening = ""
	bind_note = note


func _start(new_game: bool) -> void:
	close_all()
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


## Buys it and puts it on, or changes in and out of what he owns.
func _good(id: String) -> void:
	if Goods.kind_of(id) == "hq" and Goods.price(id) < 0:
		return # finished: the page says so
	if Goods.has(id):
		if Time.get_ticks_msec() < fresh_until:
			return
		Goods.wear(id)
		_sfx("ui_ok")
	elif Goods.buy(id):
		fresh_until = Time.get_ticks_msec() + 900
		_sfx("money")
		view.bought(id)
	else:
		_sfx("ui_back")
		view.denied()
		return
	refresh()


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
	var best: Variant = _missions().get("_best_combo") if _missions() else null
	if best is int and not id.begins_with("score:"): # the line still running at the end counts, as it does for the medal
		data["combo"] = maxi(int(_run.combo), best)
	if id.begins_with("score:") and _missions():
		var m := _missions()
		var steps: Variant = m.call("medals_in", id.trim_prefix("score:")) if m.has_method("medals_in") else null
		data["score"] = int(m.get("score")) if m.get("score") != null else 0
		data["steps"] = steps if steps is Array and steps.size() == 3 else [15000, 60000, 150000]
		data["best"] = int((G.collectibles.get("sa_" + id.trim_prefix("score:"), {}) as Dictionary).get("best", 0))
	if not success:
		# A score attack does not go through Missions.fail(), so its last reason would be an old one.
		var why := "" if id.begins_with("score:") else Kit.supplied(_missions(), "fail_reason")
		data["reason"] = why if not why.is_empty() else (_bad_news if _bad_t > 0.0 else "")
	_pending = data
	_pending_t = maxf(RESULTS_DELAY, _hold_results)
	_hold_results = 0.0


## Who is hitting him, or "" when that is not certain: a wrong name is worse than none.
func _who_hit() -> String:
	if not is_instance_valid(G.player):
		return ""
	var at := G.player.global_position
	var names := {}
	for n in Kit.npcs(get_tree()):
		if not n is Node3D or (n as Node3D).global_position.distance_to(at) > 30.0 or n.get("hostile") == false:
			continue
		var kind := str(n.get("kind"))
		if kind.begins_with("ped"):
			continue
		names["Baron Voss" if kind == "boss" else ("Nova" if kind in ["enforcer", "drone", "cop", "gunship"] else "the Razorbacks")] = true
	if names.is_empty():
		for v in get_tree().get_nodes_in_group("vehicles"):
			if v is Node3D and (v as Node3D).global_position.distance_to(at) < 6.0:
				return "traffic"
	return str(names.keys()[0]) if names.size() == 1 else ""


## He is rolling on the ground, or nobody can tell.
func _landed() -> bool:
	var state: Variant = G.player.get("state") if is_instance_valid(G.player) else null
	return state == null or int(state) == 0


## Results wait out whatever is open, so pausing on the win cannot lose them.
func _tick_results(dt: float) -> void:
	_pending_t -= dt
	if _pending_t > 0.0 or _loading_blocks():
		return
	if not _landed() and _pending_t > -LANDING_WAIT and page == "" and G.state == "play":
		return
	var data := _pending
	if G.state == "title":
		_pending = {}
	elif page == "down" or G.hp <= 0.0:
		_queued_results = data
		_pending = {}
	elif page == "" and G.state == "play":
		_pending = {}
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


## True for input that belongs to the ride, not to this page: anything in the first moment, and repeats of keys held since.
func _stale(event: InputEvent) -> bool:
	if event is InputEventMouseMotion:
		return false
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if _guard_t > 0.0 and m.axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
			_axis_wait[0 if m.axis == JOY_AXIS_LEFT_X else 1] = absf(m.axis_value) > 0.4
		return _guard_t > 0.0
	var id := Bind.code(event)
	if id.is_empty():
		return _guard_t > 0.0
	if not event.is_pressed():
		_held.erase(id)
	elif _guard_t <= 0.0 and not event.is_echo():
		_held[id] = true
	return _guard_t > 0.0 or event.is_echo() and not _held.has(id)


func _input(event: InputEvent) -> void:
	if leaving:
		get_viewport().set_input_as_handled()
		return
	if Kit.watch_device(event) and page != "":
		_show_cursor()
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
	if _stale(event):
		get_viewport().set_input_as_handled()
		return
	if listening != "":
		get_viewport().set_input_as_handled()
		_hear(event)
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
			_pad_dir = Vector2i.ZERO
			return
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_UP: dir.y = -1
			JOY_BUTTON_DPAD_DOWN: dir.y = 1
			JOY_BUTTON_DPAD_LEFT: dir.x = -1
			JOY_BUTTON_DPAD_RIGHT: dir.x = 1
			JOY_BUTTON_A: accept = true
			JOY_BUTTON_LEFT_SHOULDER: set_tab(tab_index() - 1)
			JOY_BUTTON_RIGHT_SHOULDER: set_tab(tab_index() + 1)
			JOY_BUTTON_B: cancel = true
			JOY_BUTTON_START:
				# Straight back to the street from any depth.
				if page != "down" and not view._from_title():
					_sfx("ui_back")
					if page in ["settings", "binds"]:
						G.save_game()
					_resume()
				return
			_:
				cancel = page == "map" and event.is_action_pressed("map")
	else:
		var key: int = (event as InputEventKey).physical_keycode if event is InputEventKey else 0
		var down := event.is_pressed()
		if page in ["map", "settings", "shop", "howto"] and down and not event.is_echo() and (key == KEY_Q or key == KEY_E):
			set_tab(tab_index() + (1 if key == KEY_E else -1))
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
		if event is InputEventJoypadButton and page != "photo":
			_pad_dir = dir
			_repeat_t = 0.4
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
	if _axis_wait[i]:
		_axis_wait[i] = absf(e.axis_value) > 0.4
		return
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
	if page in ["map", "mission"] and view.map.get_global_rect().has_point(at):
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
	if b.button_index == MOUSE_BUTTON_LEFT and view.tab_at(at) >= 0:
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
		elif page == "map":
			# Pointing at a marker shows its card.
			var over: String = view.map.poi_at(local)
			for i in items.size():
				if not over.is_empty() and items[i].id == "mission:" + over and i != sel:
					sel = i
					_sfx("ui_move")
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
	if G.city and not loader.visible and not view.map.busy() and not view.map.ready_for(G.city):
		view.map.capture()
	var real := minf(delta / maxf(0.02, Engine.time_scale), 0.1)
	_guard_t = maxf(0.0, _guard_t - real)
	_down_t = maxf(0.0, _down_t - real)
	_bad_t = maxf(0.0, _bad_t - real)
	_hold_results = maxf(0.0, _hold_results - real)
	if not _pending.is_empty():
		_tick_results(minf(delta / maxf(0.02, Engine.time_scale), 0.1))
	if page != "":
		# Play may hold the pointer for the camera, and SLAMMED opens without leaving play.
		_show_cursor()
	if page in ["map", "mission"]:
		var dt := minf(delta, 0.05)
		var stick := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
		if stick != Vector2.ZERO:
			view.map.pan(stick * 620.0 * dt)
		var z := Kit.pad_axis(JOY_AXIS_TRIGGER_RIGHT) - Kit.pad_axis(JOY_AXIS_TRIGGER_LEFT)
		z += float(Input.is_physical_key_pressed(KEY_X)) - float(Input.is_physical_key_pressed(KEY_Z))
		if absf(z) > 0.2:
			view.map.zoom_by(1.0 + z * dt * 1.8)
	if listening != "":
		listen_t -= minf(delta, 0.1)
		if listen_t <= 0.0:
			_stop_listening("Nothing changed.")
	if G.state == "play":
		_clock += minf(delta / maxf(0.02, Engine.time_scale), 0.1)
		if _clock >= 1.0:
			G.collectibles["play_time"] = float(G.collectibles.get("play_time", 0.0)) + _clock
			_clock = 0.0
			if G.city and G.city.has_method("district_at") and is_instance_valid(G.player):
				var here: String = G.city.call("district_at", G.player.global_position)
				if not here.is_empty():
					G.collectibles["last_district"] = here
	var held := _axis_dir if _axis_dir != Vector2i.ZERO else _pad_dir
	if page == "" or held == Vector2i.ZERO:
		return
	_repeat_t -= delta / maxf(0.02, Engine.time_scale)
	if _repeat_t <= 0.0:
		_repeat_t = 0.12
		move(held.x, held.y)
