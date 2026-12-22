extends Control
## Draws the current page of Menus and owns the clickable rects.

const Kit := preload("res://ui/ui_kit.gd")
const Loader := preload("res://ui/loader.gd")
const ART: Texture2D = preload("res://assets/tex/ui/keyart.jpg")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const OPEN_TIME := 0.16
const BLUR := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 3.2).rgb;
	float shade = mix(0.9, 0.66, smoothstep(0.1, 0.9, SCREEN_UV.x));
	COLOR = vec4(mix(c, vec3(0.008, 0.015, 0.032), shade), 1.0);
}
"""

var menus: Node ## Menus
var rects: Array[Rect2] = []

var _blur := ColorRect.new()
var _art := Control.new()
var _ui := Control.new()
var _t := 0.0
var _time := 0.0
var _back_rect := Rect2()
var _flash_id := ""
var _flash := 0.0
var _deny := 0.0
var _tab_rects: Array[Rect2] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = BLUR
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_blur.material = mat
	for c: Control in [_blur, _art, _ui]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_art.draw.connect(_draw_backdrop)
	_ui.draw.connect(_draw_page)


func opened() -> void:
	_t = 0.0
	rects.clear()
	_redraw()


func bought(id: String) -> void:
	_flash_id = id
	_flash = 1.0


func denied() -> void:
	_deny = 1.0


func tab_at(at: Vector2) -> int:
	for i in _tab_rects.size():
		if _tab_rects[i].has_point(at):
			return i
	return -1


func item_at(at: Vector2) -> int:
	for i in mini(rects.size(), menus.items.size()):
		if rects[i].has_point(at):
			return i
	return -1


func back_hit(at: Vector2) -> bool:
	return _back_rect.has_point(at)


func drag_slider(i: int, at: Vector2) -> void:
	var it: Dictionary = menus.items[i]
	var track := _track(rects[i])
	var f := clampf((at.x - track.position.x) / track.size.x, 0.0, 1.0)
	menus.set_value(it.id, clampf(snappedf(lerpf(it.min, it.max, f), it.step), it.min, it.max))


func _process(delta: float) -> void:
	if not visible:
		return
	var dt := minf(delta / maxf(0.02, Engine.time_scale), 0.05)
	_t += dt
	_time += dt
	_flash = maxf(0.0, _flash - dt * 2.0)
	_deny = maxf(0.0, _deny - dt * 2.5)
	_redraw()


func _redraw() -> void:
	var from_title := _from_title()
	_blur.visible = not from_title and not menus.page in ["results", "photo"]
	var k := clampf(_t / OPEN_TIME, 0.0, 1.0)
	_ui.modulate.a = 0.25 + 0.75 * k
	_ui.position.x = -28.0 * pow(1.0 - k, 2.0)
	_art.queue_redraw()
	_ui.queue_redraw()


func _from_title() -> bool:
	if menus.page in ["title_press", "title"]:
		return true
	return not menus.stack.is_empty() and menus.stack[0].page in ["title_press", "title"]


func _draw_backdrop() -> void:
	var w := size.x
	var h := size.y
	if menus.page == "results":
		Loader.cover(_art, ART, size)
		_gradient(0.0, w * 0.45, 0.82, 0.78)
		_gradient(w * 0.45, w * 0.72, 0.78, 0.1)
	elif _from_title():
		# The 3D city stays visible; only the left side is shaded for type.
		var wide: bool = menus.page in ["settings", "howto"]
		_gradient(0.0, w * (0.66 if wide else 0.3), 0.92, 0.86 if wide else 0.62)
		_gradient(w * (0.66 if wide else 0.3), w * (0.88 if wide else 0.62), 0.86 if wide else 0.62, 0.0)
		_art.draw_rect(Rect2(0, h - 90, w, 90), Color(0, 0.008, 0.025, 0.45))


func _gradient(x0: float, x1: float, a0: float, a1: float) -> void:
	var c := Color(0.004, 0.01, 0.028)
	_art.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x0, size.y)]), PackedColorArray([Color(c, a0), Color(c, a1), Color(c, a1), Color(c, a0)]))


func _draw_page() -> void:
	rects.clear()
	rects.resize(menus.items.size())
	_back_rect = Rect2()
	_tab_rects.clear()
	match menus.page:
		"first": _page_first()
		"photo": _page_photo()
		"title_press": _page_press()
		"title": _page_title()
		"confirm_new": _page_dialog("NEW GAME", "Starting over erases your money, upgrades, missions and turf. Settings stay.")
		"pause": _page_pause()
		"settings": _page_settings()
		"howto": _page_howto()
		"map": _page_map()
		"mission": _page_mission()
		"shop": _page_shop()
		"results": _page_results()
		"down": _page_down()


# ---------------------------------------------------------------- first time and photo

const FIRST := [
	["ROLL AND POP", [["fwd", "Push to pick up speed"], ["ollie", "Hold to crouch, release to ollie"], ["manual", "Manual to keep a combo alive"]]],
	["TRICK IT OUT", [["flip", "Flip in the air, add a direction"], ["grab", "Hold to grab, let go before you land"], ["grind", "Press near a rail or ledge to grind"]]],
	["TAKE IT BACK", [["attack", "Board bash"], ["blast", "Coin blaster"], ["overclock", "Overclock when the meter is full"]]],
]


func _page_first() -> void:
	var w := 760.0
	var x := (size.x - w) * 0.5
	var y := size.y * 0.5 - 330.0
	var step: int = menus.first_step
	Kit.panel(_ui, Rect2(x, y, w, 660), Kit.GLASS, Kit.BLUE, 34)
	_ui.draw_texture_rect(LOGO, Rect2(x + w - 150, y + 26, 104, 104), false)
	Kit.text(_ui, Vector2(x + 56, y + 70), "FIRST TIME?", 26, Kit.BLUE, Kit.NUM)
	Kit.text(_ui, Vector2(x + 56, y + 128), FIRST[step][0], 50, Kit.WHITE, Kit.NUM)
	var ry := y + 210.0
	for row: Array in FIRST[step][1]:
		Kit.glyph(_ui, Vector2(x + 56, ry), row[0], 46)
		Kit.text(_ui, Vector2(x + 190, ry + 10), row[1], 28, Kit.WHITE, Kit.BODY)
		ry += 72.0
	for i in 3:
		Kit.bar(_ui, Rect2(x + 56 + i * 66.0, y + 420, 54, 10), 1.0 if i <= step else 0.0, Kit.BLUE, Color(1, 1, 1, 0.16))
	Kit.text(_ui, Vector2(x + w - 56, y + 432), "%d / 3" % (step + 1), 22, Kit.DIM, Kit.NUM, 2)
	_button(0, Rect2(x + 56, y + 462, w - 112, 70), 34)
	_button(1, Rect2(x + 56, y + 546, 220, 54), 26, false)
	_footer([["accept", "SELECT"]], "PREVIOUS" if step > 0 else "SKIP", size.x * 0.5, 1)


func _page_photo() -> void:
	var p: Node = menus.photo
	_ui.draw_rect(Rect2(0, size.y - 110, size.x, 110), Color(0, 0.008, 0.025, 0.55))
	Kit.text(_ui, Vector2(56, 74), "PHOTO MODE", 34, Kit.WHITE, Kit.NUM)
	if p.saved_t > 0.0:
		Kit.text(_ui, Vector2(56, 112), "Saved to " + ProjectSettings.globalize_path(p.last_file), 20, Kit.BLUE, Kit.BODY)
	_button(0, Rect2(size.x - 420, size.y - 88, 320, 58), 28, false)
	var pad: bool = Kit.using_pad
	var x := 56.0
	for pair: Array in [["STICKS" if pad else "WASD / DRAG", "ORBIT"], ["LT RT" if pad else "Q E / WHEEL", "ZOOM"]]:
		x += Kit.text(_ui, Vector2(x, size.y - 52), pair[0], 20, Kit.WHITE, Kit.NUM) + 10.0
		x += Kit.text(_ui, Vector2(x, size.y - 52), pair[1], 20, Kit.DIM, Kit.BODY) + 34.0
	_footer([["accept", "SAVE PHOTO"]], "EXIT", x + 20.0)


# ---------------------------------------------------------------- shared parts

func _header(title: String, sub: String = "") -> void:
	Kit.text(_ui, Vector2(120, 132), title, 66, Kit.WHITE, Kit.NUM)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(122, 152, 110, 8)), Kit.BLUE)
	if not sub.is_empty():
		Kit.text(_ui, Vector2(256, 165), sub, 22, Kit.DIM, Kit.BODY)


## Key hints bottom left, ending with the way out. The back hint is clickable.
func _footer(hints: Array, back_label: String = "BACK", x: float = 120.0, align: int = 0) -> void:
	var y := size.y - (59.0 if menus.page == "photo" else 48.0)
	var all := hints.duplicate()
	if not back_label.is_empty():
		all.append(["back", back_label])
	var total := Kit.hint_row(_ui, Vector2(x, y), all, align)
	if not back_label.is_empty():
		var bw := Kit.glyph_width("back") + 10.0 + Kit.text_size(back_label, 20, Kit.BODY).x
		_back_rect = Rect2(x - total * 0.5 * align + total - bw - 8, y - 22, bw + 16, 44)


func _button(i: int, r: Rect2, fs: int = 34, tag: bool = true) -> void:
	rects[i] = r
	var it: Dictionary = menus.items[i]
	var on: bool = menus.sel == i
	if on:
		var shift := 14.0
		var rr := Rect2(r.position + Vector2(shift, 0), r.size)
		_ui.draw_colored_polygon(Kit.panel_points(rr, 16), Kit.BLUE)
		_ui.draw_colored_polygon(Kit.bar_points(Rect2(r.position.x - 6, r.position.y, 8, r.size.y)), Kit.WHITE)
		Kit.text(_ui, Vector2(rr.position.x + 30, r.get_center().y + fs * 0.35), it.label, fs, Color(0.01, 0.03, 0.08), Kit.NUM, 0, 0.0)
	else:
		_ui.draw_colored_polygon(Kit.panel_points(r, 16), Kit.GLASS_SOFT)
		Kit.text(_ui, Vector2(r.position.x + 30, r.get_center().y + fs * 0.35), it.label, fs, Kit.WHITE if it.enabled else Color(1, 1, 1, 0.3), Kit.NUM)
	if tag and it.get("recommended", false):
		var label := "RECOMMENDED"
		var w := Kit.text_size(label, 15, Kit.NUM).x + 24
		var t := Rect2(r.end.x - w + (14.0 if on else 0.0) - 18, r.get_center().y - 13, w, 26)
		_ui.draw_colored_polygon(Kit.bar_points(t), Color(0.01, 0.03, 0.08, 0.9) if on else Color(Kit.BLUE, 0.2))
		Kit.text(_ui, Vector2(t.get_center().x + 3, t.position.y + 19), label, 15, Kit.WHITE if on else Kit.BLUE, Kit.NUM, 1, 0.0)


func _list(from: int, pos: Vector2, w: float, h: float, gap: float, fs: int) -> void:
	for i in range(from, menus.items.size()):
		_button(i, Rect2(pos + Vector2(0, (i - from) * (h + gap)), Vector2(w, h)), fs)


func _wordmark(x: float, y: float, k: float) -> void:
	_ui.draw_texture_rect(LOGO, Rect2(x, y, 190 * k, 190 * k), false)
	var fs := int(98 * k)
	Kit.text(_ui, Vector2(x, y + 190 * k + fs), "SHOEMONEY", fs, Kit.WHITE, Kit.WORDMARK)
	var by := y + 190 * k + fs * 1.98
	var w := Kit.text_size("SHOEMONEY", fs, Kit.WORDMARK).x
	var sub_fs := int(fs * w / Kit.text_size("NEON GRIND", fs, Kit.WORDMARK).x)
	Kit.text(_ui, Vector2(x, by), "NEON GRIND", sub_fs, Kit.BLUE, Kit.WORDMARK)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(x + 2, by + 22 * k, w, 6)), Kit.BLUE)


# ---------------------------------------------------------------- pages

func _page_press() -> void:
	_wordmark(120, size.y * 0.5 - 300, 1.0)
	var r := Rect2(120, size.y * 0.5 + 220, 420, 64)
	rects[0] = r
	Kit.text(_ui, Vector2(120, r.position.y + 42), "PRESS ANY KEY", 38, Color(Kit.WHITE, 0.8 + 0.2 * sin(_time * 4.0)), Kit.NUM)


func _page_title() -> void:
	_wordmark(120, 66, 0.82)
	var n: int = menus.items.size()
	_list(0, Vector2(120, size.y - 110 - n * 74.0), 470, 62, 12, 32)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


func _page_dialog(title: String, body: String) -> void:
	_header(title, "Are you sure?")
	var y := 260.0
	for l in Kit.wrap(body, 640, 30):
		Kit.text(_ui, Vector2(120, y), l, 30, Kit.WHITE, Kit.BODY)
		y += 42.0
	_list(0, Vector2(120, y + 30), 640, 66, 14, 30)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


func _page_pause() -> void:
	_header("PAUSED", G.city.call("district_at", G.player.global_position).to_upper() if G.city and is_instance_valid(G.player) and G.city.has_method("district_at") else "")
	_list(0, Vector2(120, 224), 520, 62, minf(14.0, (size.y - 330.0) / 8.0 - 62.0), 30)
	var x := size.x - 120.0 - 460.0
	Kit.panel(_ui, Rect2(x, 232, 460, 330))
	_ui.draw_texture_rect(LOGO, Rect2(x + 310, 252, 120, 120), false)
	var rows := [["CASH", Kit.money_str(G.money)], ["BEST COMBO", Kit.num_str(G.best_combo)], ["TOTAL SCORE", Kit.num_str(G.total_score)]]
	var y := 292.0
	for row: Array in rows:
		Kit.text(_ui, Vector2(x + 36, y), row[0], 18, Kit.BLUE, Kit.NUM)
		Kit.text(_ui, Vector2(x + 36, y + 48), row[1], 48, Kit.WHITE, Kit.NUM)
		y += 92.0
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "RESUME")


func _track(r: Rect2) -> Rect2:
	return Rect2(r.position.x + r.size.x - 440, r.get_center().y - 7, 300, 14)


func _page_settings() -> void:
	_header("SETTINGS", "Changes apply at once and are saved.")
	var n: int = menus.items.size()
	var step := minf(70.0, (size.y - 310.0) / n)
	var fs := 26
	for i in n:
		var it: Dictionary = menus.items[i]
		var r := Rect2(120, 206 + i * step, 900, step - 8)
		if it.id == "back":
			_button(i, Rect2(r.position, Vector2(240, r.size.y)), fs)
			continue
		rects[i] = r
		var on: bool = menus.sel == i
		_ui.draw_colored_polygon(Kit.panel_points(r, 14), Color(Kit.BLUE_DEEP, 0.75) if on else Kit.GLASS_SOFT)
		if on:
			_ui.draw_colored_polygon(Kit.bar_points(Rect2(r.position.x - 14, r.position.y, 8, r.size.y)), Kit.BLUE)
		var cy := r.get_center().y
		Kit.text(_ui, Vector2(r.position.x + 30, cy + 9), it.label, fs, Kit.WHITE, Kit.NUM)
		var v: Variant = G.settings.get(it.id)
		if it.kind == "slider":
			var f := inverse_lerp(it.min, it.max, float(v))
			var tr := _track(r)
			Kit.bar(_ui, tr, f, Kit.WHITE if on else Kit.BLUE, Color(1, 1, 1, 0.14), 10)
			Kit.text(_ui, Vector2(r.end.x - 30, cy + 9), "%d%%" % roundi(float(v) * 100.0), fs, Kit.WHITE, Kit.NUM, 2)
		else:
			var label: String = menus.QUALITY[int(v)] if it.kind == "choice" else ("ON" if v else "OFF")
			var mid := r.end.x - 200.0
			Kit.text(_ui, Vector2(mid, cy + 9), label, fs, Kit.WHITE if it.kind == "choice" or v else Kit.DIM, Kit.NUM, 1)
			for side: float in [-1.0, 1.0]:
				var tip := Vector2(mid + side * 100.0, cy)
				_ui.draw_colored_polygon(PackedVector2Array([tip + Vector2(side * 10, 0), tip + Vector2(-side * 4, -10), tip + Vector2(-side * 4, 10)]), Kit.WHITE if on else Kit.DIM)
	_footer([["nav", "MOVE"], ["adjust", "ADJUST"], ["accept", "TOGGLE"]])


func _page_howto() -> void:
	_header("TRICK LIST" if not _from_title() else "HOW TO PLAY", "Chain tricks. Land them. The combo banks when you roll clean.")
	var cols := [
		[["SKATE", [["fwd", "Push"], ["ollie", "Ollie: hold, then release"], ["boost", "Boost (burns special)"], ["manual", "Manual, or revert on landing"], ["grind", "Near a rail: grind"], ["grind", "Hold in the air: wallride"], ["interact", "Hold near a car: skitch"], ["respawn", "Respawn"]]],
		["FIGHT", [["attack", "Board bash"], ["blast", "Coin blaster"], ["overclock", "Overclock: slow time, double points"]]]],
		[["FLIP  (in the air + direction)", [["flip", "Kickflip"], ["flip", "Left: Heelflip"], ["flip", "Back: 360 Shove-It"], ["flip", "Forward: Tre Flip"], ["flip", "Right: Hardflip"]]],
		["GRAB  (hold in the air + direction)", [["grab", "Melon"], ["grab", "Right: Indy"], ["grab", "Forward: Nosegrab"], ["grab", "Back: Tailgrab"], ["grab", "Left: Method"]]]],
	]
	var gap := 40.0
	var cw := minf(700.0, (size.x - 240.0 - gap) * 0.5)
	for c in 2:
		var x := 120.0 + c * (cw + gap)
		var y := 216.0
		for block: Array in cols[c]:
			var rows: Array = block[1]
			Kit.panel(_ui, Rect2(x, y, cw, 62 + rows.size() * 43.0), Kit.GLASS)
			Kit.text(_ui, Vector2(x + 30, y + 40), block[0], 24, Kit.BLUE, Kit.NUM)
			var ry := y + 76.0
			for row: Array in rows:
				Kit.glyph(_ui, Vector2(x + 30, ry), row[0], 32)
				Kit.text(_ui, Vector2(x + 140, ry + 8), row[1], 23, Kit.WHITE, Kit.BODY)
				ry += 43.0
			y += 62 + rows.size() * 43.0 + 20.0
	_button(0, Rect2(size.x - 120 - 300, size.y - 80, 300, 56), 28, false)
	_footer([["accept", "CLOSE"]])


func _map_rect() -> Rect2:
	var side := minf(size.y - 310.0, size.x * 0.5)
	return Rect2(120, 196, side, side)


func _page_map() -> void:
	_header("MAP & MISSIONS", "Turf %d%% yours" % roundi(_turf_total() * 100.0))
	var rep: Dictionary = menus.reputation()
	if not rep.is_empty():
		var rx := size.x - 120.0
		Kit.text(_ui, Vector2(rx, 108), "REPUTATION" if str(rep.title).is_empty() else str(rep.title).to_upper(), 18, Kit.BLUE, Kit.NUM, 2)
		Kit.text(_ui, Vector2(rx, 150), "LEVEL %d" % rep.level, 44, Kit.WHITE, Kit.NUM, 2)
		if rep.progress >= 0.0:
			Kit.bar(_ui, Rect2(rx - 224, 162, 220, 9), rep.progress, Kit.BLUE, Color(1, 1, 1, 0.14))
	var mr := _map_rect()
	Kit.panel(_ui, mr.grow(14), Kit.GLASS, Kit.BLUE, 30)
	var k := mr.size.x / 340.0
	Kit.city_geo(G.city)
	_ui.draw_set_transform(mr.get_center(), 0.0, Vector2.ONE * k)
	Kit.district_map(_ui, G.turf)
	_ui.draw_set_transform(Vector2.ZERO)
	var to_map := func(p: Vector3) -> Vector2: return mr.get_center() + Vector2(p.x, p.z) * k
	# Label anchors sit off the district centres so mission markers stay readable.
	var centres := {"Diamond Plaza": Vector3(0, 0, -32), "The Cut": Vector3(-119, 0, 20), "Razorback Yard": Vector3(116, 0, 146), "Chrome Heights": Vector3(116, 0, -88), "Neon Row": Vector3(0, 0, -138)}
	for d: String in centres:
		var p: Vector2 = to_map.call(centres[d])
		var label := d.to_upper()
		Kit.text(_ui, p + Vector2(0, -2), label, 17, Kit.WHITE, Kit.NUM, 1, 1.0)
		Kit.text(_ui, p + Vector2(0, 20), "%d%%" % roundi(float(G.turf.get(d, 0.0)) * 100.0), 19, Kit.BLUE, Kit.NUM, 1, 1.0)
	if is_instance_valid(G.player):
		var p: Vector2 = to_map.call(G.player.global_position)
		_ui.draw_circle(p, 9, Kit.WHITE)
		_ui.draw_circle(p, 5, Kit.BLUE)
		Kit.text(_ui, p + Vector2(0, -14), "YOU", 15, Kit.WHITE, Kit.NUM, 1, 1.0)
	var lx := mr.end.x + 70.0
	var lw := minf(720.0, size.x - lx - 100.0)
	var n: int = menus.items.size()
	var top := 196.0
	if menus.map_tabs.size() > 1:
		var tx := lx
		for i in menus.map_tabs.size():
			var label: String = menus.map_tabs[i]
			var tab := Rect2(tx, 196, Kit.text_size(label, 24, Kit.NUM).x + 56, 46)
			var here: bool = menus.map_tab == i
			_ui.draw_colored_polygon(Kit.bar_points(tab), Kit.WHITE if here else Kit.GLASS_SOFT)
			Kit.text(_ui, Vector2(tab.get_center().x + 5, 227), label, 24, Color(0.01, 0.03, 0.08) if here else Kit.WHITE, Kit.NUM, 1, 0.0)
			_tab_rects.append(tab)
			tx += tab.size.x + 14
		top = 262.0
	# Long lists scroll so the two fixed rows and the blurb always fit.
	var fixed := 2
	var rows := n - fixed
	var step := 58.0
	var fit := maxi(1, int((size.y - top - 250.0) / step) - fixed)
	var first := clampi(menus.sel - int(fit / 2), 0, maxi(0, rows - fit))
	var chosen: Dictionary = {}
	var line := 0
	for i in n:
		var it: Dictionary = menus.items[i]
		if i < rows and (i < first or i >= first + fit):
			rects[i] = Rect2()
			continue
		var r := Rect2(lx, top + line * step, lw, step - 8)
		line += 1
		_button(i, r, 24, false)
		if it.kind != "mission":
			continue
		var row: Dictionary = it.row
		var state := "DONE" if row.get("done", false) else (Kit.money_str(int(row.get("reward", 0))) if row.get("unlocked", true) else "LOCKED")
		if row.get("active", false):
			state = "ACTIVE"
		var on: bool = menus.sel == i
		Kit.text(_ui, Vector2(r.end.x - 24, r.get_center().y + 8), state, 22, Color(0.01, 0.03, 0.08) if on else (Kit.BLUE if row.get("unlocked", true) else Color(1, 1, 1, 0.3)), Kit.NUM, 2, 0.0)
		var p: Vector2 = to_map.call(row.get("pos", Vector3.ZERO))
		var mc := Kit.WHITE if row.get("unlocked", true) else Color(1, 1, 1, 0.35)
		var d := PackedVector2Array([p + Vector2(0, -12), p + Vector2(10, -1), p + Vector2(0, 11), p + Vector2(-10, -1)])
		if not row.has("pos"):
			continue
		_ui.draw_colored_polygon(d, Color(0.01, 0.03, 0.08) if not row.get("done", false) else Kit.BLUE)
		Kit.outline(_ui, d, mc, 2.0)
		if on:
			chosen = row
			_ui.draw_arc(p, 20.0 + 3.0 * sin(_time * 5.0), 0, TAU, 32, Kit.WHITE, 3.0, true)
	var shop_marks: Variant = G.city.get("marks") if G.city else null
	if shop_marks is Dictionary and (shop_marks as Dictionary).has("shop"):
		Kit.pin(_ui, to_map.call(shop_marks["shop"]), "$", Kit.WHITE, Kit.BLUE_DEEP, 11.0)
	if not chosen.is_empty():
		var y := top + line * step + 36
		var lines := Kit.wrap(str(chosen.get("blurb", "")), lw - 40, 25)
		for l in lines:
			Kit.text(_ui, Vector2(lx + 20, y), l, 25, Kit.WHITE, Kit.BODY)
			y += 34.0
	elif menus.mission_rows.is_empty():
		Kit.text(_ui, Vector2(lx + 20, top + line * step + 36), "Nothing posted yet.", 25, Kit.DIM, Kit.BODY)
	if first > 0:
		Kit.text(_ui, Vector2(lx + lw + 24, top + 30), "▲", 20, Kit.DIM, Kit.BODY, 1)
	if first + fit < rows:
		Kit.text(_ui, Vector2(lx + lw + 24, top + (fit - 1) * step + 30), "▼", 20, Kit.DIM, Kit.BODY, 1)
	var hints := [["nav", "MOVE"], ["accept", "CHOOSE"]]
	if menus.map_tabs.size() > 1:
		hints.append(["adjust", "SWITCH TAB"])
	_footer(hints)


func _turf_total() -> float:
	var sum := 0.0
	for d: String in G.turf:
		sum += float(G.turf[d])
	return sum / maxf(1.0, G.turf.size())


func _page_mission() -> void:
	var row: Dictionary = menus.map_pick
	_header(str(row.get("title", "")).to_upper(), "")
	var y := 250.0
	for l in Kit.wrap(str(row.get("blurb", "")), 680, 30):
		Kit.text(_ui, Vector2(120, y), l, 30, Kit.WHITE, Kit.BODY)
		y += 42.0
	var note := "Reward " + Kit.money_str(int(row.get("reward", 0)))
	if not row.get("unlocked", true):
		note = "LOCKED: finish the mission before it."
	Kit.text(_ui, Vector2(120, y + 16), note, 30, Kit.BLUE, Kit.NUM)
	_list(0, Vector2(120, y + 60), 640, 66, 14, 30)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


func _page_shop() -> void:
	_header("SHOE HQ SHOP", "")
	var cash := Kit.money_str(G.money)
	Kit.text(_ui, Vector2(size.x - 120, 132), cash, 60, Kit.WHITE, Kit.NUM, 2)
	Kit.text(_ui, Vector2(size.x - 120, 164), "YOUR CASH", 18, Kit.BLUE, Kit.NUM, 2)
	var gap := 28.0
	var cw := (size.x - 240.0 - gap * 2.0) / 3.0
	var tints: int = menus.tint_rows.size()
	var ch := minf(320.0, (size.y - (470.0 if tints > 0 else 390.0)) * 0.5)
	var n: int = menus.shop_rows.size()
	for i in n:
		var it: Dictionary = menus.items[i]
		var row: Dictionary = it.row
		var r := Rect2(120 + (i % 3) * (cw + gap), 206 + int(i / 3) * (ch + gap), cw, ch)
		rects[i] = r
		var on: bool = menus.sel == i
		var shake := sin(_time * 50.0) * 8.0 * _deny if on else 0.0
		var rr := Rect2(r.position + Vector2(shake, 0), r.size)
		Kit.panel(_ui, rr, Color(0.0, 0.2, 0.36, 0.94) if on else Kit.GLASS, Kit.BLUE, 26)
		if on:
			Kit.outline(_ui, Kit.panel_points(rr, 26), Kit.BLUE, 4.0)
		if _flash > 0.0 and menus.items[i].id == "buy:" + _flash_id:
			_ui.draw_colored_polygon(Kit.panel_points(rr, 26), Color(1, 1, 1, _flash * 0.5))
		var x := rr.position.x + 34
		Kit.text(_ui, Vector2(x, rr.position.y + 52), str(row.name).to_upper(), 32, Kit.WHITE, Kit.NUM)
		Kit.text(_ui, Vector2(x, rr.position.y + 92), str(row.get("desc", row.get("blurb", ""))), 23, Kit.DIM, Kit.BODY)
		var top: int = row.max
		var pw := minf(60.0, (cw - 190.0) / top)
		for p in top:
			Kit.bar(_ui, Rect2(x + p * (pw + 8), rr.position.y + 118, pw, 16), 1.0 if p < row.level else 0.0, Kit.BLUE, Color(1, 1, 1, 0.14))
		Kit.text(_ui, Vector2(rr.end.x - 26, rr.position.y + 133), "LV %d/%d" % [row.level, top], 22, Kit.WHITE, Kit.NUM, 2)
		var foot := rr.end.y - 30.0
		var status := "MAXED OUT"
		var col := Kit.BLUE
		if row.price >= 0:
			Kit.text(_ui, Vector2(x, foot), Kit.money_str(row.price), 42, Kit.WHITE if row.can_buy else Kit.DIM, Kit.NUM)
			status = "BUY" if row.can_buy else ("SHOP OFFLINE" if not row.online else "NEED " + Kit.money_str(row.price - G.money))
			col = Kit.WHITE if row.can_buy else Kit.DIM
		Kit.text(_ui, Vector2(rr.end.x - 34, foot), status, 26, col, Kit.NUM, 2)
		if it.get("recommended", false):
			var label := "RECOMMENDED"
			var w := Kit.text_size(label, 17, Kit.NUM).x + 28
			var t := Rect2(rr.end.x - w - 16, rr.position.y - 14, w, 30)
			_ui.draw_colored_polygon(Kit.bar_points(t), Kit.WHITE)
			Kit.text(_ui, Vector2(t.get_center().x + 3, t.position.y + 21), label, 17, Color(0.0, 0.14, 0.28), Kit.NUM, 1, 0.0)
	var below := 206 + 2 * (ch + gap)
	if tints > 0:
		Kit.text(_ui, Vector2(120, below + 34), "BOARD GLOW", 24, Kit.BLUE, Kit.NUM)
		var space := minf(58.0, (size.x - 540.0) / tints)
		for i in tints:
			var at: int = n + i
			var row: Dictionary = menus.items[at].row
			var r := Rect2(300 + i * space, below, space - 10, 50)
			rects[at] = r
			var box := r.grow(5.0 if menus.sel == at else 0.0)
			_ui.draw_colored_polygon(Kit.bar_points(box), row.color if row.unlocked else Color(row.color, 0.16))
			if menus.sel == at:
				Kit.outline(_ui, Kit.bar_points(box.grow(4.0)), Kit.WHITE, 3.0)
			if row.current:
				_ui.draw_polyline(PackedVector2Array([r.get_center() + Vector2(-9, 0), r.get_center() + Vector2(-2, 8), r.get_center() + Vector2(12, -9)]), Color(0.01, 0.03, 0.08), 5.0, true)
		if menus.sel >= n and menus.sel < n + tints and not menus.items[menus.sel].row.unlocked:
			Kit.text(_ui, Vector2(300 + tints * space + 24, below + 34), "Finish street jobs to unlock", 22, Kit.DIM, Kit.BODY)
		below += 74.0
	_button(menus.items.size() - 1, Rect2(120, below, 240, 54), 28)
	_footer([["nav", "MOVE"], ["accept", "BUY"]], "BACK", size.x - 120.0, 2)


func _page_results() -> void:
	var d: Dictionary = menus.results
	var ok: bool = d.get("success", false)
	Kit.text(_ui, Vector2(120, 150), "MISSION COMPLETE" if ok else "MISSION FAILED", 76, Kit.WHITE, Kit.NUM)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(122, 172, 620 * clampf(_t / 0.18, 0.0, 1.0), 8)), Kit.BLUE if ok else Color(1, 0.35, 0.35))
	Kit.text(_ui, Vector2(120, 228), str(d.get("title", "")).to_upper(), 34, Kit.DIM, Kit.NUM)
	Kit.text(_ui, Vector2(120, 320), "REWARD", 24, Kit.BLUE, Kit.NUM)
	var count := clampf((_t - 0.15) / 1.0, 0.0, 1.0)
	Kit.text(_ui, Vector2(120, 430), Kit.money_str(roundi(float(d.get("reward", 0)) * (1.0 - pow(1.0 - count, 3.0)))), 112, Kit.WHITE, Kit.NUM)
	var medals := [["CLEARED", ok], ["NEVER SLAMMED", ok and not d.get("slammed", false)], ["10,000 COMBO", ok and int(d.get("combo", 0)) >= menus.BIG_COMBO]]
	var tones := [Color("c98a5a"), Color("cfd9e6"), Kit.GOLD]
	for i in 3:
		var won: bool = medals[i][1]
		var pop := clampf((_t - 0.5 - i * 0.22) / 0.16, 0.0, 1.0)
		var c := Vector2(200 + i * 230.0, 545)
		var s := 130.0
		var box := Rect2(c - Vector2(s, s * 0.85) * 0.5, Vector2(s, s * 0.85))
		_ui.draw_colored_polygon(Kit.diamond_points(box), Kit.GLASS)
		Kit.outline(_ui, Kit.diamond_points(box), Color(1, 1, 1, 0.22), 3.0)
		if won and pop > 0.0:
			var big := box.grow((1.0 - pop) * 40.0)
			_ui.draw_colored_polygon(Kit.diamond_points(big), Color(tones[i], pop))
			Kit.outline(_ui, Kit.diamond_points(big), Color(Kit.WHITE, pop), 3.0)
			_ui.draw_polyline(PackedVector2Array([c + Vector2(-24, -4), c + Vector2(-6, 14), c + Vector2(28, -22)]), Color(0.02, 0.04, 0.09, pop), 10.0, true)
		Kit.text(_ui, c + Vector2(0, 92), medals[i][0], 20, Kit.WHITE if won else Color(1, 1, 1, 0.35), Kit.NUM, 1)
	_list(0, Vector2(120, 700), 520, 68, 16, 32)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")


func _page_down() -> void:
	var cx := size.x * 0.5
	var k := 1.0 + 0.5 * pow(1.0 - clampf(_t / 0.18, 0.0, 1.0), 2.0)
	_ui.draw_set_transform(Vector2(cx, size.y * 0.36), 0.0, Vector2.ONE * k)
	Kit.text(_ui, Vector2(0, 50), "SLAMMED", 180, Kit.WHITE, Kit.NUM, 1)
	_ui.draw_set_transform(Vector2.ZERO)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(cx - 320, size.y * 0.36 + 90, 640, 10)), Kit.BLUE)
	Kit.text(_ui, Vector2(cx, size.y * 0.36 + 156), "The streets are still yours to take.", 30, Kit.DIM, Kit.BODY, 1)
	_list(0, Vector2(cx - 280, size.y * 0.62), 560, 70, 18, 34)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "GET UP", cx, 1)
