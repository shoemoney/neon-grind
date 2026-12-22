## The Razorback: a boar's head welded out of scrap plate over the mouth of the Hog's Throat.
## Its upper head hangs overhead, the lower jaw lies open on the ground, so you skate in between the teeth.
## Visual, apart from two slim boxes in the jaw. Everything merges into the Yard's materials.
const Kit := preload("res://world/skate_kit.gd")
## Stations from the back of the skull to the snout: [z, half width, under, over, how square the section is]
const HEAD: Array = [
	[1.3, 1.75, 3.75, 5.55, 0.8], [0.5, 2.2, 3.55, 6.2, 0.8], [-0.4, 2.35, 3.45, 6.55, 0.75], [-1.3, 2.2, 3.4, 6.5, 0.72],
	[-2.1, 1.85, 3.34, 6.0, 0.7], [-2.9, 1.32, 3.26, 5.3, 0.68], [-3.7, 1.0, 3.16, 4.72, 0.66], [-4.5, 0.8, 3.06, 4.32, 0.66], [-5.2, 0.66, 3.0, 4.06, 0.7]]
const AROUND := 14


static func build(k: Kit, m: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2089
	_shell(k, m, rng)
	_face(k, m)
	_snout(k, m)
	_crest(k, m, rng)
	_teeth(k, m)
	_jaw(k, m, rng)
	_rig(k, m)


static func _ring(m: Vector3, e: Array, grow: float = 0.0) -> PackedVector3Array:
	var out: PackedVector3Array = []
	for j in AROUND:
		var a := TAU * (j + 0.5) / AROUND
		var cx := signf(cos(a)) * pow(absf(cos(a)), float(e[4]))
		var cy := signf(sin(a)) * pow(absf(sin(a)), float(e[4]))
		# the skull narrows toward the brow: a boar is wedge-shaped, not a barrel
		var pinch := 1.0 - 0.34 * maxf(0.0, cy)
		out.append(m + Vector3(cx * (float(e[1]) * pinch + grow), lerpf(float(e[2]) - grow, float(e[3]) + grow, cy * 0.5 + 0.5), e[0]))
	return out


## Shingled plates over a dark inner shell. Each plate laps over the one behind it and stands proud by its own amount.
static func _shell(k: Kit, m: Vector3, rng: RandomNumberGenerator) -> void:
	var rings: Array = []
	var inner: Array = []
	for e: Array in HEAD:
		rings.append(_ring(m, e))
		inner.append(_ring(m, e, -0.09))
	for i in rings.size() - 1:
		for j in AROUND:
			var l := (j + 1) % AROUND
			var a: Vector3 = rings[i][j]
			var b: Vector3 = rings[i][l]
			var c: Vector3 = rings[i + 1][l]
			var d: Vector3 = rings[i + 1][j]
			var axis := m + Vector3(0, lerpf(HEAD[i][2], HEAD[i][3], 0.45), (a.z + d.z) * 0.5 - m.z)
			var n := (c - a).cross(d - b).normalized()
			var mid := (a + b + c + d) * 0.25
			if n.dot(mid - axis) < 0.0:
				n = -n
			k.quad("metal_dark", inner[i][j], inner[i][l], inner[i + 1][l], inner[i + 1][j], n, false)
			if _is_eye(i, j):
				continue
			# butt gaps along the sides, a lap toward the back
			var u := (b - a) * rng.randf_range(0.015, 0.05)
			var lap := (a - d) * rng.randf_range(0.04, 0.16)
			var skew := (b - a).normalized() * rng.randf_range(-0.05, 0.05)
			var tone: String = ["scrap", "container_rust", "scrap", "ramp_steel", "scrap", "container_rust", "scrap"][(i * 5 + j * 3 + rng.randi() % 2) % 7]
			var t := rng.randf_range(0.035, 0.1)
			k.plate(tone, a + u + lap + skew, b - u + lap + skew, c - u, d + u, n, t)
			# weld bead where it was tacked down
			if rng.randf() < 0.65:
				var w: PackedVector3Array = []
				for s in 7:
					w.append((d + u).lerp(c - u, s / 6.0) + n * (t + 0.004) + Vector3(0, rng.randf_range(-0.012, 0.012), rng.randf_range(-0.012, 0.012)))
				k.tube(w, 0.022, "ramp_steel", false, 4)
	# close the back of the skull
	var back: PackedVector3Array = rings[0]
	for j in AROUND:
		k.tri("metal_dark", m + Vector3(0, 4.6, 1.35), back[j], back[(j + 1) % AROUND], Vector3.BACK, Vector3.BACK, Vector3.BACK, false)


## Plates left out for the eye sockets: upper sides, just behind the start of the muzzle.
static func _is_eye(i: int, j: int) -> bool:
	return i == 4 and (j == 1 or j == 5)


static func _face(k: Kit, m: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		var n := Vector3(s * 0.46, -0.06, -0.89).normalized()
		var eye := m + Vector3(s * 1.5, 5.32, -2.62)
		var u := n.cross(Vector3.UP).normalized()
		var v := u.cross(n).normalized()
		# socket: a dished cone from a wheel rim, lit from the bottom, with a lamp and a slit iris
		var rim: PackedVector3Array = []
		var deep: PackedVector3Array = []
		for i in 16:
			var a := TAU * i / 16.0
			var o := u * cos(a) * 0.44 + v * sin(a) * 0.36
			rim.append(eye + o + n * 0.14)
			deep.append(eye + o * 0.62 - n * 0.06)
		for i in 16:
			var l := (i + 1) % 16
			var inn := (eye - (rim[i] + rim[l]) * 0.5).normalized()
			k.quad("wax", rim[i], rim[l], deep[l], deep[i], (inn + n).normalized(), false)
			k.tri("ember", eye - n * 0.05, deep[i], deep[l], n, n, n, false)
		k.tube(rim, 0.07, "chrome", true, 7)
		for i: int in [0, 4, 8, 12]: # wheel nuts
			k.box(eye + (rim[i] - eye) * 1.03 + n * 0.05, Vector3(0.07, 0.07, 0.07), 0.6, "chrome", false)
		k.quad("neon_amber", eye - n * 0.02 + v * 0.2 - u * 0.045, eye - n * 0.02 + v * 0.2 + u * 0.045, eye - n * 0.02 - v * 0.2 + u * 0.045, eye - n * 0.02 - v * 0.2 - u * 0.045, n, false)
		# brow: two heavy lapped plates that cut across the top of the eye and make it scowl
		var inside := -u * s
		for layer in 2:
			var up := v * (0.27 + layer * 0.2)
			var a := eye + inside * 0.66 + up - v * 0.42 + n * 0.28
			var b := eye - inside * 0.7 + up + v * 0.16 + n * 0.12
			k.plate("container_rust" if layer else "scrap", a, b, b + v * 0.34 - n * 0.24, a + v * 0.36 - n * 0.2, (n + v * 0.45).normalized(), 0.1)
		# cheek: three fanned plates, like a fender rolled over itself, down to the jaw hinge
		for i in 3:
			var top := m + Vector3(s * (1.72 + i * 0.16), 4.55 - i * 0.42, -1.75 + i * 0.36)
			var cn := Vector3(s * 0.86, -0.1, -0.5).normalized()
			var along := Vector3(s * 0.32, -0.12, 0.95).normalized()
			var drop := Vector3(s * 0.12, -0.56, -0.1)
			k.plate(["scrap", "ramp_steel", "container_rust"][i], top, top + along * (1.5 - i * 0.2), top + along * (1.32 - i * 0.2) + drop, top + drop - along * 0.12, cn, 0.07)
		# ear: a folded car door, torn along one edge
		var root := m + Vector3(s * 1.28, 6.0, 0.05)
		var tip := root + Vector3(s * 1.25, 1.35, 0.75)
		var fold := root + Vector3(s * 0.62, 0.42, -0.34)
		var outer := root + Vector3(s * 0.98, -0.32, 0.42)
		var notch := outer.lerp(tip, 0.45) + Vector3(-s * 0.16, 0.05, 0)
		for f: float in [1.0, -1.0]:
			var en := Vector3(s * 0.25, 0.3, -1.0).normalized() * f
			var push := en * 0.03
			k.tri("container_rust", root + push, fold + push, tip + push, en, en, en, false)
			k.tri("scrap", fold + push, notch + push, tip + push, en, en, en, false)
			k.tri("scrap", fold + push, outer + push, notch + push, en, en, en, false)
		k.tube(PackedVector3Array([root, fold, outer]), 0.05, "metal_dark", false, 5)
		k.tube(PackedVector3Array([root, tip]), 0.04, "ramp_steel", false, 5)
	# a cracked number plate across the forehead
	var fp := m + Vector3(0, 5.72, -2.32)
	var fn := Vector3(0, 0.55, -0.84).normalized()
	k.plate("poured", fp + Vector3(0.52, 0.14, 0.1), fp + Vector3(-0.5, 0.2, 0.12), fp + Vector3(-0.54, -0.18, -0.14), fp + Vector3(0.48, -0.22, -0.16), fn, 0.09)


## Muzzle folds from exhaust pipe, then the disc: a flanged plate with a fat rim and two nostrils you can see into.
static func _snout(k: Kit, m: Vector3) -> void:
	for i in 4:
		var e: Array = [-4.3 - i * 0.3, 0.8 - 0.03 * i, 3.06 - 0.02 * i, 4.4 - 0.1 * i, 0.72]
		var ring := _ring(m, e, 0.05)
		k.tube(ring, 0.085 + 0.012 * (i % 2), "scrap" if i % 2 else "metal_dark", true, 6)
	var n := Vector3(0, 0.16, -1.0).normalized()
	var c := m + Vector3(0, 3.55, -5.5)
	var up := Vector3(0, 1.0, 0.16).normalized()
	var disc: PackedVector3Array = []
	var back: PackedVector3Array = []
	for i in 24:
		var a := TAU * i / 24.0
		# wider than tall, with a dent in the top edge
		var r := Vector2(cos(a) * 0.82, sin(a) * 0.6 - 0.12 * maxf(0.0, sin(a)) * exp(-pow(cos(a) * 3.2, 2.0)))
		disc.append(c + Vector3.RIGHT * r.x + up * r.y)
		back.append(c + Vector3.RIGHT * r.x * 0.86 + up * r.y * 0.86 - n * 0.42)
	for i in 24:
		var l := (i + 1) % 24
		var side := ((disc[i] + disc[l]) * 0.5 - c).normalized()
		k.quad("container_rust", disc[i], disc[l], back[l], back[i], side, false)
		k.tri("scrap", c + n * 0.05, disc[i], disc[l], n, (n + side * 0.4).normalized(), (n + side * 0.4).normalized(), false)
	k.tube(disc, 0.085, "scrap", true, 8)
	for s: float in [-1.0, 1.0]:
		# nostril: a slanted tail pipe, dark inside with a coal at the bottom
		var at := c + Vector3(s * 0.34, -0.06, 0) + n * 0.07
		var hole: PackedVector3Array = []
		var far: PackedVector3Array = []
		for i in 14:
			var a := TAU * i / 14.0
			var q := Vector2(cos(a) * 0.085, sin(a) * 0.2 + cos(a * 2.0) * 0.03).rotated(-s * 0.85)
			hole.append(at + Vector3.RIGHT * q.x + up * q.y + n * 0.05)
			far.append(at + (Vector3.RIGHT * q.x + up * q.y) * 0.7 - n * 0.01)
		for i in 14:
			var l := (i + 1) % 14
			k.quad("wax", hole[i], hole[l], far[l], far[i], (at - hole[i]).normalized(), false)
			k.tri("wax", at - n * 0.005, far[i], far[l], n, n, n, false)
		k.tube(hole, 0.032, "metal_dark", true, 5)
	# bolts round the flange
	for i in range(1, 24, 3):
		k.box(c + (disc[i] - c) * 0.84 + n * 0.07, Vector3(0.075, 0.075, 0.05), 0.0, "chrome", false)
	# bridge plates down the muzzle
	for i in 3:
		var z := -2.75 - i * 0.78
		var y := 5.32 - i * 0.4
		k.plate(["container_rust", "scrap", "ramp_steel"][i], m + Vector3(0.44, y, z + 0.5), m + Vector3(-0.44, y, z + 0.5), m + Vector3(-0.34, y - 0.33, z - 0.42), m + Vector3(0.34, y - 0.33, z - 0.42), Vector3(0, 0.93, -0.36).normalized(), 0.12)


## The razor back: leaf springs and rebar, tallest over the brow, swept toward the tail.
static func _crest(k: Kit, m: Vector3, rng: RandomNumberGenerator) -> void:
	for i in 26:
		var t := i / 25.0
		var z := lerpf(-2.0, 1.5, t)
		var y := 6.5 - 2.4 * pow(absf(t - 0.38), 1.7)
		var tall := lerpf(0.8, 1.15, sin(t * PI)) * rng.randf_range(0.75, 1.1)
		var side := -1.0 if i % 2 else 1.0 # parted down the middle: the Hogback rail runs through it
		var base := m + Vector3(side * rng.randf_range(0.3, 0.46), y - 0.28, z)
		var lean := Vector3(side * rng.randf_range(0.3, 0.6), 1.0, 0.6 + t * 0.5).normalized()
		k.taper(PackedVector3Array([base, base + lean * tall * 0.5, base + (lean + Vector3(0, -0.12, 0.3)) * tall]), PackedFloat32Array([0.07, 0.05, 0.006]), ["ramp_steel", "container_rust", "metal_dark"][i % 3], 5)


static func _tooth(k: Kit, at: Vector3, dir: Vector3, length: float, wide: float) -> void:
	k.taper(PackedVector3Array([at, at + dir * length * 0.5, at + (dir + Vector3(0, 0, -0.12)) * length]), PackedFloat32Array([wide, wide * 0.8, 0.008]), "ivory", 5)


static func _teeth(k: Kit, m: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([m + Vector3(s * 0.56, 3.05, -5.2), m + Vector3(s * 0.8, 3.14, -4.0), m + Vector3(s * 1.15, 3.3, -2.6), m + Vector3(s * 1.7, 3.5, -1.2)]), 0.1, "container_rust", false, 6)
		for i in 8:
			var t := i / 7.0
			var at := m + Vector3(s * lerpf(0.6, 1.62, t * t), 3.06 + 0.4 * t, lerpf(-5.0, -1.4, t))
			_tooth(k, at, Vector3(s * 0.12, -1, 0).normalized(), [0.34, 0.24, 0.3, 0.42, 0.26, 0.32, 0.22, 0.28][i], 0.1)
		# whetter: the short upper tusk that keeps the long one sharp
		_curve(k, [m + Vector3(s * 0.8, 3.4, -4.2), m + Vector3(s * 1.35, 3.12, -4.6), m + Vector3(s * 1.62, 3.5, -4.85), m + Vector3(s * 1.5, 4.0, -4.85)], 0.2, 0.02, 10)


## Tusk through four points, thick at the root, banded with steel.
static func _curve(k: Kit, c: Array, r0: float, r1: float, n: int) -> void:
	var pts: PackedVector3Array = []
	var radii: PackedFloat32Array = []
	for i in n + 1:
		var u := i / float(n) * 3.0
		var q := mini(int(u), 2)
		pts.append((c[q] as Vector3).cubic_interpolate(c[q + 1], c[q - 1] if q > 0 else (c[0] as Vector3) * 2.0 - (c[1] as Vector3), c[q + 2] if q < 2 else (c[3] as Vector3) * 2.0 - (c[2] as Vector3), u - q))
		radii.append(lerpf(r0, r1, pow(i / float(n), 1.3)))
	k.taper(pts, radii, "ivory", 9)
	for i in range(4, n - 3, 3): # growth rings
		k.tube(PackedVector3Array([pts[i], pts[i].lerp(pts[i + 1], 0.16)]), radii[i] * 1.03, "ivory_dark", false, 9)
	k.tube(PackedVector3Array([pts[0], pts[1]]), r0 * 1.22, "metal_dark", false, 9)
	k.tube(PackedVector3Array([pts[2], pts[2].lerp(pts[3], 0.35)]), radii[2] * 1.12, "container_rust", false, 9)


## Lower jaw, dropped open on the ground: a beam of plates down each side with the big tusks rising from it.
static func _jaw(k: Kit, m: Vector3, rng: RandomNumberGenerator) -> void:
	for s: float in [-1.0, 1.0]:
		var line: Array = [Vector3(s * 2.5, 3.15, 0.5), Vector3(s * 2.95, 1.95, -0.7), Vector3(s * 3.05, 1.05, -2.1), Vector3(s * 2.85, 0.62, -3.5), Vector3(s * 2.45, 0.5, -4.5)]
		for i in line.size() - 1:
			var a: Vector3 = m + line[i]
			var b: Vector3 = m + line[i + 1]
			var deep := lerpf(0.75, 0.42, i / 3.0)
			var lo := Vector3(0, -deep, 0.1)
			var tone: String = ["ramp_steel", "scrap", "container_rust", "scrap"][i]
			var out := Vector3(s, 0.1, -0.15).normalized()
			var wide := Vector3(-s * 0.36, 0, 0)
			a.y = maxf(a.y, m.y + 0.3)
			var fa := Vector3(a.x, maxf(m.y, a.y + lo.y), a.z)
			var fb := Vector3(b.x, maxf(m.y, b.y + lo.y), b.z)
			k.plate(tone, a, b, fb, fa, out, 0.07 + 0.02 * i)
			k.plate("metal_dark", a + wide, b + wide, fb + wide, fa + wide, -out, 0.04, false)
			k.plate("container_rust" if i % 2 else "scrap", a, b, b + wide, a + wide, Vector3(0, 0.95, -0.3).normalized(), 0.05)
			k.tube(PackedVector3Array([a + out * 0.08, b + out * 0.08]), 0.05, "ramp_steel", false, 5)
			for j in 3:
				var p := a.lerp(b, (j + 0.5) / 3.0) + wide * 0.5
				if i > 0:
					_tooth(k, p, Vector3(s * 0.1, 1, -0.1).normalized(), rng.randf_range(0.2, 0.36), 0.09)
		# hinge: a brake disc and pin
		var hub := m + Vector3(s * 2.72, 3.2, 0.45)
		k.tube(PackedVector3Array([hub - Vector3(s * 0.12, 0, 0), hub + Vector3(s * 0.12, 0, 0)]), 0.42, "ramp_steel", false, 16)
		for e: float in [-0.121, 0.121]:
			for i in 16:
				k.tri("ramp_steel", hub + Vector3(s * e, 0, 0), hub + Vector3(s * e, cos(TAU * i / 16.0) * 0.42, sin(TAU * i / 16.0) * 0.42), hub + Vector3(s * e, cos(TAU * (i + 1) / 16.0) * 0.42, sin(TAU * (i + 1) / 16.0) * 0.42), Vector3(signf(e) * s, 0, 0), Vector3(signf(e) * s, 0, 0), Vector3(signf(e) * s, 0, 0), false)
		k.tube(PackedVector3Array([hub, hub + Vector3(s * 0.3, 0, 0)]), 0.13, "chrome", false, 10)
		# the great tusk: out of the jaw, round the muzzle, back over it
		_curve(k, [m + Vector3(s * 2.5, 0.75, -4.15), m + Vector3(s * 3.35, 1.7, -4.95), m + Vector3(s * 3.3, 3.5, -5.3), m + Vector3(s * 2.35, 4.95, -4.95)], 0.3, 0.015, 30)
		k.box(m + Vector3(s * 2.27, 0.29, -4.52), Vector3(0.62, 0.56, 0.24), 0.0, "scrap", false) # chin
		k.solid_box_only(m + Vector3(s * 2.85, 0.5, -2.9), Vector3(0.6, 1.0, 3.4))
		# chain slung from cheek to jaw
		var chain: PackedVector3Array = []
		for i in 13:
			var t := i / 12.0
			chain.append((m + Vector3(s * 2.15, 3.6, -1.5)).lerp(m + Vector3(s * 3.0, 0.95, -2.9), t) + Vector3(s * 0.25, -0.55, -0.1) * sin(t * PI))
		for i in 12:
			k.tube(PackedVector3Array([chain[i], chain[i + 1]]), 0.045 if i % 2 else 0.028, "ramp_steel", false, 4)


## What holds two tonnes of pig up: posts outside the trough, with the gang's light on its throat.
static func _rig(k: Kit, m: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		k.truss(m + Vector3(s * 3.95, 0, 0.9), m + Vector3(s * 2.3, 4.9, 0.9), 0.34, "metal_dark")
	k.tube(PackedVector3Array([m + Vector3(-1.5, 3.5, 0.6), m + Vector3(1.5, 3.5, 0.6)]), 0.05, "neon_magenta", false, 6)
