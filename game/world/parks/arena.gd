## Boss arena on the top terrace: the Voss crest underfoot and two low plinths, so nothing blocks the fight.
const Kit := preload("res://world/skate_kit.gd")
const C := Vector3(98, 6.0, -138)


static func build(k: Kit) -> void:
	k.begin("Arena")
	_floor(k)
	_transitions(k)
	for x: float in [90.0, 106.0]:
		_plinth(k, Vector3(x, 6.0, -156.4))
	_corner_rails(k)
	_pinwheel(k)
	for x: float in [79.6, 116.4]:
		_beacon(k, Vector3(x, 6.0, -156.2))
	k.commit()


## Dark marble with the Voss crest engraved in brushed gold (drawn by tools/parks_tex.py).
static func _floor(k: Kit) -> void:
	k.decal("px:voss", C + Vector3(0, 0.012, 0), Vector3.UP, Vector3(0, 0, -1), 31.0, 31.0)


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


## A bow of rail in each diagonal, on the edge of the ring: it takes you round a corner and lets go of you TOWARD the middle,
## whichever way you ride it. (A bow that followed the ring let him go along the tangent: over the edge of the terrace and out
## of the fight.) Rails have no body, so nothing stands in the way of a charge; Voss turns back 14 m out, about where they
## begin, and the ledges at three and nine o'clock, where a coupling goes, stay well clear.
static func _corner_rails(k: Kit) -> void:
	for a: float in [0.785, PI - 0.785, PI + 0.785, -0.785]:
		var pts: PackedVector3Array = []
		for i in 13:
			var t := i / 12.0
			var b := a + lerpf(-0.96, 0.96, t)
			pts.append(C + Vector3(cos(a), 0, sin(a)) * 10.4 + Vector3(cos(b) * 5.0, 0.36 + 0.24 * sin(t * PI), sin(b) * 5.0)) # low at both ends, to step on and off
		k.round_rail(pts, C.y, "neon_blue") # his colour, like the ramps: red on this floor means get out


## Three low rails turning about the middle like the arms of a wheel, so the duel is ridden where it is fought: in at the hub
## and out toward a ramp, or the other way round. They start 4.4 m out, stop short of the fight's own ramps (from 8.3 m, at
## three and nine o'clock) and leave a third of the circle open between them. No bodies: a charge goes straight through.
static func _pinwheel(k: Kit) -> void:
	for i in 3:
		var pts: PackedVector3Array = []
		for j in 13:
			var t := j / 12.0
			var a := 0.5 + TAU * i / 3.0 + t * 1.15
			pts.append(C + Vector3(cos(a), 0, sin(a)) * lerpf(4.4, 7.4, t) + Vector3(0, 0.34 + 0.16 * sin(t * PI), 0))
		k.round_rail(pts, C.y, "neon_blue") # his colour, like the ramps: red on this floor means get out


## A gilded mast with a caged lamp at each back corner: the terrace shows from across the district.
static func _beacon(k: Kit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.35, 0), Vector3(1.5, 0.7, 1.5), 0.0, "graphite_dark", false)
	k.truss(at + Vector3(0, 0.7, 0), at + Vector3(0, 7.2, 0), 0.6, "gold")
	k.box(at + Vector3(0, 7.7, 0), Vector3(0.5, 0.9, 0.5), 0.0, "neon_red", false)
	for y: float in [7.2, 8.25]:
		k.box(at + Vector3(0, y, 0), Vector3(0.95, 0.12, 0.95), 0.0, "gold", false)
	k.solid_box_only(at + Vector3(0, 2.0, 0), Vector3(1.5, 4.0, 1.5))


## A knee-high brushed-gold V on a dark marble block: under 1.2 m, so the boss camera sees over it.
static func _plinth(k: Kit, at: Vector3) -> void:
	k.box(at + Vector3(0, 0.14, 0), Vector3(1.7, 0.28, 0.7), 0.0, "graphite_dark", false)
	k.box(at + Vector3(0, 0.3, 0), Vector3(1.5, 0.05, 0.56), 0.0, "gold", false)
	for s: float in [-1.0, 1.0]:
		# one arm of the V: a tapered gold bar from the foot out to the tip
		var face: Array = [Vector2(-0.07 * s, 0.32), Vector2(0.09 * s, 0.32), Vector2(0.66 * s, 1.12), Vector2(0.44 * s, 1.12)]
		var front: PackedVector3Array = []
		var back: PackedVector3Array = []
		for p: Vector2 in face:
			front.append(at + Vector3(p.x, p.y, 0.09))
			back.append(at + Vector3(p.x, p.y, -0.09))
		k.quad("gold", front[0], front[1], front[2], front[3], Vector3.BACK, false)
		k.quad("gold", back[0], back[1], back[2], back[3], Vector3.FORWARD, false)
		var mid := (face[0] as Vector2 + face[1] as Vector2 + face[2] as Vector2 + face[3] as Vector2) / 4.0
		for i in 4:
			var j := (i + 1) % 4
			var out: Vector2 = ((face[i] as Vector2) + (face[j] as Vector2)) * 0.5 - mid
			k.quad("gold", front[i], front[j], back[j], back[i], Vector3(out.x, out.y, 0).normalized(), false)
	k.solid_box_only(at + Vector3(0, 0.55, 0), Vector3(1.5, 1.1, 0.6))
