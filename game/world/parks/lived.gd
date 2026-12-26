## Floors somebody uses: oil, vents, hoses and cable ramps, painted notices, seats and lit pillars, and a few plain things to
## ride on the bare ground between the set pieces. Everything flush is under 15 mm; whatever stands has a body.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15


static func build(k: Kit) -> void:
	_yard(k)
	_plaza(k)
	_heights(k)


static func _yard(k: Kit) -> void:
	k.begin("LivedYard")
	var rng := RandomNumberGenerator.new()
	rng.seed = 70
	for p: Array in [[118.4, 99.6, 1.2], [116.2, 104.6, 0.7], [120.6, 97.0, 0.9], [130.6, 97.8, 1.4], [119.6, 126.8, 1.3], [124.6, 127.6, 0.8], [113.8, 126.2, 0.7], [99.0, 103.0, 1.0], [106.0, 98.0, 1.1],
			[144.6, 101.0, 1.2], [146.2, 118.0, 0.9], [90.6, 126.2, 1.0], [132.6, 79.4, 1.5], [146.0, 81.0, 0.9], [150.4, 127.4, 1.3], [84.0, 140.0, 1.4], [129.8, 105.0, 0.5], [133.2, 118.4, 0.45]]:
		oil(k, Vector3(p[0], Y, p[1]), p[2], rng)
	for v: Array in [[118.8, 107.4, 0.0], [109.0, 126.6, PI / 2], [146.4, 124.6, 0.0], [140.0, 79.4, 0.0]]:
		vent(k, Vector3(v[0], Y, v[1]), v[2], "neon_amber")
	# an air line from the compressor at the wall to whoever is working, and power under a ramp that boards roll over
	hose(k, [Vector3(121.6, Y, 109.6), Vector3(120.4, Y, 108.8), Vector3(119.8, Y, 106.0), Vector3(120.8, Y, 103.6), Vector3(119.4, Y, 101.6), Vector3(117.6, Y, 101.2)], 0.022, "yard_rail")
	hose(k, [Vector3(121.6, Y, 110.2), Vector3(119.0, Y, 110.6), Vector3(117.2, Y, 109.0), Vector3(116.4, Y, 106.4)], 0.018, "rubber")
	cable_ramp(k, Vector3(116.0, Y, 95.6), Vector3(121.4, Y, 95.6))
	cable_ramp(k, Vector3(118.4, Y, 128.4), Vector3(123.6, Y, 129.4))
	for w: Array in [["KEEP CLEAR", 118.6, 103.6, 0.0], ["NO COPS", 145.6, 97.6, PI], ["LOADING", 111.0, 129.6, PI]]:
		k.label(w[0], Vector3(w[1], Y + 0.013, w[2]), Vector3(-PI / 2, w[3], 0), 0.0062, Color(0.62, 0.45, 0.12))
	# the empty lot behind the freight: a loading block with banks at both ends, a bar, a pile of plate to pop off
	k.mesa(Rect2(126.6, 77.8, 5.0, 2.6), Y, Y + 0.7, {"w": "bank", "e": "bank", "n": "ledge", "s": "ledge"}, "poured", "concrete", "neon_magenta")
	k.flat_rail(Vector3(145.6, Y, 79.4), Vector3(151.4, Y, 79.4), 0.5, "neon_magenta")
	k.curbs([Vector3(141.8, Y, 77.0), Vector3(142.2, Y, 81.4)])
	k.commit()


static func _plaza(k: Kit) -> void:
	k.begin("LivedPlaza")
	var rng := RandomNumberGenerator.new()
	rng.seed = 71
	for p: Array in [[26.0, -13.4, 0.6], [40.0, -19.0, 0.8], [-34.0, -19.6, 0.7], [-41.0, -2.0, 0.6], [30.0, 15.2, 0.7], [-30.0, -40.6, 0.6]]:
		oil(k, Vector3(p[0], Y, p[1]), p[2], rng)
	for v: Array in [[41.6, -13.8, 0.0], [-27.0, -20.6, PI / 2], [23.6, 14.6, 0.0], [-41.4, 11.0, 0.0], [-22.8, -41.0, PI / 2]]:
		vent(k, Vector3(v[0], Y, v[1]), v[2], "neon_teal")
	# north-east: a long low stage off the ring street, straight into the bar that was alone there
	# (the way north to the gallery, x 36, stays open)
	k.mesa(Rect2(28.0, -22.0, 4.6, 2.4), Y, Y + 0.5, {"w": "bank", "e": "bank", "n": "ledge", "s": "ledge"}, "terrazzo", "poured", "neon_blue")
	# north-west: kerbs you slappy, a pad, then the rim of the bowl
	k.ledge(PackedVector3Array([Vector3(-42.0, Y, -20.0), Vector3(-36.6, Y, -20.0)]), 0.4, 0.7, "granite", "neon_teal")
	k.manual_pad(Vector3(-31.0, Y, -20.0), PI / 2, 2.2, 5.0, 0.28, "neon_teal")
	# south-east, along the bowl's outer rim, and the west walk
	k.manual_pad(Vector3(28.0, Y, 14.8), PI / 2, 2.2, 5.4, 0.28, "neon_blue")
	k.flat_rail(Vector3(33.4, Y, 14.8), Vector3(39.4, Y, 14.8), 0.45, "neon_blue")
	k.curbs([Vector3(-41.2, Y, -5.4), Vector3(-41.0, Y, -1.4), Vector3(-41.2, Y, 2.8), Vector3(-41.0, Y, 7.0)])
	for q: Array in [[-37.0, -41.6, 0.0], [-28.0, -41.6, 0.0], [43.2, -16.6, -PI / 2], [-43.6, 14.6, PI / 2]]:
		seat(k, Vector3(q[0], Y, q[1]), q[2])
	for q: Array in [[-32.5, -41.8, 0.0, "ad:ad_noodle"], [24.6, -20.6, 0.5, "ad:ad_noodle"], [42.6, 13.4, -PI / 2, "ad:ad_noodle"], [-43.4, 9.4, PI / 2, "ad:ad_noodle"]]:
		pillar(k, Vector3(q[0], Y, q[1]), q[2], q[3], "neon_teal")
	k.commit()


## Round the duel: grilles that breathe red, gold let into the stone from the ring to the parapet, power for the beacons.
## All flush, because the fight runs over it.
static func _heights(k: Kit) -> void:
	k.begin("LivedHeights")
	var c := Vector3(98.0, 6.0, -138.0)
	for i in 16:
		var a := TAU * (i + 0.5) / 16.0
		var d := Vector3(cos(a), 0, sin(a))
		var reach := minf(20.6 / maxf(absf(d.x), 0.001), 18.6 / maxf(absf(d.z), 0.001)) # to the edge of the terrace
		var from := c + d * 16.6
		if reach > 18.4:
			k.ribbon(PackedVector3Array([from + Vector3.UP * 0.009, c + d * (reach - 0.7) + Vector3.UP * 0.009]), 0.09, "brass")
		if i % 2 == 0 and reach > 19.4:
			vent(k, c + Basis(Vector3.UP, 0.2) * d * 18.4, -a + PI / 2, "neon_red")
	for z: float in [-157.2, -121.0]: # a band along the parapet, with its number let in at the corners
		k.ribbon(PackedVector3Array([Vector3(78.2, 6.009, z), Vector3(93.0 if z > -130.0 else 117.8, 6.009, z)]), 0.07, "brass")
		if z > -130.0:
			k.ribbon(PackedVector3Array([Vector3(103.0, 6.009, z), Vector3(117.8, 6.009, z)]), 0.07, "brass")
	for s: float in [-1.0, 1.0]:
		hose(k, [Vector3(98 + s * 18.4, 6.0, -154.8), Vector3(98 + s * 19.2, 6.0, -150.0), Vector3(98 + s * 18.9, 6.0, -144.0), Vector3(98 + s * 19.4, 6.0, -136.0), Vector3(98 + s * 19.0, 6.0, -131.0)], 0.03, "rubber")
	# under and beside the mega ramp
	var rng := RandomNumberGenerator.new()
	rng.seed = 72
	for p: Array in [[82.0, -84.0, 0.9], [84.4, -80.8, 0.6], [128.0, -84.0, 1.3], [134.0, -86.0, 1.0], [80.4, -90.6, 0.8], [146.0, -92.4, 0.8], [92.6, -97.0, 0.5]]:
		oil(k, Vector3(p[0], Y, p[1]), p[2], rng)
	for v: Array in [[82.6, -87.0, 0.0], [131.0, -82.0, PI / 2], [151.6, -94.0, 0.0]]:
		vent(k, Vector3(v[0], Y, v[1]), v[2], "neon_amber")
	cable_ramp(k, Vector3(104.0, Y, -78.6), Vector3(104.0, Y, -89.4))
	pillar(k, Vector3(79.6, Y, -102.6), PI / 2, "ad:ad_energy", "neon_red")
	pillar(k, Vector3(120.6, Y, -103.2), 0.0, "ad:ad_energy", "neon_amber")
	seat(k, Vector3(117.4, Y, -103.4), 0.0)
	k.commit()


## A black shine that nobody mopped, a stain gone into the stone round it, and the drips that lead away.
static func oil(k: Kit, at: Vector3, r: float, rng: RandomNumberGenerator) -> void:
	var blob := func(c: Vector3, rad: float, mat: String, lift: float) -> void:
		var turn := rng.randf() * TAU
		var a1 := rng.randf_range(0.1, 0.28)
		var a2 := rng.randf_range(0.05, 0.16)
		var ring: PackedVector3Array = []
		for i in 22:
			var a := TAU * i / 22.0
			var d := rad * (1.0 + a1 * sin(a * 2.0 + turn) + a2 * sin(a * 5.0 + turn * 3.0))
			ring.append(c + Vector3(cos(a) * d * 1.25, lift, sin(a) * d))
		for i in 22:
			k.tri(mat, c + Vector3.UP * lift, ring[i], ring[(i + 1) % 22], Vector3.UP, Vector3.UP, Vector3.UP, false)
	blob.call(at, r * 1.7, "tint_dark", 0.0044)
	blob.call(at, r * 1.3, "tint_dark", 0.0048)
	blob.call(at, r * 1.0, "tint_dark", 0.0052)
	# what still lies there is darker, in lobes: one round black disc read as a hole, and black metal drips as pebbles
	for i in 4:
		var a := i * 1.9 + rng.randf()
		var c := at + Vector3(cos(a), 0, sin(a)) * r * rng.randf_range(0.25, 0.75)
		var rad := r * rng.randf_range(0.07, 0.2)
		blob.call(c, rad * 1.6, "tint_dark", 0.0058 + i * 0.0001)
		blob.call(c, rad, "tint_dark", 0.0063 + i * 0.0001)
	var way := Vector3(1, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
	for i in 6:
		var c := at + way * (r * 1.3 + i * 0.34) + Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1))
		var rad := rng.randf_range(0.03, 0.09)
		blob.call(c, rad * 1.5, "tint_dark", 0.0058)
		blob.call(c, rad * 0.8, "tint_dark", 0.0062)


## A floor grille over a lit shaft: frame, bars, something burning a long way down.
static func vent(k: Kit, at: Vector3, yaw: float, glow: String) -> void:
	k.box(at + Vector3(0, 0.004, 0), Vector3(2.5, 0.008, 0.95), yaw, "ramp_steel", false)
	k.box(at + Vector3(0, 0.0055, 0), Vector3(2.32, 0.008, 0.78), yaw, "wax", false)
	var b := Basis(Vector3.UP, yaw)
	k.box(at + b * Vector3(0, 0.0062, 0), Vector3(2.2, 0.008, 0.1), yaw, glow, false)
	for i in 19:
		k.box(at + b * Vector3(-1.08 + i * 0.12, 0.0075, 0), Vector3(0.05, 0.009, 0.8), yaw, "ramp_steel", false)


static func hose(k: Kit, points: Array, r: float, mat: String) -> void:
	var pts: PackedVector3Array = []
	for i in points.size() - 1:
		var a: Vector3 = points[maxi(0, i - 1)]
		var b: Vector3 = points[i]
		var c: Vector3 = points[i + 1]
		var d: Vector3 = points[mini(points.size() - 1, i + 2)]
		for j in 7:
			pts.append(b.cubic_interpolate(c, a, d, j / 7.0) + Vector3.UP * r)
	pts.append((points[-1] as Vector3) + Vector3.UP * r)
	k.tube(pts, r, mat, false, 6)
	k.tube(PackedVector3Array([pts[-2], pts[-1]]), r * 1.6, "chrome", false, 6)


## Yellow and black, four centimetres high: wheels do not notice it.
static func cable_ramp(k: Kit, a: Vector3, b: Vector3) -> void:
	var d := (b - a).normalized()
	var o := Vector3.UP.cross(d) * 0.26
	var n := maxi(1, roundi(a.distance_to(b) / 0.9))
	for i in n:
		var p := a.lerp(b, (i + 0.03) / n)
		var q := a.lerp(b, (i + 0.97) / n)
		var up := Vector3.UP * 0.035
		for s: float in [-1.0, 1.0]:
			k.quad("hazard_flat" if i % 2 else "rubber", p + o * s, q + o * s, q + o * s * 0.45 + up, p + o * s * 0.45 + up, (o.normalized() * s * 0.25 + Vector3.UP).normalized(), false)
		k.quad("rubber", p - o * 0.45 + up, q - o * 0.45 + up, q + o * 0.45 + up, p + o * 0.45 + up, Vector3.UP, false)


## A slatted seat with a back on cast feet. The front edge grinds.
static func seat(k: Kit, at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	for i in 4:
		k.box(at + b * Vector3(0, 0.44, -0.16 + i * 0.12), Vector3(2.4, 0.04, 0.1), yaw, "lumber_new" if i == 2 else "lumber", false)
	for i in 3:
		k.box(at + b * Vector3(0, 0.6 + i * 0.13, -0.25 - i * 0.025), Vector3(2.4, 0.1, 0.035), yaw, "lumber", false)
	for x: float in [-0.95, 0.95]:
		k.box(at + b * Vector3(x, 0.21, 0.0), Vector3(0.07, 0.42, 0.42), yaw, "metal_dark", false)
		k.box(at + b * Vector3(x, 0.64, -0.3), Vector3(0.05, 0.5, 0.05), yaw, "metal_dark", false)
	k.box(at + b * Vector3(0, 0.44, 0.255), Vector3(2.4, 0.05, 0.03), yaw, "chrome", false)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.4, 0.46, 0.52)
	cs.shape = shape
	cs.position = Vector3(0, 0.23, 0)
	body.add_child(cs)
	body.position = at
	body.rotation.y = yaw
	k.add_node(body)
	k.register(PackedVector3Array([at + b * Vector3(-1.2, 0.47, 0.25), at + b * Vector3(1.2, 0.47, 0.25)]), "ledge")


## An information pillar: a screen on both faces, a lit hood, a printed strip nobody reads.
static func pillar(k: Kit, at: Vector3, yaw: float, ad: String, glow: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	k.box(at + Vector3(0, 0.07, 0), Vector3(1.7, 0.14, 0.62), yaw, "ramp_steel", false)
	k.box(at + Vector3(0, 1.3, 0), Vector3(1.5, 2.4, 0.34), yaw, "metal_dark", false)
	k.box(at + Vector3(0, 2.55, 0), Vector3(1.64, 0.1, 0.5), yaw, "ramp_steel", false)
	for s: float in [-1.0, 1.0]:
		var n := b * Vector3(0, 0, s)
		k.decal(ad, at + n * 0.176 + Vector3.UP * 1.82, n, Vector3.UP, 1.36, 0.76)
		k.box(at + n * 0.2 + Vector3.UP * 2.47, Vector3(1.3, 0.03, 0.05), yaw, glow, false)
		k.box(at + n * 0.172 + Vector3.UP * 1.0, Vector3(1.36, 0.6, 0.01), yaw, "ivory", false)
		for i in 5:
			k.box(at + n * 0.179 + b * Vector3(-0.1 * (i % 2), 0, 0) + Vector3.UP * (1.2 - i * 0.1), Vector3(1.1 - 0.2 * (i % 2), 0.035, 0.004), yaw, "ivory_dark", false)
	k.solid_box_only(at + Vector3(0, 1.3, 0), Vector3(lerpf(1.6, 0.6, absf(sin(yaw))), 2.6, lerpf(0.6, 1.6, absf(sin(yaw)))))
