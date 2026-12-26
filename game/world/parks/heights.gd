## P4 Chrome Heights: corporate terraces, double 14-stair, mega ramp, Voss Tower lobby.
const Kit := preload("res://world/skate_kit.gd")
const Mega := preload("res://world/parks/mega_art.gd")
const Dress := preload("res://world/parks/dress.gd")
const Y := 0.15
const GOLD := Color(1.0, 0.76, 0.3)
const RED := Color("e0183c")


static func build(k: Kit) -> void:
	k.begin("Heights")
	# white stone with gold joints up at the money end, worn asphalt and steel under the mega ramp
	k.floor_plan(Rect2(72, -160, 88, 88), Y, "onyx", [[Rect2(86, -109, 24, 17), "terrazzo"], [Rect2(132, -160, 28, 58), "terrazzo"], [Rect2(72, -92, 88, 16), "asphalt"]])
	# brass let into the black stone, both ways: the one floor in the city with a gold grid
	for i in 10:
		k.ribbon(PackedVector3Array([Vector3(72, Y + 0.007, -156.0 + i * 8.0), Vector3(160, Y + 0.007, -156.0 + i * 8.0)]), 0.05, "brass")
		k.ribbon(PackedVector3Array([Vector3(76.0 + i * 8.0, Y + 0.0075, -160), Vector3(76.0 + i * 8.0, Y + 0.0075, -72)]), 0.05, "brass")
	for z: float in [-102.0, -92.0]:
		k.ribbon(PackedVector3Array([Vector3(86, Y + 0.009, z), Vector3(110, Y + 0.009, z)]), 0.07, "brass")
	for x: float in [93.6, 102.4]:
		k.ribbon(PackedVector3Array([Vector3(x, Y + 0.0095, -108), Vector3(x, Y + 0.0095, -92)]), 0.07, "brass")
	_terraces(k)
	_ground(k)
	_tower(k)
	k.commit()
	k.begin("Mega")
	_mega(k)
	k.commit()
	k.mark("heights", Vector3(98, 0.25, -96))
	k.mark("boss_arena", Vector3(98, 6.1, -138))
	k.mark("mega_top", Vector3(151, 16.1, -84))


static func _slab(k: Kit, x0: float, z0: float, x1: float, z1: float, top: float) -> void:
	var c := Vector3((x0 + x1) * 0.5, (top + Y) * 0.5, (z0 + z1) * 0.5)
	k.box(c, Vector3(x1 - x0, top - Y, z1 - z0), 0.0, "concrete_dark", true, false) # the tile is its top
	k.floor_rect(x0, z0, x1, z1, top + 0.001, "plaza_tile")


static func _edge(k: Kit, a: Vector3, b: Vector3) -> void:
	k.edge_rail(PackedVector3Array([a, b]))
	var d := b - a
	var mid := (a + b) * 0.5
	var out := d.normalized().cross(Vector3.UP).abs() * 0.02
	k.box(mid + Vector3(0, -0.28, 0) + out, Vector3(maxf(absf(d.x), 0.02), 0.05, maxf(absf(d.z), 0.02)), 0.0, "gold", false)


static func _terraces(k: Kit) -> void:
	_slab(k, 76, -158, 120, -120, 6.0)
	_slab(k, 76, -120, 120, -108, 3.0)
	_slab(k, 120, -158, 132, -108, 3.0)
	k.stair_set(Vector3(98, 3.0, -108), PI, 14, 8.0, Y, [-2.0, 2.0], true, "neon_red")
	k.stair_set(Vector3(98, 6.0, -120), PI, 14, 8.0, 3.0, [-2.0, 2.0], true, "neon_red")
	for x: float in [82.0, 114.0]:
		# ground -> y3 and y3 -> y6
		var f0 := Vector3(x, Y, -96.2)
		k.ramp(f0, 0.0, 8.0, Kit.s_profile(11.8, 3.0 - Y), "concrete", "concrete_dark", "neon_amber")
		k.joins.append({"foot": f0, "dir": Vector3(0, 0, -1)})
		var f1 := Vector3(x, 3.0, -109.0)
		k.ramp(f1, 0.0, 8.0, Kit.s_profile(11.0, 3.0), "concrete", "concrete_dark", "neon_amber")
		k.joins.append({"foot": f1, "dir": Vector3(0, 0, -1)})
	var f2 := Vector3(126, Y, -96.2)
	k.ramp(f2, 0.0, 8.0, Kit.s_profile(11.8, 3.0 - Y), "concrete", "concrete_dark", "neon_amber")
	k.joins.append({"foot": f2, "dir": Vector3(0, 0, -1)})
	# grindable terrace lips between the ramps and stairs
	for s: Array in [[86.0, 93.2], [102.8, 110.0]]:
		_edge(k, Vector3(s[0], 3.0, -108), Vector3(s[1], 3.0, -108))
		_edge(k, Vector3(s[0], 6.0, -120), Vector3(s[1], 6.0, -120))
		# marble ledges and flat rails on the mid terrace
		k.ledge(PackedVector3Array([Vector3(s[0] + 0.6, 3.0, -114), Vector3(s[1] - 0.6, 3.0, -114)]), 0.45, 0.8, "concrete", "neon_white")
	_edge(k, Vector3(120, 6.0, -156), Vector3(120, 6.0, -121))
	_edge(k, Vector3(76, 6.0, -156), Vector3(76, 6.0, -121))
	_edge(k, Vector3(132, 3.0, -136), Vector3(132, 3.0, -109))
	_edge(k, Vector3(78, 6.0, -158), Vector3(118, 6.0, -158))
	for x: float in [79.0, 117.0]:
		k.ledge(PackedVector3Array([Vector3(x, 6.0, -146), Vector3(x, 6.0, -133)]), 0.45, 0.8, "concrete", "neon_red")
	k.flat_rail(Vector3(123, 3.0, -114), Vector3(123, 3.0, -132), 0.6, "neon_amber")
	# links the skybridge and the long terrace lip to the rail down the middle
	k.ledge(PackedVector3Array([Vector3(129.6, 3.0, -112.6), Vector3(125.4, 3.0, -112.6)]), 0.42, 0.7, "granite", "neon_amber")
	k.mesa(Rect2(126.4, -127.0, 2.8, 6.0), 3.0, 3.8, {"n": "bank", "s": "bank", "e": "ledge", "w": "ledge"}, "terrazzo", "poured", "neon_amber")
	k.flat_rail(Vector3(127.8, 3.8, -126.0), Vector3(127.8, 3.8, -122.0), 0.42, "neon_red")
	k.quarter_pipe(Vector3(126, 3.0, -153.5), 0.0, 11.0, 2.0, 1.6, 0.8, "ramp_ply", "neon_amber")
	for x: float in [89.5, 106.5]:
		k.tag(Vector3(x, 1.5, -107.98), Vector3(0, 0, 1), "Chrome Heights")
		k.tag(Vector3(x, 4.4, -119.98), Vector3(0, 0, 1), "Chrome Heights")


static func _ground(k: Kit) -> void:
	# reflecting pool with a grindable marble rim
	var pool := PackedVector3Array([Vector3(136, Y, -119), Vector3(148, Y, -119), Vector3(148, Y, -105), Vector3(136, Y, -105)])
	k.wall_path(pool, 0.7, 0.45, Y, "concrete", "neon_white", true, true)
	k.quad("water", Vector3(136, Y + 0.3, -119), Vector3(148, Y + 0.3, -119), Vector3(148, Y + 0.3, -105), Vector3(136, Y + 0.3, -105), Vector3.UP, false)
	k.solid_box_only(Vector3(142, Y + 0.15, -112), Vector3(11.4, 0.3, 13.4))
	k.logo(Vector3(142, Y + 0.31, -112), Vector3.UP, Vector3(0, 0, -1), 5.0)
	_forecourt(k)
	_court(k)
	for x: float in [78.0, 90.0, 106.0, 120.0, 134.0]:
		k.planter(Vector3(x, Y, -74.0), Vector2(5.0, 1.2), "neon_amber")


## Foot of the stairs: a marble block each side of the run-out, then ledges and pads leading to the mega ramp.
static func _forecourt(k: Kit) -> void:
	k.mesa(Rect2(87.2, -102.5, 3.6, 10.0), Y, Y + 0.95, {"n": "bank", "s": "bank", "e": "ledge", "w": "ledge"}, "granite", "poured", "neon_amber")
	k.mesa(Rect2(104.8, -102.5, 4.0, 10.0), Y, Y + 0.95, {"n": "bank", "s": "bank", "e": "ledge", "w": "ledge"}, "granite", "poured", "neon_amber")
	k.ledge(PackedVector3Array([Vector3(89.0, Y + 0.95, -100.6), Vector3(89.0, Y + 0.95, -95.0)]), 0.36, 0.7, "granite", "neon_red")
	k.flat_rail(Vector3(106.8, Y + 0.95, -100.5), Vector3(106.8, Y + 0.95, -94.5), 0.45, "neon_amber")
	# a terrace that steps you up beside the mega ramp: bank, ledge, drop
	k.mesa(Rect2(112.5, -93.6, 13.5, 4.2), Y, Y + 0.95, {"w": "bank", "e": "bank", "n": "ledge", "s": "ledge"}, "terrazzo", "poured", "neon_amber")
	k.ledge(PackedVector3Array([Vector3(115.5, Y + 0.95, -91.5), Vector3(123.0, Y + 0.95, -91.5)]), 0.38, 0.8, "granite", "neon_red")
	k.ledge(PackedVector3Array([Vector3(133, Y, -99.8), Vector3(145, Y, -99.8)]), 0.5, 0.9, "granite", "neon_amber")
	k.mesa(Rect2(134.6, -95.8, 6.6, 3.0), Y, Y + 1.0, {"w": "bank", "e": "bank", "n": "ledge", "s": "ledge"}, "terrazzo", "poured", "neon_amber")
	k.flat_rail(Vector3(135.4, Y + 1.0, -94.3), Vector3(140.4, Y + 1.0, -94.3), 0.42, "neon_red")
	k.curbs([Vector3(76.5, Y, -104.5), Vector3(76.0, Y, -100.4), Vector3(76.8, Y, -96.4)], 2.6)
	k.flat_rail(Vector3(90, Y, -76.6), Vector3(101, Y, -76.6), 0.55, "neon_red")
	k.rollers(Vector3(112.4, Y, -76.0), PI / 2, 2.4, 2, 4.0, 0.7, "poured", "neon_red")
	# the strip along the street, end to end: planters joined into one line, a block with a rail beside the tower, and a
	# quarter where the pavement stops that sends you back up it
	k.ledge(PackedVector3Array([Vector3(123.4, Y, -74.0), Vector3(130.6, Y, -74.0)]), 0.42, 0.7, "granite", "neon_red")
	k.manual_pad(Vector3(84.0, Y, -74.0), PI / 2, 2.0, 4.6, 0.28, "neon_amber")
	k.mesa(Rect2(141.4, -77.7, 6.6, 2.9), Y, Y + 0.9, {"w": "bank", "e": "bank", "n": "ledge", "s": "ledge"}, "terrazzo", "poured", "neon_amber")
	k.flat_rail(Vector3(142.2, Y + 0.9, -76.25), Vector3(147.2, Y + 0.9, -76.25), 0.42, "neon_red")
	k.quarter_pipe(Vector3(154.4, Y, -76.2), -PI / 2, 6.0, 1.8, 1.4, 0.8, "ramp_ply", "neon_red")


## Tower court: a white stone deck with a sweeping gold-lipped ledge, stairs to the pool, hips to the lobby.
static func _court(k: Kit) -> void:
	k.mesa(Rect2(136.5, -138.5, 14.5, 9.5), Y, Y + 1.15, {"n": "bank", "w": "bank", "e": "bank", "s": ["ledge", 140.9, 146.7]}, "terrazzo", "poured", "neon_amber")
	var top := Y + 1.15
	k.stair_set(Vector3(143.8, top, -129), PI, 6, 4.2, Y, [0.0], true, "neon_red")
	k.arc_ledge(Vector3(143.8, top, -129.5), 6.4, -PI * 0.86, -PI * 0.14, 0.42, 0.7, "neon_amber")
	k.star(Vector3(143.8, top + 0.008, -133.0), 1.1, 0.0, "brass")
	k.flat_rail(Vector3(134.4, Y, -126.5), Vector3(134.4, Y, -121.0), 0.55, "neon_amber")


## The Halo: a gold hoop thirteen metres across, hung over the gap. Fly the mega ramp through the middle.
static func _halo(k: Kit, x: float, z: float) -> void:
	var c := Vector3(x, 6.7, z)
	var rad := 6.75
	for ring: Array in [[0.0, 0.0, 0.2, "gold"], [0.55, 0.42, 0.075, "gold"], [0.55, -0.42, 0.075, "gold"], [-0.24, 0.0, 0.035, "neon_red"]]:
		var pts: PackedVector3Array = []
		for i in 72:
			var a := TAU * i / 72.0
			pts.append(c + Vector3(ring[1], cos(a) * (rad + float(ring[0])), sin(a) * (rad + float(ring[0]))))
		k.tube(pts, ring[2], ring[3], true, 10 if ring[3] == "gold" else 6)
	for i in 48:
		var a := TAU * i / 48.0
		var b := TAU * (i + 0.5) / 48.0
		var p := c + Vector3(0, cos(a) * rad, sin(a) * rad)
		for dx: float in [-0.42, 0.42]:
			k.tube(PackedVector3Array([p, c + Vector3(dx, cos(b) * (rad + 0.55), sin(b) * (rad + 0.55))]), 0.03, "gold", false, 4)
	# the crest at the crown, longhorn spikes along the rim
	var crown := c + Vector3(0, rad + 0.6, 0)
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([crown, crown + Vector3(0, 1.0, s * 0.95), crown + Vector3(0, 2.0, s * 1.35)]), 0.16, "gold", false, 6)
		var horn: PackedVector3Array = []
		for i in 12:
			var t := i / 11.0
			horn.append(crown + Vector3(0, -0.5 + 1.9 * t * t, s * (0.9 + 3.6 * sin(t * 1.45))))
		k.tube(horn, 0.11, "terrazzo", false, 7)
		k.tube(PackedVector3Array([horn[10], horn[11] + (horn[11] - horn[10]) * 0.4]), 0.06, "neon_red", false, 6)


static func _tower(k: Kit) -> void:
	# Voss Tower in the north-east corner: glass shaft, gold fins, open colonnade lobby
	var cx := 151.0
	var cz := -150.0
	k.box(Vector3(cx, 28, cz), Vector3(16, 44, 18), 0.0, "glass")
	k.box(Vector3(cx, 6.2, cz), Vector3(17.4, 0.5, 19.4), 0.0, "gold", false)
	k.box(Vector3(cx, 3.1, cz - 4.0), Vector3(14, 6.0, 9), 0.0, "metal_dark")
	for i in 6:
		var x := cx - 7.5 + i * 3.0
		k.box(Vector3(x, 28, cz + 9.08), Vector3(0.22, 44, 0.16), 0.0, "gold", false)
		k.cylinder(Vector3(x, Y, cz + 8.6), 0.32, 5.9, "gold", true, 16)
	for i in 7:
		k.box(Vector3(cx - 8.08, 28, cz - 9.0 + i * 3.0), Vector3(0.16, 44, 0.22), 0.0, "gold", false)
	for y: float in [12.0, 20.0, 28.0, 36.0, 44.0]:
		k.box(Vector3(cx, y, cz + 9.1), Vector3(16.3, 0.09, 0.05), 0.0, "neon_red", false)
		k.box(Vector3(cx - 8.1, y, cz), Vector3(0.05, 0.09, 18.3), 0.0, "neon_red", false)
	k.box(Vector3(cx, 3.0, cz + 0.55), Vector3(5.0, 4.2, 0.08), 0.0, "neon_red", false)
	k.box(Vector3(cx, 3.0, cz + 0.6), Vector3(0.18, 4.2, 0.08), 0.0, "gold", false)
	k.light(Vector3(cx, 4.5, cz + 6.0), GOLD, 2.4, 14.0)


static func _mega(k: Kit) -> void:
	var z := -84.0
	# tower deck at y 16
	k.box(Vector3(153, 15.8, z), Vector3(14, 0.4, 8), 0.0, "metal_dark")
	k.floor_rect(146, z - 4, 160, z + 4, 16.001, "ramp_steel")
	for x: float in [147.0, 159.0]:
		for dz: float in [-3.4, 3.4]:
			k.truss(Vector3(x, Y, z + dz), Vector3(x, 15.6, z + dz), 0.7)
			k.solid_box_only(Vector3(x, 7.9, z + dz), Vector3(0.7, 15.5, 0.7))
	k.round_rail(PackedVector3Array([Vector3(154, 16.9, z + 3.85), Vector3(146.2, 16.9, z + 3.85)]), 16.0, "neon_red")
	k.round_rail(PackedVector3Array([Vector3(159.8, 16.9, z - 3.0), Vector3(159.8, 16.9, z + 3.85)]), 16.0, "neon_red")
	# access ramp from the plaza floor
	var af := Vector3(157, Y, -136)
	var access := Kit.bank_profile(48.0, 16.0 - Y, true)
	k.ramp(af, PI, 6.0, access, "ramp_steel", "", "neon_amber")
	k.joins.append({"foot": af, "dir": Vector3(0, 0, 1)})
	# roll-in, 14 m gap, landing, quarter
	var lip_y := 2.4 - Y
	var probe := Kit.angle_profile(16.0 - Y, [[6.0, -32.0], [0.001, -32.0], [10.0, 15.0]])
	var straight := (probe[probe.size() - 1].y - lip_y) / sin(deg_to_rad(32.0))
	var roll := Kit.angle_profile(16.0 - Y, [[6.0, -32.0], [straight, -32.0], [10.0, 15.0]])
	var rf := Vector3(146, Y, z)
	k.ramp(rf, PI / 2, 8.0, roll, "ramp_ply", "", "neon_red")
	# a second way down: off the kicker at the edge of the deck, onto a rail down the face, and back to the wood
	# ten metres before the lip, where the transition still sends you through the ring
	k.kicker(Vector3(148.0, 16.001, z + 2.9), PI / 2, 1.5, 0.35, 20.0, "ramp_steel", "neon_amber")
	var down := PackedVector3Array([Vector3(145.75, 16.62, z + 2.9)]) # level with the deck first, so you can step onto it
	var under: Array = [15.95]
	var end := Dress.length(roll) - 11.0
	var s := 1.7
	while s < end:
		var at: Vector2 = Dress.at(roll, s)[0]
		down.append(Vector3(rf.x - at.x, Y + at.y + 0.55, z + 2.9))
		under.append(Y + at.y)
		s += 1.0
	k.round_rail(down, 0.0, "neon_amber", under)
	var lip_x := 146.0 - roll[roll.size() - 1].x
	var lip_top := Y + roll[roll.size() - 1].y
	k.tube(PackedVector3Array([Vector3(lip_x, lip_top, z - 4), Vector3(lip_x, lip_top, z + 4)]), 0.05, "neon_red")
	var land := Kit.angle_profile(lip_y, [[3.0, -22.0], [6.0, 0.0]], 0.5, -22.0)
	for i in land.size():
		land[i].y = maxf(0.0, land[i].y)
	land[land.size() - 1].y = 0.0
	var land_x := lip_x - 14.0
	k.launcher(Vector3(lip_x, lip_top, z), Vector3(-1, 0, 0), 4.0, Vector3(land_x - 1.4, Y + lip_y - 0.35, z), null, 1.3)
	k.ramp(Vector3(land_x, Y, z), PI / 2, 9.0, land, "ramp_ply", "metal_dark", "neon_red")
	k.joins.append({"foot": Vector3(land_x - land[land.size() - 1].x, Y, z), "dir": Vector3(1, 0, 0)})
	k.tube(PackedVector3Array([Vector3(land_x, Y + lip_y, z - 4.5), Vector3(land_x, Y + lip_y, z + 4.5)]), 0.05, "neon_amber")
	for i in 9:
		k.box(Vector3(land_x + 0.02, Y + 1.7, z - 4.0 + i), Vector3(0.03, 0.55, 0.4), 0.0, "hazard", false)
		k.box(Vector3(lip_x - 0.02, Y + 1.5, z - 4.0 + i), Vector3(0.03, 0.55, 0.4), 0.0, "hazard", false)
	k.quarter_pipe(Vector3(land_x - land[land.size() - 1].x - 4.0, Y, z), PI / 2, 10.0, 6.0, 5.2, 2.0, "ramp_ply", "neon_red")
	_halo(k, (lip_x + land_x) * 0.5, z)
	Mega.build(k, af, access, rf, roll, Vector3(land_x, Y, z), land)
	k.light(Vector3(146, 18.5, z), GOLD, 2.2, 14.0)
	k.light(Vector3(land_x + 5.0, 7.0, z + 6.0), RED, 2.4, 18.0)
	k.tag(Vector3(136, 3.0, z + 4.02), Vector3(0, 0, 1), "Chrome Heights")
