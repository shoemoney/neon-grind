## Breaks up the big floors of HQ, the Yard and Heights: slab tone (the joints are in the paving shader, on the same 4 m grid), repairs, cracks, tyre
## marks, drains and painted court and parking lines. All flat, all under 12 mm.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
## Keep off interiors, the halfpipe flat and the pool.
const SKIP: Array = [Rect2(102, 136, 24, 20), Rect2(122, 100, 20, 24), Rect2(136, -119, 12, 14), Rect2(20.5, 91, 21, 23)]
## Brick and asphalt have their own joints.
const PLAIN: Array = [Rect2(72, 72, 88, 8.5), Rect2(72, 88, 88, 9), Rect2(141.8, 80, 9, 80), Rect2(74, 97, 14, 46), Rect2(88, 136, 14, 24), Rect2(-48, 72, 96, 7), Rect2(-48, 88, 27, 26), Rect2(72, -92, 88, 16), Rect2(86, -109, 24, 17), Rect2(132, -160, 28, 58)]


static func build(k: Kit) -> void:
	k.begin("GroundHQ")
	_wear(k, Rect2(-48, 72, 96, 68), 101)
	_court(k, Vector2(0, 105))
	for x: float in [-41.0, 37.0]:
		_bays(k, Vector2(x, 126), 4.0, 5.0, 2)
	k.commit()
	k.begin("GroundYard")
	_wear(k, Rect2(72, 72, 88, 88), 202)
	_bays(k, Vector2(76, 78), 3.0, 5.5, 7)
	_hatch(k, Rect2(106, 127, 11, 8))
	for p: Vector2 in [Vector2(96, 110), Vector2(115, 92), Vector2(148, 92)]:
		_arrow(k, p, Vector2(1, 0))
	# a container terminal, painted: numbered bays, and the crane's own rails let into the floor
	_slots(k, Vector2(90.0, 98.0), Vector2(1, 0), 2, 3, "A")
	_slots(k, Vector2(140.6, 126.4), Vector2(0, 1), 2, 4, "C")
	_slots(k, Vector2(76.0, 145.0), Vector2(1, 0), 1, 4, "D")
	_slots(k, Vector2(119.0, 86.8), Vector2(1, 0), 2, 1, "F")
	_track(k, Vector2(73.0, 90.4), Vector2(159.0, 90.4))
	_track(k, Vector2(73.0, 125.0), Vector2(124.0, 125.0))
	k.commit()
	k.begin("GroundHeights")
	_wear(k, Rect2(72, -108, 88, 36), 303)
	_wear(k, Rect2(132, -160, 28, 52), 404)
	_bays(k, Vector2(134, -92), 3.2, 5.0, 6)
	_hatch(k, Rect2(92, -101, 12, 4))
	for p: Vector2 in [Vector2(84, -90), Vector2(120, -92), Vector2(146, -134)]:
		_arrow(k, p, Vector2(-1, 0))
	_runout(k)
	k.commit()


## The wide slabs beside and under the big drop: a marked run-out, spectators' line, skids, spills, paint thrown by
## whoever landed it first, and drains. Everything paint-thin, and none of it lit, so rails and lips stay the bright things.
static func _runout(k: Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 505
	for z: float in [-92.5, -106.5]:
		var x := 91.0
		while x < 140.0:
			_stripe(k, Vector2(x, z), Vector2(x + 2.4, z), 0.22, "tint_yellow", 0.0112)
			x += 3.6
	_hatch(k, Rect2(112, -100, 9, 5))
	for i in 4:
		_arrow(k, Vector2(128.0 - i * 9.0, -103.5), Vector2(-1, 0))
	for spot: Array in [["DROP ZONE", 104.0, -96.5, 0.022], ["KEEP CLEAR", 126.0, -96.0, 0.014], ["30 FT", 137.0, -101.0, 0.016]]:
		k.label(spot[0], Vector3(spot[1], Y + 0.0125, spot[2]), Vector3(-PI / 2, PI / 2, 0), spot[3], Color(0.82, 0.72, 0.42, 0.75))
	for area: Rect2 in [Rect2(90, -108, 56, 17), Rect2(96, -79, 52, 6)]:
		for i in int(area.get_area() / 11.0):
			var at := Vector3(rng.randf_range(area.position.x, area.end.x), Y + 0.0062 + i * 0.000004, rng.randf_range(area.position.y, area.end.y))
			var up := Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf() * TAU)
			match i % 5:
				0, 1: # skids from the landing run west
					k.decal("px:tyre", at, Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf_range(-0.35, 0.35)), rng.randf_range(4.0, 7.0), rng.randf_range(0.9, 1.6))
				2:
					k.decal("px:stain", at, Vector3.UP, up, rng.randf_range(2.0, 4.5), rng.randf_range(2.0, 4.5))
				3:
					k.decal("px:cracks", at, Vector3.UP, up, rng.randf_range(2.0, 4.0), rng.randf_range(2.0, 4.0))
				4:
					k.decal("px:patch", at, Vector3.UP, Vector3(0, 0, -1), rng.randf_range(1.4, 3.2), rng.randf_range(1.2, 2.8))
	for p: Array in [[108.0, -102.0, "tag:tag_shoe", 5.0], [131.0, -106.0, "tag:tag_rival", 4.0], [96.0, -94.0, "tag:tag_rival", 3.2]]:
		k.decal(p[2], Vector3(p[0], Y + 0.0118, p[1]), Vector3.UP, Vector3(1, 0, 0), p[3], p[3] * 0.43)
	for p: Vector2 in [Vector2(100, -100), Vector2(118, -105), Vector2(134, -94)]:
		_drain(k, Vector3(p.x, Y, p.y))


static func _skipped(p: Vector2, more: Array = []) -> bool:
	for r: Rect2 in SKIP + more:
		if r.has_point(p):
			return true
	return false


static func _stripe(k: Kit, a: Vector2, b: Vector2, w: float, mat: String, lift: float = 0.0095) -> void:
	k.ribbon(PackedVector3Array([Vector3(a.x, Y + lift, a.y), Vector3(b.x, Y + lift, b.y)]), w, mat)


## `more` = extra rectangles to keep off. `tones` = vary slab by slab (only where the floor is cast in slabs).
static func _wear(k: Kit, area: Rect2, seed_: int, more: Array = [], tones: bool = true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var slab := 4.0
	var nx := int(area.size.x / slab)
	var nz := int(area.size.y / slab)
	for i in nx:
		for j in nz:
			var c := area.position + Vector2(i + 0.5, j + 0.5) * slab
			if not tones or _skipped(c):
				continue
			var r := rng.randf()
			if PLAIN.any(func(q: Rect2) -> bool: return q.grow(1.0).has_point(c)):
				continue
			if r < 0.42:
				var tone := "tint_dark" if r < 0.22 else ("tint_light" if r < 0.34 else "tint_warm")
				var h := slab * 0.5 - 0.02
				k.quad(tone, Vector3(c.x - h, Y + 0.002, c.y - h), Vector3(c.x + h, Y + 0.002, c.y - h), Vector3(c.x + h, Y + 0.002, c.y + h), Vector3(c.x - h, Y + 0.002, c.y + h), Vector3.UP, false)
	var count := int(area.get_area() / 55.0)
	for i in count:
		var p := area.position + Vector2(rng.randf_range(2.0, area.size.x - 2.0), rng.randf_range(2.0, area.size.y - 2.0))
		if _skipped(p, more):
			continue
		var at := Vector3(p.x, Y, p.y)
		var up := Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf() * TAU)
		match i % 6:
			0 when i % 12 == 0:
				# saw cuts run with the slabs
				k.decal("px:patch", at + Vector3(0, 0.005, 0), Vector3.UP, Vector3(0, 0, -1), rng.randf_range(1.4, 3.6), rng.randf_range(1.2, 3.0))
			1, 2:
				k.decal("px:tyre", at + Vector3(0, 0.007 + i * 0.000002, 0), Vector3.UP, up, rng.randf_range(3.5, 6.5), rng.randf_range(0.9, 1.5))
			3:
				k.decal("px:cracks", at + Vector3(0, 0.006, 0), Vector3.UP, up, rng.randf_range(2.0, 4.5), rng.randf_range(2.0, 4.5))
			5:
				if i % 4 == 1:
					_drain(k, at)


static func _drain(k: Kit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.005, 0), Vector3(0.9, 0.008, 0.9), 0.0, "ramp_steel", false)
	k.box(at + Vector3(0, 0.007, 0), Vector3(0.7, 0.008, 0.7), 0.0, "wax", false)
	for i in 6:
		k.box(at + Vector3(-0.29 + i * 0.116, 0.009, 0), Vector3(0.04, 0.008, 0.66), 0.0, "ramp_steel", false)


## A worn streetball court painted under the HQ course.
static func _court(k: Kit, c: Vector2) -> void:
	var w := 15.0
	var h := 26.0
	for s: float in [-1.0, 1.0]:
		_stripe(k, c + Vector2(s * w, -h), c + Vector2(s * w, h), 0.12, "tint_paint")
		_stripe(k, c + Vector2(-w, s * h), c + Vector2(w, s * h), 0.12, "tint_paint")
		for t: float in [-1.0, 1.0]:
			_stripe(k, c + Vector2(t * 4.0, s * h), c + Vector2(t * 4.0, s * (h - 8.0)), 0.1, "tint_yellow", 0.0097)
		_stripe(k, c + Vector2(-4.0, s * (h - 8.0)), c + Vector2(4.0, s * (h - 8.0)), 0.1, "tint_yellow", 0.0099)
		var base := c + Vector2(0, s * (h - 1.5))
		var from := PI if s > 0.0 else 0.0
		k.ribbon(Kit.arc_points(Vector3(base.x, Y + 0.0101, base.y), 10.0, from, from + PI, 40), 0.12, "tint_paint")
	_stripe(k, c + Vector2(-w, 0), c + Vector2(w, 0), 0.12, "tint_paint", 0.0103)
	k.ribbon(Kit.arc_points(Vector3(c.x, Y + 0.0105, c.y), 4.2, 0.0, TAU, 40), 0.12, "tint_paint", true)


static func _bays(k: Kit, at: Vector2, width: float, depth: float, count: int) -> void:
	_stripe(k, at, at + Vector2(width * count, 0), 0.1, "tint_paint")
	for i in count + 1:
		_stripe(k, at + Vector2(i * width, 0), at + Vector2(i * width, depth), 0.1, "tint_paint", 0.0097)
	for i in count:
		k.label("%02d" % (i + 1), Vector3(at.x + (i + 0.5) * width, Y + 0.012, at.y + depth - 0.9), Vector3(-PI / 2, 0, 0), 0.0045, Color(0.55, 0.56, 0.6, 0.7))


## Bays for twelve-metre containers: yellow corners and centre ticks, a number at the head. along = the way they lie.
static func _slots(k: Kit, at: Vector2, along: Vector2, count: int, rows: int, block: String) -> void:
	var across := Vector2(-along.y, along.x)
	for r in rows:
		for c in count:
			var o := at + along * c * 12.9 + across * r * 3.0
			for q: Array in [[0.0, 0.0, 1.0, 1.0], [12.2, 0.0, -1.0, 1.0], [0.0, 2.5, 1.0, -1.0], [12.2, 2.5, -1.0, -1.0]]:
				var corner := o + along * float(q[0]) + across * float(q[1])
				_stripe(k, corner, corner + along * float(q[2]) * 2.2, 0.14, "tint_yellow", 0.0091)
				_stripe(k, corner, corner + across * float(q[3]) * 0.8, 0.14, "tint_yellow", 0.0093)
			_stripe(k, o + along * 5.6, o + along * 6.6, 0.1, "tint_yellow", 0.0091)
			_stripe(k, o + along * 5.6 + across * 2.5, o + along * 6.6 + across * 2.5, 0.1, "tint_yellow", 0.0091)
			var mid := o + along * 1.5 + across * 1.25
			k.label("%s%02d" % [block, r * count + c + 1], Vector3(mid.x, Y + 0.012, mid.y), Vector3(-PI / 2, atan2(along.x, along.y), 0), 0.006, Color(0.75, 0.55, 0.12, 0.8))


## A crane rail flush with the ground: bright head, dark grooves, steel plates either side every few metres. Paint-thin.
static func _track(k: Kit, a: Vector2, b: Vector2) -> void:
	_stripe(k, a, b, 0.34, "wax", 0.0085)
	_stripe(k, a, b, 0.09, "ramp_steel", 0.0098)
	var d := (b - a).normalized()
	var n := int(a.distance_to(b) / 3.0)
	for i in n:
		var p := a + d * (1.0 + i * 3.0)
		_stripe(k, p, p + d * 0.32, 0.8, "ramp_steel", 0.0082)


static func _hatch(k: Kit, r: Rect2) -> void:
	for p: Array in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.position.x, r.end.y), r.end], [r.position, Vector2(r.position.x, r.end.y)], [Vector2(r.end.x, r.position.y), r.end]]:
		_stripe(k, p[0], p[1], 0.14, "tint_yellow")
	var x := 0.6
	while x < r.size.x + r.size.y:
		var a := Vector2(r.position.x + minf(x, r.size.x), r.position.y + maxf(0.0, x - r.size.x))
		var b := Vector2(r.position.x + maxf(0.0, x - r.size.y), r.position.y + minf(x, r.size.y))
		_stripe(k, a, b, 0.18, "tint_yellow", 0.0097)
		x += 1.2


## One outline, cut into triangles that share their edges: as three crossing stripes it showed the overlaps and square ends.
static func _arrow(k: Kit, p: Vector2, d: Vector2) -> void:
	var s := Vector2(-d.y, d.x)
	var at := func(along: float, across: float) -> Vector3:
		var q := p + d * along + s * across
		return Vector3(q.x, Y + 0.0101, q.y)
	var tris: Array = [[-1.6, -0.14, 0.3, -0.14, 0.3, 0.14], [-1.6, -0.14, 0.3, 0.14, -1.6, 0.14], [0.3, -0.72, 1.6, 0.0, 0.3, 0.72]]
	for t: Array in tris:
		k.tri("tint_yellow", at.call(t[0], t[1]), at.call(t[2], t[3]), at.call(t[4], t[5]), Vector3.UP, Vector3.UP, Vector3.UP, false)
