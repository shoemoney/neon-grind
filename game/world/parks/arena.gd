## Boss arena on the top terrace: Voss crest in gold, light pylons, crimson banners, two idols.
const Kit := preload("res://world/skate_kit.gd")
const C := Vector3(98, 6.0, -138)


static func build(k: Kit) -> void:
	k.begin("Arena")
	_floor(k)
	_pylons(k)
	_transitions(k)
	for x: float in [90.0, 106.0]:
		_idol(k, Vector3(x, 6.0, -156.4))
	k.commit()


## Dark marble with the Voss crest engraved in brushed gold (drawn by tools/parks_tex.py).
static func _floor(k: Kit) -> void:
	k.decal("px:voss", C + Vector3(0, 0.012, 0), Vector3.UP, Vector3(0, 0, -1), 31.0, 31.0)


static func _pylons(k: Kit) -> void:
	# clear of the stair landing to the south and the grind ledges east and west
	for deg: float in [30.0, 150.0, 210.0, 250.0, 290.0, 330.0]:
		var a := deg_to_rad(deg)
		var p := C + Vector3(cos(a) * 16.0, 0, sin(a) * 16.0)
		var inward := (C - p).normalized()
		var yaw := atan2(inward.x, inward.z)
		var side := Vector3.UP.cross(inward).normalized()
		k.box(p + Vector3(0, 0.2, 0), Vector3(0.9, 0.4, 0.9), yaw, "metal_dark")
		k.box(p + Vector3(0, 2.8, 0), Vector3(0.34, 4.8, 0.34), yaw, "metal_dark")
		k.box(p + Vector3(0, 0.43, 0), Vector3(0.94, 0.05, 0.94), yaw, "brass", false)
		for s: float in [-1.0, 1.0]:
			k.box(p + side * 0.19 * s + inward * 0.19 + Vector3(0, 2.8, 0), Vector3(0.05, 4.7, 0.05), yaw, "neon_white" if int(deg) % 2 == 0 else "neon_amber", false)
		k.box(p + Vector3(0, 5.35, 0), Vector3(0.6, 0.18, 0.6), yaw, "brass", false)
		k.box(p + Vector3(0, 5.6, 0), Vector3(0.34, 0.34, 0.34), yaw + PI / 4, "neon_amber", false)
		# crimson banner with a gold V
		var top := p + inward * 0.24 + Vector3(0, 4.7, 0)
		k.box(top + Vector3(0, 0.05, 0), Vector3(1.4, 0.07, 0.07), yaw, "brass", false)
		k.box(top + Vector3(0, -1.35, 0), Vector3(1.2, 2.7, 0.04), yaw, "banner", false)
		for s: float in [-1.0, 1.0]:
			k.tube(PackedVector3Array([top + side * 0.36 * s + inward * 0.04 + Vector3(0, -0.6, 0), top + inward * 0.04 + Vector3(0, -1.9, 0)]), 0.05, "brass", false, 6)
		k.box(top + inward * 0.03 + Vector3(0, -2.62, 0), Vector3(1.2, 0.08, 0.03), yaw, "brass", false)


## The fight is skated: a quarter in every corner and curved ledges on the ring.
static func _transitions(k: Kit) -> void:
	# north corners, set on the diagonal
	for s: float in [-1.0, 1.0]:
		var dir := Vector3(s * 0.74, 0, -0.67).normalized()
		var foot := Vector3(C.x, C.y, C.z) + dir * 19.0
		k.quarter_pipe(foot, atan2(-dir.x, -dir.z), 6.0, 1.6, 1.2, 0.5, "ramp_ply", "neon_red")
	# south corners, square to the sides so the ramps up from below stay clear
	k.quarter_pipe(Vector3(80.6, 6.0, -127.0), PI / 2, 5.5, 1.6, 1.2, 0.5, "ramp_ply", "neon_red")
	k.quarter_pipe(Vector3(115.4, 6.0, -127.0), -PI / 2, 5.5, 1.6, 1.2, 0.5, "ramp_ply", "neon_red")
	k.arc_ledge(C, 14.6, PI - 0.3, PI + 0.3, 0.42, 0.6, "neon_red")
	k.arc_ledge(C, 14.6, -0.3, 0.3, 0.42, 0.6, "neon_red")


## A gilded idol of the Baron: plinth, coat, shoulders, head with a gold jaw and a crown.
static func _idol(k: Kit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.6, 0), Vector3(2.0, 1.2, 2.0), 0.0, "concrete_dark")
	k.box(at + Vector3(0, 1.24, 0), Vector3(2.2, 0.08, 2.2), 0.0, "brass", false)
	k.decal("ad:ad_wanted", at + Vector3(0, 0.6, 1.02), Vector3(0, 0, 1), Vector3.UP, 0.55, 0.98)
	var path: PackedVector3Array = []
	var outs: PackedVector3Array = []
	for i in 20:
		var a := TAU * i / 20.0
		outs.append(Vector3(cos(a), 0, sin(a) * 0.62))
		path.append(at + Vector3(0, 1.28, 0))
	k.sweep(path, outs, PackedVector2Array([Vector2(0.72, 0), Vector2(0.46, 0.8), Vector2(0.38, 1.5), Vector2(0.58, 2.15), Vector2(0.62, 2.45), Vector2(0.2, 2.65), Vector2(0.17, 2.85), Vector2(0.0, 2.85)]), "gold", false, true)
	k.box(at + Vector3(0, 2.7, 0.3), Vector3(0.24, 2.3, 0.08), 0.0, "banner", false)
	k.box(at + Vector3(0, 4.36, 0), Vector3(0.5, 0.52, 0.46), 0.0, "brass", false)
	k.box(at + Vector3(0, 4.14, 0.05), Vector3(0.56, 0.18, 0.46), 0.0, "gold", false)
	for x: float in [-0.11, 0.11]:
		k.box(at + Vector3(x, 4.45, 0.235), Vector3(0.1, 0.045, 0.02), 0.0, "neon_red", false)
	for x: float in [-0.2, 0.0, 0.2]:
		k.box(at + Vector3(x, 4.74 + (0.07 if x == 0.0 else 0.0), 0), Vector3(0.09, 0.26, 0.09), 0.0, "gold", false)
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([at + Vector3(s * 0.55, 3.55, 0), at + Vector3(s * 0.86, 2.7, 0.14), at + Vector3(s * 0.55, 2.25, 0.4)]), 0.13, "banner", false, 8)
		k.box(at + Vector3(s * 0.55, 3.66, 0), Vector3(0.34, 0.16, 0.4), 0.0, "gold", false)
	k.tube(PackedVector3Array([at + Vector3(0.55, 1.28, 0.45), at + Vector3(0.55, 3.0, 0.45)]), 0.045, "gold", false, 8)
	k.box(at + Vector3(0.55, 3.08, 0.45), Vector3(0.18, 0.18, 0.18), 0.7, "neon_red", false)
	k.solid_box_only(at + Vector3(0, 2.5, 0), Vector3(1.4, 2.6, 1.0))
