## Boss arena on the top terrace: the Voss crest underfoot and two low plinths, so nothing blocks the fight.
const Kit := preload("res://world/skate_kit.gd")
const C := Vector3(98, 6.0, -138)
## His four screens: where the middle of the picture hangs (from C), the way it faces and its size. ai/arena_screens.gd
## lays the live picture on them for the fight; the towers that hold them stand here for good.
const SCREENS: Array = [
	[Vector3(-12.6, 6.6, -20.4), Vector3(0.45, 0, 0.89), Vector2(8.4, 4.7)], [Vector3(12.6, 6.6, -20.4), Vector3(-0.45, 0, 0.89), Vector2(8.4, 4.7)],
	[Vector3(-22.4, 5.4, -2.0), Vector3(1, 0, 0), Vector2(6.4, 3.6)], [Vector3(22.4, 5.4, -2.0), Vector3(-1, 0, 0), Vector2(6.4, 3.6)]]
## Where the thick cables start: a junction in the floor each, outside the ring.
const FEEDS: PackedVector3Array = [Vector3(-3.6, 0, -18.0), Vector3(3.6, 0, -18.0), Vector3(-19.7, 0, 6.6), Vector3(19.7, 0, 6.6)]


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
	for s: Array in SCREENS:
		_screen_tower(k, s[0], s[1], s[2])
	_trophy_wall(k)
	for at: Vector3 in FEEDS:
		_transformer(k, C + at)
	k.commit()


## Dark marble with the Voss crest engraved in brushed gold (drawn by tools/parks_tex.py).
static func _floor(k: Kit) -> void:
	k.decal("px:voss", C + Vector3(0, 0.012, 0), Vector3.UP, Vector3(0, 0, -1), 31.0, 31.0)
	_dusk(k)


## The edge of the ring falls away cold and deep, so Voss and the rider stand out of the middle. Multiplied over whatever
## lies there, crest and reflections alike: a transparent face, so the bounced light never sees it.
static func _dusk(k: Kit) -> void:
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.36, 0.62, 0.9, 1.0])
	fade.colors = PackedColorArray([Color.WHITE, Color.WHITE, Color(0.62, 0.68, 0.86), Color(0.34, 0.4, 0.62), Color(0.34, 0.4, 0.62)])
	var tex := GradientTexture2D.new()
	tex.gradient = fade
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	m.disable_fog = true
	m.albedo_texture = tex
	var plane := PlaneMesh.new()
	plane.size = Vector2(40.0, 38.0)
	plane.material = m
	var mi := MeshInstance3D.new()
	mi.name = "ArenaDusk"
	mi.mesh = plane
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = C + Vector3(0, 0.024, -1.0)
	mi.add_to_group("arena_dusk")
	mi.visible = false # ai/arena.gd shows it for the fight; without the stage lights the terrace would be a black hole
	k.root.add_child(mi)


## The fight is skated: a quarter in every corner and curved ledges on the ring.
static func _transitions(k: Kit) -> void:
	# north corners, set on the diagonal
	for s: float in [-1.0, 1.0]:
		var dir := Vector3(s * 0.74, 0, -0.67).normalized()
		var foot := Vector3(C.x, C.y, C.z) + dir * 19.0
		k.quarter_pipe(foot, atan2(-dir.x, -dir.z), 6.0, 1.6, 1.2, 0.5, "ramp_ply", "neon_blue")
	# south corners, square to the sides so the ramps up from below stay clear
	k.quarter_pipe(Vector3(80.6, 6.0, -127.0), PI / 2, 5.5, 1.6, 1.2, 0.5, "ramp_ply", "neon_blue")
	k.quarter_pipe(Vector3(115.4, 6.0, -127.0), -PI / 2, 5.5, 1.6, 1.2, 0.5, "ramp_ply", "neon_blue")
	k.arc_ledge(C, 14.6, PI - 0.3, PI + 0.3, 0.42, 0.6, "neon_blue")
	k.arc_ledge(C, 14.6, -0.3, 0.3, 0.42, 0.6, "neon_blue")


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
	k.box(at + Vector3(0, 7.7, 0), Vector3(0.5, 0.9, 0.5), 0.0, "neon_blue", false) # red on this terrace is a blow on its way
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


## A trussed mast on each side of a black screen in a gold edge. Out past the lip of the terrace: nobody rides there.
static func _screen_tower(k: Kit, at: Vector3, face: Vector3, size: Vector2) -> void:
	var yaw := atan2(face.x, face.z)
	var right := Vector3(face.z, 0, -face.x)
	var mid := C + at - face * 0.28
	k.box(mid, Vector3(size.x + 0.5, size.y + 0.5, 0.4), yaw, "graphite_dark", false)
	# off the air it wears his initial; the live picture goes a hand in front of it
	var front := C + at - face * 0.06
	var tall := size.y * 0.3
	for s: float in [-1.0, 1.0]:
		var top := front + right * s * tall * 0.9 + Vector3.UP * tall
		var foot := front - Vector3.UP * tall
		k.quad("brass", foot - right * s * 0.14, foot + right * s * 0.22, top + right * s * 0.22, top - right * s * 0.22, face, false)
	for s: float in [-1.0, 1.0]:
		k.box(mid + Vector3.UP * s * (size.y * 0.5 + 0.34), Vector3(size.x + 0.86, 0.18, 0.56), yaw, "gold", false)
		var post := mid + right * s * (size.x * 0.5 + 0.34)
		k.box(post - face * 0.05, Vector3(0.18, size.y + 0.5, 0.66), yaw, "gold", false) # deep enough to meet the mast behind it
		var foot := post - face * 0.56 # slim and this far back: the side towers stand between a wire and a ledge people grind
		k.truss(Vector3(foot.x, 0.0, foot.z), Vector3(foot.x, C.y + at.y + size.y * 0.5 + 0.9, foot.z), 0.34, "metal_dark")
		k.box(Vector3(foot.x, C.y + at.y + size.y * 0.5 + 1.1, foot.z), Vector3(0.34, 0.34, 0.34), yaw, "neon_blue", false)


## The free story of the place, along the open north side: what he has won, and the boards of those who rode against him.
static func _trophy_wall(k: Kit) -> void:
	var z := C.z - 20.5
	var y := C.y
	k.box(Vector3(C.x, y - 0.9, z), Vector3(13.2, 1.8, 1.5), 0.0, "graphite_dark", false)
	k.box(Vector3(C.x, y + 0.04, z + 0.05), Vector3(13.4, 0.1, 1.66), 0.0, "gold", false)
	k.box(Vector3(C.x, y + 2.0, z - 0.6), Vector3(12.6, 3.9, 0.2), 0.0, "graphite_dark", false)
	k.box(Vector3(C.x, y + 4.0, z - 0.55), Vector3(13.0, 0.2, 0.4), 0.0, "gold", false)
	for x: float in [-6.3, -2.2, 2.2, 6.3]:
		k.box(Vector3(C.x + x, y + 2.0, z - 0.5), Vector3(0.3, 3.9, 0.22), 0.0, "gold", false) # back from the ledge at z -158: a man grinding it went through them
	# three cups on plinths in the middle bay, the tall one in the middle, lit from their feet
	for cup: Array in [[-1.25, 0.75, 0.85], [0.0, 1.15, 1.25], [1.25, 0.75, 0.85]]:
		var at := Vector3(C.x + float(cup[0]), y, z)
		var tall: float = cup[1]
		k.box(at + Vector3(0, tall * 0.5, 0), Vector3(0.8, tall, 0.8), 0.0, "graphite_dark", false)
		k.box(at + Vector3(0, tall + 0.03, 0), Vector3(0.9, 0.06, 0.9), 0.0, "lamp", false)
		_cup(k, at + Vector3.UP * (tall + 0.06), float(cup[2]))
	# snapped boards, two to a bay: the halves hang a hand apart
	var decks: PackedStringArray = ["paint_blue", "paint_magenta", "paint_amber", "paint_white"]
	var n := 0
	for bay: float in [-4.25, 4.25]:
		for row: float in [1.15, 2.85]:
			for col: float in [-0.85, 0.85]:
				var at := Vector3(C.x + bay + col, y + row, z - 0.45)
				k.box(at, Vector3(1.35, 1.45, 0.04), 0.0, "metal_dark", false)
				var lean := 0.22 if n % 3 == 0 else -0.16 if n % 3 == 1 else 0.07
				for half: float in [-1.0, 1.0]:
					_deck(k, at + Vector3(half * 0.07, half * 0.36, 0.06), PI * 0.5 + lean + half * (0.12 + 0.05 * (n % 2)), half, decks[(n / 2 + n) % 4])
				n += 1
	for x: float in [-4.25, 4.25]:
		k.box(Vector3(C.x + x, y + 3.72, z - 0.42), Vector3(3.2, 0.07, 0.12), 0.0, "lamp", false)
	# solid, its face 0.4 m behind the ledge on the lip: a man grinding that (rider radius 0.3) passes clear
	k.solid_box_only(Vector3(C.x, y + 2.0, z - 0.3), Vector3(13.0, 4.0, 0.8))


## Half a skateboard flat on the wall, `turn` from level, `end` -1 for the lower half: deck, round nose, one truck.
static func _deck(k: Kit, at: Vector3, turn: float, end: float, paint: String) -> void:
	var u := Vector3(cos(turn), sin(turn), 0)
	var v := Vector3(-sin(turn), cos(turn), 0)
	var pts: Array[Vector2] = [Vector2(-0.30 * end, -0.14), Vector2(0.22 * end, -0.14), Vector2(0.33 * end, -0.07), Vector2(0.33 * end, 0.07), Vector2(0.22 * end, 0.14), Vector2(-0.30 * end, 0.14), Vector2(-0.38 * end, 0.04), Vector2(-0.28 * end, -0.01), Vector2(-0.41 * end, -0.09)]
	for i in range(1, pts.size() - 1):
		k.tri(paint, at + u * pts[0].x + v * pts[0].y, at + u * pts[i].x + v * pts[i].y, at + u * pts[i + 1].x + v * pts[i + 1].y, Vector3.BACK, Vector3.BACK, Vector3.BACK, false)
	var truck := at + u * 0.19 * end + Vector3(0, 0, 0.04)
	k.tube(PackedVector3Array([truck - v * 0.17, truck + v * 0.17]), 0.022, "gold", false, 6)
	for s: float in [-1.0, 1.0]:
		k.tube(PackedVector3Array([truck + v * s * 0.15, truck + v * s * 0.23]), 0.055, "paint_white", false, 8)


## A gold cup turned on a lathe, two handles.
static func _cup(k: Kit, base: Vector3, size: float) -> void:
	var path: PackedVector3Array = []
	var outs: PackedVector3Array = []
	for i in 14:
		var a := TAU * i / 14.0
		outs.append(Vector3(cos(a), 0, sin(a)))
		path.append(base)
	var shape: PackedVector2Array = []
	for p: Vector2 in [Vector2(0.24, 0), Vector2(0.23, 0.1), Vector2(0.07, 0.17), Vector2(0.06, 0.4), Vector2(0.11, 0.45), Vector2(0.27, 0.62), Vector2(0.34, 0.98), Vector2(0.38, 1.04), Vector2(0.3, 1.03), Vector2(0.0, 0.9)]:
		shape.append(p * size)
	k.sweep(path, outs, shape, "gold", false, true)
	for s: float in [-1.0, 1.0]:
		var handle: PackedVector3Array = []
		for p: Vector2 in [Vector2(0.3, 0.92), Vector2(0.5, 0.88), Vector2(0.5, 0.68), Vector2(0.24, 0.56)]:
			handle.append(base + Vector3(p.x * s, p.y, 0) * size)
		k.tube(handle, 0.028 * size, "gold", false, 6)


## Where one of his thick cables comes up through the deck: a junction plate turned to the ring, vents, brass edges, a small
## lamp and the collar the cable plugs into (ai/arena_set.gd starts it there). Low enough that it never stands between the
## lens and the skater (the squat transformer that stood here filled the screen), and it has no body. Nothing on it may be
## gold or blue: in the light of this floor the one read as orange, the other is drawn amber here (skate_kit.gd BORROW).
static func _transformer(k: Kit, at: Vector3) -> void:
	var yaw := atan2(C.x - at.x, C.z - at.z)
	var turn := Basis(Vector3.UP, yaw)
	var part := func(to: Vector3, size: Vector3, mat: String) -> void:
		k.box(at + turn * to, size, yaw, mat, false)
	part.call(Vector3(0, 0.035, 0), Vector3(1.3, 0.07, 0.95), "metal_dark")
	for i in 4:
		part.call(Vector3(-0.42 + i * 0.28, 0.075, -0.06), Vector3(0.07, 0.012, 0.56), "graphite_dark")
	for x: float in [-0.63, 0.63]:
		part.call(Vector3(x, 0.076, 0), Vector3(0.035, 0.012, 0.9), "brass")
	part.call(Vector3(0, 0.1, 0.45), Vector3(0.38, 0.13, 0.22), "graphite_dark") # the collar
	part.call(Vector3(0, 0.17, 0.45), Vector3(0.4, 0.015, 0.06), "brass")
	part.call(Vector3(0, 0.082, -0.4), Vector3(0.22, 0.02, 0.06), "neon_white")
