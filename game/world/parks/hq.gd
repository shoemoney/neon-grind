## P5 Shoe HQ: warehouse hideout and the street course in front of it.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
const DOCK := Rect2(22, 92.5, 18, 20) ## hole in the floor
const SHOE := 1.55
const BLUE := Color("19b5ff")


static func build(k: Kit) -> void:
	k.begin("HQ")
	k.floor_plan(Rect2(-48, 72, 96, 88), Y, "concrete", [[Rect2(-48, 72, 96, 7), "asphalt"], [Rect2(-48, 88, 27, 26), "brick_floor"], [Rect2(-20, 128.5, 40, 12), "paver"]], [DOCK])
	_course(k)
	_house(k)
	k.commit()
	k.mark("hq", Vector3(0, 0.25, 137.5))
	k.mark("shop", Vector3(13, 0.25, 137.5))


static func _course(k: Kit) -> void:
	k.quarter_pipe(Vector3(0, Y, 81), 0.0, 28.0, 2.2, 1.8, 1.5)
	k.quarter_pipe(Vector3(0, Y, 129), PI, 28.0, 2.2, 1.8, 1.5)
	_shoe(k)
	_porch(k)
	_dry_dock(k)
	for s: float in [-1.0, 1.0]:
		k.quarter_pipe(Vector3(s * 43.5, Y, 105), -s * PI / 2, 36.0, 2.0, 1.5, 1.2)
		k.flat_rail(Vector3(s * 9, Y, 89), Vector3(s * 9, Y, 99), 0.55)
		k.flat_rail(Vector3(s * 9, Y, 111), Vector3(s * 9, Y, 121), 0.7)
		k.ledge(PackedVector3Array([Vector3(s * 19, Y, 96), Vector3(s * 19, Y, 114)]), 0.45, 0.8)
		k.curbs([Vector3(s * 19.4, Y, 129.4), Vector3(s * 21.4, Y, 132.4), Vector3(s * 24.4, Y, 134.8)])
		k.wedge(Vector3(s * 29, Y, 126), PI, 3.2, 3.5, 0.8, "ramp_ply", "neon_blue")
		k.planter(Vector3(s * 34.6, Y, 76), Vector2(8.0, 1.2)) # clear of the landing bank (x 40 to 47): run into each other, the two held riders fast
		k.mast(Vector3(s * 46.5, Y, 78), 9.0, Vector3(s * 10, 0, 100), Color(0.85, 0.92, 1.0), 2.4)
		k.tag(Vector3(s * 8, 1.05, 76.98), Vector3(0, 0, -1), "Diamond Plaza")
		for z: float in [84.0, 126.0]:
			k.box(Vector3(s * 14.6, Y + 0.008, z), Vector3(0.12, 0.012, 7.0), 0.0, "neon_blue", false)
	_shoebox(k)
	k.mesa(Rect2(-1.6, 118.9, 3.2, 2.6), Y, Y + 0.8, {"n": "bank", "s": "bank", "e": "ledge", "w": "ledge"}, "poured", "poured", "neon_blue", 2.1)
	# landing table for the transfer kicker, with a ledge drop into the dry dock
	k.mesa(Rect2(25.0, 88.1, 5.4, 2.3), Y, Y + 0.85, {"n": "bank", "e": "bank", "w": "bank", "s": "ledge"}, "ramp_ply", "ramp_ply", "neon_blue", 2.2)
	for s: float in [-1.0, 1.0]: # ties the street-side planters into the transfer kickers
		k.flat_rail(Vector3(s * 33.0, Y, 77.9), Vector3(s * 26.6, Y, 77.3), 0.5)
	k.flat_rail(Vector3(-31.5, Y, 89.0), Vector3(-22, Y, 89.0), 0.55)


## North of the Shoe: the box it came in, with a bank up its north end and a gap onto the toe, and a
## banked turn in each corner of the lap. The lap line itself (x +-14, z 85.5 and 125) stays clear.
static func _shoebox(k: Kit) -> void:
	k.mesa(Rect2(-3.2, 89.3, 6.4, 3.0), Y, Y + 1.15, {"n": "bank", "e": "bank", "w": "bank", "s": "wall"}, "ramp_ply", "poured", "neon_blue", 2.0)
	var top := Y + 1.15
	for s: float in [-1.0, 1.0]: # the lid, folded back into two low walls to hop between
		k.wall_path(PackedVector3Array([Vector3(s * 3.0, top, 90.0), Vector3(s * 3.0, top, 91.9)]), 0.22, 0.34, top, "poured", "neon_blue")
	k.kicker(Vector3(0, top, 90.35), PI, 3.4, 0.42, 28.0, "ramp_steel", "neon_blue")
	k.box(Vector3(0, top + 0.2, 92.23), Vector3(3.4, 0.4, 0.14), 0.0, "ramp_steel", false)
	k.launcher(Vector3(0, top + 0.42, 92.15), Vector3(0, 0, 1), 1.7, Vector3(0, 2.62, 100.6), null, 0.7)
	for s: float in [-1.0, 1.0]:
		var c := Vector3(s * 7.0, Y, 94.0)
		k.berm(c, 10.6, -0.2 if s > 0 else PI + 0.2, -0.98 if s > 0 else PI + 0.98, 1.15, "ramp_ply", "neon_blue")
		var d := Vector3(s * 7.0, Y, 117.0)
		k.berm(d, 10.6, 0.12 if s > 0 else PI - 0.12, 0.8 if s > 0 else PI - 0.8, 1.15, "ramp_ply", "neon_blue")


## West: a timber porch you can enter from three sides, with a wallie block and a stair gap north.
static func _porch(k: Kit) -> void:
	k.mesa(Rect2(-37, 95, 14, 14), Y, Y + 1.0, {"s": "bank", "e": "bank", "w": "bank", "n": ["ledge", -32.6, -27.4]}, "ramp_ply", "ramp_ply", "neon_blue")
	var top := Y + 1.0
	k.stair_set(Vector3(-30, top, 95), 0.0, 5, 4.0, Y, [0.0], true, "neon_blue")
	k.ledge(PackedVector3Array([Vector3(-34.2, top, 98), Vector3(-34.2, top, 106)]), 0.42, 0.8, "granite", "neon_teal")
	k.flat_rail(Vector3(-25.6, top, 106.5), Vector3(-25.6, top, 98.0), 0.5, "neon_blue")


## East: the dry dock. A sunken rink with a spine across it: drop in, pump, transfer.
static func _dry_dock(k: Kit) -> void:
	var c := DOCK.get_center()
	var depth := 1.45
	var rim := k.bowl(Vector3(c.x, Y, c.y), DOCK.size * 0.5 - Vector2(0.4, 0.4), 4.4, depth, 2.1, "poured", "ramp_steel", "neon_blue")
	k.floor_around(rim, DOCK, Y, "concrete")
	k.spine(Vector3(c.x, Y - depth, c.y), 0.0, 7.0, 1.35, 0.95, "ramp_steel", "neon_teal")
	k.round_rail(PackedVector3Array([Vector3(c.x - 5.0, Y + 0.55, DOCK.end.y + 1.6), Vector3(c.x - 5.0, Y + 0.55, DOCK.position.y + 13.0)]), 100.0, "neon_blue")
	k.tube(PackedVector3Array([Vector3(c.x - 5.0, Y, DOCK.end.y + 1.3), Vector3(c.x - 5.0, Y + 0.45, DOCK.end.y + 1.3)]), 0.05, "metal_dark", false, 6)
	k.tube(PackedVector3Array([Vector3(c.x - 5.0, Y - depth, DOCK.position.y + 13.3), Vector3(c.x - 5.0, Y + 0.45, DOCK.position.y + 13.3)]), 0.05, "metal_dark", false, 6)


## The Shoe: a fourteen-metre skate shoe on a banked plinth. The sole is one continuous ledge; the toe rolls.
static func _shoe(k: Kit) -> void:
	var at := Vector3(0, Y, 105)
	var base := 0.55
	k.pyramid(at, Vector2(3.7, 7.7), 1.7, base, "poured", "neon_blue")
	var o := at + Vector3.UP * base
	# plan of the sole: [z, inner half width, outer half width], toe at -z
	var plan: Array = [[-4.5, 0.0, 0.0], [-4.42, 0.55, 0.5], [-4.1, 1.05, 1.0], [-3.5, 1.42, 1.38], [-2.6, 1.6, 1.62], [-1.5, 1.5, 1.66], [-0.3, 1.24, 1.5], [1.0, 1.12, 1.32], [2.4, 1.22, 1.3], [3.4, 1.2, 1.24], [4.0, 0.95, 0.97], [4.35, 0.5, 0.5], [4.45, 0.0, 0.0]]
	for e: Array in plan:
		for i in 3:
			e[i] = float(e[i]) * SHOE
	var loop: PackedVector3Array = []
	for i in plan.size():
		loop.append(o + Vector3(-float(plan[i][1]), 0, plan[i][0]))
	for i in range(plan.size() - 2, 0, -1):
		loop.append(o + Vector3(float(plan[i][2]), 0, plan[i][0]))
	var outs: PackedVector3Array = []
	for i in loop.size():
		var t := loop[(i + 1) % loop.size()] - loop[(i - 1 + loop.size()) % loop.size()]
		var n := t.cross(Vector3.UP).normalized()
		outs.append(n if n.dot(loop[i] - o) > 0.0 else -n)
	var sole := 0.46
	k.sweep(loop, outs, PackedVector2Array([Vector2(0.1, 0), Vector2(0.14, 0.12), Vector2(0.14, sole - 0.06), Vector2(0.09, sole), Vector2(0.0, sole)]), "terrazzo", true, true)
	var rim: PackedVector3Array = []
	for i in loop.size():
		var j := (i + 1) % loop.size()
		k.tri("terrazzo", o + Vector3.UP * sole, loop[i] + Vector3.UP * sole, loop[j] + Vector3.UP * sole, Vector3.UP, Vector3.UP, Vector3.UP)
		rim.append(loop[i] + outs[i] * 0.09 + Vector3.UP * (sole + 0.012))
	k.register(rim, "ledge", true)
	for y: float in [0.2, 0.3]:
		var stripe: PackedVector3Array = []
		for i in loop.size():
			stripe.append(loop[i] + outs[i] * 0.145 + Vector3.UP * y)
		k.tube(stripe, 0.022, "neon_blue" if y < 0.25 else "wax", true, 4)
	_upper(k, o + Vector3.UP * sole)


## Lofted upper: stations of [z, half width, height, flatness of the top].
static func _upper(k: Kit, o: Vector3) -> void:
	var st: Array = [[-4.4, 0.02, 0.01], [-4.3, 0.35, 0.12], [-4.05, 0.85, 0.42], [-3.5, 1.24, 0.7], [-2.7, 1.44, 0.86], [-1.9, 1.42, 1.02], [-1.1, 1.3, 1.3], [-0.3, 1.18, 1.62], [0.5, 1.1, 1.95], [1.2, 1.08, 2.2], [2.0, 1.12, 2.16], [2.9, 1.12, 2.2], [3.6, 1.0, 2.38], [4.05, 0.7, 2.3], [4.2, 0.3, 0.4], [4.24, 0.02, 0.01]]
	var arcs := 20
	var rings: Array = []
	for e: Array in st:
		var ring: PackedVector3Array = []
		for j in arcs + 1:
			var a := PI * j / float(arcs)
			var cx := signf(cos(a)) * pow(absf(cos(a)), 0.62)
			ring.append(o + Vector3(cx * float(e[1]) * lerpf(1.0, 0.86, sin(a)), pow(sin(a), 0.7) * float(e[2]), e[0]) * SHOE)
		rings.append(ring)
	# smooth normals from the neighbours in both directions
	var normals: Array = []
	for i in rings.size():
		var row: PackedVector3Array = []
		for j in arcs + 1:
			var along: Vector3 = (rings[mini(i + 1, rings.size() - 1)][j] as Vector3) - (rings[maxi(i - 1, 0)][j] as Vector3)
			var round_: Vector3 = (rings[i][mini(j + 1, arcs)] as Vector3) - (rings[i][maxi(j - 1, 0)] as Vector3)
			var n := round_.cross(along)
			var away: Vector3 = (rings[i][j] as Vector3) - (o + Vector3(0, 0, float(st[i][0]) * SHOE * 0.94))
			row.append((n if n.dot(away) > 0.0 else -n).normalized())
		normals.append(row)
	for i in rings.size() - 1:
		for j in arcs:
			var side := absf(j + 0.5 - arcs * 0.5) * 14.0 / arcs
			var z := (float(st[i][0]) + float(st[i + 1][0])) * 0.5
			var mat := "cloth"
			if z < -3.2 or z > 3.4:
				mat = "poured" # toe cap and heel counter
			elif side < 2.0 and z > -2.5 and z < 1.2:
				mat = "terrazzo" # tongue
			elif side < 2.6 and z >= 1.2:
				mat = "wax" # the opening
			elif side > 5.0:
				mat = "graphite" # foxing
			k.tri(mat, rings[i][j], rings[i][j + 1], rings[i + 1][j + 1], normals[i][j], normals[i][j + 1], normals[i + 1][j + 1])
			k.tri(mat, rings[i][j], rings[i + 1][j + 1], rings[i + 1][j], normals[i][j], normals[i + 1][j + 1], normals[i + 1][j])
	# laces, eyelets and stitched seams
	for i in 6:
		var u := -2.2 + i * 0.58
		var row := 0
		while row < st.size() - 2 and float(st[row + 1][0]) < u:
			row += 1
		var t := (u - float(st[row][0])) / (float(st[row + 1][0]) - float(st[row][0]))
		var pts: PackedVector3Array = []
		for j in range(6, 15):
			pts.append((rings[row][j] as Vector3).lerp(rings[row + 1][j], t) + Vector3(0, 0.07, 0.05 * (j - 10)))
		k.tube(pts, 0.07, "neon_white", false, 6)
		for e: int in [0, pts.size() - 1]:
			k.tube(PackedVector3Array([pts[e] + Vector3.DOWN * 0.07, pts[e] + Vector3.UP * 0.05]), 0.12, "chrome", false, 8)
	for row: int in [3, 12]:
		var seam: PackedVector3Array = []
		for j in arcs + 1:
			seam.append((rings[row][j] as Vector3) + (normals[row][j] as Vector3) * 0.02)
		k.tube(seam, 0.035, "neon_blue", false, 5)
	var collar: PackedVector3Array = []
	for row in range(9, 14):
		collar.append((rings[row][7] as Vector3) + Vector3.UP * 0.02)
	for row in range(13, 8, -1):
		collar.append((rings[row][13] as Vector3) + Vector3.UP * 0.02)
	k.tube(collar, 0.15, "cloth", true, 8)
	for s: float in [-1.0, 1.0]:
		k.logo(o + Vector3(s * 1.16, 0.95, 2.0) * SHOE, Vector3(s, 0.1, 0).normalized(), Vector3.UP, 1.9)


static func _house(k: Kit) -> void:
	var h := 7.0
	var cy := Y + h * 0.5
	# front (north) with an 8 m door
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 12, cy, 140.25), Vector3(16, h, 0.5), 0.0, "brick")
		k.box(Vector3(s * 20, cy, 149), Vector3(0.5, h, 18), 0.0, "brick")
		k.box(Vector3(s * 4.05, Y + 2.0, 139.96), Vector3(0.14, 4.0, 0.08), 0.0, "neon_blue", false)
		k.box(Vector3(s * 19.9, Y + h - 0.6, 139.96), Vector3(0.1, 1.0, 0.08), 0.0, "neon_white", false)
		for x: float in [8.0, 12.0, 16.0]:
			k.box(Vector3(s * x, Y + 3.0, 139.98), Vector3(2.2, 1.5, 0.05), 0.0, "glass", false)
			k.box(Vector3(s * x, Y + 2.18, 139.95), Vector3(2.3, 0.08, 0.08), 0.0, "metal_dark", false)
		k.tag(Vector3(s * 20.27, 1.6, 145), Vector3(s, 0, 0), "Diamond Plaza")
		k.tag(Vector3(s * 20.27, 1.6, 153), Vector3(s, 0, 0), "Diamond Plaza")
	k.box(Vector3(0, Y + 5.55, 140.25), Vector3(8, 2.9, 0.5), 0.0, "brick")
	k.box(Vector3(0, Y + 4.05, 139.96), Vector3(8.2, 0.14, 0.08), 0.0, "neon_blue", false)
	k.box(Vector3(0, cy, 157.75), Vector3(40.5, h, 0.5), 0.0, "brick")
	k.box(Vector3(0, Y + h + 0.15, 149), Vector3(40.6, 0.3, 18.2), 0.0, "metal_dark")
	_skin(k, h)
	k.edge_rail(PackedVector3Array([Vector3(-20.3, Y + h + 0.3, 139.9), Vector3(20.3, Y + h + 0.3, 139.9)]))
	k.box(Vector3(0, Y + h - 0.05, 139.97), Vector3(40.4, 0.09, 0.06), 0.0, "neon_blue", false)
	# glowing sign over the door
	k.box(Vector3(0, Y + 8.6, 140.35), Vector3(5.8, 5.0, 0.2), 0.0, "metal_dark", false)
	k.logo(Vector3(0, Y + 8.6, 139.8), Vector3(0, 0, -1), Vector3.UP, 5.0)
	for y: float in [6.15, 11.05]:
		k.box(Vector3(0, Y + y, 140.2), Vector3(5.9, 0.1, 0.1), 0.0, "neon_blue", false)
	for x: float in [-2.95, 2.95]:
		k.box(Vector3(x, Y + 8.6, 140.2), Vector3(0.1, 5.0, 0.1), 0.0, "neon_blue", false)
	_label(k, "SHOE HQ", Vector3(0, Y + 4.8, 139.9), 0.007)
	# inside: back wall logo, work bench, a low ledge
	k.logo(Vector3(0, 3.4, 157.45), Vector3(0, 0, -1), Vector3.UP, 4.5)
	k.box(Vector3(-13, Y + 0.5, 155.8), Vector3(8, 1.0, 1.4), 0.0, "ramp_ply")
	k.box(Vector3(-13, Y + 1.03, 155.8), Vector3(8.1, 0.06, 1.5), 0.0, "chrome", false)
	k.ledge(PackedVector3Array([Vector3(8, Y, 152), Vector3(17, Y, 152)]), 0.45, 0.8)
	for x: float in [-12.0, 0.0, 12.0]:
		k.box(Vector3(x, Y + h - 0.12, 149), Vector3(5, 0.06, 0.3), 0.0, "neon_white", false)
		k.truss(Vector3(x + 5.0, Y + h - 0.4, 140.6), Vector3(x + 5.0, Y + h - 0.4, 157.3), 0.4)
	k.light(Vector3(0, 5.0, 149), Color(0.8, 0.9, 1.0), 2.0, 16.0)
	k.light(Vector3(0, 5.0, 137.0), BLUE, 2.4, 14.0)
	# shop booth beside the door
	k.box(Vector3(13, Y + 0.55, 139.3), Vector3(5.0, 1.1, 0.8), 0.0, "container_blue")
	k.box(Vector3(13, Y + 1.13, 139.25), Vector3(5.2, 0.07, 1.0), 0.0, "chrome", false)
	k.box(Vector3(13, Y + 2.55, 139.2), Vector3(5.6, 0.14, 1.6), 0.0, "metal_dark", false)
	k.box(Vector3(13, Y + 2.48, 138.42), Vector3(5.6, 0.07, 0.04), 0.0, "neon_amber", false)
	_label(k, "$ SHOP", Vector3(13, Y + 2.9, 138.5), 0.0045)


## Flat paint that shows the wall's shape where no lamp reaches: flanks outside, the back wall and the ceiling inside.
static func _skin(k: Kit, h: float) -> void:
	for s: float in [-1.0, 1.0]:
		var x := s * 20.262
		var n := Vector3(s, 0, 0)
		for i in 6:
			var z := 140.8 + i * 3.3
			k.quad("hq_rib", Vector3(x, Y, z), Vector3(x, Y, z + 0.34), Vector3(x, Y + h, z + 0.34), Vector3(x, Y + h, z), n, false)
			if i < 5:
				k.quad("hq_window", Vector3(x, Y + 5.0, z + 0.9), Vector3(x, Y + 5.0, z + 2.6), Vector3(x, Y + 5.7, z + 2.6), Vector3(x, Y + 5.7, z + 0.9), n, false)
				k.quad("hq_rib", Vector3(x, Y + 3.9, z + 0.34), Vector3(x, Y + 3.9, z + 3.3), Vector3(x, Y + 4.05, z + 3.3), Vector3(x, Y + 4.05, z + 0.34), n, false)
	# the back wall from inside
	for i in 12:
		var x := -19.0 + i * 3.45
		k.quad("hq_rib", Vector3(x, Y, 157.49), Vector3(x + 0.3, Y, 157.49), Vector3(x + 0.3, Y + h, 157.49), Vector3(x, Y + h, 157.49), Vector3(0, 0, -1), false)
		if i < 11 and absf(x + 1.9) > 3.5:
			k.quad("hq_window", Vector3(x + 1.0, Y + 5.1, 157.485), Vector3(x + 2.6, Y + 5.1, 157.485), Vector3(x + 2.6, Y + 5.6, 157.485), Vector3(x + 1.0, Y + 5.6, 157.485), Vector3(0, 0, -1), false)
	# the ceiling: beams with a tube between them
	for i in 6:
		var z := 141.5 + i * 3.1
		k.quad("hq_roof", Vector3(-20.0, Y + h - 0.01, z), Vector3(20.0, Y + h - 0.01, z), Vector3(20.0, Y + h - 0.01, z + 0.5), Vector3(-20.0, Y + h - 0.01, z + 0.5), Vector3.DOWN, false)
		if i % 2 == 0:
			k.box(Vector3(0, Y + h - 0.08, z + 1.55), Vector3(26.0, 0.05, 0.12), 0.0, "lamp", false)


static func _label(k: Kit, text: String, pos: Vector3, px: float) -> void:
	var l := Label3D.new()
	l.text = text
	if ResourceLoader.exists("res://assets/fonts/BlackOpsOne-Regular.ttf"):
		l.font = load("res://assets/fonts/BlackOpsOne-Regular.ttf")
	l.font_size = 180
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = Color(0.5, 1.4, 1.9)
	l.position = pos
	l.rotation.y = PI
	l.double_sided = false
	l.visibility_range_end = 90.0
	k.add_node(l)
