## Inside the Razorback warehouse: corrugated walls, trusses, work lights, loot, a mezzanine and the boar.
## Two exits (north and west); everything solid sits in the corners or along the back wall.
const Plain := preload("res://look/plain.gd")
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
const WARM := Color(1.0, 0.86, 0.66)
const X0 := 102.42
const X1 := 125.58
const Z0 := 136.42
const Z1 := 155.58
const TOP := 4.14
const DECK := 2.7


static func build(k: Kit) -> void:
	k.begin("Den")
	_walls(k)
	_roof(k)
	_lamps(k)
	_mezzanine(k)
	_loot(k)
	_bench_corner(k)
	_stacks(k)
	_art(k)
	k.commit()
	_dust(k)
	_smoke(k)


static func _panel(k: Kit, a: Vector3, b: Vector3, n: Vector3) -> void:
	var up := Vector3(0, TOP - Y, 0)
	var along := (b - a).normalized()
	var len := a.distance_to(b)
	var yaw := atan2(-along.z, along.x)
	k.quad("den_wall", a, b, b + up, a + up, n, false)
	k.quad("den_dado", a + n * 0.012, b + n * 0.012, b + Vector3(0, 1.15, 0) + n * 0.012, a + Vector3(0, 1.15, 0) + n * 0.012, n, false)
	var mid := (a + b) * 0.5
	for y: float in [0.1, 1.18, 3.05]:
		k.box(mid + Vector3(0, y - Y, 0) + n * 0.05, Vector3(len, 0.08 if y > 0.2 else 0.2, 0.1), yaw, "metal_dark", false)
	# corrugation that stands out of the wall, so the lamps find an edge every half metre
	for i in int(len / 0.52):
		var p := a + along * (0.3 + i * 0.52)
		k.box(p + Vector3(0, 2.08, 0) + n * 0.035, Vector3(0.16, 1.82, 0.07), yaw, "den_wall", false)
	# columns with flanges and a brace up into the trusses
	for i in int((len - 0.2) / 3.9) + 1:
		var p := a + along * (0.12 + i * 3.9)
		k.box(p + up * 0.5 + n * 0.1, Vector3(0.1, TOP - Y, 0.2), yaw, "den_rib", false)
		k.box(p + up * 0.5 + n * 0.21, Vector3(0.24, TOP - Y, 0.04), yaw, "den_rib", false)
		k.tube(PackedVector3Array([p + Vector3(0, 2.95, 0) + n * 0.2, p + Vector3(0, TOP - Y - 0.04, 0) + n * 0.95]), 0.04, "den_rib", false, 5)
	# service run: a fat duct, two thin pipes, their brackets and a valve
	for run: Array in [[3.34, 0.085, "ramp_steel"], [3.6, 0.045, "brass"], [2.9, 0.04, "tarp_red"]]:
		var at := Vector3(0, float(run[0]) - Y, 0) + n * (0.16 + float(run[1]))
		k.tube(PackedVector3Array([a + at, b + at]), run[1], run[2], false, 8)
	for i in int(len / 2.6) + 1:
		var p := a + along * minf(0.7 + i * 2.6, len - 0.2)
		k.box(p + Vector3(0, 3.33 - Y, 0) + n * 0.14, Vector3(0.09, 0.3, 0.26), yaw, "metal_dark", false)
	var wheel := a + along * (len * 0.31) + Vector3(0, 2.9 - Y, 0) + n * 0.3
	var rim: PackedVector3Array = []
	for i in 12:
		rim.append(wheel + along * cos(TAU * i / 12.0) * 0.17 + Vector3(0, sin(TAU * i / 12.0) * 0.17, 0))
	k.tube(rim, 0.022, "tarp_red", true, 5)


## A caged wall lamp and the light it spills down the sheet.
static func _sconce(k: Kit, p: Vector3, n: Vector3) -> void:
	var yaw := atan2(n.x, n.z)
	k.box(p + n * 0.1, Vector3(0.34, 0.18, 0.2), yaw, "metal_dark", false)
	k.box(p + n * 0.14 + Vector3(0, -0.11, 0), Vector3(0.22, 0.06, 0.14), yaw, "lamp", false)
	k.decal("pool", p + Vector3(0, -0.7, 0) + n * 0.115, n, Vector3.UP, 2.3, 2.6)


static func _walls(k: Kit) -> void:
	_panel(k, Vector3(X0, Y, Z0), Vector3(110, Y, Z0), Vector3(0, 0, 1))
	_panel(k, Vector3(118, Y, Z0), Vector3(X1, Y, Z0), Vector3(0, 0, 1))
	_panel(k, Vector3(X0, Y, Z1), Vector3(X1, Y, Z1), Vector3(0, 0, -1))
	_panel(k, Vector3(X0, Y, Z0), Vector3(X0, Y, 142), Vector3(1, 0, 0))
	_panel(k, Vector3(X0, Y, 150), Vector3(X0, Y, Z1), Vector3(1, 0, 0))
	_panel(k, Vector3(X1, Y, Z0), Vector3(X1, Y, Z1), Vector3(-1, 0, 0))
	for x: float in [106.3, 121.6]:
		_sconce(k, Vector3(x, 2.75, Z0), Vector3(0, 0, 1))
	for x: float in [106.3, 112.2, 120.0]:
		_sconce(k, Vector3(x, 2.3, Z1), Vector3(0, 0, -1))
	for z: float in [139.4, 154.0]:
		_sconce(k, Vector3(X0, 2.75, z), Vector3(1, 0, 0))
	for z: float in [139.0, 148.0]:
		_sconce(k, Vector3(X1, 2.75, z), Vector3(-1, 0, 0))
	# two high slits of street light, the only cold thing in the room
	for z: float in [140.0, 147.6]:
		k.box(Vector3(X1 - 0.09, 3.84, z), Vector3(0.05, 0.3, 2.6), 0.0, "sky_slit", false)
		for i in 5:
			k.box(Vector3(X1 - 0.13, 3.84, z - 1.0 + i * 0.5), Vector3(0.04, 0.34, 0.05), 0.0, "metal_dark", false)
	# the floor is its own stuff: swept plywood sheets, as an indoor yard lays them
	k.quad("ply_dark", Vector3(X0, Y + 0.004, Z0), Vector3(X1, Y + 0.004, Z0), Vector3(X1, Y + 0.004, Z1), Vector3(X0, Y + 0.004, Z1), Vector3.UP, false)
	# the two exits
	for e: Array in [[Vector3(114, 3.75, Z0 + 0.12), 0.0, Vector3(8.2, 0.08, 0.06)], [Vector3(X0 + 0.12, 3.75, 146), PI / 2, Vector3(0.06, 0.08, 8.2)]]:
		var p: Vector3 = e[0]
		k.box(p, e[2], 0.0, "neon_amber", false)
		k.label("EXIT", p + Vector3(0, -0.3, 0), Vector3(0, e[1], 0), 0.0028, Color(0.4, 1.6, 0.8))
	for x: float in [110.0, 118.0]:
		k.box(Vector3(x, Y + 0.008, Z0 + 0.8), Vector3(0.14, 0.012, 1.4), 0.0, "hazard", false)
	for z: float in [142.0, 150.0]:
		k.box(Vector3(X0 + 0.8, Y + 0.008, z), Vector3(1.4, 0.012, 0.14), 0.0, "hazard", false)


static func _roof(k: Kit) -> void:
	k.quad("den_roof", Vector3(X0, TOP, Z0), Vector3(X1, TOP, Z0), Vector3(X1, TOP, Z1), Vector3(X0, TOP, Z1), Vector3.DOWN, false)
	for i in 14:
		k.box(Vector3(X0 + 0.9 + i * 1.65, TOP - 0.05, (Z0 + Z1) * 0.5), Vector3(0.12, 0.1, Z1 - Z0), 0.0, "metal_dark", false)
	for z: float in [139.0, 144.0, 149.0, 154.0]:
		k.truss(Vector3(X0, 3.86, z), Vector3(X1, 3.86, z), 0.42, "ramp_steel")
	for x: float in [108.0, 120.0]:
		k.tube(PackedVector3Array([Vector3(x, 4.02, Z0), Vector3(x, 4.02, Z1)]), 0.09, "ramp_steel", false, 10)
	k.tube(PackedVector3Array([Vector3(114.2, 3.8, Z0), Vector3(114.2, 3.8, Z1)]), 0.24, "graphite", false, 12)
	for i in 6:
		k.tube(PackedVector3Array([Vector3(114.2, 3.8, Z0 + 1.6 + i * 3.2), Vector3(114.2, 3.8, Z0 + 1.76 + i * 3.2)]), 0.27, "den_rib", false, 12)


const LAMPS: Array[Vector2] = [Vector2(108, 140.6), Vector2(120.4, 141.2), Vector2(111.0, 147.6), Vector2(105.0, 150.6), Vector2(119.4, 149.6)]

## Five low shades on chains, each with a light of its own on the floor under it.
static func _lamps(k: Kit) -> void:
	for i in LAMPS.size():
		var p := LAMPS[i]
		var at := Vector3(p.x, 3.05, p.y)
		k.tube(PackedVector3Array([at + Vector3(0, TOP - 3.05, 0), at + Vector3(0, 0.2, 0)]), 0.012, "wax", false, 4)
		k.cylinder(at + Vector3(0, 0.1, 0), 0.13, 0.14, "ramp_steel", false, 10)
		k.taper(PackedVector3Array([at + Vector3(0, 0.12, 0), at + Vector3(0, -0.08, 0)]), PackedFloat32Array([0.14, 0.42]), "den_rib", 14)
		k.cylinder(at + Vector3(0, -0.1, 0), 0.3, 0.02, "lamp", false, 14)
		k.decal("pool", Vector3(p.x, Y + 0.02, p.y), Vector3.UP, Vector3(0, 0, -1), 3.4, 3.4)
		# two real lights in the room, on the diagonal; the other shades make do with what they throw on the floor
		if i == 0 or i == 4:
			k.light(at + Vector3(0, -0.45, 0), WARM, 1.0, 9.0)


## Loft along the back wall with a grindable rail; a ramp up the east side reaches it.
static func _mezzanine(k: Kit) -> void:
	var z0 := 152.8
	k.box(Vector3((X0 + X1) * 0.5, DECK - 0.1, (z0 + Z1) * 0.5), Vector3(X1 - X0, 0.2, Z1 - z0), 0.0, "ramp_steel")
	k.box(Vector3((X0 + 122.9) * 0.5, DECK - 0.16, z0 - 0.01), Vector3(122.9 - X0, 0.06, 0.03), 0.0, "neon_magenta", false)
	for x: float in [105.0, 110.5, 116.0, 121.5]:
		k.cylinder(Vector3(x, Y, z0 + 0.2), 0.1, DECK - 0.2 - Y, "metal_dark", true, 10)
	k.round_rail(PackedVector3Array([Vector3(103.0, DECK + 0.8, z0 + 0.1), Vector3(122.6, DECK + 0.8, z0 + 0.1)]), DECK, "neon_magenta")
	k.register(PackedVector3Array([Vector3(X0, DECK + 0.012, z0), Vector3(122.9, DECK + 0.012, z0)]), "ledge")
	# the loft's edge: a steel lip with its stripes, so the eye reads a floor above
	k.box(Vector3((X0 + 122.9) * 0.5, DECK - 0.02, z0 - 0.03), Vector3(122.9 - X0, 0.2, 0.04), 0.0, "den_rib", false)
	for i in 34:
		k.box(Vector3(X0 + 0.3 + i * 0.6, DECK - 0.02, z0 - 0.06), Vector3(0.24, 0.2, 0.01), 0.0, "hazard", false)
	var foot := Vector3(124.2, Y, z0 - 8.4)
	k.ramp(foot, PI, 2.6, Kit.s_profile(8.4, DECK - Y), "ramp_steel", "corrugated", "neon_amber")
	k.joins.append({"foot": foot, "dir": Vector3(0, 0, 1)})
	# stores up top
	for x: float in [104.0, 105.3, 111.0, 117.6]:
		_crate(k, Vector3(x, DECK, 154.8), 0.9, false)


static func _crate(k: Kit, at: Vector3, s: float, solid: bool = true) -> void:
	var c := at + Vector3(0, s * 0.5, 0)
	k.box(c, Vector3(s, s, s), 0.0, "ramp_ply", solid)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			k.box(c + Vector3(x * s, 0, z * s), Vector3(0.09, s + 0.02, 0.09), 0.0, "metal_dark", false)
	for y: float in [-0.46, 0.46]:
		for z: float in [-0.5, 0.5]:
			k.box(c + Vector3(0, y * s, z * s), Vector3(s, 0.07, 0.03), 0.0, "metal_dark", false)
			k.box(c + Vector3(z * s, y * s, 0), Vector3(0.03, 0.07, s), 0.0, "metal_dark", false)


## A car shell on blocks: no wheels, no glass, bonnet up.
static func _shell(k: Kit, at: Vector3, yaw: float, paint: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	for x: float in [-1.35, 1.35]:
		for z: float in [-0.7, 0.7]:
			k.box(at + b * Vector3(x, 0.14, z), Vector3(0.36, 0.28, 0.36), yaw, "concrete_dark", false)
		k.tube(PackedVector3Array([at + b * Vector3(x, 0.5, -0.95), at + b * Vector3(x, 0.5, 0.95)]), 0.05, "metal_dark", false, 6)
	k.box(at + b * Vector3(0, 0.62, 0), Vector3(3.9, 0.56, 1.7), yaw, paint)
	k.box(at + b * Vector3(-0.3, 0.93, 0), Vector3(1.9, 0.07, 1.4), yaw, "wax", false)
	for z: float in [-0.74, 0.74]:
		k.tube(PackedVector3Array([at + b * Vector3(-1.45, 0.9, z), at + b * Vector3(-0.85, 1.55, z * 0.9), at + b * Vector3(0.35, 1.55, z * 0.9), at + b * Vector3(0.85, 0.9, z)]), 0.05, paint, false, 6)
		k.tube(PackedVector3Array([at + b * Vector3(-0.25, 0.9, z), at + b * Vector3(-0.25, 1.55, z * 0.9)]), 0.045, paint, false, 6)
	for x: float in [-0.85, 0.35]:
		k.tube(PackedVector3Array([at + b * Vector3(x, 1.55, -0.67), at + b * Vector3(x, 1.55, 0.67)]), 0.045, paint, false, 6)
	k.quad(paint, at + b * Vector3(0.95, 0.91, -0.78), at + b * Vector3(1.85, 1.55, -0.78), at + b * Vector3(1.85, 1.55, 0.78), at + b * Vector3(0.95, 0.91, 0.78), b * Vector3(0.6, -0.8, 0), false)
	k.box(at + b * Vector3(1.4, 0.95, 0), Vector3(0.7, 0.16, 1.1), yaw, "metal_dark", false)


static func _loot(k: Kit) -> void:
	_shell(k, Vector3(105.1, Y, 138.3), 0.0, "container_rust")
	_shell(k, Vector3(108.5, Y, 154.3), 0.0, "container_blue")
	for c: Array in [[124.6, 137.5, 1.2, 0.0], [123.3, 137.4, 1.0, 0.0], [124.6, 138.8, 0.9, 0.0], [124.55, 137.55, 0.85, 1.2],
			[113.6, 154.7, 1.2, 0.0], [114.9, 154.8, 1.0, 0.0], [114.1, 154.8, 0.8, 1.2], [119.5, 154.6, 1.1, 0.0], [103.3, 154.6, 1.1, 0.0]]:
		_crate(k, Vector3(c[0], Y + float(c[3]), c[1]), c[2], float(c[3]) == 0.0)
	for p: Vector3 in [Vector3(121.3, Y, 137.2), Vector3(122.0, Y, 137.7), Vector3(103.2, Y, 151.2)]:
		k.barrel(p)
	# tool bench under the loft
	k.box(Vector3(117, Y + 0.9, 155.1), Vector3(2.6, 0.1, 0.8), 0.0, "ramp_steel")
	for i in 8:
		k.box(Vector3(115.9 + i * 0.3, Y + 1.0, 155.1), Vector3(0.08, 0.14 + 0.05 * (i % 3), 0.3), 0.0, "chrome" if i % 2 else "paint_amber", false)


## Cloth hung from two corners: it sags between its folds.
static func _tarp(k: Kit, a: Vector3, b: Vector3, drop: float, n: Vector3, mat: String) -> void:
	for i in 6:
		var p := a.lerp(b, i / 6.0)
		var q := a.lerp(b, (i + 1) / 6.0)
		var out_p := n * (0.1 if i % 2 else 0.0)
		var out_q := n * (0.0 if i % 2 else 0.1)
		var sag_p := Vector3(0, -0.14 * (i % 2), 0)
		var sag_q := Vector3(0, -0.14 * ((i + 1) % 2), 0)
		k.quad(mat, p + out_p + sag_p, q + out_q + sag_q, q + out_q * 2.0 + Vector3(0, -drop - 0.1 * ((i + 1) % 3), 0), p + out_p * 2.0 + Vector3(0, -drop - 0.1 * (i % 3), 0), n, false)
	k.tube(PackedVector3Array([a, b]), 0.025, "wax", false, 4)


static func _tyres(k: Kit, p: Vector3, count: int, solid: bool = true) -> void:
	for i in count:
		var c := p + Vector3(0.03 * sin(i * 2.4), 0.12 + i * 0.23, 0.03 * cos(i * 3.1))
		k.tube(Kit.arc_points(c, 0.27, 0.0, TAU, 14), 0.115, "rubber", true, 7)
		k.tube(Kit.arc_points(c, 0.16, 0.0, TAU, 14), 0.02, "ramp_steel", true, 4)
	if solid:
		k.solid_box_only(p + Vector3(0, count * 0.115, 0), Vector3(0.74, count * 0.23, 0.74))


## Under the loft: pegboard, tools on their hooks, a lit bench with the work still on it.
static func _bench_corner(k: Kit) -> void:
	var z := Z1 - 0.14
	k.box(Vector3(117, 1.85, z), Vector3(2.9, 1.2, 0.06), 0.0, "ramp_ply", false)
	for i in 6:
		var x := 115.85 + i * 0.46
		k.tube(PackedVector3Array([Vector3(x, 2.3, z - 0.07), Vector3(x + 0.04 * (i % 2), 1.75 - 0.07 * (i % 3), z - 0.07)]), 0.028, "chrome", false, 5)
		k.box(Vector3(x + 0.04 * (i % 2), 1.7 - 0.07 * (i % 3), z - 0.07), Vector3(0.17, 0.11, 0.05), 0.0, "tarp_red" if i % 2 else "den_rib", false)
	for x: float in [115.9, 118.1]:
		k.box(Vector3(x, Y + 0.45, 155.1), Vector3(0.1, 0.9, 0.7), 0.0, "metal_dark", false)
	k.box(Vector3(116.1, Y + 1.05, 155.0), Vector3(0.28, 0.2, 0.24), 0.0, "tarp_blue", false)
	for i in 4:
		k.cylinder(Vector3(117.4 + i * 0.22, Y + 0.96, 155.2), 0.07, 0.19, ["paint_blue", "paint_magenta", "paint_amber", "paint_white"][i], false, 10)
	k.box(Vector3(117, 2.56, 154.7), Vector3(1.5, 0.07, 0.16), 0.0, "lamp", false)
	k.decal("pool", Vector3(117, 1.85, z - 0.05), Vector3(0, 0, -1), Vector3.UP, 3.0, 1.6)


## Crates, tyres, drums and tarps against the walls and in the corners; the ways in, the rails and the lines stay open.
static func _stacks(k: Kit) -> void:
	_tyres(k, Vector3(103.0, Y, 137.0), 6)
	_tyres(k, Vector3(103.1, Y, 137.85), 4)
	_tyres(k, Vector3(124.9, Y, 154.9), 5)
	_tyres(k, Vector3(121.2, Y, 155.0), 3, false)
	_tyres(k, Vector3(106.0, DECK, 155.0), 3, false)
	for c: Array in [[102.95, 140.3, 0.8, 0.0], [102.95, 141.2, 0.7, 0.0], [102.95, 140.5, 0.6, 0.8], [125.05, 140.6, 0.8, 0.0], [125.05, 141.6, 0.7, 0.0], [125.05, 140.8, 0.65, 0.8],
			[102.95, 151.9, 0.8, 0.0], [125.05, 154.0, 0.8, 0.0]]:
		_crate(k, Vector3(c[0], Y + float(c[3]), c[1]), c[2], float(c[3]) == 0.0)
	for x: float in [108.2, 120.6, 122.0]:
		_crate(k, Vector3(x, DECK, 154.9), 0.75, false)
	for p: Vector3 in [Vector3(124.95, Y, 143.0), Vector3(102.9, Y, 152.9), Vector3(122.6, Y, 155.0)]:
		k.barrel(p, "container_blue" if p.z > 150.0 else "container_rust")
	# tarps: off the loft's lip at both ends, over a load by the north wall, and a red one in the far corner
	_tarp(k, Vector3(X0 + 0.1, DECK - 0.1, 152.75), Vector3(105.0, DECK - 0.1, 152.75), 1.25, Vector3(0, 0, -1), "tarp_blue")
	_tarp(k, Vector3(120.6, DECK - 0.1, 152.75), Vector3(122.8, DECK - 0.1, 152.75), 0.8, Vector3(0, 0, -1), "tarp_olive")
	_tarp(k, Vector3(X1 - 0.3, 2.5, 137.0), Vector3(X1 - 0.3, 2.5, 139.6), 1.7, Vector3(-1, 0, 0), "tarp_red")
	# pallets on their edges against the walls
	for p: Array in [[Vector3(102.62, Y, 138.9), PI / 2], [Vector3(125.36, Y, 151.6), PI / 2], [Vector3(103.6, Y, 155.36), 0.0], [Vector3(111.8, Y, 155.36), 0.0]]:
		var at: Vector3 = p[0]
		var b := Basis(Vector3.UP, p[1])
		for j in 5:
			k.box(at + b * Vector3(-0.44 + j * 0.22, 0.6, 0), Vector3(0.16, 1.2, 0.04), p[1], "ply_dark", false)
		for y: float in [0.1, 0.6, 1.1]:
			k.box(at + b * Vector3(0, y, 0.06), Vector3(1.05, 0.1, 0.07), p[1], "ramp_ply", false)


## The boar in neon tube on the back wall, throw-ups on the rest.
static func _art(k: Kit) -> void:
	# head in profile, snout to the right as seen from the north door (u grows toward -X)
	var strokes: Array = [
		[[-1.0, -0.45], [-1.15, 0.05], [-0.85, 0.42], [-0.62, 0.72], [-0.42, 0.45], [-0.2, 0.4], [0.25, 0.3], [0.75, 0.05], [1.15, 0.02], [1.22, -0.34], [0.95, -0.42], [0.6, -0.36], [0.25, -0.56], [-0.35, -0.62], [-1.0, -0.45]],
		[[0.55, -0.34], [0.78, -0.2], [0.94, 0.14], [0.86, 0.16], [0.68, -0.08], [0.44, -0.18]],
		[[-0.95, 0.5], [-1.0, 0.72], [-0.78, 0.62], [-0.8, 0.86], [-0.58, 0.72]],
		[[-0.05, 0.14], [0.18, 0.12], [0.06, 0.03], [-0.05, 0.14]],
		[[1.0, -0.08], [1.0, -0.22]], [[1.14, -0.09], [1.14, -0.23]]]
	for s: Array in strokes:
		var pts: PackedVector3Array = []
		for p: Array in s:
			pts.append(Vector3(109.3 - float(p[0]) * 1.2, 1.65 + float(p[1]) * 0.95, Z1 - 0.3))
		k.tube(pts, 0.04, "neon_gang", false, 6)
	k.label("RAZORBACKS", Vector3(113.2, 2.3, Z1 - 0.3), Vector3(0, PI, 0), 0.0032, Color(1.8, 0.35, 1.0))
	# the gang's own walls: painted pieces from the floor to the pipes, one to a wall
	k.decal("px:mural_b", Vector3(X1 - 0.13, 1.75, 143.9), Vector3(-1, 0, 0), Vector3.UP, 5.4, 2.32)
	k.decal("px:mural_b", Vector3(121.8, 1.7, Z0 + 0.13), Vector3(0, 0, 1), Vector3.UP, 4.8, 2.06)
	k.decal("tag:tag_rival", Vector3(X0 + 0.13, 1.75, 153.9), Vector3(1, 0, 0), Vector3.UP, 3.4, 1.46)
	k.decal("tag:tag_rival", Vector3(106.2, 1.6, Z0 + 0.13), Vector3(0, 0, 1), Vector3.UP, 4.6, 1.98)
	k.decal("tag:tag_rival", Vector3(121.8, 1.55, Z1 - 0.3), Vector3(0, 0, -1), Vector3.UP, 3.4, 1.46)
	k.decal("tag:tag_rival", Vector3(X0 + 0.16, 1.9, 153.0), Vector3(1, 0, 0), Vector3.UP, 2.6, 1.12)
	k.decal("ad:ad_wanted", Vector3(118.75, 2.1, Z0 + 0.3), Vector3(0, 0, 1), Vector3.UP, 0.8, 1.44)


## The light you can see: motes turning under the five shades.
static func _dust(k: Kit) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(1.0, 0.82, 0.55, 0.45)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.5
	mat.distance_fade_max_distance = 1.6
	var quad := QuadMesh.new()
	quad.size = Vector2(0.018, 0.018)
	quad.material = Plain.tidy(mat)
	var points := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for p: Vector2 in LAMPS:
		for i in 50:
			var h := rng.randf_range(0.5, 2.8)
			var r := sqrt(rng.randf()) * lerpf(1.3, 0.3, h / 2.9)
			var a := rng.randf() * TAU
			points.append(Vector3(p.x + cos(a) * r - 114.0, h - 1.6, p.y + sin(a) * r - 146.0))
	var img := Image.create(points.size(), 1, false, Image.FORMAT_RGBF)
	for i in points.size():
		img.set_pixel(i, 0, Color(points[i].x, points[i].y, points[i].z))
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	proc.emission_point_texture = ImageTexture.create_from_image(img)
	proc.emission_point_count = points.size()
	proc.initial_velocity_min = 0.01
	proc.initial_velocity_max = 0.06
	proc.direction = Vector3(0, -1, 0)
	proc.spread = 180.0
	proc.gravity = Vector3.ZERO
	var fx := GPUParticles3D.new()
	fx.amount = 220
	fx.lifetime = 9.0
	fx.preprocess = 9.0
	fx.process_material = proc
	fx.draw_pass_1 = quad
	fx.position = Vector3(114, 1.6, 146)
	fx.visibility_aabb = AABB(Vector3(-13, -2, -11), Vector3(26, 5, 22))
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.visibility_range_end = 40.0
	k.root.add_child(fx)


static func _smoke(k: Kit) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.05))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.62, 0.66, 0.74)
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.8
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.6
	mat.distance_fade_max_distance = 3.0
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 1.7)
	quad.material = Plain.tidy(mat)
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(10.0, 0.5, 8.0)
	proc.direction = Vector3(1, 0.1, 0)
	proc.initial_velocity_min = 0.05
	proc.initial_velocity_max = 0.2
	proc.gravity = Vector3.ZERO
	var fx := GPUParticles3D.new()
	fx.amount = 36
	fx.lifetime = 14.0
	fx.preprocess = 14.0
	fx.process_material = proc
	fx.draw_pass_1 = quad
	fx.position = Vector3(114, 1.6, 146)
	fx.visibility_aabb = AABB(Vector3(-13, -2, -11), Vector3(26, 5, 22))
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.visibility_range_end = 70.0
	k.root.add_child(fx)
