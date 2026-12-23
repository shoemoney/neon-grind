## Secrets: three a district, plus one off Neon Row. Hidden lines, high perches and transfers.
## Each needs more than riding past, and each carries a small brass star. LIST is what the story owner reads:
## `pos` is where the rider's wheels are when he has earned it, `radius` how near counts.
const Kit := preload("res://world/skate_kit.gd")
const Plaza := preload("res://world/parks/plaza.gd")
const Y := 0.15

const LIST: Array[Dictionary] = [
	{"id": "tightrope", "name": "The Tightrope", "district": "Diamond Plaza", "kind": "transfer", "pos": Vector3(-25.0, 4.42, -20.6), "radius": 1.8,
		"from": "The Crown", "how": "Grind the Crown to the top of its turn, ollie holding left and catch the wire. It crosses the kidney pool to the west gallery."},
	{"id": "blade_walk", "name": "Blade Walk", "district": "Diamond Plaza", "kind": "line", "pos": Vector3(19.0, 3.68, -41.0), "radius": 1.8,
		"from": "North-east gallery deck", "how": "Ride north up the deck, ollie onto the lead-in rail as it bends left and grind the top edge of The Arc. It drops you into the big bowl."},
	{"id": "noodle_roof", "name": "Noodle Roof", "district": "Diamond Plaza", "kind": "perch", "pos": Vector3(-43.0, 2.76, 38.0), "radius": 1.9,
		"from": "First west deck", "how": "A full ollie off the south-west corner of the deck lands on the noodle cart's awning."},
	{"id": "sluice_bar", "name": "Shut the Gate", "district": "The Cut", "kind": "transfer", "pos": Vector3(-125.0, 2.26, -14.62), "radius": 2.5,
		"from": "West coping, heading north", "how": "Grind the west coping to Sluice 7, ollie at the pier holding right and boardslide the gate from wall to wall."},
	{"id": "underpass", "name": "The Underpass", "district": "The Cut", "kind": "line", "pos": Vector3(-130.2, -2.95, 60.0), "radius": 1.8,
		"from": "Pyramid at z 34", "how": "A service pipe climbs off the floor and runs under the south bridge, up among the girders, then hands you to the next pipe."},
	{"id": "high_water", "name": "High Water Mark", "district": "The Cut", "kind": "perch", "pos": Vector3(-139.4, 2.1, 34.0), "radius": 1.6,
		"from": "West wall, z 24 to 44", "how": "Air out of the drain and catch the flood gauge rail hung above the coping."},
	{"id": "hogback", "name": "The Hogback", "district": "Razorback Yard", "kind": "line", "pos": Vector3(144.4, 7.02, 131.9), "radius": 1.8,
		"from": "Halfpipe east deck, heading south", "how": "Up the bank onto the vert extension, off its end, and grind over the boar's skull and down its spine."},
	{"id": "sign_writer", "name": "Sign Writer", "district": "Razorback Yard", "kind": "transfer", "pos": Vector3(118.6, 6.34, 136.15), "radius": 2.0,
		"from": "Warehouse roof, heading east", "how": "Kick off the warehouse roof onto the top of the RAZORBACKS sign. The rail bends down to the halfpipe deck."},
	{"id": "top_shelf", "name": "Top Shelf", "district": "Razorback Yard", "kind": "perch", "pos": Vector3(131.8, 5.4, 82.6), "radius": 2.2,
		"from": "Halfpipe west deck, heading north", "how": "The bent rail off the end of the deck climbs to the upper box. Hold your line and roll the lid."},
	{"id": "golden_line", "name": "Through the Horns", "district": "Chrome Heights", "kind": "line", "pos": Vector3(106.5, 14.62, -84.0), "radius": 2.5,
		"from": "Mega ramp deck", "how": "Do not drop in. Grind the cable on the north side of the deck: it threads the horns of the Halo and runs down to the top terrace."},
	{"id": "gold_lip", "name": "The Gold Lip", "district": "Chrome Heights", "kind": "perch", "pos": Vector3(151.0, 6.54, -140.25), "radius": 2.0,
		"from": "Top terrace, east side", "how": "Launch off the terrace between the ledge and the quarter. The rail crosses the court and runs the canopy of the lobby."},
	{"id": "backstage", "name": "Backstage", "district": "Chrome Heights", "kind": "line", "pos": Vector3(143.0, 1.25, -84.0), "radius": 1.8,
		"from": "Under the mega ramp", "how": "Duck under the hoardings: there is a rail and a quarter where nobody films."},
	{"id": "fire_escape", "name": "Fire Escape", "district": "Shoe HQ", "kind": "line", "pos": Vector3(-22.3, 7.2, 153.6), "radius": 2.0,
		"from": "Alley west of the house", "how": "The handrail of the fire escape climbs the side wall all the way to the roof."},
	{"id": "acid_drop", "name": "House Call", "district": "Shoe HQ", "kind": "transfer", "pos": Vector3(10.0, 1.2, 130.6), "radius": 2.6,
		"from": "The roof of the house", "how": "Hit the kicker on the roof edge and drop seven metres into the south quarter pipe."},
	{"id": "top_of_the_shoe", "name": "Laced Up", "district": "Shoe HQ", "kind": "perch", "pos": Vector3(0.0, 4.7, 107.2), "radius": 1.9,
		"from": "The shoebox", "how": "Clear the gap from the box to the toe with speed and ride the laces to the ankle."},
	{"id": "crosstown", "name": "Crosstown", "district": "Neon Row", "kind": "transfer", "pos": Vector3(60.0, 5.7, -97.0), "radius": 2.2,
		"from": "East roof", "how": "A cable leaves the east roof, crosses the street over the traffic and lands on the Chrome Heights gallery."},
]


static func build(k: Kit) -> void:
	for part: Array in [["SecretsPlaza", _plaza], ["SecretsCut", _cut], ["SecretsYard", _yard], ["SecretsHeights", _heights], ["SecretsHQ", _hq], ["SecretsRoof", _roof]]:
		k.begin(part[0])
		(part[1] as Callable).call(k)
		k.commit()


## Cable or slim rail through control points: visual, glow and rail in one.
static func _run(k: Kit, ctrl: Array, neon: String, kind: String = "rail", per: int = 6) -> Rail:
	var pts := Plaza.catmull(ctrl, per)
	var tube: PackedVector3Array = []
	var glow: PackedVector3Array = []
	for p: Vector3 in pts:
		tube.append(p + Vector3.DOWN * 0.035)
		glow.append(p + Vector3.DOWN * 0.085)
	k.tube(tube, 0.035, "chrome", false, 7)
	k.tube(glow, 0.013, neon, false, 4)
	for e: int in [0, pts.size() - 1]:
		k.box(tube[e], Vector3(0.12, 0.12, 0.12), 0.0, "metal_dark", false)
	return k.register(pts, kind)


static func _strut(k: Kit, a: Vector3, b: Vector3, r: float = 0.045) -> void:
	k.tube(PackedVector3Array([a, b]), r, "metal_dark", false, 6)


## The brass star. Hung under a line, or laid flat on a perch.
static func _star(k: Kit, id: String, flat: bool = false, mat: String = "star_gold") -> void:
	for e: Dictionary in LIST:
		if e.id != id:
			continue
		var at: Vector3 = e.pos
		if flat:
			k.star(at + Vector3(0, 0.012, 0), 0.42, 0.0, mat)
			return
		at += Vector3.DOWN * 0.46
		_strut(k, at + Vector3.UP * 0.4, at + Vector3.UP * 0.22, 0.012)
		for turn: float in [0.0, PI / 2]: # crossed, so it reads from any side
			for face: float in [1.0, -1.0]:
				var n := Basis(Vector3.UP, turn) * Vector3(0, 0, face)
				var u := Basis(Vector3.UP, turn) * Vector3.RIGHT
				for i in 10:
					var a0 := PI / 2 + TAU * i / 10.0
					var a1 := PI / 2 + TAU * (i + 1) / 10.0
					var r0 := 0.24 if i % 2 == 0 else 0.1
					var r1 := 0.1 if i % 2 == 0 else 0.24
					k.tri(mat, at + n * 0.03, at + (u * cos(a0) + Vector3.UP * sin(a0)) * r0, at + (u * cos(a1) + Vector3.UP * sin(a1)) * r1, n, n, n, false)


static func _plaza(k: Kit) -> void:
	# off the top of the Crown, across the pool, to the west gallery
	_run(k, [Vector3(-9.3, 4.95, 1.6), Vector3(-9.35, 4.95, -3.4), Vector3(-12.2, 4.8, -9.6), Vector3(-18.0, 4.62, -15.2), Vector3(-25.0, 4.42, -20.6), Vector3(-34.0, 4.18, -25.4), Vector3(-39.8, 4.0, -28.4), Vector3(-41.2, 3.92, -31.0)], "neon_teal", "wire", 7)
	_strut(k, Vector3(-9.3, Y, 1.7), Vector3(-9.3, 4.85, 1.7), 0.06)
	_strut(k, Vector3(-18.0, Y, -15.2), Vector3(-18.0, 4.5, -15.2), 0.05)
	_star(k, "tightrope")
	# The Arc's top edge, with a lead-in off the gallery deck
	var c := Vector3(19.0, Y, -29.0)
	var pts := Plaza.catmull([Vector3(28.2, 2.02, -32.4), Vector3(28.15, 2.1, -35.0), Vector3(27.5, 2.3, -37.6), Vector3(25.7, 2.56, -39.35)], 5)
	var lead := pts.duplicate()
	for i in 11: # the same wave the blade is cut to
		var t := i / 10.0
		var a := lerpf(-PI * 0.38, -PI * 0.62, t)
		pts.append(c + Vector3(cos(a) * 12.0, 2.6 + 0.9 * sin(PI * t) + 0.08, sin(a) * 12.0))
	lead.append(pts[lead.size()])
	k.tube(lead, 0.035, "chrome", false, 7)
	k.register(pts, "rail")
	_strut(k, Vector3(27.5, 1.55, -37.6), Vector3(27.5, 2.26, -37.6))
	_strut(k, Vector3(28.2, 1.55, -32.5), Vector3(28.2, 1.98, -32.5))
	for s: float in [-1.0, 1.0]: # flush in the blade's top edge
		k.box(Vector3(19.0 + s * 0.4, 3.71, -41.0), Vector3(0.09, 0.1, 0.4), 0.0, "brass", false)
	# a lid on the noodle cart you can stand on
	var roof := Vector3(-43.0, 2.68, 38.0)
	k.box(roof, Vector3(3.6, 0.14, 2.8), 0.0, "chrome")
	for i in 9:
		k.box(roof + Vector3(-1.6 + i * 0.4, -0.02, 0), Vector3(0.4, 0.18, 2.86), 0.0, "paint_magenta" if i % 2 == 0 else "paint_white", false)
	for z: float in [-1.42, 1.42]:
		k.edge_rail(PackedVector3Array([roof + Vector3(-1.8, 0.09, z), roof + Vector3(1.8, 0.09, z)]))
	_star(k, "noodle_roof", true)


static func _cut(k: Kit) -> void:
	# the lower beam of Sluice 7
	k.edge_rail(PackedVector3Array([Vector3(-138.2, 2.26, -14.62), Vector3(-111.8, 2.26, -14.62)]), "rail")
	_star(k, "sluice_bar")
	# service pipe up into the girders of the south bridge
	var under := Plaza.catmull([Vector3(-130.2, -4.35, 42.5), Vector3(-130.2, -4.1, 45.5), Vector3(-130.2, -3.1, 51.5), Vector3(-130.2, -2.95, 56.0), Vector3(-130.2, -2.95, 64.0), Vector3(-130.1, -3.15, 69.0), Vector3(-129.7, -4.0, 75.0)], 5)
	var pipe: PackedVector3Array = []
	for p: Vector3 in under:
		pipe.append(p + Vector3.DOWN * 0.12)
	k.tube(pipe, 0.12, "ramp_steel", false, 10)
	k.register(under, "rail")
	for i: int in [2, 9, 14, 19, 24, 29]:
		k.tube(PackedVector3Array([pipe[i], pipe[i].lerp(pipe[i + 1], 0.2)]), 0.15, "neon_teal" if i in [2, 29] else "metal_dark", false, 10)
		if i in [9, 14, 19]: # hung from the deck
			_strut(k, pipe[i], Vector3(-130.2 - 0.9, -0.62, pipe[i].z), 0.035)
	_star(k, "underpass")
	# flood gauge above the west coping
	var a := Vector3(-139.4, 2.1, 24.0)
	var b := Vector3(-139.4, 2.1, 44.0)
	_run(k, [a, b], "neon_amber")
	for i in 6:
		var p := a.lerp(b, i / 5.0)
		k.box(Vector3(p.x - 0.55, 1.35, p.z), Vector3(0.12, 2.4, 0.12), 0.0, "metal_dark", false)
		_strut(k, Vector3(p.x - 0.55, 1.75, p.z), p + Vector3.DOWN * 0.05, 0.035)
		for j in 5:
			k.box(Vector3(p.x - 0.48, 0.45 + j * 0.42, p.z), Vector3(0.02, 0.05, 0.3 if j % 2 else 0.18), 0.0, "paint_amber", false)
	_star(k, "high_water")


static func _yard(k: Kit) -> void:
	# a bank up to the vert extension, then the boar from brow to tail
	k.bank(Vector3(140.8, Y + 4.0, 112.0), PI, 2.0, 4.6, 1.6, "ramp_ply", "neon_amber")
	var spine := _run(k, [Vector3(140.6, 6.15, 124.3), Vector3(142.2, 6.55, 127.6), Vector3(143.75, 6.92, 130.2), Vector3(144.35, 7.02, 131.9), Vector3(144.4, 6.55, 133.6), Vector3(144.4, 5.8, 135.6),
		Vector3(144.4, 5.3, 139.2), Vector3(144.4, 4.95, 142.0), Vector3(144.4, 4.68, 144.6)], "neon_amber")
	k.launcher(Vector3(140.8, Y + 5.6, 123.4), Vector3(0, 0, 1), 1.0, Vector3.ZERO, spine)
	_strut(k, Vector3(143.75, 6.85, 130.2), Vector3(144.1, 6.2, 131.0))
	_strut(k, Vector3(140.9, 6.1, 124.6), Vector3(141.4, 5.3, 123.3))
	_star(k, "hogback")
	# roof kicker onto the sign, and a rail that bends off its end down to the halfpipe
	var roof := Y + 4.3
	var run := k.kicker(Vector3(109.4, roof, 137.7), -PI / 2, 1.9, 0.5, 28.0, "ramp_steel", "neon_magenta")
	var top := _run(k, [Vector3(108.0, 6.34, 136.15), Vector3(114.0, 6.34, 136.15), Vector3(119.4, 6.34, 136.1), Vector3(122.2, 6.05, 134.4), Vector3(123.2, 5.5, 130.6), Vector3(123.2, 4.86, 125.0)], "neon_magenta")
	k.launcher(Vector3(109.4 + run, roof + 0.5, 137.7), Vector3(1, 0, 0), 1.0, Vector3.ZERO, top)
	_strut(k, Vector3(122.2, 6.0, 134.4), Vector3(122.2, 4.3, 134.4))
	_star(k, "sign_writer")
	# bent rail off the north end of the west deck, up to the lid of the stacked boxes
	_run(k, [Vector3(123.2, 4.78, 101.0), Vector3(123.2, 4.95, 96.5), Vector3(124.3, 5.35, 90.6), Vector3(126.6, 5.75, 85.6), Vector3(129.4, 5.86, 83.0)], "neon_amber")
	_run(k, [Vector3(134.0, 5.75, 82.7), Vector3(137.6, 4.6, 83.3), Vector3(141.6, 3.3, 83.9)], "neon_amber", "wire")
	_strut(k, Vector3(124.3, 5.3, 90.6), Vector3(124.3, 2.75, 85.2))
	_star(k, "top_shelf", true)


static func _heights(k: Kit) -> void:
	# deck -> horns of the Halo -> top terrace
	_run(k, [Vector3(153.5, 16.72, -87.1), Vector3(146.0, 16.85, -87.1), Vector3(136.0, 16.6, -86.7), Vector3(122.0, 15.7, -85.2), Vector3(106.5, 14.62, -84.0), Vector3(95.6, 12.9, -86.4),
		Vector3(89.4, 10.6, -94.6), Vector3(87.8, 8.5, -107.0), Vector3(88.0, 6.72, -121.6)], "neon_red", "wire", 8)
	for x: float in [153.2, 147.4]:
		_strut(k, Vector3(x, 16.0, -87.1), Vector3(x, 16.72, -87.1))
	_strut(k, Vector3(88.0, 6.0, -121.4), Vector3(88.0, 6.68, -121.4))
	_star(k, "golden_line")
	# terrace -> over the court -> along the canopy
	var lip := _run(k, [Vector3(121.6, 6.6, -131.4), Vector3(127.0, 6.95, -132.0), Vector3(134.0, 7.05, -135.0), Vector3(139.6, 6.8, -139.0), Vector3(143.6, 6.54, -140.25), Vector3(151.0, 6.54, -140.25), Vector3(155.2, 6.5, -140.1), Vector3(156.8, 6.1, -138.2), Vector3(157.0, 5.4, -135.0)], "neon_red")
	k.launcher(Vector3(119.9, 6.0, -131.4), Vector3(1, 0, 0), 1.2, Vector3.ZERO, lip)
	for p: Vector3 in [Vector3(121.8, 3.0, -131.4), Vector3(134.0, Y, -135.0)]:
		_strut(k, p, Vector3(p.x, 6.55 if p.y > 1.0 else 7.0, p.z), 0.05)
	_star(k, "gold_lip")
	# where nobody films
	k.round_rail(PackedVector3Array([Vector3(129.5, Y + 0.55, -84.0), Vector3(136.0, Y + 0.65, -84.0), Vector3(144.5, Y + 1.2, -84.0)]), Y, "neon_red")
	k.quarter_pipe(Vector3(149.4, Y, -84.0), -PI / 2, 5.4, 1.7, 1.35, 0.8, "ramp_ply", "neon_red")
	_star(k, "backstage")


static func _hq(k: Kit) -> void:
	# the fire escape: landings bolted to the west wall, one long handrail to the roof
	_run(k, [Vector3(-23.2, 0.85, 140.6), Vector3(-23.2, 1.0, 143.2), Vector3(-22.9, 3.6, 147.6), Vector3(-22.3, 7.2, 153.6), Vector3(-21.5, 8.02, 156.0), Vector3(-19.4, 8.05, 156.9)], "neon_amber")
	for i in 3:
		var z := 146.2 + i * 3.7
		var y := 2.1 + i * 2.2
		k.box(Vector3(-21.0, y, z), Vector3(1.3, 0.08, 2.4), 0.0, "metal_dark", false)
		k.box(Vector3(-21.62, y + 0.95, z), Vector3(0.05, 0.05, 2.4), 0.0, "ramp_steel", false)
		for dz: float in [-1.15, 0.0, 1.15]:
			k.box(Vector3(-21.62, y + 0.48, z + dz), Vector3(0.05, 0.95, 0.05), 0.0, "ramp_steel", false)
		_strut(k, Vector3(-20.3, y - 1.0, z), Vector3(-21.6, y - 0.04, z), 0.035)
		_strut(k, Vector3(-21.6, y, z), Vector3(-22.75 + i * 0.2, y + 0.5, z), 0.03)
		if i < 2: # flight between landings
			for j in 8:
				k.box(Vector3(-21.0, y + 0.24 * (j + 1), z + 1.2 + j * 0.17), Vector3(0.9, 0.04, 0.24), 0.0, "ramp_steel", false)
	_strut(k, Vector3(-23.2, Y, 141.0), Vector3(-23.2, 0.82, 141.0))
	_star(k, "fire_escape")
	# seven metres off the roof into the quarter
	var roof := Y + 7.3
	var run := k.kicker(Vector3(10.0, roof, 143.0), 0.0, 3.2, 0.5, 24.0, "ramp_steel", "neon_amber")
	k.launcher(Vector3(10.0, roof + 0.5, 143.0 - run), Vector3(0, 0, -1), 1.6, Vector3(10.0, 1.25, 130.75), null, 0.5)
	k.star(Vector3(10.0, roof + 0.012, 145.2), 0.6, PI, "brass")
	_star(k, "top_of_the_shoe")


static func _roof(k: Kit) -> void:
	_run(k, [Vector3(41.5, 6.62, -86.2), Vector3(48.0, 6.8, -88.4), Vector3(60.0, 5.7, -97.0), Vector3(69.6, 4.6, -106.0), Vector3(72.87, 4.02, -113.0)], "neon_blue", "wire", 7)
	_strut(k, Vector3(41.7, 6.0, -86.3), Vector3(41.7, 6.6, -86.3))
	_star(k, "crosstown")
