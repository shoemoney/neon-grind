## How the ramps are built: framing, layered edges, joints, bolts, wear, stains, and what collects at the foot.
## Called by SkateKit.ramp(), so every ramp in the game gets it. Visual only, merged into the district's materials.
## `k` is a SkateKit (untyped: SkateKit preloads this file).
const Dress := preload("res://world/parks/dress.gd")
const PLY: Array = [["ply_a", 0.013], ["ply_b", 0.012], ["ply_a", 0.013], ["ply_b", 0.012], ["ply_a", 0.013]]
const STICKERS: Array = ["paint_white", "paint_blue", "paint_magenta", "paint_amber"]


static func dress(k: RefCounted, origin: Vector3, yaw: float, width: float, p: PackedVector2Array, kind: String, framed: bool) -> void:
	var top := 0.0
	for q: Vector2 in p:
		top = maxf(top, q.y)
	if top < 0.3 or width < 1.2:
		if kind == "timber" and framed:
			_inside(k, origin, yaw, width * 0.5, p, 0.0)
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(origin.x) * 19.0 + absf(origin.z) * 11.0 + width * 3.0)
	edge(k, origin, yaw, width * 0.5, p, kind)
	if framed:
		match kind:
			"timber":
				if top > 1.7:
					_clad(k, origin, yaw, width * 0.5, p)
				else:
					_inside(k, origin, yaw, width * 0.5, p, minf(1.5, width * 0.42) if top > 0.65 else 0.0)
					_timber(k, origin, yaw, width * 0.5, p, top, rng)
			"steel": _steel(k, origin, yaw, width * 0.5, p, top)
			_: _cast(k, origin, yaw, width * 0.5, p, top, rng)
		_foot(k, origin, yaw, width * 0.5, p, rng)
	if kind != "timber":
		_face(k, origin, yaw, width, p, kind, rng)


static func _y(p: PackedVector2Array, x: float) -> float:
	for i in p.size() - 1:
		if x <= p[i + 1].x and p[i + 1].x - p[i].x > 0.0001:
			return lerpf(p[i].y, p[i + 1].y, clampf((x - p[i].x) / (p[i + 1].x - p[i].x), 0.0, 1.0))
	return p[p.size() - 1].y


## A nosing down both sides: a bevel that catches the light, then what the deck is made of.
static func edge(k: RefCounted, origin: Vector3, yaw: float, hw: float, p: PackedVector2Array, kind: String) -> void:
	var f: Vector3 = k.fwd(yaw)
	var r: Vector3 = k.side(yaw)
	var bands: Array = PLY if kind == "timber" else [["ramp_steel", 0.055]]
	for s: float in [-1.0, 1.0]:
		var out := r * s
		var n := (out + Vector3.UP).normalized()
		for i in p.size() - 1:
			if p[i].y < 0.03 and p[i + 1].y < 0.03:
				continue
			var a := origin + f * p[i].x + out * hw
			var b := origin + f * p[i + 1].x + out * hw
			var ya := p[i].y
			var yb := p[i + 1].y
			k.quad("ply_a" if kind == "timber" else "chrome", a - out * 0.022 + Vector3.UP * (ya + 0.005), b - out * 0.022 + Vector3.UP * (yb + 0.005), b + out * 0.02 + Vector3.UP * (yb - 0.016), a + out * 0.02 + Vector3.UP * (ya - 0.016), n, false)
			var d := 0.016
			for e: Array in bands:
				var h: float = e[1]
				k.quad(e[0], a + out * 0.02 + Vector3.UP * maxf(0.0, ya - d), b + out * 0.02 + Vector3.UP * maxf(0.0, yb - d), b + out * 0.02 + Vector3.UP * maxf(0.0, yb - d - h), a + out * 0.02 + Vector3.UP * maxf(0.0, ya - d - h), out, false)
				d += h
		if kind != "timber": # bolts through the angle iron
			var x := 0.5
			while x < p[p.size() - 1].x - 0.1:
				var y := _y(p, x)
				if y > 0.12:
					k.box(origin + f * x + out * (hw + 0.022) + Vector3.UP * (y - 0.045), Vector3(0.012, 0.024, 0.024), yaw, "chrome", false)
				x += 0.6


static func _bar(k: RefCounted, mat: String, a: Vector3, b: Vector3, wide: float, out: Vector3, thick: float) -> void:
	var up := out.cross(b - a).normalized() * wide * 0.5
	var o := out * thick
	k.quad(mat, a + o - up, b + o - up, b + o + up, a + o + up, out, false)
	k.quad(mat, a + o + up, b + o + up, b + up, a + up, up.normalized(), false)
	k.quad(mat, a + o - up, b + o - up, b - up, a - up, -up.normalized(), false)


## Two by fours: sole plate, studs, a mid rail on the tall ones, braces, and odd bays closed with offcuts.
static func _timber(k: RefCounted, origin: Vector3, yaw: float, hw: float, p: PackedVector2Array, top: float, rng: RandomNumberGenerator) -> void:
	var f: Vector3 = k.fwd(yaw)
	var r: Vector3 = k.side(yaw)
	var len := p[p.size() - 1].x
	for s: float in [-1.0, 1.0]:
		var out := r * s
		var base := origin + out * hw
		var start := 0.0
		while _y(p, start) < 0.2 and start < len:
			start += 0.05
		_bar(k, "lumber", base + f * start + Vector3.UP * 0.045, base + f * len + Vector3.UP * 0.045, 0.09, out, 0.04)
		var bays := maxi(1, roundi((len - start) / 0.61))
		var step := (len - start - 0.08) / bays
		for i in bays + 1:
			var x := start + 0.04 + i * step
			var h := _y(p, x) - 0.1
			if h > 0.12:
				_bar(k, "lumber" if (i * 7) % 5 else "lumber_new", base + f * x + Vector3.UP * 0.09, base + f * x + Vector3.UP * h, 0.085, out, 0.038)
			if i < bays:
				var h1 := _y(p, x + step) - 0.1
				if minf(h, h1) > 0.35 and rng.randf() < 0.36:
					k.quad("ply_dark", base + out * 0.012 + f * x + Vector3.UP * 0.02, base + out * 0.012 + f * (x + step) + Vector3.UP * 0.02, base + out * 0.012 + f * (x + step) + Vector3.UP * h1, base + out * 0.012 + f * x + Vector3.UP * h, out, false)
					var st := base + out * 0.018 + f * (x + step * rng.randf_range(0.35, 0.65)) + Vector3.UP * h * rng.randf_range(0.4, 0.75)
					k.quad(STICKERS[rng.randi() % 4], st - f * 0.09 - Vector3.UP * 0.05, st + f * 0.09 - Vector3.UP * 0.05, st + f * 0.09 + Vector3.UP * 0.05, st - f * 0.09 + Vector3.UP * 0.05, out, false)
				elif i % 3 == 1 and h > 0.5 and i + 2 <= bays:
					_bar(k, "lumber_new", base + f * (x + 0.03) + Vector3.UP * 0.1, base + f * (x + step * 2.0) + Vector3.UP * (_y(p, x + step * 2.0) - 0.16), 0.08, out, 0.03)
		if top > 1.7:
			var x := start
			while _y(p, x) < 1.35 and x < len:
				x += 0.05
			var end := len
			while _y(p, end) < 1.35 and end > x: # landings run the other way: high first
				end -= 0.05
			_bar(k, "lumber", base + f * x + Vector3.UP * 1.2, base + f * end + Vector3.UP * 1.2, 0.085, out, 0.034)


## The tall ones stand where people fight: an open frame filled the picture with black holes whenever the lens passed it. Their
## ends are closed with pale boards on battens, painted, and lit from a lamp at the top.
static func _clad(k: RefCounted, origin: Vector3, yaw: float, hw: float, p: PackedVector2Array) -> void:
	var f: Vector3 = k.fwd(yaw)
	var r: Vector3 = k.side(yaw)
	var len := p[p.size() - 1].x
	for s: float in [-1.0, 1.0]:
		var out := r * s
		var base := origin + out * hw
		for i in p.size() - 1:
			var ya := maxf(0.0, p[i].y - 0.02)
			var yb := maxf(0.0, p[i + 1].y - 0.02)
			if ya + yb > 0.01:
				k.quad("ramp_ply", base + f * p[i].x, base + f * p[i + 1].x, base + f * p[i + 1].x + Vector3.UP * yb, base + f * p[i].x + Vector3.UP * ya, out, false)
		var x := len - 0.05
		while x > 0.2:
			var h := _y(p, x) - 0.1
			if h > 0.3:
				_bar(k, "lumber", base + f * x + Vector3.UP * 0.09, base + f * x + Vector3.UP * h, 0.07, out, 0.03)
			x -= 1.22
		var start := 0.0
		while _y(p, start) < 0.2 and start < len:
			start += 0.05
		_bar(k, "ramp_steel", base + f * start + Vector3.UP * 0.07, base + f * len + Vector3.UP * 0.07, 0.14, out, 0.05)
		# the high end carries the paint and the lamp
		var top := 0.0
		var at := 0.0
		for q: Vector2 in p:
			if q.y > top + 0.01:
				top = q.y
				at = q.x
		var mid := (at + len) * 0.5 if at < len - 0.3 else maxf(0.9, at - 0.9) if at > 0.5 else minf(0.9, len - 0.3)
		var fit := minf(_y(p, clampf(mid - 1.0, 0.0, len)), _y(p, clampf(mid + 1.0, 0.0, len)))
		if fit > 1.6:
			var c := base + f * mid
			k.decal("tag:tag_rival" if k._region(String(k._chunk.name)) == "Yard" else "tag:tag_shoe", c + out * 0.034 + Vector3.UP * minf(fit * 0.5, 1.55), out, Vector3.UP, 2.3, 0.99)
			k.box(c + out * 0.1 + Vector3.UP * (fit - 0.28), Vector3(0.34, 0.09, 0.2), yaw + PI / 2, "metal_dark", false)
			k.box(c + out * 0.11 + Vector3.UP * (fit - 0.34), Vector3(0.26, 0.05, 0.14), yaw + PI / 2, "lamp", false)
			var w := minf(1.5, minf(mid, len - mid))
			for sx: float in [-1.0, 1.0]: # half a pool, bright under the lamp
				var o := c + out * 0.04 + Vector3.UP * (fit - 0.36)
				var drop := Vector3.DOWN * (fit - 0.5)
				k.tri("pool", o, o + f * sx * w * 0.35, o + f * sx * w + drop * 0.7, out, out, out, false, Vector2(0.5, 0.62), Vector2(0.5 + sx * 0.3, 0.62), Vector2(0.5 + sx * 0.4, 0.86))
				k.tri("pool", o, o + f * sx * w + drop * 0.7, o + drop, out, out, out, false, Vector2(0.5, 0.62), Vector2(0.5 + sx * 0.4, 0.86), Vector2(0.5, 1.0))


## What you see through the studs: the back of the riding surface with its joists, a second row of studs and
## cross braces further in, a dim far wall, and a work lamp clipped up in the tall ones. depth 0 = a closed board.
static func _inside(k: RefCounted, origin: Vector3, yaw: float, hw: float, p: PackedVector2Array, depth: float) -> void:
	var f: Vector3 = k.fwd(yaw)
	var r: Vector3 = k.side(yaw)
	var len := p[p.size() - 1].x
	for s: float in [-1.0, 1.0]:
		var out := r * s
		var edge_ := origin + out * (hw - 0.004)
		var back := origin + out * (hw - depth)
		for i in p.size() - 1:
			var a := f * p[i].x
			var b := f * p[i + 1].x
			var ya := maxf(0.0, p[i].y - 0.02)
			var yb := maxf(0.0, p[i + 1].y - 0.02)
			if ya + yb < 0.01:
				continue
			k.quad("inside" if depth > 0.0 else "ply_dark", back + a, back + b, back + b + Vector3.UP * yb, back + a + Vector3.UP * ya, out, false)
			if depth > 0.0:
				k.quad("under", edge_ + a + Vector3.UP * ya, edge_ + b + Vector3.UP * yb, back + b + Vector3.UP * yb, back + a + Vector3.UP * ya, Vector3.DOWN, false)
		if depth <= 0.0:
			continue
		for e: int in [0, p.size() - 1]: # the end boards seen from within, or you look straight out the back
			if p[e].y > 0.08:
				var q := f * (p[e].x + (0.012 if e == 0 else -0.012))
				k.quad("inside", edge_ + q, back + q, back + q + Vector3.UP * (p[e].y - 0.02), edge_ + q + Vector3.UP * (p[e].y - 0.02), f if e == 0 else -f, false)
		var x := 0.35
		var i := 0
		var tall := -1.0
		var last := Vector3.INF
		while x < len - 0.1:
			var h := _y(p, x) - 0.03
			if h > 0.3:
				# joist under the deck, then the inner stud it lands on
				k.box(origin + f * x + out * (hw - depth * 0.5) + Vector3.UP * (h - 0.06), Vector3(depth, 0.1, 0.04), yaw, "inner", false)
				var inner := origin + f * (x + 0.18) + out * (hw - depth * 0.55)
				var ih := _y(p, minf(len, x + 0.18)) - 0.05
				_bar(k, "inner", inner, inner + Vector3.UP * ih, 0.09, out, 0.04)
				if last != Vector3.INF and i % 2 == 1:
					_bar(k, "inner_lit" if i % 4 == 1 else "inner", last + Vector3.UP * 0.05, inner + Vector3.UP * (ih - 0.05), 0.07, out, 0.03)
					_bar(k, "inner", last + Vector3.UP * (_y(p, x - 0.62) - 0.1), inner + Vector3.UP * 0.05, 0.07, out, 0.02)
				last = inner
				if h > 1.15 and (tall < 0.0 or absf(x - tall) > 3.4):
					tall = x
					_lamp(k, origin + f * (x + 0.45) + out * (hw - depth * 0.42), out, yaw, minf(h, _y(p, minf(len, x + 0.45))) - 0.32, back + f * (x + 0.45) + out * 0.012, p, x + 0.45)
				i += 1
			x += 0.62


## A caged lamp hung from a joist, and the warm patch it throws on the far wall and the floor.
static func _lamp(k: RefCounted, at: Vector3, out: Vector3, yaw: float, h: float, wall: Vector3, p: PackedVector2Array, x: float) -> void:
	var f: Vector3 = k.fwd(yaw)
	var c := at + Vector3.UP * h
	k.tube(PackedVector3Array([c + Vector3.UP * 0.3, c + Vector3.UP * 0.08]), 0.008, "wax", false, 4)
	k.cylinder(c, 0.045, 0.1, "lamp", false, 8)
	for i in 3:
		var o := (f * cos(TAU * i / 3.0) + out * sin(TAU * i / 3.0)) * 0.075
		k.tube(PackedVector3Array([c + Vector3.UP * 0.12, c + o + Vector3.UP * 0.04, c - Vector3.UP * 0.05]), 0.006, "hazard_flat", false, 3)
	# its spill: a soft additive pool on the far wall, cut to the shape of the frame, and one on the floor
	var rad := 1.15
	var end := p[p.size() - 1].x
	var pts: PackedVector3Array = []
	var uvs: PackedVector2Array = []
	for i in 24:
		var a := TAU * i / 24.0
		var dx := clampf(x + cos(a) * rad, 0.03, end - 0.03) - x
		var dy := clampf(h + sin(a) * rad, 0.02, maxf(0.02, _y(p, x + dx) - 0.05)) - h
		pts.append(wall + f * dx + Vector3.UP * (h + dy))
		uvs.append(Vector2(0.5, 0.5) + Vector2(dx, dy) * 0.5 / rad)
	for twice in 2:
		var lift := out * (0.004 + twice * 0.004)
		for i in 24:
			var l := (i + 1) % 24
			k.tri("pool", wall + lift + Vector3.UP * h, pts[i] + lift, pts[l] + lift, out, out, out, false, Vector2(0.5, 0.5), uvs[i], uvs[l])
	var spread := minf(2.0, (at - wall).dot(out) * 2.4)
	k.decal("pool", at + Vector3.UP * 0.012, Vector3.UP, f, spread, spread)


## Guard railing along the back of a high deck: bent ends, a mid bar, feet bolted down. The top bar can be ground.
static func guard(k: RefCounted, a: Vector3, b: Vector3, neon: String, grind: bool = true) -> void:
	var t := (b - a).normalized()
	var top := Vector3.UP * 1.02
	k.tube(PackedVector3Array([a, a + top - Vector3.UP * 0.14, a + top + t * 0.1, b + top - t * 0.1, b + top - Vector3.UP * 0.14, b]), 0.03, "ramp_steel", false, 7)
	k.tube(PackedVector3Array([a + Vector3.UP * 0.52, b + Vector3.UP * 0.52]), 0.02, "ramp_steel", false, 6)
	k.tube(PackedVector3Array([a + top + t * 0.16 + Vector3.DOWN * 0.045, b + top - t * 0.16 + Vector3.DOWN * 0.045]), 0.009, neon, false, 4)
	var n := maxi(1, roundi(a.distance_to(b) / 1.3))
	for i in n + 1:
		var p := a.lerp(b, i / float(n))
		if i > 0 and i < n:
			k.tube(PackedVector3Array([p, p + top]), 0.022, "ramp_steel", false, 6)
		k.box(p + Vector3.UP * 0.008, Vector3(0.13, 0.016, 0.13), 0.0, "metal_dark", false)
		for s: float in [-0.045, 0.045]:
			k.box(p + Vector3(s, 0.02, s), Vector3(0.022, 0.016, 0.022), 0.0, "chrome", false)
	if grind:
		k.register(PackedVector3Array([a + top + t * 0.1 + Vector3.UP * 0.03, b + top - t * 0.1 + Vector3.UP * 0.03]), "rail")


## Buttresses, a coping stone, a kick plate and weep holes: a retaining wall somebody engineered.
## `a`-`b` = foot of the wall, `h` = height at 0..1 along it. `clear` = points to keep pilasters away from.
static func bulwark(k: RefCounted, a: Vector3, b: Vector3, out: Vector3, h: Callable, clear: Array = [], lamps: bool = true) -> void:
	var len := a.distance_to(b)
	var t := (b - a) / len
	var yaw := atan2(out.x, out.z)
	var n := maxi(1, roundi(len / 2.4))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(a.x) * 7.0 + absf(a.z) * 3.0)
	for i in n + 1:
		var x := clampf(len * i / n, 0.17, len - 0.17)
		var c := a + t * x
		var y := float(h.call(x / len))
		if y < 0.7 or clear.any(func(q: Vector3) -> bool: return absf((q - c).dot(t)) < 1.75 and absf((q - c).dot(out)) < 1.0):
			continue
		# battered pilaster: wider at the foot, steel shoe, two anchor plates
		var w := 0.15
		var top := y - 0.1
		var foot := out * 0.16
		var head := out * 0.075
		k.quad("concrete", c - t * w + foot, c + t * w + foot, c + t * w + head + Vector3.UP * top, c - t * w + head + Vector3.UP * top, (out + Vector3.UP * 0.05).normalized(), false)
		for s: float in [-1.0, 1.0]:
			k.quad("concrete_dark", c + t * w * s, c + t * w * s + foot, c + t * w * s + head + Vector3.UP * top, c + t * w * s + Vector3.UP * top, t * s, false)
		k.quad("ramp_steel", c - t * w + Vector3.UP * top, c + t * w + Vector3.UP * top, c + t * w + head + Vector3.UP * (top - 0.03), c - t * w + head + Vector3.UP * (top - 0.03), (Vector3.UP + out * 0.4).normalized(), false)
		k.box(c + out * 0.085 + Vector3.UP * 0.1, Vector3(w * 2.0 + 0.05, 0.2, 0.17), yaw, "ramp_steel", false)
		for py: float in [y * 0.42, y * 0.74]:
			var d := out * (lerpf(0.16, 0.075, py / top) + 0.008)
			k.box(c + d + Vector3.UP * py, Vector3(0.17, 0.17, 0.018), yaw, "metal_dark", false)
			k.box(c + d + out * 0.014 + Vector3.UP * py, Vector3(0.05, 0.05, 0.03), yaw + 0.5, "chrome", false)
	# weep holes with what has run out of them
	var x := rng.randf_range(0.7, 1.4)
	while x < len - 0.5:
		var y := float(h.call(x / len))
		var c := a + t * x + out * 0.012 + Vector3.UP * minf(0.62, y * 0.3)
		if y > 1.2 and not clear.any(func(q: Vector3) -> bool: return absf((q - c).dot(t)) < 0.6):
			k.box(c, Vector3(0.09, 0.09, 0.02), yaw, "wax", false)
			k.box(c + Vector3.DOWN * 0.06 + out * 0.03, Vector3(0.11, 0.02, 0.07), yaw, "ramp_steel", false)
			if k.surface_free("stain"):
				k.decal("px:stain", c + out * 0.008 + Vector3.DOWN * 0.24, out, Vector3.UP, 0.42, 0.55)
		x += rng.randf_range(1.5, 2.3)
	if lamps: # bulkhead lights, low, washing down the wall
		x = len * 0.25
		while x < len:
			var y := float(h.call(x / len))
			if y > 1.6:
				var c := a + t * x + out * 0.05 + Vector3.UP * (y * 0.66)
				k.box(c, Vector3(0.26, 0.13, 0.1), yaw, "metal_dark", false)
				k.box(c + out * 0.045 + Vector3.DOWN * 0.012, Vector3(0.2, 0.06, 0.03), yaw, "lamp", false)
				k.tube(PackedVector3Array([c + Vector3.UP * 0.06, c + Vector3.UP * (y * 0.34 - 0.1)]), 0.014, "wax", false, 4)
			x += len * 0.5


## Folded plate and angle iron: a channel at the bottom, ribs, a brace in every other bay.
static func _steel(k: RefCounted, origin: Vector3, yaw: float, hw: float, p: PackedVector2Array, top: float) -> void:
	var f: Vector3 = k.fwd(yaw)
	var r: Vector3 = k.side(yaw)
	var len := p[p.size() - 1].x
	var gap := 0.62 if top < 1.4 else 1.2
	for s: float in [-1.0, 1.0]:
		var out := r * s
		var base := origin + out * hw
		var start := 0.0
		while _y(p, start) < 0.14 and start < len:
			start += 0.05
		_bar(k, "ramp_steel", base + f * start + Vector3.UP * 0.035, base + f * len + Vector3.UP * 0.035, 0.07, out, 0.035)
		var bays := maxi(1, roundi((len - start) / gap))
		var step := (len - start - 0.06) / bays
		for i in bays + 1:
			var x := start + 0.03 + i * step
			var h := _y(p, x) - 0.06
			if h > 0.12:
				_bar(k, "ramp_steel", base + f * x + Vector3.UP * 0.05, base + f * x + Vector3.UP * h, 0.055, out, 0.03)
				k.box(base + f * x + out * 0.034 + Vector3.UP * 0.1, Vector3(0.012, 0.028, 0.028), yaw, "chrome", false)
			if i < bays and i % 2 == 0 and h > 0.25:
				_bar(k, "metal_dark", base + f * (x + 0.02) + Vector3.UP * 0.08, base + f * (x + step - 0.02) + Vector3.UP * (_y(p, x + step) - 0.1), 0.045, out, 0.02)


## Cast in place: pour joints, water runs from the lip, a repair or two.
static func _cast(k: RefCounted, origin: Vector3, yaw: float, hw: float, p: PackedVector2Array, top: float, rng: RandomNumberGenerator) -> void:
	var f: Vector3 = k.fwd(yaw)
	var r: Vector3 = k.side(yaw)
	var len := p[p.size() - 1].x
	for s: float in [-1.0, 1.0]:
		var out := r * s
		var base := origin + out * (hw + 0.004)
		var x := 2.2
		while x < len - 0.3:
			var h := _y(p, x) - 0.07
			if h > 0.25:
				k.quad("metal_dark", base + f * (x - 0.011), base + f * (x + 0.011), base + f * (x + 0.011) + Vector3.UP * h, base + f * (x - 0.011) + Vector3.UP * h, out, false)
			x += 2.4
		if top < 0.9:
			continue
		if top > 1.6:
			bulwark(k, origin + out * hw, origin + out * hw + f * len, out, func(u: float) -> float: return _y(p, u * len), [], false)
		x = rng.randf_range(1.0, 2.5)
		while x < len - 0.6:
			var w := rng.randf_range(0.9, 2.0)
			var h := minf(_y(p, x - w * 0.5), _y(p, x + w * 0.5)) - 0.07
			if h > 0.5:
				k.decal("px:stain", base + out * 0.006 + f * x + Vector3.UP * h * 0.55, out, Vector3.UP, w, h * 0.9)
			x += w + rng.randf_range(0.5, 2.6)


## Riding face of steel and concrete: joints, wheel lanes where people take off, water marks, repairs.
static func _face(k: RefCounted, origin: Vector3, yaw: float, width: float, p: PackedVector2Array, kind: String, rng: RandomNumberGenerator) -> void:
	var total: float = Dress.length(p)
	var hw := width * 0.5
	if total > 1.6:
		var rows := maxi(1, roundi(total / 2.44))
		for i in range(1, rows):
			var s := total * i / rows
			Dress.patch(k, "metal_dark", origin, yaw, p, s - 0.009, s + 0.009, -hw + 0.03, hw - 0.03, 0.005)
			if kind == "steel":
				_bolts(k, origin, yaw, p, s - 0.06, hw)
				_bolts(k, origin, yaw, p, s + 0.06, hw)
	if kind == "steel":
		_bolts(k, origin, yaw, p, 0.12, hw)
	if k.surface_free("scuff"):
		var x := -hw + rng.randf_range(0.1, 0.8)
		while x < hw - 0.9:
			var w := minf(1.5, hw - x)
			var from := rng.randf_range(0.0, 0.45) # another strip of the picture each time, half of them mirrored
			var part := rng.randf_range(0.4, 0.55)
			var strip := Rect2(from, 0, part, 1) if rng.randf() < 0.5 else Rect2(from + part, 0, -part, 1)
			Dress.patch(k, "px:scuff", origin, yaw, p, 0.04, minf(total * rng.randf_range(0.65, 0.96), 5.0), x, x + w, 0.007 + 0.0002 * fmod(absf(x) * 3.0, 4.0), false, strip)
			x += w + rng.randf_range(0.6, 3.0)
	if total > 2.6 and k.surface_free("stain"):
		var x := -hw + rng.randf_range(0.0, 1.2)
		while x < hw - 1.0:
			var w := minf(rng.randf_range(1.2, 2.6), hw - x)
			var s1 := total - rng.randf_range(0.0, total * 0.35)
			Dress.patch(k, "px:stain", origin, yaw, p, maxf(0.1, s1 - rng.randf_range(1.8, 4.5)), s1, x, x + w, 0.0085)
			x += w + rng.randf_range(0.8, 3.4)
	for i in int(width * total / 40.0): # squares cut out and filled again; more of them turned a pale ramp into a chessboard from above
		var s := rng.randf_range(0.3, maxf(0.4, total - 1.2))
		var lat := rng.randf_range(-hw + 0.2, hw - 1.1)
		var w := rng.randf_range(0.5, 0.9)
		Dress.patch(k, "ramp_steel" if kind == "steel" else "concrete_dark", origin, yaw, p, s, s + w, lat, lat + w * 1.2, 0.006)
		for c: Vector2 in [Vector2(0.05, 0.05), Vector2(0.05, w * 1.2 - 0.08), Vector2(w - 0.08, 0.05), Vector2(w - 0.08, w * 1.2 - 0.08)]:
			Dress.patch(k, "chrome", origin, yaw, p, s + c.x, s + c.x + 0.03, lat + c.y, lat + c.y + 0.03, 0.009)


static func _bolts(k: RefCounted, origin: Vector3, yaw: float, p: PackedVector2Array, s: float, hw: float) -> void:
	var n := maxi(2, int(hw * 2.0 / 0.61))
	for i in n:
		var lat := lerpf(-hw + 0.12, hw - 0.12, i / float(n - 1))
		Dress.patch(k, "chrome", origin, yaw, p, s - 0.012, s + 0.012, lat - 0.012, lat + 0.012, 0.0075)


## Where it meets the ground: a soft dark skirt so it sits, grit, bits of broken concrete, a leaf.
static func _foot(k: RefCounted, origin: Vector3, yaw: float, hw: float, p: PackedVector2Array, rng: RandomNumberGenerator) -> void:
	var f: Vector3 = k.fwd(yaw)
	var r: Vector3 = k.side(yaw)
	var len := p[p.size() - 1].x
	if k.surface_free("tint"):
		for s: float in [-1.0, 1.0]:
			for i in 3:
				var w: float = [0.1, 0.24, 0.42][i]
				var a := origin + r * s * hw + Vector3.UP * (0.0035 + i * 0.0006)
				k.quad("tint_dark", a + f * 0.1, a + f * len, a + f * len + r * s * w, a + f * 0.1 + r * s * w, Vector3.UP, false)
				k.quad("tint_dark", a + f * 0.1, a + f * len, a + f * len + r * s * w * 0.6, a + f * 0.1 + r * s * w * 0.6, Vector3.UP, false)
	for i in int(len * 2.6):
		var s := 1.0 if rng.randf() < 0.5 else -1.0
		var q := origin + f * rng.randf_range(0.0, len) + r * s * (hw + 0.06 + absf(rng.randfn(0.0, 0.12)))
		var size := rng.randf_range(0.02, 0.07)
		if i % 9 == 0:
			k.box(q + Vector3.UP * 0.006, Vector3(0.13, 0.006, 0.09), rng.randf() * TAU, "paint_white" if i % 2 else "cloth", false)
		else:
			k.box(q + Vector3.UP * size * 0.35, Vector3(size, size * 0.7, size * rng.randf_range(0.7, 1.5)), rng.randf() * TAU, "rubble", false)


## Straight slanted stripe across a ramp: s runs from s0 at the middle to s0 + lean at the edge.
static func slant(k: RefCounted, mat: String, origin: Vector3, yaw: float, p: PackedVector2Array, s0: float, lean: float, half: float, wide: float, lift: float) -> void:
	for sgn: float in [-1.0, 1.0]:
		for i in 8:
			var la := half * i / 8.0
			var lb := half * (i + 1) / 8.0
			var sa := s0 + lean * i / 8.0
			var sb := s0 + lean * (i + 1) / 8.0
			var n: Vector3 = Dress.normal(yaw, p, sa + 0.1)
			k.quad(mat, Dress.point(origin, yaw, p, sa, la * sgn, lift), Dress.point(origin, yaw, p, sb, lb * sgn, lift), Dress.point(origin, yaw, p, sb + wide, lb * sgn, lift), Dress.point(origin, yaw, p, sa + wide, la * sgn, lift), n, false)


## Steel coping after a few seasons: weld collars, ground-off patches and dark smears of wax.
static func coping_wear(k: RefCounted, line: PackedVector3Array, closed: bool, radius: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(line[0].x) * 23.0 + absf(line[0].z) * 7.0)
	var n := line.size()
	var next := rng.randf_range(0.3, 0.8)
	var run := 0.0
	var i := 0
	for j in (n if closed else n - 1):
		var a := line[j]
		var b := line[(j + 1) % n]
		var len := a.distance_to(b)
		while next < run + len - 0.05:
			var t := (next - run) / len
			var span := minf(0.03 if i % 4 == 3 else rng.randf_range(0.12, 0.5), run + len - next)
			var c := a.lerp(b, t)
			k.tube(PackedVector3Array([c, c.lerp(b, clampf(span / maxf(0.01, c.distance_to(b)), 0.0, 1.0))]), radius * (1.22 if i % 4 == 3 else 1.025), ["wax", "chrome", "scar", "metal_dark"][i % 4], false, 7)
			next += span + rng.randf_range(0.25, 1.3)
			i += 1
		run += len
