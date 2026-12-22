extends Control
## Bottom centre combo readout: trick names snap in, points x multiplier punch, bank flies to the money, loss shatters.

const Kit := preload("res://ui/ui_kit.gd")
const SEP := " + "
const MAX_W := 1060.0
const TRICK_SIZE := 30
const BANK_TIME := 1.15

var tricks: PackedStringArray = []
var points := 0
var mult := 1
var mode := "idle" ## idle | live | bank | shatter
var banked_total := 0
var bank_target := Vector2.ZERO ## set by the HUD: the money counter, in this control's space
signal bank_arrived

var _t := 0.0
var _snap := 1.0
var _punch := 0.0
var _shards: Array[Dictionary] = []


func set_combo(line: String, p: int, m: int) -> void:
	var next := line.split(SEP, false)
	if next.size() > tricks.size() or mode != "live":
		_snap = 0.0
	if p != points or m != mult:
		_punch = 1.0 if m != mult else maxf(_punch, 0.45)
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
	var big := "%s × %d" % [Kit.num_str(points), mult]
	_shatter_string(big, _big_size(), _base().y - 52.0, rng)
	_shatter_string(_fitted(), TRICK_SIZE, _base().y, rng)
	queue_redraw()


func _shatter_string(s: String, fs: int, y: float, rng: RandomNumberGenerator) -> void:
	var x := _base().x - Kit.text_size(s, fs, Kit.NUM).x * 0.5
	for ch in s:
		var w := Kit.text_size(ch, fs, Kit.NUM).x
		if ch != " ":
			_shards.append({"c": ch, "p": Vector2(x, y), "v": Vector2(rng.randf_range(-260, 260), rng.randf_range(-380, -60)), "r": 0.0, "w": rng.randf_range(-7, 7), "s": fs})
		x += w


func tick(delta: float) -> void:
	if mode == "idle":
		return
	_t += delta
	_snap = minf(1.0, _snap + delta * 7.0)
	_punch = maxf(0.0, _punch - delta * 4.0)
	if mode == "shatter":
		for s in _shards:
			s.v += Vector2(0, 1500) * delta
			s.p += s.v * delta
			s.r += s.w * delta
		if _t > 0.8:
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
	return Vector2(size.x * 0.5, size.y - 40.0)


func _big_size() -> int:
	return int(clampf(56.0 + sqrt(float(points * mult)) * 0.22, 56.0, 92.0))


## Newest tricks that fit the width, with a leading ellipsis when older ones drop off.
func _fitted() -> String:
	var first := 0
	var s := SEP.join(tricks)
	while first < tricks.size() - 1 and Kit.text_size(s, TRICK_SIZE, Kit.NUM).x > MAX_W:
		first += 1
		s = "… + " + SEP.join(tricks.slice(first))
	return s


func _draw() -> void:
	var base := _base()
	match mode:
		"live": _draw_live(base)
		"bank": _draw_bank(base)
		"shatter":
			var a := clampf(1.0 - (_t - 0.3) / 0.5, 0.0, 1.0)
			for s in _shards:
				draw_set_transform(s.p, s.r)
				Kit.text(self, Vector2.ZERO, s.c, s.s, Color(Kit.WHITE.lerp(Kit.BLUE, minf(1.0, _t * 2.0)), a), Kit.NUM)
			draw_set_transform(Vector2.ZERO)
			Kit.text(self, base + Vector2(0, -108.0 - _t * 16.0), "COMBO LOST", 34, Color(Kit.WHITE, a), Kit.NUM, 1)


func _draw_live(base: Vector2) -> void:
	if tricks.is_empty():
		return
	var line := _fitted()
	var w := Kit.text_size(line, TRICK_SIZE, Kit.NUM).x
	var strip := Rect2(base.x - w * 0.5 - 34, base.y - 34, w + 68, 46)
	draw_colored_polygon(Kit.bar_points(strip), Kit.GLASS_SOFT)
	draw_line(Vector2(strip.position.x, strip.end.y), Vector2(strip.end.x, strip.end.y), Color(Kit.BLUE, 0.9), 2.0)
	var last := tricks[tricks.size() - 1]
	var head := line.left(line.length() - last.length())
	var x := base.x - w * 0.5
	x += Kit.text(self, Vector2(x, base.y), head, TRICK_SIZE, Kit.WHITE, Kit.NUM)
	var k := 1.0 - _snap
	var lw := Kit.text_size(last, TRICK_SIZE, Kit.NUM).x
	draw_set_transform(Vector2(x + lw * 0.5 + k * 60.0, base.y - 10), 0.0, Vector2.ONE * (1.0 + k * 0.6))
	Kit.text(self, Vector2(-lw * 0.5, 10), last, TRICK_SIZE, Kit.BLUE.lerp(Kit.WHITE, k), Kit.NUM)
	draw_set_transform(Vector2.ZERO)
	var fs := _big_size()
	var pts := Kit.num_str(points)
	var times := " × %d" % mult
	var pw := Kit.text_size(pts, fs, Kit.NUM).x
	var tw := Kit.text_size(times, fs, Kit.NUM).x
	var scale_k := 1.0 + _punch * 0.22
	draw_set_transform(Vector2(base.x, base.y - 56 - fs * 0.3), 0.0, Vector2.ONE * scale_k)
	Kit.text(self, Vector2(-(pw + tw) * 0.5, fs * 0.3), pts, fs, Kit.WHITE, Kit.NUM)
	Kit.text(self, Vector2(-(pw + tw) * 0.5 + pw, fs * 0.3), times, fs, Kit.BLUE, Kit.NUM)
	draw_set_transform(Vector2.ZERO)


func _draw_bank(base: Vector2) -> void:
	var slam := clampf(_t / 0.18, 0.0, 1.0)
	var fly := clampf((_t - 0.7) / (BANK_TIME - 0.7), 0.0, 1.0)
	fly = fly * fly
	var start := base + Vector2(0, -60)
	var p := start.lerp(bank_target, fly)
	var k := lerpf(2.1, 1.0, slam * slam) * lerpf(1.0, 0.3, fly)
	var s := Kit.num_str(banked_total)
	draw_set_transform(p, 0.0, Vector2.ONE * k)
	Kit.text(self, Vector2(0, 30), s, 96, Color(Kit.WHITE, slam), Kit.NUM, 1)
	draw_set_transform(Vector2.ZERO)
	if fly <= 0.0 and slam >= 1.0:
		var w := Kit.text_size(s, 96, Kit.NUM).x * 0.5 + 40
		var spread := clampf((_t - 0.18) / 0.3, 0.0, 1.0)
		for side: float in [-1.0, 1.0]:
			var x := base.x + side * (w + spread * 50.0)
			draw_colored_polygon(Kit.bar_points(Rect2(x - 40, start.y - 4, 80, 10)), Color(Kit.BLUE, 1.0 - spread * 0.5))
		Kit.text(self, base + Vector2(0, 18), "BANKED", 28, Kit.BLUE, Kit.NUM, 1)
