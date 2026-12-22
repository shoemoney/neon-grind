## Diamond Plaza skateable art: wave benches, lit planters, stepped pads, mirror pool, wallride
## sculpture, bollards, food cart and a brass inlay that leads the eye down each line.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15


static func build(k: Kit) -> void:
	k.begin("PlazaArt")
	_inlay(k)
	_waves(k)
	_planters(k)
	_stepped_pads(k)
	_pool(k)
	_sculpture(k)
	_bollards(k)
	_cart(k)
	k.commit()


static func _line(k: Kit, a: Vector2, b: Vector2, w: float = 0.07, mat: String = "brass", lift: float = 0.007) -> void:
	k.ribbon(PackedVector3Array([Vector3(a.x, Y + lift, a.y), Vector3(b.x, Y + lift, b.y)]), w, mat)


## The logo's diamond, repeated, plus thin brass lines along the lines you can skate.
static func _inlay(k: Kit) -> void:
	for d: float in [7.0, 9.6, 15.0]:
		# squashed pentagon-diamond from the logo: flat shoulders, point to the south
		var p: Array = [Vector2(-d * 0.62, -d * 0.72), Vector2(d * 0.62, -d * 0.72), Vector2(d, -d * 0.12), Vector2(0, d), Vector2(-d, -d * 0.12)]
		for i in 5:
			_line(k, p[i], p[(i + 1) % 5], 0.09 if d < 12.0 else 0.14, "brass", 0.006 + d * 0.0001)
	# spawn line chevrons, then spokes toward the bowl, pads and corners
	for i in 6:
		var z := 37.0 - i * 2.1
		for s: float in [-1.0, 1.0]:
			_line(k, Vector2(s * 2.6, z + 0.9), Vector2(0, z), 0.1)
	for x: float in [-2.6, 2.6]:
		_line(k, Vector2(x, 25.0), Vector2(x, 17.0))
	for s: float in [-1.0, 1.0]:
		_line(k, Vector2(s * 15.0, -1.8), Vector2(s * 43.0, -1.8), 0.06)
		_line(k, Vector2(s * 15.0, -1.2), Vector2(s * 43.0, -1.2), 0.06)
		_line(k, Vector2(s * 9.3, 9.3), Vector2(s * 34.0, 34.0))
		_line(k, Vector2(s * 9.6, -9.0), Vector2(s * 15.5, -19.0))
		for i in 7:
			_line(k, Vector2(s * (13.0 + i * 4.5), -13.0), Vector2(s * (13.0 + i * 4.5), -11.0), 0.05)
		for r: float in [2.0, 3.1]:
			var c := Vector3(s * 34.0, Y + 0.007, 36.0)
			k.ribbon(Kit.arc_points(c, r, 0.0, TAU, 40), 0.07, "brass", true)
	_line(k, Vector2(-14, -41), Vector2(-24, -44))
	_line(k, Vector2(14, -41), Vector2(24, -44))


## Sinuous granite benches either side of the statue, both edges grindable.
static func _waves(k: Kit) -> void:
	for s: float in [-1.0, 1.0]:
		var pts: PackedVector3Array = []
		for i in 33:
			var t := float(i) / 32.0
			pts.append(Vector3(s * 19.0 + sin(t * TAU * 1.5) * 1.5 * s, Y, lerpf(-12.0, 4.0, t)))
		k.wall_path(pts, 0.7, 0.42, Y, "granite", "neon_blue" if s < 0 else "neon_teal")
		var glow: PackedVector3Array = []
		for p: Vector3 in pts:
			glow.append(p + Vector3(0, 0.008, 0))
		for off: float in [-0.62, 0.62]:
			var strip: PackedVector3Array = []
			for p: Vector3 in glow:
				strip.append(p + Vector3(off, 0, 0))
			k.ribbon(strip, 0.05, "brass")


## Long low planters that split the lines: glass-lit sides, glowing grass and two small trees.
static func _planters(k: Kit) -> void:
	for p: Vector3 in [Vector3(-14.5, Y, 32), Vector3(14.5, Y, 32)]:
		_planter(k, p, 7.0)
	for p: Vector3 in [Vector3(-38, Y, -41), Vector3(38, Y, -41)]:
		_planter(k, p, 4.0)


static func _planter(k: Kit, at: Vector3, length: float) -> void:
	var a := at + Vector3(0, 0, -length * 0.5)
	var b := at + Vector3(0, 0, length * 0.5)
	k.wall_path(PackedVector3Array([a, b]), 1.1, 0.42, Y, "granite", "neon_teal")
	for s: float in [-1.0, 1.0]:
		k.box(at + Vector3(s * 0.565, 0.16, 0), Vector3(0.015, 0.2, length - 0.5), 0.0, "leaf", false)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.x * 13.0 + at.z)
	for i in int(length * 9.0):
		var p := at + Vector3(rng.randf_range(-0.3, 0.3), 0.42, rng.randf_range(-0.46, 0.46) * length)
		var tip := p + Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.14, 0.34), rng.randf_range(-0.12, 0.12))
		k.tri("grass", p + Vector3(-0.025, 0, 0), p + Vector3(0.025, 0, 0), tip, Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), false)
		k.tri("grass", p + Vector3(0.025, 0, 0), p + Vector3(-0.025, 0, 0), tip, Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1), false)
	for z: float in [-length * 0.27, length * 0.27]:
		var root := at + Vector3(0, 0.42, z)
		k.cylinder(root, 0.07, 1.7, "metal_dark", false, 8)
		for i in 26:
			var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1)).normalized()
			var c := root + Vector3(0, 2.0, 0) + dir * rng.randf_range(0.25, 0.75)
			var sz := rng.randf_range(0.14, 0.34)
			k.box(c, Vector3(sz, sz * 0.5, sz), rng.randf() * TAU, "leaf", false)
			if i % 4 == 0:
				k.tube(PackedVector3Array([root + Vector3(0, 1.4, 0), c]), 0.015, "metal_dark", false, 4)


## Two-step manual pads with light inlaid in each step.
static func _stepped_pads(k: Kit) -> void:
	for at: Vector3 in [Vector3(-21, Y, 32), Vector3(-34, Y, 36)]:
		k.manual_pad(at, 0.0, 3.6, 9.0, 0.22, "neon_blue")
		k.manual_pad(at + Vector3(0, 0.22, 0), 0.0, 2.2, 5.0, 0.2, "neon_teal")
		for z: float in [-3.3, 3.3]:
			k.box(at + Vector3(0, 0.228, z), Vector3(3.0, 0.006, 0.09), 0.0, "neon_white", false)
		for z: float in [-1.0, 0.0, 1.0]:
			k.box(at + Vector3(0, 0.428, z), Vector3(1.4, 0.006, 0.07), 0.0, "neon_blue", false)


## Flush mirror pools with stone lips: nothing to snag, something to ollie.
static func _pool(k: Kit) -> void:
	for x: float in [-37.0, 41.0]:
		var w := 2.6 if x < 0 else 1.8
		k.quad("water", Vector3(x - w * 0.5, Y + 0.012, -17), Vector3(x + w * 0.5, Y + 0.012, -17), Vector3(x + w * 0.5, Y + 0.012, 17), Vector3(x - w * 0.5, Y + 0.012, 17), Vector3.UP, false)
		for s: float in [-1.0, 1.0]:
			_line(k, Vector2(x + s * (w * 0.5 + 0.18), -17.3), Vector2(x + s * (w * 0.5 + 0.18), 17.3), 0.34, "granite", 0.014)
			_line(k, Vector2(x + s * w * 0.42, -16.6), Vector2(x + s * w * 0.42, 16.6), 0.04, "neon_blue", 0.02)
			_line(k, Vector2(x - w * 0.5 - 0.35, s * 17.3), Vector2(x + w * 0.5 + 0.35, s * 17.3), 0.34, "granite", 0.016)


## "The Arc": a curved steel blade you can wallride, with a lit top edge and art on both faces.
static func _sculpture(k: Kit) -> void:
	var c := Vector3(19.0, Y, -29.0)
	var pts := Kit.arc_points(c, 12.0, -PI * 0.62, -PI * 0.38, 10)
	# one continuous blade: the lit top edge rises and falls in a smooth wave
	var last := pts.size() - 1
	for i in last:
		var a := pts[i]
		var b := pts[i + 1]
		var ha := 2.6 + 0.9 * sin(PI * i / float(last))
		var hb := 2.6 + 0.9 * sin(PI * (i + 1) / float(last))
		var ta := a + Vector3(0, ha, 0)
		var tb := b + Vector3(0, hb, 0)
		var na := Vector3(a.x - c.x, 0, a.z - c.z).normalized()
		var nb := Vector3(b.x - c.x, 0, b.z - c.z).normalized()
		for s: float in [-1.0, 1.0]:
			var oa := na * 0.17 * s
			var ob := nb * 0.17 * s
			k.quad("concrete", a + oa, b + ob, tb + ob, ta + oa, (na + nb).normalized() * s)
			k.quad("neon_teal", a + oa * 1.08, b + ob * 1.08, b + ob * 1.08 + Vector3(0, 0.09, 0), a + oa * 1.08 + Vector3(0, 0.09, 0), na * s, false)
		k.quad("chrome", ta - na * 0.17, tb - nb * 0.17, tb + nb * 0.17, ta + na * 0.17, Vector3.UP)
		k.tube(PackedVector3Array([ta + Vector3(0, 0.03, 0), tb + Vector3(0, 0.03, 0)]), 0.045, "neon_blue", false, 6)
		if i == 0 or i == last - 1:
			var p := a if i == 0 else b
			var pn := na if i == 0 else nb
			var h := ha if i == 0 else hb
			k.quad("metal_dark", p - pn * 0.17, p + pn * 0.17, p + pn * 0.17 + Vector3(0, h, 0), p - pn * 0.17 + Vector3(0, h, 0), (a - b).normalized() if i == 0 else (b - a).normalized())
	_wrap(k, "tag:tag_shoe", c, 12.0 - 0.19, -PI * 0.575, -PI * 0.425, 0.55, 2.75, false)
	_wrap(k, "logo", c, 12.0 + 0.19, -PI * 0.537, -PI * 0.463, 0.5, 3.0, true)
	k.tag(Vector3(16.0, 1.4, -40.45), Vector3(0.25, 0, 1), "Diamond Plaza")


## Art wrapped round an arc: angles a0..a1 around `c`, heights y0..y1. `outer` = read from outside.
static func _wrap(k: Kit, mat: String, c: Vector3, radius: float, a0: float, a1: float, y0: float, y1: float, outer: bool) -> void:
	for i in 12:
		var t0 := float(i) / 12.0
		var t1 := float(i + 1) / 12.0
		var d0 := Vector3(cos(lerpf(a0, a1, t0)), 0, sin(lerpf(a0, a1, t0)))
		var d1 := Vector3(cos(lerpf(a0, a1, t1)), 0, sin(lerpf(a0, a1, t1)))
		var p := c + d0 * radius
		var q := c + d1 * radius
		var s := 1.0 if outer else -1.0
		var u0 := 1.0 - t0 if outer else t0
		var u1 := 1.0 - t1 if outer else t1
		var lo := Vector3(0, y0, 0)
		var hi := Vector3(0, y1, 0)
		k.tri(mat, p + hi, q + hi, q + lo, d0 * s, d1 * s, d1 * s, false, Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1))
		k.tri(mat, p + hi, q + lo, p + lo, d0 * s, d1 * s, d0 * s, false, Vector2(u0, 0), Vector2(u1, 1), Vector2(u0, 1))


## Hard-light bollards mark the lanes; you skate straight through them.
static func _bollards(k: Kit) -> void:
	for x: float in [-13.4, 13.4]:
		for i in 3:
			var p := Vector3(x, Y, 9.5 + i * 4.5)
			k.cylinder(p, 0.2, 0.012, "chrome", false, 12)
			for y: float in [0.18, 0.34, 0.5, 0.66]:
				k.tube(Kit.arc_points(p + Vector3(0, y, 0), 0.11 - y * 0.05, 0.0, TAU, 12), 0.008, "neon_blue", true, 4)
			k.cylinder(p + Vector3(0, 0.69, 0), 0.11, 0.03, "chrome", false, 14)
			k.post(p + Vector3(0, 0.72, 0))


static func _cart(k: Kit) -> void:
	var at := Vector3(-43.0, Y, 38.0)
	k.box(at + Vector3(0, 0.75, 0), Vector3(2.4, 0.9, 1.2), 0.0, "container_rust")
	k.box(at + Vector3(0, 1.23, 0), Vector3(2.6, 0.07, 1.4), 0.0, "chrome", false)
	for x: float in [-1.1, 1.1]:
		for z: float in [-0.55, 0.55]:
			k.box(at + Vector3(x, 1.85, z), Vector3(0.05, 1.2, 0.05), 0.0, "metal_dark", false)
		for z: float in [-0.64, 0.64]:
			k.cylinder(at + Vector3(x * 0.75, 0.0, z), 0.16, 0.34, "metal_dark", false, 10)
	for i in 8:
		k.box(at + Vector3(-1.23 + i * 0.35, 2.52, 0), Vector3(0.35, 0.1, 1.7), 0.0, "paint_magenta" if i % 2 == 0 else "paint_white", false)
	k.box(at + Vector3(0, 2.44, -0.86), Vector3(2.8, 0.04, 0.04), 0.0, "neon_amber", false)
	k.decal("ad:ad_noodle", at + Vector3(0, 0.76, -0.62), Vector3(0, 0, -1), Vector3.UP, 1.45, 0.8)
	for x: float in [-0.7, 0.0, 0.7]:
		k.cylinder(at + Vector3(x, 1.26, 0.1), 0.18, 0.2, "chrome", false, 12)
		k.box(at + Vector3(x, 1.95, -0.62), Vector3(0.18, 0.26, 0.18), 0.0, "neon_amber", false)
	k.label("NOODLES  $3", at + Vector3(0, 2.85, -0.7), Vector3(0, PI, 0), 0.004, Color(1.8, 1.1, 0.3))
