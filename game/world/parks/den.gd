## Inside the Razorback warehouse: corrugated walls, trusses, work lights, loot, a mezzanine and the boar.
## Two exits (north and west); everything solid sits in the corners or along the back wall.
const Plain := preload("res://look/plain.gd")
const Kit := preload("res://world/skate_kit.gd")
const Y := 0.15
const WARM := Color(1.0, 0.86, 0.66)
const X0 := 102.42
const X1 := 125.58
const Z0 := 136.42
const Z1 := 155.58
const TOP := 4.14
const DECK := 2.7


static func build(k: Kit) -> void:
	k.begin("Den")
	_walls(k)
	_roof(k)
	_lamps(k)
	_mezzanine(k)
	_loot(k)
	_art(k)
	k.commit()
	_smoke(k)


static func _panel(k: Kit, a: Vector3, b: Vector3, n: Vector3) -> void:
	var up := Vector3(0, TOP - Y, 0)
	k.quad("corrugated", a, b, b + up, a + up, n, false)
	for y: float in [0.12, 1.35, 3.0]:
		k.box((a + b) * 0.5 + Vector3(0, y, 0) + n * 0.03, Vector3(maxf(absf(b.x - a.x), 0.05), 0.09 if y > 0.2 else 0.22, maxf(absf(b.z - a.z), 0.05)), 0.0, "metal_dark", false)
	var len := a.distance_to(b)
	for i in int(len / 4.0) + 1:
		var p := a.move_toward(b, 0.1 + i * 4.0)
		k.box(p + up * 0.5 + n * 0.07, Vector3(0.14, TOP - Y, 0.14), 0.0, "metal_dark", false)


static func _walls(k: Kit) -> void:
	_panel(k, Vector3(X0, Y, Z0), Vector3(110, Y, Z0), Vector3(0, 0, 1))
	_panel(k, Vector3(118, Y, Z0), Vector3(X1, Y, Z0), Vector3(0, 0, 1))
	_panel(k, Vector3(X0, Y, Z1), Vector3(X1, Y, Z1), Vector3(0, 0, -1))
	_panel(k, Vector3(X0, Y, Z0), Vector3(X0, Y, 142), Vector3(1, 0, 0))
	_panel(k, Vector3(X0, Y, 150), Vector3(X0, Y, Z1), Vector3(1, 0, 0))
	_panel(k, Vector3(X1, Y, Z0), Vector3(X1, Y, Z1), Vector3(-1, 0, 0))
	# the two exits
	for e: Array in [[Vector3(114, 3.75, Z0 + 0.12), 0.0, Vector3(8.2, 0.08, 0.06)], [Vector3(X0 + 0.12, 3.75, 146), PI / 2, Vector3(0.06, 0.08, 8.2)]]:
		var p: Vector3 = e[0]
		k.box(p, e[2], 0.0, "neon_amber", false)
		k.label("EXIT", p + Vector3(0, -0.3, 0), Vector3(0, e[1], 0), 0.0028, Color(0.4, 1.6, 0.8))
	for x: float in [110.0, 118.0]:
		k.box(Vector3(x, Y + 0.008, Z0 + 0.8), Vector3(0.14, 0.012, 1.4), 0.0, "hazard", false)
	for z: float in [142.0, 150.0]:
		k.box(Vector3(X0 + 0.8, Y + 0.008, z), Vector3(1.4, 0.012, 0.14), 0.0, "hazard", false)


static func _roof(k: Kit) -> void:
	k.quad("metal_dark", Vector3(X0, TOP, Z0), Vector3(X1, TOP, Z0), Vector3(X1, TOP, Z1), Vector3(X0, TOP, Z1), Vector3.DOWN, false)
	for z: float in [139.0, 144.0, 149.0, 154.0]:
		k.truss(Vector3(X0, 3.86, z), Vector3(X1, 3.86, z), 0.42, "ramp_steel")
	for x: float in [108.0, 120.0]:
		k.tube(PackedVector3Array([Vector3(x, 4.02, Z0), Vector3(x, 4.02, Z1)]), 0.09, "ramp_steel", false, 10)


static func _lamps(k: Kit) -> void:
	for p: Vector2 in [Vector2(108, 141.5), Vector2(118, 141.5), Vector2(113, 147), Vector2(107, 150), Vector2(120, 149)]:
		var at := Vector3(p.x, 3.2, p.y)
		k.tube(PackedVector3Array([at + Vector3(0, 0.9, 0), at + Vector3(0, 0.12, 0)]), 0.012, "wax", false, 4)
		k.cylinder(at, 0.26, 0.1, "metal_dark", false, 14)
		k.cylinder(at + Vector3(0, 0.1, 0), 0.13, 0.12, "ramp_steel", false, 10)
		k.cylinder(at + Vector3(0, -0.035, 0), 0.17, 0.035, "lamp", false, 14)
		k.decal("pool", Vector3(p.x, Y + 0.02, p.y), Vector3.UP, Vector3(0, 0, -1), 6.0, 6.0)
	k.light(Vector3(110, 3.0, 143), WARM, 1.0, 11.0)
	k.light(Vector3(118, 3.0, 149), WARM, 1.0, 11.0)


## Loft along the back wall with a grindable rail; a ramp up the east side reaches it.
static func _mezzanine(k: Kit) -> void:
	var z0 := 152.8
	k.box(Vector3((X0 + X1) * 0.5, DECK - 0.1, (z0 + Z1) * 0.5), Vector3(X1 - X0, 0.2, Z1 - z0), 0.0, "ramp_steel")
	k.box(Vector3((X0 + 122.9) * 0.5, DECK - 0.16, z0 - 0.01), Vector3(122.9 - X0, 0.06, 0.03), 0.0, "neon_magenta", false)
	for x: float in [105.0, 110.5, 116.0, 121.5]:
		k.cylinder(Vector3(x, Y, z0 + 0.2), 0.1, DECK - 0.2 - Y, "metal_dark", true, 10)
	k.round_rail(PackedVector3Array([Vector3(103.0, DECK + 0.8, z0 + 0.1), Vector3(122.6, DECK + 0.8, z0 + 0.1)]), DECK, "neon_magenta")
	k.register(PackedVector3Array([Vector3(X0, DECK + 0.012, z0), Vector3(122.9, DECK + 0.012, z0)]), "ledge")
	var foot := Vector3(124.2, Y, z0 - 8.4)
	k.ramp(foot, PI, 2.6, Kit.s_profile(8.4, DECK - Y), "ramp_steel", "corrugated", "neon_amber")
	k.joins.append({"foot": foot, "dir": Vector3(0, 0, 1)})
	# stores up top
	for x: float in [104.0, 105.3, 111.0, 117.6]:
		_crate(k, Vector3(x, DECK, 154.8), 0.9, false)


static func _crate(k: Kit, at: Vector3, s: float, solid: bool = true) -> void:
	var c := at + Vector3(0, s * 0.5, 0)
	k.box(c, Vector3(s, s, s), 0.0, "ramp_ply", solid)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			k.box(c + Vector3(x * s, 0, z * s), Vector3(0.09, s + 0.02, 0.09), 0.0, "metal_dark", false)
	for y: float in [-0.46, 0.46]:
		for z: float in [-0.5, 0.5]:
			k.box(c + Vector3(0, y * s, z * s), Vector3(s, 0.07, 0.03), 0.0, "metal_dark", false)
			k.box(c + Vector3(z * s, y * s, 0), Vector3(0.03, 0.07, s), 0.0, "metal_dark", false)


## A car shell on blocks: no wheels, no glass, bonnet up.
static func _shell(k: Kit, at: Vector3, yaw: float, paint: String) -> void:
	var b := Basis(Vector3.UP, yaw)
	for x: float in [-1.35, 1.35]:
		for z: float in [-0.7, 0.7]:
			k.box(at + b * Vector3(x, 0.14, z), Vector3(0.36, 0.28, 0.36), yaw, "concrete_dark", false)
		k.tube(PackedVector3Array([at + b * Vector3(x, 0.5, -0.95), at + b * Vector3(x, 0.5, 0.95)]), 0.05, "metal_dark", false, 6)
	k.box(at + b * Vector3(0, 0.62, 0), Vector3(3.9, 0.56, 1.7), yaw, paint)
	k.box(at + b * Vector3(-0.3, 0.93, 0), Vector3(1.9, 0.07, 1.4), yaw, "wax", false)
	for z: float in [-0.74, 0.74]:
		k.tube(PackedVector3Array([at + b * Vector3(-1.45, 0.9, z), at + b * Vector3(-0.85, 1.55, z * 0.9), at + b * Vector3(0.35, 1.55, z * 0.9), at + b * Vector3(0.85, 0.9, z)]), 0.05, paint, false, 6)
		k.tube(PackedVector3Array([at + b * Vector3(-0.25, 0.9, z), at + b * Vector3(-0.25, 1.55, z * 0.9)]), 0.045, paint, false, 6)
	for x: float in [-0.85, 0.35]:
		k.tube(PackedVector3Array([at + b * Vector3(x, 1.55, -0.67), at + b * Vector3(x, 1.55, 0.67)]), 0.045, paint, false, 6)
	k.quad(paint, at + b * Vector3(0.95, 0.91, -0.78), at + b * Vector3(1.85, 1.55, -0.78), at + b * Vector3(1.85, 1.55, 0.78), at + b * Vector3(0.95, 0.91, 0.78), b * Vector3(0.6, -0.8, 0), false)
	k.box(at + b * Vector3(1.4, 0.95, 0), Vector3(0.7, 0.16, 1.1), yaw, "metal_dark", false)


static func _loot(k: Kit) -> void:
	_shell(k, Vector3(105.1, Y, 138.3), 0.0, "container_rust")
	_shell(k, Vector3(108.5, Y, 154.3), 0.0, "container_blue")
	for c: Array in [[124.6, 137.5, 1.2, 0.0], [123.3, 137.4, 1.0, 0.0], [124.6, 138.8, 0.9, 0.0], [124.55, 137.55, 0.85, 1.2],
			[113.6, 154.7, 1.2, 0.0], [114.9, 154.8, 1.0, 0.0], [114.1, 154.8, 0.8, 1.2], [119.5, 154.6, 1.1, 0.0], [103.3, 154.6, 1.1, 0.0]]:
		_crate(k, Vector3(c[0], Y + float(c[3]), c[1]), c[2], float(c[3]) == 0.0)
	for p: Vector3 in [Vector3(121.3, Y, 137.2), Vector3(122.0, Y, 137.7), Vector3(103.2, Y, 151.2)]:
		k.barrel(p)
	# tool bench under the loft
	k.box(Vector3(117, Y + 0.9, 155.1), Vector3(2.6, 0.1, 0.8), 0.0, "ramp_steel")
	for i in 8:
		k.box(Vector3(115.9 + i * 0.3, Y + 1.0, 155.1), Vector3(0.08, 0.14 + 0.05 * (i % 3), 0.3), 0.0, "chrome" if i % 2 else "paint_amber", false)


## The boar in neon tube on the back wall, throw-ups on the rest.
static func _art(k: Kit) -> void:
	# head in profile, snout to the right as seen from the north door (u grows toward -X)
	var strokes: Array = [
		[[-1.0, -0.45], [-1.15, 0.05], [-0.85, 0.42], [-0.62, 0.72], [-0.42, 0.45], [-0.2, 0.4], [0.25, 0.3], [0.75, 0.05], [1.15, 0.02], [1.22, -0.34], [0.95, -0.42], [0.6, -0.36], [0.25, -0.56], [-0.35, -0.62], [-1.0, -0.45]],
		[[0.55, -0.34], [0.78, -0.2], [0.94, 0.14], [0.86, 0.16], [0.68, -0.08], [0.44, -0.18]],
		[[-0.95, 0.5], [-1.0, 0.72], [-0.78, 0.62], [-0.8, 0.86], [-0.58, 0.72]],
		[[-0.05, 0.14], [0.18, 0.12], [0.06, 0.03], [-0.05, 0.14]],
		[[1.0, -0.08], [1.0, -0.22]], [[1.14, -0.09], [1.14, -0.23]]]
	for s: Array in strokes:
		var pts: PackedVector3Array = []
		for p: Array in s:
			pts.append(Vector3(111.9 - float(p[0]) * 1.2, 1.65 + float(p[1]) * 0.95, Z1 - 0.2))
		k.tube(pts, 0.035, "neon_magenta", false, 6)
	k.label("RAZORBACKS", Vector3(117.3, 2.05, Z1 - 0.2), Vector3(0, PI, 0), 0.0032, Color(1.8, 0.35, 1.0))
	k.decal("tag:tag_rival", Vector3(121.8, 1.55, Z1 - 0.18), Vector3(0, 0, -1), Vector3.UP, 3.4, 1.46)
	k.decal("tag:tag_rival", Vector3(X1 - 0.16, 2.3, 141.5), Vector3(-1, 0, 0), Vector3.UP, 4.6, 1.98)
	k.decal("tag:tag_rival", Vector3(106, 2.3, Z0 + 0.16), Vector3(0, 0, 1), Vector3.UP, 4.2, 1.8)
	k.decal("tag:tag_rival", Vector3(X0 + 0.16, 1.9, 153.0), Vector3(1, 0, 0), Vector3.UP, 2.6, 1.12)
	k.decal("ad:ad_wanted", Vector3(120.6, 2.2, Z0 + 0.16), Vector3(0, 0, 1), Vector3.UP, 1.0, 1.8)


static func _smoke(k: Kit) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.09))
	g.set_color(1, Color(1, 1, 1, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = tex
	mat.albedo_color = Color(0.62, 0.66, 0.74)
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.8
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.6
	mat.distance_fade_max_distance = 3.0
	var quad := QuadMesh.new()
	quad.size = Vector2(2.6, 1.7)
	quad.material = Plain.tidy(mat)
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(10.0, 0.5, 8.0)
	proc.direction = Vector3(1, 0.1, 0)
	proc.initial_velocity_min = 0.05
	proc.initial_velocity_max = 0.2
	proc.gravity = Vector3.ZERO
	var fx := GPUParticles3D.new()
	fx.amount = 36
	fx.lifetime = 14.0
	fx.preprocess = 14.0
	fx.process_material = proc
	fx.draw_pass_1 = quad
	fx.position = Vector3(114, 1.6, 146)
	fx.visibility_aabb = AABB(Vector3(-13, -2, -11), Vector3(26, 5, 22))
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.visibility_range_end = 70.0
	k.root.add_child(fx)
