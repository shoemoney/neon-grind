extends Control
## Draws the current page of Menus and owns the clickable rects.

const Kit := preload("res://ui/ui_kit.gd")
const MapView := preload("res://ui/map_view.gd")
const HeroStage := preload("res://ui/hero_stage.gd")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const FADE_WAIT := 0.025 ## the old page is mostly gone before the new one shows: never two titles at once
const FADE_IN := 0.08
const FADE_OUT := 0.05
const PRESS_TIME := 0.07
const ROW_TIME := 0.13
const ROW_LAG := 0.012 ## each row starts this much after the one above
const LAG_MAX := 0.05 ## so the last row has settled 180 ms after the page opens
const BLUR := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 1.0;
void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 3.2 * amount).rgb;
	float shade = mix(0.9, 0.66, smoothstep(0.1, 0.9, SCREEN_UV.x));
	COLOR = vec4(mix(c, vec3(0.008, 0.015, 0.032), shade * amount), 1.0);
}
"""

var menus: Node ## Menus
var rects: Array[Rect2] = []
var map: Control = MapView.new()
var hero: Control = HeroStage.new()

var _blur := ColorRect.new()
var _art := Control.new()
var _ui := Control.new() ## the page being used
var _ghost := Control.new() ## the last page's drawing, on its way out
var _fx := Control.new() ## press flash, shutter
var _t := 0.0 ## since the rows were laid out
var _page_t := 1.0 ## since the page changed
var _ghost_t := 1.0
var _dir := 1.0 ## 1 going deeper, -1 coming back
var _blur_a := 0.0
var _shade := Vector4.ZERO ## left gradient: x0, x1, alpha 0, alpha 1
var _hero_a := 0.0
var _map_a := 0.0
var _hl := Rect2() ## the highlight, gliding to the chosen row
var _hl_set := false
var _hl_deep := 0.0 ## 1 on rows with a value: a deeper blue under white controls
var _on: Dictionary = {} ## id -> 0..1 how chosen a card looks
var _val: Dictionary = {} ## slider id -> drawn fraction
var _press_r := Rect2()
var _press_t := 1.0
var _shutter := 0.0
var _note := ""
var _note_t := 0.0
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
	for c: Control in [_blur, _art, hero, map, _ghost, _ui, _fx]:
		add_child(c)
	for c: Control in [_blur, _art, _ghost, _ui, _fx]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map.visible = false
	hero.visible = false
	_art.draw.connect(_draw_backdrop)
	_fx.draw.connect(_draw_fx)
	for c: Control in [_ui, _ghost]:
		c.draw.connect(func() -> void:
			if c == _ui:
				_draw_page())


## A new page swaps canvases: the old one keeps its last drawing and leaves while the new one arrives.
func opened(from: String = "", back: bool = false) -> void:
	_t = 0.0
	_hl_set = _hl_set and from == menus.page
	if from != menus.page:
		_dir = -1.0 if back else 1.0
		_swap()
		_val.clear()
		_on.clear()
	rects.clear()
	_redraw()


func leaving() -> void:
	_dir = -1.0
	_swap()
	_hl_set = false


## Drops every fade at once, for pages that were only opened to warm them.
func finish() -> void:
	_blur_a = 0.0
	_hero_a = 0.0
	_map_a = 0.0
	_ghost_t = 1.0
	visible = false


func _swap() -> void:
	var old := _ui
	_ui = _ghost
	_ui.visible = true
	rects.clear()
	_ghost = old
	move_child(_ui, _ghost.get_index())
	_page_t = 0.0
	_ghost_t = 0.0


## Flash on the row just chosen; it plays over the page change.
func pressed(i: int) -> void:
	if i < rects.size() and rects[i].size.x > 0.0 and menus.page != "title_press":
		_press_r = rects[i]
		_press_t = 0.0


func shutter() -> void:
	_shutter = 1.0


## One short line of feedback above the key hints.
func note(s: String) -> void:
	_note = s
	_note_t = 3.0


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
		hero.idle()
		return
	var dt := minf(delta / maxf(0.02, Engine.time_scale), 0.05)
	_t += dt
	_page_t += dt
	_ghost_t += dt
	_press_t += dt
	_time += dt
	_flash = maxf(0.0, _flash - dt * 3.0)
	_deny = maxf(0.0, _deny - dt * 3.5)
	_shutter = maxf(0.0, _shutter - dt * 6.0)
	_note_t = maxf(0.0, _note_t - dt)
	if menus.page == "" and _ghost_t > FADE_OUT and _blur_a <= 0.0:
		visible = false
		_shade = Vector4.ZERO
	_ease(dt)
	_redraw()
	if map.visible:
		map.tick(dt)
	if hero.visible:
		hero.tick(dt)
	else:
		hero.idle()


## Everything that follows the page or the selection moves here, never in a jump.
func _ease(dt: float) -> void:
	var page: String = menus.page
	var open := page != ""
	var from_title := open and _from_title()
	_blur_a = move_toward(_blur_a, 1.0 if open and not from_title and page != "photo" else 0.0, dt * 8.0)
	var want := Vector4(0.3, 0.62, 0.92, 0.62) if from_title else Vector4(0.3, 0.62, 0.0, 0.0)
	if from_title and page in ["settings", "howto", "binds", "setup"]:
		want = Vector4(0.66, 0.88, 0.92, 0.86)
	_shade = _shade.lerp(want, 1.0 - exp(-18.0 * dt))
	_hero_a = move_toward(_hero_a, 1.0 if page in ["confirm_new", "results", "shop"] else 0.0, dt * 9.0)
	_map_a = move_toward(_map_a, 1.0 if page == "map" else 0.0, dt * 9.0)
	var sel: int = menus.sel
	if sel < mini(rects.size(), menus.items.size()) and rects[sel].size.x > 0.0:
		var deep := 1.0 if menus.items[sel].kind in ["slider", "toggle", "choice", "bind"] else 0.0
		if not _hl_set or Kit.motion <= 0.0:
			_hl = rects[sel]
			_hl_deep = deep
			_hl_set = true
		else:
			var k := 1.0 - exp(-32.0 * dt)
			_hl = Rect2(_hl.position.lerp(rects[sel].position, k), _hl.size.lerp(rects[sel].size, k))
			_hl_deep = lerpf(_hl_deep, deep, k)
	for i: int in menus.items.size():
		var id: String = menus.items[i].id
		_on[id] = Kit.glide(_on.get(id, 0.0), 1.0 if i == sel else 0.0, 26.0, dt)
		if menus.items[i].kind == "slider":
			var it: Dictionary = menus.items[i]
			var f := inverse_lerp(it.min, it.max, float(G.settings.get(id, 1.0)))
			_val[id] = Kit.glide(_val.get(id, f), f, 30.0, dt)


## Pages that open mid-ride show what happened first and offer the choices once they can be pressed.
func _hold() -> float:
	return menus.GUARD_TIME - 0.12 if menus.page in menus.GUARDED else 0.0


## Row entrance, 0..1. Rows come in one after another from the side the page came from.
func _row_in(i: int) -> float:
	return Kit.ease_out((_t - _hold() - minf(i * ROW_LAG, LAG_MAX)) / ROW_TIME)


func _row_x(i: int) -> float:
	return -_dir * 34.0 * (1.0 - _row_in(i)) * Kit.motion


func _draw_fx() -> void:
	if _press_t < PRESS_TIME:
		var k := _press_t / PRESS_TIME
		_fx.draw_colored_polygon(Kit.panel_points(_press_r.grow(12.0 * Kit.ease_out(k) * Kit.motion), 16), Color(1, 1, 1, 0.5 * Kit.flash * (1.0 - k)))
	if _shutter > 0.0:
		_fx.draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.7 * _shutter * Kit.flash))


## Where the map and the posing hero sit on the current page.
func _place_extras() -> void:
	map.visible = _map_a > 0.0
	map.modulate.a = _map_a
	if menus.page == "map":
		var mr := _map_rect()
		map.position = mr.position
		map.size = mr.size
	var at := Rect2()
	match menus.page:
		"confirm_new": at = Rect2(size.x - 720, 130, 560, 900)
		"results": at = Rect2(size.x - 700, 130, 560, 900)
		"shop": at = Rect2(size.x - 510, 190, 440, 840)
	hero.visible = _hero_a > 0.0
	hero.modulate.a = _hero_a
	if at.size.x > 0.0:
		hero.position = at.position + Vector2(30.0 * (1.0 - _hero_a) * Kit.motion, 0)
		hero.size = at.size
		hero.tint = _tint()


## The highlighted swatch previews live; otherwise the glow being worn.
func _tint() -> Color:
	if menus.page == "shop" and menus.sel < menus.items.size() and menus.items[menus.sel].kind == "tint":
		return menus.items[menus.sel].row.color
	var m := get_tree().get_first_node_in_group("missions")
	if m and m.has_method("list_tints"):
		for row: Dictionary in m.call("list_tints"):
			if row.get("current", false):
				return Color(row.color)
	return Kit.BLUE


func _redraw() -> void:
	_place_extras()
	_blur.visible = _blur_a > 0.0
	(_blur.material as ShaderMaterial).set_shader_parameter("amount", Kit.ease_out(_blur_a))
	_ui.modulate.a = Kit.ease_out((_page_t - FADE_WAIT) / FADE_IN)
	_ui.position.x = 0.0
	var out := clampf(_ghost_t / FADE_OUT, 0.0, 1.0)
	_ghost.visible = out < 1.0
	_ghost.modulate.a = 1.0 - out
	_ghost.position.x = -_dir * 40.0 * out * out * Kit.motion
	_art.queue_redraw()
	_ui.queue_redraw()
	_fx.queue_redraw()


func _from_title() -> bool:
	if menus.page in ["title_press", "title"]:
		return true
	return not menus.stack.is_empty() and menus.stack[0].page in ["title_press", "title"]


func _draw_backdrop() -> void:
	var w := size.x
	var h := size.y
	if _shade.z > 0.01:
		# The 3D city stays visible; only the left side is shaded for type.
		_gradient(0.0, w * _shade.x, _shade.z, _shade.w)
		_gradient(w * _shade.x, w * _shade.y, _shade.w, 0.0)
		_art.draw_rect(Rect2(0, h - 90, w, 90), Color(0, 0.008, 0.025, 0.45 * _shade.z))


func _gradient(x0: float, x1: float, a0: float, a1: float) -> void:
	var c := Color(0.004, 0.01, 0.028)
	_art.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x0, size.y)]), PackedColorArray([Color(c, a0), Color(c, a1), Color(c, a1), Color(c, a0)]))


func _draw_page() -> void:
	rects.clear()
	rects.resize(menus.items.size())
	_back_rect = Rect2()
	_tab_rects.clear()
	if menus.page == "":
		return
	if _hl_set and not menus.page in ["shop", "title_press", "photo"]:
		_highlight()
	match menus.page:
		"setup": _page_setup()
		"binds": _page_binds()
		"confirm_quit": _page_dialog("QUIT", "Your game is saved on the way out.", "Leaving already?")
		"confirm_title": _page_dialog("QUIT TO TITLE", "Money, upgrades and turf are saved. A mission in progress starts again from its beginning." if G.state != "title" else "", "Leaving the streets?")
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


# ---------------------------------------------------------------- setup and photo

func _page_setup() -> void:
	_header("BEFORE YOU ROLL", "Set it up once. All of this is in Settings too.")
	_button(0, Rect2(120, 220, 640, 76), 36)
	_value_rows(1, 326.0, 76.0, 1000.0)
	_footer([["nav", "MOVE"], ["adjust", "CHANGE"], ["accept", "SELECT"]])


func _page_photo() -> void:
	var p: Node = menus.photo
	_ui.draw_rect(Rect2(0, size.y - 118, size.x, 118), Color(0, 0.008, 0.025, 0.6))
	if _hl_set:
		_highlight()
	Kit.text(_ui, Vector2(56, 74), "PHOTO MODE", 34, Kit.WHITE, Kit.NUM)
	if p.saved_t > 0.0:
		Kit.text(_ui, Vector2(56, 112), "Saved to " + ProjectSettings.globalize_path(p.last_file), 20, Kit.BLUE, Kit.BODY)
	_button(0, Rect2(size.x - 560, size.y - 88, 300, 58), 28, false)
	_button(1, Rect2(size.x - 230, size.y - 88, 170, 58), 28, false)
	var pad: bool = Kit.using_pad
	var x := 56.0
	if pad:
		x += Kit.glyph(_ui, Vector2(x, size.y - 59), "look", 34) + 10.0
	x += Kit.text(_ui, Vector2(x, size.y - 51), "ORBIT" if pad else "WASD / DRAG  ORBIT", 22, Kit.DIM, Kit.BODY) + 34.0
	if pad:
		x += Kit.token(_ui, Vector2(x, size.y - 59), "LT", 34) + 6.0
		x += Kit.token(_ui, Vector2(x, size.y - 59), "RT", 34) + 10.0
	x += Kit.text(_ui, Vector2(x, size.y - 51), "ZOOM" if pad else "Q E / WHEEL  ZOOM", 22, Kit.DIM, Kit.BODY)
	_footer([["accept", "SAVE"]], "EXIT", x + 34.0)


# ---------------------------------------------------------------- shared parts

func _header(title: String, sub: String = "") -> void:
	Kit.text(_ui, Vector2(120, 132), title, 66, Kit.WHITE, Kit.NUM)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(122, 152, maxf(1.0, 110 * Kit.ease_out(_page_t / 0.18)), 8)), Kit.BLUE)
	if not sub.is_empty():
		Kit.text(_ui, Vector2(256, 166), sub, 24, Kit.DIM, Kit.BODY)


## The one bar every list shares. It glides, so the eye never loses it.
func _highlight() -> void:
	var r := Rect2(_hl.position + Vector2(14.0 * (1.0 - _hl_deep), 0), _hl.size)
	var a := _row_in(0) if _hold() > 0.0 else 1.0
	_ui.draw_colored_polygon(Kit.panel_points(r, 16), Color(Kit.BLUE.lerp(Kit.BLUE_DEEP, _hl_deep), a))
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(_hl.position.x - 8, _hl.position.y, 8, _hl.size.y)), Color(Kit.WHITE, a))


## How much of a row the bar covers, 0..1: text under it turns dark in step with it.
func _covered(r: Rect2) -> float:
	if not _hl_set or menus.page == "shop" and _hl.size.y > 80.0:
		return 0.0
	return clampf(1.0 - absf(_hl.get_center().y - r.get_center().y) / maxf(1.0, r.size.y * 0.5), 0.0, 1.0) if absf(_hl.get_center().x - r.get_center().x) < r.size.x * 0.6 else 0.0


func _tabs(names: PackedStringArray, at: Vector2) -> void:
	var tx := at.x + (Kit.glyph_width("tabs", 34) + 18.0)
	Kit.glyph(_ui, Vector2(at.x, at.y + 24), "tabs", 34)
	for i in names.size():
		var tab := Rect2(tx, at.y, Kit.text_size(names[i], 24, Kit.NUM).x + 46, 48)
		var here: bool = menus.tab_index() == i
		_ui.draw_colored_polygon(Kit.bar_points(tab), Kit.WHITE if here else Kit.GLASS_SOFT)
		Kit.text(_ui, Vector2(tab.get_center().x + 5, at.y + 32), names[i], 24, Kit.INK if here else Kit.WHITE, Kit.NUM, 1, 0.0)
		_tab_rects.append(tab)
		tx += tab.size.x + 10


## Key hints bottom left, ending with the way out. The back hint is clickable.
func _footer(hints: Array, back_label: String = "BACK", x: float = 120.0, align: int = 0) -> void:
	var y := size.y - (59.0 if menus.page == "photo" else 48.0)
	var all := hints.duplicate()
	if not back_label.is_empty():
		all.append(["back", back_label])
	var total := Kit.hint_row(_ui, Vector2(x, y), all, align)
	if _note_t > 0.0:
		Kit.text(_ui, Vector2(x, y - 44), _note, 24, Color(Kit.WHITE, minf(1.0, _note_t * 4.0)), Kit.BODY, align)
	if not back_label.is_empty():
		var bw := Kit.glyph_width("back", 34) + 10.0 + Kit.text_size(back_label, 22, Kit.BODY).x
		_back_rect = Rect2(x - total * 0.5 * align + total - bw - 8, y - 22, bw + 16, 44)


func _button(i: int, r: Rect2, fs: int = 34, tag: bool = true) -> void:
	rects[i] = r
	var it: Dictionary = menus.items[i]
	var under := _covered(r)
	var dx := _row_x(i)
	var alpha := _row_in(i)
	if under < 0.5:
		_ui.draw_colored_polygon(Kit.panel_points(Rect2(r.position + Vector2(dx, 0), r.size), 16), Color(Kit.GLASS_SOFT, Kit.GLASS_SOFT.a * alpha * (1.0 - under)))
	var ink := Kit.WHITE.lerp(Kit.INK, under) if it.enabled else Color(1, 1, 1, 0.4)
	var x := r.position.x + 30 + dx + 14.0 * under
	var base := r.get_center().y + Kit.fs(fs) * 0.35
	var has_note: bool = it.has("note")
	if has_note:
		base -= 13.0
		Kit.text(_ui, Vector2(x, r.end.y - 14), it.note, 22, Color(Kit.DIM.lerp(Kit.INK, under), alpha), Kit.BODY, 0, 0.7 * (1.0 - under))
	Kit.text(_ui, Vector2(x, base), it.label, fs, Color(ink, ink.a * alpha), Kit.NUM, 0, 0.7 * (1.0 - under))
	if tag and it.get("recommended", false):
		var w := Kit.text_size("RECOMMENDED", 20, Kit.NUM).x + 24
		_tag("RECOMMENDED", Rect2(r.end.x - w - 18 + 14.0 * under + dx, (r.position.y + 10.0) if has_note else r.get_center().y - 15, w, 30), under)


func _tag(label: String, t: Rect2, under: float) -> void:
	if _hold() > 0.0 and _row_in(0) < 0.5:
		return
	_ui.draw_colored_polygon(Kit.bar_points(t), Color(Kit.BLUE, 0.22).lerp(Color(0.01, 0.03, 0.08, 0.9), under))
	Kit.text(_ui, Vector2(t.get_center().x + 3, t.get_center().y + Kit.fs(20) * 0.35), label, 20, Color("7fd4ff").lerp(Kit.WHITE, under), Kit.NUM, 1, 0.0)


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
	Kit.text(_ui, Vector2(120, r.position.y + 42), "PRESS ANY KEY", 38, Color(Kit.WHITE, 0.8 + 0.2 * sin(_time * 4.0) * Kit.flash), Kit.NUM)


func _page_title() -> void:
	_wordmark(120, 66, 0.82)
	var n: int = menus.items.size()
	var tall := 34.0 if menus.items[0].has("note") else 0.0
	var y := size.y - 116.0 - n * 74.0 - tall
	for i in n:
		var h := 62.0 + (tall if i == 0 else 0.0)
		_button(i, Rect2(120, y, 620, h), 32)
		y += h + 12.0
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


func _page_dialog(title: String, body: String, ask: String = "Are you sure?") -> void:
	_header(title, ask)
	var y := 260.0
	for l in Kit.wrap(body, 640, 30):
		Kit.text(_ui, Vector2(120, y), l, 30, Kit.WHITE, Kit.BODY)
		y += Kit.fs(30) * 1.4
	_list(0, Vector2(120, y + 30), 640, 66, 14, 30)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


func _page_pause() -> void:
	_header("PAUSED", G.city.call("district_at", G.player.global_position).to_upper() if G.city and is_instance_valid(G.player) and G.city.has_method("district_at") else "")
	_list(0, Vector2(120, 224), 580, 62, minf(14.0, (size.y - 330.0) / 8.0 - 62.0), 30)
	var x := size.x - 120.0 - 460.0
	Kit.panel(_ui, Rect2(x, 232, 460, 330))
	_ui.draw_texture_rect(LOGO, Rect2(x + 310, 252, 120, 120), false)
	var rows := [["CASH", Kit.money_str(G.money)], ["BEST COMBO", Kit.num_str(G.best_combo)], ["TOTAL SCORE", Kit.num_str(G.total_score)]]
	var y := 292.0
	for row: Array in rows:
		Kit.text(_ui, Vector2(x + 36, y), row[0], 20, Kit.BLUE, Kit.NUM)
		Kit.text(_ui, Vector2(x + 36, y + 48), row[1], 48, Kit.WHITE, Kit.NUM)
		y += 92.0
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "RESUME")


func _track(r: Rect2) -> Rect2:
	return Rect2(r.end.x - 480, r.get_center().y - 7, 320, 14)


func _page_settings() -> void:
	_header("SETTINGS", "Changes apply at once and are saved.")
	_tabs(menus.TABS, Vector2(120, 206))
	_value_rows(0, 290.0, minf(70.0, (size.y - 420.0) / menus.items.size()), 1100.0)
	_footer([["nav", "MOVE"], ["adjust", "CHANGE"], ["accept", "SELECT"]])


## Rows with a value on the right: sliders, switches, choices; plain buttons keep the button look.
func _value_rows(from: int, top: float, step: float, w: float) -> void:
	var fs := 28
	for i in range(from, menus.items.size()):
		var it: Dictionary = menus.items[i]
		var r := Rect2(120, top + (i - from) * step, w, step - 8)
		if it.kind == "button":
			_button(i, Rect2(r.position, Vector2(240 if it.id == "back" else 620, r.size.y)), fs, false)
			continue
		rects[i] = r
		var under := _covered(r)
		var alpha := _row_in(i)
		var dx := _row_x(i)
		if under < 0.5:
			_ui.draw_colored_polygon(Kit.panel_points(Rect2(r.position + Vector2(dx, 0), r.size), 14), Color(Kit.GLASS_SOFT, 0.6 * alpha * (1.0 - under)))
		var cy := r.get_center().y
		var ty := cy + Kit.fs(fs) * 0.35
		var ink := Color(Kit.WHITE, alpha)
		Kit.text(_ui, Vector2(r.position.x + 30 + dx, ty), it.label, fs, ink, Kit.NUM)
		var v: Variant = G.settings.get(it.id, 0)
		if it.kind == "slider":
			var f: float = _val.get(it.id, inverse_lerp(it.min, it.max, float(v)))
			var tr := _track(r)
			Kit.bar(_ui, tr, f, Kit.BLUE.lerp(Kit.WHITE, under), Color(1, 1, 1, 0.16))
			var knob := Vector2(tr.position.x + tr.size.x * f + 1.5, cy)
			_ui.draw_colored_polygon(Kit.bar_points(Rect2(knob - Vector2(6, 14 + 3 * under), Vector2(10, 28 + 6 * under))), Kit.WHITE)
			Kit.digits(_ui, Vector2(r.end.x - 30, ty), "%d%%" % roundi(float(v) * 100.0), fs, ink, 2)
			continue
		var opts: Array = it.get("opts", ["OFF", "ON"])
		var at := clampi(int(v), 0, opts.size() - 1)
		var mid := r.end.x - 220.0
		Kit.text(_ui, Vector2(mid, ty), opts[at], fs, ink if it.kind == "choice" or at > 0 else Color(Kit.DIM.lerp(Kit.WHITE, under), alpha), Kit.NUM, 1)
		for side: float in [-1.0, 1.0]:
			var tip := Vector2(mid + side * (184.0 + 4.0 * under), cy)
			_ui.draw_colored_polygon(PackedVector2Array([tip + Vector2(side * 11, 0), tip + Vector2(-side * 5, -11), tip + Vector2(-side * 5, 11)]), Kit.DIM.lerp(Kit.WHITE, under))
		for o in opts.size():
			var dw := minf(26.0, 150.0 / opts.size())
			_ui.draw_rect(Rect2(mid - opts.size() * dw * 0.5 + o * dw + 2, r.end.y - 6, dw - 4, 3), Color(Kit.WHITE if o == at else Color(1, 1, 1, 0.22), alpha))


## Two columns of live bindings. Left and right pick the column, accept waits for a press.
func _page_binds() -> void:
	_header("KEYS AND BUTTONS", "Pick one, then press what you want. Clashes trade places.")
	var n: int = menus.items.size()
	var rows := n - 2
	var step := 46.0
	var top := 268.0
	var fit := mini(rows, int((size.y - top - 190.0) / step))
	var first := clampi(menus.sel - int(fit / 2), 0, maxi(0, rows - fit))
	var cols := [Vector2(700, 230), Vector2(960, 230)]
	for c in 2:
		var here: bool = menus.bind_pad == (c == 1)
		Kit.text(_ui, Vector2(cols[c].x + cols[c].y * 0.5, top - 16), ["KEYBOARD", "PAD"][c], 24, Kit.WHITE if here else Kit.DIM, Kit.NUM, 1)
		if here:
			_ui.draw_rect(Rect2(cols[c].x, top - 8, cols[c].y, 3), Kit.BLUE)
	for i in rows:
		if i < first or i >= first + fit:
			continue
		var it: Dictionary = menus.items[i]
		var action: String = str(it.id).trim_prefix("bind:")
		var r := Rect2(120, top + (i - first) * step, 1080, step - 5)
		rects[i] = r
		var under := _covered(r)
		if under < 0.5:
			_ui.draw_colored_polygon(Kit.panel_points(r, 12), Color(Kit.GLASS_SOFT, 0.6 * (1.0 - under)))
		Kit.text(_ui, Vector2(150, r.get_center().y + Kit.fs(24) * 0.35), it.label, 24, Kit.WHITE, Kit.NUM)
		for c in 2:
			var cx: float = cols[c].x + cols[c].y * 0.5
			var here: bool = menus.bind_pad == (c == 1) and menus.sel == i
			if here:
				Kit.outline(_ui, Kit.panel_points(Rect2(cols[c].x, r.position.y + 2, cols[c].y, r.size.y - 4), 10), Kit.WHITE, 2.0)
			if menus.listening == action and here:
				Kit.text(_ui, Vector2(cx, r.get_center().y + 8), "PRESS NOW  %d" % ceili(menus.listen_t), 22, Kit.WHITE, Kit.NUM, 1)
				continue
			var e: InputEvent = menus.Bind.primary(action, c == 1)
			var label: String = Kit.event_token(e) if e else ("-" if c == 0 or action != "attack" else "")
			if label.is_empty():
				Kit.text(_ui, Vector2(cx, r.get_center().y + 8), "TAP GRAB", 20, Kit.DIM, Kit.BODY, 1)
				continue
			var was := Kit.using_pad
			Kit.using_pad = c == 1
			Kit.token(_ui, Vector2(cx - Kit.token_width(label, 34) * 0.5, r.get_center().y), label, 34)
			Kit.using_pad = was
	if first > 0:
		_arrow(Vector2(1230, top + 16), -1.0)
	if first + fit < rows:
		_arrow(Vector2(1230, top + fit * step - 24), 1.0)
	var by := top + fit * step + 14.0
	_button(n - 2, Rect2(120, by, 420, 54), 26, false)
	_button(n - 1, Rect2(570, by, 200, 54), 26, false)
	if menus.bind_note != "":
		Kit.text(_ui, Vector2(810, by + 36), menus.bind_note, 24, Kit.WHITE, Kit.BODY)
	if menus.listening != "":
		_back_rect = Rect2()
		Kit.text(_ui, Vector2(120, size.y - 40), "Press the new %s. %s cancels." % ["button" if menus.bind_pad else "key or mouse button", "Start" if menus.bind_pad else "Esc"], 24, Kit.WHITE, Kit.BODY)
	else:
		_footer([["nav", "MOVE"], ["adjust", "KEYBOARD / PAD"], ["accept", "CHANGE"]])


func _arrow(c: Vector2, dir: float) -> void:
	_ui.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 9 * dir), c + Vector2(11, -7 * dir), c + Vector2(-11, -7 * dir)]), Kit.WHITE)


func _page_howto() -> void:
	_header("TRICK LIST" if not _from_title() else "HOW TO PLAY", "Chain tricks. Land them. The combo banks when you roll clean.")
	var cols := [
		[["SKATE", [["fwd", "Push"], ["ollie", "Ollie: hold, then release"], ["boost", "Boost (burns special)"], ["manual", "Manual, or revert on landing"], ["grind", "Near a rail: grind"], ["grind", "Hold in the air: wallride"], ["interact", "Hold near a car: skitch"], ["respawn", "Back to the last safe spot"]]],
		["FIGHT", [["attack", "Board bash" + (", tap on the ground" if Kit.using_pad else "")], ["blast", "Coin blaster"], ["overclock", "Overclock: slow time, double points"]]]],
		[["FLIP, in the air", [["flip", "Kickflip"], ["flip", "Heelflip", "←"], ["flip", "360 Shove-It", "↓"], ["flip", "Tre Flip", "↑"], ["flip", "Hardflip", "→"]]],
		["GRAB, hold in the air", [["grab", "Melon"], ["grab", "Indy", "→"], ["grab", "Nosegrab", "↑"], ["grab", "Tailgrab", "↓"], ["grab", "Method", "←"]]]],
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
				if row.size() > 2:
					_arrow_way(Vector2(x + 110, ry), row[2])
				Kit.text(_ui, Vector2(x + 140, ry + 8), row[1], 23, Kit.WHITE, Kit.BODY)
				ry += 43.0
			y += 62 + rows.size() * 43.0 + 20.0
	_button(0, Rect2(size.x - 120 - 300, size.y - 80, 300, 56), 28, false)
	_footer([["accept", "CLOSE"]])


## Direction to add to the button.
func _arrow_way(c: Vector2, way: String) -> void:
	var d: Vector2 = {"←": Vector2.LEFT, "→": Vector2.RIGHT, "↑": Vector2.UP, "↓": Vector2.DOWN}[way]
	var s := d.orthogonal()
	_ui.draw_colored_polygon(PackedVector2Array([c + d * 12, c + s * 10, c + s * 4, c - d * 11 + s * 4, c - d * 11 - s * 4, c - s * 4, c - s * 10]), Kit.BLUE)


func _map_rect() -> Rect2:
	var side := minf(size.y - 290.0, size.x * 0.52)
	return Rect2(120, 192, side, side)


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
	Kit.outline(_ui, Kit.panel_points(mr.grow(12), 30), Color(Kit.BLUE, 0.7), 2.0)
	map.rows = menus.mission_rows
	map.kind = ["!", "J", "L"][maxi(0, ["MISSIONS", "JOBS", "LINES"].find(menus.map_tabs[menus.map_tab]))]
	map.chosen = str(menus.items[menus.sel].get("row", {}).get("id", ""))
	var lx := mr.end.x + 70.0
	var lw := minf(720.0, size.x - lx - 100.0)
	var n: int = menus.items.size()
	var top := 196.0
	if menus.map_tabs.size() > 1:
		_tabs(menus.map_tabs, Vector2(lx, 196))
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
		_button(i, r, 26, false)
		if it.kind != "mission":
			continue
		var row: Dictionary = it.row
		var state := "DONE" if row.get("done", false) else (Kit.money_str(int(row.get("reward", 0))) if row.get("unlocked", true) else "LOCKED")
		if row.get("active", false):
			state = "ACTIVE"
		var under := _covered(r)
		if it.get("recommended", false):
			state = "NEXT  ·  " + state
		Kit.text(_ui, Vector2(r.end.x - 24 + 14.0 * under + _row_x(i), r.get_center().y + 8), state, 24, Color((Kit.BLUE if row.get("unlocked", true) else Kit.DIM).lerp(Kit.INK, under), _row_in(i)), Kit.NUM, 2, 0.0)
		if menus.sel == i:
			chosen = row
	if not chosen.is_empty():
		var y := top + line * step + 36
		if not chosen.get("unlocked", true):
			var gate: String = menus.unlocked_by(chosen)
			if not gate.is_empty():
				Kit.text(_ui, Vector2(lx + 20, y), "Finish \"%s\" to unlock" % gate, 24, Kit.BLUE, Kit.NUM)
				y += 36.0
		var lines := Kit.wrap(str(chosen.get("blurb", "")), lw - 40, 25)
		for l in lines:
			Kit.text(_ui, Vector2(lx + 20, y), l, 25, Kit.WHITE, Kit.BODY)
			y += Kit.fs(25) * 1.35
	elif menus.mission_rows.is_empty():
		Kit.text(_ui, Vector2(lx + 20, top + line * step + 36), "Nothing posted yet.", 25, Kit.DIM, Kit.BODY)
	if first > 0:
		_arrow(Vector2(lx + lw + 36, top + 24), -1.0)
	if first + fit < rows:
		_arrow(Vector2(lx + lw + 36, top + (fit - 1) * step + 24), 1.0)
	var hints := [["nav", "MOVE"], ["accept", "CHOOSE"]]
	if menus.map_tabs.size() > 1:
		hints.append(["tabs", "SWITCH LIST"])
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
		note = "LOCKED: finish \"%s\" first." % menus.unlocked_by(row)
		if str(menus.unlocked_by(row)).is_empty():
			note = "LOCKED"
	Kit.text(_ui, Vector2(120, y + 16), note, 30, Kit.BLUE, Kit.NUM)
	_list(0, Vector2(120, y + 60), 640, 66, 14, 30)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


func _page_shop() -> void:
	_header("SHOE HQ SHOP", "")
	var cash := Kit.money_str(G.money)
	Kit.text(_ui, Vector2(size.x - 120, 132), cash, 60, Kit.WHITE, Kit.NUM, 2)
	Kit.text(_ui, Vector2(size.x - 120, 164), "YOUR CASH", 20, Kit.BLUE, Kit.NUM, 2)
	var gap := 28.0
	var cw := (size.x - 240.0 - 440.0 - gap * 2.0) / 3.0
	var tints: int = menus.tint_rows.size()
	var ch := minf(320.0, (size.y - (470.0 if tints > 0 else 390.0)) * 0.5)
	var n: int = menus.shop_rows.size()
	for i in n:
		var it: Dictionary = menus.items[i]
		var row: Dictionary = it.row
		var r := Rect2(120 + (i % 3) * (cw + gap), 206 + int(i / 3) * (ch + gap), cw, ch)
		rects[i] = r
		var on: float = _on.get(it.id, 0.0)
		var shake := sin(_time * 50.0) * 8.0 * _deny * Kit.motion if menus.sel == i else 0.0
		var rise := (1.0 - _row_in(i)) * 26.0 * Kit.motion
		var rr := Rect2(r.position + Vector2(shake, rise), r.size)
		Kit.panel(_ui, rr, Kit.GLASS.lerp(Color(0.0, 0.2, 0.36, 0.94), on), Kit.BLUE, 26)
		if _flash > 0.0 and menus.items[i].id == "buy:" + _flash_id:
			_ui.draw_colored_polygon(Kit.panel_points(rr, 26), Color(1, 1, 1, _flash * 0.5 * Kit.flash))
		var x := rr.position.x + 34
		Kit.text(_ui, Vector2(x, rr.position.y + 52), str(row.name).to_upper(), Kit.fit(str(row.name).to_upper(), 32, cw - 60.0, Kit.NUM), Kit.WHITE, Kit.NUM)
		Kit.text(_ui, Vector2(x, rr.position.y + 92), str(row.get("desc", row.get("blurb", ""))), Kit.fit(str(row.get("desc", row.get("blurb", ""))), 23, cw - 56.0, Kit.BODY), Kit.DIM, Kit.BODY)
		var top: int = row.max
		var pw := minf(60.0, (cw - 90.0 - Kit.text_size("LV 5/5", 22, Kit.NUM).x) / top - 8.0)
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
		Kit.text(_ui, Vector2(rr.end.x - 34, foot), status, 26, Kit.BAD.lerp(col, 1.0 - _deny) if menus.sel == i else col, Kit.NUM, 2)
	var below := 206 + 2 * (ch + gap)
	if tints > 0:
		Kit.text(_ui, Vector2(120, below + 34), "BOARD GLOW", 24, Kit.BLUE, Kit.NUM)
		var space := minf(58.0, (size.x - 860.0) / tints)
		for i in tints:
			var at: int = n + i
			var row: Dictionary = menus.items[at].row
			var r := Rect2(140 + Kit.text_size("BOARD GLOW", 24, Kit.NUM).x + i * space, below, space - 10, 50)
			rects[at] = r
			var box := r.grow(5.0 if menus.sel == at else 0.0)
			_ui.draw_colored_polygon(Kit.bar_points(box), row.color if row.unlocked else Color(row.color, 0.16))
			if menus.sel == at:
				Kit.outline(_ui, Kit.bar_points(box.grow(4.0)), Kit.WHITE, 3.0)
			if row.current:
				_ui.draw_polyline(PackedVector2Array([r.get_center() + Vector2(-9, 0), r.get_center() + Vector2(-2, 8), r.get_center() + Vector2(12, -9)]), Color(0.01, 0.03, 0.08), 5.0, true)
		if menus.sel >= n and menus.sel < n + tints and not menus.items[menus.sel].row.unlocked:
			Kit.text(_ui, Vector2(400, below + 108), "Finish street jobs to unlock this glow", 24, Kit.DIM, Kit.BODY)
		below += 74.0
	if _hl_set and menus.sel == menus.items.size() - 1:
		_highlight()
	_button(menus.items.size() - 1, Rect2(120, below, 240, 54), 28)
	if _hl_set and menus.sel < n:
		Kit.outline(_ui, Kit.panel_points(_hl.grow(3), 27), Kit.WHITE, 4.0)
	# Above the frame, so the frame never strikes through it.
	for i in n:
		if menus.items[i].get("recommended", false):
			var w := Kit.text_size("RECOMMENDED", 20, Kit.NUM).x + 28
			var r: Rect2 = rects[i]
			var tag := Rect2(r.end.x - w - 34, r.position.y - 18 + (1.0 - _row_in(i)) * 26.0 * Kit.motion, w, 34)
			_ui.draw_colored_polygon(Kit.bar_points(tag), Kit.WHITE)
			Kit.text(_ui, Vector2(tag.get_center().x + 3, tag.get_center().y + 7), "RECOMMENDED", 20, Color(0.0, 0.14, 0.28), Kit.NUM, 1, 0.0)
	_footer([["nav", "MOVE"], ["accept", "BUY"]])


func _page_results() -> void:
	var d: Dictionary = menus.results
	var ok: bool = d.get("success", false)
	Kit.text(_ui, Vector2(120, 150), _result_title(str(d.get("id", "")), ok), 76, Kit.WHITE, Kit.NUM)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(122, 172, maxf(1.0, 620 * Kit.ease_out(_page_t / 0.18)), 8)), Kit.BLUE if ok else Kit.BAD)
	Kit.text(_ui, Vector2(120, 228), str(d.get("title", "")).to_upper(), 34, Kit.DIM, Kit.NUM)
	var id := str(d.get("id", ""))
	if not ok:
		var why := str(d.get("reason", ""))
		Kit.text(_ui, Vector2(120, 320), "WHAT WENT WRONG", 24, Kit.BAD, Kit.NUM)
		var wy := 374.0
		for l in Kit.wrap(why if not why.is_empty() else "It slipped away this time.", 860, 42, Kit.BOLD):
			Kit.text(_ui, Vector2(120, wy), l, 42, Kit.WHITE, Kit.BOLD)
			wy += 52.0
		_list(0, Vector2(120, maxf(470.0, wy + 30.0)), 580, 68, 16, 32)
		_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")
		return
	Kit.text(_ui, Vector2(120, 320), "REWARD", 24, Kit.BLUE, Kit.NUM)
	var count := clampf((_page_t - 0.1) / 0.8, 0.0, 1.0)
	Kit.text(_ui, Vector2(120, 430), Kit.money_str(roundi(float(d.get("reward", 0)) * (1.0 - pow(1.0 - count, 3.0)))), 112, Kit.WHITE, Kit.NUM)
	if id.begins_with("job_") or id.begins_with("score:"):
		_list(0, Vector2(120, 520), 580, 68, 16, 32)
		_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")
		return
	var medals := [["CLEARED", ok], ["NEVER SLAMMED", ok and not d.get("slammed", false)], ["10,000 COMBO", ok and int(d.get("combo", 0)) >= menus.BIG_COMBO]]
	var tones := [Color("c98a5a"), Color("cfd9e6"), Kit.GOLD]
	for i in 3:
		var won: bool = medals[i][1]
		var pop := clampf((_page_t - 0.35 - i * 0.16) / 0.14, 0.0, 1.0)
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
	_list(0, Vector2(120, 700), 580, 68, 16, 32)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")


func _result_title(id: String, ok: bool) -> String:
	if id.begins_with("job_"):
		return "JOB DONE" if ok else "JOB FAILED"
	if id.begins_with("score:"):
		return "SCORE ATTACK DONE" if ok else "SCORE ATTACK OVER"
	return "MISSION COMPLETE" if ok else "MISSION FAILED"


func _page_down() -> void:
	var cx := size.x * 0.5
	var k := 1.0 + 0.4 * Kit.motion * (1.0 - Kit.ease_out(_page_t / 0.16))
	_ui.draw_set_transform(Vector2(cx, size.y * 0.36), 0.0, Vector2.ONE * k)
	Kit.text(_ui, Vector2(0, 50), "SLAMMED", 180, Kit.WHITE, Kit.NUM, 1)
	_ui.draw_set_transform(Vector2.ZERO)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(cx - 320, size.y * 0.36 + 90, 640, 10)), Kit.BLUE)
	Kit.text(_ui, Vector2(cx, size.y * 0.36 + 156), _down_line(), 32, Kit.WHITE, Kit.BODY, 1)
	_list(0, Vector2(cx - 280, size.y * 0.62), 560, 70, 18, 34)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "GET UP", cx, 1)


func _down_line() -> String:
	var out: String = "Dropped by %s." % menus.down_cause if menus.down_cause != "" else "You took too many hits."
	if menus.down_bill > 0:
		out += "  Hospital bill -%s." % Kit.money_str(menus.down_bill)
	return out
