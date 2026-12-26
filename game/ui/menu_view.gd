extends Control
## Draws the current page of Menus and owns the clickable rects.

const Kit := preload("res://ui/ui_kit.gd")
const MapView := preload("res://ui/map_view.gd")
const HeroStage := preload("res://ui/hero_stage.gd")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
## A page change is one short hand-over: the old page leaves to one side, then the new one slides in from the other, with
## its bar already on the chosen row, and the picture behind moves along. Settled within 215 ms.
## Each page fades as one picture, plates and words together. One after the other: the two are never on screen at once.
## Presses count from the first frame.
const FADE_WAIT := 0.06 ## the new page waits this long: until the old one is gone
const FADE_IN := 0.07
const FADE_OUT := 0.06
const ENTER_TIME := 0.13 ## a page that opens over the street fades in over this
const ENTER_SLIDE := 60.0
const HL_TIME := 0.11 ## the bar's way from one row to the next
const AS_ONE: PackedStringArray = ["pause", "map", "mission", "shop"] ## pages whose rows do not come one by one
const SLIDE := 170.0
const SLIDE_TIME := 0.16
const PRESS_TIME := 0.07
const ROW_TIME := 0.11
const ROW_LAG := 0.012 ## each row starts this much after the one above
const LAG_MAX := 0.07
const BLUR := """
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
uniform float amount = 1.0;
uniform float pan = 0.0; // the picture behind moves with the pages, slower than they do
void fragment() {
	vec2 at = mix(SCREEN_UV, (SCREEN_UV - 0.5) * 0.93 + 0.5 + vec2(pan, 0.0), amount);
	vec3 c = textureLod(screen, at, 3.2 * amount).rgb;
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
var _first := 0 ## first row in view of a list that scrolls
var _wait := 0.0 ## the new page waits this long for the old one, if there is one
var _slide := SLIDE
var _ghost_way := SLIDE
var _mark_rides := false ## the wordmark comes and goes with its page; between the two title pages it glides on its own
var _pan := 0.0
var _lead := 0.0 ## rows wait this long: the old ones leave first when the page itself stays
var _dir := 1.0 ## 1 going deeper, -1 coming back
var _blur_a := 0.0
var _shade := Vector4.ZERO ## left gradient: x0, x1, alpha 0, alpha 1
var _hero_a := 0.0
var _mark_a := 0.0 ## the wordmark of the two title pages: one logo that glides, not two that cross-fade
var _mark_k := 0.0 ## 0 where "press any key" has it (and where the intro leaves it), 1 above the title menu
var _map_a := 0.0
var _hl := Rect2() ## the highlight, gliding to the chosen row
var _hl_set := false
var _hl_from := Rect2()
var _hl_to := Rect2()
var _hl_t := 1.0
var _fade_in := FADE_IN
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
var side_plate := Rect2() ## where the plate that explains was last drawn
var _tab_hl := Rect2() ## the white plate, gliding from tab to tab
var _tab_page := "" ## the page it is on


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = BLUR
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_blur.material = mat
	for c: CanvasItem in [_blur, _art, hero, map, _group(_ghost), _group(_ui), _fx]:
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


## A page is put together first and faded as one picture. Faded piece by piece, dark words sink into their white plate.
func _group(page: Control) -> CanvasGroup:
	var g := CanvasGroup.new()
	g.fit_margin = 0.0
	g.clear_margin = 0.0
	g.add_child(page)
	return g


func _fade(page: Control, a: float) -> void:
	(page.get_parent() as CanvasGroup).self_modulate.a = a


## How much of a page is seen, 0..1.
func shown(page: Control) -> float:
	return (page.get_parent() as CanvasGroup).self_modulate.a if page.visible else 0.0


## How much of the page just left is still on screen. The HUD waits for it.
func leftover() -> float:
	return maxf(shown(_ghost), _mark_a) if visible else 0.0 # the big name goes on its own clock


## A new page swaps canvases: the old one keeps its last drawing and leaves while the new one arrives.
func opened(from: String = "", back: bool = false) -> void:
	_t = 0.0
	_hl_set = false # the bar stands where it belongs before the page can be seen; it glides only from row to row
	var titles: PackedStringArray = ["title_press", "title"]
	_mark_rides = not (from in titles and menus.page in titles)
	_slide = 0.0 if from == "" and menus.page == "title_press" else (SLIDE if _mark_rides else 60.0) * Kit.motion # the film ends on this very page: it must not move
	_wait = 0.0 if from == "" else FADE_WAIT
	_lead = _wait
	_fade_in = FADE_IN
	if from == "" and not menus.page in titles: # over the street: a short fade and slide, not a cut
		_slide = ENTER_SLIDE * Kit.motion
		_fade_in = ENTER_TIME
	if from == "" and menus.page in ["title_press", "title"]:
		_mark_k = 1.0 if menus.page == "title" else 0.0
		_mark_a = 1.0
	# A tab, or a mission beside its map: the page stays and only the part that changes is swapped.
	var pair: bool = from in ["map", "mission"] and menus.page in ["map", "mission"]
	if pair or from != "" and from == menus.page:
		_dir = -1.0 if back else 1.0
		_swap(_changing(from))
		_lead = FADE_OUT # the new rows stand exactly where the old ones do: those go first
		if menus.page in ["shop", "howto"]:
			_ghost_t = 1.0 # full cards over full cards: a clean cut, and the new ones rise into place
			_lead = 0.0
		_page_t = 1.0
		_val.clear()
		_on.clear()
	elif from != menus.page:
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
	_mark_a = 0.0
	_ghost_t = 1.0
	visible = false


## The part of the screen a tab or a mission swaps out; the rest of the page never flickers.
func _changing(from: String) -> Rect2:
	if menus.page == "shop":
		return Rect2(0, 172, size.x - 520.0, size.y - 172 - 84.0)
	if menus.page == "howto":
		return Rect2(0, 200, size.x, size.y - 200 - 84.0)
	var left := 0.0 if menus.page == "settings" else _map_rect().end.x + 24.0
	var top := 186.0 if menus.page == "mission" else 258.0
	return Rect2(left, top, size.x - left, size.y - top - 84.0)


var ghost_clip := Rect2() ## the old page is drawn only inside this, when it has area


func _swap(part: Rect2 = Rect2()) -> void:
	_ghost_way = 40.0 if part.has_area() else SLIDE * 0.7
	var old := _ui
	_ui = _ghost
	_ui.visible = true
	rects.clear()
	_ghost = old
	move_child(_ui.get_parent(), _ghost.get_parent().get_index())
	for c: Control in [_ui, _ghost]:
		var clip: bool = c == _ghost and part.has_area()
		RenderingServer.canvas_item_set_custom_rect(c.get_canvas_item(), true, part if clip else Rect2(Vector2.ZERO, size))
		RenderingServer.canvas_item_set_clip(c.get_canvas_item(), clip)
	ghost_clip = part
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
func note(s: String, seconds: float = 3.0) -> void:
	_note = s
	_note_t = seconds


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
		want = Vector4(page_end(page) / size.x, (page_end(page) + 170.0) / size.x, 0.92, 0.86) # behind the page, never over him
	_pan = lerpf(_pan, 0.014 * menus.stack.size() * Kit.motion, 1.0 - exp(-15.0 * dt)) if open else 0.0
	_shade = _shade.lerp(want, 1.0 - exp(-18.0 * dt))
	var marked := page in ["title_press", "title"]
	if not marked or _page_t > _wait:
		_mark_a = move_toward(_mark_a, 1.0 if marked else 0.0, dt / (FADE_IN if marked else FADE_OUT))
	if marked:
		var to := 1.0 if page == "title" else 0.0
		_mark_k = Kit.glide(_mark_k, to, 24.0, dt) if Kit.motion > 0.0 else to
	# They leave with the old page and come with the new one.
	var arrive := dt * 9.0 if _page_t > _wait else 0.0
	_hero_a = move_toward(_hero_a, 1.0, arrive) if page in ["results", "shop"] else move_toward(_hero_a, 0.0, dt / FADE_OUT)
	_map_a = move_toward(_map_a, 1.0, arrive) if page in ["map", "mission"] else move_toward(_map_a, 0.0, dt / FADE_OUT)
	var tab: int = menus.tab_index()
	if tab < _tab_rects.size():
		_tab_hl = _glide_rect(_tab_hl, _tab_rects[tab], 32.0, dt) if _tab_page == page and Kit.motion > 0.0 else _tab_rects[tab]
		_tab_page = page
	else:
		_tab_page = ""
	var sel: int = menus.sel
	if sel < mini(rects.size(), menus.items.size()) and rects[sel].size.x > 0.0:
		var deep := 1.0 if menus.items[sel].kind in ["slider", "toggle", "choice", "bind"] else 0.0
		if not _hl_set or Kit.motion <= 0.0:
			_hl = rects[sel]
			_hl_to = _hl
			_hl_t = 1.0
			_hl_deep = deep
			_hl_set = true
		else:
			if rects[sel] != _hl_to: # a timed, eased slide: long enough to be seen go, however far
				_hl_from = _hl
				_hl_to = rects[sel]
				_hl_t = 0.0
			_hl_t = minf(1.0, _hl_t + dt / HL_TIME)
			var k := _hl_t * _hl_t * (3.0 - 2.0 * _hl_t)
			_hl = Rect2(_hl_from.position.lerp(_hl_to.position, k), _hl_from.size.lerp(_hl_to.size, k))
			_hl_deep = lerpf(_hl_deep, deep, 1.0 - exp(-32.0 * dt))
	for i: int in menus.items.size():
		var id: String = menus.items[i].id
		_on[id] = Kit.glide(_on.get(id, 0.0), 1.0 if i == sel else 0.0, 26.0, dt)
		if menus.items[i].kind == "slider":
			var it: Dictionary = menus.items[i]
			var f := inverse_lerp(it.min, it.max, float(G.settings.get(id, 1.0)))
			_val[id] = Kit.glide(_val.get(id, f), f, 30.0, dt)


static func _glide_rect(from: Rect2, to: Rect2, rate: float, dt: float) -> Rect2:
	var k := 1.0 - exp(-rate * dt)
	return Rect2(from.position.lerp(to.position, k), from.size.lerp(to.size, k))


## Pages that open mid-ride show what happened first and offer the choices once they can be pressed.
func _hold() -> float:
	return menus.GUARD_TIME - 0.12 if menus.page in menus.GUARDED else 0.0


## Row entrance, 0..1. Rows come in one after another from the side the page came from.
func _row_in(i: int) -> float:
	# The chosen row comes first: its words are never behind its bar.
	var lag := 0.0 if i == menus.sel or menus.page in AS_ONE else minf(maxi(0, i - _first) * ROW_LAG, LAG_MAX)
	return Kit.ease_out((_t - _hold() - _lead - lag) / ROW_TIME)


## How far the page still is from its place.
func _slide_x() -> float:
	return _dir * _slide * (1.0 - Kit.ease_out((_page_t - _wait) / SLIDE_TIME))


func _row_x(i: int) -> float:
	return _dir * 34.0 * (1.0 - _row_in(i)) * Kit.motion


func _draw_fx() -> void:
	if _press_t < PRESS_TIME:
		var k := _press_t / PRESS_TIME
		# Gone with the page it was on.
		if _ghost_t <= _press_t + 0.001:
			k = maxf(k, _ghost_t / FADE_OUT)
			if k >= 1.0:
				return
		# Mostly a frame that jumps outwards: a full flash would wash out the word he just chose.
		var on := _press_r
		if _ghost_t <= _press_t + 0.001: # it leaves together with the row it frames
			on.position.x += _ghost.position.x
		var ring := Kit.panel_points(on.grow(12.0 * Kit.ease_out(k) * Kit.motion), 16)
		_fx.draw_colored_polygon(ring, Color(1, 1, 1, 0.14 * Kit.flash * (1.0 - k)))
		Kit.outline(_fx, ring, Color(1, 1, 1, Kit.flash * (1.0 - k)), 4.0)
	if _shutter > 0.0:
		_fx.draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.7 * _shutter * Kit.flash))


## Where the map and the posing hero sit on the current page.
func _place_extras() -> void:
	map.visible = _map_a > 0.0
	map.modulate.a = _map_a
	if menus.page in ["map", "mission"]:
		var mr := _map_rect()
		map.position = mr.position + Vector2(_slide_x(), 0)
		map.size = mr.size
	var at := Rect2()
	match menus.page:
		"results": at = Rect2(size.x - 700, 130, 560, 900)
		"shop": at = Rect2(size.x - 510, 190, 440, 840)
	hero.visible = _hero_a > 0.0
	hero.modulate.a = _hero_a
	if at.size.x > 0.0:
		hero.position = at.position + Vector2(30.0 * (1.0 - _hero_a) * Kit.motion, 0)
		hero.size = at.size
		var look := _look()
		hero.tint = look[0]
		hero.board = look[1]
		# the chosen board or print is tried on; everything else as he wears it
		hero.deck = menus.Goods.worn("board")
		hero.jacket = menus.Goods.worn("jacket")
		hero.pose = ""
		var chosen: Dictionary = menus.items[menus.sel] if menus.page == "shop" and menus.sel < menus.items.size() else {}
		if chosen.get("kind", "") == "good" and chosen.row.kind != "hq":
			hero.pose = chosen.row.kind
			hero.set("deck" if chosen.row.kind == "board" else "jacket", chosen.row.id)
		hero.close = menus.page == "shop"


## [jacket, board]. The highlighted swatch previews live; otherwise the look being worn.
func _look() -> Array[Color]:
	if menus.page == "shop" and menus.sel < menus.items.size() and menus.items[menus.sel].kind == "tint":
		return [menus.items[menus.sel].row.suit, menus.items[menus.sel].row.color]
	var m := get_tree().get_first_node_in_group("missions")
	if m and m.has_method("list_tints"):
		for row: Dictionary in m.call("list_tints"):
			if row.get("current", false):
				return [Color(row.get("suit", row.color)), Color(row.color)]
	return [Kit.BLUE, Kit.BLUE]


func _redraw() -> void:
	_place_extras()
	_blur.visible = _blur_a > 0.0
	# In fast, out fast: the street is back while the last page is still going.
	var going: bool = menus.page == "" or menus.page == "photo"
	(_blur.material as ShaderMaterial).set_shader_parameter("amount", pow(_blur_a, 3.0) if going else Kit.ease_out(_blur_a))
	for c: Control in [_ui, _ghost]: # under a group they have no frame to fill by themselves
		c.size = size
	_fade(_ui, Kit.ease_out(clampf((_page_t - _wait) / _fade_in, 0.0, 1.0)))
	(_blur.material as ShaderMaterial).set_shader_parameter("pan", _pan)
	_ui.position.x = _slide_x()
	var out := clampf(_ghost_t / FADE_OUT, 0.0, 1.0)
	_ghost.visible = out < 1.0
	_fade(_ghost, 1.0 - out * out) # holds, then goes: no long dim stretch in between
	_ghost.position.x = -_dir * _ghost_way * out * Kit.motion
	_art.queue_redraw()
	_ui.queue_redraw()
	_fx.queue_redraw()


func _from_title() -> bool:
	if menus.page in ["title_press", "title"]:
		return true
	return not menus.stack.is_empty() and menus.stack[0].page in ["title_press", "title"]


## Where the wide pages end on the right. Beyond it he stands, on the title.
func page_end(page: String) -> float:
	return {"setup": 1140.0, "settings": 1190.0, "binds": 1250.0, "howto": 160.0 + 2.0 * _howto_width() + 20.0}.get(page, 760.0)


func _howto_width() -> float:
	return minf(900.0, (size.x - 280.0) * 0.5)


## The plate that explains: at the top beside the rows, but on the title at the foot, under his chest.
func _side_plate(r: Rect2) -> Rect2:
	if _from_title():
		r.size.x = minf(r.size.x, 760.0)
		r.position.y = size.y - 100.0 - r.size.y
	side_plate = r
	return r


func _draw_backdrop() -> void:
	var w := size.x
	var h := size.y
	if _shade.z > 0.01:
		# The 3D city stays visible; only the left side is shaded for type.
		_gradient(0.0, w * _shade.x, _shade.z, _shade.w)
		_gradient(w * _shade.x, w * _shade.y, _shade.w, 0.0)
		_art.draw_rect(Rect2(0, h - 90, w, 90), Color(0, 0.008, 0.025, 0.45 * _shade.z))
	if _mark_a > 0.0:
		var ride := (_ui if menus.page in ["title_press", "title"] else _ghost).position.x if _mark_rides else 0.0
		_wordmark(120 + ride, lerpf(h * 0.5 - 300.0, 66.0, _mark_k), lerpf(1.0, 0.82, _mark_k), _mark_a)


func _gradient(x0: float, x1: float, a0: float, a1: float) -> void:
	var c := Color(0.004, 0.01, 0.028)
	_art.draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x0, size.y)]), PackedColorArray([Color(c, a0), Color(c, a1), Color(c, a1), Color(c, a0)]))


func _draw_page() -> void:
	rects.clear()
	rects.resize(menus.items.size())
	_back_rect = Rect2()
	_tab_rects.clear()
	side_plate = Rect2()
	if menus.page != "map":
		_first = 0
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
		"shop" when menus.shop_tab == 1: _page_style()
		"shop": _page_shop()
		"results": _page_results()
		"down": _page_down()


# ---------------------------------------------------------------- setup and photo

func _page_setup() -> void:
	_header("BEFORE YOU ROLL", "Set it up once. All of this is in Settings too.")
	_button(0, Rect2(120, 220, 640, 76), 36)
	_value_rows(1, 326.0, 76.0, 1000.0)
	_about(Rect2(1190, 220, size.x - 1190 - 120, 0))
	_footer([["nav", "MOVE"], ["adjust", "CHANGE"], ["accept", "SELECT"]])


func _page_photo() -> void:
	var p: Node = menus.photo
	_ui.draw_rect(Rect2(0, size.y - 118, size.x, 118), Color(0, 0.008, 0.025, 0.6))
	if _hl_set:
		_highlight()
	Kit.text(_ui, Vector2(56, 74), "PHOTO MODE", 34, Kit.WHITE, Kit.NUM)
	if p.saved_t > 0.0:
		Kit.text(_ui, Vector2(56, 112), "Saved: photos/" + p.last_file.get_file(), 20, Kit.BLUE, Kit.BODY)
	_button(0, Rect2(size.x - 760, size.y - 88, 500, 58), 28)
	_button(1, Rect2(size.x - 230, size.y - 88, 170, 58), 28, false)
	var x := 56.0
	var y := size.y - 59.0
	for set: Array in ([["LS", "ORBIT"], ["LT RT", "ZOOM"]] if Kit.using_pad else [[Kit.keys_at([KEY_W, KEY_A, KEY_S, KEY_D]), "ORBIT"], [Kit.keys_at([KEY_Q, KEY_E]), "ZOOM"]]):
		x += Kit.token(_ui, Vector2(x, y), set[0], 34) + 10.0
		x += Kit.text(_ui, Vector2(x, y + 8), set[1], 22, Kit.DIM, Kit.BODY) + 34.0
	_footer([["accept", "SAVE"]], "EXIT", x)


# ---------------------------------------------------------------- shared parts

func _header(title: String, sub: String = "") -> void:
	Kit.text(_ui, Vector2(120, 132), title, 66, Kit.WHITE, Kit.NUM)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(122, 152, maxf(1.0, 110 * Kit.ease_out((_page_t - _wait) / 0.18)), 8)), Kit.BLUE)
	if not sub.is_empty():
		Kit.text(_ui, Vector2(256, 168), sub, 26, Kit.DIM, Kit.BODY)


## The one bar every list shares. It glides, so the eye never loses it.
func _highlight() -> void:
	var r := _hl_box()
	var a := _row_in(menus.sel)
	_ui.draw_colored_polygon(Kit.panel_points(r, 16), _bar_ink())
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(_hl.position.x - 8 + _row_x(menus.sel), _hl.position.y, 8, _hl.size.y)), Color(Kit.WHITE, a))


## The bar rides with its row while the rows come in: words and bar are one thing.
func _hl_box() -> Rect2:
	return Rect2(_hl.position + Vector2(14.0 * (1.0 - _hl_deep) + _row_x(menus.sel), 0), _hl.size)


func _bar_ink() -> Color:
	return Color(Kit.BLUE.lerp(Kit.BLUE_DEEP, _hl_deep), _row_in(menus.sel))


## The glass of a row, always behind the bar: where the bar is passing, that part of it is laid on top again.
func _glass(r: Rect2, cut: float, a: float) -> void:
	var on := _hl_box()
	var here: bool = _hl_set and (menus.page != "shop" or menus.sel == menus.items.size() - 1) # cards have a frame, not a bar
	var part := on.intersection(r) if here else Rect2()
	if part.size.y > r.size.y * 0.98 and part.size.x > 0.0:
		return
	_ui.draw_colored_polygon(Kit.panel_points(r, cut), Color(Kit.GLASS_SOFT, a))
	if part.size.y > 1.0 and part.size.x > 1.0:
		var box := PackedVector2Array([part.position, Vector2(part.end.x, part.position.y), part.end, Vector2(part.position.x, part.end.y)])
		for piece in Geometry2D.intersect_polygons(Kit.panel_points(on, 16), box):
			if piece.size() > 2 and not Geometry2D.triangulate_polygon(piece).is_empty():
				_ui.draw_colored_polygon(piece, _bar_ink())


## Words are white on glass and dark on the bar, never a shade between: half way they would sink into the bar.
static func _on_bar(under: float) -> float:
	return float(under > 0.4)


## How much of a row the bar covers, 0..1.
func _covered(r: Rect2) -> float:
	if not _hl_set or menus.page == "shop" and _hl.size.y > 80.0:
		return 0.0
	return clampf(1.0 - absf(_hl.get_center().y - r.get_center().y) / maxf(1.0, r.size.y * 0.5), 0.0, 1.0) if absf(_hl.get_center().x - r.get_center().x) < r.size.x * 0.6 else 0.0


func _tabs(names: PackedStringArray, at: Vector2) -> void:
	var tx := at.x + (Kit.glyph_width("tabs", 34) + 18.0)
	Kit.glyph(_ui, Vector2(at.x, at.y + 24), "tabs", 34)
	for i in names.size():
		var tab := Rect2(tx, at.y, Kit.text_size(names[i], 24, Kit.NUM).x + 46, 48)
		_ui.draw_colored_polygon(Kit.bar_points(tab), Kit.GLASS_SOFT)
		_tab_rects.append(tab)
		tx += tab.size.x + 10
	var plate := _tab_hl if _tab_page == menus.page else _tab_rects[menus.tab_index()]
	_ui.draw_colored_polygon(Kit.bar_points(plate), Kit.WHITE)
	for i in names.size():
		var r := _tab_rects[i]
		var x := r.get_center().x + 5 - Kit.text_size(names[i], 24, Kit.NUM).x * 0.5
		if plate.is_equal_approx(r) or not plate.intersects(r):
			Kit.text(_ui, Vector2(x, at.y + 32), names[i], 24, Kit.INK if plate.intersects(r) else Kit.WHITE, Kit.NUM, 0, 0.0)
			continue
		# The plate on its way across a word: letter by letter dark on it and white off it, so no word sinks.
		for k in names[i].length():
			var left := x + Kit.text_size(names[i].left(k), 24, Kit.NUM).x
			var mid := (left + x + Kit.text_size(names[i].left(k + 1), 24, Kit.NUM).x) * 0.5
			Kit.text(_ui, Vector2(left, at.y + 32), names[i][k], 24, Kit.INK if plate.position.x + 5 < mid and mid < plate.end.x + 5 else Kit.WHITE, Kit.NUM, 0, 0.0)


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
	_glass(Rect2(r.position + Vector2(dx, 0), r.size), 16, Kit.GLASS_SOFT.a * alpha)
	if tag and it.get("recommended", false):
		# The label leaves room for the tag at every text size.
		fs = Kit.fit(it.label, fs, r.size.x - Kit.text_size("RECOMMENDED", 20, Kit.NUM).x - 96.0, Kit.NUM)
	var over := _on_bar(under)
	var ink := Kit.WHITE.lerp(Kit.INK, over) if it.enabled else Color(1, 1, 1, 0.4)
	var x := r.position.x + 30 + dx + 14.0 * under
	var base := r.get_center().y + Kit.fs(fs) * 0.35
	var has_note: bool = it.has("note")
	if has_note:
		base -= 13.0
		Kit.text(_ui, Vector2(x, r.end.y - 14), it.note, 22, Color(Kit.DIM.lerp(Kit.INK, over), alpha), Kit.BODY, 0, 0.7 * (1.0 - over))
	Kit.text(_ui, Vector2(x, base), it.label, fs, Color(ink, ink.a * alpha), Kit.NUM, 0, 0.7 * (1.0 - over))
	if tag and it.get("recommended", false):
		var w := Kit.text_size("RECOMMENDED", 20, Kit.NUM).x + 24
		_tag("RECOMMENDED", Rect2(r.end.x - w - 18 + 14.0 * under + dx, (r.position.y + 10.0) if has_note else r.get_center().y - 15, w, 30), over, alpha)


func _tag(label: String, t: Rect2, under: float, a: float) -> void:
	var fill := Color(Kit.BLUE, 0.22).lerp(Color(0.01, 0.03, 0.08, 0.9), under)
	_ui.draw_colored_polygon(Kit.bar_points(t), Color(fill, fill.a * a))
	Kit.text(_ui, Vector2(t.get_center().x + 3, t.get_center().y + Kit.fs(20) * 0.35), label, 20, Color(Kit.SKY.lerp(Kit.WHITE, under), a), Kit.NUM, 1, 0.0)


func _list(from: int, pos: Vector2, w: float, h: float, gap: float, fs: int) -> void:
	for i in range(from, menus.items.size()):
		_button(i, Rect2(pos + Vector2(0, (i - from) * (h + gap)), Vector2(w, h)), fs)


func _wordmark(x: float, y: float, k: float, a: float) -> void:
	_art.draw_texture_rect(LOGO, Rect2(x, y, 190 * k, 190 * k), false, Color(1, 1, 1, a))
	var fs := int(98 * k)
	Kit.text(_art, Vector2(x, y + 190 * k + fs), "SHOEMONEY", fs, Color(Kit.WHITE, a), Kit.WORDMARK)
	var by := y + 190 * k + fs * 1.98
	var w := Kit.text_size("SHOEMONEY", fs, Kit.WORDMARK).x
	var sub_fs := int(fs * w / Kit.text_size("NEON GRIND", fs, Kit.WORDMARK).x)
	Kit.text(_art, Vector2(x, by), "NEON GRIND", sub_fs, Color(Kit.BLUE, a), Kit.WORDMARK)
	_art.draw_colored_polygon(Kit.bar_points(Rect2(x + 2, by + 22 * k, w, 6)), Color(Kit.BLUE, a))


# ---------------------------------------------------------------- pages

func _page_press() -> void:
	var r := Rect2(120, size.y * 0.5 + 220, 420, 64)
	rects[0] = r
	Kit.text(_ui, Vector2(120, r.position.y + 42), "PRESS ANY BUTTON" if Kit.using_pad else "PRESS ANY KEY", 38, Color(Kit.WHITE, 0.8 + 0.2 * sin(_time * 4.0) * Kit.flash), Kit.NUM)


func _page_title() -> void:
	var n: int = menus.items.size()
	var tall := 34.0 if menus.items[0].has("note") else 0.0
	var step := 74.0 if n < 7 else 68.0 # with the director's cut it would touch the wordmark
	var y := size.y - 116.0 - n * step - tall
	for i in n:
		var h := step - 12.0 + (tall if i == 0 else 0.0)
		_button(i, Rect2(120, y, 620, h), 32)
		y += h + 12.0
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])
	Kit.text(_ui, Vector2(size.x - 56, size.y - 40), version(), 20, Kit.DIM, Kit.BODY, 2)


## For bug reports.
static func version() -> String:
	return "v" + str(ProjectSettings.get_setting("application/config/version", "?"))


func _page_dialog(title: String, body: String, ask: String = "Are you sure?") -> void:
	_header(title, ask)
	var y := 260.0
	for l in Kit.wrap(body, 640, 30):
		Kit.text(_ui, Vector2(120, y), l, 30, Kit.WHITE, Kit.BODY)
		y += Kit.fs(30) * 1.4
	_list(0, Vector2(120, y + 30), 640, 66, 14, 30)
	if menus.page == "confirm_title" and G.state != "title":
		_pause_side(Rect2(size.x - 120.0 - 700.0, 224, 700, 0))
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


func _page_pause() -> void:
	_header("PAUSED", G.city.call("district_at", G.player.global_position).to_upper() if G.city and is_instance_valid(G.player) and G.city.has_method("district_at") else "")
	_list(0, Vector2(120, 224), 580, 62, minf(14.0, (size.y - 330.0) / 8.0 - 62.0), 30)
	_pause_side(Rect2(size.x - 120.0 - 700.0, 224, 700, 0))
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "RESUME")


## Where the game stands: money and records, what comes next, and the turf.
func _pause_side(at: Rect2) -> void:
	var a := _row_in(1)
	var x := at.position.x + _row_x(1) * 0.6
	var w := at.size.x
	var glass := Color(Kit.GLASS, Kit.GLASS.a * a)
	var y := at.position.y
	Kit.panel(_ui, Rect2(x, y, w, 128), glass, Color(Kit.BLUE, a))
	var rows := [["CASH", Kit.money_str(G.money)], ["BEST COMBO", Kit.num_str(G.best_combo)], ["TOTAL SCORE", Kit.num_str(G.total_score)]]
	for i in 3:
		var cx := x + 32.0 + i * (w - 40.0) / 3.0
		Kit.text(_ui, Vector2(cx, y + 42), rows[i][0], 20, Color(Kit.BLUE, a), Kit.NUM)
		Kit.text(_ui, Vector2(cx, y + 94), rows[i][1], Kit.fit(rows[i][1], 44, (w - 40.0) / 3.0 - 24.0, Kit.NUM), Color(Kit.WHITE, a), Kit.NUM)
	y += 146.0
	var next: Dictionary = menus.next_mission()
	var lines := Kit.wrap(str(next.get("blurb", "The city is yours. Jobs, lines and medals are still out there.")), w - 64.0, 26)
	var nh := 124.0 + lines.size() * Kit.fs(26) * 1.35
	Kit.panel(_ui, Rect2(x, y, w, nh), glass, Color(Kit.BLUE, a))
	var on: bool = not next.is_empty() and Kit.supplied(menus._missions(), "active") == str(next.id)
	Kit.text(_ui, Vector2(x + 32, y + 42), "NOW PLAYING" if on else "NEXT MISSION", 20, Color(Kit.BLUE, a), Kit.NUM)
	if not next.is_empty():
		Kit.text(_ui, Vector2(x + w - 32, y + 42), "PAYS " + Kit.money_str(int(next.get("reward", 0))), 24, Color(Kit.WHITE, a), Kit.NUM, 2)
	var name := str(next.get("title", "Street Legend")).to_upper()
	Kit.text(_ui, Vector2(x + 32, y + 92), name, Kit.fit(name, 40, w - 64.0, Kit.NUM), Color(Kit.WHITE, a), Kit.NUM)
	for i in lines.size():
		Kit.text(_ui, Vector2(x + 32, y + 100 + Kit.fs(26) + i * Kit.fs(26) * 1.35), lines[i], 26, Color(Kit.WHITE, 0.9 * a), Kit.BODY)
	y += nh + 18.0
	var step := maxf(42.0, Kit.fs(24) + 14.0)
	Kit.panel(_ui, Rect2(x, y, w, 66 + G.turf.size() * step), glass, Color(Kit.BLUE, a))
	Kit.text(_ui, Vector2(x + 32, y + 42), "TURF", 20, Color(Kit.BLUE, a), Kit.NUM)
	Kit.text(_ui, Vector2(x + w - 32, y + 42), "%d%% YOURS" % roundi(_turf_total() * 100.0), 24, Color(Kit.WHITE, a), Kit.NUM, 2)
	var ty := y + 82.0
	for d: String in G.turf:
		var share := clampf(float(G.turf[d]), 0.0, 1.0)
		Kit.text(_ui, Vector2(x + 32, ty), d.to_upper(), 24, Color(Kit.WHITE, a), Kit.NUM)
		Kit.bar(_ui, Rect2(x + 320, ty - 14, w - 320 - 120, 12), share, Color(Kit.BLUE, a), Color(Kit.MAGENTA, 0.45 * a))
		Kit.text(_ui, Vector2(x + w - 32, ty), "%d%%" % roundi(share * 100.0), 24, Color(Kit.WHITE, a), Kit.NUM, 2)
		ty += step


func _track(r: Rect2) -> Rect2:
	return Rect2(r.end.x - 480, r.get_center().y - 7, 320, 14)


func _page_settings() -> void:
	_header("SETTINGS", "Changes apply at once and are saved.")
	_tabs(menus.TABS, Vector2(120, 206))
	_value_rows(0, 290.0, minf(70.0, (size.y - 420.0) / menus.items.size()), 1050.0)
	_about(Rect2(1230, 290, size.x - 1230 - 120, 0))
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
		_glass(Rect2(r.position + Vector2(dx, 0), r.size), 14, 0.6 * alpha)
		var cy := r.get_center().y
		var ty := cy + Kit.fs(fs) * 0.35
		var ink := Color(Kit.WHITE, alpha)
		Kit.text(_ui, Vector2(r.position.x + 30 + dx, ty), it.label, fs, ink, Kit.NUM)
		var v: Variant = G.settings.get(it.id, 0)
		if it.kind == "slider":
			var f: float = _val.get(it.id, inverse_lerp(it.min, it.max, float(v)))
			var tr := _track(r)
			Kit.bar(_ui, tr, f, Color(Kit.BLUE.lerp(Kit.WHITE, under), alpha), Color(1, 1, 1, 0.16 * alpha))
			var hint: Variant = menus.suggested(it.id)
			if hint != null:
				var hx := tr.position.x + tr.size.x * inverse_lerp(it.min, it.max, float(hint))
				_ui.draw_rect(Rect2(hx - 1.5, tr.end.y + 4.0, 3, 7), Color(Kit.SKY.lerp(Kit.WHITE, under), alpha))
			var knob := Vector2(tr.position.x + tr.size.x * f + 1.5, cy)
			_ui.draw_colored_polygon(Kit.bar_points(Rect2(knob - Vector2(6, 14 + 3 * under), Vector2(10, 28 + 6 * under))), Color(Kit.WHITE, alpha))
			Kit.digits(_ui, Vector2(r.end.x - 30, ty), "%d%%" % roundi(float(v) * 100.0), fs, ink, 2)
			continue
		var opts: Array = it.get("opts", ["OFF", "ON"])
		var at := clampi(int(v), 0, opts.size() - 1)
		var mid := r.end.x - 220.0
		Kit.text(_ui, Vector2(mid, ty), opts[at], fs, ink if it.kind == "choice" or at > 0 else Color(Kit.DIM.lerp(Kit.WHITE, under), alpha), Kit.NUM, 1)
		for side: float in [-1.0, 1.0]:
			var tip := Vector2(mid + side * (184.0 + 4.0 * under), cy)
			_ui.draw_colored_polygon(PackedVector2Array([tip + Vector2(side * 11, 0), tip + Vector2(-side * 5, -11), tip + Vector2(-side * 5, 11)]), Color(Kit.DIM.lerp(Kit.WHITE, under), alpha))
		for o in opts.size():
			var dw := minf(26.0, 150.0 / opts.size())
			_ui.draw_rect(Rect2(mid - opts.size() * dw * 0.5 + o * dw + 2, r.end.y - 6, dw - 4, 3), Color(Kit.WHITE, alpha) if o == at else Color(Kit.SKY if o == int(menus.suggested(it.id)) else Kit.WHITE, (0.75 if o == int(menus.suggested(it.id)) else 0.25) * alpha))


## What the chosen row does, what we suggest, and a sample of it where words are not enough.
func _about(r: Rect2) -> void:
	var it: Dictionary = menus.items[menus.sel]
	var id: String = it.id
	var a := _row_in(0)
	if _from_title():
		r.size.x = minf(r.size.x, 760.0)
	var lines := Kit.wrap(str(menus.ABOUT.get(id, "")), r.size.x - 64.0, 26)
	var hint: Variant = menus.suggested(id) if it.kind in ["slider", "toggle", "choice"] else null
	var step := Kit.fs(26) * 1.35
	var sample := 0.0
	if id.begins_with("subtitle"):
		sample = 190.0
	elif id == "colour_cues":
		sample = 70.0 + 4.0 * 46.0
	elif id == "pad_icons":
		sample = 90.0
	r.size.y = 92.0 + lines.size() * step + (0.0 if hint == null else 76.0) + sample
	r = _side_plate(r)
	Kit.panel(_ui, r, Color(Kit.GLASS, Kit.GLASS.a * a), Color(Kit.BLUE, a))
	var x := r.position.x + 32.0
	var y := r.position.y + 52.0
	Kit.text(_ui, Vector2(x, y), it.label, Kit.fit(it.label, 28, r.size.x - 64.0, Kit.NUM), Color(Kit.BLUE, a), Kit.NUM)
	y += Kit.fs(26) + 16.0
	for l in lines:
		Kit.text(_ui, Vector2(x, y), l, 26, Color(Kit.WHITE, a), Kit.BODY)
		y += step
	if hint != null:
		y += 14.0
		var name := "%d%%" % roundi(float(hint) * 100.0) if it.kind == "slider" else str((it.get("opts", ["OFF", "ON"]) as Array)[int(hint)])
		var w := Kit.text_size("RECOMMENDED", 20, Kit.NUM).x + 28.0
		var tag := Rect2(x, y - 24.0, w, 32)
		_ui.draw_colored_polygon(Kit.bar_points(tag), Color(Kit.BLUE, 0.24 * a))
		Kit.text(_ui, Vector2(tag.get_center().x + 3, tag.get_center().y + Kit.fs(20) * 0.35), "RECOMMENDED", 20, Color(Kit.SKY, a), Kit.NUM, 1, 0.0)
		var nw := Kit.text(_ui, Vector2(tag.end.x + 16, y), name, 26, Color(Kit.WHITE, a), Kit.NUM)
		if is_equal_approx(float(G.settings.get(id, 0)), float(hint)):
			Kit.check_mark(_ui, Vector2(tag.end.x + 38 + nw, y - 9), 10.0, Color(Kit.SKY, a))
		y += 44.0
	if id.begins_with("subtitle"):
		_sample_speech(Rect2(x, y, r.size.x - 64.0, 160.0), a)
	elif id == "colour_cues":
		y += 20.0
		for row: Array in [["RAZORBACKS", Kit.faction_color("RAZORBACK")], ["NOVA", Kit.faction_color("NOVA")], ["VOSS", Kit.CRIMSON], ["DAMAGE", Kit.BAD]]:
			_ui.draw_colored_polygon(Kit.bar_points(Rect2(x, y - 20, 92, 26)), Color(row[1], a))
			Kit.text(_ui, Vector2(x + 116, y), row[0], 24, Color(Kit.WHITE, a), Kit.NUM)
			y += 46.0
	elif id == "pad_icons":
		var was := Kit.using_pad
		Kit.using_pad = true
		for action: String in ["ollie", "flip", "grab", "grind", "boost"]:
			x += Kit.glyph(_ui, Vector2(x, y + 24), action, 52, Color(Kit.WHITE, a)) + 18.0
		Kit.using_pad = was


## A spoken line as it will look in play, over something light and something dark.
func _sample_speech(r: Rect2, a: float) -> void:
	for i in 6:
		_ui.draw_rect(Rect2(r.position.x + i * r.size.x / 6.0, r.position.y, r.size.x / 6.0, r.size.y), Color(Color("31455f") if i % 2 == 0 else Color("0c1522"), a))
	if not G.settings.get("subtitles", true):
		Kit.text(_ui, r.get_center() + Vector2(0, 8), "NO SUBTITLES", 22, Color(Kit.DIM, a), Kit.NUM, 1)
		return
	var fs: int = [28, 34, 42][clampi(int(G.settings.get("subtitle_size", 0)), 0, 2)]
	var back: float = [0.8, 0.96, 0.0][clampi(int(G.settings.get("subtitle_back", 0)), 0, 2)]
	var said := "Skate it off."
	fs = Kit.fit(said, fs, r.size.x - 60.0, Kit.BODY)
	var w := maxf(Kit.text_size(said, fs, Kit.BODY).x, 120.0) + 40.0
	var plate := Rect2(r.get_center() - Vector2(w * 0.5, 54), Vector2(w, 108))
	if back > 0.0:
		_ui.draw_colored_polygon(Kit.panel_points(plate, 14), Color(0.0, 0.008, 0.02, back * a))
	Kit.text(_ui, plate.position + Vector2(20, 34), "DELLA", 22, Color(Kit.faction_color("DELLA"), a), Kit.NUM)
	Kit.text(_ui, plate.position + Vector2(20, 44 + Kit.fs(fs)), said, fs, Color(Kit.WHITE, a), Kit.BODY)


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
		_glass(r, 12, 0.6)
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
	var help := Rect2(1290, top - 24, minf(760.0, size.x - 1290 - 120), 0)
	var said: PackedStringArray = []
	for s: String in ["Pick a move and press the new key or button.", "If another move has it, the two trade places.", "Not sure? The default layout is recommended. RESET TO DEFAULT brings it back."]:
		said.append_array(Kit.wrap(s, help.size.x - 64.0, 24))
		said.append("")
	help.size.y = 78.0 + (said.size() - 1) * Kit.fs(24) * 1.25
	help = _side_plate(help)
	Kit.panel(_ui, help)
	Kit.text(_ui, help.position + Vector2(32, 46), "HOW IT WORKS", 24, Kit.BLUE, Kit.NUM)
	for i in said.size():
		Kit.text(_ui, help.position + Vector2(32, 90 + i * Kit.fs(24) * 1.25), said[i], 24, Kit.WHITE, Kit.BODY)
	if menus.listening != "":
		_back_rect = Rect2()
		Kit.text(_ui, Vector2(120, size.y - 40), "Press the new %s. %s cancels." % ["button" if menus.bind_pad else "key or mouse button", "Start" if menus.bind_pad else "Esc"], 24, Kit.WHITE, Kit.BODY)
	else:
		_footer([["nav", "MOVE"], ["adjust", "KEYBOARD / PAD"], ["accept", "CHANGE"]])


func _arrow(c: Vector2, dir: float) -> void:
	_ui.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 9 * dir), c + Vector2(11, -7 * dir), c + Vector2(-11, -7 * dir)]), Color(Kit.WHITE, _row_in(0)))


func _page_howto() -> void:
	_header("TRICK LIST" if not _from_title() else "HOW TO PLAY", "Chain tricks. Land them. The combo banks when you roll clean.")
	_tabs(menus.HOWTO_TABS, Vector2(720, 78))
	# [block, [action or actions, name, directions, how]]
	var cols := [
		[["SKATE", [["fwd", "Push"], ["ollie", "Ollie", "", "hold, then let go"], ["boost", "Boost", "", "burns special"], ["manual", "Manual", "", "or revert on landing"], ["grind", "Grind", "", "near a rail"], ["grind", "Wallride", "", "hold in the air"], ["interact", "Skitch", "", "hold near a car"], ["respawn", "Back to the last safe spot"]]]],
		[["FIGHT", [["attack", "Board bash", "", "tap on the ground" if Kit.using_pad else ""], ["blast", "Coin blaster"], ["overclock", "Overclock", "", "slow time, double points"]]]],
	] if menus.howto_tab == 0 else [
		[["FLIP, in the air", [["flip", "Kickflip"], ["flip", "Heelflip", "←"], ["flip", "360 Shove-It", "↓"], ["flip", "Tre Flip", "↑"], ["flip", "Hardflip", "→"]]],
		["FLIP AND TURN, in the air", [["flip", "FS Pop Shove-It", "←↓", "roll from left to back"], ["flip", "Bigspin", "↓", "then turn right"], ["flip", "Big Flip", "↑", "then turn right"]]],
		["OFF THE GROUND", [[["ollie", "flip"], "No Comply", "", "hold ollie, tap flip, let go"], [["ollie", "flip"], "Boneless", "↓", "the same, holding back"]]]],
		[["GRAB, hold in the air", [["grab", "Melon"], ["grab", "Indy", "→"], ["grab", "Nosegrab", "↑"], ["grab", "Tailgrab", "↓"], ["grab", "Method", "←"]]],
		["RIDING SWITCH, after a 180", [["flip", "Fakie Flip"], ["flip", "Fakie Tre Flip", "↑"], ["flip", "Halfcab Flip", "", "then turn; all the way round: Full Cab"]]]],
	]
	var gap := 40.0
	var cw := _howto_width()
	for c in 2:
		var x := 120.0 + c * (cw + gap)
		var y := 216.0
		for block: Array in cols[c]:
			_trick_block(block, Rect2(x, y, cw, 64 + block[1].size() * 47.0))
			y += 64 + block[1].size() * 47.0 + 20.0
		if c == 1 and menus.howto_tab == 0:
			_bars_block(Rect2(x, y, cw, 64 + 3 * 47.0))
		if c == 1 and menus.howto_tab == 1:
			for l in Kit.wrap("Already turning left when you hold back and flip: FS Bigspin. Riding switch, left and right swap for the FS Pop Shove-It and the Bigspins.", cw - 60.0, 22):
				Kit.text(_ui, Vector2(x + 30, y + 26), l, 22, Kit.DIM, Kit.BODY)
				y += Kit.fs(22) * 1.35
	_button(0, Rect2(size.x - 120 - 300, size.y - 80, 300, 56), 28, false)
	_footer([["accept", "CLOSE"], ["tabs", "BASICS / TRICKS"]])


## What the three rows at the top left are.
func _bars_block(at: Rect2) -> void:
	Kit.panel(_ui, at, Kit.GLASS)
	Kit.text(_ui, at.position + Vector2(30, 40), "TOP LEFT OF THE SCREEN", 24, Kit.BLUE, Kit.NUM)
	var y := at.position.y + 85.0
	for row: Array in [["OVERCLOCK", "Fills with tricks and hits. Full: press to slow time."], ["HP", "Your health. It comes back while nobody hits you."], ["COINS", "Blaster shots. Flow pips beside them grow with long lines."]]:
		Kit.text(_ui, Vector2(at.position.x + 30, y), row[0], 24, Kit.WHITE, Kit.NUM)
		Kit.text(_ui, Vector2(at.position.x + 200, y), row[1], Kit.fit(row[1], 24, at.size.x - 220.0, Kit.BODY), Kit.WHITE, Kit.BODY)
		y += 47.0


## A heading and its rows: what to press, which way, the name, and how where the press alone does not say it.
func _trick_block(block: Array, at: Rect2) -> void:
	Kit.panel(_ui, at, Kit.GLASS)
	Kit.text(_ui, at.position + Vector2(30, 40), block[0], 24, Kit.BLUE, Kit.NUM)
	var rows: Array = block[1]
	var keys := 0.0
	var ways := 0
	for row: Array in rows:
		keys = maxf(keys, _press(row[0], Vector2.ZERO, false))
		ways = maxi(ways, str(row[2]).length() if row.size() > 2 else 0)
	var way_x := at.position.x + maxf(110.0, 30.0 + keys + 28.0)
	var text_x := maxf(at.position.x + 150.0, way_x + (ways - 1) * 30.0 + 40.0 if ways > 0 else at.position.x + 30.0 + keys + 24.0)
	var y := at.position.y + 76.0
	for row: Array in rows:
		_press(row[0], Vector2(at.position.x + 30, y), true)
		if row.size() > 2:
			for i in str(row[2]).length():
				_arrow_way(Vector2(way_x + i * 30.0, y), str(row[2])[i])
		var x := text_x + Kit.text(_ui, Vector2(text_x, y + 9), row[1], 26, Kit.WHITE, Kit.BODY) + 18.0
		if row.size() > 3 and row[3] != "":
			Kit.text(_ui, Vector2(x, y + 9), row[3], Kit.fit(row[3], 22, at.end.x - x - 20.0, Kit.BODY), Kit.DIM, Kit.BODY)
		y += 47.0


## The key for an action, or two with a plus between them. Returns the width.
func _press(what: Variant, at: Vector2, draw: bool) -> float:
	var x := 0.0
	for action: String in (what if what is Array else [what]):
		if x > 0.0:
			if draw:
				Kit.text(_ui, at + Vector2(x + 14, 9), "+", 24, Kit.DIM, Kit.BODY, 1)
			x += 28.0
		if draw:
			Kit.glyph(_ui, at + Vector2(x, 0), action, 32)
		x += Kit.glyph_width(action, 32)
	return x


## Direction to add to the button.
func _arrow_way(c: Vector2, way: String) -> void:
	var d: Vector2 = {"←": Vector2.LEFT, "→": Vector2.RIGHT, "↑": Vector2.UP, "↓": Vector2.DOWN}[way]
	var s := d.orthogonal()
	_ui.draw_colored_polygon(PackedVector2Array([c + d * 12, c + s * 10, c + s * 4, c - d * 11 + s * 4, c - d * 11 - s * 4, c - s * 4, c - s * 10]), Kit.BLUE)


func _map_rect() -> Rect2:
	var side := minf(size.y - 290.0, size.x * 0.52)
	return Rect2(120, 192, side, side)


## The left half of the map and mission pages. Returns the column to the right of it: x and width.
func _map_side() -> Vector2:
	_header("MAP & MISSIONS", "Turf %d%% yours" % roundi(_turf_total() * 100.0))
	var rep: Dictionary = menus.reputation()
	if not rep.is_empty():
		var rx := size.x - 120.0
		Kit.text(_ui, Vector2(rx, 104), "REPUTATION" if str(rep.title).is_empty() else str(rep.title).to_upper(), 22, Kit.BLUE, Kit.NUM, 2)
		Kit.text(_ui, Vector2(rx, 150), "LEVEL %d" % rep.level, 44, Kit.WHITE, Kit.NUM, 2)
		if rep.progress >= 0.0:
			Kit.bar(_ui, Rect2(rx - 224, 162, 220, 9), rep.progress, Kit.BLUE, Color(1, 1, 1, 0.14))
	var mr := _map_rect()
	Kit.outline(_ui, Kit.panel_points(mr.grow(12), 30), Color(Kit.BLUE, 0.7), 2.0)
	map.rows = menus.mission_rows
	map.kind = ["!", "J", "L"][maxi(0, ["MISSIONS", "JOBS", "LINES"].find(menus.map_tabs[menus.map_tab]))]
	var lx := mr.end.x + 70.0
	return Vector2(lx, minf(760.0, size.x - lx - 120.0))


func _page_map() -> void:
	var col := _map_side()
	var lx := col.x
	var lw := col.y
	var pick: Dictionary = menus.items[menus.sel].get("row", {})
	map.chosen = str(pick.get("id", ""))
	map.gate = "" if pick.get("unlocked", true) else str(menus.unlocked_by(pick))
	var n: int = menus.items.size()
	var top := 196.0
	if menus.map_tabs.size() > 1:
		_tabs(menus.map_tabs, Vector2(lx, 196))
		top = 262.0
	# Long lists scroll so the two fixed rows and the card always fit.
	var fixed := 2
	var rows := n - fixed
	var step := 56.0
	var card := _card_height()
	var fit := maxi(1, int((size.y - top - 104.0 - card) / step) - fixed)
	var first := clampi(menus.sel - int(fit / 2), 0, maxi(0, rows - fit))
	_first = first
	var line := 0
	for i in n:
		var it: Dictionary = menus.items[i]
		if i < rows and (i < first or i >= first + fit):
			rects[i] = Rect2()
			continue
		var r := Rect2(lx, top + line * step, lw, step - 7)
		line += 1
		if it.kind != "mission":
			_button(i, r, 26, false)
			continue
		var row: Dictionary = it.row
		var under := _covered(r)
		var open: bool = row.get("unlocked", true)
		var pay := int(row.get("reward", 0))
		var state := Kit.money_str(pay) if pay > 0 else ""
		if row.get("active", false):
			state = "ACTIVE"
		elif row.get("done", false):
			state = "DONE"
		elif it.get("recommended", false):
			state = ("NEXT" if menus.map_tab == 0 else "TRY THIS") + ("  ·  " + state if not state.is_empty() else "")
		# A long name shrinks before it meets what stands on the right.
		_button(i, r, Kit.fit(it.label, 26, lw - 110.0 - Kit.text_size(state, 24, Kit.NUM).x - (0.0 if open else 34.0), Kit.NUM), false)
		var ink := (Kit.SKY if open else Kit.DIM).lerp(Kit.INK, _on_bar(under))
		var ex := r.end.x - 24 + 14.0 * under + _row_x(i)
		if not open:
			_lock(Vector2(ex - 9, r.get_center().y), 9.0, Color(ink, _row_in(i)))
			ex -= 34.0
		Kit.text(_ui, Vector2(ex, r.get_center().y + 8), state, 24, Color(ink, _row_in(i)), Kit.NUM, 2, 0.0)
	_card(Rect2(lx, top + line * step + 10, lw, card))
	if first > 0:
		_arrow(Vector2(lx + lw + 28, top + 24), -1.0)
	if first + fit < rows:
		_arrow(Vector2(lx + lw + 28, top + (fit - 1) * step + 24), 1.0)
	var hints := [["nav", "MOVE"], ["accept", "CHOOSE"]]
	if menus.map_tabs.size() > 1:
		hints.append(["tabs", "SWITCH LIST"])
	_footer(hints)


func _card_height() -> float:
	return 96.0 + Kit.fs(25) * 1.35 * 2.0 + Kit.fs(24)


## True when name and pay cannot stand on one line, however small the name is written.
static func card_split(title: String, pay: String, w: float) -> bool:
	return Kit.text_size(title, Kit.MIN_TEXT, Kit.NUM).x > w - Kit.text_size(pay, 28, Kit.NUM).x - 24.0


## What the chosen row is, what it pays and what opens it. Locked rows get the same card as open ones.
func _card(r: Rect2) -> void:
	var it: Dictionary = menus.items[menus.sel]
	var row: Dictionary = it.get("row", {})
	var a := _row_in(3)
	Kit.panel(_ui, r, Color(Kit.GLASS, Kit.GLASS.a * a), Color(Kit.BLUE, a))
	var x := r.position.x + 28.0
	var w := r.size.x - 56.0
	var y := r.position.y + 48.0
	if row.is_empty():
		var said := "Takes the marker off the street and the small map." if it.id == "clear_waypoint" else "Back to where you were."
		if menus.mission_rows.is_empty():
			said = "Nothing posted yet. " + said
		Kit.text(_ui, Vector2(x, y), it.label, 28, Color(Kit.BLUE, a), Kit.NUM)
		Kit.text(_ui, Vector2(x, y + Kit.fs(25) + 16.0), said, Kit.fit(said, 25, w, Kit.BODY), Color(Kit.WHITE, a), Kit.BODY)
		return
	var pay := _pay_line(row)
	var title := str(row.title).trim_prefix("Today: ") # the row above says so already
	var about := str(row.get("blurb", ""))
	var room := w
	if card_split(title, pay, w): # a long name at a large text size needs the whole line
		about = about if pay.is_empty() else pay.capitalize() + ". " + about
	else:
		room -= Kit.text(_ui, Vector2(r.end.x - 28, y), pay, 28, Color(Kit.WHITE, a), Kit.NUM, 2) + 24.0
	Kit.text(_ui, Vector2(x, y), title, Kit.fit(title, 32, room, Kit.NUM), Color(Kit.BLUE, a), Kit.NUM)
	var locked: bool = not row.get("unlocked", true)
	var lines := Kit.wrap(about, w, 25)
	y += 12.0
	for i in mini(lines.size(), 2 if locked else 3):
		y += Kit.fs(25) * 1.35
		Kit.text(_ui, Vector2(x, y), lines[i], 25, Color(Kit.WHITE, a), Kit.BODY)
	if locked:
		_unlock_line(Vector2(x, r.end.y - 20.0), row, w, a)


func _pay_line(row: Dictionary) -> String:
	var pay := int(row.get("reward", 0))
	if row.get("done", false) and pay <= 0:
		return "DONE"
	return "" if pay <= 0 else ("PAID " if row.get("done", false) and menus.map_tab == 0 else "PAYS ") + Kit.money_str(pay)


## Lock mark and the way to open it.
func _unlock_line(at: Vector2, row: Dictionary, w: float, a: float) -> void:
	var gate: String = menus.unlocked_by(row)
	var away: int = menus.steps_to(row)
	var said := "Locked for now" if gate.is_empty() else "Unlocks after \"%s\"" % gate
	if away > 1:
		said += "  ·  %d missions away" % away
	_lock(at + Vector2(10, -9), 10.0, Color(Kit.SKY, a))
	Kit.text(_ui, at + Vector2(34, 0), said, Kit.fit(said, 24, w - 34.0, Kit.NUM), Color(Kit.SKY, a), Kit.NUM)


func _lock(c: Vector2, s: float, col: Color) -> void:
	_ui.draw_rect(Rect2(c.x - s * 0.85, c.y - s * 0.1, s * 1.7, s * 1.2), col)
	_ui.draw_arc(c + Vector2(0, -s * 0.1), s * 0.58, PI, TAU, 14, col, maxf(2.0, s * 0.28), true)


func _turf_total() -> float:
	var sum := 0.0
	for d: String in G.turf:
		sum += float(G.turf[d])
	return sum / maxf(1.0, G.turf.size())


## One mission or job, beside the map it is on.
func _page_mission() -> void:
	var col := _map_side()
	var x := col.x
	var w := col.y
	var row: Dictionary = menus.map_pick
	map.chosen = str(row.get("id", ""))
	map.gate = "" if row.get("unlocked", true) else str(menus.unlocked_by(row))
	var a := _row_in(0)
	x -= _row_x(0)
	var locked: bool = not row.get("unlocked", true)
	var tag: String = "LOCKED" if locked else ("DONE" if row.get("done", false) else ["MISSION", "JOB", "LINE"][clampi(menus.map_tab, 0, 2)])
	var tw := Kit.text_size(tag, 22, Kit.NUM).x + 32.0
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(x, 204, tw, 36)), Color(Kit.BLUE, 0.24 * a))
	Kit.text(_ui, Vector2(x + tw * 0.5 + 3, 222 + Kit.fs(22) * 0.35), tag, 22, Color(Kit.SKY, a), Kit.NUM, 1, 0.0)
	var name := str(row.get("title", "")).to_upper()
	Kit.text(_ui, Vector2(x, 306), name, Kit.fit(name, 60, w, Kit.NUM), Color(Kit.WHITE, a), Kit.NUM)
	var y := 330.0
	for l in Kit.wrap(str(row.get("blurb", "")), w, 28):
		y += Kit.fs(28) * 1.35
		Kit.text(_ui, Vector2(x, y), l, 28, Color(Kit.WHITE, a), Kit.BODY)
	y += 34.0
	var pay := int(row.get("reward", 0))
	if pay > 0:
		Kit.text(_ui, Vector2(x, y + 20), "PAID" if row.get("done", false) and menus.map_tab == 0 else "PAYS", 22, Color(Kit.BLUE, a), Kit.NUM)
		Kit.text(_ui, Vector2(x, y + 84), Kit.money_str(pay), 64, Color(Kit.WHITE, a), Kit.NUM)
	if row.has("medals"):
		var mx := x + (300.0 if pay > 0 else 0.0)
		Kit.text(_ui, Vector2(mx, y + 20), "MEDALS", 22, Color(Kit.BLUE, a), Kit.NUM)
		for i in 3:
			var box := Rect2(mx + i * 76.0, y + 34, 60, 51)
			var won := i < int(row.medals)
			_ui.draw_colored_polygon(Kit.diamond_points(box), Color(Kit.SKY if won else Kit.GLASS, a))
			Kit.outline(_ui, Kit.diamond_points(box), Color(Kit.WHITE, (1.0 if won else 0.4) * a), 2.0)
			if won:
				Kit.check_mark(_ui, box.get_center() - Vector2(0, 3), 11.0, Color(Kit.INK, a))
	if pay > 0 or row.has("medals"):
		y += 104.0
	if locked:
		y += 34.0
		_unlock_line(Vector2(x, y), row, w, a)
	_list(0, Vector2(col.x, maxf(y + 34.0, 640.0)), minf(w, 660.0), 66, 14, 30)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]])


## Boards in two rows of four, then the prints and HQ. Things he owns are worn and taken off here.
func _page_style() -> void:
	_header("SHOE HQ SHOP", "")
	_tabs(menus.SHOP_TABS, Vector2(720, 96))
	Kit.text(_ui, Vector2(size.x - 120, 132), Kit.money_str(G.money), 60, Kit.WHITE, Kit.NUM, 2)
	Kit.text(_ui, Vector2(size.x - 120, 164), "YOUR CASH", 20, Kit.BLUE, Kit.NUM, 2)
	_ui.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # the art is four times the size of its card
	var gap := 18.0
	var wide := size.x - 240.0 - 440.0
	var ch := minf(232.0, (size.y - 196.0 - 160.0) / 3.0 - gap)
	for line in menus.STYLE_ROWS.size():
		var from: int = menus.STYLE_ROWS[line][0]
		var n: int = int(menus.STYLE_ROWS[line][1]) - from
		var cw := (wide - gap * (n - 1)) / n
		for k in n:
			_style_card(from + k, Rect2(120 + k * (cw + gap), 196 + line * (ch + gap), cw, ch))
	var last: int = menus.items.size() - 1
	if _hl_set and menus.sel == last:
		_highlight()
	_button(last, Rect2(120, 196 + 3 * (ch + gap) + 6, 240, 54), 28, false)
	var row: Dictionary = menus.items[menus.sel].get("row", {})
	var act := "SELECT"
	if not row.is_empty():
		var built: bool = row.kind == "hq" and row.price < 0
		var said := ("%s. " % row.name if row.kind == "hq" else "") + str(row.desc)
		if built:
			said = "Shoe HQ is finished: lights, front yard and trophy wall."
		Kit.text(_ui, Vector2(390, 196 + 3 * (ch + gap) + 42), said, Kit.fit(said, 26, wide - 270.0, Kit.BODY), Kit.WHITE, Kit.BODY)
		act = ("BUY" if row.can_buy else "NEED %s MORE" % Kit.money_str(row.price - G.money)) if row.price >= 0 else ("" if built else ("TAKE OFF" if row.worn else "WEAR"))
		if row.kind != "hq":
			# What the man on the right is showing: his, or only tried on.
			var tried := "WEARING IT" if row.worn else ("YOURS, NOT WORN" if row.owned else "TRYING IT ON")
			Kit.text(_ui, Vector2(size.x - 290.0, 222), tried, 24, Color(Kit.SKY if row.worn else Kit.WHITE, _row_in(0)), Kit.NUM, 1)
	_footer([["nav", "MOVE"], ["accept", act], ["tabs", "UPGRADES / STYLE"]].filter(func(h: Array) -> bool: return h[1] != ""))


## A name that never leaves its card: smaller type first, then squeezed.
func _card_name(at: Vector2, s: String, width: float, col: Color, font: Font = Kit.NUM) -> void:
	var fs := Kit.fit(s, 26, width, font)
	var k := minf(1.0, width / maxf(1.0, Kit.text_size(s, fs, font).x))
	Kit.xform(_ui, at, 0.0, Vector2(k, lerpf(1.0, k, 0.5)))
	Kit.text(_ui, Vector2.ZERO, s, fs, col, font)
	Kit.xform(_ui)


func _style_card(i: int, r: Rect2) -> void:
	var it: Dictionary = menus.items[i]
	var row: Dictionary = it.row
	rects[i] = r
	var on: float = _on.get(it.id, 0.0)
	r.position += Vector2(sin(_time * 50.0) * 8.0 * _deny * Kit.motion if menus.sel == i else 0.0, (1.0 - _row_in(i)) * 26.0 * Kit.motion)
	Kit.panel(_ui, r, Kit.GLASS.lerp(Color(0.0, 0.2, 0.36, 0.94), on), row.color if row.owned else Kit.BLUE, 20)
	if _flash > 0.0 and row.id == _flash_id:
		_ui.draw_colored_polygon(Kit.panel_points(r, 20), Color(1, 1, 1, _flash * 0.5 * Kit.flash))
	var box := Rect2(r.position + Vector2(16, 58), Vector2(r.size.x - 32, r.size.y - 112))
	if row.texture:
		var pic: Vector2 = row.texture.get_size()
		var k := minf(box.size.x / pic.x, box.size.y / pic.y)
		# Out of reach is dim, so what he can pay for stands out.
		var light := 1.0 if row.owned or row.can_buy or menus.sel == i else 0.5
		_ui.draw_texture_rect(row.texture, Rect2(box.get_center() - pic * k * 0.5, pic * k), false, Color(light, light, light))
	elif row.has("stages"):
		# the house, with a light on for every stage that stands
		for s in row.stages:
			var bar := Rect2(box.position + Vector2(s * box.size.x / row.stages, box.size.y * (0.52 - 0.22 * s)), Vector2(box.size.x / row.stages - 8, box.size.y * (0.4 + 0.22 * s)))
			_ui.draw_colored_polygon(Kit.bar_points(bar), Kit.BLUE if s < row.stage else Color(1, 1, 1, 0.14))
	_card_name(r.position + Vector2(18, 40), "SHOE HQ" if row.kind == "hq" else str(row.name).to_upper(), r.size.x - 36.0, Kit.WHITE)
	var status := "ALL BUILT" if row.kind == "hq" else ("WORN" if row.worn else "OWNED")
	var ink := Kit.SKY if row.worn or row.kind == "hq" else Kit.DIM
	if row.price >= 0:
		status = Kit.money_str(row.price)
		ink = Kit.WHITE if row.can_buy else Kit.DIM
	if menus.sel == i:
		ink = Kit.BAD.lerp(ink, 1.0 - _deny)
	var x := r.position.x + 18.0
	if row.worn:
		Kit.check_mark(_ui, Vector2(x + 10, r.end.y - 28), 10.0, Kit.SKY)
		Kit.outline(_ui, Kit.panel_points(r, 20), Kit.SKY, 2.5)
		x += 32.0
	Kit.text(_ui, Vector2(x, r.end.y - 18), status, Kit.fit(status, 28, r.end.x - x - 14.0, Kit.NUM), ink, Kit.NUM)
	if menus.sel == i:
		Kit.outline(_ui, Kit.panel_points(r.grow(3), 21), Kit.WHITE, 4.0)
	if it.get("recommended", false):
		var words := "TRY THIS" if row.can_buy else "NEXT"
		var w := Kit.text_size(words, 20, Kit.NUM).x + 24
		var tag := Rect2(r.end.x - w - 14, r.position.y - 27, w, 32) # on the rim: clear of the name and the price at every text size
		_ui.draw_colored_polygon(Kit.bar_points(tag), Kit.WHITE)
		Kit.text(_ui, Vector2(tag.get_center().x + 3, tag.get_center().y + 7), words, 20, Kit.INK, Kit.NUM, 1, 0.0)


func _page_shop() -> void:
	_header("SHOE HQ SHOP", "")
	_tabs(menus.SHOP_TABS, Vector2(720, 96))
	var cash := Kit.money_str(G.money)
	Kit.text(_ui, Vector2(size.x - 120, 132), cash, 60, Kit.WHITE, Kit.NUM, 2)
	Kit.text(_ui, Vector2(size.x - 120, 164), "YOUR CASH", 20, Kit.BLUE, Kit.NUM, 2)
	var gap := 28.0
	var cw := (size.x - 240.0 - 440.0 - gap * 2.0) / 3.0
	var tints: int = menus.tint_rows.size()
	var lines := ceili(float(tints) / menus.GLOW_COLS)
	var ch := minf(272.0, (size.y - (468.0 + 50.0 * lines if tints > 0 else 390.0)) * 0.5)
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
		_card_name(Vector2(x, rr.position.y + 92), str(row.get("desc", row.get("blurb", ""))), cw - 60.0, Color(Kit.WHITE, 0.88), Kit.BODY)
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
		var ink := Kit.BAD.lerp(col, 1.0 - _deny) if menus.sel == i else col
		if row.price >= 0 and row.can_buy:
			var bw := Kit.text_size(status, 26, Kit.NUM).x + 48.0
			var chip := Rect2(rr.end.x - 30 - bw, foot - 34, bw, 46)
			_ui.draw_colored_polygon(Kit.bar_points(chip), Color(Kit.BLUE, 0.26).lerp(Kit.WHITE, on))
			Kit.text(_ui, Vector2(chip.get_center().x + 3, chip.get_center().y + Kit.fs(26) * 0.35), status, 26, Kit.SKY.lerp(Kit.INK, on), Kit.NUM, 1, 0.0)
		else:
			Kit.text(_ui, Vector2(rr.end.x - 34, foot), status, 26, ink, Kit.NUM, 2)
	var below := 206 + 2 * (ch + gap)
	if tints > 0:
		Kit.text(_ui, Vector2(120, below + 34), "YOUR LOOK", 24, Kit.BLUE, Kit.NUM)
		var space := minf(66.0, (size.x - 860.0) / menus.GLOW_COLS)
		for i in tints:
			var at: int = n + i
			var row: Dictionary = menus.items[at].row
			var r := Rect2(140 + Kit.text_size("YOUR LOOK", 24, Kit.NUM).x + (i % menus.GLOW_COLS) * space, below + int(i / menus.GLOW_COLS) * 50.0, space - 10, 42)
			rects[at] = r
			var box := r.grow(5.0 if menus.sel == at else 0.0)
			_ui.draw_colored_polygon(Kit.bar_points(box), row.color if row.unlocked else Color(Color(row.color).darkened(0.72), 0.95))
			if row.suit != row.color:
				# A look of two colours: board below, jacket above.
				var top := Rect2(box.position + Vector2(box.size.y * 0.5 * Kit.SLANT, 0), Vector2(box.size.x, box.size.y * 0.5))
				_ui.draw_colored_polygon(Kit.bar_points(top), row.suit if row.unlocked else Color(Color(row.suit).darkened(0.72), 0.95))
			if not row.unlocked:
				_lock(r.get_center(), 8.0, Color(row.color, 0.85))
			if menus.sel == at:
				Kit.outline(_ui, Kit.bar_points(box.grow(4.0)), Kit.WHITE, 3.0)
			if row.current:
				_ui.draw_polyline(PackedVector2Array([r.get_center() + Vector2(-9, 0), r.get_center() + Vector2(-2, 8), r.get_center() + Vector2(12, -9)]), Color(0.01, 0.03, 0.08), 5.0, true)
		below += 50.0 * (lines - 1)
		Kit.text(_ui, Vector2(120, below + 80), _glow_line(n, tints), 24, Kit.WHITE if menus.sel >= n and menus.sel < n + tints else Kit.DIM, Kit.BODY)
		below += 112.0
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
			var tag := Rect2(r.end.x - w - 34, r.position.y - 24 + (1.0 - _row_in(i)) * 26.0 * Kit.motion, w, 34)
			_ui.draw_colored_polygon(Kit.bar_points(tag), Kit.WHITE)
			Kit.text(_ui, Vector2(tag.get_center().x + 3, tag.get_center().y + 7), "RECOMMENDED", 20, Color(0.0, 0.14, 0.28), Kit.NUM, 1, 0.0)
	var kind: String = menus.items[menus.sel].kind
	_footer([["nav", "MOVE"], ["accept", "BUY" if kind == "upgrade" else ("WEAR" if kind == "tint" else "SELECT")], ["tabs", "UPGRADES / STYLE"]])


## "Landlord: " for a look with a name of its own.
func _look_name(row: Dictionary) -> String:
	return "" if str(row.name).is_empty() or str(row.name).begins_with("Glow ") else str(row.name) + ": "


## What the chosen glow needs, or what the row is for.
func _glow_line(from: int, count: int) -> String:
	if menus.sel < from or menus.sel >= from + count:
		return "The colours of your board and jacket. Street jobs and big moments unlock more."
	var row: Dictionary = menus.items[menus.sel].row
	if row.current:
		return "%sYou are wearing this one." % _look_name(row)
	if row.unlocked:
		return "%sYours. Pick it to wear it." % _look_name(row)
	if not str(row.how).is_empty() and not str(row.how).begins_with("reach"):
		return "%sTo earn it, %s." % [_look_name(row), row.how]
	var rep: Dictionary = menus.reputation()
	return "Unlocks at level %d. You are level %d: street jobs take you up." % [row.index, int(rep.get("level", 0))]


func _page_results() -> void:
	var d: Dictionary = menus.results
	var ok: bool = d.get("success", false)
	Kit.text(_ui, Vector2(120, 150), _result_title(str(d.get("id", "")), ok), 76, Kit.WHITE, Kit.NUM)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(122, 172, maxf(1.0, 620 * Kit.ease_out(_page_t / 0.18)), 8)), Kit.BLUE if ok else Kit.BAD)
	Kit.text(_ui, Vector2(120, 228), str(d.get("title", "")).trim_prefix("Score Attack: ").to_upper(), 34, Kit.SKY, Kit.NUM)
	var id := str(d.get("id", ""))
	if d.has("score"):
		_page_score(d)
		return
	if not ok:
		var why := str(d.get("reason", ""))
		Kit.text(_ui, Vector2(120, 320), "WHAT WENT WRONG", 24, Kit.BAD, Kit.NUM)
		var wy := 374.0
		for l in Kit.wrap(why if not why.is_empty() else "It slipped away this time.", 860, 42, Kit.BOLD):
			Kit.text(_ui, Vector2(120, wy), l, 42, Kit.WHITE, Kit.BOLD)
			wy += 52.0
		var ly := maxf(470.0, wy + 30.0)
		_list(0, Vector2(120, ly), 580, 68, 16, 32)
		_choice_line(Vector2(120, ly + 210.0))
		_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")
		return
	Kit.text(_ui, Vector2(120, 320), "REWARD", 24, Kit.BLUE, Kit.NUM)
	var count := clampf((_page_t - 0.1) / 0.8, 0.0, 1.0)
	Kit.text(_ui, Vector2(120, 430), Kit.money_str(roundi(float(d.get("reward", 0)) * (1.0 - pow(1.0 - count, 3.0)))), 112, Kit.WHITE, Kit.NUM)
	if id.begins_with("job_") or id.begins_with("score:"):
		_list(0, Vector2(120, 520), 580, 68, 16, 32)
		_choice_line(Vector2(120, 730))
		_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")
		return
	_medals(_mission_medals(id, d))
	Kit.text(_ui, Vector2(120, 684), "BEST COMBO THIS RUN", 22, Kit.BLUE, Kit.NUM)
	Kit.text(_ui, Vector2(150 + Kit.text_size("BEST COMBO THIS RUN", 22, Kit.NUM).x, 686), Kit.num_str(int(d.get("combo", 0))), 30, Kit.WHITE, Kit.NUM)
	_list(0, Vector2(120, 728), 580, 68, 16, 32)
	var next: Dictionary = menus.next_mission()
	if not next.is_empty():
		var nx := Kit.text(_ui, Vector2(120, 942), "NEXT UP", 22, Kit.BLUE, Kit.NUM)
		Kit.text(_ui, Vector2(150 + nx, 943), "%s  ·  pays %s" % [next.title, Kit.money_str(int(next.get("reward", 0)))], 26, Kit.WHITE, Kit.BODY)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")


## The three marks of a mission. Missions knows their words and what is won; without it, what this run shows.
func _mission_medals(id: String, d: Dictionary) -> Array:
	var m: Node = menus._missions()
	var words: Array = Array(m.call("medal_labels", id)) if m and m.has_method("medal_labels") else ["CLEARED", "NEVER SLAMMED", "10,000 COMBO"]
	var won: Array = m.call("medals_of", id) if m and m.has_method("medals_of") else [true, not d.get("slammed", false), int(d.get("combo", 0)) >= menus.BIG_COMBO]
	return range(3).map(func(i: int) -> Array: return [words[i], won[i]])


## Bronze, silver and gold as [words, won]; the won ones land one after another.
func _medals(medals: Array) -> void:
	var tones := [Color("c98a5a"), Color("cfd9e6"), Kit.GOLD]
	for i in 3:
		var won: bool = medals[i][1]
		var pop := clampf((_page_t - 0.35 - i * 0.16) / 0.14, 0.0, 1.0)
		var c := Vector2(200 + i * 230.0, 528)
		var s := 130.0
		var box := Rect2(c - Vector2(s, s * 0.85) * 0.5, Vector2(s, s * 0.85))
		_ui.draw_colored_polygon(Kit.diamond_points(box), Kit.GLASS)
		Kit.outline(_ui, Kit.diamond_points(box), Color(1, 1, 1, 0.45), 3.0)
		if won and pop > 0.0:
			var big := box.grow((1.0 - pop) * 40.0)
			_ui.draw_colored_polygon(Kit.diamond_points(big), Color(tones[i], pop))
			Kit.outline(_ui, Kit.diamond_points(big), Color(Kit.WHITE, pop), 3.0)
			_ui.draw_polyline(PackedVector2Array([c + Vector2(-24, -4), c + Vector2(-6, 14), c + Vector2(28, -22)]), Color(0.02, 0.04, 0.09, pop), 10.0, true)
		Kit.text(_ui, c + Vector2(0, 92), medals[i][0], 20, Kit.WHITE if won else Kit.DIM, Kit.NUM, 1)


## Two minutes in one district: the score, the three marks it is measured by, and the best so far.
func _page_score(d: Dictionary) -> void:
	var score := int(d.score)
	var steps: Array = d.steps
	Kit.text(_ui, Vector2(120, 320), "YOUR SCORE", 24, Kit.BLUE, Kit.NUM)
	var count := Kit.ease_out((_page_t - 0.1) / 0.8)
	var w := Kit.digits(_ui, Vector2(120, 430), Kit.num_str(roundi(score * count)), 112, Kit.WHITE)
	if int(d.get("reward", 0)) > 0:
		Kit.text(_ui, Vector2(160 + w, 430), "+" + Kit.money_str(int(d.reward)), 44, Kit.SKY, Kit.NUM)
	_medals(steps.map(func(need: int) -> Array: return [Kit.num_str(need), score >= need]))
	var next := steps.filter(func(need: int) -> bool: return score < need)
	var said := "Every medal is yours." if next.is_empty() else "%s to go for %s." % [Kit.num_str(int(next[0]) - score), ["bronze", "silver", "gold"][3 - next.size()]]
	var x := 120.0 + Kit.text(_ui, Vector2(120, 684), "BEST HERE", 22, Kit.BLUE, Kit.NUM) + 24.0
	x += Kit.text(_ui, Vector2(x, 686), Kit.num_str(maxi(score, int(d.get("best", 0)))), 30, Kit.WHITE, Kit.NUM) + 40.0
	Kit.text(_ui, Vector2(x, 685), said, 26, Kit.WHITE, Kit.BODY)
	_list(0, Vector2(120, 728), 580, 68, 16, 32)
	_choice_line(Vector2(120, 938))
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "CONTINUE")


## What the chosen button does, in a sentence.
func _choice_line(at: Vector2, align: int = 0) -> void:
	Kit.text(_ui, at, str(menus.ABOUT.get(menus.selected_id(), "")), 26, Color(Kit.DIM, _row_in(1)), Kit.BODY, align)


func _result_title(id: String, ok: bool) -> String:
	if id.begins_with("job_"):
		return "JOB DONE" if ok else "JOB FAILED"
	if id.begins_with("score:"):
		return "SCORE ATTACK DONE" if ok else "SCORE ATTACK OVER"
	return "MISSION COMPLETE" if ok else "MISSION FAILED"


func _page_down() -> void:
	var cx := size.x * 0.5
	var k := 1.0 + 0.4 * Kit.motion * (1.0 - Kit.ease_out(_page_t / 0.16))
	Kit.xform(_ui, Vector2(cx, size.y * 0.36), 0.0, Vector2.ONE * k)
	Kit.text(_ui, Vector2(0, 50), "SLAMMED", 180, Kit.WHITE, Kit.NUM, 1)
	Kit.xform(_ui)
	_ui.draw_colored_polygon(Kit.bar_points(Rect2(cx - 320, size.y * 0.36 + 90, 640, 10)), Kit.BLUE)
	Kit.text(_ui, Vector2(cx, size.y * 0.36 + 156), _down_line(), 32, Kit.WHITE, Kit.BODY, 1)
	_list(0, Vector2(cx - 280, size.y * 0.62), 560, 70, 18, 34)
	_choice_line(Vector2(cx, size.y * 0.62 + 206.0), 1)
	_footer([["nav", "MOVE"], ["accept", "SELECT"]], "GET UP", cx, 1)


func _down_line() -> String:
	var out: String = "Dropped by %s." % menus.down_cause if menus.down_cause != "" else "You took too many hits."
	if menus.down_bill > 0:
		out += "  Hospital bill -%s." % Kit.money_str(menus.down_bill)
	return out
