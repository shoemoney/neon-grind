class_name Hud
extends CanvasLayer
## In-game HUD. Listens to G signals; reads player, camera and groups for the world-space markers.

const Kit := preload("res://ui/ui_kit.gd")
const Minimap := preload("res://ui/hud_minimap.gd")
const Combo := preload("res://ui/hud_combo.gd")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const M := 36.0
const TOAST_TIME := 2.6
const TOAST_BUSY_TIME := 1.4 ## shorter while others wait
const TOAST_QUEUE := 5
const MILESTONES := [[5000, "CLEAN"], [20000, "FILTHY"], [50000, "DIAMOND"]]
const CALLOUT_TIME := 1.5
const SUB_WAIT := 4.0
const READY_TEXT_TIME := 3.0
const THREAT_MAX := 2

var root := Control.new()
var overlay := Control.new() ## balance arc, waypoint, reticle, prompt
var vitals := Control.new()
var cash := Control.new()
var mission := Control.new()
var boss := Control.new()
var feed := Control.new() ## toasts and subtitles
var minimap: Control = Minimap.new()
var combo: Control = Combo.new()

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
var _tier := 0
var _turf_pct: Dictionary = {}
var sub_speaker := ""
var sub_text := ""
var sub_time := 0.0
var _sub_shown := false ## the current line has been on screen
var _sub_wait := 0.0 ## seconds a new line has waited for the combo to clear
var _ready_t := 0.0 ## seconds Overclock has been ready
var prompt_action := ""
var prompt_text := ""

var _time := 0.0
var _hurt := 0.0
var _fight_t := 0.0 ## seconds since combat was last seen, counted down
var threats: Array = []
var _hp_a := 1.0
var _heat_a := 1.0
var _cash_a := 1.0
var _money_punch := 0.0
var _money_delta_t := 0.0
var _heat_flash := 0.0
var _manual_prompt: Array = []
var _was_pad := false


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
	_place(mission, Control.PRESET_TOP_LEFT, Rect2(486, M, 480, 150))
	_place(boss, Control.PRESET_CENTER_TOP, Rect2(-380, 24, 760, 40))
	_place(minimap, Control.PRESET_BOTTOM_LEFT, Rect2(M, -270 - M, 290, 270))
	overlay.draw.connect(_draw_overlay)
	vitals.draw.connect(_draw_vitals)
	cash.draw.connect(_draw_cash)
	mission.draw.connect(_draw_mission)
	boss.draw.connect(_draw_boss)
	feed.draw.connect(_draw_feed)
	combo.bank_arrived.connect(func() -> void:
		_money_punch = 1.0
		cash.queue_redraw())

	money = G.money
	money_shown = money
	heat = int(G.heat)
	special = G.special
	hp_frac = G.hp / maxf(1.0, G.max_hp)
	hp_shown = hp_frac

	G.combo_updated.connect(func(line: String, p: int, m: int) -> void:
		if combo.mode != "live":
			_tier = 0
		var book: Variant = G.player.get("tricks") if is_instance_valid(G.player) else null
		var paid: Variant = (book as Object).get("entries") if is_instance_valid(book) else null
		combo.set_combo(line, p, m, paid if paid is Array else [])
		# The combo takes the bottom slot: a line already on screen goes at once.
		if _sub_shown and sub_time > 0.0:
			sub_time = 0.0
			feed.queue_redraw()
		_milestone(p * m))
	G.combo_banked.connect(func(total: int, _line: String) -> void:
		_milestone(total)
		_tier = 0
		var counter := Kit.text_size(Kit.money_str(G.money), 52, Kit.NUM).x + 56.0
		combo.bank_target = cash.position + Vector2(cash.size.x - counter - 60.0, 34)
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
		vitals.queue_redraw())
	G.special_changed.connect(func(v: float) -> void:
		special = v
		vitals.queue_redraw())
	G.overclock_changed.connect(func(on: bool) -> void:
		overclock = on
		vitals.queue_redraw())
	G.heat_changed.connect(func(level: int) -> void:
		if level > heat:
			_heat_flash = 2.0
		heat = level
		cash.queue_redraw())
	G.toast.connect(push_toast)
	G.subtitle.connect(func(speaker: String, t: String, duration: float) -> void:
		sub_speaker = speaker
		sub_text = t
		sub_time = maxf(1.0, duration)
		_sub_shown = false
		_sub_wait = 0.0
		feed.queue_redraw())
	G.mission_started.connect(func(_id: String, title: String) -> void:
		mission_title = title
		objective = ""
		objective_progress = -1.0
		timer = -1.0
		mission.queue_redraw())
	G.mission_objective.connect(func(t: String, p: float) -> void:
		if t.is_empty():
			# How an aborted mission signs off: drop the whole panel.
			mission_title = ""
			timer = -1.0
		objective = t
		objective_progress = p
		mission.queue_redraw())
	G.mission_timer.connect(func(s: float) -> void:
		timer = s
		mission.queue_redraw())
	G.mission_finished.connect(func(_id: String, _title: String, _ok: bool, _reward: int) -> void:
		mission_title = ""
		objective = ""
		objective_progress = -1.0
		timer = -1.0
		mission.queue_redraw())
	G.boss_hp.connect(func(title: String, f: float) -> void:
		boss_title = title
		boss_frac = f
		# The boss bar owns the very top: the objective panel makes room under it.
		mission.offset_top = M + 52.0 if f >= 0.0 else M
		mission.offset_bottom = mission.offset_top + 150.0
		boss.queue_redraw())
	G.waypoint_changed.connect(func(on: bool, pos: Vector3) -> void:
		minimap.waypoint_active = on
		minimap.waypoint = pos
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
	_turf_pct.clear()
	sub_time = 0.0
	mission_title = ""
	objective = ""
	boss_frac = -1.0
	mission.offset_top = M
	mission.offset_bottom = M + 150.0
	combo.mode = "idle"
	combo.tricks = PackedStringArray()
	for c: Control in [combo, mission, boss, feed]:
		c.queue_redraw()


## Contextual prompt from any system; empty action clears it.
func set_prompt(action: String, label: String) -> void:
	_manual_prompt = [] if action.is_empty() else [action, label]


## One toast shows at a time. Messages that differ only in numbers merge; bad news jumps the queue.
func push_toast(t: String, kind: String) -> void:
	var key := _toast_key(t)
	if not toast.is_empty() and toast.key == key:
		toast.text = t
		toast_t = minf(toast_t, 0.3)
		feed.queue_redraw()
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
		_next_toast()
	feed.queue_redraw()


func has_toast(t: String) -> bool:
	return toast.get("text", "") == t or toasts.any(func(q: Dictionary) -> bool: return q.text == t)


func _toast_key(t: String) -> String:
	var out := ""
	for ch in t:
		if not (ch >= "0" and ch <= "9"):
			out += ch
	return out


func _next_toast() -> void:
	toast = {} if toasts.is_empty() else toasts.pop_front()
	toast_t = 0.0


func _milestone(total: int) -> void:
	while _tier < MILESTONES.size() and total >= MILESTONES[_tier][0]:
		callout = MILESTONES[_tier][1]
		callout_t = CALLOUT_TIME
		_tier += 1
		feed.queue_redraw()


## What the waypoint points at: a mission, job or named mark close to it, else the district.
func _place_name(pos: Vector3) -> String:
	var m := get_tree().get_first_node_in_group("missions")
	if m:
		for method: String in ["list", "list_jobs"]:
			if not m.has_method(method):
				continue
			for row: Dictionary in m.call(method):
				if row.has("pos") and (row.pos as Vector3).distance_to(pos) < 4.0:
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
	money_delta = delta
	_money_delta_t = 1.8
	cash.queue_redraw()


func _input(event: InputEvent) -> void:
	Kit.watch_device(event)


func _process(delta: float) -> void:
	# Kept apart from `visible`, which the game toggles: any open menu page hides the widgets.
	var m := get_tree().get_first_node_in_group("menus")
	root.visible = m == null or not m.call("is_open")
	if not visible or get_tree().paused:
		return
	var dt := minf(delta / maxf(0.02, Engine.time_scale), 0.1)
	_time += dt
	combo.tick(dt)
	_context(dt)
	_ready_t = _ready_t + dt if special >= 0.999 and not overclock else 0.0
	minimap.tick(dt)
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
			redraw_vitals = true
	if redraw_vitals or _was_pad != Kit.using_pad:
		vitals.queue_redraw()
	_was_pad = Kit.using_pad
	if absf(money_shown - money) > 0.5 or _money_punch > 0.0 or _money_delta_t > 0.0 or heat > 0 or _heat_flash > 0.0:
		money_shown = lerpf(money_shown, money, 1.0 - exp(-9.0 * dt))
		if absf(money_shown - money) < 1.0:
			money_shown = money
		_money_punch = maxf(0.0, _money_punch - dt * 4.0)
		_money_delta_t = maxf(0.0, _money_delta_t - dt)
		_heat_flash = maxf(0.0, _heat_flash - dt)
		cash.queue_redraw()
	var feed_dirty: bool = callout_t > 0.0 or minimap.district_t > 0.0
	callout_t = maxf(0.0, callout_t - dt)
	if not toast.is_empty():
		toast_t += dt
		if toast_t > _toast_life():
			_next_toast()
		feed_dirty = true
	if sub_time > 0.0:
		if combo.mode == "idle":
			_sub_shown = true
			sub_time -= dt
		else:
			# A line that has not shown yet waits for the slot, but not for ever.
			_sub_wait += dt
			if _sub_shown or _sub_wait > SUB_WAIT:
				sub_time = 0.0
		feed_dirty = true
	if feed_dirty:
		feed.queue_redraw()
	if timer >= 0.0 and timer < 10.0:
		mission.queue_redraw()


func in_combat() -> bool:
	return boss_frac >= 0.0 or not threats.is_empty() or _fight_t > 0.0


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
	var heat_a := move_toward(_heat_a, 1.0 if heat > 0 or _heat_flash > 0.0 else 0.0, dt * 4.0)
	var cash_a := move_toward(_cash_a, 0.0 if fight and _money_delta_t <= 0.0 else 1.0, dt * 4.0)
	if hp_a != _hp_a:
		_hp_a = hp_a
		vitals.queue_redraw()
	if heat_a != _heat_a or cash_a != _cash_a:
		_heat_a = heat_a
		_cash_a = cash_a
		cash.queue_redraw()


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
		# Straight behind would land on the combo stack: slide along the ellipse past it.
		if at.y > view.y * 0.78 and absf(at.x - centre.x) < 420.0:
			var side_x := 420.0 if at.x >= centre.x else -420.0
			at = centre + Vector2(side_x, radius.y * sqrt(1.0 - pow(side_x / radius.x, 2.0)))
			dir = (at - centre).normalized()
		var urgency := clampf(float(t.get("urgency", 0.5)), 0.0, 1.0)
		var s := (20.0 + 12.0 * urgency) * (1.0 + 0.2 * urgency * sin(_time * (8.0 + 10.0 * urgency)))
		var side := dir.orthogonal()
		var arrow := PackedVector2Array([at + dir * s, at - dir * s * 0.55 + side * s * 0.85, at - dir * s * 0.15, at - dir * s * 0.55 - side * s * 0.85])
		Kit.outline(overlay, arrow, Color(0, 0, 0, 0.85), 7.0)
		overlay.draw_colored_polygon(arrow, Color("ffd23c").lerp(Color("ff2438"), urgency))
		Kit.outline(overlay, arrow, Kit.WHITE, 2.0)


func _draw_vitals() -> void:
	var ci := vitals
	var frame := Rect2(0, 0, 138, 122)
	var pts := Kit.diamond_points(frame)
	ci.draw_colored_polygon(pts, Kit.GLASS)
	ci.draw_colored_polygon(Kit.diamond_points(frame.grow(-14)), Color(0.85, 0.92, 1.0, 0.1))
	ci.draw_texture_rect(LOGO, Rect2(25, 8, 92, 92), false)
	var ring := Kit.BLUE
	if overclock:
		ring = Kit.BLUE.lerp(Kit.WHITE, 0.5 + 0.5 * sin(_time * 14.0))
	if _hurt > 0.0:
		ring = ring.lerp(Color(1, 0.25, 0.25), _hurt)
	Kit.outline(ci, pts, ring, 5.0 if overclock else 3.0)
	var x := 146.0
	var low := hp_frac <= 0.3
	Kit.text(ci, Vector2(x + 8, 24), "HP", 18, Color(Kit.DIM, _hp_a), Kit.NUM, 0, 0.7 * _hp_a)
	Kit.text(ci, Vector2(x + 248, 24), str(ceili(hp_frac * G.max_hp)), 22, Color(Color(1, 0.4, 0.4) if low else Kit.WHITE, _hp_a), Kit.NUM, 2, 0.7 * _hp_a)
	var hp_rect := Rect2(x, 30, 250, 18)
	Kit.bar(ci, hp_rect, hp_shown, Color(1, 0.3, 0.3, 0.9 * _hp_a), Color(1, 1, 1, 0.1 * _hp_a))
	ci.draw_colored_polygon(Kit.bar_points(Rect2(hp_rect.position, Vector2(maxf(1.0, hp_rect.size.x * minf(hp_frac, hp_shown)), 18))), Color(Color(1.0, 0.36, 0.36) if low else Kit.WHITE, _hp_a))
	for i in range(1, 5):
		var sx := x + 50.0 * i
		ci.draw_line(Vector2(sx + 18 * Kit.SLANT, 30), Vector2(sx, 48), Color(0.01, 0.02, 0.04, 0.9 * _hp_a), 2.0)
	var full := special >= 0.999
	Kit.bar(ci, Rect2(x - 3, 55, 216, 11), special, Kit.BLUE.lerp(Kit.WHITE, 0.35 + 0.35 * sin(_time * 8.0)) if full or overclock else Kit.BLUE, Color(1, 1, 1, 0.1), 3)
	# Flow: three diamonds that ignite one by one.
	for i in 3:
		var at := Vector2(x + 232 + i * 17.0, 60.5)
		var lit := i < flow
		var fresh := _flow_pulse if lit and i == flow - 1 else 0.0
		var rr := 7.5 + fresh * 4.0
		var pip := PackedVector2Array([at + Vector2(0, -rr), at + Vector2(rr * 0.85, -1), at + Vector2(0, rr), at + Vector2(-rr * 0.85, -1)])
		ci.draw_colored_polygon(pip, Kit.BLUE.lerp(Kit.WHITE, fresh) if lit else Color(0.02, 0.04, 0.08, 0.75))
		Kit.outline(ci, pip, Kit.WHITE if lit else Color(1, 1, 1, 0.25), 1.5)
		if fresh > 0.0:
			ci.draw_arc(at, 9.0 + (1.0 - fresh) * 14.0, 0, TAU, 20, Color(Kit.BLUE, fresh), 2.0, true)
	if overclock:
		Kit.text(ci, Vector2(x, 87), "OVERCLOCK", 17, Kit.BLUE, Kit.NUM)
	elif full and _ready_t >= READY_TEXT_TIME:
		var at := Vector2(x + 6, 82)
		var glow := 0.5 + 0.5 * sin(_time * 5.0)
		ci.draw_circle(at, 10.0 + glow * 4.0, Color(Kit.BLUE, 0.18 + glow * 0.2))
		var pip := PackedVector2Array([at + Vector2(0, -8), at + Vector2(7, -1), at + Vector2(0, 8), at + Vector2(-7, -1)])
		ci.draw_colored_polygon(pip, Kit.BLUE.lerp(Kit.WHITE, glow))
		Kit.outline(ci, pip, Kit.WHITE, 1.5)
	elif full:
		var gw := Kit.glyph(ci, Vector2(x, 82), "overclock", 24)
		Kit.text(ci, Vector2(x + gw + 8, 88), "OVERCLOCK READY", 17, Kit.BLUE, Kit.NUM)
	# Coin blaster pips
	if max_ammo > 0:
		var ax := x - 8.0
		var ay := 106.0
		var shown := mini(max_ammo, 16)
		for i in shown:
			var p := Vector2(ax + 9 + i * 16.0, ay)
			var on := i < ammo * shown / max_ammo
			var d := PackedVector2Array([p + Vector2(0, -8), p + Vector2(7, -1), p + Vector2(0, 8), p + Vector2(-7, -1)])
			ci.draw_colored_polygon(d, Kit.WHITE if on else Color(1, 1, 1, 0.14))
			Kit.outline(ci, d, Color(0, 0, 0, 0.6), 1.0)
		Kit.text(ci, Vector2(ax + shown * 16.0 + 12, ay + 7), str(ammo), 20, Kit.WHITE if ammo > 0 else Color(1, 0.4, 0.4), Kit.NUM)


func _draw_cash() -> void:
	var ci := cash
	var w := ci.size.x
	var s := Kit.money_str(roundi(money_shown))
	var fs := 52
	var tw := Kit.text_size(s, fs, Kit.NUM).x
	var r := Rect2(w - tw - 56, 0, tw + 56, 68)
	if _cash_a > 0.01:
		Kit.panel(ci, r, Color(Kit.GLASS_SOFT, Kit.GLASS_SOFT.a * _cash_a), Color(Kit.BLUE, _cash_a), 16)
	var k := 1.0 + _money_punch * 0.18
	ci.draw_set_transform(Vector2(w - 28 - tw * 0.5, 34), 0.0, Vector2.ONE * k)
	Kit.text(ci, Vector2(0, 18), s, fs, Color(Kit.WHITE.lerp(Kit.BLUE, _money_punch), _cash_a), Kit.NUM, 1, 0.7 * _cash_a)
	ci.draw_set_transform(Vector2.ZERO)
	if _money_delta_t > 0.0 and money_delta != 0:
		Kit.text(ci, Vector2(r.position.x - 14, 44), ("+" if money_delta > 0 else "") + Kit.money_str(money_delta), 26, Color(Kit.BLUE if money_delta > 0 else Color(1, 0.4, 0.4), minf(1.0, _money_delta_t * 2.0)), Kit.NUM, 2)
	if _heat_a <= 0.01:
		return
	for i in 5:
		var on := i < heat
		var pulse := 0.0
		if on:
			pulse = 0.5 + 0.5 * sin(_time * (5.0 + heat) - i * 0.8)
		Kit.nova_badge(ci, Vector2(w - 26 - (4 - i) * 46.0, 114), 19.0, on, pulse * (2.0 if _heat_flash > 0.0 else 1.0), _heat_a)
	if heat > 0:
		Kit.text(ci, Vector2(w - 26 - 4 * 46 - 34, 121), "NOVA", 20, Color(Kit.AMBER, _heat_a), Kit.NUM, 2)


func _draw_mission() -> void:
	if mission_title.is_empty() and objective.is_empty():
		return
	var ci := mission
	var lines := Kit.wrap(objective, 420, 24, Kit.BOLD)
	var h := 44.0 + lines.size() * 28.0 + (22.0 if objective_progress >= 0.0 else 0.0)
	Kit.panel(ci, Rect2(0, 0, 468, h + 6), Kit.GLASS)
	Kit.text(ci, Vector2(26, 30), (mission_title if not mission_title.is_empty() else "OBJECTIVE").to_upper(), 18, Kit.BLUE, Kit.NUM)
	if timer >= 0.0:
		var col := Kit.WHITE
		if timer < 10.0:
			col = Color(1, 0.35, 0.35) if fmod(timer, 0.5) > 0.25 else Kit.WHITE
		Kit.text(ci, Vector2(448, 33), "%d:%04.1f" % [int(timer) / 60, fmod(timer, 60.0)], 30, col, Kit.NUM, 2)
	var y := 62.0
	for l in lines:
		Kit.text(ci, Vector2(26, y), l, 24, Kit.WHITE, Kit.BOLD)
		y += 28.0
	if objective_progress >= 0.0:
		Kit.bar(ci, Rect2(24, y - 14, 360, 10), objective_progress, Kit.BLUE)
		Kit.text(ci, Vector2(448, y - 3), "%d%%" % roundi(clampf(objective_progress, 0, 1) * 100), 18, Kit.DIM, Kit.NUM, 2)


func _draw_boss() -> void:
	if boss_frac < 0.0:
		return
	var w := boss.size.x
	var voss := boss_title.to_upper().contains("VOSS")
	var col := Kit.CRIMSON if voss else Kit.MAGENTA
	var bar := Rect2(0, 24, w - 4, 9)
	Kit.text(boss, Vector2(4, 17), boss_title.to_upper(), 20, Kit.WHITE, Kit.NUM)
	Kit.bar(boss, bar, boss_frac, col, Color(0.02, 0.03, 0.05, 0.8), 10)
	Kit.outline(boss, Kit.bar_points(bar), Kit.GOLD if voss else col, 1.5)


func _toast_life() -> float:
	return TOAST_TIME if toasts.is_empty() else TOAST_BUSY_TIME


func _draw_feed() -> void:
	var w := feed.size.x
	if not toast.is_empty():
		var a := clampf(minf(toast_t / 0.12, (_toast_life() - toast_t) / 0.25), 0.0, 1.0)
		var col := Kit.BLUE
		if toast.kind == "bad":
			col = Color(1, 0.38, 0.38)
		elif toast.kind == "money" or toast.kind == "good":
			col = Kit.WHITE
		var lines := Kit.wrap(toast.text, 380, 22, Kit.BOLD)
		var tw := 0.0
		for l in lines:
			tw = maxf(tw, Kit.text_size(l, 22).x)
		var slide := (1.0 - clampf(toast_t / 0.15, 0.0, 1.0)) * 80.0
		var r := Rect2(w - M - tw - 48 + slide, 200.0, tw + 48, 16.0 + lines.size() * 27.0)
		Kit.panel(feed, r, Color(Kit.GLASS, Kit.GLASS.a * a), Color(col, a), 12)
		for i in lines.size():
			Kit.text(feed, Vector2(r.position.x + 24, r.position.y + 29 + i * 27), lines[i], 22, Color(col, a), Kit.BOLD)
	if callout_t > 0.0:
		var age := CALLOUT_TIME - callout_t
		var a := clampf(minf(age / 0.1, callout_t / 0.3), 0.0, 1.0)
		var x := M - (1.0 - clampf(age / 0.14, 0.0, 1.0)) * 120.0
		var y := feed.size.y * 0.4
		Kit.text(feed, Vector2(x, y), callout, 60, Color(Kit.WHITE, a), Kit.NUM)
		feed.draw_colored_polygon(Kit.bar_points(Rect2(x, y + 14, Kit.text_size(callout, 60, Kit.NUM).x, 7)), Color(Kit.BLUE, a))
	if minimap.district_t > 0.0 and not in_combat():
		var t: float = minimap.district_t
		var a := clampf(minf((3.5 - t) / 0.18, t / 0.4), 0.0, 1.0)
		var at := Vector2(M + 4, feed.size.y - M - 270 - 24)
		Kit.text(feed, at + Vector2(0, -26), "ENTERING", 16, Color(Kit.BLUE, a), Kit.NUM)
		Kit.text(feed, at + Vector2(0, 6), minimap.district.to_upper(), 34, Color(Kit.WHITE, a), Kit.NUM)
	if sub_time > 0.0 and combo.mode == "idle" and G.settings.get("subtitles", true):
		var lines := Kit.wrap(sub_text, 900, 24)
		var bottom := feed.size.y - 58.0
		var top := bottom - lines.size() * 30.0
		var a := minf(1.0, sub_time / 0.25)
		var tw := Kit.text_size(sub_speaker, 22, Kit.NUM).x
		for l in lines:
			tw = maxf(tw, Kit.text_size(l, 24, Kit.BODY).x)
		feed.draw_colored_polygon(Kit.panel_points(Rect2(w * 0.5 - tw * 0.5 - 28, top - 28, tw + 56, lines.size() * 30.0 + 38), 14), Color(Kit.GLASS_SOFT, 0.66 * a))
		Kit.text(feed, Vector2(w * 0.5, top - 6), sub_speaker, 19, Color(Kit.faction_color(sub_speaker), a), Kit.NUM, 1)
		for i in lines.size():
			Kit.text(feed, Vector2(w * 0.5, top + 23 + i * 30), lines[i], 24, Color(Kit.WHITE, a), Kit.BODY, 1)


## World position to overlay coordinates; behind-camera points are mirrored to the lower screen edge.
func _screen(world: Vector3) -> Vector2:
	var cam := G.camera
	var p := cam.unproject_position(world)
	if cam.is_position_behind(world):
		var local := cam.global_transform.affine_inverse() * world
		p = overlay.size * 0.5 + Vector2(local.x, maxf(absf(local.y), 1.0)).normalized() * overlay.size.length()
	return p


func _draw_overlay() -> void:
	if is_instance_valid(G.camera) and G.camera.is_inside_tree():
		_draw_balance()
		if not in_combat():
			_draw_waypoint()
		_draw_threats()
		_draw_reticle()
	_draw_prompt()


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
	overlay.draw_arc(c, radius, a0, a1, 32, Color(0, 0.01, 0.03, 0.75), 8.0, true)
	overlay.draw_arc(c, radius, -PI / 2 - 0.5, -PI / 2 + 0.5, 24, Color(Kit.BLUE, 0.3), 4.0, true)
	for edge: float in [a0, a1 - 0.1]:
		overlay.draw_arc(c, radius, edge, edge + 0.1, 6, Kit.MAGENTA, 4.0, true)
	var ang := -PI / 2 + bal * 0.85
	overlay.draw_arc(c, radius, minf(-PI / 2, ang), maxf(-PI / 2, ang), 20, col, 4.0, true)
	var n := Vector2.from_angle(ang)
	var t := n.orthogonal()
	var tip := c + n * radius
	var d := PackedVector2Array([tip + n * 10, tip + t * 5, tip - n * 8, tip - t * 5])
	overlay.draw_colored_polygon(d, col if crit else Kit.WHITE)
	Kit.outline(overlay, d, col, 1.5)
	if crit:
		Kit.text(overlay, c + Vector2(0, -radius - 14), "BALANCE!", 15, col, Kit.NUM, 1)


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


func _draw_waypoint() -> void:
	if not minimap.waypoint_active or not is_instance_valid(G.player):
		return
	var dist := G.player.global_position.distance_to(minimap.waypoint)
	var a := clampf((dist - 6.0) / 14.0, 0.0, 1.0)
	if a <= 0.0:
		return
	var p := _screen(minimap.waypoint + Vector3.UP * 2.0)
	var view := overlay.size
	var centre := view * 0.5
	var rel := p - centre
	# Clear of the corner widgets above and the subtitle and combo slots below.
	var safe := Rect2(view.x * 0.17, 270.0, view.x * 0.66, view.y - 270.0 - 450.0)
	var behind := G.camera.is_position_behind(minimap.waypoint)
	var clamped := behind or not safe.has_point(p)
	p = p.clamp(safe.position, safe.end)
	var hero := _hero_rect()
	if Rect2(p.x - 90, p.y - 20, 180, 92).intersects(hero):
		p.y = hero.position.y - 80.0
		if p.y < safe.position.y:
			p = Vector2(hero.end.x + 110.0, safe.position.y)
	var d := PackedVector2Array([p + Vector2(0, -18), p + Vector2(13, -2), p + Vector2(0, 14), p + Vector2(-13, -2)])
	overlay.draw_colored_polygon(d, Color(Kit.BLUE, 0.9 * a))
	Kit.outline(overlay, d, Color(Kit.WHITE, a), 2.0)
	if clamped:
		var dir := rel.normalized() * (-1.0 if behind and rel.y < 0 else 1.0)
		var tip := p + dir * 30.0
		overlay.draw_colored_polygon(PackedVector2Array([tip + dir * 10, tip + dir.orthogonal() * 9, tip - dir.orthogonal() * 9]), Color(Kit.WHITE, a))
	var dist_text := "%d m" % roundi(dist)
	var pw := maxf(Kit.text_size(waypoint_name, 18, Kit.NUM).x, Kit.text_size(dist_text, 22, Kit.NUM).x) + 24.0
	var top := 21.0 if not waypoint_name.is_empty() else 45.0
	overlay.draw_colored_polygon(Kit.panel_points(Rect2(p.x - pw * 0.5, p.y + top, pw, 71.0 - top), 9), Color(0.008, 0.015, 0.035, 0.6 * a))
	Kit.text(overlay, p + Vector2(0, 40), waypoint_name, 18, Color(Kit.BLUE.lerp(Kit.WHITE, 0.4), a), Kit.NUM, 1)
	Kit.text(overlay, p + Vector2(0, 64), dist_text, 22, Color(Kit.WHITE, a), Kit.NUM, 1)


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
	var spin := _time * 2.0
	for i in 4:
		var a := spin + i * PI / 2
		overlay.draw_arc(p, 26.0, a - 0.35, a + 0.35, 8, Kit.WHITE, 3.0, true)
		overlay.draw_line(p + Vector2.from_angle(a) * 34.0, p + Vector2.from_angle(a) * 22.0, Kit.BLUE, 3.0, true)
	overlay.draw_circle(p, 3.0, Kit.BLUE)


func _context_prompt() -> Array:
	if not _manual_prompt.is_empty():
		return _manual_prompt
	if not is_instance_valid(G.player):
		return []
	var state: Variant = G.player.get("state")
	if state == null or not int(state) in [0, 1]: # GROUND, AIR
		return []
	var at := G.player.global_position
	for v in get_tree().get_nodes_in_group("vehicles"):
		var car := v as Node3D
		if car and car.global_position.distance_to(at) < 6.5:
			return ["interact", "SKITCH"]
	return []


func _draw_prompt() -> void:
	var p := _context_prompt()
	prompt_action = "" if p.is_empty() else str(p[0])
	prompt_text = "" if p.is_empty() else str(p[1])
	if p.is_empty():
		return
	var label := "HOLD" if prompt_text == "SKITCH" else "PRESS"
	var gw := Kit.glyph_width(prompt_action, 34)
	var lw := Kit.text_size(label, 22, Kit.NUM).x
	var w := lw + gw + Kit.text_size(prompt_text, 26, Kit.NUM).x + 74
	var r := Rect2(overlay.size.x - M - w, overlay.size.y - M - 58, w, 58)
	Kit.panel(overlay, r, Kit.GLASS, Kit.BLUE, 14)
	var x := r.position.x + 24
	x += Kit.text(overlay, Vector2(x, r.position.y + 37), label, 22, Kit.DIM, Kit.NUM) + 12
	x += Kit.glyph(overlay, Vector2(x, r.position.y + 29), prompt_action, 34) + 14
	Kit.text(overlay, Vector2(x, r.position.y + 39), prompt_text, 26, Kit.WHITE, Kit.NUM)
