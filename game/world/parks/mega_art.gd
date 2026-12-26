## The mega ramp's dressing: panel skin, scaffold towers, sponsor art, start gate, barriers, floodlights.
const Kit := preload("res://world/skate_kit.gd")
const Dress := preload("res://world/parks/dress.gd")
const BuildUp := preload("res://world/parks/build_up.gd")
const Y := 0.15
## Where grind lines run on into the scaffold: [floor plan, height under which nothing stands there]
const OPEN: Array = [[Rect2(153.0, -113.2, 8.0, 7.4), 6.0], [Rect2(153.0, -127.6, 8.0, 4.4), 6.0], [Rect2(144.8, -89.0, 2.4, 2.2), 7.6], [Rect2(121.2, -85.6, 3.0, 3.2), 6.0]]


static func build(k: Kit, access_foot: Vector3, access: PackedVector2Array, rf: Vector3, roll: PackedVector2Array, lf: Vector3, land: PackedVector2Array) -> void:
	var yaw := PI / 2
	var z := rf.z
	var total := Dress.length(roll)
	Dress.skin(k, rf, yaw, 8.0, roll)
	Dress.skin(k, lf, yaw, 9.0, land)
	# giant logo and the title on the face, read from the ground looking up the ramp
	Dress.patch(k, "logo", rf, yaw, roll, total * 0.3, total * 0.3 + 6.6, -3.3, 3.3, 0.018, true)
	Dress.patch(k, "tag:tag_shoe", rf, yaw, roll, total * 0.3 + 7.6, total * 0.3 + 10.6, -3.5, 3.5, 0.02, true)
	# electric-blue inlay running the whole face, chevrons into the logo
	for lat: float in [-3.78, 3.75]:
		Dress.patch(k, "neon_blue", rf, yaw, roll, 0.6, total - 0.3, lat - 0.03, lat + 0.06, 0.02)
	for lat: float in [-3.62, 3.59]:
		Dress.patch(k, "paint_blue", rf, yaw, roll, 0.6, total - 0.3, lat, lat + 0.09, 0.019)
	for i in 3:
		BuildUp.slant(k, "paint_blue", rf, yaw, roll, total * 0.3 - 1.4 - i * 1.3, -0.9, 2.2, 0.32, 0.021)
	Dress.patch(k, "paint_blue", lf, yaw, land, 0.8, 1.0, -4.4, 4.4, 0.02)
	_structure(k, rf, yaw, 8.0, roll, "neon_red")
	_structure(k, access_foot, PI, 6.0, access, "neon_amber")
	_sponsors(k, rf, roll, z)
	_gate(k, z)
	_deck(k, z)
	_quarter(k, lf, land, z)
	_ground(k, lf, z)


## Scaffold under a ramp: soffit, edge girders, posts and cross braces down to the floor.
static func _structure(k: Kit, origin: Vector3, yaw: float, width: float, profile: PackedVector2Array, neon: String) -> void:
	var f := Kit.fwd(yaw)
	var r := Kit.side(yaw)
	var hw := width * 0.5
	var members: Array = k.get_meta("scaffold", []) # [from, to] of every post and brace, for test_parks
	k.set_meta("scaffold", members)
	var total := Dress.length(profile)
	var steps := ceili(total / 0.8)
	for i in steps:
		var a := total * i / steps
		var b := total * (i + 1) / steps
		var na := Dress.normal(yaw, profile, a + 0.02)
		# underside
		k.quad("metal_dark", Dress.point(origin, yaw, profile, a, -hw, -0.3), Dress.point(origin, yaw, profile, a, hw, -0.3), Dress.point(origin, yaw, profile, b, hw, -0.3), Dress.point(origin, yaw, profile, b, -hw, -0.3), -na, false)
		for s: float in [-1.0, 1.0]:
			k.quad("metal_dark", Dress.point(origin, yaw, profile, a, s * hw, -0.004), Dress.point(origin, yaw, profile, b, s * hw, -0.004), Dress.point(origin, yaw, profile, b, s * hw, -0.36), Dress.point(origin, yaw, profile, a, s * hw, -0.36), r * s, false)
	var bays := maxi(2, ceili(total / 3.2))
	var prev_h := 0.0
	var prev_x := 0.0
	for i in bays + 1:
		var s := total * i / bays
		var top: Vector3 = Dress.point(origin, yaw, profile, s, 0.0, -0.34)
		var h := top.y - Y
		var x := (top - origin).dot(f)
		if h < 0.5:
			prev_h = 0.0
			prev_x = x
			continue
		for side: float in [-1.0, 1.0]:
			var lat := r * (hw - 0.12) * side
			var p := origin + f * x + lat
			p.y = Y
			_member(k, members, p, p + Vector3.UP * h, 0.075, "ramp_steel", 6)
			if _open(p, p) == 0.0:
				k.box(p + Vector3.UP * 0.04, Vector3(0.45, 0.08, 0.45), 0.0, "metal_dark", false)
			if i > 0:
				var q := origin + f * prev_x + lat
				q.y = Y
				var level := 2.6
				var y := 0.0
				while y < minf(h, maxf(prev_h, 0.0)) - 0.4:
					var t := minf(y + level, minf(h, prev_h))
					_member(k, members, q + Vector3.UP * y, p + Vector3.UP * t, 0.035, "chrome", 4)
					_member(k, members, p + Vector3.UP * y, q + Vector3.UP * t, 0.035, "chrome", 4)
					_member(k, members, q + Vector3.UP * t, p + Vector3.UP * t, 0.045, "ramp_steel", 5)
					y += level
		var across := origin + f * x
		across.y = Y
		_member(k, members, across + r * (hw - 0.12) + Vector3.UP * (h - 0.1), across - r * (hw - 0.12) + Vector3.UP * (h * 0.45), 0.03, "chrome", 4)
		if i % 2 == 0:
			for side: float in [-1.0, 1.0]:
				k.box(across + r * (hw + 0.02) * side + Vector3.UP * (h - 0.05), Vector3(0.09, 0.09, 0.09), 0.0, neon, false)
		prev_h = h
		prev_x = x


## Under which height the floor between these two points is left open, 0 for none.
static func _open(a: Vector3, b: Vector3) -> float:
	for o: Array in OPEN:
		for i in 17:
			var p := a.lerp(b, i / 16.0)
			if (o[0] as Rect2).has_point(Vector2(p.x, p.z)):
				return o[1]
	return 0.0


static func _member(k: Kit, members: Array, a: Vector3, b: Vector3, radius: float, mat: String, sides: int) -> void:
	var clear := _open(a, b)
	if maxf(a.y, b.y) <= clear:
		return
	if a.y < clear:
		a = a.lerp(b, (clear - a.y) / (b.y - a.y))
	elif b.y < clear:
		b = b.lerp(a, (clear - b.y) / (a.y - b.y))
	members.append([a, b])
	k.tube(PackedVector3Array([a, b]), radius, mat, false, sides)


## Ad hoardings hung on both sides of the roll-in scaffold.
static func _sponsors(k: Kit, rf: Vector3, roll: PackedVector2Array, z: float) -> void:
	var ads: Array = ["ad_rodeo", "ad_energy", "ad_chrome", "ad_noodle"]
	for side: float in [-1.0, 1.0]:
		var i := 0
		for x: float in [142.0, 136.2, 130.4, 124.6]:
			# hoarding top stays under the deck edge at this x
			var run := rf.x - x + 2.6
			var roof := 16.0
			for p: Vector2 in roll:
				if p.x <= run:
					roof = Y + p.y
			var h := 3.1
			if roof > h + 0.9:
				var y := minf(roof - h * 0.5 - 0.6, 3.6 + (i % 2) * 0.4)
				var c := Vector3(x, y, z + side * 4.12)
				k.box(c, Vector3(5.6, h + 0.25, 0.08), 0.0, "metal_dark", false)
				k.decal("ad:" + String(ads[(i + int(side + 1.0)) % 4]), c + Vector3(0, 0, side * 0.05), Vector3(0, 0, side), Vector3.UP, 5.35, h)
				k.box(c + Vector3(0, h * 0.5 + 0.2, side * 0.08), Vector3(5.6, 0.06, 0.06), 0.0, "neon_white", false)
			i += 1
	# end wall under the take-off lip, facing the landing and the tower
	var lip: Vector2 = roll[roll.size() - 1]
	var lx := rf.x - lip.x
	k.box(Vector3(lx + 0.12, Y + lip.y * 0.5 - 0.15, z), Vector3(0.1, lip.y - 0.3, 7.8), 0.0, "metal_dark", false)
	for i in 7:
		k.box(Vector3(lx + 0.06, Y + lip.y * 0.6, z - 3.3 + i * 1.1), Vector3(0.03, 0.45, 0.5), 0.0, "hazard", false)


## The pad at the top: a rail that carries you round the corner from the access ramp to the second kicker, a flat bar into
## the drop on the other side, paint that says where the edge is, and the crew's kit against the railing.
static func _deck(k: Kit, z: float) -> void:
	var top := 16.001
	var turn := Kit.arc_points(Vector3(152.9, top + 0.48, z - 2.9), 5.6, -0.08, 1.42, 12)
	k.round_rail(turn, top, "neon_amber")
	k.flat_rail(Vector3(153.4, top, z - 3.0), Vector3(148.4, top, z - 3.0), 0.4, "neon_red")
	# the edge, the lane and its height, sprayed on the steel
	for i in 14: # thin paint: the gate lamp hangs right over it
		k.box(Vector3(146.4, top + 0.004, z - 3.7 + i * 0.57), Vector3(0.4, 0.006, 0.16), 0.5, "tint_yellow", false)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(149.6, top + 0.003, z + s * 1.75), Vector3(5.2, 0.005, 0.09), 0.0, "paint_white", false)
	k.label("16 M", Vector3(151.6, top + 0.012, z), Vector3(-PI / 2, PI / 2, 0), 0.01, Color(0.95, 0.62, 0.12))
	# somebody else's money: a hoarding behind the turn, facing whoever comes up the ramp
	k.box(Vector3(160.95, 18.35, z + 0.4), Vector3(0.16, 2.7, 6.2), 0.0, "metal_dark", false)
	k.decal("ad:ad_rodeo", Vector3(160.85, 18.35, z + 0.4), Vector3(-1, 0, 0), Vector3.UP, 4.3, 2.4)
	for s: float in [-2.7, 2.7]:
		k.tube(PackedVector3Array([Vector3(161.05, 16.0, z + 0.4 + s), Vector3(161.05, 19.9, z + 0.4 + s)]), 0.06, "ramp_steel", false, 6)
	# mast with a wind sock on the outer corner, amps and flight cases at its foot outside the railing
	var mast := Vector3(161.6, 15.6, z + 5.4)
	k.truss(mast, mast + Vector3(0, 9.0, 0), 0.5, "gold")
	k.box(mast + Vector3(0, 9.3, 0), Vector3(0.4, 0.4, 0.4), 0.0, "neon_red", false)
	for i in 5:
		var r := 0.42 - i * 0.055
		k.tube(PackedVector3Array([mast + Vector3(-0.5 - i * 0.55, 8.5 - i * 0.07, 0.1 * i), mast + Vector3(-1.05 - i * 0.55, 8.43 - i * 0.07, 0.1 * i + 0.1)]), r, "paint_amber" if i % 2 == 0 else "paint_white", false, 10)
	for i in 3:
		k.box(Vector3(150.4 + i * 0.95, top + 0.3 + (0.24 if i == 1 else 0.0), z + 4.35), Vector3(0.85, 0.6 + (0.48 if i == 1 else 0.0), 0.5), 0.0, ["wax", "metal_dark", "wax"][i], false)


## Start gate arch over the drop.
static func _gate(k: Kit, z: float) -> void:
	for s: float in [-1.0, 1.0]:
		k.truss(Vector3(146, 16.0, z + s * 5.0), Vector3(146, 21.2, z + s * 5.0), 0.55, "gold")
		k.box(Vector3(145.7, 18.4, z + s * 5.0), Vector3(0.06, 3.6, 0.12), 0.0, "neon_red", false)
	k.truss(Vector3(146, 21.2, z - 5.0), Vector3(146, 21.2, z + 5.0), 0.65, "gold")
	k.box(Vector3(146, 22.9, z), Vector3(0.18, 2.6, 8.8), 0.0, "metal_dark", false)
	for face: float in [-1.0, 1.0]:
		var c := Vector3(146 + face * 0.11, 22.9, z)
		var n := Vector3(face, 0, 0)
		k.logo(c, n, Vector3.UP, 2.5)
		for s: float in [-1.0, 1.0]:
			k.decal("ad:ad_noodle", c + Vector3(0, 0, s * 2.55), n, Vector3.UP, 2.3, 1.3)
	k.box(Vector3(146, 24.28, z), Vector3(0.22, 0.09, 8.9), 0.0, "neon_blue", false)
	k.label("DROP IN", Vector3(145.6, 20.55, z), Vector3(0, -PI / 2, 0), 0.008, Color(1.0, 0.72, 0.22))
	k.label("DROP IN", Vector3(146.4, 20.55, z), Vector3(0, PI / 2, 0), 0.008, Color(1.0, 0.72, 0.22))


## The big quarter: deck rail posts, ribs and banners on its back.
static func _quarter(k: Kit, lf: Vector3, land: PackedVector2Array, z: float) -> void:
	var foot := lf.x - land[land.size() - 1].x - 4.0
	var run := Kit.arc_profile(6.0, 5.2)[24].x
	var back := foot - run - 2.0
	var origin := Vector3(foot, Y, z)
	var face := Kit.arc_profile(6.0, 5.2)
	for lat: float in [-4.82, 4.79]:
		Dress.patch(k, "neon_blue", origin, PI / 2, face, 0.3, 7.8, lat, lat + 0.03, 0.022)
	for s_at: float in [1.4, 6.3]:
		Dress.patch(k, "neon_blue", origin, PI / 2, face, s_at, s_at + 0.035, -4.8, 4.8, 0.024)
		Dress.patch(k, "paint_blue", origin, PI / 2, face, s_at + 0.14, s_at + 0.34, -4.8, 4.8, 0.021)
	Dress.patch(k, "tag:tag_shoe", origin, PI / 2, face, 3.0, 5.6, -3.2, 3.2, 0.018)
	for i in 6:
		var zz := z - 4.7 + i * 1.88
		k.box(Vector3(back - 0.12, Y + 2.6, zz), Vector3(0.16, 5.2, 0.16), 0.0, "ramp_steel", false)
		k.tube(PackedVector3Array([Vector3(back - 1.6, Y, zz), Vector3(back - 0.15, Y + 3.6, zz)]), 0.06, "ramp_steel", false, 6)
	k.box(Vector3(back - 0.24, Y + 3.9, z), Vector3(0.06, 2.2, 7.4), 0.0, "metal_dark", false)
	k.decal("ad:ad_energy", Vector3(back - 0.29, Y + 3.9, z), Vector3(-1, 0, 0), Vector3.UP, 3.8, 2.1)
	for s: float in [-1.0, 1.0]:
		k.logo(Vector3(back - 0.29, Y + 3.9, z + s * 2.8), Vector3(-1, 0, 0), Vector3.UP, 1.7)
		# side faces of the quarter
		k.box(Vector3(foot - run - 1.0, Y + 1.5, z + s * 5.045), Vector3(3.7, 1.7, 0.02), 0.0, "ply_dark", false)
		k.decal("tag:tag_shoe", Vector3(foot - run - 1.0, Y + 1.5, z + s * 5.06), Vector3(0, 0, s), Vector3.UP, 3.6, 1.55)


static func _ground(k: Kit, lf: Vector3, z: float) -> void:
	# distance markers across the gap, painted on the floor
	var lip_x := lf.x + 14.0
	for m: int in [5, 10, 14]:
		var x := lip_x - m
		k.box(Vector3(x, Y + 0.008, z), Vector3(0.14, 0.012, 7.0), 0.0, "paint_amber", false)
		k.label("%dM" % m, Vector3(x + 0.9, Y + 0.02, z + 2.4), Vector3(-PI / 2, PI / 2, 0), 0.008, Color(1.6, 1.0, 0.25))
	# crowd barriers on the street side, with walk-through gaps
	for x: float in [82.0, 106.0, 118.0, 130.0]:
		_barrier(k, Vector3(x, Y, z + 6.2), 7.0)
	# floodlight towers
	for p: Vector3 in [Vector3(92, Y, z + 9.6), Vector3(132, Y, z + 10.6), Vector3(100, Y, z - 6.6), Vector3(122, Y, z - 10.6)]:
		k.truss(p, p + Vector3.UP * 12.0, 0.8)
		k.solid_box_only(p + Vector3.UP * 1.5, Vector3(0.8, 3.0, 0.8))
		var d := signf(z - p.z)
		k.box(p + Vector3(0, 12.4, d * 0.3), Vector3(2.4, 1.1, 0.3), 0.0, "metal_dark", false)
		for i in 4:
			for j in 2:
				k.box(p + Vector3(-0.84 + i * 0.56, 12.14 + j * 0.5, d * 0.47), Vector3(0.42, 0.36, 0.05), 0.0, "neon_white", false)


static func _barrier(k: Kit, at: Vector3, length: float) -> void:
	k.solid_box_only(at + Vector3(0, 0.55, 0), Vector3(length, 1.1, 0.12))
	for y: float in [0.18, 1.08]:
		k.tube(PackedVector3Array([at + Vector3(-length * 0.5, y, 0), at + Vector3(length * 0.5, y, 0)]), 0.035, "chrome", false, 6)
	var n := int(length / 0.22)
	for i in n + 1:
		k.box(at + Vector3(-length * 0.5 + length * i / n, 0.63, 0), Vector3(0.03, 0.9, 0.03), 0.0, "ramp_steel", false)
	for x: float in [-length * 0.5 + 0.3, length * 0.5 - 0.3]:
		k.box(at + Vector3(x, 0.04, 0), Vector3(0.08, 0.08, 0.7), 0.0, "metal_dark", false)
	k.box(at + Vector3(0, 0.62, 0), Vector3(2.6, 0.55, 0.05), 0.0, "metal_dark", false)
	for s: float in [-1.0, 1.0]:
		k.decal("ad:ad_energy", at + Vector3(0, 0.62, s * 0.035), Vector3(0, 0, s), Vector3.UP, 0.9, 0.5)
		k.logo(at + Vector3(0.9, 0.62, s * 0.035), Vector3(0, 0, s), Vector3.UP, 0.5)
		k.logo(at + Vector3(-0.9, 0.62, s * 0.035), Vector3(0, 0, s), Vector3.UP, 0.5)
