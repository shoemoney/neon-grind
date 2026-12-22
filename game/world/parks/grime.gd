## The Cut lived in: water stains, silt lines, algae, puddles, faded murals, stencils, outfalls with
## grates and drips, cable runs, rubbish and work lamps under the bridges. Visual only, no colliders.
const Plain := preload("res://look/plain.gd")
const Kit := preload("res://world/skate_kit.gd")
const Dress := preload("res://world/parks/dress.gd")
const CX := -125.0
const FLOOR := -5.0
const HX := 9.0
## [side, z, mural]
const MURALS: Array = [[-1.0, -112.0, "mural_a"], [-1.0, -34.0, "mural_c"], [-1.0, 36.0, "mural_b"], [-1.0, 120.0, "mural_c"],
		[1.0, -125.0, "mural_b"], [1.0, -34.0, "mural_a"], [1.0, 34.0, "mural_c"], [1.0, 120.0, "mural_a"]]
const OUTFALLS: Array = [[1.0, -76.0], [-1.0, -68.0], [1.0, -12.0], [-1.0, 20.0], [1.0, 76.0], [-1.0, 92.0], [1.0, 138.0], [-1.0, -138.0]]
const ROLL_INS: Array = [-97.0, 15.0, 97.0]


static func build(k: Kit) -> void:
	k.begin("CutGrime")
	var bank := Kit.arc_profile(5.0, 5.15)
	var rng := RandomNumberGenerator.new()
	rng.seed = 41
	for side: float in [-1.0, 1.0]:
		_streaks(k, bank, side, rng)
		_cables(k, bank, side)
		_stencils(k, bank, side)
	for m: Array in MURALS:
		var foot := Vector3(CX + float(m[0]) * HX, FLOOR, m[1])
		Dress.patch(k, "px:" + String(m[2]), foot, -float(m[0]) * PI / 2, bank, 1.5, 6.3, -5.6, 5.6, 0.017)
	for o: Array in OUTFALLS:
		_outfall(k, bank, o[0], o[1], rng)
	_spine(k)
	_floor(k, rng)
	_rubbish(k, rng)
	_bridge_lamps(k)
	k.commit()


static func _clear(side: float, z: float, half: float) -> bool:
	if side > 0.0:
		for r: float in ROLL_INS:
			if absf(z - r) < 3.0 + half:
				return false
	return true


static func _under_bridge(z: float, margin: float) -> bool:
	return absf(absf(z) - 60.0) < 12.0 + margin


static func _streaks(k: Kit, bank: PackedVector2Array, side: float, rng: RandomNumberGenerator) -> void:
	var yaw := -side * PI / 2
	# runs from the rim
	var z := -156.0
	while z < 154.0:
		var w := rng.randf_range(1.6, 4.5)
		if _clear(side, z, w * 0.5) and not _under_bridge(z, 2.0):
			Dress.patch(k, "px:stain", Vector3(CX + side * HX, FLOOR, z), yaw, bank, rng.randf_range(1.8, 4.0), 7.95, -w * 0.5, w * 0.5, 0.012 + rng.randf() * 0.002)
		z += w + rng.randf_range(1.0, 5.0)
	# tide lines and algae along the foot
	z = -156.0
	while z < 155.0:
		if _clear(side, z + 4.0, 4.0):
			var foot := Vector3(CX + side * HX, FLOOR, z + 4.0)
			Dress.patch(k, "px:silt", foot, yaw, bank, 0.3, 1.45, -4.0, 4.0, 0.01)
			Dress.patch(k, "px:moss", foot, yaw, bank, 0.0, 0.5 + 0.25 * absf(sin(z)), -4.0, 4.0, 0.015)
		z += 8.0


static func _cables(k: Kit, bank: PackedVector2Array, side: float) -> void:
	var yaw := -side * PI / 2
	for run: Array in [[-154.0, -103.0], [-91.0, -73.0], [-47.0, 9.0], [21.0, 47.0], [73.0, 91.0], [103.0, 154.0]]:
		var z0: float = run[0]
		var z1: float = run[1]
		if side < 0.0 and z0 > -100.0 and z0 < -80.0:
			z0 = -103.0
		for i in 3:
			var pts: PackedVector3Array = []
			var n := int((z1 - z0) / 1.0)
			for j in n + 1:
				var z := lerpf(z0, z1, float(j) / n)
				var sag := absf(sin((z - z0) * PI / 4.0)) * (0.1 + i * 0.07)
				pts.append(Dress.point(Vector3(CX + side * HX, FLOOR, z), yaw, bank, 7.05 - i * 0.14 - sag, 0.0, 0.05))
			k.tube(pts, 0.022 + 0.008 * i, "wax", false, 5)
		var z := z0
		while z <= z1:
			Dress.patch(k, "ramp_steel", Vector3(CX + side * HX, FLOOR, z), yaw, bank, 6.62, 7.14, -0.07, 0.07, 0.03)
			z += 4.0


static func _stencils(k: Kit, bank: PackedVector2Array, side: float) -> void:
	var i := 0 if side < 0 else 3
	var z := -148.0
	while z < 150.0:
		if _clear(side, z, 1.5) and not _under_bridge(z, 1.0):
			var cell := Rect2(0.5 * (i % 2), 0.25 * ((i / 2) % 4), 0.5, 0.25)
			Dress.patch(k, "px:stencils", Vector3(CX + side * HX, FLOOR, z), -side * PI / 2, bank, 6.05, 6.95, -0.9, 0.9, 0.022, false, cell)
			i += 1
		z += 23.0


## The spine over the channel gets the same treatment: a throw-up each side, tide marks, wheel arcs.
static func _spine(k: Kit) -> void:
	var p := Kit.arc_profile(1.5, 1.3)
	var run := p[p.size() - 1].x
	for side: float in [1.0, -1.0]:
		var foot := Vector3(CX, FLOOR, -32.0 + side * (run + 0.06))
		var yaw := 0.0 if side > 0.0 else PI
		Dress.patch(k, "px:silt", foot, yaw, p, 0.15, 0.75, -4.95, 4.95, 0.008)
		Dress.patch(k, "tag:tag_shoe" if side > 0.0 else "tag:tag_rival", foot, yaw, p, 0.55, 1.75, -1.4 + side, 1.4 + side, 0.014)
		for i in 7:
			var lat := -4.4 + i * 1.35
			Dress.patch(k, "wax", foot, yaw, p, 0.3, 0.8 + 0.12 * (i % 4), lat, lat + 0.025, 0.012)


## A grated outfall set into the bank, weeping down to a puddle.
static func _outfall(k: Kit, bank: PackedVector2Array, side: float, z: float, rng: RandomNumberGenerator) -> void:
	var yaw := -side * PI / 2
	var foot := Vector3(CX + side * HX, FLOOR, z)
	var sc := 3.6
	var rad := 0.75
	var ring: PackedVector3Array = []
	var lip: PackedVector3Array = []
	for i in 24:
		var a := TAU * i / 24.0
		ring.append(Dress.point(foot, yaw, bank, sc + sin(a) * rad, cos(a) * rad, 0.03))
		lip.append(Dress.point(foot, yaw, bank, sc + sin(a) * (rad + 0.16), cos(a) * (rad + 0.16), 0.045))
	var mid := Dress.point(foot, yaw, bank, sc, 0.0, 0.02)
	var n := Dress.normal(yaw, bank, sc)
	for i in 24:
		k.tri("wax", mid, ring[i], ring[(i + 1) % 24], n, n, n, false)
	k.tube(ring, 0.075, "ramp_steel", true, 8)
	k.tube(lip, 0.035, "concrete_dark", true, 6)
	for i in range(-3, 4):
		var lat := i * 0.19
		var reach := sqrt(maxf(0.0, rad * rad - lat * lat))
		var bar: PackedVector3Array = []
		for j in 7:
			bar.append(Dress.point(foot, yaw, bank, sc + lerpf(-reach, reach, j / 6.0), lat, 0.06))
		k.tube(bar, 0.022, "container_rust", false, 5)
	Dress.patch(k, "px:stain", foot, yaw, bank, 0.0, sc - rad * 0.5, -1.3, 1.3, 0.019)
	var trickle: PackedVector3Array = []
	for j in 14:
		var s := lerpf(sc - rad, 0.02, j / 13.0)
		trickle.append(Dress.point(foot, yaw, bank, s, sin(j * 1.3) * 0.05, 0.022))
	k.tube(trickle, 0.018, "water", false, 4)
	var out := Vector3(side, 0, 0)
	k.decal("px:puddle", foot - out * 0.9 + Vector3(0, 0.014, 0), Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf() * TAU), 2.8, 2.4)
	_drip(k, Dress.point(foot, yaw, bank, sc - rad, 0.0, 0.14))


static func _drip(k: Kit, at: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	mat.albedo_color = Color(0.6, 0.75, 0.85, 0.7)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.025, 0.14)
	quad.material = Plain.tidy(mat)
	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(0.02, 0.02, 0.25)
	proc.gravity = Vector3(0, -7.0, 0)
	proc.initial_velocity_min = 0.0
	proc.initial_velocity_max = 0.2
	var fx := GPUParticles3D.new()
	fx.amount = 9
	fx.lifetime = 0.55
	fx.preprocess = 1.0
	fx.randomness = 1.0
	fx.process_material = proc
	fx.draw_pass_1 = quad
	fx.position = at
	fx.visibility_aabb = AABB(Vector3(-1, -3, -1), Vector3(2, 4, 2))
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.visibility_range_end = 45.0
	k.root.add_child(fx)


static func _floor(k: Kit, rng: RandomNumberGenerator) -> void:
	for i in 46:
		var p := Vector3(CX + rng.randf_range(-8.0, 8.0), FLOOR + 0.011 + i * 0.00004, rng.randf_range(-154.0, 154.0))
		var up := Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf() * TAU)
		if i % 3 == 0:
			k.decal("px:cracks", p, Vector3.UP, up, rng.randf_range(2.0, 4.0), rng.randf_range(2.0, 4.0))
		elif i % 3 == 1:
			k.decal("px:patch", p, Vector3.UP, up, rng.randf_range(1.6, 3.4), rng.randf_range(1.4, 3.0))
		else:
			k.decal("px:puddle", p, Vector3.UP, up, rng.randf_range(1.2, 3.6), rng.randf_range(1.0, 2.8))
	# wheel arcs, and algae along both edges of the channel
	for i in 30:
		var p := Vector3(CX + rng.randf_range(-7.0, 7.0), FLOOR + 0.013, rng.randf_range(-150.0, 150.0))
		k.decal("px:tyre", p, Vector3.UP, Vector3(0, 0, -1).rotated(Vector3.UP, rng.randf() * TAU), 4.5, 1.1)
	var z := -156.0
	while z < 155.0:
		for side: float in [-1.0, 1.0]:
			var w := 1.3 + 0.35 * sin((z + 4.0) * 0.11)
			k.decal("px:moss", Vector3(CX + side * (w + 0.28), FLOOR + 0.009, z + 4.0), Vector3.UP, Vector3(side, 0, 0), 8.0, 0.75)
		z += 8.0
	# floor drains beside the channel
	for dz: float in [-135.0, -88.0, -46.0, -6.0, 46.0, 88.0, 135.0]:
		var p := Vector3(CX + 2.6, FLOOR + 0.012, dz)
		k.box(p, Vector3(0.9, 0.012, 1.4), 0.0, "wax", false)
		for i in 7:
			k.box(p + Vector3(0, 0.01, -0.6 + i * 0.2), Vector3(0.82, 0.014, 0.06), 0.0, "ramp_steel", false)


static func _rubbish(k: Kit, rng: RandomNumberGenerator) -> void:
	for i in 260:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		# drifts against the foot of the banks, clumped
		var z := rng.randf_range(-158.0, 158.0)
		var p := Vector3(CX + side * (HX - absf(rng.randfn(0.0, 0.7))), FLOOR, z)
		var yaw := rng.randf() * TAU
		match rng.randi() % 5:
			0:
				k.tube(PackedVector3Array([p + Vector3(0, 0.035, 0), p + Vector3(cos(yaw) * 0.12, 0.035, sin(yaw) * 0.12)]), 0.033, "chrome" if i % 2 else "paint_magenta", false, 6)
			1:
				k.box(p + Vector3(0, 0.008, 0), Vector3(rng.randf_range(0.12, 0.3), 0.008, rng.randf_range(0.1, 0.22)), yaw, "scar", false)
			2:
				k.box(p + Vector3(0, 0.07, 0), Vector3(rng.randf_range(0.18, 0.34), 0.14, rng.randf_range(0.18, 0.3)), yaw, "wax", false)
			3:
				k.box(p + Vector3(0, 0.02, 0), Vector3(0.22, 0.04, 0.16), yaw, "container_rust", false)
			_:
				k.box(p + Vector3(0, 0.012, 0), Vector3(0.07, 0.012, 0.24), yaw, "leaf" if i % 9 == 0 else "cloth", false)
	for c: Array in [[Vector3(-132.6, FLOOR, -150.0), 0.7], [Vector3(-117.4, FLOOR, 146.0), 3.6], [Vector3(-132.8, FLOOR, 61.0), 2.2]]:
		_cart(k, c[0], c[1])


## A shopping cart left on its side.
static func _cart(k: Kit, at: Vector3, yaw: float) -> void:
	var tip := Basis(Vector3.UP, yaw) * Basis(Vector3(1, 0, 0), 1.45)
	var base := at + Vector3(0, 0.34, 0)
	var q := func(x: float, y: float, z: float) -> Vector3:
		return base + tip * Vector3(x, y - 0.55, z)
	var rod := func(pts: Array, r: float, mat: String) -> void:
		var out: PackedVector3Array = []
		for p: Vector3 in pts:
			out.append(q.call(p.x, p.y, p.z))
		k.tube(out, r, mat, false, 5)
	for y: float in [0.55, 1.0]:
		var w := 0.3 if y < 0.8 else 0.36
		var l := 0.42 if y < 0.8 else 0.55
		rod.call([Vector3(-w, y, -l), Vector3(w, y, -l), Vector3(w, y, l), Vector3(-w, y, l), Vector3(-w, y, -l)], 0.018, "chrome")
	for i in 7:
		var t := -1.0 + i / 3.0
		for s: float in [-1.0, 1.0]:
			rod.call([Vector3(s * 0.3, 0.55, t * 0.42), Vector3(s * 0.36, 1.0, t * 0.55)], 0.007, "chrome")
		rod.call([Vector3(t * 0.3, 0.55, -0.42), Vector3(t * 0.3, 0.55, 0.42)], 0.007, "chrome")
	for s: float in [-1.0, 1.0]:
		rod.call([Vector3(s * 0.32, 1.0, 0.55), Vector3(s * 0.32, 1.12, 0.72)], 0.016, "chrome")
		rod.call([Vector3(s * 0.26, 0.55, 0.36), Vector3(s * 0.26, 0.12, 0.4)], 0.018, "ramp_steel")
		rod.call([Vector3(s * 0.26, 0.55, -0.36), Vector3(s * 0.26, 0.12, -0.4)], 0.018, "ramp_steel")
		for z: float in [-0.4, 0.4]:
			rod.call([Vector3(s * 0.23, 0.09, z), Vector3(s * 0.29, 0.09, z)], 0.075, "wax")
	rod.call([Vector3(-0.34, 1.12, 0.72), Vector3(0.34, 1.12, 0.72)], 0.028, "paint_magenta")


## Caged work lamps on the deck soffit and down the walls, with their spill on the floor.
static func _bridge_lamps(k: Kit) -> void:
	for bz: float in [-60.0, 60.0]:
		for x: float in [-6.5, 6.5]:
			for dz: float in [-8.0, 0.0, 8.0]:
				var p := Vector3(CX + x, -0.78, bz + dz)
				k.tube(PackedVector3Array([p + Vector3(0, 0.18, 0), p]), 0.012, "wax", false, 4)
				k.cylinder(p + Vector3(0, -0.2, 0), 0.09, 0.2, "lamp", false, 10)
				for i in 4:
					var o := Vector3(cos(i * PI / 2), 0, sin(i * PI / 2)) * 0.13
					k.tube(PackedVector3Array([p + Vector3(0, 0.0, 0), p + o + Vector3(0, -0.1, 0), p + Vector3(0, -0.24, 0)]), 0.008, "hazard", false, 4)
				k.decal("pool", Vector3(CX + x * 0.9, FLOOR + 0.03, bz + dz), Vector3.UP, Vector3(0, 0, -1), 6.5, 6.5)
			k.tube(PackedVector3Array([Vector3(CX + x, -0.64, bz - 11.5), Vector3(CX + x, -0.64, bz + 11.5)]), 0.03, "hazard", false, 5)
