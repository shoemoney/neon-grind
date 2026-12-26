## P6 The Loop: undulating neon monorail round the centre, four launch kickers, wires to the roofs.
const Kit := preload("res://world/skate_kit.gd")
const HALF := 60.0
const CORNER := 12.0
const WAVES := 10.0


static func points() -> PackedVector3Array:
	var outline := Kit.rounded_rect(Vector2(HALF, HALF), CORNER, 14)
	var flat: PackedVector2Array = []
	for i in outline.size():
		var a: Vector2 = outline[i][0]
		var b: Vector2 = outline[(i + 1) % outline.size()][0]
		var n := maxi(1, ceili(a.distance_to(b) / 3.0))
		for s in n:
			flat.append(a.lerp(b, float(s) / n))
	var total := 0.0
	for i in flat.size():
		total += flat[i].distance_to(flat[(i + 1) % flat.size()])
	var out: PackedVector3Array = []
	var d := 0.0
	for i in flat.size():
		out.append(Vector3(flat[i].x, height_at(d / total), flat[i].y))
		d += flat[i].distance_to(flat[(i + 1) % flat.size()])
	return out


static func height_at(t: float) -> float:
	return 7.75 + 0.75 * sin(TAU * WAVES * t)


static func build(k: Kit) -> void:
	k.begin("Loop")
	var pts := points()
	var vis: PackedVector3Array = []
	var glow: PackedVector3Array = []
	for p: Vector3 in pts:
		vis.append(p + Vector3.DOWN * 0.09)
		glow.append(p + Vector3.DOWN * 0.26)
	k.tube(vis, 0.09, "rail_metal", true, 10)
	k.tube(glow, 0.055, "neon_blue", true, 6)
	var rail := k.register(pts, "neon", true)
	_pylons(k, pts)
	_kickers(k, rail)
	for x: float in [-28.0, 28.0]:
		var top := _near(pts, Vector2(x, -HALF))
		k.tube(PackedVector3Array([Vector3(x, 6.33, -74), top + Vector3.DOWN * 0.02]), 0.025, "neon_blue")
		k.register(PackedVector3Array([Vector3(x, 6.36, -74), top]), "wire")
		k.box(Vector3(x, 6.16, -74.1), Vector3(0.3, 0.32, 0.3), 0.0, "metal_dark", false)
	k.commit()


static func _near(pts: PackedVector3Array, at: Vector2) -> Vector3:
	var best := pts[0]
	for p: Vector3 in pts:
		if Vector2(p.x, p.z).distance_to(at) < Vector2(best.x, best.z).distance_to(at):
			best = p
	return best


## Where the pylons stand, as metres along each side of the ring. The one on the north side stands west of Neon Row's
## gate instead of in front of its name.
static func pylons_along(side: Vector2) -> Array[float]:
	if side == Vector2(0, -1):
		return [-44.0, -20.0, 13.0, 28.0]
	# the west side's last one stands clear of the barrier ledge on that pavement
	return [-44.0, -20.0, 4.0, 21.0 if side == Vector2(-1, 0) else 28.0]


static func _pylons(k: Kit, pts: PackedVector3Array) -> void:
	for side: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		for along: float in pylons_along(side):
			var on := side * HALF + Vector2(side.y, side.x) * along
			var r := _near(pts, on)
			var at := Vector3(r.x, 0.15, side.y * 70.4) if side.x == 0.0 else Vector3(side.x * 70.4, 0.15, r.z)
			var h := r.y - 0.75
			k.box(at + Vector3(0, h * 0.5, 0), Vector3(0.42, h, 0.42), 0.0, "metal_dark")
			k.box(at + Vector3(0, 0.25, 0), Vector3(0.8, 0.5, 0.8), 0.0, "concrete_dark", false)
			k.box(at + Vector3(0, 0.55, 0), Vector3(0.46, 0.07, 0.46), 0.0, "neon_blue", false)
			var end := Vector3(r.x, h, r.z)
			k.truss(Vector3(at.x, h, at.z), end, 0.3)
			k.tube(PackedVector3Array([at + Vector3(0, h - 2.2, 0), at.lerp(Vector3(r.x, 0.15, r.z), 0.45) + Vector3(0, h - 0.2, 0)]), 0.05, "metal_dark", false, 6)
			k.box(Vector3(r.x, r.y - 0.48, r.z), Vector3(0.16, 0.55, 0.16), 0.0, "chrome", false)


static func _kickers(k: Kit, rail: Rail) -> void:
	# one per side on the inner sidewalk, angled 20 degrees in toward the rail
	var ids: Array = ["loop_b", "loop_c", "loop_d", "loop_a"]
	for i in 4:
		var turn := -PI * 0.5 * i
		var foot := Basis(Vector3.UP, turn) * Vector3(49.8, 0.15, 42)
		var yaw := turn - deg_to_rad(20.0)
		var run := k.kicker(foot, yaw, 3.0, 3.0, 50.0, "ramp_steel", "neon_blue")
		k.launcher(foot + Kit.fwd(yaw) * run + Vector3.UP * 3.0, Kit.fwd(yaw), 1.5, Vector3.ZERO, rail)
		var m := foot - Kit.fwd(yaw) * 2.5
		k.mark(ids[i], Vector3(m.x, 0.25, m.z))
