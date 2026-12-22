extends Control
## Combo readout, always in the same place at the lower right, clear of the skater: trick names snap in, points x multiplier punch, bank slams, loss shatters.
## The newest three tricks are large; under them, small, everything the line held before, so a line of twelve can be read whole.

const Kit := preload("res://ui/ui_kit.gd")
const SEP := " + "
const SLOT_W := 720.0
const SHOWN := 3 ## newest tricks spelled out; the rest is a count
const TRICK_SIZE := 38
const TRICK_MIN := 30 ## three tricks at this size beat two larger ones
const BANK_TIME := 1.1
const SHATTER_TIME := 0.9
const CHEER_TIME := 1.7
const TAG_TIME := 1.4 ## what a repeat still pays is news for this long
const SPECIAL := Color("ffe9a8") ## gold-white, special tricks only
const SPECIAL_NAMES: PackedStringArray = ["Diamond Drop", "Payday"]
const REPEAT_DECAY := 0.75 ## mirrors Tricks.REPEAT_DECAY
const TAG_SIZE := 24
const CHEER_INK := Color("ffe2b0") ## warm, the only word on the HUD that is
const PAST_SIZE := 24 ## 16 px on a 720p screen
const PAST_ROWS := 2
const PAST_SEP := "  ·  "

var tricks: PackedStringArray = []
var entries: Array = [] ## Tricks.entries for the live line, when the skater provides them
var points := 0
var mult := 1
var mode := "idle" ## idle | live | bank | shatter | cheer
var cheer_word := ""
var cheer_line := ""
var banked_total := 0
var lost_text := ""
var bounds := Rect2() ## what was last drawn
var fight := false ## in a fight only the newest three are spelled out, the rest is a count
var _past_a := 1.0
var _tag_t := 0.0
var _past: Dictionary = {} ## past_rows() of the live line, kept until it changes
var _past_key := ""
signal bank_arrived

var _t := 0.0
var _snap := 1.0
var _in := 1.0 ## the whole block rising into place
var _punch := 0.0
var _mult_punch := 0.0


func set_combo(line: String, p: int, m: int, paid: Array = []) -> void:
	entries = paid.duplicate(true)
	var next := line.split(SEP, false)
	if next.size() > tricks.size() or mode != "live":
		_snap = 0.0
		_tag_t = 0.0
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
	lost_text = "%s × %d" % [Kit.num_str(points), mult]
	queue_redraw()


## A word for a first time. A running line keeps the place.
func cheer(word: String, line: String) -> void:
	if mode in ["live", "bank"]:
		return
	cheer_word = word
	cheer_line = line
	mode = "cheer"
	_t = 0.0
	queue_redraw()


func tick(delta: float) -> void:
	if mode == "idle":
		return
	_t += delta
	_tag_t += delta
	_past_a = move_toward(_past_a, 0.0 if fight else 1.0, delta * 6.0)
	_snap = minf(1.0, _snap + delta * 8.0)
	_in = minf(1.0, _in + delta * 8.0)
	_punch = maxf(0.0, _punch - delta * 6.0)
	_mult_punch = maxf(0.0, _mult_punch - delta * 4.0)
	if mode == "shatter":
		if _t > SHATTER_TIME:
			_reset()
	elif mode == "cheer":
		if _t > CHEER_TIME:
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
	bounds = Rect2()
	queue_redraw()


func _past_step() -> float:
	return Kit.fs(PAST_SIZE) + 8.0


## Baseline of the newest tricks. The room for older ones is always kept free under it, so nothing jumps when they come.
func _base() -> Vector2:
	return Vector2(size.x - 36.0 - SLOT_W * 0.5, size.y - 44.0 - PAST_ROWS * _past_step())


## Height above the bottom edge that belongs to the combo.
func band() -> float:
	return 224.0 + PAST_ROWS * _past_step()


## The corner that belongs to the score, whether one is up or not. Nothing else on the HUD may enter it.
func zone() -> Rect2:
	return Rect2(size.x - 36.0 - SLOT_W, size.y - band(), 36.0 + SLOT_W, band())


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


## Neighbours with the same name read as one: "Bowled Over ×3". The fight code numbers its own ("Rampage x3" is the third one), so there the highest stands.
## `times` is what is shown, `n` how many entries of the line it stands for.
func _grouped() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for seg in segments():
		var cut := str(seg.name).rfind(" x")
		var count := str(seg.name).substr(cut + 2) if cut > 0 else ""
		seg["times"] = int(count) if count.is_valid_int() else 1
		seg["n"] = 1
		seg["tier"] = count.is_valid_int()
		if count.is_valid_int():
			seg.name = str(seg.name).left(cut)
		if not out.is_empty() and out[-1].name == seg.name:
			out[-1].times = maxi(out[-1].times, seg.times) if seg.tier else out[-1].times + 1
			out[-1].n += 1
			out[-1].factor = seg.factor
			continue
		out.append(seg)
	return out


func _big_size() -> int:
	return 66 + 10 * int(minf(sqrt(float(points * mult)) * 0.013, 3.0)) # four sizes: the digits of each new one are drawn afresh, mid-fight


func _label(seg: Dictionary) -> String:
	return str(seg.name) if seg.times == 1 else "%s ×%d" % [seg.name, seg.times]


## Lays out the newest tricks that fit: {segs, hidden, size, width}. `hidden` counts the ones left for past_rows().
func trick_line() -> Dictionary:
	var room := SLOT_W - 60.0
	var all := _grouped()
	var count := mini(SHOWN, all.size())
	var fs := TRICK_SIZE
	while true:
		var segs := all.slice(all.size() - count)
		var hidden := tricks.size()
		for s: Dictionary in segs:
			hidden -= int(s.n)
		var w := 0.0
		for i in segs.size():
			w += Kit.text_size(_label(segs[i]), fs, Kit.NUM).x + (Kit.text_size(SEP, fs, Kit.NUM).x if i > 0 else 0.0)
		var decay := _decay(all[-1])
		var tag := 0.0
		if not decay.is_empty():
			tag = Kit.text_size(decay, TAG_SIZE, Kit.NUM).x + 36.0
			w += tag
		if w <= room or (count == 1 and fs <= 22):
			return {"segs": segs, "hidden": hidden, "size": fs, "width": w, "tag": tag}
		if fs > TRICK_MIN or count == 1:
			fs -= 2
		else:
			count -= 1
			fs = TRICK_SIZE
	return {}


## Everything before the newest tricks, oldest first, same moves counted together: {rows: [[label..]..], hidden, size}.
## Only a line too long for the room drops its oldest moves, and says how many.
func past_rows(spelled: int) -> Dictionary:
	var out := _past_fit(spelled, PAST_SIZE)
	# At the larger text sizes a little smaller beats leaving a move out.
	return _past_fit(spelled, roundi(PAST_SIZE / Kit.text_k)) if int(out.hidden) > 0 and Kit.text_k > 1.0 else out


func _past_fit(spelled: int, fs: int) -> Dictionary:
	var names: PackedStringArray = []
	var times: Dictionary = {}
	var all := _grouped()
	for seg: Dictionary in all.slice(0, all.size() - spelled):
		if not times.has(seg.name):
			names.append(seg.name)
		var had: int = times.get(seg.name, 0)
		times[seg.name] = maxi(had, int(seg.times)) if seg.tier else had + int(seg.times)
	var hidden := 0
	while true:
		var rows: Array[PackedStringArray] = [PackedStringArray()]
		var x := 0.0
		for i in names.size() + (1 if hidden > 0 else 0):
			var at := i - (1 if hidden > 0 else 0)
			var label := "+%d" % hidden if at < 0 else names[at] + (" ×%d" % times[names[at]] if times[names[at]] > 1 else "")
			var w := Kit.text_size(label, fs, Kit.NUM).x
			var gap := Kit.text_size(PAST_SEP, fs, Kit.NUM).x
			if x > 0.0 and x + gap + w > SLOT_W - 40.0:
				rows.append(PackedStringArray())
				x = 0.0
			x += w + (gap if x > 0.0 else 0.0)
			rows[-1].append(label)
		if rows.size() <= PAST_ROWS or names.is_empty():
			return {"rows": rows if not rows[0].is_empty() else [] as Array[PackedStringArray], "hidden": hidden, "size": fs}
		hidden += int(times[names[0]])
		names.remove_at(0)
	return {}


## What the newest move still pays, once it has been repeated.
func _decay(seg: Dictionary) -> String:
	return "" if seg.factor >= 1.0 else "PAYS %d%%" % roundi(seg.factor * 100.0)


func _draw() -> void:
	var base := _base()
	match mode:
		"live": _draw_live(base)
		"bank": _draw_bank(base)
		"shatter": _draw_lost(base)
		"cheer": _draw_cheer(base)


## The points that just went, split by a red-white crack on a dark slab so it reads on any backdrop.
func _draw_lost(base: Vector2) -> void:
	modulate.a = 1.0
	var fade := clampf((SHATTER_TIME - _t) / 0.2, 0.0, 1.0)
	var c := base + Vector2(0, -50)
	var shake := Vector2(sin(_t * 95.0), cos(_t * 71.0)) * 7.0 * Kit.motion * maxf(0.0, 1.0 - _t / 0.3)
	bounds = Rect2(base.x - 230, base.y - 104, 460, 120)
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
	var line := trick_line()
	var segs: Array = line.segs
	var ts: int = line.size
	# The badge folds away once it has been read, and the strip closes up.
	var tag_k := 1.0 - Kit.ease_out((_tag_t - TAG_TIME) / 0.25)
	var w: float = line.width - line.tag * (1.0 - tag_k)
	var rise := Kit.ease_out(_in)
	base.y += (1.0 - rise) * 26.0 * Kit.motion
	modulate.a = 0.4 + 0.6 * rise
	var px := Kit.fs(ts)
	var strip := Rect2(base.x - w * 0.5 - 30, base.y - px * 0.36 - 27, w + 60, 54)
	draw_colored_polygon(Kit.bar_points(strip), Color(Kit.GLASS, 0.86))
	draw_line(Vector2(strip.position.x, strip.end.y), Vector2(strip.end.x, strip.end.y), Kit.BLUE, 3.0)
	bounds = strip.grow_individual(0, 0, 12, 2)
	var x := base.x - w * 0.5
	var mid := strip.get_center().y
	_draw_past(segs.size(), strip, line.hidden)
	for i in segs.size():
		var seg: Dictionary = segs[i]
		var newest := i == segs.size() - 1
		if i > 0:
			x += Kit.text(self, Vector2(x, base.y), SEP, ts, Kit.DIM, Kit.NUM)
		var col := SPECIAL if seg.special else (Color("5fcaff") if newest else Kit.WHITE)
		if seg.factor < 1.0 and not newest:
			col = Kit.DIM
		var label := _label(seg)
		# The newest grows into its own reserved space, so the strip never moves under it.
		var k := Kit.ease_out(_snap) if newest else 1.0
		draw_set_transform(Vector2(x, base.y), 0.0, Vector2.ONE * lerpf(1.0, 0.72 + 0.28 * k, Kit.motion))
		Kit.text(self, Vector2.ZERO, label, ts, Color(Kit.WHITE.lerp(col, k), 0.3 + 0.7 * k), Kit.NUM)
		draw_set_transform(Vector2.ZERO)
		x += Kit.text_size(label, ts, Kit.NUM).x
	var decay := _decay(segs[-1])
	if not decay.is_empty() and tag_k > 0.0:
		var dw := Kit.text_size(decay, TAG_SIZE, Kit.NUM).x + 22.0
		Kit.outline(self, Kit.bar_points(Rect2(x + 12, mid - 17, dw * tag_k, 34)), Color("ffd68a", tag_k), 2.0)
		Kit.text(self, Vector2(x + 12 + dw * 0.5 + 3, mid + Kit.fs(TAG_SIZE) * 0.35), decay, TAG_SIZE, Color("ffd68a", maxf(0.0, tag_k * 2.0 - 1.0)), Kit.NUM, 1, 0.0)
	var fs := _big_size()
	var pts := Kit.num_str(points)
	var times := "× %d" % mult
	var pw := Kit.digits(null, Vector2.ZERO, pts, fs)
	var tw := Kit.text_size(times, fs, Kit.NUM).x
	var gap := fs * 0.28
	var left := base.x - (pw + gap + tw) * 0.5
	var cy := strip.position.y - 10 - fs * 0.42
	# A soft slab keeps the score readable over a lit floor.
	draw_colored_polygon(Kit.bar_points(Rect2(left - 34, cy - fs * 0.42, pw + gap + tw + 58, fs * 0.84)), Color(0.0, 0.01, 0.03, 0.5))
	bounds = bounds.merge(Rect2(left - 34, cy - fs * 0.42, pw + gap + tw * 1.32 + 40, fs * 0.84))
	draw_set_transform(Vector2(left + pw, cy), 0.0, Vector2.ONE * (1.0 + _punch * 0.16))
	Kit.digits(self, Vector2(-pw, fs * 0.36), pts, fs)
	draw_set_transform(Vector2(left + pw + gap, cy), 0.0, Vector2.ONE * (1.0 + _mult_punch * 0.32))
	Kit.text(self, Vector2(0, fs * 0.36), times, fs, Kit.BLUE.lerp(Kit.WHITE, _mult_punch), Kit.NUM)
	draw_set_transform(Vector2.ZERO)


## The rest of the line under the strip, one plate per row.
func _draw_past(spelled: int, strip: Rect2, hidden: int) -> void:
	if _past_a < 1.0 and hidden > 0:
		_past_plate("+%d MORE" % hidden, PAST_SIZE, strip.get_center().x, strip.end.y + 7.0, 1.0 - _past_a)
	if _past_a <= 0.0:
		return
	var key := "%s|%d|%f" % [SEP.join(tricks), spelled, Kit.text_k]
	if key != _past_key:
		_past_key = key
		_past = past_rows(spelled)
	var step := _past_step()
	var y := strip.end.y + 7.0
	for row: PackedStringArray in _past.rows:
		_past_plate(PAST_SEP.join(row), _past.size, strip.get_center().x, y, _past_a)
		y += step


func _past_plate(s: String, fs: int, cx: float, y: float, a: float) -> void:
	var w := Kit.text_size(s, fs, Kit.NUM).x
	var plate := Rect2(cx - w * 0.5 - 14, y, w + 28, _past_step() - 2.0)
	draw_colored_polygon(Kit.bar_points(plate), Color(Kit.GLASS, 0.72 * a))
	Kit.text(self, Vector2(plate.position.x + 17, plate.get_center().y + Kit.fs(fs) * 0.35), s, fs, Color(Kit.DIM, a), Kit.NUM, 0, 0.5)
	bounds = bounds.merge(plate.grow_individual(0, 0, 8, 0))


func _draw_cheer(base: Vector2) -> void:
	var k := Kit.ease_out(clampf(_t / 0.16, 0.0, 1.0))
	modulate.a = minf(k, clampf((CHEER_TIME - _t) / 0.25, 0.0, 1.0))
	var c := base + Vector2(0, -50)
	var word := Kit.text_size(cheer_word, 66, Kit.NUM).x
	var w := maxf(word, Kit.text_size(cheer_line, 24, Kit.BODY).x) + 80.0
	var plate := Rect2(c.x - w * 0.5, c.y - 48, w, 76.0 + (Kit.fs(24) + 18.0 if cheer_line != "" else 0.0))
	bounds = plate
	draw_colored_polygon(Kit.panel_points(plate, 14), Color(Kit.GLASS, 0.82))
	draw_set_transform(c + Vector2(0, 8), 0.0, Vector2.ONE * lerpf(1.0 + 0.35 * Kit.motion, 1.0, k))
	Kit.text(self, Vector2.ZERO, cheer_word, 66, CHEER_INK, Kit.NUM, 1)
	draw_set_transform(Vector2.ZERO)
	# an underline that runs out from the middle, like the board landing under it
	var run := Kit.ease_out(clampf((_t - 0.1) / 0.3, 0.0, 1.0)) * word * 0.5
	draw_colored_polygon(Kit.bar_points(Rect2(c.x - run - 6, c.y + 17, run * 2.0 + 12, 5)), Kit.BLUE)
	if cheer_line != "":
		Kit.text(self, Vector2(c.x, c.y + 28 + Kit.fs(24)), cheer_line, 24, Kit.WHITE, Kit.BODY, 1)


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
	Kit.digits(self, Vector2(0, 24), s, 84, Kit.WHITE, 1)
	draw_set_transform(Vector2.ZERO)
	var half := Kit.digits(null, Vector2.ZERO, s, 84) * 0.5 + 130.0
	bounds = Rect2(base.x - half, start.y - 52, half * 2.0, 128)
	if slam >= 1.0:
		var w := Kit.digits(null, Vector2.ZERO, s, 84) * 0.5 + 40
		var spread := clampf((_t - 0.18) / 0.3, 0.0, 1.0)
		for side: float in [-1.0, 1.0]:
			var x := base.x + side * (w + spread * 50.0)
			draw_colored_polygon(Kit.bar_points(Rect2(x - 40, start.y - 4, 80, 10)), Color(Kit.BLUE, 1.0 - spread * 0.5))
		var tag := Kit.text_size("BANKED", 28, Kit.NUM).x + 36.0
		draw_colored_polygon(Kit.bar_points(Rect2(base.x - tag * 0.5, base.y + 14 - Kit.fs(28), tag, Kit.fs(28) + 6)), Color(0.008, 0.015, 0.035, 0.82))
		Kit.text(self, base + Vector2(0, 10), "BANKED", 28, Kit.BLUE.lerp(Kit.WHITE, 0.3), Kit.NUM, 1)
