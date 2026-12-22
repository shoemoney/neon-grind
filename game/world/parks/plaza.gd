## P1 Diamond Plaza. Spawn line: kicker -> downhill S rail round the statue -> bowl.
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
const BOWL := Vector3(0, Y, -28)
const BLUE := Color("19b5ff")
const WHITE := Color(0.85, 0.92, 1.0)


static func build(k: Kit) -> void:
	k.begin("Plaza")
	_floor_and_bowl(k)
	_statue(k)
	_spawn_line(k)
	_terrace(k)
	_edges(k)
	_street(k)
	_dress(k)
	k.commit()
	k.mark("spawn", Vector3(0, 0.2, 38))
	k.mark("plaza", Vector3(-7, 0.25, 17))


static func _floor_and_bowl(k: Kit) -> void:
	k.floor_rect(-48, -48, 48, -42, Y, "plaza_tile")
	k.floor_rect(-48, -42, -14, -14, Y, "plaza_tile")
	k.floor_rect(14, -42, 48, -14, Y, "plaza_tile")
	k.floor_rect(-48, -14, 48, 48, Y, "plaza_tile")
	var rim := k.bowl(BOWL, Vector2(11, 11), 11.0, 2.6, 3.0, "concrete", "concrete_dark")
	k.floor_around(rim, Rect2(-14, -42, 28, 28), Y, "plaza_tile")
	k.logo(BOWL + Vector3(0, -2.59, 0), Vector3.UP, Vector3(0, 0, -1), 7.0)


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
		node.position = at
		k.add_node(node)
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
		k.quarter_pipe(Vector3(foot, Y, 0), -s * PI / 2, 40.0, 2.2, 1.8, 1.5, "ramp_ply", "neon_blue")
		for z: float in [-15.0, 0.0, 15.0]:
			k.box(Vector3(s * 47.9, 2.45, z), Vector3(0.12, 1.0, 0.12), 0.0, "metal_dark", false)
		k.box(Vector3(s * 47.9, 2.95, 0), Vector3(0.14, 0.07, 30.2), 0.0, "neon_blue", false)
		k.tag(Vector3(s * 48.02, 1.05, -10), Vector3(s, 0, 0), "Diamond Plaza")
		k.tag(Vector3(s * 48.02, 1.05, 10), Vector3(s, 0, 0), "Diamond Plaza")
		# north corner quarters
		k.quarter_pipe(Vector3(s * 32.0, Y, -45.2), 0.0, 17.0, 1.6, 1.2, 0.9, "ramp_ply", "neon_blue")


static func _street(k: Kit) -> void:
	for s: float in [-1.0, 1.0]:
		k.ledge(PackedVector3Array([Vector3(s * 17, Y, 8), Vector3(s * 17, Y, 22)]), 0.45, 0.8, "concrete_dark", "neon_blue")
		var a0 := -PI / 2 if s > 0 else PI / 2
		k.arc_ledge(Vector3(s * 21.0, Y, -24), 7.0, a0, a0 + PI * 0.95, 0.48, 0.7, "neon_blue")
		k.planter(Vector3(s * 39, Y, -33), Vector2(7.0, 1.4))
		k.planter(Vector3(s * 37, Y, 29), Vector2(7.0, 1.4))
	# west line: rail -> manual pad -> rail -> bowl
	k.flat_rail(Vector3(-10, Y, 24), Vector3(-10, Y, 13), 0.55)
	k.manual_pad(Vector3(-10, Y, 3), 0.0, 3.0, 7.5)
	k.flat_rail(Vector3(-10.5, Y, -6), Vector3(-8, Y, -15.5), 0.6)
	k.pyramid(Vector3(-29, Y, 6), Vector2(1.6, 2.2), 2.8, 0.7)
	k.flat_rail(Vector3(-27, Y, 26), Vector3(-27, Y, 17), 0.6)
	# east line: kicker -> manual pad -> funbox
	k.kicker(Vector3(25, Y, 34), 0.0, 3.0, 0.5, 24.0, "ramp_steel", "neon_blue")
	k.manual_pad(Vector3(25, Y, 17), 0.0, 3.2, 8.0, 0.32)
	k.funbox(Vector3(28, Y, -1), 0.0, 4.0, 3.4, 0.75)
	k.flat_rail(Vector3(37, Y, 12), Vector3(37, Y, -10), 0.62)


static func _dress(k: Kit) -> void:
	k.logo(Vector3(-0.5, Y + 0.012, 13), Vector3.UP, Vector3(0, 0, -1), 7.0)
	for s: float in [-1.0, 1.0]:
		k.mast(Vector3(s * 47.3, Y, -28), 9.0, Vector3(s * 20, 0, -20), WHITE, 2.4)
		k.mast(Vector3(s * 34, 1.8, 47.3), 8.0, Vector3(s * 12, 0, 20), BLUE if s < 0 else WHITE, 2.4)
		k.barrel(Vector3(s * 21.0, 1.8, 47.2), "container_blue", "neon_blue")
		k.barrel(Vector3(s * 20.1, 1.8, 47.4), "metal_dark", "hazard")
		for z: float in [-40.0, -34.0, 22.0, 26.0]:
			var p := Vector3(s * 46.8, Y, z)
			k.cylinder(p, 0.13, 0.7, "metal_dark", true, 12)
			k.cylinder(p + Vector3(0, 0.62, 0), 0.14, 0.04, "neon_blue", false, 12)
			k.cylinder(p + Vector3(0, 0.7, 0), 0.15, 0.04, "chrome", false, 12)
			k.post(p + Vector3(0, 0.74, 0))
	k.light(BOWL + Vector3(0, -0.6, 0), BLUE, 1.6, 12.0)
