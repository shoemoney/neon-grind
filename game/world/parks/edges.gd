## Under and around the Loop: rails, ledges, kickers and landing banks along the block edges that face
## it, and pylons with lit collars, a name plate and hanging signs.
const Kit := preload("res://world/skate_kit.gd")
const Loop := preload("res://world/parks/loop.gd")
const Y := 0.15
const BRANDS: Array = ["VOLT JUICE", "CHROME DEPOT", "LONE STAR RAMEN", "BIG TEX BYTES", "SKATE OR PAY", "PECOS PACHINKO"]


static func build(k: Kit) -> void:
	k.begin("EdgesStreet")
	_blocks(k)
	k.commit()
	k.begin("EdgesPylons")
	_pylons(k)
	k.commit()


static func _rail(k: Kit, a: Vector2, b: Vector2, h: float = 0.55, neon: String = "neon_blue") -> void:
	k.flat_rail(Vector3(a.x, Y, a.y), Vector3(b.x, Y, b.y), h, neon)


static func _ledge(k: Kit, a: Vector2, b: Vector2, neon: String) -> void:
	k.ledge(PackedVector3Array([Vector3(a.x, Y, a.y), Vector3(b.x, Y, b.y)]), 0.42, 0.55, "granite", neon)


static func _blocks(k: Kit) -> void:
	# Diamond Plaza: north edge and the free ends of the east and west edges
	for s: float in [-1.0, 1.0]:
		_rail(k, Vector2(s * 6, -46.4), Vector2(s * 19, -46.4), 0.55, "neon_teal")
		_rail(k, Vector2(s * 46.2, 22), Vector2(s * 46.2, 30), 0.6)
		k.wedge(Vector3(s * 44.2, Y, 14.0 if s < 0 else 25.0), -s * PI / 2, 3.0, 2.6, 0.7, "ramp_steel", "neon_blue")
	_rail(k, Vector2(-3, -46.8), Vector2(3, -46.8), 0.75, "neon_blue")
	# Chrome Heights: west edge and south edge
	_rail(k, Vector2(73.2, -156), Vector2(73.2, -140), 0.55, "neon_amber")
	_ledge(k, Vector2(73.4, -136), Vector2(73.4, -130), "neon_amber")
	_rail(k, Vector2(73.2, -96), Vector2(73.2, -90), 0.6, "neon_amber")
	k.bank(Vector3(75.0, Y, -148), PI / 2, 7.0, 2.3, 1.2, "concrete", "neon_amber")
	for x: float in [83.0, 96.0, 126.0, 140.0]:
		_rail(k, Vector2(x - 2.2, -72.8), Vector2(x + 2.2, -72.8), 0.6, "neon_amber")
	# Razorback Yard: inside the north and west fences
	for x: float in [76.0, 130.0, 148.0]:
		_rail(k, Vector2(x, 74.4), Vector2(x + 8.0, 74.4), 0.55, "neon_magenta")
	_rail(k, Vector2(74.4, 112), Vector2(74.4, 122), 0.6, "neon_magenta")
	_rail(k, Vector2(74.4, 140), Vector2(74.4, 152), 0.6, "neon_magenta")
	# Shoe HQ: the north edge, with kickers up toward the road and a landing bank each side
	for s: float in [-1.0, 1.0]:
		_rail(k, Vector2(s * 17, 73.4), Vector2(s * 30, 73.4), 0.55)
		k.kicker(Vector3(s * 23, Y, 78.6), 0.0, 3.0, 0.8, 32.0, "ramp_steel", "neon_blue")
		k.bank(Vector3(s * 43.5, Y, 76.0), 0.0 if s > 0 else 0.0, 7.0, 2.6, 1.3, "concrete", "neon_blue")


static func _pylons(k: Kit) -> void:
	var pts := Loop.points()
	var i := 0
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		for along: float in Loop.pylons_along(side):
			var on := side * 60.0 + Vector2(side.y, side.x) * along
			var r: Vector3 = Loop._near(pts, on)
			var at := Vector3(r.x, Y, side.y * 70.4) if side.x == 0.0 else Vector3(side.x * 70.4, Y, r.z)
			var h := r.y - 0.75
			# lit collars up the column
			for y: float in [1.4, 2.6, h - 0.6]:
				k.cylinder(at + Vector3(0, y, 0), 0.36, 0.09, "neon_blue" if y > 2.0 else "neon_white", false, 12)
				k.cylinder(at + Vector3(0, y - 0.09, 0), 0.4, 0.09, "metal_dark", false, 12)
			var inward := Vector3(-side.x, 0, -side.y)
			var face := at + inward * 0.24 + Vector3(0, 3.6, 0)
			k.box(face, Vector3(0.05 if side.x != 0.0 else 0.95, 0.95, 0.95 if side.x != 0.0 else 0.05), 0.0, "metal_dark", false)
			k.label("LOOP", face + inward * 0.04, Vector3(0, atan2(inward.x, inward.z), 0), 0.0019, Color(0.7, 1.25, 1.5))
			# a blade sign hanging under the arm, facing along the road
			var hang := at.lerp(Vector3(r.x, Y, r.z), 0.3)
			hang.y = h - 1.25
			var across := Vector3(absf(side.x), 0, absf(side.y))
			var forward := Vector3(absf(side.y), 0, absf(side.x))
			var size := Vector3(2.6 if side.x != 0.0 else 0.08, 0.8, 0.08 if side.x != 0.0 else 2.6)
			k.box(hang, size, 0.0, "metal_dark", false)
			var tone: String = ["neon_blue", "neon_magenta", "neon_amber", "neon_teal"][i % 4]
			for y: float in [-0.43, 0.43]:
				k.box(hang + Vector3(0, y, 0), Vector3(size.x + 0.04, 0.035, size.z + 0.04), 0.0, tone, false)
			for off: float in [-1.0, 1.0]:
				k.tube(PackedVector3Array([hang + across * off + Vector3(0, 0.4, 0), hang + across * off + Vector3(0, 1.25, 0)]), 0.012, "chrome", false, 4)
			# lettering on one face only, facing the way traffic comes
			k.label(BRANDS[i % BRANDS.size()], hang + forward * 0.055, Vector3(0, atan2(forward.x, forward.z), 0), 0.0022, Color(1.1, 1.15, 1.3))
			i += 1
