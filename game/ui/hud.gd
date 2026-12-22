class_name Hud
extends CanvasLayer
## In-game HUD. Listens to G signals; reads player, camera and groups for the world-space markers.

const Kit := preload("res://ui/ui_kit.gd")
const Minimap := preload("res://ui/hud_minimap.gd")
const Combo := preload("res://ui/hud_combo.gd")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const M := 36.0
const TOAST_TIME := 3.0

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
var toasts: Array[Dictionary] = []
var sub_speaker := ""
var sub_text := ""
var sub_time := 0.0
var prompt_action := ""
var prompt_text := ""

var _time := 0.0
var _hurt := 0.0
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
	_place(boss, Control.PRESET_CENTER_TOP, Rect2(-380, 172, 760, 70))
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

	G.combo_updated.connect(func(line: String, p: int, m: int) -> void: combo.set_combo(line, p, m))
	G.combo_banked.connect(func(total: int, _line: String) -> void:
		combo.bank_target = cash.position + Vector2(cash.size.x - 90, 34)
		combo.bank(total))
	G.combo_lost.connect(func() -> void: combo.lose())
	G.bailed.connect(func() -> void: combo.lose())
	G.money_changed.connect(_on_money)
	G.hp_changed.connect(func(hp: float, mx: float) -> void:
		var f := hp / maxf(1.0, mx)
		if f < hp_frac:
			_hurt = 1.0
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
		feed.queue_redraw())
	G.mission_started.connect(func(_id: String, title: String) -> void:
		mission_title = title
		objective = ""
		objective_progress = -1.0
		timer = -1.0
		push_toast(title, "info")
		mission.queue_redraw())
	G.mission_objective.connect(func(t: String, p: float) -> void:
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
		boss.queue_redraw())
	G.waypoint_changed.connect(func(on: bool, pos: Vector3) -> void:
		minimap.waypoint_active = on
		minimap.waypoint = pos)
	G.turf_changed.connect(func(district: String, control: float) -> void:
		push_toast("%s  %d%% YOURS" % [district.to_upper(), roundi(control * 100)], "good"))
	G.collected.connect(func(kind: String, count: int, total: int) -> void:
		push_toast("%s  %d / %d" % [kind.to_upper(), count, total], "good"))
	G.enemy_downed.connect(func(kind: String, _pos: Vector3) -> void:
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
	sub_time = 0.0
	mission_title = ""
	objective = ""
	boss_frac = -1.0
	combo.mode = "idle"
	combo.tricks = PackedStringArray()
	for c: Control in [combo, mission, boss, feed]:
		c.queue_redraw()


## Contextual prompt from any system; empty action clears it.
func set_prompt(action: String, label: String) -> void:
	_manual_prompt = [] if action.is_empty() else [action, label]


func push_toast(t: String, kind: String) -> void:
	toasts.append({"text": t, "kind": kind, "t": 0.0})
	if toasts.size() > 4:
		toasts.pop_front()
	feed.queue_redraw()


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
	minimap.tick(dt)
	overlay.queue_redraw()
	var redraw_vitals := _hurt > 0.0 or overclock or special >= 0.999 or absf(hp_shown - hp_frac) > 0.002
	_hurt = maxf(0.0, _hurt - dt * 2.5)
	hp_shown = move_toward(hp_shown, hp_frac, dt * 0.6)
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
	var feed_dirty := false
	for t in toasts:
		t.t += dt
		feed_dirty = true
	while not toasts.is_empty() and toasts[0].t > TOAST_TIME:
		toasts.pop_front()
	if sub_time > 0.0:
		sub_time -= dt
		feed_dirty = true
	if feed_dirty:
		feed.queue_redraw()
	if timer >= 0.0 and timer < 10.0:
		mission.queue_redraw()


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
	Kit.text(ci, Vector2(x + 8, 24), "HP", 18, Kit.DIM, Kit.NUM)
	Kit.text(ci, Vector2(x + 248, 24), str(ceili(hp_frac * G.max_hp)), 22, Color(1, 0.4, 0.4) if low else Kit.WHITE, Kit.NUM, 2)
	var hp_rect := Rect2(x, 30, 250, 18)
	Kit.bar(ci, hp_rect, hp_shown, Color(1, 0.3, 0.3, 0.9))
	ci.draw_colored_polygon(Kit.bar_points(Rect2(hp_rect.position, Vector2(maxf(1.0, hp_rect.size.x * minf(hp_frac, hp_shown)), 18))), Color(1.0, 0.36, 0.36) if low else Kit.WHITE)
	for i in range(1, 5):
		var sx := x + 50.0 * i
		ci.draw_line(Vector2(sx + 18 * Kit.SLANT, 30), Vector2(sx, 48), Color(0.01, 0.02, 0.04, 0.9), 2.0)
	var full := special >= 0.999
	Kit.bar(ci, Rect2(x - 3, 55, 216, 11), special, Kit.BLUE.lerp(Kit.WHITE, 0.35 + 0.35 * sin(_time * 8.0)) if full or overclock else Kit.BLUE, Color(1, 1, 1, 0.1), 3)
	if overclock:
		Kit.text(ci, Vector2(x, 87), "OVERCLOCK", 17, Kit.BLUE, Kit.NUM)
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
	Kit.panel(ci, r, Kit.GLASS_SOFT, Kit.BLUE, 16)
	var k := 1.0 + _money_punch * 0.25
	ci.draw_set_transform(Vector2(w - 28 - tw * 0.5, 34), 0.0, Vector2.ONE * k)
	Kit.text(ci, Vector2(0, 18), s, fs, Kit.WHITE.lerp(Kit.BLUE, _money_punch), Kit.NUM, 1)
	ci.draw_set_transform(Vector2.ZERO)
	if _money_delta_t > 0.0 and money_delta != 0:
		Kit.text(ci, Vector2(r.position.x - 14, 44), ("+" if money_delta > 0 else "") + Kit.money_str(money_delta), 26, Color(Kit.BLUE if money_delta > 0 else Color(1, 0.4, 0.4), minf(1.0, _money_delta_t * 2.0)), Kit.NUM, 2)
	for i in 5:
		var on := i < heat
		var pulse := 0.0
		if on:
			pulse = 0.5 + 0.5 * sin(_time * (5.0 + heat) - i * 0.8)
		Kit.nova_badge(ci, Vector2(w - 26 - (4 - i) * 46.0, 104), 19.0, on, pulse * (2.0 if _heat_flash > 0.0 else 1.0))
	if heat > 0:
		Kit.text(ci, Vector2(w - 26 - 4 * 46 - 34, 111), "NOVA", 20, Kit.AMBER, Kit.NUM, 2)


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
	Kit.text(boss, Vector2(w * 0.5, 26), boss_title.to_upper(), 28, Kit.WHITE, Kit.NUM, 1)
	Kit.bar(boss, Rect2(0, 38, w - 4, 18), boss_frac, col, Color(0.02, 0.03, 0.05, 0.8), 10)
	Kit.outline(boss, Kit.bar_points(Rect2(0, 38, w - 4, 18)), Kit.GOLD if voss else col, 2.0)


func _draw_feed() -> void:
	var w := feed.size.x
	var y := 196.0
	for t in toasts:
		var a := minf(1.0, minf(t.t / 0.12, (TOAST_TIME - t.t) / 0.35))
		var col := Kit.BLUE
		if t.kind == "bad":
			col = Color(1, 0.38, 0.38)
		elif t.kind == "money" or t.kind == "good":
			col = Kit.WHITE
		var s: String = t.text
		var lines := Kit.wrap(s, 400, 22, Kit.BOLD)
		var tw := 0.0
		for l in lines:
			tw = maxf(tw, Kit.text_size(l, 22).x)
		var h := 16.0 + lines.size() * 27.0
		var slide := (1.0 - clampf(t.t / 0.15, 0.0, 1.0)) * 80.0
		var r := Rect2(w - M - tw - 48 + slide, y, tw + 48, h)
		Kit.panel(feed, r, Color(Kit.GLASS, Kit.GLASS.a * a), Color(col, a), 12)
		for i in lines.size():
			Kit.text(feed, Vector2(r.position.x + 24, y + 29 + i * 27), lines[i], 22, Color(col, a), Kit.BOLD)
		y += h + 10.0
	if sub_time > 0.0 and G.settings.get("subtitles", true):
		var lines := Kit.wrap(sub_text, 860, 28)
		var bottom := feed.size.y - 232.0
		var top := bottom - lines.size() * 36.0
		var a := minf(1.0, sub_time / 0.25)
		var sw := Kit.text_size(sub_speaker, 22, Kit.NUM).x
		var tw := sw
		for l in lines:
			tw = maxf(tw, Kit.text_size(l, 28, Kit.BODY).x)
		feed.draw_colored_polygon(Kit.panel_points(Rect2(w * 0.5 - tw * 0.5 - 28, top - 34, tw + 56, lines.size() * 36.0 + 46), 14), Color(Kit.GLASS_SOFT, 0.66 * a))
		Kit.text(feed, Vector2(w * 0.5, top - 8), sub_speaker, 22, Color(Kit.faction_color(sub_speaker), a), Kit.NUM, 1)
		for i in lines.size():
			Kit.text(feed, Vector2(w * 0.5, top + 27 + i * 36), lines[i], 28, Color(Kit.WHITE, a), Kit.BODY, 1)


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
		_draw_waypoint()
		_draw_reticle()
	_draw_prompt()


func _draw_balance() -> void:
	if not is_instance_valid(G.player):
		return
	var state: Variant = G.player.get("state")
	if state == null or not int(state) in [2, 3]: # GRIND, MANUAL
		return
	var bal := clampf(float(G.player.get("balance")), -1.0, 1.0)
	var head := G.player.global_position + Vector3.UP * 1.25
	if G.camera.is_position_behind(head):
		return
	var c := _screen(head)
	var radius := 112.0
	var a0 := -PI / 2 - 0.85
	var a1 := -PI / 2 + 0.85
	var crit := absf(bal) > 0.65
	var col := Kit.MAGENTA if crit else Kit.BLUE.lerp(Kit.MAGENTA, clampf((absf(bal) - 0.4) / 0.25, 0.0, 1.0))
	overlay.draw_arc(c, radius, a0, a1, 40, Color(0, 0.01, 0.03, 0.75), 16.0, true)
	overlay.draw_arc(c, radius, -PI / 2 - 0.5, -PI / 2 + 0.5, 30, Color(Kit.BLUE, 0.3), 8.0, true)
	for edge: float in [a0, a1]:
		overlay.draw_arc(c, radius, edge - 0.08 if edge == a1 else edge, edge if edge == a1 else edge + 0.08, 6, Kit.MAGENTA, 8.0, true)
	var ang := -PI / 2 + bal * 0.85
	overlay.draw_arc(c, radius, minf(-PI / 2, ang), maxf(-PI / 2, ang), 24, col, 8.0, true)
	var tip := c + Vector2.from_angle(ang) * radius
	var n := Vector2.from_angle(ang)
	var t := n.orthogonal()
	var d := PackedVector2Array([tip + n * 18, tip + t * 8, tip - n * 14, tip - t * 8])
	overlay.draw_colored_polygon(d, col if crit else Kit.WHITE)
	Kit.outline(overlay, d, col, 2.0)
	Kit.text(overlay, c + Vector2(0, -radius - 22), "BALANCE!" if crit else ("GRIND" if int(state) == 2 else "MANUAL"), 18, col, Kit.NUM, 1)


func _draw_waypoint() -> void:
	if not minimap.waypoint_active:
		return
	var p := _screen(minimap.waypoint + Vector3.UP * 2.0)
	var centre := overlay.size * 0.5
	# Ellipse keeps the marker clear of the corner widgets and the combo line.
	var radius := overlay.size * Vector2(0.36, 0.26)
	var rel := p - centre
	var q := Vector2(rel.x / radius.x, rel.y / radius.y).length()
	var clamped := q > 1.0 or G.camera.is_position_behind(minimap.waypoint)
	if q > 1.0:
		p = centre + rel / q
	var d := PackedVector2Array([p + Vector2(0, -18), p + Vector2(13, -2), p + Vector2(0, 14), p + Vector2(-13, -2)])
	overlay.draw_colored_polygon(d, Color(Kit.BLUE, 0.9))
	Kit.outline(overlay, d, Kit.WHITE, 2.0)
	if clamped:
		var dir := (p - centre).normalized()
		var tip := p + dir * 30.0
		overlay.draw_colored_polygon(PackedVector2Array([tip + dir * 10, tip + dir.orthogonal() * 9, tip - dir.orthogonal() * 9]), Kit.WHITE)
	if is_instance_valid(G.player):
		Kit.text(overlay, p + Vector2(0, 40), "%d m" % roundi(G.player.global_position.distance_to(minimap.waypoint)), 22, Kit.WHITE, Kit.NUM, 1)


func _draw_reticle() -> void:
	var c := get_tree().get_first_node_in_group("combat")
	if c == null:
		return
	var v: Variant = c.get("aim_target")
	if not (v is Object and is_instance_valid(v) and v is Node3D):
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
