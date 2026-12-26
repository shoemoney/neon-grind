## P1 Diamond Plaza. Spawn line: kicker -> downhill S rail round the statue -> bowl.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
const BOWL := Vector3(0, Y, -28)
const POOL := Rect2(-39, -37, 18, 15) ## holes in the floor
const PIT := Rect2(18, 18, 22, 19)
const BLUE := Color("19b5ff")
const WHITE := Color(0.85, 0.92, 1.0)


static func build(k: Kit) -> void:
	k.begin("Plaza")
	_floor_and_bowl(k)
	_statue(k)
	_spawn_line(k)
	_crown(k)
	_terrace(k)
	_north_west(k)
	_west_decks(k)
	_pit(k)
	_cascade(k)
	_north_east(k)
	_edges(k)
	_street(k)
	_dress(k)
	k.commit()
	k.mark("spawn", Vector3(0, 0.2, 38))
	k.mark("plaza", Vector3(-7, 0.25, 17))


## Promenade of warm pavers round the edge, stone on the axis, and two holes cut for the pool and the pit.
static func _floor_and_bowl(k: Kit) -> void:
	var stone := Rect2(-13, -48, 26, 96)
	k.floor_plan(Rect2(-48, -48, 96, 96), Y, "paver", [[stone, "plaza_tile"], [Rect2(-48, -13, 96, 3.2), "plaza_tile"], [Rect2(-48, 14, 96, 3.2), "plaza_tile"]],
		[Rect2(-14, -42, 28, 28), POOL, PIT])
	var rim := k.bowl(BOWL, Vector2(11, 11), 11.0, 2.6, 3.0, "concrete", "concrete_dark")
	k.floor_around(rim, Rect2(-14, -42, 28, 28), Y, "plaza_tile")
	k.logo(BOWL + Vector3(0, -2.59, 0), Vector3.UP, Vector3(0, 0, -1), 7.0)
	_inlays(k)


## Lines let into the granite, the plaza's own drawing: brass along the axis and across it, two rings about the statue.
static func _inlays(k: Kit) -> void:
	for x: float in [-13.0, -4.8, 4.8, 13.0]:
		k.ribbon(PackedVector3Array([Vector3(x, Y + 0.007, 6.0), Vector3(x, Y + 0.007, 47.5)]), 0.07, "brass")
	for z: float in [-13.0, -9.8, 14.0, 17.2]:
		for s: float in [-1.0, 1.0]:
			k.ribbon(PackedVector3Array([Vector3(s * 13.0, Y + 0.0075, z), Vector3(s * 47.5, Y + 0.0075, z)]), 0.07, "brass")
	for spec: Array in [[6.4, 0.12, "paint_white"], [7.0, 0.05, "brass"]]:
		var ring := Kit.arc_points(Vector3(0, Y + 0.008, 0), spec[0], 0.0, TAU, 64)
		ring.append(ring[0])
		k.ribbon(ring, spec[1], spec[2])


## North-west: a shallow kidney pool to warm up in, with a hip between it and the big bowl.
static func _north_west(k: Kit) -> void:
	var c := POOL.get_center()
	var rim := k.bowl(Vector3(c.x, Y, c.y), Vector2(8.6, 6.2), 6.2, 1.5, 1.9, "poured", "terrazzo", "neon_teal")
	k.floor_around(rim, POOL, Y, "paver")
	k.star(Vector3(c.x, Y - 1.492, c.y), 1.7, 0.0, "brass")
	# love seat between pool and bowl: carve over it, grind it, or transfer rim to rim
	k.arc_ledge(Vector3(-28.5, Y, -29.5), 12.4, -0.42, 0.42, 0.42, 0.7, "neon_teal")
	k.launcher(Vector3(-19.9, Y, -29.5), Vector3(1, 0, 0), 2.5, Vector3(-12.2, Y, -28.6), null, 1.4)


## West: three brick decks stepping north. Bank up, ledge or stairs off, bank up again.
static func _west_decks(k: Kit) -> void:
	k.mesa(Rect2(-39, 24, 18, 12), Y, Y + 1.05, {"s": "bank", "e": "bank", "w": "bank", "n": ["ledge", -33.4, -26.6]}, "brick_floor", "poured", "neon_blue")
	var top := Y + 1.05
	k.stair_set(Vector3(-30, top, 24), 0.0, 6, 5.2, Y, [0.0], true, "neon_blue")
	k.ledge(PackedVector3Array([Vector3(-36.6, top, 26), Vector3(-36.6, top, 33.5)]), 0.4, 0.8, "granite", "neon_teal")
	k.manual_pad(Vector3(-23.4, top, 30), 0.0, 2.4, 7.0, 0.22, "neon_blue")
	# middle deck: hips on every corner and a ledge down the spine
	k.mesa(Rect2(-36, -5, 10, 12), Y, Y + 0.85, {"n": "bank", "e": "bank", "s": "bank", "w": "bank"}, "brick_floor", "poured", "neon_blue")
	k.ledge(PackedVector3Array([Vector3(-31, Y + 0.85, -3.6), Vector3(-31, Y + 0.85, 5.6)]), 0.38, 0.9, "granite", "neon_blue")
	k.launcher(Vector3(-31, Y + 0.85, -5), Vector3(0, 0, -1), 5.0, Vector3(-31, Y, -13.5), null, 0.7)
	k.flat_rail(Vector3(-24.5, Y, 20), Vector3(-22.5, Y, 9.5), 0.55)
	# connective tissue between the middle deck and the pool
	k.manual_pad(Vector3(-39.5, Y, -14.5), 0.0, 2.6, 7.0, 0.6, "neon_blue")
	k.curbs([Vector3(-33.5, Y, -12.4), Vector3(-30.0, Y, -13.6), Vector3(-26.5, Y, -15.2), Vector3(-23.5, Y, -17.4), Vector3(-21.4, Y, -20.2)])


## South-east: the pit. Banked on all sides with an island in the middle and rails that drop in.
static func _pit(k: Kit) -> void:
	var c := PIT.get_center()
	var depth := 1.35
	var rim := k.bowl(Vector3(c.x, Y, c.y), PIT.size * 0.5 - Vector2(0.4, 0.4), 4.6, depth, 0.0, "poured", "terrazzo", "neon_blue", Kit.bank_profile(3.3, depth))
	k.floor_around(rim, PIT, Y, "paver")
	var low := Vector3(c.x, Y - depth, c.y)
	k.pyramid(low, Vector2(1.9, 1.3), 2.0, 0.75, "brick_floor", "neon_blue")
	k.ledge(PackedVector3Array([low + Vector3(-1.5, 0.75, 0), low + Vector3(1.5, 0.75, 0)]), 0.36, 0.7, "granite", "neon_teal")
	# hubba and rail down the west bank, off the spawn line
	var x0 := PIT.position.x + 0.4
	k.hubba(PackedVector3Array([Vector3(x0 - 2.2, Y, 33.2), Vector3(x0, Y, 33.2), Vector3(x0 + 3.3, Y - depth, 33.2), Vector3(x0 + 4.4, Y - depth, 33.2)]), 0.42, 0.7, "neon_blue")
	k.round_rail(PackedVector3Array([Vector3(c.x + 4.0, Y + 0.6, PIT.end.y + 1.2), Vector3(c.x + 4.0, Y + 0.6, PIT.end.y - 0.6), Vector3(c.x + 4.0, Y - depth + 0.6, PIT.end.y - 4.0), Vector3(c.x + 4.0, Y - depth + 0.6, PIT.end.y - 5.4)]),
		Y, "neon_teal", [Y, Y, Y - depth, Y - depth])
	k.flat_rail(Vector3(17.5, Y, 40.4), Vector3(31, Y, 40.4), 0.55, "neon_blue")
	k.launcher(Vector3(c.x, Y, PIT.position.y + 0.4), Vector3(0, 0, -1), 6.0, Vector3(c.x, Y + 0.55, 10.6), null, 0.8)


## East: the cascade. A stone block with a second block on it, ledge on the street side, hips behind.
static func _cascade(k: Kit) -> void:
	k.mesa(Rect2(24, -9, 14, 17), Y, Y + 0.75, {"w": "ledge", "n": "bank", "e": "bank", "s": "bank"}, "terrazzo", "poured", "neon_teal")
	var mid := Y + 0.75
	k.mesa(Rect2(28.4, -4.5, 5.6, 8), mid, mid + 0.7, {"w": ["ledge", -1.8, 0.8], "n": "bank", "e": "bank", "s": "bank"}, "terrazzo", "granite", "neon_teal", 2.3)
	k.stair_set(Vector3(28.4, mid + 0.7, -0.5), PI / 2, 4, 2.0, mid, [], false, "neon_teal")
	k.flat_rail(Vector3(31.2, mid + 0.7, 3.0), Vector3(31.2, mid + 0.7, -4.0), 0.42, "neon_teal")
	k.launcher(Vector3(31.2, mid + 0.7, -4.5), Vector3(0, 0, -1), 2.8, Vector3(31, Y, -15.0), null, 0.9)


## North-east: the gallery deck. Quarter toward the bowl, bank from the south, a drop into the corner quarter.
static func _north_east(k: Kit) -> void:
	k.mesa(Rect2(26, -39, 12, 14), Y, Y + 1.4, {"w": "quarter", "s": "bank", "n": "ledge", "e": "ledge"}, "brick_floor", "poured", "neon_teal")
	var top := Y + 1.4
	k.ledge(PackedVector3Array([Vector3(32, top, -37), Vector3(32, top, -28)]), 0.4, 0.9, "granite", "neon_teal")
	k.flat_rail(Vector3(24.5, Y, -15.4), Vector3(34.5, Y, -15.4), 0.55, "neon_teal")
	k.pyramid(Vector3(18.6, Y, -20.5), Vector2(0.9, 2.4), 1.9, 0.62, "poured", "neon_teal")
	k.flat_rail(Vector3(18.6, Y + 0.62, -22.6), Vector3(18.6, Y + 0.62, -18.4), 0.32, "neon_teal")
	k.curbs([Vector3(17.0, Y, -27.0), Vector3(18.6, Y, -30.2), Vector3(18.4, Y, -33.8)])


## The Crown: a chrome ribbon that climbs a full turn round the statue and falls into the bowl.
const CROWN_R := 7.0


static func crown_points() -> PackedVector3Array:
	var pts := PackedVector3Array([Vector3(-CROWN_R, 0.74, 13.0), Vector3(-CROWN_R, 0.76, 9.0), Vector3(-CROWN_R, 0.82, 5.0)])
	for i in 65:
		var t := i / 64.0
		var a := PI + t * TAU
		pts.append(Vector3(cos(a) * CROWN_R, lerpf(1.0, 4.7, t * t * (3.0 - 2.0 * t) * 0.55 + t * 0.45), sin(a) * CROWN_R))
	for p: Vector3 in catmull([Vector3(-7.0, 4.62, -1.5), Vector3(-6.7, 4.2, -5.0), Vector3(-5.8, 3.3, -9.0), Vector3(-4.7, 2.4, -13.0), Vector3(-4.0, 2.05, -16.0)], 5):
		pts.append(p)
	return pts


static func _crown(k: Kit) -> void:
	var pts := crown_points()
	var under: PackedVector3Array = []
	for p: Vector3 in pts:
		under.append(p + Vector3.DOWN * 0.34)
	k.round_rail(pts, 100.0, "neon_blue") # carried by the ribs, no posts
	k.tube(under, 0.06, "chrome", false, 6)
	# a polished band between the two, lit along its lower edge: the crown reads from the street
	for i in pts.size() - 1:
		var out := (pts[i + 1] - pts[i]).cross(Vector3.UP).normalized()
		for s: float in [-1.0, 1.0]:
			var o := out * s * 0.03
			var hi := Vector3.DOWN * 0.1
			k.quad("chrome", pts[i] + o + hi, pts[i + 1] + o + hi, under[i + 1] + o, under[i] + o, out * s, false)
			k.quad("neon_blue", under[i] + o * 2.2, under[i + 1] + o * 2.2, under[i + 1] + o * 2.2 + Vector3.UP * 0.05, under[i] + o * 2.2 + Vector3.UP * 0.05, out * s, false)
	# ribs sweep up and out of the plinth like the points of a crown
	for i in range(4, 67, 7):
		var p := pts[i]
		var flat := Vector3(p.x, 0, p.z).normalized()
		var rib: PackedVector3Array = []
		for s in 9:
			var t := s / 8.0
			rib.append(flat * lerpf(5.95, CROWN_R, t * t) + Vector3.UP * lerpf(Y, p.y - 0.36, sqrt(t)))
		k.tube(rib, 0.075, "rail_metal", false, 6)
		k.tube(PackedVector3Array([rib[2] + flat * 0.09, rib[5] + flat * 0.09]), 0.016, "neon_blue", false, 4)
	for q: Vector3 in [Vector3(-CROWN_R, 0, 12.6), Vector3(-CROWN_R, 0, 7.0), Vector3(-5.8, 0, -9.0), Vector3(-4.35, 0, -14.4)]:
		var near := pts[0]
		for p: Vector3 in (pts.slice(0, 5) if q.z > 0.0 else pts.slice(66)):
			if Vector2(p.x - q.x, p.z - q.z).length() < Vector2(near.x - q.x, near.z - q.z).length():
				near = p
		k.tube(PackedVector3Array([Vector3(near.x, Y, near.z), near + Vector3.DOWN * 0.3]), 0.06, "rail_metal", false, 6)


static func _statue(k: Kit) -> void:
	var tiers: Array = [5.0, 3.6, 2.2]
	for i in 3:
		var r: float = tiers[i]
		var y0 := Y + 0.4 * i
		k.cylinder(Vector3(0, y0, 0), r, 0.4, "concrete" if i != 1 else "concrete_dark", true, 48)
		var ring := Kit.arc_points(Vector3(0, y0 + 0.4, 0), r, 0.0, TAU, 48)
		k.tube(ring, 0.04, "chrome")
		k.register(Kit.arc_points(Vector3(0, y0 + 0.44, 0), r, 0.0, TAU, 48), "ledge", true)
		k.ribbon(Kit.arc_points(Vector3(0, y0 + 0.41, 0), r - 0.28, 0.0, TAU, 48), 0.09, "neon_blue")
	var at := Vector3(0, Y + 1.2, 0)
	k.solid_box_only(at + Vector3(0, 2.4, 0), Vector3(3.6, 4.8, 0.7))
	var path := "res://assets/models/statue.glb"
	var node: Node3D = null
	if ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		if scene != null:
			node = scene.instantiate() as Node3D
	if node == null and FileAccess.file_exists(path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(path, state) == OK:
			node = doc.generate_scene(state) as Node3D
	if node != null:
		# the model's back is a bare black plate: a second face, turned round, sits on it
		# (its plate is there already: only the face of it is doubled)
		var behind := node.duplicate() as Node3D
		for part: String in ["diamond", "rim_001"]:
			var spare := behind.find_child(part, true, false)
			if spare != null:
				spare.get_parent().remove_child(spare)
				spare.free()
		node.position = at
		behind.transform = Transform3D(Basis(Vector3.UP, PI), at + Vector3(0, 0, -0.04))
		k.add_node(node)
		k.add_node(behind)
	k.light(Vector3(0, 6.6, 4.5), WHITE, 0.45, 9.0)


static func _spawn_line(k: Kit) -> void:
	k.kicker(Vector3(0, Y, 32.2), 0.0, 3.2, 0.55, 22.0, "ramp_steel", "neon_blue")
	var ctrl: Array = [Vector3(0, 1.4, 26.6), Vector3(2.4, 1.33, 19), Vector3(6.8, 1.17, 11.5), Vector3(8.8, 1.02, 2), Vector3(7.8, 0.9, -6.5), Vector3(4.6, 0.8, -12.2), Vector3(1.8, 0.75, -16.3)]
	var pts := catmull(ctrl, 7)
	k.round_rail(pts, Y, "neon_blue")
	for x: float in [-4.2, 4.2]:
		k.ribbon(PackedVector3Array([Vector3(x, Y + 0.008, 37), Vector3(x, Y + 0.008, 27)]), 0.1, "neon_blue")


static func catmull(c: Array, per: int) -> PackedVector3Array:
	var out: PackedVector3Array = []
	for i in c.size() - 1:
		var a: Vector3 = c[maxi(i - 1, 0)]
		var b: Vector3 = c[i]
		var d: Vector3 = c[i + 1]
		var e: Vector3 = c[mini(i + 2, c.size() - 1)]
		for s in per:
			out.append(b.cubic_interpolate(d, a, e, float(s) / per))
	out.append(c[c.size() - 1])
	return out


static func _terrace(k: Kit) -> void:
	var top := 1.8
	k.ramp(Vector3(0, Y, 42.7), PI, 44.0, PackedVector2Array([Vector2(0, top - Y), Vector2(5.3, top - Y)]), "plaza_tile", "concrete_dark")
	k.stair_set(Vector3(0, top, 42.7), 0.0, 8, 10.0, Y, [-2.3, 2.3], true, "neon_blue")
	k.bank(Vector3(-32.5, Y, 45.35), -PI / 2, 5.3, 10.5, top - Y, "concrete", "neon_blue")
	k.bank(Vector3(32.5, Y, 45.35), PI / 2, 5.3, 10.5, top - Y, "concrete", "neon_blue")
	for s: float in [-1.0, 1.0]:
		k.edge_rail(PackedVector3Array([Vector3(s * 6.0, top, 42.7), Vector3(s * 22.0, top, 42.7)]))
		for y: float in [0.55, 1.45]:
			k.box(Vector3(s * 14.0, y, 42.66), Vector3(15.6, 0.045, 0.03), 0.0, "neon_blue", false)
		k.logo(Vector3(s * 10.0, 1.0, 42.65), Vector3(0, 0, -1), Vector3.UP, 1.5)
		k.planter(Vector3(s * 13.0, top, 47.5), Vector2(7.0, 0.9))
		k.tag(Vector3(s * 17.0, 1.0, 42.68), Vector3(0, 0, -1), "Diamond Plaza")
		k.tag(Vector3(s * 8.0, 1.0, 48.02), Vector3(0, 0, 1), "Diamond Plaza")


static func _edges(k: Kit) -> void:
	# east and west walls of quarter pipe
	var run := Kit.arc_profile(2.2, 1.8)[24].x
	for s: float in [-1.0, 1.0]:
		var foot := s * (46.5 - run)
		k.quarter_pipe(Vector3(foot, Y, 0), -s * PI / 2, 40.0, 2.2, 1.8, 0.35, "ramp_ply", "neon_blue")
		# the street side is a bank too, so a rider coming off the pavement pops over instead of stopping dead.
		# It stays a wall behind the two spray spots.
		for seg: Array in [[-16.25, 7.5], [0.0, 15.0], [16.25, 7.5]]:
			k.ramp(Vector3(s * 49.0, Y, seg[0]), s * PI / 2, seg[1], Kit.bank_profile(2.15, 1.8), "ramp_ply", "concrete_dark")
			k.joins.append({"foot": Vector3(s * 49.0, Y, seg[0]), "dir": Vector3(-s, 0, 0)})
		for z: float in [-10.0, 10.0]:
			k.box(Vector3(s * 47.425, Y + 0.9, z), Vector3(1.15, 1.8, 5.0), 0.0, "ramp_ply")
		k.tag(Vector3(s * 48.02, 1.05, -10), Vector3(s, 0, 0), "Diamond Plaza")
		k.tag(Vector3(s * 48.02, 1.05, 10), Vector3(s, 0, 0), "Diamond Plaza")
		# north corner quarters
		k.quarter_pipe(Vector3(s * 32.0, Y, -45.2), 0.0, 17.0, 1.6, 1.2, 0.9, "ramp_ply", "neon_blue")


static func _street(k: Kit) -> void:
	for s: float in [-1.0, 1.0]:
		k.ledge(PackedVector3Array([Vector3(s * 16.6, Y, 4.6 if s > 0 else 6.0), Vector3(s * 16.6, Y, 17 if s > 0 else 21)]), 0.45, 0.8, "concrete_dark", "neon_blue")
	# west lane beside the statue: rail -> manual pad -> rail -> bowl
	k.flat_rail(Vector3(-10.4, Y, 26), Vector3(-10.4, Y, 15.5), 0.55)
	k.manual_pad(Vector3(-13.0, Y, 2), 0.0, 3.0, 8.5, 0.5)
	k.flat_rail(Vector3(-13.2, Y, -6), Vector3(-10.2, Y, -15.5), 0.6)
	# east lane
	k.manual_pad(Vector3(13.4, Y, 1), 0.0, 2.6, 8.0, 0.5)
	k.flat_rail(Vector3(12.8, Y, -6), Vector3(10.0, Y, -15.5), 0.6)
	k.flat_rail(Vector3(41.2, Y, 13), Vector3(41.2, Y, -11), 0.62)


static func _dress(k: Kit) -> void:
	for s: float in [-1.0, 1.0]:
		k.mast(Vector3(s * 47.3, Y, -28), 9.0, Vector3(s * 20, 0, -20), WHITE, 2.4)
		k.mast(Vector3(s * 34, 1.8, 47.3), 8.0, Vector3(s * 12, 0, 20), BLUE if s < 0 else WHITE, 2.4)
		for z: float in [-40.0, -34.0, 22.0, 26.0]:
			var p := Vector3(s * 46.8, Y, z)
			k.cylinder(p, 0.13, 0.7, "metal_dark", true, 12)
			k.cylinder(p + Vector3(0, 0.62, 0), 0.14, 0.04, "neon_blue", false, 12)
			k.cylinder(p + Vector3(0, 0.7, 0), 0.15, 0.04, "chrome", false, 12)
			k.post(p + Vector3(0, 0.74, 0))
	k.light(BOWL + Vector3(0, -0.6, 0), BLUE, 1.6, 12.0)
