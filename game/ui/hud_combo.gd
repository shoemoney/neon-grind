extends Control
## Bottom centre combo readout: trick names snap in, points x multiplier punch, bank slams, loss shatters.

const Kit := preload("res://ui/ui_kit.gd")
const SEP := " + "
const MAX_W := 1000.0
const TRICK_SIZE := 30
const BANK_TIME := 1.1
const SHATTER_TIME := 0.9
const SPECIAL := Color("ffe9a8") ## gold-white, special tricks only
const SPECIAL_NAMES: PackedStringArray = ["Diamond Drop", "Payday"]
const REPEAT_DECAY := 0.75 ## mirrors Tricks.REPEAT_DECAY
const TAG_SIZE := 20

var tricks: PackedStringArray = []
var entries: Array = [] ## Tricks.entries for the live line, when the skater provides them
var points := 0
var mult := 1
var mode := "idle" ## idle | live | bank | shatter
var banked_total := 0
var lost_text := ""
var width := 0.0 ## of the trick line as last drawn
var shift := 0.0 ## the HUD slides the block sideways when the skater stands on it
signal bank_arrived

var _t := 0.0
var _snap := 1.0
var _in := 1.0 ## the whole block rising into place
var _punch := 0.0
var _mult_punch := 0.0
var _shards: Array[Dictionary] = []


func set_combo(line: String, p: int, m: int, paid: Array = []) -> void:
	entries = paid.duplicate(true)
	var next := line.split(SEP, false)
	if next.size() > tricks.size() or mode != "live":
		_snap = 0.0
		_punch = Kit.motion
	if mode != "live":
		_in = 0.0
	if m > mult:
		_mult_punch = Kit.motion
	tricks = next
	points = p
	mult = m
	mode = "live"
	queue_redraw()


func bank(total: int) -> void:
	banked_total = total
	mode = "bank"
	_t = 0.0
	queue_redraw()


func lose() -> void:
	if mode != "live":
		return
	mode = "shatter"
	_t = 0.0
	_shards.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	lost_text = "%s × %d" % [Kit.num_str(points), mult]
	_shatter_string(SEP.join(tricks.slice(maxi(0, tricks.size() - 5))), TRICK_SIZE, _base().y, rng)
	queue_redraw()


func _shatter_string(s: String, fs: int, y: float, rng: RandomNumberGenerator) -> void:
	var x := _base().x - Kit.text_size(s, fs, Kit.NUM).x * 0.5
	for ch in s:
		var w := Kit.text_size(ch, fs, Kit.NUM).x
		if ch != " ":
			_shards.append({"c": ch, "p": Vector2(x, y), "v": Vector2(rng.randf_range(-260, 260), rng.randf_range(40, 220)), "r": 0.0, "w": rng.randf_range(-7, 7), "s": fs})
		x += w


func tick(delta: float) -> void:
	if mode == "idle":
		return
	_t += delta
	_snap = minf(1.0, _snap + delta * 8.0)
	_in = minf(1.0, _in + delta * 8.0)
	_punch = maxf(0.0, _punch - delta * 6.0)
	_mult_punch = maxf(0.0, _mult_punch - delta * 4.0)
	if mode == "shatter":
		for s in _shards:
			if _t < 0.3:
				break
			s.v += Vector2(0, 600) * delta
			s.p += s.v * delta
			s.r += s.w * delta
		if _t > SHATTER_TIME:
			_reset()
	elif mode == "bank" and _t > BANK_TIME:
		bank_arrived.emit()
		_reset()
	queue_redraw()


func _reset() -> void:
	mode = "idle"
	tricks = []
	points = 0
	mult = 1
	_shards.clear()
	queue_redraw()


func _base() -> Vector2:
	return Vector2(size.x * 0.5 + shift, size.y - 34.0)


## Height the block takes from the bottom edge, for whatever sits above it.
func height() -> float:
	return 0.0 if mode == "idle" else 176.0


## Each trick with its repeat factor, as Tricks pays it: {name, factor, special}.
func segments() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if entries.size() == tricks.size():
		for i in tricks.size():
			var e: Dictionary = entries[i]
			out.append({"name": tricks[i], "factor": float(e.get("decay", 1.0)), "special": bool(e.get("special", false))})
		return out
	var seen := {}
	for t in tricks:
		var key := t
		var space := t.find(" ")
		if space > 0 and t.left(space).is_valid_int():
			key = t.substr(space + 1)
		var n: int = seen.get(key, 0)
		seen[key] = n + 1
		var special := false
		for s in SPECIAL_NAMES:
			special = special or t.contains(s)
		out.append({"name": t, "factor": pow(REPEAT_DECAY, n), "special": special})
	return out


func _big_size() -> int:
	return int(clampf(66.0 + sqrt(float(points * mult)) * 0.13, 66.0, 96.0))


func _tag(seg: Dictionary) -> String:
	return "" if seg.factor >= 1.0 else "%d%%" % roundi(seg.factor * 100.0)


func _seg_width(seg: Dictionary) -> float:
	var w := Kit.text_size(seg.name, TRICK_SIZE, Kit.NUM).x
	var tag := _tag(seg)
	if not tag.is_empty():
		w += Kit.text_size(tag, TAG_SIZE, Kit.NUM).x + 5.0
	return w


func _draw() -> void:
	var base := _base()
	match mode:
		"live": _draw_live(base)
		"bank": _draw_bank(base)
		"shatter": _draw_lost(base)


## The points that just went, split by a red-white crack on a dark slab so it reads on any backdrop.
func _draw_lost(base: Vector2) -> void:
	modulate.a = 1.0
	var fade := clampf((SHATTER_TIME - _t) / 0.2, 0.0, 1.0)
	for s in _shards:
		draw_set_transform(s.p, s.r)
		Kit.text(self, Vector2.ZERO, s.c, s.s, Color(Kit.WHITE, fade * clampf((_t - 0.3) / 0.1, 0.0, 1.0)), Kit.NUM)
	draw_set_transform(Vector2.ZERO)
	var c := base + Vector2(0, -50)
	var shake := Vector2(sin(_t * 95.0), cos(_t * 71.0)) * 7.0 * Kit.motion * maxf(0.0, 1.0 - _t / 0.3)
	var w := maxf(330.0, Kit.text_size(lost_text, 62, Kit.NUM).x + 90.0) * 0.7
	var plate := Rect2(c.x - w * 0.5 + shake.x, c.y - 40 + shake.y, w, 80)
	draw_colored_polygon(Kit.panel_points(plate.grow(4), 17), Color(Kit.BAD, fade))
	draw_colored_polygon(Kit.panel_points(plate, 14), Color(0.07, 0.0, 0.02, 0.95 * fade))
	var reach := clampf(_t / 0.1, 0.0, 1.0)
	var crack := PackedVector2Array()
	var steps := 9
	for i in int(steps * reach) + 1:
		var x := plate.position.x - 11 + (plate.size.x + 22) * i / steps
		crack.append(Vector2(x, c.y - 8 + shake.y + (-10.0 if i % 2 == 0 else 8.0) + (i - steps * 0.5) * 1.4))
	if crack.size() > 1:
		draw_polyline(crack, Color(Kit.BAD, fade), 7.0, true)
		draw_polyline(crack, Color(1, 1, 1, fade), 2.5, true)
	Kit.text(self, c + shake + Vector2(0, 5), lost_text, 44, Color(Kit.WHITE, fade), Kit.NUM, 1, 1.0)
	Kit.text(self, c + shake + Vector2(0, 31), "COMBO LOST", 22, Color(Kit.BAD.lightened(0.25), fade), Kit.NUM, 1, 1.0)
	if _t < 0.12 and Kit.flash >= 1.0:
		draw_colored_polygon(Kit.panel_points(plate.grow(10), 20), Color(1.0, 0.25, 0.3, 0.6 * (1.0 - _t / 0.12)))


func _draw_live(base: Vector2) -> void:
	if tricks.is_empty():
		return
	var segs := segments()
	var sep_w := Kit.text_size(SEP, TRICK_SIZE, Kit.NUM).x
	# Newest tricks that fit, with a leading ellipsis when older ones drop off.
	var first := segs.size() - 1
	var w := _seg_width(segs[first])
	while first > 0 and w + sep_w + _seg_width(segs[first - 1]) <= MAX_W - minf(shift, 300.0) * 1.3:
		first -= 1
		w += sep_w + _seg_width(segs[first])
	var lead := "… + " if first > 0 else ""
	w += Kit.text_size(lead, TRICK_SIZE, Kit.NUM).x
	var rise := Kit.ease_out(_in)
	base.y += (1.0 - rise) * 26.0 * Kit.motion
	modulate.a = 0.4 + 0.6 * rise
	width = w + 60.0
	var strip := Rect2(base.x - w * 0.5 - 30, base.y - 34, w + 60, 47)
	draw_colored_polygon(Kit.bar_points(strip), Color(Kit.GLASS, 0.72))
	draw_line(Vector2(strip.position.x, strip.end.y), Vector2(strip.end.x, strip.end.y), Kit.BLUE, 3.0)
	var x := base.x - w * 0.5
	x += Kit.text(self, Vector2(x, base.y), lead, TRICK_SIZE, Kit.DIM, Kit.NUM)
	for i in range(first, segs.size()):
		var seg := segs[i]
		var newest := i == segs.size() - 1
		var col := SPECIAL if seg.special else (Kit.BLUE if newest else Kit.WHITE)
		var tag := _tag(seg)
		if not tag.is_empty():
			col = Color(col, 0.5)
		var nw := Kit.text_size(seg.name, TRICK_SIZE, Kit.NUM).x
		var k := 1.0 - _snap if newest else 0.0
		if k > 0.0:
			k *= k * Kit.motion
			draw_set_transform(Vector2(x + k * 40.0, base.y - 10), 0.0, Vector2.ONE * (1.0 + k * 0.5))
			Kit.text(self, Vector2(0, 10), seg.name, TRICK_SIZE, col, Kit.NUM)
			draw_set_transform(Vector2.ZERO)
		else:
			Kit.text(self, Vector2(x, base.y), seg.name, TRICK_SIZE, col, Kit.NUM)
		x += nw
		if not tag.is_empty():
			x += 5.0 + Kit.text(self, Vector2(x + 5.0, base.y - 12), tag, TAG_SIZE, Kit.DIM, Kit.NUM)
		if not newest:
			x += Kit.text(self, Vector2(x, base.y), SEP, TRICK_SIZE, Kit.DIM, Kit.NUM)
	var fs := _big_size()
	var pts := Kit.num_str(points)
	var times := "× %d" % mult
	var pw := Kit.digits(null, Vector2.ZERO, pts, fs)
	var tw := Kit.text_size(times, fs, Kit.NUM).x
	var gap := fs * 0.28
	var left := base.x - (pw + gap + tw) * 0.5
	var cy := base.y - 52 - fs * 0.3
	# A soft slab keeps the score readable over a lit floor.
	draw_colored_polygon(Kit.bar_points(Rect2(left - 34, cy - fs * 0.42, pw + gap + tw + 58, fs * 0.84)), Color(0.0, 0.01, 0.03, 0.34))
	draw_set_transform(Vector2(left + pw, cy), 0.0, Vector2.ONE * (1.0 + _punch * 0.16))
	Kit.digits(self, Vector2(-pw, fs * 0.36), pts, fs)
	draw_set_transform(Vector2(left + pw + gap, cy), 0.0, Vector2.ONE * (1.0 + _mult_punch * 0.32))
	Kit.text(self, Vector2(0, fs * 0.36), times, fs, Kit.BLUE.lerp(Kit.WHITE, _mult_punch), Kit.NUM)
	draw_set_transform(Vector2.ZERO)


func _draw_bank(base: Vector2) -> void:
	modulate.a = 1.0
	var slam := clampf(_t / 0.14, 0.0, 1.0)
	# Leaves where it stands: a flying number crosses the people on screen.
	var out := clampf((_t - BANK_TIME + 0.18) / 0.18, 0.0, 1.0)
	modulate.a = 1.0 - out
	var start := base + Vector2(0, -62)
	var p := start + Vector2(0, out * 18.0 * Kit.motion)
	var k := lerpf(1.0 + 0.3 * Kit.motion, 1.0, Kit.ease_out(slam))
	var s := Kit.num_str(banked_total)
	draw_set_transform(p, 0.0, Vector2.ONE * k)
	Kit.text(self, Vector2(0, 24), s, 84, Kit.WHITE, Kit.NUM, 1)
	draw_set_transform(Vector2.ZERO)
	if slam >= 1.0:
		var w := Kit.text_size(s, 84, Kit.NUM).x * 0.5 + 40
		var spread := clampf((_t - 0.18) / 0.3, 0.0, 1.0)
		for side: float in [-1.0, 1.0]:
			var x := base.x + side * (w + spread * 50.0)
			draw_colored_polygon(Kit.bar_points(Rect2(x - 40, start.y - 4, 80, 10)), Color(Kit.BLUE, 1.0 - spread * 0.5))
		Kit.text(self, base + Vector2(0, 10), "BANKED", 28, Kit.BLUE, Kit.NUM, 1)
