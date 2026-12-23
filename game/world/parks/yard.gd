## P3 Razorback Yard: fenced scrapyard, container lines, 4 m halfpipe, crane rail, gang warehouse.
const Kit := preload("res://world/skate_kit.gd")
const Hog := preload("res://world/parks/hog.gd")
const Y := 0.15
const MAG := Color("ff2e88")
const AMBER := Color("ffb020")


static func build(k: Kit) -> void:
	k.begin("Yard")
	# oily asphalt lanes between poured pads, brick where the old foundry stood
	k.floor_plan(Rect2(72, 72, 88, 88), Y, "concrete_dark", [[Rect2(72, 72, 88, 8.5), "asphalt"], [Rect2(72, 88, 88, 9), "asphalt"], [Rect2(141.8, 80, 9, 80), "asphalt"],
		[Rect2(74, 97, 14, 46), "brick_floor"], [Rect2(88, 136, 14, 24), "brick_floor"], [Rect2(96, 97, 24, 12), "poured"], [Rect2(126, 126, 15.8, 34), "poured"]])
	_fence(k)
	_containers(k)
	_halfpipe(k)
	_crane(k)
	_warehouse(k)
	_dock(k)
	_vert(k)
	_street(k)
	_throat(k)
	_scrap(k)
	k.commit()
	k.mark("yard", Vector3(112, 0.25, 96))


static func _fence_run(k: Kit, a: Vector3, b: Vector3) -> void:
	var len := a.distance_to(b)
	var n := maxi(1, roundi(len / 3.0))
	var d := (b - a) / n
	var yaw := atan2(-d.z, d.x)
	for i in n + 1:
		k.box(a + d * i + Vector3(0, 1.15, 0), Vector3(0.12, 2.3, 0.12), 0.0, "metal_dark", false)
		k.box(a + d * i + Vector3(0, 2.36, 0), Vector3(0.16, 0.1, 0.16), 0.0, "neon_magenta", false)
	for y: float in [0.12, 1.15]:
		k.tube(PackedVector3Array([a + Vector3(0, y, 0), b + Vector3(0, y, 0)]), 0.03, "metal_dark")
	for i in n:
		var p := a + d * i
		for j in 5:
			var t0 := float(j) / 5.0
			k.tube(PackedVector3Array([p + d * t0 + Vector3(0, 0.12, 0), p + d * minf(1.0, t0 + 0.55) + Vector3(0, 2.18, 0)]), 0.008, "chrome", false, 4)
			k.tube(PackedVector3Array([p + d * t0 + Vector3(0, 2.18, 0), p + d * minf(1.0, t0 + 0.55) + Vector3(0, 0.12, 0)]), 0.008, "chrome", false, 4)
	k.round_rail(PackedVector3Array([a + Vector3(0, 2.25, 0), b + Vector3(0, 2.25, 0)]), a.y + 2.2, "neon_magenta")
	var mid := (a + b) * 0.5
	var shape := BoxShape3D.new()
	shape.size = Vector3(len, 2.2, 0.12)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	body.position = mid + Vector3(0, 1.1, 0)
	body.rotation.y = yaw
	k.add_node(body)


static func _fence(k: Kit) -> void:
	for seg: Array in [[72.5, 88.0], [104.0, 128.0], [142.0, 159.5]]:
		_fence_run(k, Vector3(seg[0], Y, 72.5), Vector3(seg[1], Y, 72.5))
	for seg: Array in [[72.5, 96.0], [110.0, 124.0], [138.0, 159.5]]:
		_fence_run(k, Vector3(72.5, Y, seg[0]), Vector3(72.5, Y, seg[1]))
	_fence_run(k, Vector3(72.5, Y, 159.5), Vector3(159.5, Y, 159.5))
	_fence_run(k, Vector3(159.5, Y, 72.5), Vector3(159.5, Y, 159.5))
	# hazard stripes across the gates
	for g: Array in [[96.0, 72.9, true], [135.0, 72.9, true], [72.9, 103.0, false], [72.9, 131.0, false]]:
		for i in 14:
			var off := -6.5 + i
			var along_x: bool = g[2]
			var p := Vector3(float(g[0]) + (off if along_x else 0.0), Y + 0.006, float(g[1]) + (0.0 if along_x else off))
			k.box(p, Vector3(0.45, 0.01, 0.6), 0.6, "hazard", false)


static func _containers(k: Kit) -> void:
	# wallride / gap line along the north side
	# Upper boxes sit back (north) so the south top edges stay one clean grind line.
	for c: Array in [[84.0, 0.0, "container_rust"], [93.8, 0.0, "container_blue"], [103.6, 0.0, "container_rust"], [103.6, 2.6, "container_blue"],
			[122.0, 0.0, "container_blue"], [131.8, 0.0, "container_rust"], [131.8, 2.6, "container_rust"], [141.4, 0.0, "container_blue"]]:
		var upper := float(c[1]) > 0.0
		var covered: bool = not upper and (c[0] == 103.6 or c[0] == 131.8)
		k.container(Vector3(c[0], Y + float(c[1]), 82.4 if upper else 84.0), 0.0, c[2], "neon_magenta", [1.0] if covered else [-1.0, 1.0])
	for x: float in [84.0, 122.0]:
		k.wedge(Vector3(x, Y, 93.2), 0.0, 4.0, 7.95, 2.6, "ramp_steel", "neon_magenta")
	# the freight line: up the wedge and along three boxes with a gap between each
	k.wedge(Vector3(153, Y, 88.6), PI, 3.4, 8.0, 2.6, "ramp_steel", "neon_magenta")
	for c: Array in [[99.6, "container_rust"], [108.6, "container_blue"], [117.6, "container_rust"]]:
		k.container(Vector3(153, Y, c[0]), PI / 2, c[1], "neon_magenta")
	for x: float in [93.8, 122.0, 141.4]:
		k.tag(Vector3(x, Y + 1.35, 85.3), Vector3(0, 0, 1), "Razorback Yard")
		k.tag(Vector3(x, Y + 1.35, 82.7), Vector3(0, 0, -1), "Razorback Yard")


static func _halfpipe(k: Kit) -> void:
	var c := Vector3(132, Y, 112)
	k.decal("tag:tag_rival", c + Vector3(0, 0.012, 0), Vector3.UP, Vector3(1, 0, 0), 9.0, 3.9) # the first piece up is their own, whole
	k.half_pipe(c, -PI / 2, 24.0, 3.8, 4.0, 8.0, 2.0, "ramp_ply", "neon_magenta")
	for s: float in [-1.0, 1.0]:
		for z: float in [-11.0, 11.0]:
			if s < 0.0 or z < 0.0: # the south-east corner is the take-off for the Hogback line
				k.mast(Vector3(c.x + s * 9.3, Y + 4.0, c.z + z), 3.2, c, MAG, 0.0, "neon_magenta")
	# short range so the magenta does not wash through the warehouse wall
	k.light(c + Vector3(0, 4.5, -13.0), MAG, 1.7, 12.0)
	k.light(Vector3(143.6, 2.6, 125.6), Color(1.0, 0.8, 0.62), 0.8, 11.0) # throws up at the boar


static func _crane(k: Kit) -> void:
	k.container(Vector3(86, Y, 132), PI / 2, "container_rust", "neon_magenta")
	k.wedge(Vector3(86, Y, 143.2), 0.0, 3.0, 8.2, 2.6, "ramp_steel", "neon_magenta")
	var a := Vector3(86, 3.25, 128.6)
	var b := Vector3(86, 0.95, 108)
	k.round_rail(PackedVector3Array([a + Vector3(0, 0, 0.6), a, b, b + Vector3(0, 0, -1.6)]), 100.0, "neon_magenta")
	k.truss(a + Vector3(0, -0.42, 0), b + Vector3(0, -0.42, 0), 0.4, "hazard")
	# crane: mast, jib and hangers holding the rail
	var foot := Vector3(78, Y, 118)
	k.truss(foot, foot + Vector3(0, 11, 0), 1.2, "hazard")
	k.solid_box_only(foot + Vector3(0, 5.5, 0), Vector3(1.2, 11.0, 1.2))
	k.truss(foot + Vector3(-3.5, 11, 0), foot + Vector3(12.0, 11, 0), 0.7, "hazard")
	k.box(foot + Vector3(-3.3, 10.4, 0), Vector3(1.6, 1.2, 1.2), 0.0, "metal_dark", false)
	for t: float in [0.25, 0.75]:
		k.tube(PackedVector3Array([foot + Vector3(8, 10.7, 0), a.lerp(b, t) + Vector3(0, -0.5, 0) + Vector3(-0.25, 0, 0)]), 0.025, "chrome", false, 5)
	k.box(foot + Vector3(0, 11.6, 0), Vector3(0.3, 0.3, 0.3), 0.0, "neon_red", false)


static func _warehouse(k: Kit) -> void:
	var t := 0.4
	var h := 4.1
	var cy := Y + h * 0.5
	# north wall with door 110..118, west wall with door 142..150, solid south and east
	for w: Array in [[102.0, 110.0, 136.2], [118.0, 126.0, 136.2], [102.0, 126.0, 155.8]]:
		k.box(Vector3((float(w[0]) + float(w[1])) * 0.5, cy, w[2]), Vector3(float(w[1]) - float(w[0]), h, t), 0.0, "brick")
	for w: Array in [[136.4, 142.0, 102.2], [150.0, 155.6, 102.2], [136.4, 155.6, 125.8]]:
		k.box(Vector3(w[2], cy, (float(w[0]) + float(w[1])) * 0.5), Vector3(t, h, float(w[1]) - float(w[0])), 0.0, "brick")
	k.box(Vector3(114, Y + h + 0.05, 146), Vector3(24, 0.3, 20), 0.0, "metal_dark")
	var top := Y + h + 0.2
	k.edge_rail(PackedVector3Array([Vector3(102, top, 136), Vector3(126, top, 136)]))
	k.edge_rail(PackedVector3Array([Vector3(102, top, 156), Vector3(126, top, 156)]))
	k.edge_rail(PackedVector3Array([Vector3(102, top, 136), Vector3(102, top, 156)]))
	k.edge_rail(PackedVector3Array([Vector3(126, top, 136), Vector3(126, top, 143)]))
	k.edge_rail(PackedVector3Array([Vector3(126, top, 149), Vector3(126, top, 156)]))
	k.bank(Vector3(140, Y, 146), PI / 2, 6.0, 14.0, top - Y, "ramp_steel", "neon_magenta")
	k.flat_rail(Vector3(106, top, 146), Vector3(120, top, 146), 0.55, "neon_magenta")
	k.kicker(Vector3(108, top, 140), PI / 2, 3.0, 0.6, 26.0, "ramp_steel", "neon_magenta")
	for x: float in [110.0, 118.0]:
		k.box(Vector3(x, Y + 1.8, 135.97), Vector3(0.12, 3.6, 0.08), 0.0, "neon_magenta", false)
	k.box(Vector3(114, Y + 3.65, 135.97), Vector3(8.1, 0.12, 0.08), 0.0, "neon_magenta", false)
	_sign(k, "RAZORBACKS", Vector3(114, top + 1.0, 136.0), PI, MAG)
	k.box(Vector3(114, top + 1.0, 136.15), Vector3(12, 1.7, 0.15), 0.0, "metal_dark", false)
	for x: float in [109.0, 119.0]:
		k.box(Vector3(x, top + 0.2, 136.2), Vector3(0.12, 0.6, 0.12), 0.0, "metal_dark", false)
	for x: float in [106.0, 122.0]:
		k.tag(Vector3(x, 1.6, 135.98), Vector3(0, 0, -1), "Razorback Yard")
		k.tag(Vector3(x, 1.6, 156.08), Vector3(0, 0, 1), "Razorback Yard")


static func _sign(k: Kit, text: String, pos: Vector3, yaw: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	if ResourceLoader.exists("res://assets/fonts/BlackOpsOne-Regular.ttf"):
		l.font = load("res://assets/fonts/BlackOpsOne-Regular.ttf")
	l.font_size = 220
	l.pixel_size = 0.006
	l.outline_size = 0
	l.modulate = color * 1.8
	l.position = pos
	l.rotation.y = yaw
	l.double_sided = false
	l.visibility_range_end = 90.0
	k.add_node(l)


## The loading dock across the middle: hazard lip to the north, hips west, a step pyramid of pallets on top.
static func _dock(k: Kit) -> void:
	k.mesa(Rect2(92, 113.5, 21, 9.5), Y, Y + 1.1, {"n": ["ledge", 100.6, 106.4], "w": "bank", "s": "bank", "e": "bank"}, "poured", "concrete", "neon_magenta")
	var top := Y + 1.1
	k.stair_set(Vector3(103.5, top, 113.5), 0.0, 6, 4.4, Y, [0.0], true, "neon_magenta")
	k.ledge(PackedVector3Array([Vector3(94.5, top, 118.4), Vector3(100.5, top, 118.4)]), 0.42, 1.0, "granite", "neon_magenta")
	k.flat_rail(Vector3(106.0, top, 118.4), Vector3(112.0, top, 118.4), 0.5, "neon_magenta")
	for x0: float in [92.0, 107.4]:
		for i in 11:
			var x := x0 + 0.3 + i * 0.5
			if x < x0 + 8.0 and x < 112.8 and (x < 100.2 or x > 106.8):
				k.box(Vector3(x, top + 0.006, 114.35), Vector3(0.24, 0.008, 0.7), 0.5, "hazard_flat", false)
	# foundation of the foundry: brick hip between the dock and the south wall
	k.mesa(Rect2(90.6, 145.5, 5.4, 7.5), Y, Y + 0.85, {"n": "bank", "e": "bank", "s": "bank", "w": "ledge"}, "brick_floor", "poured", "neon_amber")
	k.curbs([Vector3(92.0, Y, 128.4), Vector3(95.4, Y, 129.6), Vector3(98.2, Y, 131.8), Vector3(99.4, Y, 135.2)])


## Vert extension on the halfpipe: 1.6 m of dead vertical above the coping, with its own deck and rail.
static func _vert(k: Kit) -> void:
	var z0 := 116.6
	var z1 := 123.4
	var x := 132.0 + 4.0 + 3.8
	var lo := Y + 4.0
	var hi := Y + 5.6
	k.box(Vector3(x + 1.0, (lo + hi) * 0.5, (z0 + z1) * 0.5), Vector3(2.0, hi - lo, z1 - z0), 0.0, "metal_dark")
	for i in 5:
		var a := z0 + (z1 - z0) * i / 5.0
		var b := z0 + (z1 - z0) * (i + 1) / 5.0
		k.quad("ramp_ply" if i % 2 else "ply_dark", Vector3(x - 0.004, lo - 0.02, a), Vector3(x - 0.004, lo - 0.02, b), Vector3(x - 0.004, hi, b), Vector3(x - 0.004, hi, a), Vector3.LEFT, false)
	k.coping(PackedVector3Array([Vector3(x, hi, z0), Vector3(x, hi, z1)]), PackedVector3Array([Vector3.RIGHT, Vector3.RIGHT]), false, "ledge", "neon_amber")
	k.decal("tag:tag_rival", Vector3(x - 0.012, lo + 0.82, (z0 + z1) * 0.5), Vector3.LEFT, Vector3.UP, 3.2, 1.38)
	for z: float in [z0 + 0.3, z1 - 0.3]:
		k.box(Vector3(x + 1.8, hi + 0.6, z), Vector3(0.1, 1.2, 0.1), 0.0, "metal_dark", false)
	k.box(Vector3(x + 1.8, hi + 1.2, (z0 + z1) * 0.5), Vector3(0.1, 0.1, z1 - z0 - 0.5), 0.0, "neon_amber", false)


## The Hog's Throat: a trough you pump from skull to tail, inside a boar's rib cage welded out of scrap.
const HOG := Vector3(144.4, 0.15, 138.6)


static func _throat(k: Kit) -> void:
	k.half_pipe(HOG, PI / 2, 13.0, 2.4, 2.4, 1.6, 0.7, "ramp_steel", "neon_magenta")
	var half := 6.5
	# ribs: bowed pipes from deck to deck, shrinking toward the tail
	for i in 7:
		var z := HOG.z - half + 1.2 + i * 1.8
		var rise := 3.1 - i * 0.2
		var rib: PackedVector3Array = []
		for j in 17:
			var a := PI * j / 16.0
			var pinch := 1.0 + 0.1 * sin(a * 2.0) * signf(cos(a))
			rib.append(HOG + Vector3(cos(a) * 3.62 * pinch, 2.3 + sin(a) * rise, z - HOG.z + sin(a) * 0.5))
		k.tube(rib, 0.13 - i * 0.008, "container_rust", false, 7)
		k.box(rib[8], Vector3(0.5, 0.42, 0.7), 0.0, "metal_dark", false) # vertebra
		for s: float in [-1.0, 1.0]: # bristles lean out and leave the backbone clear to grind
			k.taper(PackedVector3Array([rib[8] + Vector3(s * 0.12, 0.1, 0), rib[8] + Vector3(s * 0.62, 0.72 - i * 0.05, 0.4)]), PackedFloat32Array([0.07, 0.01]), "ramp_steel", 5)
		for j: int in [2, 14]:
			k.tube(PackedVector3Array([rib[j] * 0.995 + rib[j + 1] * 0.005, rib[j + 1]]), 0.15 - i * 0.008, "neon_magenta", false, 7)
	k.tube(PackedVector3Array([HOG + Vector3(0, 5.4, -half + 1.0), HOG + Vector3(0, 4.9, 0), HOG + Vector3(0, 4.15, half - 0.8)]), 0.11, "metal_dark", false, 6)
	Hog.build(k, HOG + Vector3(0, 0, -half))


## Things left lying about: tyre stacks, pallets, cable drums. Off the riding lines, against walls and fences.
static func _scrap(k: Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for p: Vector3 in [Vector3(89.0, Y, 81.6), Vector3(99.0, Y, 81.8), Vector3(127.0, Y, 82.4), Vector3(157.4, Y, 97), Vector3(157.8, Y, 113.0), Vector3(74.4, Y, 128.4), Vector3(74.2, Y, 107), Vector3(100.6, Y, 137.8),
			Vector3(127.6, Y, 138.8), Vector3(127.6, Y, 153.2), Vector3(157.6, Y, 143.0)]:
		var n := rng.randi_range(2, 5)
		for i in n:
			var c := p + Vector3(rng.randf_range(-0.05, 0.05), 0.13 + i * 0.25, rng.randf_range(-0.05, 0.05))
			k.tube(Kit.arc_points(c, 0.27, 0.0, TAU, 14), 0.125, "rubber", true, 7)
		k.solid_box_only(p + Vector3(0, n * 0.125, 0), Vector3(0.72, n * 0.25, 0.72))
	for q: Array in [[Vector3(97.0, Y, 81.6), 0.3, 6], [Vector3(128.6, Y, 156.6), 0.1, 4], [Vector3(75.2, Y, 98.6), 1.4, 5], [Vector3(156.8, Y, 121.0), 0.2, 7], [Vector3(118.4, Y, 110.2), 0.0, 3]]:
		var at: Vector3 = q[0]
		for i in int(q[2]):
			var turn: float = float(q[1]) + rng.randf_range(-0.08, 0.08)
			var c := at + Vector3(0, 0.07 + i * 0.145, 0)
			for j in 5:
				k.box(c + Basis(Vector3.UP, turn) * Vector3(0, 0.055, -0.44 + j * 0.22), Vector3(1.2, 0.022, 0.15), turn, "ply_dark", false)
			for j in 3:
				k.box(c + Basis(Vector3.UP, turn) * Vector3(-0.53 + j * 0.53, 0, 0), Vector3(0.09, 0.09, 1.0), turn, "ply_dark", false)
		k.solid_box_only(at + Vector3(0, int(q[2]) * 0.0725, 0), Vector3(1.25, int(q[2]) * 0.145, 1.1))
	for p: Vector3 in [Vector3(98.4, Y, 156.0), Vector3(158.0, Y, 105.0)]:
		for x: float in [-0.42, 0.42]:
			k.cylinder(p + Vector3(x, 0, 0), 0.05, 0.05, "wax", false, 6)
			k.tube(PackedVector3Array([p + Vector3(x - 0.05, 0.75, 0), p + Vector3(x + 0.05, 0.75, 0)]), 0.75, "ply_dark", false, 18)
			k.quad("ply_dark", p + Vector3(x + signf(x) * 0.05, 0.2, -0.55), p + Vector3(x + signf(x) * 0.05, 0.2, 0.55), p + Vector3(x + signf(x) * 0.05, 1.3, 0.55), p + Vector3(x + signf(x) * 0.05, 1.3, -0.55), Vector3(signf(x), 0, 0), false)
		k.tube(PackedVector3Array([p + Vector3(-0.4, 0.75, 0), p + Vector3(0.4, 0.75, 0)]), 0.5, "container_blue", false, 16)
		k.solid_box_only(p + Vector3(0, 0.75, 0), Vector3(1.0, 1.5, 1.4))


static func _street(k: Kit) -> void:
	k.funbox(Vector3(103, Y, 106.4), -PI / 2, 4.0, 3.2, 0.8, 3.2, "ramp_ply", "neon_magenta")
	k.flat_rail(Vector3(96, Y, 99.4), Vector3(112, Y, 99.4), 0.6, "neon_magenta")
	k.flat_rail(Vector3(152.2, Y, 130), Vector3(152.2, Y, 146), 0.7, "neon_magenta")
	k.quarter_pipe(Vector3(149, Y, 155.5), PI, 16.0, 2.0, 1.6, 1.0, "ramp_ply", "neon_magenta")
	k.quarter_pipe(Vector3(115, Y, 77.0), 0.0, 14.0, 1.8, 1.4, 0.8, "ramp_ply", "neon_magenta")
	# west lane: an A-frame to grind over, then a euro gap up to the crane
	k.mesa(Rect2(80.7, 107.0, 2.6, 5.0), Y, Y + 0.95, {"n": "bank", "s": "bank", "e": "ledge", "w": "ledge"}, "ramp_ply", "ramp_ply", "neon_magenta")
	k.flat_rail(Vector3(82, Y + 0.95, 111.4), Vector3(82, Y + 0.95, 107.6), 0.42, "neon_magenta")
	# north lane: slappy curbs and a flat bar that lead from the gate to the freight line
	k.curbs([Vector3(90.5, Y, 92.2), Vector3(94.4, Y, 93.6), Vector3(98.0, Y, 95.4)])
	k.flat_rail(Vector3(129, Y, 92), Vector3(138, Y, 95.6), 0.5, "neon_magenta")
	k.mesa(Rect2(142.6, 87.2, 4.4, 6.0), Y, Y + 0.8, {"n": "bank", "s": "bank", "w": "bank", "e": "ledge"}, "ramp_steel", "graphite", "neon_magenta")
	k.rollers(Vector3(96.5, Y, 77.6), PI / 2, 3.4, 4, 4.4, 0.7, "poured", "neon_magenta") # rhythm section behind the boxes
	k.pyramid(Vector3(133.5, Y, 132.6), Vector2(1.5, 1.5), 2.2, 0.8, "poured", "neon_magenta")
	k.ledge(PackedVector3Array([Vector3(132.0, Y + 0.8, 132.6), Vector3(135.0, Y + 0.8, 132.6)]), 0.36, 0.7, "granite", "neon_magenta")
	k.curbs([Vector3(130.5, Y, 153.4), Vector3(134.0, Y, 153.8), Vector3(137.5, Y, 154.6)])
	k.mesa(Rect2(79.3, 123.6, 2.8, 3.0), Y, Y + 0.6, {"n": "bank", "s": "ledge", "e": "ledge", "w": "ledge"}, "poured", "poured", "neon_amber")
	k.mesa(Rect2(79.3, 128.6, 2.8, 3.4), Y, Y + 1.1, {"n": "ledge", "s": "bank", "e": "ledge", "w": "ledge"}, "poured", "poured", "neon_amber")
	k.launcher(Vector3(80.7, Y + 1.1, 128.6), Vector3(0, 0, -1), 1.4, Vector3(80.7, Y + 0.6, 125.2), null, 0.35)
	for p: Vector3 in [Vector3(76, Y, 76), Vector3(77, Y, 76.3), Vector3(76.3, Y, 77), Vector3(156, Y, 76), Vector3(155, Y, 76.5),
			Vector3(99, Y, 157), Vector3(100, Y, 157.4), Vector3(157.5, Y, 129), Vector3(74.2, Y, 157), Vector3(75, Y, 157.5)]:
		k.barrel(p)
	k.mast(Vector3(75, Y, 116), 8.0, Vector3(95, 0, 110), AMBER, 2.4, "neon_amber")
