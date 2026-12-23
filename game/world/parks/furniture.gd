## The middle distance: skateable street furniture between the big pieces, placed along the lines people ride.
## Picnic tables, jersey barriers, low islands and a bowl-side bench, plus the crew's gear round the mega ramp.
const Kit := preload("res://world/skate_kit.gd")
const Ground := preload("res://world/parks/ground.gd")
const Plaza := preload("res://world/parks/plaza.gd")
const BuildUp := preload("res://world/parks/build_up.gd")
const Y := 0.15
## Ground wear stays off these: holes, plinths and raised decks.
const PLAZA_SKIP: Array = [Rect2(-12, -40, 24, 24), Rect2(-39, -37, 18, 15), Rect2(18, 18, 22, 19), Rect2(-6, -6, 12, 12), Rect2(-41, 22, 22, 17), Rect2(-22, 41, 44, 7)]


static func build(k: Kit) -> void:
	k.begin("FurniturePlaza")
	_plaza(k)
	k.commit()
	k.begin("FurnitureHeights")
	_mega(k)
	k.commit()
	_guards(k)
	k.begin("FurnitureYard")
	table(k, Vector3(117.6, Y, 103.4), 1.25, "neon_magenta")
	barrier(k, Vector3(88.2, Y, 99.6), Vector3(91.8, Y, 101.2), "neon_magenta", true)
	k.commit()


## Guard rails on the decks people drop in from.
static func _guards(k: Kit) -> void:
	k.begin("FurnitureHQ")
	for s: float in [-1.0, 1.0]:
		BuildUp.guard(k, Vector3(s * 13.8, Y + 1.8, 77.5), Vector3(s * 1.8, Y + 1.8, 77.5), "neon_blue")
		BuildUp.guard(k, Vector3(s * 13.8, Y + 1.8, 132.5), Vector3(s * 4.2, Y + 1.8, 132.5), "neon_blue")
	k.commit()
	k.begin("FurnitureYardDecks")
	BuildUp.guard(k, Vector3(122.32, Y + 4.0, 102.4), Vector3(122.32, Y + 4.0, 121.6), "neon_magenta")
	BuildUp.guard(k, Vector3(141.68, Y + 4.0, 101.6), Vector3(141.68, Y + 4.0, 111.2), "neon_magenta")
	k.commit()
	k.begin("FurnitureHeightsDeck")
	BuildUp.guard(k, Vector3(79.72, Y + 5.2, -88.8), Vector3(79.72, Y + 5.2, -79.2), "neon_red")
	k.commit()


static func _plaza(k: Kit) -> void:
	# off the spawn: an island that feeds the Crown, and a hip that crosses between the S rail and the pit
	k.mesa(Rect2(-7.3, 26.2, 3.4, 3.2), Y, Y + 0.55, {"n": "bank", "s": "bank", "e": "ledge", "w": "ledge"}, "terrazzo", "poured", "neon_blue")
	k.pyramid(Vector3(9.8, Y, 27.2), Vector2(0.9, 1.9), 2.0, 0.72, "poured", "neon_teal")
	k.flat_rail(Vector3(9.8, Y + 0.72, 25.5), Vector3(9.8, Y + 0.72, 28.9), 0.34, "neon_teal")
	table(k, Vector3(11.2, Y, 19.4), 0.45, "neon_teal")
	_first_grind(k)
	_bowl_apron(k)
	# dead ahead of the first grind: a four-way hip between the Crown and the S rail, and slappy curbs outside it
	k.pyramid(Vector3(-1.3, Y, 13.0), Vector2(1.2, 1.2), 1.8, 0.62, "poured", "neon_blue")
	k.ledge(PackedVector3Array([Vector3(-2.2, Y + 0.62, 13.9), Vector3(-0.4, Y + 0.62, 12.1)]), 0.34, 0.6, "granite", "neon_blue")
	k.curbs([Vector3(10.4, Y, 5.0), Vector3(10.9, Y, 8.4), Vector3(10.2, Y, 11.8)])
	table(k, Vector3(-20.6, Y, 12.6), PI / 2 - 0.12, "neon_blue")
	# a bench round the east side of the bowl, the twin of the love seat on the west
	k.arc_ledge(Vector3(0, Y, -28), 14.6, -0.44, 0.1, 0.42, 0.7, "neon_teal")
	table(k, Vector3(13.6, Y, -19.0), 0.95, "neon_teal")
	barrier(k, Vector3(22.6, Y, -44.6), Vector3(16.6, Y, -44.0), "neon_teal", true)
	for p: Vector3 in [Vector3(12.6, Y, 13.4), Vector3(22.6, Y, -12.8), Vector3(-13.4, Y, 23.6), Vector3(42.6, Y, 17.6), Vector3(-43.4, Y, 20.2)]:
		tree(k, p)
	Ground._wear(k, Rect2(-48, -46, 96, 90), 505, PLAZA_SKIP, false)


## Under the opening grind: the S rail stands on a low stone median you can roll up on and manual along,
## where a brick crossing runs through, with the slabs broken and patched round it.
static func _first_grind(k: Kit) -> void:
	var line := PackedVector3Array()
	for p: Vector3 in Plaza.catmull([Vector3(0.9, Y, 23.4), Vector3(2.4, Y, 19.0), Vector3(4.6, Y, 15.0), Vector3(6.8, Y, 11.5), Vector3(8.2, Y, 7.4)], 5):
		line.append(p)
	k.wall_path(line, 1.5, 0.15, Y, "granite", "", false)
	for e: Array in [[line[0], line[1]], [line[line.size() - 1], line[line.size() - 2]]]: # rounded noses, ramped so nothing trips
		var d := ((e[0] as Vector3) - (e[1] as Vector3)).normalized()
		k.ramp((e[0] as Vector3) + d * 0.6, atan2(d.x, d.z), 1.5, PackedVector2Array([Vector2(0, 0), Vector2(0.6, 0.15)]), "poured", "concrete_dark")
	for i in range(1, line.size() - 1, 2): # brick inlay down the spine, worn through at the edges
		var d := (line[i + 1] - line[i - 1]).normalized()
		var o := d.cross(Vector3.UP)
		var c := line[i] + Vector3.UP * 0.1535
		k.quad("brick_floor", c - d * 0.62 - o * 0.42, c + d * 0.62 - o * 0.42, c + d * 0.62 + o * 0.42, c - d * 0.62 + o * 0.42, Vector3.UP, false)
	# the crossing: a brick band edged in stone, from the ledge on the west to the ledge on the east
	k.quad("brick_floor", Vector3(-16.0, Y + 0.0035, 19.2), Vector3(16.0, Y + 0.0035, 19.2), Vector3(16.0, Y + 0.0035, 21.8), Vector3(-16.0, Y + 0.0035, 21.8), Vector3.UP, false)
	for z: float in [19.08, 21.92]:
		k.quad("granite", Vector3(-16.0, Y + 0.004, z - 0.12), Vector3(16.0, Y + 0.004, z - 0.12), Vector3(16.0, Y + 0.004, z + 0.12), Vector3(-16.0, Y + 0.004, z + 0.12), Vector3.UP, false)
	k.decal("tag:tag_rival", Vector3(5.6, Y + 0.012, 24.4), Vector3.UP, Vector3(0.25, 0, -1).normalized(), 4.6, 1.98) # crossed-out turf, right where you land
	for q: Array in [[Vector3(-3.4, Y, 17.2), 2.6, 1.6], [Vector3(7.4, Y, 17.4), 1.8, 2.6], [Vector3(-1.2, Y, 24.9), 1.8, 1.4], [Vector3(-9.0, Y, 21.0), 2.4, 1.8], [Vector3(3.6, Y, 9.0), 1.6, 2.2]]:
		var c: Vector3 = q[0]
		var hx: float = q[1] * 0.5
		var hz: float = q[2] * 0.5
		k.quad("poured", c + Vector3(-hx, 0.005, -hz), c + Vector3(hx, 0.005, -hz), c + Vector3(hx, 0.005, hz), c + Vector3(-hx, 0.005, hz), Vector3.UP, false)
		k.decal("px:cracks", c + Vector3(hx * 0.7, 0.0068, hz * 0.4), Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, c.x), 3.6, 3.6)
		k.decal("px:tyre", c + Vector3(0.3, 0.0078, 0.2), Vector3.UP, Vector3(1, 0, 0.2).rotated(Vector3.UP, c.z), 5.2, 1.3)
	for p: Vector3 in [Vector3(-3.0, Y, 20.5), Vector3(8.9, Y, 22.9)]:
		Ground._drain(k, p)


## A worn brick apron round the big bowl, and on the bare north side a low curved ledge with a gap in the middle.
static func _bowl_apron(k: Kit) -> void:
	var c := Vector3(0, Y, -28)
	for i in 72:
		var a := TAU * i / 72.0
		var b := TAU * (i + 1) / 72.0
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		for ring: Array in [[11.55, 13.3, "brick_floor", 0.0035], [13.3, 13.52, "granite", 0.004]]:
			var y := Vector3.UP * float(ring[3])
			k.quad(ring[2], c + da * ring[0] + y, c + db * ring[0] + y, c + db * ring[1] + y, c + da * ring[1] + y, Vector3.UP, false)
	for s: float in [-1.0, 1.0]:
		var mid := -PI / 2
		k.arc_ledge(c, 15.5, mid + (0.07 if s > 0 else -0.3), mid + (0.3 if s > 0 else -0.07), 0.34, 0.8, "neon_teal")
		Ground._drain(k, Vector3(s * 5.6, Y, -40.7))
	k.rollers(Vector3(0, Y, -43.45), PI / 2, 2.2, 1, 2.0, 0.24, "poured", "neon_teal") # the gap: a bump to pop off between the two
	for q: Array in [[Vector3(-2.6, Y, -41.4), 0.2], [Vector3(3.8, Y, -45.2), 1.4], [Vector3(-7.0, Y, -40.4), 0.7], [Vector3(7.6, Y, -40.6), 2.2]]:
		var p: Vector3 = q[0]
		k.decal("px:cracks", p + Vector3(0, 0.0066, 0), Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, q[1]), 3.4, 3.4)
		k.decal("px:tyre", p + Vector3(0.6, 0.0078, 0.3), Vector3.UP, Vector3(0.3, 0, 1).rotated(Vector3.UP, q[1]), 5.0, 1.2)
	for i in 10: # carve marks fanning off the coping
		var a := -PI / 2 + (i - 4.5) * 0.17
		var d := Vector3(cos(a), 0, sin(a))
		k.decal("px:tyre", c + d * 12.6 + Vector3(0, 0.0082 + i * 0.00004, 0), Vector3.UP, d, 3.8, 1.0)


## Foot of the great stairs: engineered walls, brick-coloured wall banks to ride them, a slot drain and a
## landing that has been landed on.
static func _stairs(k: Kit) -> void:
	for s: float in [-1.0, 1.0]:
		var mid := 98.0 + s * 8.43
		var a := Vector3(mid - 3.55, Y, -108.0)
		var b := Vector3(mid + 3.55, Y, -108.0)
		BuildUp.bulwark(k, a, b, Vector3(0, 0, 1), func(_u: float) -> float: return 2.85, [Vector3(98.0 + s * 8.5, 1.5, -108.0)])
		BuildUp.bulwark(k, Vector3(a.x, 3.0, -120.0), Vector3(b.x, 3.0, -120.0), Vector3(0, 0, 1), func(_u: float) -> float: return 3.0, [Vector3(98.0 + s * 8.5, 4.4, -120.0)])
		# coping stones along both terrace lips
		for e: Array in [[3.0, -108.0], [6.0, -120.0]]:
			for i in 6:
				var x: float = a.x + 7.1 * (i + 0.5) / 6.0
				k.box(Vector3(x, float(e[0]) - 0.1, float(e[1]) + 0.05), Vector3(7.1 / 6.0 - 0.02, 0.19, 0.14), 0.0, "terrazzo", false)
		k.bank(Vector3(mid, Y, -106.35), 0.0, 7.1, 1.65, 0.8, "poured", "neon_red")
		k.box(Vector3(mid, Y + 0.004, -105.9), Vector3(7.1, 0.008, 0.34), 0.0, "wax", false)
		for i in 24:
			k.box(Vector3(mid - 3.4 + i * 0.296, Y + 0.008, -105.9), Vector3(0.2, 0.008, 0.3), 0.0, "ramp_steel", false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1408
	for i in 14: # run-out: skids, cracks and two slabs recast in grey
		var at := Vector3(rng.randf_range(93.5, 102.5), Y + 0.0072 + i * 0.00004, rng.randf_range(-102.6, -93.0))
		k.decal("px:tyre", at, Vector3.UP, Vector3(1, 0, 0).rotated(Vector3.UP, rng.randfn(0.0, 0.25)), rng.randf_range(3.5, 6.5), rng.randf_range(0.9, 1.5))
		if i % 4 == 0:
			k.decal("px:cracks", at + Vector3(1.2, -0.001, 0.4), Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf() * TAU), 3.8, 3.8)
	for r: Rect2 in [Rect2(92.2, -101.6, 1.8, 1.8), Rect2(101.2, -98.0, 1.8, 3.6), Rect2(103.0, -105.4, 3.6, 1.8), Rect2(108.2, -103.6, 1.7, 5.4), Rect2(91.0, -105.4, 1.8, 1.8)]:
		k.quad("poured", Vector3(r.position.x, Y + 0.0045, r.position.y), Vector3(r.end.x, Y + 0.0045, r.position.y), Vector3(r.end.x, Y + 0.0045, r.end.y), Vector3(r.position.x, Y + 0.0045, r.end.y), Vector3.UP, false)
	for x: float in [86.12, 109.88]: # dark stone border where the pale floor stops
		k.quad("concrete_dark", Vector3(x - 0.2, Y + 0.005, -105.6), Vector3(x + 0.2, Y + 0.005, -105.6), Vector3(x + 0.2, Y + 0.005, -92.0), Vector3(x - 0.2, Y + 0.005, -92.0), Vector3.UP, false)


static func _mega(k: Kit) -> void:
	_stairs(k)
	# the forecourt between the stairs and the landing
	table(k, Vector3(94.6, Y, -94.0), 0.3, "neon_amber")
	table(k, Vector3(102.0, Y, -95.6), -0.5, "neon_amber")
	# past the quarter: a hip and a line of barriers
	k.pyramid(Vector3(80.4, Y, -93.5), Vector2(2.2, 0.6), 1.9, 0.74, "poured", "neon_amber")
	k.flat_rail(Vector3(78.3, Y + 0.74, -93.5), Vector3(82.5, Y + 0.74, -93.5), 0.34, "neon_red")
	barrier(k, Vector3(75.4, Y, -89.4), Vector3(75.4, Y, -83.4), "neon_red", true)
	# the crew's gear under the lip and round the tower feet
	for c: Array in [[Vector3(120.3, Y, -86.9), 0.1, 1.2], [Vector3(121.7, Y, -86.8), -0.15, 0.8], [Vector3(120.5, Y, -81.2), 0.3, 1.0], [Vector3(147.8, Y, -78.9), 0.2, 1.2], [Vector3(149.2, Y, -78.7), 0.0, 0.8]]:
		road_case(k, c[0], c[1], c[2])
	for f: Vector3 in [Vector3(92, Y, -76.4), Vector3(128, Y, -76.4), Vector3(100, Y, -90.6), Vector3(122, Y, -92.0)]:
		sandbags(k, f)
	# power runs across the apron under yellow ramps
	for run: Array in [[Vector3(92.4, Y, -77.0), Vector3(90.2, Y, -83.8), Vector3(91.6, Y, -89.6), Vector3(99.6, Y, -90.4)], [Vector3(127.6, Y, -77.0), Vector3(114.0, Y, -78.6), Vector3(108.4, Y, -77.4)]]:
		_cable(k, run)
	_cable_ramp(k, Vector3(90.4, Y, -84.0), Vector3(0, 0, 1), 6.0)
	for p: Vector3 in [Vector3(88.0, Y, -78.6), Vector3(89.6, Y, -78.3), Vector3(91.0, Y, -90.2), Vector3(104.0, Y, -78.2), Vector3(110.6, Y, -89.8), Vector3(116.6, Y, -79.0), Vector3(76.6, Y, -90.6)]:
		cone(k, p)
	# where everybody lands and everybody brakes
	var rng := RandomNumberGenerator.new()
	rng.seed = 88
	for i in 22:
		var at := Vector3(rng.randf_range(86.6, 117.0), Y + 0.0072 + i * 0.00003, -84.0 + rng.randfn(0.0, 2.4))
		k.decal("px:tyre", at, Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, rng.randfn(0.0, 0.22)), rng.randf_range(4.0, 7.5), rng.randf_range(1.0, 1.7))
	for p: Vector3 in [Vector3(89.5, Y, -81.0), Vector3(108.0, Y, -87.0), Vector3(83.0, Y, -97.6)]:
		k.decal("px:patch", p + Vector3(0, 0.0055, 0), Vector3.UP, Vector3(0, 0, -1), 2.8, 1.9)
		k.decal("px:cracks", p + Vector3(0.8, 0.0062, 0.5), Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf() * TAU), 4.5, 4.5)
	for z: float in [-88.9, -79.1]:
		Ground._drain(k, Vector3(88.9, Y, z))


## A steel and board picnic table: grind either edge of the top, or ollie the whole thing.
static func table(k: Kit, at: Vector3, yaw: float, neon: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	for i in 5:
		k.box(at + b * Vector3(0, 0.74, -0.32 + i * 0.16), Vector3(2.4, 0.045, 0.148), yaw, "ply_a" if i % 2 else "lumber_new", false)
	for s: float in [-1.0, 1.0]:
		for i in 2:
			k.box(at + b * Vector3(0, 0.42, s * (0.62 + i * 0.15)), Vector3(2.4, 0.04, 0.138), yaw, "lumber_new" if i else "ply_a", false)
		var a := at + b * Vector3(-1.2, 0.775, s * 0.38)
		var c := at + b * Vector3(1.2, 0.775, s * 0.38)
		k.tube(PackedVector3Array([a + Vector3.DOWN * 0.03, c + Vector3.DOWN * 0.03]), 0.028, "chrome", false, 6)
		k.tube(PackedVector3Array([a + Vector3.DOWN * 0.075, c + Vector3.DOWN * 0.075]), 0.009, neon, false, 4)
		k.register(PackedVector3Array([a, c]), "ledge")
		for x: float in [-0.85, 0.85]:
			k.tube(PackedVector3Array([at + b * Vector3(x, 0.71, s * 0.2), at + b * Vector3(x, 0.03, s * 0.66)]), 0.03, "ramp_steel", false, 6)
			k.box(at + b * Vector3(x, 0.012, s * 0.68), Vector3(0.14, 0.024, 0.14), yaw, "metal_dark", false)
	for x: float in [-0.85, 0.85]:
		k.tube(PackedVector3Array([at + b * Vector3(x, 0.385, -0.8), at + b * Vector3(x, 0.385, 0.8)]), 0.028, "ramp_steel", false, 6)
	for i in 5: # scratched, tagged, stickered
		var p := at + b * Vector3(-0.95 + i * 0.45, 0.7635, sin(i * 2.7) * 0.22)
		k.box(p, Vector3(0.1 + 0.03 * (i % 3), 0.002, 0.07), yaw + sin(i * 4.1), ["paint_white", "paint_magenta", "wax", "paint_blue", "scar"][i], false)
	for v: Array in [[Vector3(0, 0.39, 0), Vector3(2.4, 0.78, 0.8)], [Vector3(0, 0.22, 0), Vector3(2.4, 0.44, 1.7)]]:
		_solid(k, at + b * (v[0] as Vector3), v[1], yaw)


static func _solid(k: Kit, c: Vector3, size: Vector3, yaw: float) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(Basis(Vector3.UP, yaw), c)
	k._body.add_child(cs)


## Concrete jersey barriers in a row, end to end. `kicked` leans a scrap of ply on the first one.
static func barrier(k: Kit, a: Vector3, b: Vector3, neon: String, kicked: bool = false) -> void:
	var len := a.distance_to(b)
	var d := (b - a) / len
	var o := d.cross(Vector3.UP)
	var yaw := atan2(-d.z, d.x)
	var n := maxi(1, roundi(len / 2.0))
	var shape: Array = [Vector2(0.3, 0.0), Vector2(0.3, 0.09), Vector2(0.17, 0.32), Vector2(0.095, 0.8), Vector2(0.075, 0.82)]
	for i in n:
		var p := a + d * (len * i / n + 0.025)
		var q := a + d * (len * (i + 1) / n - 0.025)
		for s: float in [-1.0, 1.0]:
			for j in shape.size() - 1:
				var u: Vector2 = shape[j]
				var v: Vector2 = shape[j + 1]
				var nn := (o * s * (v.y - u.y) + Vector3.UP * (u.x - v.x)).normalized()
				k.quad("concrete", p + o * s * u.x + Vector3.UP * u.y, q + o * s * u.x + Vector3.UP * u.y, q + o * s * v.x + Vector3.UP * v.y, p + o * s * v.x + Vector3.UP * v.y, nn, false)
			for e: Array in [[p, -d], [q, d]]:
				var c: Vector3 = e[0]
				for j in shape.size() - 1:
					k.quad("concrete_dark", c + Vector3.UP * (shape[j] as Vector2).y, c + o * s * (shape[j] as Vector2).x + Vector3.UP * (shape[j] as Vector2).y, c + o * s * (shape[j + 1] as Vector2).x + Vector3.UP * (shape[j + 1] as Vector2).y, c + Vector3.UP * (shape[j + 1] as Vector2).y, e[1], false)
			# hazard flashes, a reflector and board marks
			var m := p.lerp(q, 0.5) + Vector3.UP * 0.55 + o * s * 0.138
			for t: float in [-0.6, -0.36, 0.36, 0.6]:
				k.quad("hazard_flat", m + d * (t - 0.06) - Vector3.UP * 0.12 + o * s * 0.02, m + d * (t + 0.04) - Vector3.UP * 0.12 + o * s * 0.02, m + d * (t + 0.12) + Vector3.UP * 0.12 - o * s * 0.018, m + d * (t + 0.02) + Vector3.UP * 0.12 - o * s * 0.018, o * s, false)
			k.box(m + Vector3.UP * 0.02 + o * s * 0.01, Vector3(0.09, 0.05, 0.03), yaw, neon, false)
		k.quad("wax", p + o * 0.074 + Vector3.UP * 0.8215, q + o * 0.074 + Vector3.UP * 0.8215, q - o * 0.074 + Vector3.UP * 0.8215, p - o * 0.074 + Vector3.UP * 0.8215, Vector3.UP, false)
	_solid(k, (a + b) * 0.5 + Vector3.UP * 0.41, Vector3(len, 0.82, 0.42), yaw)
	k.register(PackedVector3Array([a + Vector3.UP * 0.83, b + Vector3.UP * 0.83]), "ledge")
	if kicked:
		k.kicker(a.lerp(b, 0.5) + o * 1.55, atan2(o.x, o.z), 1.5, 0.5, 34.0, "ramp_ply", neon)


## A street tree in an iron grate: slim trunk, so it frames the view without closing it.
static func tree(k: Kit, at: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(at.x) * 31.0 + absf(at.z))
	k.box(at + Vector3(0, 0.006, 0), Vector3(1.5, 0.01, 1.5), 0.0, "wax", false)
	for i in 9:
		k.box(at + Vector3(-0.68 + i * 0.17, 0.012, 0), Vector3(0.09, 0.012, 1.42), 0.0, "ramp_steel", false)
	k.taper(PackedVector3Array([at, at + Vector3(0.03, 1.5, 0), at + Vector3(-0.02, 2.7, 0.04)]), PackedFloat32Array([0.11, 0.08, 0.05]), "ply_b", 7)
	_solid(k, at + Vector3(0, 1.2, 0), Vector3(0.22, 2.4, 0.22), 0.0)
	for i in 3: # guard hoops
		k.tube(Kit.arc_points(at + Vector3(0, 0.35 + i * 0.4, 0), 0.2, 0.0, TAU, 12), 0.012, "metal_dark", true, 4)
	for i in 12:
		var limb := Vector3(cos(i * 2.4), rng.randf_range(-0.1, 0.7), sin(i * 2.4)) * rng.randf_range(0.6, 1.15)
		var crown := at + Vector3(0, 2.75, 0)
		k.tube(PackedVector3Array([at + Vector3(0, 1.9 + i * 0.06, 0), crown + limb]), 0.018, "ply_b", false, 4)
		tuft(k, crown, limb, 36, 0.5, rng)


## Leaves on a limb: folded down the middle, so each half takes its own light, dark inside the crown and pale at the tips.
static func tuft(k: Kit, crown: Vector3, limb: Vector3, count: int, reach: float, rng: RandomNumberGenerator) -> void:
	for j in count:
		var out := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.8, 1), rng.randf_range(-1, 1)).normalized()
		var from := rng.randf_range(0.12, 1.0)
		var at := crown + limb + out * from * reach
		var along := (out + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.9, 0.2), rng.randf_range(-0.7, 0.7))).normalized() * rng.randf_range(0.11, 0.19)
		var side := along.cross(Vector3(rng.randf_range(-1, 1), 1.0, rng.randf_range(-1, 1))).normalized() * rng.randf_range(0.04, 0.06)
		var fold := side.cross(along).normalized() * 0.022
		var tone := "leaf_dark" if from < 0.5 or out.y < -0.35 else "foliage_lit" if out.y > 0.45 and j % 3 == 0 else "foliage"
		for s: float in [1.0, -1.0]:
			var rib := at + along * 0.5 + fold
			var n := (side * s).cross(along).normalized() * s
			for face: float in [1.0, -1.0]:
				var lit := (n * face + Vector3.UP * 0.35 + out * 0.5).normalized()
				k.tri(tone, at, at + along * 0.45 + side * s, rib, lit, lit, lit, false)
				k.tri(tone, rib, at + along * 0.45 + side * s, at + along, lit, lit, lit, false)


static func road_case(k: Kit, at: Vector3, yaw: float, w: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := 0.72
	k.box(at + Vector3(0, h * 0.5 + 0.12, 0), Vector3(w, h, 0.62), yaw, "wax", false)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.box(at + b * Vector3(x * w * 0.5, h * 0.5 + 0.12, z * 0.31), Vector3(0.035, h + 0.02, 0.035), yaw, "chrome", false)
			k.cylinder(at + b * Vector3(x * (w * 0.5 - 0.1), 0, z * 0.22), 0.05, 0.12, "metal_dark", false, 8)
		for y: float in [0.13, h * 0.68, h + 0.11]:
			k.box(at + b * Vector3(0, y, x * 0.31), Vector3(w, 0.03, 0.035), yaw, "chrome", false)
	k.box(at + b * Vector3(w * 0.12, 0.45, 0.318), Vector3(0.3, 0.14, 0.006), yaw, "paint_white", false)
	_solid(k, at + Vector3(0, 0.42, 0), Vector3(w, 0.84, 0.62), yaw)


static func sandbags(k: Kit, foot: Vector3) -> void:
	for i in 7:
		var a := TAU * i / 7.0 + 0.3
		var p := foot + Vector3(cos(a) * 0.72, 0.075 + 0.13 * (i % 3 / 2), sin(a) * 0.72)
		var t := Vector3(-sin(a), 0, cos(a)) * 0.2
		k.taper(PackedVector3Array([p - t, p - t * 0.6, p + t * 0.6, p + t]), PackedFloat32Array([0.03, 0.09, 0.09, 0.03]), "ivory_dark", 7)


static func _cable(k: Kit, at: Array) -> void:
	for i in 3:
		var pts: PackedVector3Array = []
		for j in at.size() - 1:
			for t in 6:
				var u := (j * 6 + t) as float
				pts.append((at[j] as Vector3).lerp(at[j + 1], t / 6.0) + Vector3(sin(u * 0.9 + i) * 0.12 + i * 0.05, 0.016, cos(u * 0.7 + i * 2.0) * 0.12))
		pts.append((at[at.size() - 1] as Vector3) + Vector3(0, 0.016, 0))
		k.tube(pts, 0.014, "wax" if i else "cone", false, 5)


static func _cable_ramp(k: Kit, at: Vector3, along: Vector3, len: float) -> void:
	var o := along.cross(Vector3.UP)
	var n := int(len / 0.9)
	for i in n:
		var p := at + along * (i - (n - 1) * 0.5) * 0.9
		for s: float in [-1.0, 1.0]:
			k.quad("wax", p - along * 0.44 + o * s * 0.26 + Vector3.UP * 0.004, p + along * 0.44 + o * s * 0.26 + Vector3.UP * 0.004, p + along * 0.44 + o * s * 0.08 + Vector3.UP * 0.045, p - along * 0.44 + o * s * 0.08 + Vector3.UP * 0.045, (Vector3.UP + o * s * 0.22).normalized(), false)
		k.quad("hazard_flat", p - along * 0.44 + o * 0.08 + Vector3.UP * 0.046, p + along * 0.44 + o * 0.08 + Vector3.UP * 0.046, p + along * 0.44 - o * 0.08 + Vector3.UP * 0.046, p - along * 0.44 - o * 0.08 + Vector3.UP * 0.046, Vector3.UP, false)


static func cone(k: Kit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.015, 0), Vector3(0.36, 0.03, 0.36), at.x, "wax", false)
	k.taper(PackedVector3Array([at + Vector3(0, 0.03, 0), at + Vector3(0, 0.3, 0), at + Vector3(0, 0.68, 0)]), PackedFloat32Array([0.14, 0.09, 0.028]), "cone", 10)
	k.taper(PackedVector3Array([at + Vector3(0, 0.33, 0), at + Vector3(0, 0.46, 0)]), PackedFloat32Array([0.09, 0.069]), "paint_white", 10)
