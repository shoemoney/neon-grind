extends Control
## Combo readout, always in the same place at the lower right, clear of the skater: points x multiplier at the foot, and
## above it the last four tricks, newest next to the score, each with the share it was paid. Older ones roll away upwards.
## Bank slams, loss shatters.

const Kit := preload("res://ui/ui_kit.gd")
const Tricks := preload("res://player/tricks.gd")
const SEP := " + "
const SLOT_W := 640.0 ## widest score
const LIST_W := 460.0 ## the tricks, at normal text size
const EDGE := 36.0
const ROWS := 4
const ROW_SIZE := 26
const COUNT_W := 104.0 ## the number of tricks, left of the score, once the list cannot show them all
const SCORE_H := 92.0
const LEAVE_X := 48.0 ## how far a row drifts while it fades out
const OLD_TIME := 2.0 ## seconds a trick stays in the list once there is a newer one
const BANK_TIME := 1.4
const SHATTER_TIME := 0.9
const CHEER_TIME := 1.7
const SPECIAL := Color("ffe9a8") ## gold-white, special tricks only
const NEWEST := Color("5fcaff")
const SPECIAL_NAMES: PackedStringArray = ["Diamond Drop", "Payday"]
const CHEER_INK := Color("ffe2b0") ## warm, the only word on the HUD that is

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
var _rows: Array[Dictionary] = [] ## rows() of the live line, kept until it changes
var _rolls := true ## the last trick opened a row of its own
var _gone := {} ## the row that has just rolled off the top
var _ages: PackedFloat32Array = [] ## per row: seconds since a newer one came
var most := ROWS ## rows wanted now: fewer in a fight
var _room := float(ROWS) ## eases to `most`
var small := false ## the compact HUD
var fight := false ## enemies are on him: the score alone
var _sum := "" ## how the banked total came about
signal bank_arrived

var _t := 0.0
var _snap := 1.0
var _in := 1.0 ## the whole block rising into place
var _punch := 0.0
var _mult_punch := 0.0


func set_combo(line: String, p: int, m: int, paid: Array = []) -> void:
	var next := line.split(SEP, false)
	if mode != "live":
		_rows = []
		_ages = []
	var grew := next.size() > tricks.size() or mode != "live"
	if grew:
		_snap = 0.0
		_punch = Kit.motion
	if mode != "live":
		_in = 0.0
	if m > mult:
		_mult_punch = Kit.motion
	entries = paid.duplicate(true)
	tricks = next
	points = p
	mult = m
	mode = "live"
	var now := rows()
	if grew:
		_rolls = _rows.is_empty() or _rows[0].name != now[0].name
		_gone = _rows[-1] if _rolls and _rows.size() == ROWS else {}
	_rows = now
	if grew and _rolls:
		_ages.insert(0, 0.0)
	_ages.resize(_rows.size())
	if not Engine.is_in_physics_frame(): # then tick() asks for it, once a frame and not after every physics step
		queue_redraw()


func bank(total: int) -> void:
	banked_total = total
	_sum = "%s × %d" % [Kit.num_str(points), mult] if mode == "live" and mult > 1 and points * mult == total else ""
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
	_room = move_toward(_room, most, delta * 16.0)
	for i in range(1, _ages.size()):
		_ages[i] += delta
	if mode == "idle":
		return
	_t += delta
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


func _step() -> float:
	return Kit.fs(ROW_SIZE) + 10.0


## Middle of the score. It never moves.
func _score_y() -> float:
	return size.y - EDGE - SCORE_H * 0.5


## Height above the bottom edge that belongs to the combo.
func band() -> float:
	return EDGE + SCORE_H + ROWS * _step() + 6.0


## The corner that belongs to the score, whether one is up or not. Nothing else on the HUD may enter it.
func zone() -> Rect2:
	return Rect2(size.x - EDGE - SLOT_W, size.y - band(), EDGE + SLOT_W, band())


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
		out.append({"name": t, "factor": Tricks.DECAY[mini(n, Tricks.DECAY.size() - 1)], "special": special})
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
	if small or fight:
		return 66
	return 66 + 10 * int(minf(sqrt(float(points * mult)) * 0.013, 3.0)) # four sizes: the digits of each new one are drawn afresh, mid-fight


func _label(seg: Dictionary) -> String:
	return str(seg.name) if seg.times == 1 else "%s ×%d" % [seg.name, seg.times]


## How many tricks the line has, once that is more than the list holds; else 0 and the score stands alone.
func count_shown() -> int:
	return tricks.size() if tricks.size() > ROWS else 0


## The last four tricks, newest first: {name, label, share, special}. `share` is what the last of them was paid, in percent.
func rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var all := _grouped()
	for i in mini(ROWS, all.size()):
		var seg := all[-1 - i]
		out.append({"name": seg.name, "label": _label(seg), "share": roundi(seg.factor * 100.0), "special": seg.special})
	return out


func list_width() -> float:
	return LIST_W * lerpf(1.0, 1.25, (Kit.text_k - 1.0) / 0.3)


## The share has a column of its own at the right end; a name keeps to what is left of it.
func share_width() -> float:
	return Kit.text_size("100%", ROW_SIZE, Kit.NUM).x + 30.0


static func share_ink(share: int) -> Color:
	return Kit.DIM if share >= 100 else (Color("ffd68a") if share >= 50 else (Color("ffab4d") if share >= 30 else Kit.BAD))


func _draw() -> void:
	match mode:
		"live": _draw_live()
		"bank": _draw_bank()
		"shatter": _draw_lost()
		"cheer": _draw_cheer()


## The points that just went, split by a red-white crack on a dark slab so it reads on any backdrop.
func _draw_lost() -> void:
	modulate.a = 1.0
	var fade := clampf((SHATTER_TIME - _t) / 0.2, 0.0, 1.0)
	var w := maxf(330.0, Kit.text_size(lost_text, 62, Kit.NUM).x + 90.0) * 0.7
	var c := Vector2(size.x - EDGE - 20.0 - w * 0.5, _score_y())
	var shake := Vector2(sin(_t * 95.0), cos(_t * 71.0)) * 7.0 * Kit.motion * maxf(0.0, 1.0 - _t / 0.3)
	bounds = Rect2(c.x - w * 0.5 - 18, c.y - 52, w + 36, 104)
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


func _draw_live() -> void:
	if tricks.is_empty():
		return
	var rise := Kit.ease_out(_in)
	modulate.a = 0.4 + 0.6 * rise
	var right := size.x - EDGE
	var cy := _score_y() + (1.0 - rise) * 26.0 * Kit.motion
	var fs := _big_size()
	var pts := Kit.num_str(points)
	var times := "× %d" % mult
	var pw := Kit.digits(null, Vector2.ZERO, pts, fs)
	var tw := Kit.text_size(times, fs, Kit.NUM).x
	var cw := COUNT_W if count_shown() > 0 and not fight else 0.0
	while pw + tw + fs * 0.28 + 58.0 + cw > SLOT_W and fs > 66:
		fs -= 10
		pw = Kit.digits(null, Vector2.ZERO, pts, fs)
		tw = Kit.text_size(times, fs, Kit.NUM).x
	var gap := fs * 0.28
	var left := right - 24.0 - tw - gap - pw
	var slab := Rect2(left - 34 - cw, cy - fs * 0.42, right - left + 26 + cw, fs * 0.84)
	# A soft slab keeps the score readable over a lit floor.
	draw_colored_polygon(Kit.bar_points(slab), Color(0.0, 0.01, 0.03, 0.55))
	bounds = slab.grow_individual(0, 0, 18, 0)
	_draw_rows(right, cy - SCORE_H * 0.5 - 2.0)
	if cw > 0.0:
		var at := left - 34.0 - cw * 0.5 + 14.0
		Kit.text(self, Vector2(at, cy + 6.0), str(count_shown()), 34, Kit.WHITE, Kit.NUM, 1)
		Kit.text(self, Vector2(at, cy + 26.0), "TRICKS", 18, Kit.SKY, Kit.NUM, 1, 0.0)
	Kit.xform(self, Vector2(left + pw, cy), 0.0, Vector2.ONE * (1.0 + _punch * 0.16))
	Kit.digits(self, Vector2(-pw, fs * 0.36), pts, fs)
	# not by more than the rim has room for: the screen ends on the right
	Kit.xform(self, Vector2(right - 24.0 - tw, cy), 0.0, Vector2.ONE * (1.0 + _mult_punch * minf(0.2, 40.0 / tw)))
	Kit.text(self, Vector2(0, fs * 0.36), times, fs, Kit.BLUE.lerp(Kit.WHITE, _mult_punch), Kit.NUM)
	Kit.xform(self)


## A ticker: a new trick comes in at the foot and pushes the others up one row; the fifth is gone.
func _draw_rows(right: float, foot: float) -> void:
	var list := _rows
	var step := _step()
	var w := list_width()
	var up := 0
	for i in list.size():
		if row_alpha(i) > 0.0:
			up = i + 1
		var out := (1.0 - row_alpha(i)) * LEAVE_X * Kit.motion
		_draw_row(list[i], Rect2(right - w + out, foot - step * (i + 1) + row_push(i), w, step - 3.0), row_ink(i), i == 0)
	if up > 0:
		bounds = bounds.merge(Rect2(right - w, foot - step * up, w + 8.0, step * up))


## The older rows start a place low and ride up.
func row_push(i: int) -> float:
	return (1.0 - Kit.ease_out(_snap)) * _step() * Kit.motion if _rolls and i > 0 else 0.0


## How strongly row i is printed. A new trick shows only once the one before it has moved out of its place, and the
## row that rolls off the top is gone at once: no two are ever printed over each other.
func row_ink(i: int) -> float:
	var a := pow(row_alpha(i), 2.0) # leaving, it is faint at once: never a second full line beside the ones staying
	if i > 0 or not _rolls:
		return a
	return a * clampf((Kit.ease_out(_snap) - 0.93) / 0.07 if Kit.motion > 0.0 else 1.0, 0.0, 1.0)


## An older trick has been read after a moment: it goes, from the top down. The newest stays as long as the line runs.
func row_alpha(i: int) -> float:
	var a := clampf(_room - i, 0.0, 1.0)
	return a if i == 0 or i >= _ages.size() else a * clampf((OLD_TIME - _ages[i]) / 0.18 + 1.0, 0.0, 1.0)


func _draw_row(row: Dictionary, r: Rect2, a: float, newest: bool) -> void:
	if a <= 0.0:
		return
	draw_colored_polygon(Kit.bar_points(r), Color(Kit.GLASS, 0.86 * a))
	var px := Kit.fs(ROW_SIZE)
	var base := r.get_center().y + px * 0.35
	if newest:
		draw_colored_polygon(Kit.bar_points(Rect2(r.position, Vector2(6, r.size.y))), Color(Kit.BLUE, a))
	var ink := SPECIAL if row.special else (NEWEST if newest else Kit.WHITE)
	var room := r.size.x - share_width() - 34.0
	var wide := Kit.text_size(row.label, ROW_SIZE, Kit.NUM).x
	Kit.xform(self, Vector2(r.position.x + 24, base), 0.0, Vector2(minf(1.0, room / maxf(1.0, wide)), 1.0))
	Kit.text(self, Vector2.ZERO, row.label, ROW_SIZE, Color(ink, a), Kit.NUM, 0, 0.5)
	Kit.xform(self)
	Kit.text(self, Vector2(r.end.x - 14, base), "%d%%" % row.share, ROW_SIZE, Color(share_ink(row.share), a), Kit.NUM, 2, 0.5)


func _draw_cheer() -> void:
	var k := Kit.ease_out(clampf(_t / 0.16, 0.0, 1.0))
	modulate.a = minf(k, clampf((CHEER_TIME - _t) / 0.25, 0.0, 1.0))
	var word := Kit.text_size(cheer_word, 66, Kit.NUM).x
	var w := maxf(word, Kit.text_size(cheer_line, 24, Kit.BODY).x) + 80.0
	var c := Vector2(size.x - EDGE - w * 0.5, _score_y() - 26.0)
	var plate := Rect2(c.x - w * 0.5, c.y - 48, w, 76.0 + (Kit.fs(24) + 18.0 if cheer_line != "" else 0.0))
	bounds = plate
	draw_colored_polygon(Kit.panel_points(plate, 14), Color(Kit.GLASS, 0.82))
	Kit.xform(self, c + Vector2(0, 8), 0.0, Vector2.ONE * lerpf(1.0 + 0.35 * Kit.motion, 1.0, k))
	Kit.text(self, Vector2.ZERO, cheer_word, 66, CHEER_INK, Kit.NUM, 1)
	Kit.xform(self)
	# an underline that runs out from the middle, like the board landing under it
	var run := Kit.ease_out(clampf((_t - 0.1) / 0.3, 0.0, 1.0)) * word * 0.5
	draw_colored_polygon(Kit.bar_points(Rect2(c.x - run - 6, c.y + 17, run * 2.0 + 12, 5)), Kit.BLUE)
	if cheer_line != "":
		Kit.text(self, Vector2(c.x, c.y + 28 + Kit.fs(24)), cheer_line, 24, Kit.WHITE, Kit.BODY, 1)


## The score stays in its place and size; what it says about itself is a plate as wide as the trick list right above it,
## so the landing stays in view. In a fight there is no plate, only the word beside the number.
func _draw_bank() -> void:
	var slam := clampf(_t / 0.14, 0.0, 1.0)
	var out := clampf((_t - BANK_TIME + 0.18) / 0.18, 0.0, 1.0)
	modulate.a = 1.0 - out
	var right := size.x - EDGE
	var cy := _score_y() + out * 18.0 * Kit.motion
	var sum := Kit.num_str(banked_total)
	var fs := 66
	var pw := Kit.digits(null, Vector2.ZERO, sum, fs)
	var word_w := Kit.text_size("BANKED", 26, Kit.BOLD).x + 20.0 if fight else 0.0
	var slab := Rect2(right - 24.0 - pw * 1.16 - word_w - 34.0, cy - fs * 0.42, pw * 1.16 + word_w + 60.0, fs * 0.84) # room for the slam
	draw_colored_polygon(Kit.bar_points(slab), Color(0.0, 0.01, 0.03, 0.55))
	bounds = slab.grow_individual(0, 0, 18, 0)
	var k := lerpf(1.0 + 0.16 * Kit.motion, 1.0, Kit.ease_out(slam))
	Kit.xform(self, Vector2(right - 24.0, cy), 0.0, Vector2.ONE * k)
	Kit.digits(self, Vector2(-pw, fs * 0.36), sum, fs, Kit.BLUE.lerp(Kit.WHITE, slam))
	Kit.xform(self)
	if fight:
		Kit.text(self, Vector2(right - 24.0 - pw * k - 16.0, cy + Kit.fs(26) * 0.35), "BANKED", 26, Kit.SKY, Kit.BOLD, 2, 0.0)
		return
	var w := list_width()
	var why := "LINE OVER, SCORE SAFE"
	var h := Kit.fs(30) + Kit.fs(20) + 16.0
	var plate := Rect2(right - w, _score_y() - SCORE_H * 0.5 - 2.0 - h, w, h)
	draw_colored_polygon(Kit.bar_points(plate), Color(0.008, 0.015, 0.035, 0.9))
	# the two strips run out from the left edge as it lands
	var run := Kit.ease_out(clampf((_t - 0.05) / 0.25, 0.0, 1.0))
	draw_colored_polygon(Kit.bar_points(Rect2(plate.position, Vector2(6, h))), Kit.BLUE)
	draw_colored_polygon(Kit.bar_points(Rect2(plate.position.x, plate.position.y, w * run, 4)), Kit.BLUE)
	Kit.text(self, Vector2(plate.position.x + 24, plate.position.y + Kit.fs(30) + 2), "B A N K E D", 30, Kit.WHITE, Kit.BOLD, 0, 0.0)
	Kit.text(self, Vector2(plate.position.x + 24, plate.end.y - 9), why, Kit.fit(why, 20, w - 48.0, Kit.BOLD), Kit.SKY, Kit.BOLD, 0, 0.0)
	if _sum != "":
		Kit.text(self, Vector2(plate.end.x - 14, plate.position.y + Kit.fs(30) + 2), _sum, 24, Kit.WHITE, Kit.NUM, 2, 0.0)
	bounds = bounds.merge(plate)
