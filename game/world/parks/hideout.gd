## Inside Shoe HQ, seen through the open shutter: couch, workbench, board wall, trophy logos, screen.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15


static func build(k: Kit) -> void:
	k.begin("Hideout")
	_shutter(k)
	_back_wall(k)
	_lounge(k)
	_workshop(k)
	k.commit()


static func _shutter(k: Kit) -> void:
	# rolled up into its box above the 8 m door
	k.box(Vector3(0, Y + 3.82, 140.2), Vector3(8.3, 0.42, 0.62), 0.0, "ramp_steel", false)
	for i in 4:
		k.box(Vector3(0, Y + 3.5 - i * 0.09, 140.18), Vector3(8.0, 0.075, 0.05), 0.0, "metal_dark", false)
	k.box(Vector3(0, Y + 3.18, 140.18), Vector3(8.0, 0.08, 0.09), 0.0, "hazard", false)
	for x: float in [-4.02, 4.02]:
		k.box(Vector3(x, Y + 2.0, 140.2), Vector3(0.1, 4.0, 0.18), 0.0, "ramp_steel", false)
	# painted threshold
	k.box(Vector3(0, Y + 0.006, 140.3), Vector3(8.0, 0.01, 0.55), 0.0, "hazard", false)


static func _back_wall(k: Kit) -> void:
	var n := Vector3(0, 0, -1)
	k.box(Vector3(0, Y + 2.6, 157.47), Vector3(39.0, 5.2, 0.03), 0.0, "concrete", false)
	# deck wall: two rows either side of the big logo
	for s: float in [-1.0, 1.0]:
		for i in 6:
			for row in 2:
				var at := Vector3(s * (3.6 + i * 0.95), 2.2 + row * 2.35, 157.42)
				k.box(at + Vector3(0, 0, 0.01), Vector3(0.68, 2.06, 0.04), 0.0, "metal_dark", false)
				# the deck art lies on its side, so feed it with a sideways up vector
				k.decal("deck", at + n * 0.02, n, Vector3(1 if (i + row) % 2 == 0 else -1, 0, 0), 2.0, 0.64)
	k.decal("tag:tag_shoe", Vector3(0, 6.0, 157.4), n, Vector3.UP, 5.6, 2.4)
	for x: float in [-11.5, 11.5]:
		k.box(Vector3(x, 6.35, 157.4), Vector3(9.0, 0.06, 0.06), 0.0, "neon_blue", false)


static func _lounge(k: Kit) -> void:
	# couch facing the door, rug and a low table
	var at := Vector3(-7.0, Y, 152.6)
	k.box(at + Vector3(0, 0.006, -0.9), Vector3(6.0, 0.012, 4.2), 0.0, "cloth", false)
	for x: float in [-2.9, 2.9]:
		k.box(at + Vector3(x, 0.016, -0.9), Vector3(0.1, 0.008, 4.0), 0.0, "paint_blue", false)
	k.box(at + Vector3(0, 0.32, 0.2), Vector3(3.6, 0.44, 1.1), 0.0, "cloth")
	k.box(at + Vector3(0, 0.9, 0.66), Vector3(3.6, 0.8, 0.28), 0.0, "cloth")
	for x: float in [-1.95, 1.95]:
		k.box(at + Vector3(x, 0.55, 0.25), Vector3(0.34, 0.66, 1.2), 0.0, "metal_dark")
	for x: float in [-1.15, 0.0, 1.15]:
		k.box(at + Vector3(x, 0.6, 0.15), Vector3(1.08, 0.14, 0.9), 0.0, "paint_blue" if x == 0.0 else "cloth", false)
	k.box(at + Vector3(0, 0.36, -1.45), Vector3(1.8, 0.07, 0.8), 0.0, "ramp_ply", false)
	for x: float in [-0.8, 0.8]:
		k.box(at + Vector3(x, 0.17, -1.45), Vector3(0.08, 0.34, 0.66), 0.0, "metal_dark", false)
	k.box(at + Vector3(0.3, 0.46, -1.45), Vector3(0.12, 0.14, 0.12), 0.0, "neon_amber", false)
	# screen and a floor lamp
	k.box(Vector3(-14.5, 2.0, 154.0), Vector3(0.12, 1.8, 3.0), 0.0, "metal_dark", false)
	k.decal("ad:ad_skate", Vector3(-14.42, 2.0, 154.0), Vector3(1, 0, 0), Vector3.UP, 2.8, 1.57)
	k.box(Vector3(-3.6, 1.1, 153.6), Vector3(0.06, 1.9, 0.06), 0.0, "metal_dark", false)
	k.box(Vector3(-3.6, 2.15, 153.6), Vector3(0.34, 0.34, 0.34), 0.0, "neon_amber", false)


static func _workshop(k: Kit) -> void:
	# pegboard and tools over a bench on the right
	var x := 10.5
	k.box(Vector3(x, Y + 0.95, 155.2), Vector3(5.0, 0.1, 1.2), 0.0, "ramp_ply")
	for s: float in [-2.3, 2.3]:
		k.box(Vector3(x + s, Y + 0.45, 155.2), Vector3(0.12, 0.9, 1.0), 0.0, "metal_dark")
	k.box(Vector3(x, Y + 2.0, 155.7), Vector3(5.0, 1.6, 0.06), 0.0, "ramp_steel", false)
	for i in 14:
		var h := 0.25 + 0.2 * absf(sin(i * 2.3))
		k.box(Vector3(x - 2.2 + i * 0.34, Y + 2.3 - h * 0.5, 155.62), Vector3(0.07, h, 0.05), 0.2 * sin(i), "chrome" if i % 3 else "paint_magenta", false)
	for i in 6:
		k.cylinder(Vector3(x - 1.6 + i * 0.3, Y + 1.0, 155.0), 0.07, 0.24, "paint_blue" if i % 2 else "paint_amber", false, 8)
	k.box(Vector3(x + 1.3, Y + 1.06, 155.0), Vector3(0.82, 0.06, 0.22), 0.3, "container_blue", false)
	k.box(Vector3(x, Y + 3.0, 155.5), Vector3(4.6, 0.07, 0.12), 0.0, "neon_white", false)
	# trophy shelf of diamond logos by the door side
	for s: float in [-1.0, 1.0]:
		var wx := s * 19.7
		for row in 2:
			k.box(Vector3(wx, 1.4 + row * 1.2, 148.0), Vector3(0.45, 0.07, 6.0), 0.0, "ramp_ply", false)
			for i in 4:
				var p := Vector3(wx, 1.44 + row * 1.2, 145.8 + i * 1.45)
				k.box(p + Vector3(0, 0.09, 0), Vector3(0.22, 0.18, 0.22), 0.0, "brass", false)
				k.logo(p + Vector3(-s * 0.05, 0.56, 0), Vector3(-s, 0, 0), Vector3.UP, 0.75)
	for z: float in [144.0, 152.0]:
		k.box(Vector3(19.72, 4.6, z), Vector3(0.05, 0.08, 4.0), 0.0, "neon_blue", false)
		k.box(Vector3(-19.72, 4.6, z), Vector3(0.05, 0.08, 4.0), 0.0, "neon_blue", false)
