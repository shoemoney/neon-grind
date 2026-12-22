## P7 Rooftop line on Neon Row (roofs at y 6 are built by CityBlocks).
const Kit := preload("res://world/skate_kit.gd")
const Y := 6.0


static func build(k: Kit) -> void:
	k.begin("Rooftops")
	_access(k)
	_alley_rails(k)
	for s: float in [-1.0, 1.0]:
		var x := s * 28.0
		k.kicker(Vector3(x, Y, -84), 0.0, 4.0, 0.75, 30.0, "ramp_steel", "neon_magenta")
		# gap pair
		var run := k.kicker(Vector3(x, Y, -97), 0.0, 4.0, 0.8, 30.0, "ramp_steel", "neon_blue")
		k.launcher(Vector3(x, Y + 0.8, -97 - run), Vector3.FORWARD, 2.0, Vector3(x, Y + 0.45, -112.2), null, 1.1)
		k.wedge(Vector3(x, Y, -114), PI, 4.0, 3.6, 0.8, "ramp_steel", "neon_blue")
		k.flat_rail(Vector3(s * 16, Y, -118), Vector3(s * 16, Y, -136), 0.55, "neon_magenta")
		# kept clear of the CityBlocks water tanks at x -35 and x 21
		var rx := -20.0 if s < 0 else 36.0
		k.flat_rail(Vector3(rx, Y, -90), Vector3(rx, Y, -108), 0.6, "neon_blue")
		k.manual_pad(Vector3(x, Y, -136), 0.0, 3.0, 8.0, 0.3, "neon_magenta")
		k.quarter_pipe(Vector3(x, Y, -152.5), 0.0, 14.0, 1.8, 1.4, 0.8, "ramp_ply", "neon_magenta")
		# neon sign with a grindable top
		k.box(Vector3(s * 40, Y + 0.45, -126), Vector3(0.16, 0.9, 14.0), 0.0, "metal_dark")
		for y: float in [0.18, 0.5, 0.72]:
			k.box(Vector3(s * 39.9, Y + y, -126), Vector3(0.03, 0.08, 12.0 - y * 4.0), 0.0, "neon_magenta" if s > 0 else "neon_blue", false)
		k.edge_rail(PackedVector3Array([Vector3(s * 40, Y + 0.93, -119), Vector3(s * 40, Y + 0.93, -133)]), "neon")
	k.commit()
	k.mark("roof_west", Vector3(-24, Y + 0.1, -122))
	k.mark("roof_east", Vector3(24, Y + 0.1, -122))


## Long smooth ramp up the west side of the alley, landing flush with the west roof.
static func _access(k: Kit) -> void:
	var foot := Vector3(-7.5, 0.15, -152)
	var p := Kit.bank_profile(32.0, Y - 0.15, true)
	p.append(Vector2(42.0, Y - 0.15))
	k.ramp(foot, PI, 5.0, p, "ramp_steel", "metal_dark", "neon_magenta")
	k.joins.append({"foot": foot, "dir": Vector3(0, 0, 1)})
	var edge: PackedVector3Array = []
	for q: Vector2 in p:
		edge.append(foot + Vector3(2.46, q.y, q.x))
	k.edge_rail(edge, "rail")


static func _alley_rails(k: Kit) -> void:
	for r: Array in [[-90.0, -94.0, "neon_magenta"], [-114.0, -114.0, "neon_blue"], [-134.0, -128.0, "neon_amber"]]:
		var z0: float = r[0]
		var z1: float = r[1]
		var pts: PackedVector3Array = []
		for i in 17:
			var t := float(i) / 16.0
			pts.append(Vector3(lerpf(-13.0, 13.0, t), Y + 0.55 + sin(t * PI) * 0.35, lerpf(z0, z1, smoothstep(0.0, 1.0, t))))
		# no posts over the drop, only on the two roofs
		k.round_rail(pts, 100.0, r[2], [], "neon")
		var under: PackedVector3Array = []
		for p: Vector3 in pts:
			under.append(p + Vector3.DOWN * 0.22)
		k.tube(under, 0.04, r[2])
		for i: int in [1, 15]:
			k.box(Vector3(pts[i].x, (Y + pts[i].y - 0.08) * 0.5, pts[i].z), Vector3(0.1, pts[i].y - Y - 0.08, 0.1), 0.0, "metal_dark", false)
