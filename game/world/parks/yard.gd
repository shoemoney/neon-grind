## P3 Razorback Yard: fenced scrapyard, container lines, 4 m halfpipe, crane rail, gang warehouse.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
const MAG := Color("ff2e88")
const AMBER := Color("ffb020")


static func build(k: Kit) -> void:
	k.begin("Yard")
	k.floor_rect(72, 72, 160, 160, Y, "concrete_dark")
	_fence(k)
	_containers(k)
	_halfpipe(k)
	_crane(k)
	_warehouse(k)
	_street(k)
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
	k.container(Vector3(153, Y, 100), PI / 2, "container_rust", "neon_magenta")
	k.container(Vector3(153, Y, 116), PI / 2, "container_blue", "neon_magenta")
	for x: float in [93.8, 122.0, 141.4]:
		k.tag(Vector3(x, Y + 1.35, 85.3), Vector3(0, 0, 1), "Razorback Yard")
		k.tag(Vector3(x, Y + 1.35, 82.7), Vector3(0, 0, -1), "Razorback Yard")


static func _halfpipe(k: Kit) -> void:
	var c := Vector3(132, Y, 112)
	k.half_pipe(c, -PI / 2, 24.0, 3.8, 4.0, 8.0, 2.0, "ramp_ply", "neon_magenta")
	k.logo(c + Vector3(0, 0.012, 0), Vector3.UP, Vector3(-1, 0, 0), 6.0)
	for s: float in [-1.0, 1.0]:
		for z: float in [-11.0, 11.0]:
			k.mast(Vector3(c.x + s * 9.3, Y + 4.0, c.z + z), 3.2, c, MAG, 0.0, "neon_magenta")
		k.light(c + Vector3(0, 4.5, s * 13.0), MAG, 2.6, 16.0)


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
	k.box(Vector3(114, Y + h - 0.1, 150), Vector3(6, 0.06, 0.2), 0.0, "neon_magenta", false)
	_sign(k, "RAZORBACKS", Vector3(114, top + 1.0, 136.0), PI, MAG)
	k.box(Vector3(114, top + 1.0, 136.15), Vector3(12, 1.7, 0.15), 0.0, "metal_dark", false)
	for x: float in [109.0, 119.0]:
		k.box(Vector3(x, top + 0.2, 136.2), Vector3(0.12, 0.6, 0.12), 0.0, "metal_dark", false)
	k.light(Vector3(114, 3.0, 146), MAG, 2.2, 13.0)
	for x: float in [106.0, 122.0]:
		k.tag(Vector3(x, 1.6, 135.98), Vector3(0, 0, -1), "Razorback Yard")
		k.tag(Vector3(x, 1.6, 156.02), Vector3(0, 0, 1), "Razorback Yard")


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


static func _street(k: Kit) -> void:
	k.funbox(Vector3(103, Y, 107), -PI / 2, 4.0, 3.2, 0.8, 3.2, "ramp_ply", "neon_magenta")
	k.flat_rail(Vector3(96, Y, 99), Vector3(112, Y, 99), 0.6, "neon_magenta")
	k.ledge(PackedVector3Array([Vector3(95, Y, 118), Vector3(113, Y, 118)]), 0.5, 0.9, "concrete", "neon_magenta")
	k.flat_rail(Vector3(148, Y, 130), Vector3(148, Y, 148), 0.7, "neon_magenta")
	k.quarter_pipe(Vector3(149, Y, 155.5), PI, 16.0, 2.0, 1.6, 1.0, "ramp_ply", "neon_magenta")
	k.quarter_pipe(Vector3(115, Y, 77.0), 0.0, 14.0, 1.8, 1.4, 0.8, "ramp_ply", "neon_magenta")
	k.manual_pad(Vector3(82, Y, 103), -PI / 2, 3.0, 8.0, 0.3, "neon_magenta")
	for p: Vector3 in [Vector3(76, Y, 76), Vector3(77, Y, 76.3), Vector3(76.3, Y, 77), Vector3(156, Y, 76), Vector3(155, Y, 76.5),
			Vector3(99, Y, 154), Vector3(100, Y, 154.4), Vector3(156, Y, 126), Vector3(76, Y, 156), Vector3(77, Y, 155.5)]:
		k.barrel(p)
	k.mast(Vector3(75, Y, 116), 8.0, Vector3(95, 0, 110), AMBER, 2.4, "neon_amber")
