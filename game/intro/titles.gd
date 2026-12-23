extends Control
## Everything flat on top of the film: bars, spoken lines, the place caption, the skip hint and the wordmark.

const Kit := preload("res://ui/ui_kit.gd")
const LOGO: Texture2D = preload("res://assets/tex/ui/logo.png")
const BAR := 0.112 ## share of the height, top and bottom: about 2.35 to 1
const INK := Color(0.004, 0.01, 0.028)
const LEAVE := 0.35 ## seconds the wordmark stays under the menus while theirs comes up
const TAKE_OVER := 18.0 ## how fast the title page brings its own shade in (ui/menu_view.gd: _ease)

var bars := 0.0
var hint := 0.0
var big := 1.0 ## how much larger than the player's own size the words are set
var flare := 0.0 ## 0..1: the light of the diamond over the whole picture; with reduced flashes it dips to dark instead
var slam := 0.0 ## how much larger each word of the title comes in, 0: it is simply there
var _who := ""
var _words := ""
var _say_t := 0.0
var _say_for := 0.0
var _place := ""
var _place_t := -1.0
var _place_for := 0.0
var _mark_t := -1.0 ## seconds since the wordmark was called for
var _parts := PackedStringArray()
var _part_at: Array = []
var _first := 0.0
var _second := 0.0
var _leaving := -1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## `words` may be cut with "|": each part comes up at its own second in `at`, so nobody reads a joke before it is told.
func say(who: String, words: String, seconds: float, at: Array = []) -> void:
	_who = who
	_parts = words.split("|")
	_part_at = at
	_words = _parts[0]
	_say_t = 0.0
	_say_for = seconds


## A jump in time: whatever was on the screen is not any more.
func clear() -> void:
	_words = ""
	_place = ""
	_place_t = -1.0
	_mark_t = -1.0


func caption(words: String, after: float, seconds: float) -> void:
	_place = words
	_place_t = -after
	_place_for = seconds


## SHOEMONEY after `first` seconds, NEON GRIND after `second`.
func wordmark(first: float, second: float) -> void:
	_mark_t = 0.0
	_first = first
	_second = second


## The menus are up: stay under them until their own page has fully arrived, then go.
func leave() -> void:
	_leaving = 0.0
	_words = ""
	hint = 0.0


## Is the whole title lit?
func lit() -> bool:
	return _mark_t > _second + 0.2


func _process(delta: float) -> void:
	if _leaving < 0.0:
		return
	_leaving += delta
	queue_redraw()
	if _leaving >= LEAVE:
		queue_free()


func advance(dt: float) -> void:
	_say_t += dt
	if _place != "":
		_place_t += dt
	if _mark_t > -0.5:
		_mark_t += dt
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if flare > 0.0:
		draw_rect(Rect2(0, 0, w, h), Color(INK, 0.95 * flare) if G.settings.get("reduce_flash", false) else Color(0.62, 0.86, 1.0, 0.92 * flare))
	if _mark_t > -0.5:
		_wordmark(w, h)
	if bars > 0.0:
		var b := h * BAR * bars
		draw_rect(Rect2(0, 0, w, b), Color.BLACK)
		draw_rect(Rect2(0, h - b, w, b), Color.BLACK)
	if _place != "" and _place_t > 0.0 and _place_t < _place_for:
		var a := minf(_place_t / 0.5, (_place_for - _place_t) / 0.5)
		var n := int(_place.length() * clampf(_place_t / 0.8, 0.0, 1.0))
		Kit.text(self, Vector2(96, h * (1.0 - BAR) - 104), _place.left(n), 40, Color(Kit.WHITE, clampf(a, 0.0, 1.0)), Kit.NUM)
	for i in _part_at.size():
		if _words != "" and _say_t >= float(_part_at[i]) and i + 1 < _parts.size():
			_words = _parts[i + 1]
	if _words != "" and _say_t < _say_for and G.settings.get("subtitles", true):
		_speech(w, h)
	if hint > 0.0:
		var a := minf(1.0, hint / 0.4)
		Kit.text(self, Vector2(w - 60, 62), "PRESS AGAIN TO SKIP", 26, Color(Kit.WHITE, 0.9 * a), Kit.NUM, 2)


func _speech(w: float, h: float) -> void:
	var fs := int([32, 40, 48][clampi(int(G.settings.get("subtitle_size", 0)), 0, 2)] * big)
	var back: float = [0.55, 0.96, 0.0][clampi(int(G.settings.get("subtitle_back", 0)), 0, 2)]
	var a := clampf(minf(_say_t / 0.12, (_say_for - _say_t) / 0.2), 0.0, 1.0)
	var lines := Kit.wrap(_words, w * 0.8, fs, Kit.BODY)
	var step := Kit.fs(fs) * 1.24
	var y := h * (1.0 - BAR) - 24.0 - step * (lines.size() - 1)
	var col := Kit.faction_color(_who)
	for l in lines:
		var tw := Kit.text_size(l, fs, Kit.BODY).x
		if back > 0.0:
			draw_colored_polygon(Kit.panel_points(Rect2(w * 0.5 - tw * 0.5 - 24, y - step * 0.84, tw + 48, step * 1.12), 10), Color(0.0, 0.008, 0.02, back * a))
		Kit.text(self, Vector2(w * 0.5, y), l, fs, Color(Kit.WHITE if _who == "SHOEMONEY" else col.lerp(Kit.WHITE, 0.35), a), Kit.BODY, 1)
		y += step


## The same drawing, in the same place, as the title page (ui/menu_view.gd: _page_press, _wordmark), so the menus take over unseen.
func _wordmark(w: float, h: float) -> void:
	var shade := smoothstep(_first - 0.6, _first + 0.2, _mark_t)
	_gradient(0.0, w * 0.3, _rest(0.92) * shade, _rest(0.62) * shade)
	_gradient(w * 0.3, w * 0.62, _rest(0.62) * shade, 0.0)
	draw_rect(Rect2(0, h - 90, w, 90), Color(0, 0.008, 0.025, _rest(0.41) * shade))
	var x := 120.0
	var y := h * 0.5 - 300.0
	var fs := 98
	var one := _strike(_mark_t - _first)
	var two := _strike(_mark_t - _second)
	if one > 0.0:
		_blow(_mark_t - _first, Vector2(x + 90.0, y + 190.0))
		draw_texture_rect(LOGO, Rect2(x, y, 190, 190), false, Color(one, one, one, minf(1.0, one * 2.0)))
		Kit.text(self, Vector2(x, y + 190 + fs), "SHOEMONEY", fs, Color(Kit.WHITE, one), Kit.WORDMARK)
		draw_set_transform(Vector2.ZERO)
	if two > 0.0:
		var by := y + 190 + fs * 1.98
		var tw := Kit.text_size("SHOEMONEY", fs, Kit.WORDMARK).x
		var small := int(fs * tw / Kit.text_size("NEON GRIND", fs, Kit.WORDMARK).x)
		_blow(_mark_t - _second, Vector2(x + 90.0, by - 40.0))
		Kit.text(self, Vector2(x, by), "NEON GRIND", small, Color(Kit.BLUE, two), Kit.WORDMARK)
		draw_colored_polygon(Kit.bar_points(Rect2(x + 2, by + 22, tw * clampf((_mark_t - _second) / 0.35, 0.02, 1.0), 6)), Color(Kit.BLUE, two))
		draw_set_transform(Vector2.ZERO)


## `since` seconds ago a word hit the picture at `middle`: it comes from nearer by.
func _blow(since: float, middle: Vector2) -> void:
	var k := 1.0 + slam * exp(-since * 14.0) if slam > 0.0 and since < 0.6 else 1.0
	draw_set_transform(middle * (1.0 - k), 0.0, Vector2(k, k))


## What is left to darken while the title page brings the same shade in over this one, so the two always add up to `a`.
func _rest(a: float) -> float:
	if _leaving < 0.0:
		return a
	var theirs := a * (1.0 - exp(-TAKE_OVER * _leaving))
	return (a - theirs) / (1.0 - theirs)


## A neon tube catching: twice it does not, then it does.
func _strike(t: float) -> float:
	if t < 0.0:
		return 0.0
	if G.settings.get("reduce_flash", false):
		return clampf(t / 0.3, 0.0, 1.0)
	return 0.75 if t < 0.04 else (0.12 if t < 0.1 else (0.9 if t < 0.13 else (0.3 if t < 0.18 else 1.0)))


func _gradient(x0: float, x1: float, a0: float, a1: float) -> void:
	draw_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, size.y), Vector2(x0, size.y)]), PackedColorArray([Color(INK, a0), Color(INK, a1), Color(INK, a1), Color(INK, a0)]))
