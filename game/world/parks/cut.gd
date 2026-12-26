## P2 The Cut: storm drain with banked walls, bridges, roll-ins, spine, pyramids and pipes.
const Kit := preload("res://world/skate_kit.gd")
const CX := -125.0
const FLOOR := -5.0
const RIM := 0.15
const HX := 9.0 ## half width of the flat floor
const HZ := 160.0
const R := 5.0
const CORNER := 3.0
const ROLL_INS: Array = [[-100.0, -94.0], [12.0, 18.0], [94.0, 100.0]]
const BRIDGES: Array = [-60.0, 60.0]
const TEAL := Color("1fe0c8")


static func build(k: Kit) -> void:
	k.begin("CutBanks")
	_shell(k)
	k.commit()
	k.begin("CutProps")
	_props(k)
	k.commit()
	k.mark("cut", Vector3(CX, FLOOR + 0.1, 0))
	k.mark("cut_north", Vector3(CX, FLOOR + 0.1, -132))
	k.mark("cut_south", Vector3(CX, FLOOR + 0.1, 132))


## Outline of the flat floor as [pos, outward], with breakpoints at bridges and roll-ins.
static func _outline() -> Array:
	var out: Array = []
	var cuts: Array = [-HZ + CORNER, HZ - CORNER]
	for b: float in BRIDGES:
		cuts.append_array([b - 12.0, b + 12.0])
	var east: Array = cuts.duplicate()
	for r: Array in ROLL_INS:
		east.append_array(r)
	for base: Array in [east, cuts]:
		var z: float = -HZ + CORNER + 8.0
		while z < HZ - CORNER:
			var near := false
			for e: float in base:
				near = near or absf(e - z) < 2.0
			if not near:
				base.append(z)
			z += 8.0
		base.sort()
	for z: float in east:
		out.append([Vector2(HX, z), Vector2(1, 0)])
	_corner(out, Vector2(HX - CORNER, HZ - CORNER), 0.0)
	_corner(out, Vector2(-HX + CORNER, HZ - CORNER), PI * 0.5)
	cuts.reverse()
	for z: float in cuts:
		out.append([Vector2(-HX, z), Vector2(-1, 0)])
	_corner(out, Vector2(-HX + CORNER, -HZ + CORNER), PI)
	_corner(out, Vector2(HX - CORNER, -HZ + CORNER), PI * 1.5)
	return out


static func _corner(out: Array, c: Vector2, from: float) -> void:
	for i in 13:
		var a := from + PI * 0.5 * float(i) / 12.0
		var n := Vector2(cos(a), sin(a))
		var p := c + n * CORNER
		if (out[out.size() - 1][0] as Vector2).distance_to(p) > 0.01:
			out.append([p, n])


static func _in_ranges(z: float, ranges: Array) -> bool:
	for r: Array in ranges:
		if z > float(r[0]) and z < float(r[1]):
			return true
	return false


static func _shell(k: Kit) -> void:
	var outline := _outline()
	var full := Kit.arc_profile(R, RIM - FLOOR)
	# under the bridges the wall stops below the deck
	var low := Kit.arc_profile(R, 4.4)
	low.append(Vector2(R, 4.4))
	var rim2: Array = []
	var lip: PackedVector3Array = []
	var lip_outs: PackedVector3Array = []
	for i in outline.size():
		var a: Vector2 = outline[i][0]
		var b: Vector2 = outline[(i + 1) % outline.size()][0]
		var na: Vector2 = outline[i][1]
		var nb: Vector2 = outline[(i + 1) % outline.size()][1]
		var pa := Vector3(CX + a.x, FLOOR, a.y)
		var pb := Vector3(CX + b.x, FLOOR, b.y)
		var oa := Vector3(na.x, 0, na.y)
		var ob := Vector3(nb.x, 0, nb.y)
		rim2.append(Vector2(CX + a.x + na.x * R, a.y + na.y * R))
		var mid := (a + b) * 0.5
		var bridge := false
		for bz: float in BRIDGES:
			bridge = bridge or absf(mid.y - bz) < 12.0
		var gap := mid.x > HX - 0.1 and _in_ranges(mid.y, ROLL_INS)
		if not gap:
			k.sweep(PackedVector3Array([pa, pb]), PackedVector3Array([oa, ob]), low if bridge else full, "concrete")
		if gap or bridge:
			_flush(k, lip, lip_outs)
			lip.clear()
			lip_outs.clear()
		else:
			if lip.is_empty():
				lip.append(pa + oa * R + Vector3.UP * (RIM - FLOOR))
				lip_outs.append(oa)
			lip.append(pb + ob * R + Vector3.UP * (RIM - FLOOR))
			lip_outs.append(ob)
		# flat floor, fanned to the centre line
		var ca := Vector3(CX, FLOOR, a.y)
		var cb := Vector3(CX, FLOOR, b.y)
		k.tri("concrete_dark", pa, pb, cb, Vector3.UP, Vector3.UP, Vector3.UP)
		k.tri("concrete_dark", pa, cb, ca, Vector3.UP, Vector3.UP, Vector3.UP)
		# teal guide light along the foot of the wall
		if not gap:
			k.ribbon(PackedVector3Array([pa + Vector3.UP * 0.012, pb + Vector3.UP * 0.012]), 0.09, "neon_teal")
	_flush(k, lip, lip_outs)
	k.floor_around(rim2, Rect2(CX - HX - R, -HZ - R, (HX + R) * 2.0, (HZ + R) * 2.0), RIM, "concrete")


static func _flush(k: Kit, lip: PackedVector3Array, outs: PackedVector3Array) -> void:
	if lip.size() > 1:
		k.coping(lip.duplicate(), outs.duplicate())


static func _props(k: Kit) -> void:
	# shallow water down the middle (visual only, the floor under it is the collider)
	var z := -HZ
	while z < HZ:
		var w := 1.3 + 0.35 * sin(z * 0.11)
		var w2 := 1.3 + 0.35 * sin((z + 4.0) * 0.11)
		k.quad("water", Vector3(CX - w, FLOOR + 0.006, z), Vector3(CX + w, FLOOR + 0.006, z), Vector3(CX + w2, FLOOR + 0.006, z + 4.0), Vector3(CX - w2, FLOOR + 0.006, z + 4.0), Vector3.UP, false)
		z += 4.0
	for r: Array in ROLL_INS:
		var zc := (float(r[0]) + float(r[1])) * 0.5
		var prof := Kit.s_profile(18.0, RIM - FLOOR)
		var foot := Vector3(CX + HX + R - 18.0, FLOOR, zc)
		k.ramp(foot, -PI / 2, 6.0, prof, "ramp_steel", "concrete_dark", "neon_teal")
		k.joins.append({"foot": foot, "dir": Vector3(1, 0, 0)})
		for s: float in [-1.0, 1.0]:
			var edge: PackedVector3Array = []
			for p: Vector2 in prof:
				edge.append(foot + Vector3(p.x, p.y, s * 2.97))
			k.edge_rail(edge, "rail")
	k.spine(Vector3(CX, FLOOR, -32), 0.0, 10.0, 1.5, 1.3, "ramp_ply", "neon_teal")
	for pz: float in [-116.0, 34.0, 118.0]:
		k.pyramid(Vector3(CX, FLOOR, pz), Vector2(1.6, 2.0), 3.0, 1.0, "concrete_dark", "neon_teal") # the channel's own concrete, or it reads as a disc or a hole
		k.flat_rail(Vector3(CX, FLOOR + 1.0, pz - 1.8), Vector3(CX, FLOOR + 1.0, pz + 1.8), 0.45, "neon_teal")
	# grind pipes: [x, z0, z1, height]
	for p: Array in [[-130.0, -90.0, -74.0, 0.65], [-120.0, -52.0, -40.0, 0.6], [-127.0, -20.0, -4.0, 0.55], [-129.0, -2.0, 10.0, 0.7],
			[-117.8, 44.0, 76.0, 0.7], [-132.6, 78.0, 92.0, 0.6], [-121.0, -156.0, -130.0, 0.65], [-129.0, 130.0, 152.0, 0.65], [-117.8, -84.0, -70.0, 0.5]]:
		var x: float = p[0]
		var z0: float = p[1]
		var z1: float = p[2]
		var h: float = p[3]
		var a := Vector3(x, FLOOR + h, z0)
		var b := Vector3(x, FLOOR + h, z1)
		k.tube(PackedVector3Array([a + Vector3.DOWN * 0.14, b + Vector3.DOWN * 0.14]), 0.14, "ramp_steel", false, 12)
		k.register(PackedVector3Array([a, b]), "rail")
		var n := int((z1 - z0) / 5.0) + 1
		for i in n + 1:
			var zz := lerpf(z0 + 0.3, z1 - 0.3, float(i) / n)
			k.tube(PackedVector3Array([Vector3(x, FLOOR + h - 0.14, zz - 0.09), Vector3(x, FLOOR + h - 0.14, zz + 0.09)]), 0.175, "metal_dark", false, 12)
			k.box(Vector3(x, FLOOR + (h - 0.27) * 0.5, zz), Vector3(0.14, h - 0.27, 0.14), 0.0, "metal_dark", false)
		for end: float in [z0, z1]:
			k.tube(PackedVector3Array([Vector3(x, FLOOR + h - 0.14, end - 0.06), Vector3(x, FLOOR + h - 0.14, end + 0.06)]), 0.17, "neon_teal", false, 12)
	for bz: float in BRIDGES:
		_bridge(k, bz)
	_sluice(k, -15.0)
	_wall_life(k)
	# outfall gratings and glow at both ends
	for s: float in [-1.0, 1.0]:
		k.logo(Vector3(CX, FLOOR + 0.02, s * 146.0), Vector3.UP, Vector3(0, 0, -s), 5.0)
		k.light(Vector3(CX, -1.2, s * 138.0), TEAL, 1.6, 16.0)
		for x: float in [-13.0, 13.0]:
			k.mast(Vector3(CX + x, RIM, s * 163.0), 7.0, Vector3(CX, 0, s * 130.0), TEAL, 0.0, "neon_teal")


## A point on the banked wall (s = -1 west, 1 east) at angle t up the transition, and the way out of the concrete.
static func _on_wall(s: float, z: float, t: float, lift: float = 0.015) -> Array:
	var n := Vector3(-s * sin(t), cos(t), 0)
	return [Vector3(CX + s * (HX + R * sin(t)), FLOOR + R * (1.0 - cos(t)), z) + n * lift, n]


## A strip of something laid up the curve: z0..z1 wide, t0..t1 high.
static func _smear(k: Kit, mat: String, s: float, z0: float, z1: float, t0: float, t1: float, uv: Rect2 = Rect2(0, 0, 1, 1), lift: float = 0.015) -> void:
	for i in 6:
		var a := _on_wall(s, z0, lerpf(t0, t1, i / 6.0), lift)
		var b := _on_wall(s, z1, lerpf(t0, t1, i / 6.0), lift)
		var c := _on_wall(s, z1, lerpf(t0, t1, (i + 1) / 6.0), lift)
		var d := _on_wall(s, z0, lerpf(t0, t1, (i + 1) / 6.0), lift)
		# u runs to the reader's right, which is -z on the east wall
		var u0 := uv.position.x if s < 0.0 else uv.end.x
		var u1 := uv.end.x if s < 0.0 else uv.position.x
		var v0 := uv.end.y - uv.size.y * i / 6.0
		var v1 := uv.end.y - uv.size.y * (i + 1) / 6.0
		k.tri(mat, a[0], b[0], c[0], a[1], b[1], c[1], false, Vector2(u1, v0), Vector2(u0, v0), Vector2(u0, v1))
		k.tri(mat, a[0], c[0], d[0], a[1], c[1], d[1], false, Vector2(u1, v0), Vector2(u0, v1), Vector2(u1, v1))


## What a storm drain collects: outfalls with their rust tongues, downpipes, damp, pasted-over paint and a stencil.
static func _wall_life(k: Kit) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for s: float in [-1.0, 1.0]:
		var z := -150.0
		var i := 0
		while z < 150.0:
			z += rng.randf_range(5.5, 8.5)
			i += 1
			var clear := true
			for b: float in BRIDGES:
				clear = clear and absf(z - b) > 15.0
			if s > 0.0:
				for r: Array in ROLL_INS:
					clear = clear and (z < float(r[0]) - 4.0 or z > float(r[1]) + 4.0)
			if not clear or z > 150.0:
				continue
			match i % 4:
				0: # outfall: a flush steel mouth, barred, with what it has been spitting
					var hub := _on_wall(s, z, 0.95, 0.03)
					var n: Vector3 = hub[1]
					var up := Vector3(s * cos(0.95), sin(0.95), 0)
					var ring := PackedVector3Array()
					for j in 16:
						ring.append((hub[0] as Vector3) + (up * sin(TAU * j / 16.0) + Vector3.BACK * cos(TAU * j / 16.0)) * 0.62)
					for j in 16:
						k.tri("metal_dark", hub[0], ring[j], ring[(j + 1) % 16], n, n, n, false)
					k.tube(ring, 0.07, "container_rust", true, 7)
					for j in 4:
						var off := Vector3.BACK * (-0.36 + j * 0.24)
						var half := sqrt(maxf(0.0, 0.36 - off.z * off.z))
						k.tube(PackedVector3Array([(hub[0] as Vector3) + off - up * half + n * 0.02, (hub[0] as Vector3) + off + up * half + n * 0.02]), 0.022, "ramp_steel", false, 4)
					_smear(k, "px:silt", s, z - 0.7, z + 0.7, 0.0, 0.82)
				1: # downpipe from the rim, on its brackets
					var path := PackedVector3Array()
					for j in 9:
						path.append(_on_wall(s, z, PI * 0.5 * j / 8.0, 0.07)[0])
					k.tube(path, 0.075, "ramp_steel", false, 8)
					for j: int in [2, 5, 7]:
						k.tube(PackedVector3Array([_on_wall(s, z - 0.16, PI * 0.5 * j / 8.0, 0.08)[0], _on_wall(s, z + 0.16, PI * 0.5 * j / 8.0, 0.08)[0]]), 0.03, "metal_dark", false, 4)
					_smear(k, "px:stain", s, z - 0.8, z + 0.9, 0.05, 1.2)
				2: # damp running down from the rim, in tongues
					for j in 5:
						var at := z + rng.randf_range(-2.0, 2.0)
						var w := rng.randf_range(0.12, 0.6)
						_smear(k, "px:stain", s, at - w * 2.0, at + w * 2.0, rng.randf_range(0.0, 0.9), 1.5, Rect2(0, 0, 1, 1), 0.013 + j * 0.001)
				3: # somebody's piece, up where the board does not wear it off
					var crew := "tag_rival" if (i / 4) % 3 else "tag_shoe"
					var mat := "tag:" + crew
					_smear(k, mat, s, z - 2.0, z + 2.0, 0.55, 0.9, Kit.piece(mat, _on_wall(s, z, 0.7)[0], false), 0.022)
	# stencils on the steep of the west wall, whole and level with the eye (the east one has its murals)
	for at: Array in [[-38.0, "TRINITY SPILLWAY 4"], [28.0, "NO SWIMMING  //  VOSS WATER"], [-104.0, "FLOOD LINE 2.1 M"]]:
		var p := _on_wall(-1.0, at[0], 1.2, 0.03)
		var n: Vector3 = p[1]
		var basis_ := Basis(Vector3.FORWARD, n.cross(Vector3.FORWARD).normalized(), n)
		k.label(at[1], p[0], basis_.get_euler(), 0.0042, Color(0.86, 0.82, 0.62, 0.9))


## Sluice Gate 7: a flood gate hoisted over the drain, hanging just high enough to skate under.
static func _sluice(k: Kit, z: float) -> void:
	var span := HX + R + 1.6
	for s: float in [-1.0, 1.0]:
		var foot := Vector3(CX + s * span, RIM, z)
		k.box(foot + Vector3(0, 4.6, 0), Vector3(1.5, 9.2, 2.6), 0.0, "concrete")
		for y: float in [2.6, 5.4, 8.2]:
			k.box(foot + Vector3(0, y, 0), Vector3(1.66, 0.22, 2.76), 0.0, "container_rust", false)
		# guide channel and depth marks down the pier
		k.box(foot + Vector3(-s * 0.85, 4.4, 0), Vector3(0.2, 8.6, 0.9), 0.0, "ramp_steel", false)
		for i in 9:
			k.box(foot + Vector3(-s * 0.76, 0.5 + i * 0.5, 1.31), Vector3(0.34 if i % 2 else 0.6, 0.07, 0.02), 0.0, "paint_amber", false)
		# hoist wheel on each pier, spokes and all
		var hub := foot + Vector3(0, 9.9, 1.5)
		var rim: PackedVector3Array = []
		for i in 28:
			rim.append(hub + Vector3(cos(TAU * i / 28.0), sin(TAU * i / 28.0), 0) * 1.55)
		k.tube(rim, 0.11, "container_rust", true, 8)
		for i in 8:
			k.tube(PackedVector3Array([hub, rim[int(i * 3.5)]]), 0.05, "ramp_steel", false, 5)
		k.box(hub + Vector3(0, 0, -0.5), Vector3(0.5, 0.5, 1.4), 0.0, "metal_dark", false)
		for x: float in [-0.35, 0.35]:
			k.tube(PackedVector3Array([Vector3(foot.x - s * (2.6 + x), 4.9, z), Vector3(foot.x - s * (2.6 + x), 9.6, z)]), 0.045, "chrome", false, 5)
	k.box(Vector3(CX, 9.6, z), Vector3(span * 2.0 + 1.5, 0.9, 1.7), 0.0, "ramp_steel", false)
	k.box(Vector3(CX, 10.1, z), Vector3(span * 2.0 + 1.8, 0.12, 2.1), 0.0, "metal_dark", false)
	# the gate leaf: ribbed plate, toothed bottom edge, warning lights
	var w := span * 2.0 - 2.0
	k.box(Vector3(CX, 6.0, z), Vector3(w, 3.2, 0.3), 0.0, "container_blue", false)
	for y: float in [4.7, 6.0, 7.3]:
		k.box(Vector3(CX, y, z), Vector3(w, 0.26, 0.62), 0.0, "ramp_steel", false)
	for i in 13:
		k.box(Vector3(CX - w * 0.5 + 0.6 + i * (w - 1.2) / 12.0, 6.0, z), Vector3(0.2, 3.1, 0.5), 0.0, "ramp_steel", false)
	k.box(Vector3(CX, 4.32, z), Vector3(w, 0.2, 0.44), 0.0, "hazard", false)
	k.box(Vector3(CX, 4.18, z), Vector3(w - 1.0, 0.05, 0.12), 0.0, "neon_teal", false)
	for i in 5:
		k.tube(PackedVector3Array([Vector3(CX - 8 + i * 4.1, 4.15, z + 0.1), Vector3(CX - 8 + i * 4.1, 3.6 - 0.2 * (i % 3), z + 0.1)]), 0.014, "water", false, 4)
	for face: float in [-1.0, 1.0]:
		k.label("SLUICE  7", Vector3(CX, 6.02, z + face * 0.34), Vector3(0, 0.0 if face > 0.0 else PI, 0), 0.011, Color(0.95, 0.9, 0.78))
		for s: float in [-1.0, 1.0]:
			k.box(Vector3(CX + s * (w * 0.5 - 0.7), 7.9, z + face * 0.3), Vector3(0.32, 0.32, 0.2), 0.0, "neon_amber", false)


static func _bridge(k: Kit, z0: float) -> void:
	var x0 := CX - HX - R
	var x1 := CX + HX + R
	var mid := (x0 + x1) * 0.5
	var w := x1 - x0
	k.floor_rect(x0, z0 - 6.85, x1, z0 + 6.85, 0.0, "asphalt_wet")
	for off: float in [-0.16, 0.16]:
		k.quad("hazard", Vector3(x0, 0.006, z0 + off - 0.06), Vector3(x1, 0.006, z0 + off - 0.06), Vector3(x1, 0.006, z0 + off + 0.06), Vector3(x0, 0.006, z0 + off + 0.06), Vector3.UP, false)
	for s: float in [-1.0, 1.0]:
		k.quad("curb", Vector3(x0, 0, z0 + s * 6.85), Vector3(x1, 0, z0 + s * 6.85), Vector3(x1, RIM, z0 + s * 7.0), Vector3(x0, RIM, z0 + s * 7.0), Vector3(0, 1, -s).normalized())
		k.floor_rect(x0, minf(z0 + s * 7.0, z0 + s * 12.0), x1, maxf(z0 + s * 7.0, z0 + s * 12.0), RIM, "concrete")
		k.quad("concrete_dark", Vector3(x0, RIM, z0 + s * 12.0), Vector3(x1, RIM, z0 + s * 12.0), Vector3(x1, -0.7, z0 + s * 12.0), Vector3(x0, -0.7, z0 + s * 12.0), Vector3(0, 0, s))
		k.box(Vector3(mid, -0.45, z0 + s * 12.03), Vector3(w, 0.07, 0.04), 0.0, "neon_teal", false)
		k.round_rail(PackedVector3Array([Vector3(x0 + 0.6, RIM + 0.85, z0 + s * 11.7), Vector3(x1 - 0.6, RIM + 0.85, z0 + s * 11.7)]), RIM, "neon_teal")
		# girders and service pipes under the deck
		k.box(Vector3(mid, -0.82, z0 + s * 9.0), Vector3(w - 4.0, 0.44, 0.35), 0.0, "metal_dark", false)
		for i in 3:
			k.tube(PackedVector3Array([Vector3(x0 + 2.0, -0.75 - 0.05 * i, z0 + s * (2.0 + i * 0.7)), Vector3(x1 - 2.0, -0.75 - 0.05 * i, z0 + s * (2.0 + i * 0.7))]), 0.09 + 0.03 * i, "ramp_steel", false, 10)
		for x: float in [-7.0, 0.0, 7.0]:
			k.box(Vector3(mid + x, -0.66, z0 + s * 5.6), Vector3(1.3, 0.08, 0.28), 0.0, "neon_teal", false)
		k.light(Vector3(mid, -1.3, z0 + s * 5.6), TEAL, 1.8, 13.0)
	k.quad("concrete_dark", Vector3(x0, -0.6, z0 - 12), Vector3(x1, -0.6, z0 - 12), Vector3(x1, -0.6, z0 + 12), Vector3(x0, -0.6, z0 + 12), Vector3.DOWN)
