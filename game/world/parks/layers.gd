## Second and third routes: raised walkways, banked hips, wall banks, transfer kickers, stacked
## combos and wires. Everything at riding height is tangent to the floor; walkways stand clear overhead.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15


static func build(k: Kit) -> void:
	_heights(k)
	_yard(k)
	_hq(k)
	_plaza(k)


## Deck from a to b (points are the deck surface), grindable edges and handrails, thin columns.
static func _walkway(k: Kit, a: Vector3, b: Vector3, width: float, neon: String, column_at: Array = [], legs: Array = [-1.0, 1.0]) -> void:
	var d := b - a
	var f := Vector3(d.x, 0, d.z).normalized()
	var r := f.cross(Vector3.UP) * width * 0.5
	var up := r.cross(d).normalized()
	if up.y < 0.0:
		up = -up
	var t := Vector3.DOWN * 0.22
	k.quad("ramp_steel", a - r, a + r, b + r, b - r, up)
	k.quad("metal_dark", a - r + t, a + r + t, b + r + t, b - r + t, -up)
	for s: float in [-1.0, 1.0]:
		var o := r * s
		k.quad("graphite_dark", a + o, b + o, b + o + t, a + o + t, o.normalized())
		k.quad(neon, a + o * 1.006 + t * 0.45, b + o * 1.006 + t * 0.45, b + o * 1.006 + t * 0.56, a + o * 1.006 + t * 0.56, o.normalized(), false)
		var inset := r * s * (1.0 - 0.14 / width)
		var lift := Vector3(0, 0.85, 0)
		k.round_rail(PackedVector3Array([a + inset + lift + f * 0.25, b + inset + lift - f * 0.25]), a.y, neon, [a.y, b.y])
		k.register(PackedVector3Array([a + o + Vector3(0, 0.012, 0), b + o + Vector3(0, 0.012, 0)]), "ledge")
	var len := Vector2(d.x, d.z).length()
	var n := maxi(1, int(len / 7.0))
	var stands: Array = column_at if not column_at.is_empty() else range(n).map(func(i: int) -> float: return (i + 0.5) / n)
	for at: float in stands:
		var p := a.lerp(b, at)
		var h := p.y - 0.22 - Y
		for s: float in legs:
			var foot := Vector3(p.x, Y, p.z) + r * s * 0.82
			k.cylinder(foot, 0.11, h, "ramp_steel", true, 10)
			k.cylinder(foot, 0.24, 0.05, "metal_dark", false, 10)
			k.cylinder(foot + Vector3(0, h - 0.3, 0), 0.135, 0.06, neon, false, 10)
		k.tube(PackedVector3Array([Vector3(p.x, Y + h - 0.12, p.z) - r * 0.82, Vector3(p.x, Y + h - 0.12, p.z) + r * 0.82]), 0.06, "metal_dark", false, 6)


## S-shaped ramp from the floor up to a walkway end; `top` is the deck point, `dir` points down it.
static func _up(k: Kit, top: Vector3, dir: Vector3, width: float, neon: String) -> void:
	var h := top.y - Y
	var len := h * 3.3
	var foot := Vector3(top.x, Y, top.z) + dir * len
	var yaw := atan2(dir.x, dir.z)
	k.ramp(foot, yaw, width, Kit.s_profile(len, h), "graphite", "concrete_dark", neon)
	k.joins.append({"foot": foot, "dir": -dir})


## A banked planter: ride over it from any side, grind the rail along the top.
static func _hip(k: Kit, at: Vector3, half: Vector2, height: float, neon: String) -> void:
	k.pyramid(at, half, height * 2.8, height, "concrete", neon)
	var along := Vector3(half.x, 0, 0) if half.x > half.y else Vector3(0, 0, half.y)
	k.flat_rail(at + Vector3(0, height, 0) - along, at + Vector3(0, height, 0) + along, 0.34, neon)


static func _wire(k: Kit, a: Vector3, b: Vector3, neon: String) -> void:
	var pts: PackedVector3Array = []
	for i in 13:
		var t := i / 12.0
		pts.append(a.lerp(b, t) + Vector3.DOWN * sin(t * PI) * minf(0.5, a.distance_to(b) * 0.018))
	k.tube(pts, 0.022, "chrome", false, 6)
	var glow: PackedVector3Array = []
	for p: Vector3 in pts:
		glow.append(p + Vector3.DOWN * 0.04)
	k.tube(glow, 0.01, neon, false, 4)
	k.register(pts, "wire")
	for p: Vector3 in [a, b]:
		k.box(p + Vector3(0, -0.12, 0), Vector3(0.18, 0.24, 0.18), 0.0, "metal_dark", false)


static func _heights(k: Kit) -> void:
	k.begin("LayersHeights")
	# skybridge east off the mid terrace, over the pool, ramping down by the ledge
	_walkway(k, Vector3(132, 3.0, -109.6), Vector3(149.4, 3.0, -109.6), 2.8, "neon_amber", [0.46, 0.8])
	_up(k, Vector3(148.0, 3.0, -108.2), Vector3(0, 0, 1), 2.8, "neon_amber")
	# west gallery beside the terraces
	_walkway(k, Vector3(74.4, 3.0, -126), Vector3(74.4, 3.0, -108), 3.2, "neon_red", [], [1.0]) # legs on the street side only: the other pair made a pocket with the wall
	_up(k, Vector3(74.4, 3.0, -108), Vector3(0, 0, 1), 3.2, "neon_red")
	_hip(k, Vector3(137, Y, -145.5), Vector2(1.6, 0.8), 0.7, "neon_amber")
	_hip(k, Vector3(140, Y, -82), Vector2(1.4, 0.8), 0.7, "neon_amber")
	k.bank(Vector3(130, Y, -156.6), 0.0, 14.0, 2.8, 1.5, "concrete", "neon_amber")
	_wire(k, Vector3(120, 6.6, -126), Vector3(146, 3.9, -110.9), "neon_amber")
	_wire(k, Vector3(146, 3.9, -108.3), Vector3(146, 5.5, -93.8), "neon_red")
	_wire(k, Vector3(76, 6.6, -138), Vector3(74.4, 3.9, -125.6), "neon_red")
	# stacked combos on the lower level
	k.mesa(Rect2(121.6, -77.1, 5.0, 1.9), Y, Y + 0.7, {"w": "bank", "e": "bank", "n": "ledge", "s": "ledge"}, "poured", "poured", "neon_amber")
	k.ledge(PackedVector3Array([Vector3(122.4, Y + 0.7, -76.1), Vector3(125.8, Y + 0.7, -76.1)]), 0.32, 0.5, "granite", "neon_amber")
	k.commit()


static func _yard(k: Kit) -> void:
	k.begin("LayersYard")
	# high route: warehouse roof -> halfpipe deck -> across the flat and along the other deck -> freight line
	_walkway(k, Vector3(123.6, 4.35, 136), Vector3(123.6, 4.15, 124), 2.8, "neon_magenta", [0.12])
	_walkway(k, Vector3(140.8, 4.15, 98.7), Vector3(151.75, 2.76, 98.7), 2.6, "neon_magenta", [0.3, 0.83])
	# wall banks on the fence
	k.bank(Vector3(156.8, Y, 86), -PI / 2, 14.0, 2.4, 1.4, "concrete", "neon_magenta")
	k.bank(Vector3(84, Y, 156.8), PI, 18.0, 2.4, 1.4, "concrete", "neon_magenta")
	k.bank(Vector3(75.2, Y, 85), PI / 2, 14.0, 2.4, 1.4, "concrete", "neon_magenta")
	_hip(k, Vector3(119.5, Y, 130.4), Vector2(1.4, 0.8), 0.75, "neon_magenta")
	_hip(k, Vector3(147, Y, 109), Vector2(0.6, 1.6), 0.65, "neon_magenta")
	_wire(k, Vector3(103.6, 5.5, 83.6), Vector3(123, 5.05, 100.4), "neon_magenta")
	_wire(k, Vector3(102, 5.35, 156), Vector3(88, 3.6, 134), "neon_amber")
	# the gate between the two lanes: a hump that fills the gap. No rail on it, the boxes would wall in both ends
	k.rollers(Vector3(136.6, Y, 84.0), 0.0, 3.6, 1, 5.0, 1.0, "poured", "neon_magenta")
	k.commit()


static func _hq(k: Kit) -> void:
	k.begin("LayersHQ")
	for s: float in [-1.0, 1.0]:
		# galleries down both flanks beside the house
		_walkway(k, Vector3(s * 35, 3.0, 130), Vector3(s * 35, 3.0, 147), 3.2, "neon_blue")
		_up(k, Vector3(s * 35, 3.0, 130), Vector3(0, 0, -1), 3.2, "neon_blue")
		_up(k, Vector3(s * 35, 3.0, 147), Vector3(0, 0, 1), 3.2, "neon_blue")
		_wire(k, Vector3(s * 33.6, 3.85, 140), Vector3(s * 20.3, 7.5, 140.2), "neon_blue")
		_hip(k, Vector3(s * 36, Y, 88), Vector2(0.8, 1.4), 0.75, "neon_blue")
		# transfer kickers aimed from the end quarter into the side quarter
		var dir := Vector3(s * 0.75, 0, 0.66).normalized()
		k.kicker(Vector3(s * 21, Y, 82), atan2(-dir.x, -dir.z), 2.6, 0.75, 30.0, "ramp_steel", "neon_blue")
		k.mesa(Rect2(s * 24 - 1.4, 117.6, 2.8, 5.0), Y, Y + 0.75, {"n": "bank", "s": "bank", "e": "ledge", "w": "ledge"}, "ramp_ply", "ramp_ply", "neon_blue")
		k.ledge(PackedVector3Array([Vector3(s * 24, Y + 0.75, 118.4), Vector3(s * 24, Y + 0.75, 121.8)]), 0.34, 0.6, "granite", "neon_blue")
		k.bank(Vector3(s * 44.6, Y, 141), -s * PI / 2, 14.0, 2.6, 1.4, "ramp_ply", "")
	_wire(k, Vector3(-33.6, 3.85, 132), Vector3(-9, 2.0, 130.6), "neon_blue")
	k.commit()


static func _plaza(k: Kit) -> void:
	k.begin("LayersPlaza")
	for s: float in [-1.0, 1.0]:
		# corner galleries, up from the quarter-pipe end
		_walkway(k, Vector3(s * 42.6, 3.0, -31), Vector3(s * 42.6, 3.0, -45), 2.8, "neon_blue", [0.25, 0.93])
		_up(k, Vector3(s * 42.6, 3.0, -31), Vector3(0, 0, 1), 2.8, "neon_blue")
		_hip(k, Vector3(s * 8.5, Y, -44), Vector2(1.6, 0.6), 0.65, "neon_teal")
		_wire(k, Vector3(s * 41.3, 3.9, -40), Vector3(s * 22, 3.2, -47.85), "neon_blue")
	_wire(k, Vector3(-22, 3.2, -47.85), Vector3(22, 3.2, -47.85), "neon_teal")
	for x: float in [-22.0, 22.0]:
		k.box(Vector3(x, 1.65, -47.9), Vector3(0.22, 3.1, 0.22), 0.0, "metal_dark")
	k.commit()
