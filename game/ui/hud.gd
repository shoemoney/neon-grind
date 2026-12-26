class_name Hud
extends CanvasLayer
## In-game HUD. Listens to G signals; reads player, camera and groups for the world-space markers.

const Kit := preload("res://ui/ui_kit.gd")
const Minimap := preload("res://ui/hud_minimap.gd")
const Combo := preload("res://ui/hud_combo.gd")
const Hints := preload("res://ui/hints.gd")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const M := 36.0
const TOAST_TIME := 2.6
const TOAST_BUSY_TIME := 1.4 ## shorter while others wait
const TOAST_QUEUE := 5
## Words for a combo's worth. They build: a step says nothing if one as high was said in the last LADDER_REST seconds.
const MILESTONES := [[10000, "SOLID"], [25000, "FILTHY"], [60000, "DIAMOND"], [150000, "UNREAL"]]
const LADDER_REST := 90.0
const BEST_FROM := 5000 ## below this a new record is not news
const CALLOUT_TIME := 1.5
const TOAST_TOP := 40.0
const MAP_SIZE := 268.0
const BAR_W := 200.0 ## the bars at the top left; their names stand right of them, clear of the boss bar
const FRESH_TIME := 5.0 ## the objective card is full for this long after it changes, then slims down
const CASH_TIME := 4.0
const AMMO_TIME := 3.0
const MELEE := 5.5 ## metres; advice about a blow is stale past this
const STALE_AFTER := 1.2
const SPEECH_W := 800.0 ## between the left column and the toasts, the boss bar's width
const SPEECH_LINES := 2
const SPEECH_MAX := 5.0 ## seconds a page of speech may stay
const SPEECH_TAIL := 0.4 ## and this long after the voice has stopped
const STRIP_H := 42.0 ## speech in a boss fight: one line, under his bar
const TASK_Y := 102.0 ## the task of a boss fight, clear of his bar
const TASK_SIZE := 36
const TASK_TIME := 3.5
const WAY_INSET := 60.0 ## a target this close to the rim of the screen counts as out of view
const WAY_ARROW := 60.0
const WAY_NEAR := 5.0 ## metres; he is there
const PLATE := Color(0.008, 0.015, 0.035, 0.92)
const COMPACT_MAP := 0.72
const BOARD_LINE := "Legend Line: "
const THREAT_MAX := 2
const PRAISE_H := 84.0
const PEOPLE_NEAR := 30.0 ## metres; farther off a person is smaller than the marker
## Said by the trick list or plain to see: once is enough.
const OBVIOUS: PackedStringArray = ["Knocked down"]
const CALM_AFTER := 0.6 ## seconds of plain rolling before anything is offered again
const BANNER_WAIT := 4.0 ## seconds a word of praise may wait for a free place before it is old news

var root := Control.new()
var overlay := Control.new() ## balance arc, waypoint, reticle, prompt
var vitals := Control.new()
var cash := Control.new()
var mission := Control.new()
var boss := Control.new()
var feed := Control.new() ## toasts and subtitles
var minimap: Control = Minimap.new()
var combo: Control = Combo.new()
var hints: Node = Hints.new()

var hp_frac := 1.0
var hp_shown := 1.0
var special := 0.0
var overclock := false
var flow := 0 ## 0..3, read from the skater
var _flow_pulse := 0.0
var ammo := -1
var max_ammo := 0
var money := 0
var money_shown := 0.0
var money_delta := 0
var heat := 0
var mission_title := ""
var objective := ""
var objective_progress := -1.0
var timer := -1.0
var boss_title := ""
var boss_frac := -1.0
var toasts: Array[Dictionary] = [] ## waiting
var toast: Dictionary = {} ## the one on screen
var toast_t := 0.0
var callout := ""
var callout_t := 0.0
var waypoint_name := ""
var banner_max := 2 ## announcements on screen at once; bad news, fight cues and offers do not wait
var _praise: Dictionary = {} ## waiting: {text, step, t}
var _district_on := false
## 1 while he only rolls or stands: no fight, no line, no trick and none being loaded. Signs over the street, the way marker
## and offers show then. Read by Missions for the signs.
var calm := 0.0
var _rest_t := 0.0
var _tier := 0
var _peak := 0 ## highest step said lately
var _peak_t := 0.0 ## seconds until it may be said again
var _best_said := false ## NEW BEST, once per line
var callout_step := 0 ## how many of the four marks are lit
var _turf_pct: Dictionary = {}
var sub_speaker := ""
var sub_text := ""
var sub_time := 0.0
var _sub_pages: Array[PackedStringArray] = [] ## the line cut into pages of SPEECH_LINES
var _sub_page_t := 0.0 ## seconds each page gets
var _sub_age := 0.0
var _sub_voiced := false ## a voice is heard with it: the words go when the voice does
var _sub_strip := false
var _speech_y := 24.0
var boxes: Dictionary = {} ## widget -> the rect it last drew, for the layout test
var card_title := "" ## objective card, split into rows
var card_rows: Array[Dictionary] = [] ## {text, count, done}
var card_note := "" ## Legend Line best score
var _fresh := 0.0
var _card_k := 1.0 ## 1 full card, 0 slim
var _card_a := 0.0
var _row_flash: Dictionary = {}
var _boss_shown := 1.0
var _boss_a := 0.0
var _ammo_t := 0.0
var _ammo_a := 0.0
var _way_a := 0.0
var _way_want := Vector2.INF
var _way_lag := Vector2.ZERO
var _way_slide := 0.0
var _way_there := false
var _way_in := 1.0 ## 0 where the marker has just come up in a new place
var foe: Node3D ## the man a goal is about, when it is one: the marker stays on him through the fight
const MISS_TIME := 6.0
const HOLD_TIME := 0.5
var goal := {} ## a combo to bank: {need, row, now, best, missed}, for the card
var _goal_best := 0
var _missed := 0
var _miss_t := 0.0
var _hold_t := 0.0 ## the old card stands this long, ticked, before the next one
var way: Dictionary = {} ## the marker as last drawn: {edge, dir, at, behind, lines}
var _dt := 0.0
var _map_a := 1.0
var _stale_t := 0.0
var _prompt_a := 0.0
var _name_t := 0.0
var _prompt_show: Array = []
## Room for the money and for the stars above the toasts, 0..1. Each opens before the thing itself shows and closes after it.
var _cash_slot := 1.0
var _heat_slot := 1.0
var prompt_action := ""
var prompt_text := ""

var _rev := -1 ## Kit.rev these widgets were drawn at
var _time := 0.0
var _hurt := 0.0
var _fight_t := 0.0 ## seconds since combat was last seen, counted down
var threats: Array = []
var _hp_a := 1.0
var _heat_a := 1.0
var _cash_a := 1.0
var _cash_t := CASH_TIME
var _money_punch := 0.0
var _money_delta_t := 0.0
var _heat_flash := 0.0
var _manual_prompt: Array = []


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for c: Control in [overlay, combo, vitals, cash, mission, boss, minimap, feed]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(c)
	for c: Control in [overlay, combo, feed]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_place(vitals, Control.PRESET_TOP_LEFT, Rect2(M, M - 8, 420, 150))
	_place(cash, Control.PRESET_TOP_RIGHT, Rect2(-440 - M, M - 8, 440, 150))
	_place(mission, Control.PRESET_TOP_LEFT, Rect2(M, 172, 500, 240))
	_place(boss, Control.PRESET_CENTER_TOP, Rect2(-400, 22, 800, 72))
	_place(minimap, Control.PRESET_BOTTOM_LEFT, Rect2(M, -MAP_SIZE - M, MAP_SIZE, MAP_SIZE))
	minimap.pivot_offset = Vector2(0, MAP_SIZE)
	add_child(hints)
	overlay.draw.connect(_draw_overlay)
	vitals.draw.connect(_draw_vitals)
	cash.draw.connect(_draw_cash)
	mission.draw.connect(_draw_mission)
	boss.draw.connect(_draw_boss)
	feed.draw.connect(_draw_feed)
	combo.bank_arrived.connect(func() -> void:
		_money_punch = 1.0
		_redraw(cash))

	money = G.money
	money_shown = money
	heat = int(G.heat)
	special = G.special
	hp_frac = G.hp / maxf(1.0, G.max_hp)
	hp_shown = hp_frac

	G.combo_updated.connect(func(line: String, p: int, m: int) -> void:
		if combo.mode != "live":
			_tier = 0
			_best_said = false
		var book: Variant = G.player.get("tricks") if is_instance_valid(G.player) else null
		var paid: Variant = (book as Object).get("entries") if is_instance_valid(book) else null
		combo.set_combo(line, p, m, paid if paid is Array else [])
		_milestone(p * m))
	G.combo_banked.connect(func(total: int, _line: String) -> void:
		_milestone(total)
		_tier = 0
		if not goal.is_empty():
			_goal_best = maxi(_goal_best, total)
			if total < int(goal.need):
				_missed = total
				_miss_t = MISS_TIME
				_fresh = maxf(_fresh, 2.5)
		combo.bank(total))
	G.combo_lost.connect(func() -> void: combo.lose())
	G.bailed.connect(func() -> void: combo.lose())
	G.money_changed.connect(_on_money)
	G.hp_changed.connect(func(hp: float, mx: float) -> void:
		var f := hp / maxf(1.0, mx)
		if f < hp_frac:
			_hurt = 1.0
			_fight_t = 5.0
		hp_frac = f
		_redraw(vitals))
	G.special_changed.connect(func(v: float) -> void:
		special = v
		_redraw(vitals))
	G.overclock_changed.connect(func(on: bool) -> void:
		overclock = on
		_redraw(vitals))
	G.heat_changed.connect(func(level: int) -> void:
		if level > heat:
			_heat_flash = 2.0
		heat = level
		_redraw(cash))
	G.toast.connect(push_toast)
	G.subtitle.connect(func(speaker: String, t: String, duration: float) -> void:
		sub_speaker = speaker
		sub_text = t
		_page_speech(duration)
		_redraw(feed))
	G.mission_started.connect(func(_id: String, title: String) -> void:
		mission_title = title
		objective = ""
		objective_progress = -1.0
		timer = -1.0
		card_note = ""
		_split_objective())
	G.mission_objective.connect(func(t: String, p: float) -> void:
		if t.is_empty():
			# How an aborted mission signs off: drop the whole panel.
			mission_title = ""
			timer = -1.0
			card_note = ""
		objective = t
		objective_progress = p
		_split_objective())
	G.mission_timer.connect(func(s: float) -> void:
		timer = s
		_redraw(mission))
	G.mission_finished.connect(func(_id: String, _title: String, _ok: bool, _reward: int) -> void:
		mission_title = ""
		objective = ""
		objective_progress = -1.0
		timer = -1.0
		card_note = ""
		_split_objective())
	G.boss_hp.connect(func(title: String, f: float) -> void:
		if boss_frac < 0.0:
			_boss_shown = f
		if f >= 0.0:
			boss_title = title
		boss_frac = f
		if f >= 0.0 and sub_time > SPEECH_TAIL and not _sub_strip: # his bar comes up in the middle of a line: that goes on in the strip
			_page_speech(sub_time - SPEECH_TAIL)
		_redraw(boss))
	G.waypoint_changed.connect(func(on: bool, pos: Vector3) -> void:
		minimap.waypoint_active = on
		minimap.waypoint = pos
		if not foe:
			_way_want = Vector2.INF
			_way_lag = Vector2.ZERO
		waypoint_name = _place_name(pos) if on else "")
	G.turf_changed.connect(func(district: String, control: float) -> void:
		var pct := roundi(control * 100)
		if pct == _turf_pct.get(district, 0):
			return
		_turf_pct[district] = pct
		push_toast("%s  %d%% YOURS" % [district.to_upper(), pct], "good"))
	G.collected.connect(func(kind: String, count: int, total: int) -> void:
		push_toast("%s  %d / %d" % [kind.to_upper(), count, total], "good"))
	G.enemy_downed.connect(func(kind: String, _pos: Vector3) -> void:
		_fight_t = 5.0
		if kind == "boss" or kind == "enforcer":
			push_toast("%s DOWN" % kind.to_upper(), "good"))
	G.air_ended.connect(func(air: float, height: float) -> void:
		if air >= 1.2:
			push_toast("AIR %.1fs   %.1f m" % [air, height], "info"))
	G.game_state_changed.connect(func(s: String) -> void:
		visible = s == "play"
		if s == "play":
			_cash_t = CASH_TIME
			_fresh = FRESH_TIME
			root.modulate.a = 0.0
		if s == "title":
			reset())
	visible = G.state == "play"


func _place(c: Control, preset: Control.LayoutPreset, r: Rect2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = r.position.x
	c.offset_top = r.position.y
	c.offset_right = r.end.x
	c.offset_bottom = r.end.y


func reset() -> void:
	toasts.clear()
	toast = {}
	callout_t = 0.0
	_praise = {}
	_peak = 0
	_peak_t = 0.0
	_turf_pct.clear()
	sub_time = 0.0
	mission_title = ""
	objective = ""
	boss_frac = -1.0
	card_note = ""
	_hold_t = 0.0
	_goal_best = 0
	_miss_t = 0.0
	_split_objective()
	hints.current = ""
	combo._reset()
	for c: Control in [combo, mission, boss, feed]:
		c.queue_redraw()


## Contextual prompt from any system; empty action clears it.
func set_prompt(action: String, label: String) -> void:
	_manual_prompt = [] if action.is_empty() else [action, label]


## One toast shows at a time. Messages that differ only in numbers merge; bad news jumps the queue.
func push_toast(t: String, kind: String) -> void:
	# The failure page is about to say this, with the retry on a button.
	if t.contains("  Retry: hold"):
		return
	# The Legend Line announcement belongs on its card, not in a second corner.
	if t.begins_with(BOARD_LINE) and t.contains("  best "):
		card_note = _best_note(t.get_slice("  best ", 1))
		_fresh = FRESH_TIME
		return
	if in_combat() and (OBVIOUS.has(t) or combo.mode == "live" and Array(combo.tricks).any(func(s: String) -> bool: return s.to_upper() == t.to_upper())):
		return
	var key := _toast_key(t)
	if not toast.is_empty() and toast.key == key:
		toast.text = t
		toast_t = minf(toast_t, 0.3)
		_redraw(feed)
		return
	for q in toasts:
		if q.key == key:
			q.text = t
			return
	var entry := {"text": t, "kind": kind, "key": key}
	if kind == "bad":
		toasts.push_front(entry)
	else:
		toasts.append(entry)
	if toasts.size() > TOAST_QUEUE:
		toasts.pop_at(1 if toasts[0].kind == "bad" else 0)
	if toast.is_empty():
		_next_due_toast() # not simply the first: small talk may be waiting for the fight to end
	_redraw(feed)


## Small talk waits until the trick line has been banked; warnings and fight cues never wait.
func _hold_toast(entry: Dictionary) -> bool:
	if entry.kind == "bad":
		return false
	if in_combat():
		# One voice at a time: while men come at him and somebody talks, only a warning gets a word in.
		if not threats.is_empty() and sub_time > 0.0 and G.settings.get("subtitles", true) and not str(entry.text).begins_with("BLOCKED"):
			return true
		# Fight cues are written in capitals; the daily list, turf income and turf won can wait.
		return entry.text != str(entry.text).to_upper() and not str(entry.text).begins_with("BLOCKED") or str(entry.text).ends_with("% YOURS")
	return combo.mode == "live" or callout_t > 0.0 or banners("toast") >= banner_max


## How many announcements are up, not counting `but`.
func banners(but: String) -> int:
	var up := {"speech": sub_time > 0.0 and G.settings.get("subtitles", true), "toast": not toast.is_empty(), "callout": callout_t > 0.0, "tip": _prompt_a > 0.0 or hints.current != "", "district": _district_on}
	up.erase(but)
	return up.values().count(true)


static func _best_note(s: String) -> String:
	# "1,200, silver at 4,500": only a comma with a space after it splits.
	var score := s.get_slice(", ", 0).strip_edges().replace(",", "")
	var next := s.substr(s.find(", ") + 2).strip_edges() if s.contains(", ") else ""
	var out := "First run" if score == "0" else "Best " + (Kit.num_str(int(score)) if score.is_valid_int() else score)
	# "gold needs 2,260 more" reads as if this run were that far: name the mark itself.
	var words := next.split(" ", false)
	if words.size() == 4 and words[1] == "needs" and words[3] == "more" and score.is_valid_int():
		next = "%s at %s" % [words[0], Kit.num_str(int(score) + int(words[2].replace(",", "")))]
	return out if next.is_empty() else out + "  ·  " + next.left(1).to_upper() + next.substr(1)


## Splits an objective into a title and rows of {text, count, done}. "\n" separates goals; a trailing "a/b" is progress.
static func parse_objective(title: String, s: String) -> Dictionary:
	var rows: Array[Dictionary] = []
	if s.begins_with(BOARD_LINE):
		var parts := s.trim_prefix(BOARD_LINE).split("  ", false)
		var labels := {"grind": "Grind", "air": "Air time", "points": "Hit the marks"}
		var open := 0
		var note := ""
		for i in range(1, parts.size()):
			var words := parts[i].strip_edges().split(" ", false)
			if words.size() > 1 and words[0].to_lower() == "best":
				note = _best_note(parts[i].strip_edges().substr(5)) # a fact, not a goal
				continue
			if words.size() < 2 or not words[1].contains("/"):
				rows.append({"text": parts[i].strip_edges(), "count": "", "done": false})
				continue
			var row := _count_row(str(labels.get(words[0], words[0].capitalize())), words[1], words[2] if words.size() > 2 else "")
			open += 0 if row.done else 1
			if words[0] == "score":
				row = _run_row(words[1])
			rows.append(row)
		if open == 0:
			rows.append({"text": "Land it clean to bank the line", "count": "", "done": false})
		return {"title": parts[0].strip_edges() if not parts.is_empty() else title, "rows": rows, "note": note}
	for line in s.split("\n", false):
		var at := line.rfind(" ")
		if at > 0 and line.substr(at + 1).contains("/") and line.substr(at + 1).replace("/", "").replace(".", "").is_valid_int():
			rows.append(_count_row(line.left(at).strip_edges(), line.substr(at + 1), ""))
		else:
			rows.append({"text": line.strip_edges(), "count": "", "done": false})
	return {"title": title, "rows": rows}


static func _count_row(label: String, count: String, unit: String) -> Dictionary:
	var have := float(count.get_slice("/", 0))
	var need := float(count.get_slice("/", 1))
	var done := need > 0.0 and have >= need
	var shown := count.get_slice("/", 1) if done else count.get_slice("/", 0) + " / " + count.get_slice("/", 1)
	return {"text": label, "count": shown + (" " + unit if not unit.is_empty() else ""), "done": done}


## The score of a Legend Line counts the seconds still left, so it sinks again while he rides: shown as what it is,
## never ticked. `count` is "now/target".
static func _run_row(count: String) -> Dictionary:
	var have := int(count.get_slice("/", 0))
	var need := int(count.get_slice("/", 1))
	return {"text": "This run", "count": "%s / %s" % [Kit.num_str(have), Kit.num_str(need)], "done": false, "reached": have >= need}


## A goal row is "open", "held" (enough right now, and a fall still takes it away) or "done" (his for good).
## `bank` is the combo goal the row stands for, if any.
static func row_state(row: Dictionary, bank: Dictionary = {}) -> String:
	if row.done:
		return "done"
	return "held" if row.get("reached", false) or not bank.is_empty() and bank.now >= bank.need else "open"


## The score of a run says in words which of the two it is: a number over its target looked finished.
static func row_label(row: Dictionary) -> String:
	if row.text == "This run":
		return {"held": "Not banked", "done": "Banked"}.get(row_state(row), row.text)
	return row.text


func _split_objective() -> void:
	if _hold_t > 0.0:
		return
	var before := card_title
	var old := card_rows
	var card := parse_objective(mission_title, objective)
	card_title = str(card.title)
	card_rows = card.rows
	if card.get("note", "") != "":
		card_note = card.note
	if objective.is_empty() and mission_title.is_empty():
		_fresh = 0.0
	var changed := before != card_title or old.size() != card_rows.size()
	for i in card_rows.size():
		if not changed and old[i].text != card_rows[i].text:
			changed = true
		if not changed and card_rows[i].done and not old[i].done:
			_row_flash[i] = 1.0
			_fresh = maxf(_fresh, 2.0)
	if changed:
		_fresh = FRESH_TIME
		_row_flash.clear()
	_redraw(mission)


func has_toast(t: String) -> bool:
	return toast.get("text", "") == t or toasts.any(func(q: Dictionary) -> bool: return q.text == t)


func _toast_key(t: String) -> String:
	var out := ""
	for ch in t:
		if not (ch >= "0" and ch <= "9"):
			out += ch
	return out


## First in the queue that need not wait: a fight cue passes small talk.
func _next_due_toast() -> void:
	for i in toasts.size():
		if not _hold_toast(toasts[i]):
			toasts.push_front(toasts.pop_at(i))
			_next_toast()
			return


func _next_toast() -> void:
	toast = {} if toasts.is_empty() else toasts.pop_front()
	toast_t = 0.0
	_stale_t = 0.0


func _milestone(total: int) -> void:
	var was := _tier
	while _tier < MILESTONES.size() and total >= MILESTONES[_tier][0]:
		_tier += 1
	var best: bool = not _best_said and G.best_combo >= BEST_FROM and total > G.best_combo
	if best:
		_best_said = true
	elif _tier == was or _tier <= _peak and _peak_t > 0.0:
		return
	_praise = {"text": "NEW BEST" if best else str(MILESTONES[_tier - 1][1]), "step": _tier, "t": BANNER_WAIT}
	_say_praise()
	if _tier >= _peak or _peak_t <= 0.0:
		_peak = _tier
		_peak_t = LADDER_REST
	_redraw(feed)


func _say_praise() -> void:
	if _praise.is_empty() or in_combat() or compact() or banners("callout") >= banner_max:
		return
	callout = _praise.text
	callout_step = _praise.step
	callout_t = CALLOUT_TIME
	_praise = {}
	_redraw(feed)


## What the waypoint points at: a mission, job or named mark close to it, else the district.
func _place_name(pos: Vector3) -> String:
	var m := get_tree().get_first_node_in_group("missions")
	var given := Kit.supplied(m, "waypoint_label")
	if not given.is_empty():
		return given.to_upper()
	var shop: Variant = (G.city.get("marks") as Dictionary).get("shop") if G.city and G.city.get("marks") is Dictionary else null
	if shop is Vector3 and (shop as Vector3).distance_to(pos) < 4.0:
		return "SHOP"
	if m:
		for method: String in ["list", "list_jobs"]:
			if not m.has_method(method):
				continue
			for row: Dictionary in m.call(method):
				if row.has("pos") and row.get("unlocked", true) and not row.get("done", false) and not str(row.get("id", "")).begins_with("daily_") and (row.pos as Vector3).distance_to(pos) < 4.0:
					return str(row.get("title", row.get("name", ""))).to_upper()
	if G.city:
		var names := {"hq": "SHOE HQ", "shop": "SHOP", "yard": "THE YARD", "heights": "CHROME HEIGHTS", "boss_arena": "VOSS TERRACE", "plaza": "DIAMOND PLAZA", "cut": "THE CUT", "neon_row": "NEON ROW", "mega_top": "MEGA RAMP"}
		var marks: Variant = G.city.get("marks")
		if marks is Dictionary:
			for id: String in names:
				if (marks as Dictionary).has(id) and (marks[id] as Vector3).distance_to(pos) < 4.0:
					return names[id]
		if G.city.has_method("district_at"):
			return str(G.city.call("district_at", pos)).to_upper()
	return ""


func _on_money(amount: int, delta: int) -> void:
	money = amount
	# Every knock-down pays: in a fight the sum adds up and shows once when it is over.
	var adding := _money_delta_t > 0.0
	money_delta = money_delta + delta if adding else delta
	_money_delta_t = 2.2
	_cash_t = CASH_TIME
	_redraw(cash)


func _input(event: InputEvent) -> void:
	Kit.watch_device(event)
	_follow_device()


## Every drawn key follows the hands in the same frame, whoever noticed the change first: this, a menu, or a new binding.
func _follow_device() -> void:
	if _rev == Kit.rev:
		return
	_rev = Kit.rev
	for c: Control in [vitals, cash, mission, feed, overlay, combo]:
		c.queue_redraw()


var _due: Array[CanvasItem] = []

## Godot draws what was asked for after every physics step, up to eight times a frame. What physics changes waits for the frame.
func _redraw(part: CanvasItem) -> void:
	if not Engine.is_in_physics_frame():
		part.queue_redraw()
	elif part not in _due:
		_due.append(part)


func _process(delta: float) -> void:
	for part in _due:
		part.queue_redraw()
	_due.clear()
	# Kept apart from `visible`, which the game toggles: any open menu page hides the widgets.
	var m := get_tree().get_first_node_in_group("menus")
	var view: Variant = m.get("view") if m else null
	root.visible = m == null or not m.call("is_open")
	if not visible or get_tree().paused:
		return
	var dt := minf(delta / maxf(0.02, Engine.time_scale), 0.1)
	_time += dt
	_dt = dt
	_follow_device()
	# It waits out of sight until the page just left is gone: no words of both on the screen.
	var card: Variant = m.get("loader") if m else null
	var going := view != null and float(view.call("leftover")) > 0.05 or card != null and (card as CanvasItem).visible
	root.modulate.a = move_toward(root.modulate.a, 1.0, dt * 7.0) if root.visible and not going else 0.0
	combo.small = compact()
	combo.fight = in_combat()
	combo.most = 0 if combo.fight else (1 if combo.small else combo.ROWS)
	combo.tick(dt)
	# The score never moves, but it goes glassy while the camera has him behind it.
	combo.self_modulate.a = move_toward(combo.self_modulate.a, 0.4 if combo.mode != "idle" and _behind(combo.bounds) else 1.0, dt * 5.0)
	_follow_foe()
	_context(dt)
	_name_t -= dt
	if _name_t <= 0.0 and minimap.waypoint_active:
		# The label may be set just after the marker moves.
		_name_t = 0.3
		waypoint_name = _place_name(minimap.waypoint)
	_tick_calm(dt)
	hints.tick(dt, in_combat(), banners("tip") >= (1 if in_combat() else banner_max))
	var quiet: bool = combo.mode == "idle" and not in_combat()
	var free := callout_t <= 0.0 and banners("district") < banner_max
	_district_on = minimap.district_t > 0.0 and quiet and (_district_on or free)
	minimap.tick(dt, combo.mode != "idle" or _fresh > FRESH_TIME - 2.5 and not card_rows.is_empty() or quiet and not _district_on and not free)
	overlay.queue_redraw()
	var redraw_vitals := _hurt > 0.0 or overclock or special >= 0.999 or absf(hp_shown - hp_frac) > 0.002
	_hurt = maxf(0.0, _hurt - dt * 2.5)
	hp_shown = move_toward(hp_shown, hp_frac, dt * 0.6)
	var level: Variant = G.player.get("flow") if is_instance_valid(G.player) else null
	var now := clampi(int(level), 0, 3) if level != null else 0
	if now != flow:
		_flow_pulse = 1.0 if now > flow else 0.0
		flow = now
		redraw_vitals = true
	if _flow_pulse > 0.0:
		_flow_pulse = maxf(0.0, _flow_pulse - dt * 2.0)
		redraw_vitals = true
	var c := get_tree().get_first_node_in_group("combat")
	if c:
		var a: Variant = c.get("ammo")
		var am: Variant = c.get("max_ammo")
		if a != null and am != null and (int(a) != ammo or int(am) != max_ammo):
			ammo = int(a)
			max_ammo = int(am)
			_ammo_t = AMMO_TIME
			redraw_vitals = true
	if redraw_vitals:
		_redraw(vitals)
	if absf(money_shown - money) > 0.5 or _money_punch > 0.0 or _money_delta_t > 0.0 or _heat_shown() or _heat_flash > 0.0:
		money_shown = lerpf(money_shown, money, 1.0 - exp(-9.0 * dt))
		if absf(money_shown - money) < 1.0:
			money_shown = money
		_money_punch = maxf(0.0, _money_punch - dt * 4.0)
		if not in_combat():
			_money_delta_t = maxf(0.0, _money_delta_t - dt)
		_heat_flash = maxf(0.0, _heat_flash - dt)
		_redraw(cash)
	var feed_dirty: bool = callout_t > 0.0 or minimap.district_t > 0.0
	if in_combat():
		callout_t = minf(callout_t, 0.12) # praise steps back the moment they come at him
	callout_t = maxf(0.0, callout_t - dt)
	if not _praise.is_empty():
		_praise.t -= dt
		if _praise.t <= 0.0:
			_praise = {}
		_say_praise()
	_peak_t = maxf(0.0, _peak_t - dt)
	if toast.is_empty():
		_next_due_toast()
	else:
		toast_t += dt
		_drop_stale(dt)
		if toast_t > _toast_life():
			toast = {}
			_next_due_toast()
		feed_dirty = true
	if sub_time > 0.0:
		sub_time -= dt
		_sub_age += dt
		var heard := _voice_on()
		if _sub_voiced and not heard:
			sub_time = minf(sub_time, SPEECH_TAIL)
		_sub_voiced = heard
		feed_dirty = true
	_speech_y = Kit.glide(_speech_y, 24.0 + 82.0 * _boss_a, 22.0, dt) if sub_time > 0.0 else 24.0 + 82.0 * _boss_a
	_tick_card(dt)
	if in_combat() and not _sub_strip and sub_time > SPEECH_TAIL: # a fight starts in the middle of a line: it shrinks to the strip
		_page_speech(sub_time - SPEECH_TAIL)
	if boss_frac >= 0.0 or _boss_a > 0.0:
		_boss_a = move_toward(_boss_a, 1.0 if boss_frac >= 0.0 else 0.0, dt * 6.0)
		_boss_shown = move_toward(_boss_shown, maxf(0.0, boss_frac), dt * 0.35)
		_redraw(boss)
	if feed_dirty:
		_redraw(feed)
	if timer >= 0.0 and timer < 10.0:
		_redraw(mission)


## The bank goal of the running step. Story gives the points and the row; what the line is worth right now is known here.
func _tick_goal(dt: float) -> void:
	_miss_t = maxf(0.0, _miss_t - dt)
	var m := get_tree().get_first_node_in_group("missions")
	var need: Variant = m.get("combo_goal") if m else null
	var next := {}
	if need != null and int(need) > 0 and not card_rows.is_empty():
		var row: Variant = m.get("combo_row")
		var live: int = combo.points * combo.mult if combo.mode == "live" else 0
		if live > 0:
			_miss_t = 0.0 # the next try is what counts
		next = {"need": int(need), "row": clampi(int(row) if row != null else 0, 0, card_rows.size() - 1), "now": live, "best": _goal_best, "missed": _missed if _miss_t > 0.0 else 0}
	else:
		_goal_best = 0
		_miss_t = 0.0
	if next != goal:
		goal = next
		_redraw(mission)


## The line under a combo goal's bar.
static func goal_line(g: Dictionary) -> String:
	if g.now >= g.need:
		return "Land it clean"
	if g.now > 0:
		return "%s to go" % Kit.num_str(g.need - g.now)
	if g.missed > 0:
		return "%s. %s short" % [Kit.num_str(g.missed), Kit.num_str(maxi(0, g.need - g.missed))]
	return "Your best" if g.best > 0 else "In one line"


## The number at the right of that line. After a miss the words have said it.
static func goal_sum(g: Dictionary) -> String:
	if g.missed > 0 and g.now <= 0:
		return Kit.num_str(g.need)
	if g.now >= g.need:
		return Kit.num_str(g.now)
	return "%s / %s" % [Kit.num_str(g.now if g.now > 0 else g.best), Kit.num_str(g.need)]


## A small warm word where the score stands, for a first time. Call it before the next objective: the goal on the card is
## ticked and stands for a moment first.
func cheer(word: String, line: String = "") -> void:
	combo.cheer(word, line)
	for i in card_rows.size():
		if not card_rows[i].done:
			card_rows[i].done = true
			_row_flash[i] = 1.0
			_hold_t = HOLD_TIME
			_fresh = maxf(_fresh, 2.0)
			_redraw(mission)
			break


func _tick_card(dt: float) -> void:
	if _hold_t > 0.0:
		_hold_t -= dt
		if _hold_t <= 0.0:
			_split_objective()
	_tick_goal(dt)
	var full := not objective.is_empty() or not mission_title.is_empty()
	# A free-roam pointer to the next job is read once; the waypoint and the map keep it after that.
	if mission_title.is_empty() and timer < 0.0 and objective_progress < 0.0 and (_fresh <= 0.0 or in_combat()):
		full = false
	var a := move_toward(_card_a, 1.0 if full else 0.0, dt * 7.0)
	_fresh = maxf(0.0, _fresh - dt)
	var k := Kit.glide(_card_k, 1.0 if _fresh > 0.0 else 0.0, 16.0, dt)
	if a != _card_a or k != _card_k or not _row_flash.is_empty():
		_card_a = a
		_card_k = k
		for i: int in _row_flash.keys():
			_row_flash[i] -= dt * 2.0
			if _row_flash[i] <= 0.0:
				_row_flash.erase(i)
		_redraw(mission)


## Advice about a blow goes once the player has skated out of reach.
func _drop_stale(dt: float) -> void:
	if not str(toast.text).begins_with("BLOCKED") or not is_instance_valid(G.player):
		return
	var near: float = hints._nearest_foe(G.player.global_position)
	_stale_t = _stale_t + dt if near > MELEE else 0.0
	if _stale_t > STALE_AFTER:
		toast_t = maxf(toast_t, _toast_life() - 0.2)


## What a widget covers, in HUD space.
func _box(id: String, of: Control, r: Rect2) -> void:
	boxes[id] = Rect2(of.position + r.position * of.scale, r.size * of.scale)


func in_combat() -> bool:
	return boss_frac >= 0.0 or not threats.is_empty() or _fight_t > 0.0


func _tick_calm(dt: float) -> void:
	var p: Node3D = G.player if is_instance_valid(G.player) else null
	var state: Variant = p.get("state") if p else null
	var load_: Variant = p.get("crouch") if p else null
	var plain := (state == null or int(state) == 0) and (load_ == null or float(load_) < 0.02)
	_rest_t = _rest_t + dt if plain and combo.mode != "live" and not in_combat() else 0.0
	calm = move_toward(calm, float(_rest_t > CALM_AFTER), dt * (4.0 if _rest_t > CALM_AFTER else 9.0))


## Fades what the moment does not need: money in a fight unless it moved, full HP and zero heat when free.
func _context(dt: float) -> void:
	_fight_t = maxf(0.0, _fight_t - dt)
	var c := get_tree().get_first_node_in_group("combat")
	var list: Variant = c.get("threats") if c else null
	threats = list if list is Array else []
	var fight := in_combat()
	# Full is what the number reads, so a sliver of regen does not keep the bar up.
	var hurt := hp_frac * G.max_hp <= G.max_hp - 1.0
	var hp_a := move_toward(_hp_a, 1.0 if hurt or boss_frac >= 0.0 or not threats.is_empty() else 0.0, dt * 4.0)
	var hot := _heat_shown() or _heat_flash > 0.0
	_heat_slot = _slot(_heat_slot, hot or _heat_a > 0.0, toast.is_empty(), dt)
	var heat_a := move_toward(_heat_a, 1.0 if hot and _heat_slot >= 1.0 else 0.0, dt * 4.0)
	if not fight:
		_cash_t = maxf(0.0, _cash_t - dt)
	_ammo_t = maxf(0.0, _ammo_t - dt)
	var paid := not fight and (_money_delta_t > 0.0 or _cash_t > 0.0)
	_cash_slot = _slot(_cash_slot, paid or _cash_a > 0.0, toast.is_empty() and _heat_a <= 0.0, dt)
	var cash_a := move_toward(_cash_a, 1.0 if paid and _cash_slot >= 1.0 else 0.0, dt * 4.0)
	var ammo_a := move_toward(_ammo_a, 1.0 if _ammo_t > 0.0 or fight or (max_ammo > 0 and ammo < max_ammo) else 0.0, dt * 4.0)
	if ammo_a != _ammo_a:
		_ammo_a = ammo_a
		_redraw(vitals)
	# In a fight the arrows do the pointing and the map goes.
	_map_a = move_toward(_map_a, 0.0 if fight else (0.7 if combo.mode == "live" else 1.0), dt * 3.0)
	minimap.modulate.a = _map_a
	minimap.visible = _map_a > 0.01
	minimap.scale = Vector2.ONE * lerpf(0.9, 1.0, clampf(_map_a / 0.7, 0.0, 1.0)) * (_map_size() / MAP_SIZE)
	_way_a = move_toward(_way_a, _way_goal(fight), dt * 8.0)
	if hp_a != _hp_a:
		_hp_a = hp_a
		_redraw(vitals)
	if heat_a != _heat_a or cash_a != _cash_a:
		_heat_a = heat_a
		_cash_a = cash_a
		_redraw(cash)


## What stands below moves aside first; with nothing there the room is simply open.
func _slot(now: float, open: bool, empty: bool, dt: float) -> float:
	return float(open) if empty else move_toward(now, float(open), dt * 8.0)


func _toast_y() -> float:
	return TOAST_TOP + 86.0 * smoothstep(0.0, 1.0, _cash_slot) + 62.0 * smoothstep(0.0, 1.0, _heat_slot)


## In a fight only the man the goal is about is marked. In a line or a trick nothing is, unless a clock runs: then he has
## to know where while he skates. It is there or not: faint words on a wall full of paint cannot be read.
func _way_goal(fight: bool) -> float:
	if boss_frac >= 0.0:
		return 0.0
	if not foe and minimap.waypoint_active and is_instance_valid(G.player):
		_way_there = G.player.global_position.distance_to(minimap.waypoint) < WAY_NEAR + (1.5 if _way_there else 0.0)
		if _way_there:
			return 0.0
	if foe and (fight or _rest_t > CALM_AFTER):
		return 1.0
	if fight or boxes.has("reticle"):
		return 0.0
	return 1.0 if _rest_t > CALM_AFTER or timer >= 0.0 else 0.0


func compact() -> bool:
	return bool(G.settings.get("hud_compact", false))


## Side of the small map as it stands on screen.
func _map_size() -> float:
	return MAP_SIZE * (COMPACT_MAP if compact() else 1.0)


func _follow_foe() -> void:
	var m := get_tree().get_first_node_in_group("missions")
	var v: Variant = m.get("waypoint_foe") if m else null
	# Validity first: typed assignment errors on a freed target.
	foe = v if is_instance_valid(v) and v is Node3D and v.get("alive") != false and v.is_inside_tree() else null
	if foe:
		minimap.waypoint = foe.global_position


## The two most urgent off-screen attackers, on an ellipse out near the screen edge.
func _draw_threats() -> void:
	var view := overlay.size
	var centre := view * 0.5
	var radius := view * Vector2(0.43, 0.39)
	var sorted := threats.filter(func(t: Variant) -> bool: return t is Dictionary and (t as Dictionary).has("pos"))
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.get("urgency", 0.5)) > float(b.get("urgency", 0.5)))
	var drawn := 0
	for t: Dictionary in sorted:
		if drawn >= THREAT_MAX:
			break
		var world: Vector3 = t.pos
		var p := _screen(world + Vector3.UP)
		if not G.camera.is_position_behind(world) and Rect2(Vector2.ZERO, view).grow(-40).has_point(p):
			continue
		drawn += 1
		var dir := (p - centre).normalized()
		var at := centre + dir / Vector2(dir.x / radius.x, dir.y / radius.y).length()
		# Never on a widget: come in towards the middle until it is clear.
		var reach := Rect2(-46, -46, 92, 92)
		for i in 24:
			var spot := Rect2(at + reach.position, reach.size)
			if not combo.zone().intersects(spot) and not boxes.values().any(func(b: Rect2) -> bool: return b.intersects(spot)):
				break
			at -= dir * 20.0
		_box("threat%d" % drawn, overlay, Rect2(at + reach.position, reach.size))
		var urgency := clampf(float(t.get("urgency", 0.5)), 0.0, 1.0)
		var s := (20.0 + 12.0 * urgency) * (1.0 + 0.2 * urgency * sin(_time * (8.0 + 10.0 * urgency)))
		var side := dir.orthogonal()
		var arrow := PackedVector2Array([at + dir * s, at - dir * s * 0.55 + side * s * 0.85, at - dir * s * 0.15, at - dir * s * 0.55 - side * s * 0.85])
		Kit.outline(overlay, arrow, Color(0, 0, 0, 0.85), 7.0)
		overlay.draw_colored_polygon(arrow, Color("ffd23c").lerp(Color("ff2438"), urgency))
		Kit.outline(overlay, arrow, Kit.WHITE, 2.0)


func _draw_vitals() -> void:
	var ci := vitals
	var frame := Rect2(0, 0, 112, 99)
	var pts := Kit.diamond_points(frame)
	ci.draw_colored_polygon(pts, Kit.GLASS)
	ci.draw_texture_rect(LOGO, Rect2(19, 5, 76, 76), false)
	var ring := Kit.BLUE
	if overclock:
		ring = Kit.BLUE.lerp(Kit.WHITE, 0.5 + 0.5 * sin(_time * 14.0) * Kit.flash)
	if _hurt > 0.0:
		ring = ring.lerp(Kit.BAD, _hurt)
	Kit.outline(ci, pts, ring, 5.0 if overclock or _hurt > 0.0 else 3.0)
	_box("badge", vitals, frame)
	var x := 124.0
	for id: String in ["special", "key", "hp", "row3"]:
		boxes.erase(id)
	# Three rows that never move or go: overclock, health, then coins and flow. Riding and fighting read the same.
	var full := special >= 0.999
	var glow := 0.5 + 0.5 * sin(_time * 7.0) * Kit.flash
	var bar := Rect2(x, 10, BAR_W, 16)
	var label_x := x + BAR_W + 20.0
	if full and not overclock:
		# Full: the bar turns into the button and says what the key does.
		var gw := Kit.glyph(ci, Vector2(x, 18), "overclock", 32)
		_box("key", vitals, Rect2(x, 2, gw, 32))
		bar = Rect2(x + gw + 10.0, 3, BAR_W - 10.0 - gw, 30)
		ci.draw_colored_polygon(Kit.bar_points(bar), Kit.BLUE.lerp(Kit.WHITE, 0.1 + 0.35 * glow))
		var word := Kit.fit("READY", 24, bar.size.x - 24.0, Kit.NUM)
		Kit.text(ci, Vector2(bar.get_center().x + 3, 18 + Kit.fs(word) * 0.35), "READY", word, Kit.INK, Kit.NUM, 1, 0.0)
	else:
		Kit.bar(ci, bar, special, Kit.BLUE.lerp(Kit.WHITE, 0.2 + 0.4 * glow) if overclock else Kit.BLUE, Color(0.02, 0.04, 0.08, 0.72), 3)
		Kit.outline(ci, Kit.bar_points(bar), Color(1, 1, 1, 0.28), 1.0)
	var ow := Kit.text(ci, Vector2(label_x, 18 + Kit.fs(20) * 0.36), "OVERCLOCK", 20, Kit.SKY, Kit.NUM)
	_box("special", vitals, Rect2(bar.position, Vector2(label_x + ow - bar.position.x, bar.size.y)))
	var low := hp_frac <= 0.3
	var ink := Kit.BAD if low else Kit.WHITE
	var hp := Rect2(x, 46, BAR_W, 16)
	Kit.bar(ci, hp, hp_shown, Color(Kit.BAD, 0.9), Color(0.02, 0.04, 0.08, 0.75))
	ci.draw_colored_polygon(Kit.bar_points(Rect2(hp.position, Vector2(maxf(1.0, hp.size.x * minf(hp_frac, hp_shown)), hp.size.y))), ink)
	for i in range(1, 5):
		var sx := hp.position.x + hp.size.x * i / 5.0
		ci.draw_line(Vector2(sx + hp.size.y * Kit.SLANT, hp.position.y), Vector2(sx, hp.end.y), Color(0.01, 0.02, 0.04, 0.9), 2.0)
	var tw := Kit.text(ci, Vector2(label_x, 54 + Kit.fs(22) * 0.36), "HP %d" % ceili(hp_frac * G.max_hp) + ("!" if low else ""), 22, ink, Kit.NUM, 0, 0.7)
	_box("hp", vitals, Rect2(x, 54 - Kit.fs(22) * 0.42, label_x - x + tw, Kit.fs(22) * 0.84))
	var cy := 90.0
	var fx := x
	# Coin blaster: two shells and a count. No $: that sign is for money alone.
	if max_ammo > 0:
		var c := Vector2(fx + 13.0, cy)
		var coin_ink := Kit.WHITE if ammo > 0 else Kit.BAD
		for side: float in [-7.5, 7.5]:
			var x0 := c.x + side - 5.0
			var hull := PackedVector2Array([Vector2(x0, c.y + 6), Vector2(x0, c.y - 8), Vector2(x0 + 3, c.y - 14), Vector2(x0 + 7, c.y - 14), Vector2(x0 + 10, c.y - 8), Vector2(x0 + 10, c.y + 6)])
			var foot := Rect2(x0 - 1.0, c.y + 7, 12, 6)
			Kit.outline(ci, hull, Color(0.02, 0.04, 0.08, 0.85), 4.0)
			ci.draw_rect(foot.grow(2.0), Color(0.02, 0.04, 0.08, 0.85))
			ci.draw_colored_polygon(hull, Kit.BLUE if ammo > 0 else Kit.BAD)
			ci.draw_rect(foot, coin_ink)
		fx += 36.0 + Kit.text(ci, c + Vector2(23, Kit.fs(22) * 0.36), "%d / %d" % [ammo, max_ammo], 22, coin_ink, Kit.NUM, 0, 0.7) + 26.0
	if (flow > 0 or _flow_pulse > 0.0) and not compact():
		fx += Kit.text(ci, Vector2(fx, cy + Kit.fs(20) * 0.36), "FLOW", 20, Kit.WHITE, Kit.NUM) + 14.0
		for i in 3:
			var at := Vector2(fx + i * 21.0, cy)
			var lit := i < flow
			var fresh := _flow_pulse if lit and i == flow - 1 else 0.0
			var rr := 9.0 + fresh * 4.0 * Kit.motion
			var pip := PackedVector2Array([at + Vector2(0, -rr), at + Vector2(rr * 0.85, -1), at + Vector2(0, rr), at + Vector2(-rr * 0.85, -1)])
			ci.draw_colored_polygon(pip, Kit.BLUE.lerp(Kit.WHITE, fresh) if lit else Color(0.02, 0.04, 0.08, 0.75))
			Kit.outline(ci, pip, Kit.WHITE if lit else Color(1, 1, 1, 0.3), 1.5)
		fx += 60.0
	if fx > x:
		_box("row3", vitals, Rect2(x, cy - 14, fx - x, 28))


func _draw_cash() -> void:
	var ci := cash
	boxes.erase("money")
	boxes.erase("heat")
	var w := ci.size.x
	var s := Kit.money_str(roundi(money_shown))
	var fs := 52
	var tw := Kit.digits(null, Vector2.ZERO, s, fs)
	var r := Rect2(w - tw - 56, 0, tw + 56, 68)
	if _cash_a > 0.01:
		_box("money", cash, r)
		Kit.panel(ci, r, Color(Kit.GLASS_SOFT, Kit.GLASS_SOFT.a * _cash_a), Color(Kit.BLUE, _cash_a), 16)
	var k := 1.0 + _money_punch * 0.18
	Kit.xform(ci, Vector2(w - 28 - tw * 0.5, 34), 0.0, Vector2.ONE * k)
	Kit.digits(ci, Vector2(0, 18), s, fs, Color(Kit.WHITE.lerp(Kit.BLUE, _money_punch), _cash_a), 1, 0.7 * _cash_a)
	Kit.xform(ci)
	if _money_delta_t > 0.0 and money_delta != 0 and _cash_a > 0.0:
		Kit.text(ci, Vector2(r.position.x - 14, 44), ("+" if money_delta > 0 else "") + Kit.money_str(money_delta), 26, Color(Kit.BLUE if money_delta > 0 else Kit.BAD, minf(_cash_a, _money_delta_t * 2.0)), Kit.NUM, 2)
	if _heat_a <= 0.01:
		return
	var hy := lerpf(28.0, 114.0, smoothstep(0.0, 1.0, _cash_slot))
	_box("heat", cash, Rect2(w - 320, hy - 21, 320, 42))
	var cool := _cooling()
	for i in 5:
		var c := Vector2(w - 26 - (4 - i) * 46.0, hy)
		Kit.nova_badge(ci, c, 19.0, false, 0.0, _heat_a)
		var lit := badge_alpha(i, cool)
		if lit > 0.0:
			var pulse := (0.5 + 0.5 * sin(_time * (5.0 + heat) - i * 0.8)) * (1.0 - cool)
			Kit.nova_badge(ci, c, 19.0, true, Kit.flash * pulse * (2.0 if _heat_flash > 0.0 else 1.0), _heat_a * lit)
	if _heat_shown():
		Kit.text(ci, Vector2(w - 26 - 4 * 46 - 34, hy + 8), "NOVA", 22, Color(Kit.AMBER, _heat_a), Kit.NUM, 2)


## The row stays until the last star has emptied, not only while a whole one is left.
func _heat_shown() -> bool:
	return heat > 0 or G.heat > 0.02


## 0 while Nova sees him, up to 1 once the stars are emptying.
func _cooling() -> float:
	var c := get_tree().get_first_node_in_group("combat")
	return float(c.call("cooling")) if c and c.has_method("cooling") else 0.0


## How strongly star i is lit. Stars empty bit by bit, and the last lit one blinks while he is getting away.
func badge_alpha(i: int, cool: float) -> float:
	var fill := clampf(G.heat - i, 0.0, 1.0)
	if cool > 0.0 and i == ceili(G.heat) - 1:
		fill *= 0.65 + 0.35 * cos(_time * TAU * 1.5)
	return fill


## Objective card: title, then one row per goal with its count or a check. It slims to the rows once read.
const GOAL_BAR := 18.0 ## room for the bar under a combo goal


func _draw_mission() -> void:
	boxes.erase("card")
	if _card_a <= 0.01 or (card_rows.is_empty() and card_title.is_empty()):
		return
	var ci := mission
	var a := _card_a * (0.72 if in_combat() and _card_k < 0.5 else 1.0) # it steps back in a fight
	var w := 470.0
	var head := 40.0 * (_card_k if timer < 0.0 else 1.0)
	var y := head
	var step := Kit.fs(28) + 9.0
	var blocks: Array[Dictionary] = []
	for i in card_rows.size():
		var row := card_rows[i]
		if row.done and in_combat() and _card_k < 0.5 and not _row_flash.has(i):
			continue # in a fight only what is left to do
		var bank: bool = not goal.is_empty() and goal.row == i and not row.done
		var cw := Kit.text_size(row.count, 28, Kit.NUM).x
		var lines := Kit.wrap(Kit.rich_text(row_label(row)), w - 74.0 - (cw + 16.0 if cw > 0.0 else 0.0), 28, Kit.BOLD)
		blocks.append({"row": row, "lines": lines, "y": y, "i": i, "bank": bank})
		y += maxi(1, lines.size()) * step + 5.0 + (GOAL_BAR + step if bank else 0.0)
	var bar := objective_progress >= 0.0 and objective_progress < 1.0 and not (card_rows.size() == 1 and not goal.is_empty()) # one goal, one bar
	var note := card_note if _card_k > 0.5 else ""
	var h := y + 12.0 + (14.0 if bar else 0.0) + (step if not note.is_empty() else 0.0)
	Kit.panel(ci, Rect2(0, 0, w, h), Color(Kit.GLASS, lerpf(0.5, 0.84, _card_k) * a), Color(Kit.BLUE, a), 16)
	_box("card", mission, Rect2(0, 0, w, h))
	if head > 20.0:
		Kit.text(ci, Vector2(24, head - 9), (card_title if not card_title.is_empty() else "OBJECTIVE").to_upper(), 24, Color(Kit.BLUE, a * (_card_k if timer < 0.0 else 1.0)), Kit.NUM)
	if timer >= 0.0:
		var col := Kit.WHITE
		if timer < 10.0:
			col = Kit.BAD if fmod(timer, 1.0) > 0.5 or Kit.flash < 1.0 else Kit.WHITE
		Kit.digits(ci, Vector2(w - 20, 35), "%d:%04.1f" % [int(timer) / 60, fmod(timer, 60.0)], 32, Color(col, a), 2)
	for b in blocks:
		var row: Dictionary = b.row
		var cy: float = b.y + step * 0.5 + 3.0
		var fresh: float = _row_flash.get(b.i, 0.0)
		if fresh > 0.0:
			ci.draw_colored_polygon(Kit.bar_points(Rect2(10, b.y + 1, (w - 24) * Kit.ease_out((1.0 - fresh) * 4.0), step)), Color(Kit.BLUE, 0.5 * fresh * a))
		var state := row_state(row, goal if b.bank else {})
		if state == "done":
			Kit.check_mark(ci, Vector2(32, cy), 9.0 + 5.0 * fresh, Color(Kit.BLUE, a))
		elif state == "held": # solid and amber: he has it in his hands, not in the bank
			ci.draw_colored_polygon(PackedVector2Array([Vector2(32, cy - 10), Vector2(41, cy), Vector2(32, cy + 10), Vector2(23, cy)]), Color(Kit.AMBER, a))
		else:
			var d := PackedVector2Array([Vector2(32, cy - 7), Vector2(38, cy), Vector2(32, cy + 7), Vector2(26, cy)])
			Kit.outline(ci, d, Color(Kit.WHITE, 0.8 * a), 2.0)
		var ink := Color(Kit.DIM if row.done else (Kit.AMBER if state == "held" else Kit.WHITE), a)
		var ly: float = b.y + Kit.fs(28)
		for l: String in b.lines:
			Kit.rich(ci, Vector2(54, ly), l, 28, ink, Kit.BOLD)
			ly += step
		if not str(row.count).is_empty():
			Kit.text(ci, Vector2(w - 20, b.y + Kit.fs(28)), row.count, 28, Color(Kit.BLUE if row.done else (Kit.AMBER if state == "held" else Kit.WHITE), a), Kit.NUM, 2)
		if b.bank:
			var by: float = ly - step + 14.0
			var at := Rect2(54, by, w - 82, 9)
			if goal.now <= 0:
				Kit.bar(ci, at, float(goal.best) / goal.need, Color(Kit.BLUE, 0.4 * a), Color(1, 1, 1, 0.16 * a))
			else:
				Kit.bar(ci, at, float(goal.now) / goal.need, Color(Kit.BLUE, a), Color(1, 1, 1, 0.16 * a))
			# Down here, not beside the text: the number grows all the time and would keep breaking the lines anew.
			var ty := by + 12.0 + Kit.fs(22)
			var sum := goal_sum(goal)
			Kit.text(ci, Vector2(w - 20, ty), sum, 24, Color(Kit.AMBER if state == "held" else Kit.WHITE, a), Kit.NUM, 2)
			var say := goal_line(goal)
			Kit.text(ci, Vector2(54, ty), say, Kit.fit(say, 22, w - 90.0 - Kit.text_size(sum, 24, Kit.NUM).x, Kit.BODY), Color(Kit.AMBER if state == "held" or goal.missed > 0 and goal.now <= 0 else Kit.WHITE, a), Kit.BODY)
	if not note.is_empty():
		Kit.text(ci, Vector2(54, y + Kit.fs(22)), note, Kit.fit(note, 22, w - 70.0, Kit.BODY), Color(Kit.WHITE, 0.85 * a * _card_k), Kit.BODY)
	if bar:
		Kit.bar(ci, Rect2(22, h - 15, w - 60, 6), objective_progress, Color(Kit.BLUE, a), Color(1, 1, 1, 0.16 * a))


func _draw_boss() -> void:
	boxes.erase("boss")
	if _boss_a <= 0.01:
		return
	var w := boss.size.x
	var a := _boss_a
	var voss := boss_title.to_upper().contains("VOSS")
	var col := Kit.CRIMSON if voss else Kit.MAGENTA
	Kit.panel(boss, Rect2(0, 0, w, 66), Color(0.01, 0.015, 0.03, 0.84 * a), Color(Kit.GOLD if voss else col, a), 14)
	_box("boss", boss, Rect2(0, 0, w, 66))
	Kit.text(boss, Vector2(28, 27), boss_title.to_upper(), 24, Color(Kit.WHITE, a), Kit.NUM)
	Kit.text(boss, Vector2(w - 26, 27), "%d%%" % ceili(maxf(0.0, boss_frac) * 100.0), 24, Color(Kit.WHITE, a), Kit.NUM, 2)
	var bar := Rect2(24, 36, w - 54, 18)
	Kit.bar(boss, bar, _boss_shown, Color(Kit.WHITE, 0.85 * a), Color(1, 1, 1, 0.12 * a))
	var phased := boss_title.contains(" // ")
	Kit.bar(boss, bar, boss_frac, Color(col, a), Color(0, 0, 0, 0), 9 if phased else 10)
	# Where the next phase begins: every third cut is gold. Inside the bar, never up into the words.
	if phased:
		for i in [1, 2]:
			for part: Array in [[9.0, Color(0.01, 0.01, 0.03, a)], [3.0, Color(Kit.GOLD, a)]]:
				var x: float = bar.position.x + bar.size.x * i / 3.0 - float(part[0]) * 0.5
				var lean := bar.size.y * Kit.SLANT
				boss.draw_colored_polygon(PackedVector2Array([Vector2(x + lean, bar.position.y), Vector2(x + lean + float(part[0]), bar.position.y), Vector2(x + float(part[0]), bar.end.y), Vector2(x, bar.end.y)]), part[1])


func _toast_life() -> float:
	if boss_frac >= 0.0 and toasts.is_empty():
		return TASK_TIME
	return TOAST_TIME if toasts.is_empty() else TOAST_BUSY_TIME


## In a boss fight what to do now is the biggest line on the screen, in the middle under his bar.
func _draw_task(w: float) -> void:
	var a := clampf(minf(toast_t / 0.1, (_toast_life() - toast_t) / 0.18), 0.0, 1.0)
	var col := Kit.BAD if toast.kind == "bad" else Kit.GOLD
	var words := Kit.rich_text(toast.text)
	var size := TASK_SIZE
	while size > 24 and Kit.rich_width(words, size, Kit.BOLD) > SPEECH_W - 80.0:
		size -= 2
	var wide := Kit.rich_width(words, size, Kit.BOLD) + 72.0
	var drop := (1.0 - Kit.ease_out(toast_t / 0.14)) * -16.0 * Kit.motion
	var r := Rect2((w - wide) * 0.5, TASK_Y + drop, wide, Kit.fs(size) + 26.0)
	Kit.panel(feed, r, Color(Kit.GLASS, 0.94 * a), Color(col, a), 14)
	feed.draw_colored_polygon(Kit.bar_points(Rect2(r.position.x + 18, r.end.y - 6, r.size.x - 36, 4)), Color(col, a))
	_box("toast", feed, r)
	Kit.rich(feed, Vector2(r.position.x + 36, r.get_center().y + Kit.fs(size) * 0.34), words, size, Color(Kit.WHITE, a), Kit.BOLD)


## Where the speech strip hangs: under his bar, and under the task when there is one.
func _strip_y() -> float:
	var y := 22.0 + 84.0 * _boss_a
	if boss_frac >= 0.0 and not toast.is_empty():
		y = TASK_Y + Kit.fs(TASK_SIZE) + 26.0 + 10.0
	return y


## Lines of near equal length, so a number or a short word is never left alone on the last one.
static func balanced(s: String, width: float, size: int, font: Font = Kit.BOLD) -> PackedStringArray:
	var lines := Kit.wrap(s, width, size, font)
	if lines.size() < 2:
		return lines
	var tight := width
	while tight > width * 0.4:
		tight -= 12.0
		var next := Kit.wrap(s, tight, size, font)
		if next.size() > lines.size():
			break
		lines = next
	return lines


func _draw_feed() -> void:
	var w := feed.size.x
	for id: String in ["toast", "callout", "district", "speech"]:
		boxes.erase(id)
	if not toast.is_empty() and boss_frac >= 0.0:
		_draw_task(w)
	elif not toast.is_empty():
		var a := clampf(minf(toast_t / 0.1, (_toast_life() - toast_t) / 0.18), 0.0, 1.0)
		var col := Kit.BLUE
		if toast.kind == "bad":
			col = Kit.BAD
		elif toast.kind == "money" or toast.kind == "good":
			col = Kit.WHITE
		var lines := balanced(Kit.rich_text(toast.text), 430, 24)
		var tw := 0.0
		for l in lines:
			tw = maxf(tw, Kit.rich_width(l, 24, Kit.BOLD))
		var step := Kit.fs(24) + 8.0
		var slide := (1.0 - Kit.ease_out(toast_t / 0.18)) * 70.0 * Kit.motion
		var warn := 26.0 if toast.kind == "bad" else 0.0
		var r := Rect2(w - M - tw - 48 - warn + slide, _toast_y(), tw + 48 + warn, 18.0 + lines.size() * step)
		Kit.panel(feed, r, Color(Kit.GLASS, Kit.GLASS.a * a), Color(col, a), 12)
		_box("toast", feed, r)
		if warn > 0.0:
			var c := Vector2(r.position.x + 28, r.get_center().y)
			feed.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -13), c + Vector2(14, 11), c + Vector2(-14, 11)]), Color(col, a))
			Kit.text(feed, c + Vector2(0, 9), "!", 20, Color(Kit.INK, a), Kit.BOLD, 1, 0.0)
		for i in lines.size():
			Kit.rich(feed, Vector2(r.position.x + 24 + warn, r.position.y + 9 + Kit.fs(24) + i * step), lines[i], 24, Color(Kit.WHITE if warn > 0.0 else col, a), Kit.BOLD)
	if callout_t > 0.0:
		var age := CALLOUT_TIME - callout_t
		var a := clampf(minf(age / 0.08, callout_t / 0.25), 0.0, 1.0)
		# On glass over the score it is about, clear of the signs in the street.
		var record := callout == "NEW BEST"
		var fs := 50
		var tw := Kit.text_size(callout, fs, Kit.NUM).x
		var plate := Rect2(w - M - tw - 206.0, feed.size.y - combo.band() - PRAISE_H, tw + 206.0, PRAISE_H - 8.0)
		_box("callout", feed, plate)
		plate.position.x += (1.0 - Kit.ease_out(age / 0.18)) * 70.0 * Kit.motion
		Kit.panel(feed, plate, Color(Kit.GLASS, 0.86 * a), Color(Color("ffe9a8") if record else Kit.BLUE, a), 14)
		var x := plate.position.x + 26.0
		var y := plate.get_center().y + Kit.fs(fs) * 0.35
		Kit.text(feed, Vector2(x + 152.0, y), callout, fs, Color(Color("ffe9a8") if record else Kit.WHITE.lerp(Kit.SKY, 0.0 if callout_step < 3 else 0.6), a), Kit.NUM)
		# Four marks: how far up the ladder this one is. The newest lands last.
		for i in 4:
			var lit := i < callout_step
			var pop := Kit.ease_out((age - 0.06 * i) / 0.14) if lit else 1.0
			var mark := Rect2(x + i * 34.0, plate.get_center().y - 11.5, 27, 23).grow((1.0 - pop) * 8.0 * Kit.motion)
			feed.draw_colored_polygon(Kit.diamond_points(mark), Color(Kit.BLUE if lit else Color(0.05, 0.08, 0.14), a * (pop if lit else 0.7)))
			if lit:
				Kit.outline(feed, Kit.diamond_points(mark), Color(Kit.WHITE, a * pop), 1.5)
			else:
				Kit.outline(feed, Kit.diamond_points(mark), Color(Kit.WHITE, a * 0.3), 1.5)
	if _district_on:
		var t: float = minimap.district_t
		var a := clampf(minf((3.5 - t) / 0.18, t / 0.4), 0.0, 1.0)
		var at := Vector2(M + 4, feed.size.y - M - _map_size() - 32)
		var over := -2.0 - Kit.fs(34) * 0.75 # clear of the name at every text size
		_box("district", feed, Rect2(at + Vector2(0, over - Kit.fs(20)), Vector2(Kit.text_size(minimap.district.to_upper(), 34, Kit.NUM).x, 16.0 + Kit.fs(20) - over)))
		Kit.text(feed, at + Vector2(0, over), "ENTERING", 20, Color(Kit.BLUE, a), Kit.NUM)
		Kit.text(feed, at + Vector2(0, 6), minimap.district.to_upper(), 34, Color(Kit.WHITE, a), Kit.NUM)
	if sub_time > 0.0 and G.settings.get("subtitles", true):
		_draw_speech(w)


## Cuts a line into pages that fit two rows, and shares its time between them.
func _page_speech(duration: float) -> void:
	_sub_pages.clear()
	_sub_age = 0.0
	_sub_voiced = false
	_sub_strip = in_combat()
	var lines := _strip_lines(Kit.rich_text(sub_text)) if _sub_strip else balanced(Kit.rich_text(sub_text), SPEECH_W - 142.0, _speech_size(), Kit.BODY)
	var rows := 1 if _sub_strip else SPEECH_LINES
	while not lines.is_empty():
		_sub_pages.append(lines.slice(0, rows))
		lines = lines.slice(rows)
	_sub_page_t = clampf(duration / maxi(1, _sub_pages.size()), 1.0, SPEECH_MAX)
	sub_time = _sub_page_t * _sub_pages.size() + SPEECH_TAIL


func _speech_size() -> int:
	return [28, 34, 42][clampi(int(G.settings.get("subtitle_size", 0)), 0, 2)]


## Is anybody heard talking? The mixer knows, also when a line is cut short.
func _voice_on() -> bool:
	var sfx := get_node_or_null(^"/root/Sfx")
	if sfx == null or not sfx.has_method("_talking"):
		return false
	var waiting: Variant = sfx.get("_lines_waiting")
	return bool(sfx.call("_talking")) or waiting is Array and not (waiting as Array).is_empty()


## What is left for the words beside the name in the strip.
func _strip_room() -> float:
	return SPEECH_W - 58.0 - Kit.text_size(sub_speaker, 22, Kit.NUM).x


## Whole sentences to a line as long as they fit: "Red lane: get out of it" is not cut after "Red".
func _strip_lines(words: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var line := ""
	for part in words.split(". ", false):
		var said := part if words.ends_with(part) else part + "."
		var longer := said if line.is_empty() else line + " " + said
		if not line.is_empty() and Kit.rich_width(longer, _speech_size(), Kit.BODY) > _strip_room():
			out.append_array(balanced(line, _strip_room(), _speech_size(), Kit.BODY)) # no word left alone
			longer = said
		line = longer
	out.append_array(balanced(line, _strip_room(), _speech_size(), Kit.BODY)) # no word left alone
	return out


## One line that hangs from the boss's bar, so his body stays free.
func _draw_strip(w: float, words: String, a: float) -> void:
	var size := _speech_size()
	var back: float = [0.88, 0.97, 0.6][clampi(int(G.settings.get("subtitle_back", 0)), 0, 2)]
	var col := Kit.faction_color(sub_speaker)
	var name_w := Kit.text_size(sub_speaker, 22, Kit.NUM).x
	var wide := name_w + 58.0 + Kit.rich_width(words, size, Kit.BODY)
	var h := maxf(STRIP_H, Kit.fs(size) + 14.0)
	var r := Rect2((w - wide) * 0.5, _strip_y(), wide, h)
	_box("speech", feed, r)
	feed.draw_colored_polygon(Kit.bar_points(r), Color(0.0, 0.008, 0.02, back * a))
	Kit.text(feed, Vector2(r.position.x + 20, r.get_center().y + Kit.fs(22) * 0.36), sub_speaker, 22, Color(col, a), Kit.NUM)
	Kit.rich(feed, Vector2(r.position.x + 20 + name_w + 16, r.get_center().y + Kit.fs(size) * 0.34), words, size, Color(Kit.WHITE, a), Kit.BODY)


## Speech has a place of its own under the top edge: never on the skater, the combo or the balance arc.
func _draw_speech(w: float) -> void:
	if _sub_pages.is_empty():
		return
	var page := mini(int(_sub_age / _sub_page_t), _sub_pages.size() - 1)
	var lines: PackedStringArray = _sub_pages[page]
	var size := _speech_size()
	var back: float = [0.8, 0.96, 0.0][clampi(int(G.settings.get("subtitle_back", 0)), 0, 2)]
	var step := Kit.fs(size) * 1.22
	var a := minf(1.0, sub_time / 0.2) * Kit.ease_out(_sub_age / 0.12)
	if _sub_strip:
		_draw_strip(w, lines[0], a)
		return
	var col := Kit.faction_color(sub_speaker)
	var tw := Kit.text_size(sub_speaker, 22, Kit.NUM).x + 60.0
	for l in lines:
		tw = maxf(tw, Kit.rich_width(l, size, Kit.BODY))
	var head := Kit.fs(22) + 12.0
	var h := maxf(92.0, head + lines.size() * step + 20.0)
	var r := Rect2(w * 0.5 - (tw + 142.0) * 0.5, _speech_y - (1.0 - Kit.ease_out(_sub_age / 0.16)) * 24.0 * Kit.motion, tw + 142.0, h)
	_box("speech", feed, r)
	if back > 0.0:
		feed.draw_colored_polygon(Kit.panel_points(r, 14), Color(0.0, 0.008, 0.02, back * a))
		Kit.outline(feed, Kit.panel_points(r, 14), Color(Kit.EDGE, Kit.EDGE.a * a), 1.0)
	_speaker_badge(Vector2(r.position.x + 56, r.get_center().y), col, a)
	var x := r.position.x + 112.0
	var nw := Kit.text(feed, Vector2(x, r.position.y + head - 4), sub_speaker, 22, Color(col, a), Kit.NUM)
	# A little voice meter: someone is talking.
	for i in 4:
		var bar := 5.0 + 11.0 * absf(sin(_sub_age * (9.0 + i * 2.3) + i)) * Kit.motion
		feed.draw_rect(Rect2(x + nw + 14 + i * 8.0, r.position.y + head - 6 - bar, 4, bar), Color(col, 0.9 * a))
	for i in lines.size():
		Kit.rich(feed, Vector2(x, r.position.y + head + Kit.fs(size) + i * step - 2), lines[i], size, Color(Kit.WHITE, a), Kit.BODY)


## Who is speaking, by shape as well as colour.
func _speaker_badge(c: Vector2, col: Color, a: float) -> void:
	var s := sub_speaker.to_upper()
	var ink := Color(col, a)
	feed.draw_circle(c, 34.0, Color(col, 0.16 * a), true, -1.0, true)
	feed.draw_arc(c, 34.0, 0, TAU, 40, ink, 2.5, true)
	if s.contains("SHOE"):
		feed.draw_texture_rect(LOGO, Rect2(c - Vector2(26, 26), Vector2(52, 52)), false, Color(1, 1, 1, a))
	elif s.contains("NOVA"):
		Kit.nova_badge(feed, c, 19.0, true, 0.0, a)
	elif s.contains("VOSS"):
		# A crown.
		feed.draw_colored_polygon(PackedVector2Array([c + Vector2(-20, 14), c + Vector2(-22, -10), c + Vector2(-10, 1), c + Vector2(0, -17), c + Vector2(10, 1), c + Vector2(22, -10), c + Vector2(20, 14)]), ink)
	elif s.contains("RAZOR"):
		# Two tusks.
		for side: float in [-1.0, 1.0]:
			feed.draw_colored_polygon(PackedVector2Array([c + Vector2(side * 4, 14), c + Vector2(side * 16, 8), c + Vector2(side * 21, -6), c + Vector2(side * 16, -18), c + Vector2(side * 13, -4), c + Vector2(side * 4, 3)]), ink)
	else:
		# A voice on the radio.
		feed.draw_circle(c + Vector2(-8, 0), 6.0, ink, true, -1.0, true)
		for i in 2:
			feed.draw_arc(c + Vector2(-8, 0), 14.0 + i * 9.0, -0.8, 0.8, 14, ink, 3.5, true)


## World position to overlay coordinates; behind-camera points are mirrored to the lower screen edge.
func _screen(world: Vector3) -> Vector2:
	var cam := G.camera
	var local := cam.global_transform.affine_inverse() * world
	if local.z > -0.05:
		return overlay.size * 0.5 + Vector2(local.x, maxf(absf(local.y), 1.0)).normalized() * overlay.size.length()
	return cam.unproject_position(world)


func _draw_overlay() -> void:
	boxes.erase("map")
	if minimap.visible:
		boxes["map"] = Rect2(minimap.position + Vector2(0, MAP_SIZE * (1.0 - minimap.scale.y)), minimap.size * minimap.scale)
	boxes["combo"] = combo.bounds
	for id: String in ["balance", "waypoint", "tip", "reticle", "threat1", "threat2", "threat3"]:
		boxes.erase(id)
	if is_instance_valid(G.camera) and G.camera.is_inside_tree():
		_draw_balance()
		_draw_reticle()
	_draw_prompt()
	if _way_a > 0.01 and is_instance_valid(G.camera) and G.camera.is_inside_tree():
		_draw_waypoint() # last: it looks for a free place among the others
	if is_instance_valid(G.camera) and G.camera.is_inside_tree():
		_draw_threats()


func _draw_balance() -> void:
	if not is_instance_valid(G.player):
		return
	var state: Variant = G.player.get("state")
	if state == null or not int(state) in [2, 3]: # GRIND, MANUAL
		return
	var bal := clampf(float(G.player.get("balance")), -1.0, 1.0)
	var head := G.player.global_position + Vector3.UP * 1.85
	if G.camera.is_position_behind(head):
		return
	var radius := 58.0
	# The arc's two ends sit 20 px above the head.
	var c := _screen(head) + Vector2(0, -20.0 + radius * cos(0.85))
	var a0 := -PI / 2 - 0.85
	var a1 := -PI / 2 + 0.85
	var crit := absf(bal) > 0.65
	var col := Kit.MAGENTA if crit else Kit.BLUE.lerp(Kit.MAGENTA, clampf((absf(bal) - 0.4) / 0.25, 0.0, 1.0))
	overlay.draw_arc(c, radius, a0, a1, 32, Color(0, 0.01, 0.03, 0.8), 11.0, true)
	overlay.draw_arc(c, radius, -PI / 2 - 0.5, -PI / 2 + 0.5, 24, Color(Kit.BLUE, 0.35), 6.0, true)
	for edge: float in [a0, a1 - 0.1]:
		overlay.draw_arc(c, radius, edge, edge + 0.1, 6, Kit.MAGENTA, 6.0, true)
	var ang := -PI / 2 + bal * 0.85
	overlay.draw_arc(c, radius, minf(-PI / 2, ang), maxf(-PI / 2, ang), 20, col, 6.0, true)
	var n := Vector2.from_angle(ang)
	var t := n.orthogonal()
	var tip := c + n * radius
	var d := PackedVector2Array([tip + n * 14, tip + t * 7, tip - n * 10, tip - t * 7])
	_box("balance", overlay, Rect2(c + Vector2(-52, -radius - 36), Vector2(104, 60)))
	overlay.draw_colored_polygon(d, col if crit else Kit.WHITE)
	Kit.outline(overlay, d, col, 1.5)
	if crit:
		Kit.text(overlay, c + Vector2(0, -radius - 14), "BALANCE!", 20, col, Kit.NUM, 1)


## Screen rect the hero covers, so the marker can stay off it.
func _hero_rect() -> Rect2:
	if not is_instance_valid(G.player):
		return Rect2()
	var at := G.player.global_position
	if G.camera.is_position_behind(at):
		return Rect2()
	var feet := _screen(at)
	var head := _screen(at + Vector3.UP * 1.9)
	var h := maxf(60.0, absf(feet.y - head.y))
	return Rect2(feet.x - h * 0.45, minf(head.y, feet.y) - 40.0, h * 0.9, h + 60.0)


## The middle of the hero is behind `r`.
func _behind(r: Rect2) -> bool:
	if not is_instance_valid(G.camera) or not G.camera.is_inside_tree():
		return false
	var hero := _hero_rect()
	return hero.has_area() and r.has_point(hero.get_center())


## Where the marker goes for a target at `world`: {edge, dir, at, behind}. In view it stands on the target. Out of view it
## sits on the screen edge in the direction to turn, and `behind` says he has his back to it.
func aim_marker(world: Vector3) -> Dictionary:
	var view := overlay.size
	var cam := G.camera.global_transform
	var local := cam.affine_inverse() * (world + Vector3.UP * 2.0)
	if local.z < -0.1:
		var p := G.camera.unproject_position(world + Vector3.UP * 2.0)
		if Rect2(Vector2.ZERO, view).grow(-WAY_INSET).has_point(p):
			return {"edge": false, "dir": Vector2.ZERO, "at": p, "behind": false}
	# Round him, as seen by the camera: ahead is up, behind is down.
	var ahead := -cam.basis.z
	if absf(ahead.y) > 0.97:
		ahead = cam.basis.y * signf(-ahead.y) # straight down or up: the top of the picture is ahead
	ahead = Vector3(ahead.x, 0, ahead.z).normalized()
	var to := (world - G.player.global_position) * Vector3(1, 0, 1)
	to = to.normalized() if to.length() > 0.1 else ahead
	var front := to.dot(ahead)
	var side := to.dot(ahead.cross(Vector3.UP))
	var dir := Vector2(side, -front)
	if local.z < -0.1:
		dir = Vector2(local.x, -local.y) # past the rim of the picture: straight towards it
	dir = dir.normalized()
	var half := view * 0.5 - Vector2.ONE * WAY_INSET
	var reach := minf(half.x / maxf(0.0001, absf(dir.x)), half.y / maxf(0.0001, absf(dir.y)))
	return {"edge": true, "dir": dir, "at": view * 0.5 + dir * reach, "behind": front < -0.4}


## The words of the marker: their size, and where they sit seen from the diamond.
func _way_plate(lines: PackedStringArray) -> Rect2:
	var w := 0.0
	for l in lines:
		w = maxf(w, Kit.text_size(l, 24, Kit.NUM).x)
	var s := Vector2(w + 28.0, lines.size() * (Kit.fs(24) + 3.0) + 12.0)
	return Rect2(Vector2(-s.x * 0.5, -s.y - 23.0 if foe else 21.0), s) # over a man's head, not over the man


## Where he and the people near enough to matter stand in the picture.
func people_in_view() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not is_instance_valid(G.camera) or not G.camera.is_inside_tree():
		return out
	var eye := G.camera.global_position
	var all: Array = Kit.npcs(get_tree())
	all.append(G.player if is_instance_valid(G.player) else null)
	for n in all:
		if n == foe or not n is Node3D or not (n as Node3D).is_inside_tree():
			continue
		var at := (n as Node3D).global_position
		if at.distance_squared_to(eye) > PEOPLE_NEAR * PEOPLE_NEAR or G.camera.is_position_behind(at):
			continue
		var feet := _screen(at)
		var h := absf(feet.y - _screen(at + Vector3.UP * 1.95).y)
		out.append(Rect2(feet.x - h * 0.3, feet.y - h, h * 0.6, h))
	return out


## Where the marker may not go: on him, on anybody else, on another widget, or into the corner that belongs to the score, up or not.
func _taken() -> Array[Rect2]:
	var taken: Array[Rect2] = [_hero_rect(), combo.zone()]
	for id: String in boxes:
		if not id.begins_with("threat") and id != "waypoint":
			taken.append((boxes[id] as Rect2).grow(8.0))
	return taken


## The free place nearest to `at`: along the edge first, then inwards. INF when there is none.
func _free_place(at: Vector2, box: Rect2, along: Vector2, inward: Vector2, taken: Array[Rect2]) -> Vector2:
	var screen := Rect2(Vector2.ZERO, overlay.size).grow(-10.0)
	var best := Vector2.INF
	var cost := INF
	var chosen := 0.0
	for deep in 16:
		if deep * 34.0 >= cost:
			break
		for step in 49:
			var slide := (step + 1) / 2 * (30.0 if step % 2 == 0 else -30.0)
			# Staying where it was beats a slightly shorter way, or it would hop from side to side.
			var c := absf(slide) + deep * 34.0 + absf(slide - _way_slide) * 0.35
			if c >= cost:
				continue
			var spot := at + along * slide + inward * deep * 30.0
			var r := Rect2(spot + box.position, box.size)
			if screen.encloses(r) and not taken.any(func(b: Rect2) -> bool: return b.intersects(r)):
				best = spot
				cost = c
				chosen = slide
	_way_slide = chosen
	return best


func _draw_waypoint() -> void:
	way = {}
	if not minimap.waypoint_active or not is_instance_valid(G.player):
		return
	var dist := G.player.global_position.distance_to(minimap.waypoint)
	var a := _way_a
	if a <= 0.0:
		return
	var m := aim_marker(minimap.waypoint)
	var dir: Vector2 = m.dir
	var lines: PackedStringArray = []
	if m.behind:
		lines.append("BEHIND YOU")
	if not waypoint_name.is_empty():
		lines.append(waypoint_name)
	if not foe or m.edge or dist > 12.0: # face to face the number only flickers
		lines.append("%d m" % roundi(dist))
	if lines.is_empty():
		lines.append("NEXT")
	var hue := Kit.MAGENTA if foe else Kit.BLUE
	if m.edge:
		_way_want = Vector2.INF
		_way_lag = Vector2.ZERO
		_way_in = 1.0
		_draw_way_card(m, lines, hue, a)
		return
	var plate := _way_plate(lines)
	var head := Rect2(-14, -18, 28, 36)
	var inward := Vector2.UP # over his head when he rides straight at it
	var along := Vector2.RIGHT
	var whole := head.merge(plate)
	var taken := _taken()
	var want := _free_place(m.at, whole, along, inward, taken + people_in_view())
	if want == Vector2.INF:
		_way_in = 0.0
		_way_want = want
		return
	# It stays on its target without lag; only a change of place is eased.
	if _way_want != Vector2.INF and want.distance_to(_way_want) > 26.0:
		_way_lag += _way_want - want
	_way_want = want
	_way_lag *= exp(-16.0 * _dt) * Kit.motion
	# Never through something on the way there: then it goes out here and comes up there.
	for i in 5:
		var at := want + _way_lag * (i + 1) / 5.0
		if taken.any(func(b: Rect2) -> bool: return b.intersects(Rect2(at + whole.position, whole.size))):
			_way_lag = Vector2.ZERO
			_way_in = 0.0
			break
	_way_in = minf(1.0, _way_in + _dt * 8.0)
	a *= _way_in
	var p := want + _way_lag
	way = {"edge": m.edge, "dir": dir, "at": want, "behind": m.behind, "lines": lines, "drawn": Rect2(p + whole.position, whole.size)}
	_box("waypoint", overlay, Rect2(want + whole.position, whole.size))
	var d := PackedVector2Array([p + Vector2(0, -18), p + Vector2(13, -2), p + Vector2(0, 14), p + Vector2(-13, -2)])
	overlay.draw_colored_polygon(d, Color(hue, 0.9 * a))
	Kit.outline(overlay, d, Color(Kit.WHITE, a), 2.0)
	_way_words(Rect2(p + plate.position, plate.size), lines, hue, a, true)


## Its place while the target is out of the picture: at the foot of the screen beside the map, always the same. Only the arrow turns.
func _way_card(lines: PackedStringArray) -> Rect2:
	var s := _way_plate(lines).size
	s = Vector2(s.x + WAY_ARROW + 26.0, maxf(s.y, WAY_ARROW + 20.0))
	return Rect2(Vector2(M + _map_size() + 20.0, overlay.size.y - M - s.y), s)


func _draw_way_card(m: Dictionary, lines: PackedStringArray, hue: Color, a: float) -> void:
	var r := _way_card(lines)
	way = {"edge": true, "dir": m.dir, "at": r.get_center(), "behind": m.behind, "lines": lines, "drawn": r}
	_box("waypoint", overlay, r)
	_way_plate_at(r, a)
	var c := Vector2(r.position.x + 14.0 + WAY_ARROW * 0.5, r.get_center().y)
	var tip: Vector2 = m.dir * WAY_ARROW * 0.5
	var side: Vector2 = (m.dir as Vector2).orthogonal() * WAY_ARROW * 0.33 # slim: nearly as wide as long, one cannot tell its point from its wings
	var arrow := PackedVector2Array([c + tip, c - tip + side, c - tip * 0.3, c - tip - side])
	overlay.draw_colored_polygon(arrow, Color(hue, a))
	Kit.outline(overlay, arrow, Color(Kit.WHITE, a), 2.5)
	_way_words(Rect2(c.x + WAY_ARROW * 0.5, r.position.y, r.end.x - c.x - WAY_ARROW * 0.5, r.size.y), lines, hue, a, false)


func _way_plate_at(r: Rect2, a: float) -> void:
	var pts := Kit.panel_points(r, 11)
	overlay.draw_colored_polygon(pts, Color(PLATE, PLATE.a * a))
	Kit.outline(overlay, pts, Color(1, 1, 1, 0.3 * a), 1.5)


## Words, plate and arrow share one strength: none of them is ever there alone, so no frame shows an empty box.
func _way_words(r: Rect2, lines: PackedStringArray, hue: Color, a: float, plated: bool) -> void:
	if plated:
		_way_plate_at(r, a)
	var ink_a := a
	var step := Kit.fs(24) + 3.0
	var y := r.get_center().y - lines.size() * step * 0.5 + Kit.fs(24) - 2.0
	for i in lines.size():
		var ink := hue.lerp(Kit.WHITE, 0.6) if lines[i] == waypoint_name and i < lines.size() - 1 else Kit.WHITE
		Kit.text(overlay, Vector2(r.get_center().x if plated else r.position.x + 14.0, y), lines[i], 24, Color(ink, ink_a), Kit.NUM, 1 if plated else 0)
		y += step


func _draw_reticle() -> void:
	var c := get_tree().get_first_node_in_group("combat")
	if c == null:
		return
	var v: Variant = c.get("aim_target")
	# Validity first: `is` and typed assignment both error on a freed target.
	if not is_instance_valid(v) or not v is Node3D:
		return
	var pos: Vector3 = (v as Node3D).global_position + Vector3.UP
	if G.camera.is_position_behind(pos):
		return
	var p := _screen(pos)
	_box("reticle", overlay, Rect2(p - Vector2(36, 36), Vector2(72, 72)))
	var spin := _time * 2.0
	for i in 4:
		var a := spin + i * PI / 2
		overlay.draw_arc(p, 26.0, a - 0.35, a + 0.35, 8, Kit.WHITE, 3.0, true)
		overlay.draw_line(p + Vector2.from_angle(a) * 34.0, p + Vector2.from_angle(a) * 22.0, Kit.BLUE, 3.0, true)
	overlay.draw_circle(p, 3.0, Kit.BLUE)


## [action, text, lead word] of what to offer now: a prompt set by the game, else a first-time tip.
func _context_prompt() -> Array:
	# An offer to start something else can wait until he rolls again.
	if not _manual_prompt.is_empty() and _rest_t > CALM_AFTER:
		return [_manual_prompt[0], _manual_prompt[1], "PRESS"]
	if hints.current != "":
		var tip: Array = hints.TIPS[hints.current]
		return [tip[0], tip[1], ""]
	return []


func _draw_prompt() -> void:
	var p := _context_prompt()
	prompt_action = "" if p.is_empty() else str(p[0])
	prompt_text = "" if p.is_empty() else str(p[1])
	# Slides in, then keeps the old words while it slides out.
	_prompt_a = move_toward(_prompt_a, 0.0 if p.is_empty() else 1.0, _dt * (14.0 if p.is_empty() else 7.0))
	if not p.is_empty():
		_prompt_show = p
	if _prompt_a <= 0.0 or _prompt_show.is_empty():
		return
	var a := _prompt_a
	var lines := balanced(Kit.rich_text(str(_prompt_show[1])), 430, 26)
	var lead: String = _prompt_show[2]
	var gh := 44.0
	var gw := Kit.glyph_width(_prompt_show[0], gh) + 16.0 if _prompt_show[0] != "" else 0.0
	var lw := Kit.text_size(lead, 22, Kit.NUM).x + 12.0 if lead != "" else 0.0
	var tw := 0.0
	for l in lines:
		tw = maxf(tw, Kit.rich_width(l, 26, Kit.BOLD))
	var step := Kit.fs(26) + 8.0
	var h := maxf(68.0, lines.size() * step + 26.0)
	var w := lw + gw + tw + 52.0
	var r := Rect2(overlay.size.x - M - w + (1.0 - Kit.ease_out(a)) * 60.0 * Kit.motion, overlay.size.y - combo.band() - (PRAISE_H if callout_t > 0.0 else 0.0) - h, w, h)
	_box("tip", overlay, r)
	Kit.panel(overlay, r, Color(Kit.GLASS, 0.88 * a), Color(Kit.BLUE, a), 14)
	var x := r.position.x + 24
	if lw > 0.0:
		Kit.text(overlay, Vector2(x, r.get_center().y + 8), lead, 22, Color(Kit.DIM, a), Kit.NUM)
		x += lw
	if gw > 0.0:
		Kit.glyph(overlay, Vector2(x, r.get_center().y), _prompt_show[0], gh, Color(Kit.WHITE, a))
		x += gw
	var y := r.get_center().y - lines.size() * step * 0.5 + Kit.fs(26) - 1.0
	for l in lines:
		Kit.rich(overlay, Vector2(x, y), l, 26, Color(Kit.WHITE, a), Kit.BOLD)
		y += step
