## Walls that have been through something. The Yard's long backs are patched together from whatever was lying about, bay by
## bay; the banks of The Cut carry ladders, weep pipes, new pours, lamps and more paint. Visual only: collision is behind it.
const Kit := preload("res://world/skate_kit.gd")
const Dress := preload("res://world/parks/dress.gd")
const Grime := preload("res://world/parks/grime.gd")

## Bays from left to right as you face the wall: [width, what it is, material]. No two walls start alike.
const WALLS: Array = [
	[[2.2, "open", ""], [5.0, "sheets", "container_rust"], [1.7, "pipes", "metal_dark"], [4.7, "boards", "ply_dark"], [2.6, "shutter", "corrugated"], [4.6, "plates", "ramp_steel"], [1.4, "cabinet", "yard_dark"], [1.8, "open", ""]],
	[[4.8, "plates", "scrap"], [1.6, "cabinet", "yard_dark"], [4.6, "sheets", "container_blue"], [2.4, "open", ""], [4.8, "sheets", "corrugated"], [1.5, "pipes", "metal_dark"], [4.3, "boards", "ply_dark"]],
	[[1.6, "pipes", "metal_dark"], [4.6, "boards", "ply_dark"], [2.2, "open", ""], [4.7, "plates", "ramp_steel"], [2.8, "shutter", "corrugated"], [1.6, "cabinet", "yard_dark"], [4.8, "sheets", "container_rust"], [1.7, "open", ""]],
]


class Bay:
	var k: Kit
	var base: Vector3 ## foot of the wall, middle
	var u: Vector3
	var n: Vector3
	var yaw: float
	var h: float
	var rng := RandomNumberGenerator.new()

	func at(x: float, y: float, d: float) -> Vector3:
		return base + u * x + Vector3.UP * y + n * d

	## A box standing out from the wall from depth d0 to d1.
	func box(mat: String, x: float, y: float, w: float, tall: float, d0: float, d1: float) -> void:
		k.box(at(x, y, (d0 + d1) * 0.5), Vector3(w, tall, d1 - d0), yaw, mat, false)

	## The same, turned in the plane of the wall: nothing here was ever hung straight.
	func slab(mat: String, x: float, y: float, w: float, tall: float, d: float, turn: float) -> void:
		var r := u.rotated(n, turn) * w * 0.5
		var t := Vector3.UP.rotated(n, turn) * tall * 0.5
		var c := at(x, y, d)
		k.quad(mat, c - r + t, c + r + t, c + r - t, c - r - t, n, false)
		for s: Array in [[-r, t, -u], [r, t, u], [t, r, Vector3.UP], [-t, r, Vector3.DOWN]]:
			var a: Vector3 = c + (s[0] as Vector3)
			var e: Vector3 = s[1]
			k.quad(mat, a + e, a - e, a - e - n * d, a + e - n * d, s[2], false)

	func tube(points: Array, r: float, mat: String, sides: int = 7) -> void:
		var pts: PackedVector3Array = []
		for p: Vector3 in points:
			pts.append(at(p.x, p.y, p.z))
		k.tube(pts, r, mat, false, sides)

	## A dent beaten into sheet metal: a skin a hair above it whose normals sink toward the middle.
	func dent(mat: String, x: float, y: float, d: float, radius: float, depth: float) -> void:
		var spin := rng.randf() * TAU
		var ring := func(r: float, a: float) -> Array:
			var t := r / radius
			var pull := depth * 4.0 * t / radius * (1.0 - t * t) * (1.0 + 0.45 * sin(a * 3.0 + spin))
			var dir := u * cos(a) + Vector3.UP * sin(a)
			return [at(x, y, d) + dir * r * (1.0 + 0.12 * sin(a * 2.0 + spin)), (n - dir * pull).normalized()]
		for i in 4:
			for j in 14:
				var p: Array = ring.call(radius * i / 4.0, TAU * j / 14.0)
				var q: Array = ring.call(radius * (i + 1) / 4.0, TAU * j / 14.0)
				var r: Array = ring.call(radius * (i + 1) / 4.0, TAU * (j + 1) / 14.0)
				var s: Array = ring.call(radius * i / 4.0, TAU * (j + 1) / 14.0)
				k.tri(mat, p[0], q[0], r[0], p[1], q[1], r[1], false)
				if i > 0:
					k.tri(mat, p[0], r[0], s[0], p[1], r[1], s[1], false)

	func bolts(x: float, y: float, w: float, tall: float, d: float) -> void:
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 0.0, 1.0]:
				box("chrome", x + sx * (w * 0.5 - 0.06), y + sy * (tall * 0.5 - 0.07), 0.045, 0.045, d, d + 0.014)


## One long wall. `which` picks the order of bays.
static func wall(k: Kit, centre: Vector3, n: Vector3, width: float, height: float, which: int) -> void:
	var b := Bay.new()
	b.k = k
	b.n = n
	b.u = Vector3.UP.cross(n).normalized()
	b.yaw = atan2(n.x, n.z)
	b.base = centre - Vector3.UP * height * 0.5
	b.h = height
	b.rng.seed = 900 + which
	b.box("metal_dark", 0.0, height * 0.5, width, height, 0.0, 0.012)
	var x := -width * 0.5
	var bays: Array = WALLS[which % WALLS.size()]
	for i in bays.size():
		var w: float = bays[i][0]
		var mid := x + w * 0.5
		match String(bays[i][1]):
			"open": _open(b, mid, w)
			"sheets": _sheets(b, mid, w, bays[i][2])
			"plates": _plates(b, mid, w, bays[i][2])
			"boards": _boards(b, mid, w)
			"pipes": _pipes(b, mid, w)
			"shutter": _shutter(b, mid, w)
			"cabinet": _cabinet(b, mid, w, bays[i][2])
		if i > 0: # the seam: a rusting channel with cleats, never quite upright
			b.slab("scrap", x, height * 0.5, 0.13, height - 0.03, 0.085, b.rng.randf_range(-0.006, 0.006))
			for y: float in [0.5, height * 0.55, height - 0.4]:
				b.box("ramp_steel", x, y + b.rng.randf_range(-0.1, 0.1), 0.24, 0.12, 0.07, 0.1)
				b.box("chrome", x - 0.08, y, 0.035, 0.035, 0.1, 0.115)
				b.box("chrome", x + 0.08, y, 0.035, 0.035, 0.1, 0.115)
		x += w
	b.box("yard_dark", 0.0, 0.13, width, 0.26, 0.0, 0.11) # kerb and cap tie it together
	b.box("metal_dark", 0.0, height - 0.05, width, 0.1, 0.0, 0.12)


## Bare studs where the sheet has gone: cross braces, a dark hollow, the light of whoever is inside.
static func _open(b: Bay, x: float, w: float) -> void:
	b.box("inside", x, b.h * 0.5, w - 0.1, b.h - 0.3, 0.0, 0.016)
	b.box("neon_amber", x + w * 0.12, b.h * 0.36, 0.03, b.h * 0.42, 0.016, 0.018)
	for i in 3:
		b.box("lumber", x + (i - 1) * (w * 0.36), b.h * 0.5, 0.09, b.h - 0.3, 0.016, 0.09)
	for y: float in [0.9, 2.2]:
		b.box("lumber", x, y, w - 0.12, 0.09, 0.016, 0.075)
	b.tube([Vector3(-w * 0.44 + x, 0.35, 0.1), Vector3(w * 0.44 + x, b.h - 0.4, 0.1)], 0.028, "container_rust", 5)
	b.tube([Vector3(-w * 0.44 + x, b.h - 0.4, 0.1), Vector3(w * 0.44 + x, 0.35, 0.1)], 0.028, "container_rust", 5)
	# what is left of the sheet, torn off along the top
	var left := -w * 0.5 + 0.06
	while left < w * 0.5 - 0.1:
		var step := b.rng.randf_range(0.18, 0.4)
		b.box("corrugated", x + left + step * 0.5, b.h - 0.12 - b.rng.randf_range(0.1, 0.32), step, 0.62, 0.05, 0.062)
		left += step


static func _lamp(b: Bay, x: float, y: float) -> void:
	b.box("metal_dark", x, y + 0.13, 0.34, 0.1, 0.0, 0.24)
	b.box("lamp", x, y + 0.04, 0.24, 0.1, 0.03, 0.2)
	for i in 4:
		b.box("hazard_flat", x - 0.13 + i * 0.087, y + 0.02, 0.014, 0.17, 0.03, 0.215)
	_cone(b.k, func(lat: float, down: float) -> Vector3: return b.at(x + lat, y - down, 0.12), b.n, 2.3, 2.7)


## Container sheet in two heights that never met: laps, a strip of another colour, dents where things hit it.
static func _sheets(b: Bay, x: float, w: float, mat: String) -> void:
	var cut := b.h * b.rng.randf_range(0.6, 0.72)
	b.box(mat, x, cut * 0.5, w, cut, 0.012, 0.04)
	b.box("corrugated" if mat != "corrugated" else "container_blue", x, (cut + b.h) * 0.5, w, b.h - cut, 0.012, 0.055)
	b.box("chrome", x, cut, w, 0.02, 0.055, 0.062)
	for i in 3:
		b.dent(mat, x + b.rng.randf_range(-0.36, 0.36) * w, b.rng.randf_range(0.6, cut - 0.5), 0.042, b.rng.randf_range(0.3, 0.55), b.rng.randf_range(0.08, 0.15))
	b.slab("scrap", x + w * 0.33, cut + 0.1, 0.9, 0.6, 0.066, 0.09)
	b.bolts(x + w * 0.33, cut + 0.1, 0.8, 0.5, 0.066)
	_piece(b, x, w, cut * 0.52 + 0.1, 0.05)


## Flat plate, riveted: some new, some off a ship, each at its own angle.
static func _plates(b: Bay, x: float, w: float, mat: String) -> void:
	b.box(mat, x, b.h * 0.5, w, b.h, 0.012, 0.035)
	var other := "scrap" if mat != "scrap" else "ramp_steel"
	for p: Array in [[-0.3, 0.84, 1.3, 0.8, 0.04], [0.28, 0.2, 1.5, 0.9, -0.03], [0.4, 0.78, 0.8, 1.1, 0.02]]:
		var px := x + float(p[0]) * w
		var py := clampf(float(p[1]) * b.h, 0.7, b.h - 0.6)
		b.slab(other, px, py, p[2], p[3], 0.05, p[4])
		b.bolts(px, py, p[2], p[3], 0.05)
	for i in 4:
		b.dent(mat, x + b.rng.randf_range(-0.38, 0.38) * w, b.rng.randf_range(0.6, b.h - 0.6), 0.037, b.rng.randf_range(0.28, 0.6), b.rng.randf_range(0.08, 0.16))
	for i in 5: # weld lines and grind marks
		b.slab("scar", x + b.rng.randf_range(-0.4, 0.4) * w, b.rng.randf_range(0.5, 1.4), b.rng.randf_range(0.3, 1.1), 0.012, 0.038, b.rng.randf_range(-0.3, 0.3))
	_piece(b, x, w, b.h * 0.5, 0.058)


## Scaffold boards laid flat, no two the same wood, a few gone.
static func _boards(b: Bay, x: float, w: float) -> void:
	var y := 0.28
	var i := 0
	while y < b.h - 0.2:
		var tall := b.rng.randf_range(0.2, 0.29)
		if b.rng.randf() > 0.07:
			b.slab(["lumber", "ply_b", "ply_dark", "ply_a", "ply_dark", "ply_dark", "ply_b"][i % 7], x + b.rng.randf_range(-0.03, 0.03), y + tall * 0.5, w - b.rng.randf_range(0.0, 0.12), tall - 0.018, b.rng.randf_range(0.03, 0.042), b.rng.randf_range(-0.004, 0.004))
			for s: float in [-0.42, -0.02, 0.41]:
				b.box("wax", x + s * w, y + tall * 0.5, 0.022, 0.022, 0.04, 0.046)
		y += tall
		i += 1
	_piece(b, x, w, b.h * 0.47, 0.052)
	b.slab("lumber_new", x - w * 0.28, b.h - 0.62, 1.5, 0.2, 0.062, 0.16)


## Downpipe, conduit and the lamp they feed.
static func _pipes(b: Bay, x: float, w: float) -> void:
	b.box("yard_dark", x, b.h * 0.5, w, b.h, 0.012, 0.04)
	b.tube([Vector3(x - w * 0.22, b.h, 0.14), Vector3(x - w * 0.22, 0.75, 0.14), Vector3(x - w * 0.16, 0.55, 0.16), Vector3(x + w * 0.02, 0.45, 0.2)], 0.075, "container_rust", 9)
	for y: float in [1.1, 2.3, 3.5]:
		b.box("ramp_steel", x - w * 0.22, y, 0.2, 0.05, 0.04, 0.23)
	b.tube([Vector3(x + w * 0.2, b.h, 0.07), Vector3(x + w * 0.2, 1.5, 0.07)], 0.025, "ramp_steel", 6)
	b.box("ramp_steel", x + w * 0.2, 1.36, 0.26, 0.34, 0.04, 0.13)
	b.box("neon_red", x + w * 0.2, 1.42, 0.04, 0.04, 0.13, 0.14)
	b.slab("rubble", x + w * 0.02, 0.36, 0.8, 0.12, 0.045, 0.0)
	_lamp(b, x + w * 0.02, b.h - 0.75)


static func _shutter(b: Bay, x: float, w: float) -> void:
	b.box("corrugated", x, b.h * 0.44, w, b.h * 0.88, 0.012, 0.03)
	for i in int(b.h * 0.8 / 0.16):
		b.box("ramp_steel" if i % 9 else "scrap", x, 0.4 + i * 0.16, w - 0.3, 0.125, 0.03, 0.055)
	b.box("metal_dark", x, b.h * 0.86, w - 0.1, 0.34, 0.012, 0.13)
	b.box("hazard", x, 0.34, w - 0.3, 0.16, 0.055, 0.062)
	b.dent("ramp_steel", x - 0.3, 1.3, 0.057, 0.62, 0.17)
	b.k.decal("tag:tag_rival", b.at(x + 0.1, b.h * 0.47, 0.066), b.n, Vector3.UP, w - 0.5, (w - 0.5) * 0.431)
	b.k.label("DOCK 9", b.at(x, b.h * 0.86, 0.14), Vector3(0, b.yaw, 0), 0.0022, Color(0.95, 0.7, 0.3))


static func _cabinet(b: Bay, x: float, w: float, mat: String) -> void:
	b.box(mat, x, b.h * 0.5, w, b.h, 0.012, 0.05)
	b.box("ramp_steel", x, 1.25, w * 0.62, 1.3, 0.05, 0.2)
	b.box("metal_dark", x, 1.25, 0.012, 1.24, 0.2, 0.204)
	for i in 4:
		b.box("metal_dark", x - w * 0.15, 1.62 + i * 0.055, w * 0.2, 0.022, 0.2, 0.206)
	b.slab("hazard_flat", x + w * 0.15, 1.5, 0.2, 0.2, 0.207, PI / 4)
	for i in 3:
		b.tube([Vector3(x + (i - 1) * 0.14, 1.9, 0.12), Vector3(x + (i - 1) * 0.14, b.h, 0.1)], 0.022, "wax" if i != 1 else "yard_rail", 5)
	b.k.decal("ad:ad_wanted", b.at(x, b.h - 0.95, 0.056), b.n, Vector3.UP, 0.72, 1.28)


static func _piece(b: Bay, x: float, w: float, y: float, d: float) -> void:
	for t: Dictionary in b.k.city.get("tag_spots"): # the turf war has that bay
		if (t.pos as Vector3).distance_to(b.at(x, y, 0.0)) < 3.0:
			return
	var wide := minf(w - 0.35, (b.h - 0.5) * 2.2)
	b.k.decal("tag:tag_rival" if b.rng.randf() < 0.8 else "tag:tag_shoe", b.at(x + b.rng.randf_range(-0.08, 0.08), y, d), b.n, Vector3.UP, wide, wide * 0.431)


# ------------------------------------------------------------------ The Cut

## Both banks between the murals: later pours, ladders, weep pipes, lamps at the rim, and paint wherever an arm could reach.
static func banks(k: Kit) -> void:
	k.begin("CutPatched")
	var bank := Kit.arc_profile(5.0, 5.15)
	var rng := RandomNumberGenerator.new()
	rng.seed = 611
	for side: float in [-1.0, 1.0]:
		var taken: Array = [] # [z, half width]
		for m: Array in Grime.MURALS:
			if m[0] == side:
				taken.append([float(m[1]), 5.8])
		for o: Array in Grime.OUTFALLS:
			if o[0] == side:
				taken.append([float(o[1]), 1.2])
		for z: float in [-145.0, -84.0, 2.0, 80.0, 140.0]:
			taken.append([z + (9.0 if side < 0 else 0.0), 4.4])
		if side > 0.0:
			for r: float in Grime.ROLL_INS:
				taken.append([r, 3.4])
		for z: float in [-60.0, 60.0]:
			taken.append([z, 12.5])
		var free := func(z: float, half: float) -> bool:
			for t: Array in taken:
				if absf(z - float(t[0])) < half + float(t[1]):
					return false
			return absf(z) < 153.0 - half
		var set_in := func(z: float, half: float) -> bool: # clear of what is built into the wall
			for o: Array in Grime.OUTFALLS:
				if o[0] == side and absf(z - float(o[1])) < half + 1.3:
					return false
			return Grime._clear(side, z, half)
		var yaw := -side * PI / 2
		var foot := func(z: float) -> Vector3:
			return Vector3(Grime.CX + side * Grime.HX, Grime.FLOOR, z)
		var i := 0
		var z := -152.0
		while z < 152.0:
			var w: float = [5.4, 3.4, 6.2, 4.2][i % 4]
			if free.call(z, w * 0.5):
				var lo: float = [2.3, 3.7, 2.0, 3.2][(i + 1) % 4]
				Dress.patch(k, "tag:tag_rival", foot.call(z), yaw, bank, lo, lo + w * 0.431, -w * 0.5, w * 0.5, 0.0165)
				taken.append([z, w * 0.5])
				i += 1
				z += w + rng.randf_range(0.6, 3.0)
			else:
				z += 0.7
		# newer pours let into the old wall, their formwork never lined up
		z = -150.0
		while z < 150.0:
			var w := rng.randf_range(1.6, 4.4)
			var s := rng.randf_range(3.6, 5.6)
			if set_in.call(z, w * 0.5):
				Dress.patch(k, "concrete_dark", foot.call(z), yaw, bank, s, minf(7.9, s + rng.randf_range(0.9, 2.6)), -w * 0.5, w * 0.5, 0.006)
			z += w + rng.randf_range(5.0, 14.0)
		for m: Array in Grime.MURALS:
			if m[0] == side:
				_ladder(k, bank, foot.call(float(m[1]) + 6.6), yaw)
		z = -147.0
		while z < 150.0:
			if not Grime._under_bridge(z, 1.0):
				_weep(k, bank, foot.call(z), yaw, 4.9 + 0.5 * sin(z))
			z += 7.3
		z = -141.0
		while z < 150.0:
			if not Grime._under_bridge(z, 1.0) and Grime._clear(side, z, 1.0):
				_rim_lamp(k, bank, foot.call(z), yaw)
			z += 25.5
	k.commit()


static func _ladder(k: Kit, bank: PackedVector2Array, foot: Vector3, yaw: float) -> void:
	for lat: float in [-0.24, 0.24]:
		var pts: PackedVector3Array = []
		for i in 9:
			pts.append(Dress.point(foot, yaw, bank, 4.3 + i * 0.45, lat, 0.1))
		k.tube(pts, 0.022, "container_rust", false, 5)
	for i in 12:
		var s := 4.4 + i * 0.3
		k.tube(PackedVector3Array([Dress.point(foot, yaw, bank, s, -0.24, 0.1), Dress.point(foot, yaw, bank, s, 0.24, 0.1)]), 0.016, "container_rust", false, 5)
	Dress.patch(k, "px:stain", foot, yaw, bank, 2.6, 4.6, -0.6, 0.6, 0.0125)


static func _weep(k: Kit, bank: PackedVector2Array, foot: Vector3, yaw: float, s: float) -> void:
	var n := Dress.normal(yaw, bank, s)
	var p := Dress.point(foot, yaw, bank, s, 0.0, 0.0)
	k.tube(PackedVector3Array([p, p + n * 0.09]), 0.07, "container_rust", false, 8)
	k.tube(PackedVector3Array([p + n * 0.088, p + n * 0.092]), 0.05, "wax", false, 8)
	Dress.patch(k, "px:stain", foot, yaw, bank, s - 2.4, s - 0.04, -0.34, 0.34, 0.0128)


## A caged bulkhead under the rim and what it shows of the wall.
static func _rim_lamp(k: Kit, bank: PackedVector2Array, foot: Vector3, yaw: float) -> void:
	var p := Dress.point(foot, yaw, bank, 7.45, 0.0, 0.0)
	var n := Dress.normal(yaw, bank, 7.45)
	k.box(p + n * 0.06 + Vector3(0, 0.1, 0), Vector3(0.12, 0.09, 0.42), 0.0, "ramp_steel", false)
	k.box(p + n * 0.05, Vector3(0.08, 0.07, 0.26), 0.0, "lamp_cool", false)
	_cone(k, func(lat: float, down: float) -> Vector3: return Dress.point(foot, yaw, bank, 7.4 - down, lat, 0.024), n, 3.4, 4.2, 0.68)


## Light down a wall from a lamp: a fan that is brightest under the shade and soft along both sides. Every row spans the
## pool picture from rim to rim, so it has no edge.
static func _cone(k: Kit, on: Callable, n: Vector3, half: float, drop: float, from: float = 0.42) -> void:
	var rows := 10
	for i in rows:
		var a := float(i) / rows
		var b := float(i + 1) / rows
		var wa := half * lerpf(0.1, 1.0, pow(a, 0.7))
		var wb := half * lerpf(0.1, 1.0, pow(b, 0.7))
		var ra := lerpf(from, 1.0, a) # not from the middle of the picture: close up that was a sheet of yellow
		var rb := lerpf(from, 1.0, b)
		var ua := sqrt(1.0 - ra * ra) * 0.5
		var ub := sqrt(1.0 - rb * rb) * 0.5
		for s: float in [-1.0, 1.0]:
			var top := Vector2(0.5, 0.5 + ra * 0.5)
			var low := Vector2(0.5, 0.5 + rb * 0.5)
			k.tri("pool", on.call(0.0, drop * a), on.call(s * wa, drop * a), on.call(s * wb, drop * b), n, n, n, false, top, top + Vector2(s * ua, 0), low + Vector2(s * ub, 0))
			k.tri("pool", on.call(0.0, drop * a), on.call(s * wb, drop * b), on.call(0.0, drop * b), n, n, n, false, top, low + Vector2(s * ub, 0), low)
