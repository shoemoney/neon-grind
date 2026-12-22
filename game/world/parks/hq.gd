## P5 Shoe HQ: warehouse hideout and the street course in front of it.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
const BLUE := Color("19b5ff")


static func build(k: Kit) -> void:
	k.begin("HQ")
	k.floor_rect(-48, 72, 48, 160, Y, "concrete")
	_course(k)
	_house(k)
	k.commit()
	k.mark("hq", Vector3(0, 0.25, 137.5))
	k.mark("shop", Vector3(13, 0.25, 137.5))


static func _course(k: Kit) -> void:
	k.quarter_pipe(Vector3(0, Y, 81), 0.0, 28.0, 2.2, 1.8, 1.5)
	k.quarter_pipe(Vector3(0, Y, 129), PI, 28.0, 2.2, 1.8, 1.5)
	k.funbox(Vector3(0, Y, 105), 0.0, 5.0, 3.6, 0.9, 3.4)
	for s: float in [-1.0, 1.0]:
		k.quarter_pipe(Vector3(s * 43.5, Y, 105), -s * PI / 2, 36.0, 2.0, 1.5, 1.2)
		k.flat_rail(Vector3(s * 9, Y, 89), Vector3(s * 9, Y, 99), 0.55)
		k.flat_rail(Vector3(s * 9, Y, 111), Vector3(s * 9, Y, 121), 0.7)
		k.ledge(PackedVector3Array([Vector3(s * 19, Y, 96), Vector3(s * 19, Y, 114)]), 0.45, 0.8)
		k.kicker(Vector3(s * 29, Y, 92), PI, 3.0, 0.65, 26.0)
		k.flat_rail(Vector3(s * 29, Y, 101), Vector3(s * 29, Y, 115), 0.65)
		k.wedge(Vector3(s * 29, Y, 126), PI, 3.2, 3.5, 0.8, "ramp_ply", "neon_blue")
		k.planter(Vector3(s * 38, Y, 76), Vector2(8.0, 1.2))
		k.barrel(Vector3(s * 19.2, Y, 139.45), "container_blue", "neon_blue")
		k.barrel(Vector3(s * 18.4, Y, 139.5), "metal_dark", "hazard")
		k.mast(Vector3(s * 46.5, Y, 78), 9.0, Vector3(s * 10, 0, 100), Color(0.85, 0.92, 1.0), 2.4)
		k.tag(Vector3(s * 8, 1.05, 76.98), Vector3(0, 0, -1), "Diamond Plaza")
		for z: float in [84.0, 126.0]:
			k.box(Vector3(s * 14.6, Y + 0.008, z), Vector3(0.12, 0.012, 7.0), 0.0, "neon_blue", false)
	k.manual_pad(Vector3(0, Y, 91.5), 0.0, 3.0, 6.0)
	k.manual_pad(Vector3(0, Y, 118.5), 0.0, 3.0, 6.0)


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
