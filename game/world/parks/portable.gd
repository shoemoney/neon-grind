## Portable ramps the crew drags in: they stand where the paving was bare, each one feeding the next obstacle.
## Where the bought props are installed (assets/props_skate) they are what you see; otherwise our own timber is.
## Collision, joins and rails come from the same calls on both paths, so the lines never differ.
const Kit := preload("res://world/skate_kit.gd")
const BuildUp := preload("res://world/parks/build_up.gd")
const Dress := preload("res://world/parks/dress.gd")
const Y := 0.15


static func build(k: Kit) -> void:
	k.begin("PortablePlaza")
	_plaza(k)
	k.commit()
	k.begin("PortableYard")
	pyramid(k, Vector3(105.4, Y, 92.6), "neon_magenta", true) # off the gate, before the long rail
	board(k, "street", Vector3(110.4, Y, 95.4), 0.8, true)
	k.commit()
	k.begin("PortableHeights")
	_mega(k)
	k.commit()


static func _plaza(k: Kit) -> void:
	# either side of the spawn run: pop off the crest into the flat rail, or ledge and hip on the way to the pit
	a_frame(k, Vector3(-10.4, Y, 34.2), 0.0, "neon_blue")
	funbox(k, Vector3(8.2, Y, 39.9), 0.0, "neon_teal")
	# foot of the west stairs: over the pyramid and up onto the middle deck
	pyramid(k, Vector3(-33.4, Y, 14.3), "neon_blue", true)
	# off both ends of the terrace: turn round in the corner and come back up
	quarter(k, Vector3(43.5, Y, 44.6), -PI / 2, "neon_teal")
	quarter(k, Vector3(-43.5, Y, 44.6), PI / 2, "neon_blue")
	# between the statue and the bowl, where every line comes off its rail
	pyramid(k, Vector3(0.2, Y, -10.3), "neon_blue", false)
	a_frame(k, Vector3(9.4, Y, -4.6), 0.12, "neon_teal")
	board(k, "street", Vector3(-8.5, Y, 33.6), 0.5, false)
	board(k, "long", Vector3(8.6, Y, 21.4), 2.2, false)
	board(k, "street", Vector3(-19.2, Y, 14.2), -0.9, true)
	board(k, "street", Vector3(44.9, Y, 41.9), 1.2, false)


static func _mega(k: Kit) -> void:
	pyramid(k, Vector3(111.0, Y, -84.0), "neon_amber", false) # under the gap: something to hit if you came by the ground
	a_frame(k, Vector3(102.5, Y, -76.0), -PI / 2, "neon_red") # rail, a-frame, rollers
	board(k, "long", Vector3(96.0, Y, -92.4), 0.7, false)


## Riding along `yaw` from `foot`. The piece itself draws only what the prop does not: `own` runs unseen under it.
static func _shown(k: Kit, name: String, at: Transform3D, own: Callable, lower: float = 0.0) -> void:
	k.ghost = k.props != null
	own.call()
	k.ghost = false
	if k.props != null:
		k.prop(name, at, lower)


static func _frame(foot: Vector3, yaw: float, size: Vector3, back: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw + PI / 2) * Basis.from_scale(size), foot + Kit.fwd(yaw) * back * size.x)


static func a_frame(k: Kit, foot: Vector3, yaw: float, neon: String) -> void:
	var s := Vector3(1.15, 1.3, 1.25)
	var p: PackedVector2Array = []
	for q: Vector2 in [Vector2(0, 0), Vector2(0.23, 0.04), Vector2(2.34, 0.43), Vector2(4.45, 0.05), Vector2(4.69, 0)]:
		p.append(Vector2(q.x * s.x, q.y * s.y))
	_shown(k, "a_frame", _frame(foot, yaw, s, 2.23), func() -> void: k.ramp(foot, yaw, 2.0 * s.z, p, "ramp_ply", "concrete_dark"))
	var f := Kit.fwd(yaw)
	k.joins.append({"foot": foot, "dir": f})
	k.joins.append({"foot": foot + f * p[4].x, "dir": -f})
	_strip(k, foot, f, Kit.side(yaw) * s.z, p, neon)
	_contact(k, foot + f * p[4].x * 0.5, f * p[4].x * 0.5, Kit.side(yaw) * s.z)


## A line of light under both edges, as on every other ramp.
static func _strip(k: Kit, foot: Vector3, f: Vector3, half: Vector3, p: PackedVector2Array, neon: String) -> void:
	for side: float in [-1.0, 1.0]:
		var o := half * side * 1.012
		for i in range(1, p.size() - 2):
			var a := foot + o + f * p[i].x + Vector3.UP * maxf(0.012, p[i].y - 0.075)
			var b := foot + o + f * p[i + 1].x + Vector3.UP * maxf(0.012, p[i + 1].y - 0.075)
			k.quad(neon, a, b, b + Vector3.UP * 0.02, a + Vector3.UP * 0.02, half.normalized() * side, false)


## Damp and dirt that gather round anything left standing: a dark border, soft in three steps.
static func _contact(k: Kit, c: Vector3, a: Vector3, b: Vector3) -> void:
	for i in 3:
		var w := 0.1 + 0.13 * i
		var u := a + a.normalized() * w
		var v := b + b.normalized() * w
		var y := Vector3.UP * (0.0036 + 0.0004 * i)
		k.quad("tint_dark", c - u - v + y, c + u - v + y, c + u + v + y, c - u + v + y, Vector3.UP, false)


## Bank to bank with a ledge down one side and a hip off the other.
static func funbox(k: Kit, foot: Vector3, yaw: float, neon: String) -> void:
	var s := Vector3(1.5, 1.2, 1.5)
	var f := Kit.fwd(yaw)
	var r := -Kit.side(yaw) # the prop's ledge is on the rider's left
	var p: PackedVector2Array = []
	for q: Vector2 in [Vector2(0, 0), Vector2(0.26, 0.06), Vector2(1.83, 0.47), Vector2(3.65, 0.47), Vector2(5.24, 0.06), Vector2(5.48, 0)]:
		p.append(Vector2(q.x * s.x, q.y * s.y))
	var own := func() -> void:
		k.ramp(foot, yaw, 1.04 * s.z, p, "ramp_ply", "concrete_dark")
		var line: PackedVector3Array = []
		for q: Vector2 in p:
			line.append(foot + r * 0.435 * s.z + f * q.x + Vector3.UP * q.y)
		k.wall_path(line, 0.17 * s.z, 0.25 * s.y, foot.y, "ply_dark", neon)
		_hip(k, foot, f, -r, s)
	_shown(k, "funbox", _frame(foot, yaw, s, 2.64), own)
	k.joins.append({"foot": foot, "dir": f})
	k.joins.append({"foot": foot + f * p[5].x, "dir": -f})
	_strip(k, foot, f, r * 0.52 * s.z, p, neon)
	_contact(k, foot + f * p[5].x * 0.5, f * p[5].x * 0.5, r * 0.52 * s.z)
	_contact(k, foot + f * 2.625 * s.x - r * 1.0 * s.z, f * 1.425 * s.x, r * 1.17 * s.z)


static func _hip(k: Kit, foot: Vector3, f: Vector3, o: Vector3, s: Vector3) -> void:
	var at := func(along: float, out: float, up: float) -> Vector3: return foot + f * (along + 2.64) * s.x + o * out * s.z + Vector3.UP * up * s.y
	var far: Array = [at.call(-1.44, 2.17, 0.0), at.call(1.41, 2.17, 0.0), at.call(0.56, 1.45, 0.44), at.call(-0.59, 1.45, 0.44)]
	var near: Array = [at.call(-1.44, 0.5, 0.0), at.call(1.41, 0.5, 0.0), at.call(0.56, 0.5, 0.44), at.call(-0.59, 0.5, 0.44)]
	_face(k, far[0], far[1], far[2], far[3])
	_face(k, far[3], far[2], near[2], near[3])
	_face(k, near[0], far[0], far[3], near[3])
	_face(k, far[1], near[1], near[2], far[2])


static func _face(k: Kit, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n := (c - a).cross(b - a).normalized()
	k.quad("ramp_ply", a, b, c, d, n if n.y > 0.0 else -n)


## Square pyramid, 6.25 m across, 0.9 m high, with a flat top and, if asked, a rail across it.
static func pyramid(k: Kit, at: Vector3, neon: String, railed: bool) -> void:
	var s := Vector3(1.25, 0.45, 1.25)
	var lo := 2.5 * s.x
	var hi := 1.0 * s.x
	var top := 2.0 * s.y
	var own := func() -> void:
		for i in 4:
			var d := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2)
			var e := Vector3.BACK.rotated(Vector3.UP, i * PI / 2)
			_face(k, at + (d - e) * lo, at + (d + e) * lo, at + (d + e) * hi + Vector3.UP * top, at + (d - e) * hi + Vector3.UP * top)
			k.quad("ramp_steel", at + (d - e) * (lo + 0.004) + Vector3.UP * 0.006, at + (d + e) * (lo + 0.004) + Vector3.UP * 0.006, at + (d + e) * (lo - 0.2) + Vector3.UP * 0.106, at + (d - e) * (lo - 0.2) + Vector3.UP * 0.106, (d + Vector3.UP * 2.0).normalized(), false)
			k.tube(PackedVector3Array([at + (d + e) * lo, at + (d + e) * hi + Vector3.UP * top]), 0.012, "chrome", false, 5)
		_face(k, at + Vector3(-hi, top, -hi), at + Vector3(hi, top, -hi), at + Vector3(hi, top, hi), at + Vector3(-hi, top, hi))
	_shown(k, "pyramid", Transform3D(Basis.from_scale(s), at), own)
	for i in 4:
		var d := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2)
		var e := Vector3.BACK.rotated(Vector3.UP, i * PI / 2)
		k.joins.append({"foot": at + d * lo, "dir": -d})
		k.ribbon(PackedVector3Array([at + (d - e) * hi + Vector3.UP * (top + 0.008), at + (d + e) * hi + Vector3.UP * (top + 0.008)]), 0.025, neon)
	_contact(k, at, Vector3(lo, 0, 0), Vector3(0, 0, lo))
	if railed: # bent ends, bolted to the top
		var h := 0.40
		var line := PackedVector3Array([at + Vector3(0, top + h, 1.13), at + Vector3(0, top + h, -1.13)])
		if k.props != null:
			k.prop("rail", Transform3D(Basis(Vector3.UP, PI / 2), at + Vector3.UP * top), 0.76 - h)
			k.register(line, "rail")
		else:
			k.round_rail(line, at.y + top, neon)


## A quarter on its own frame with a deck, a guard rail and steel coping: 3.8 m wide, 2.7 m high.
static func quarter(k: Kit, foot: Vector3, yaw: float, neon: String) -> void:
	var wide := 2.7 * 1.4
	var f := Kit.fwd(yaw)
	var r := Kit.side(yaw) * wide * 0.5
	var p := Kit.arc_profile(2.7, 2.7)
	p.append(Vector2(4.05, 2.7))
	var own := func() -> void:
		k.ramp(foot, yaw, wide, p, "ramp_ply", "concrete_dark")
		Dress.skin(k, foot, yaw, wide, p)
		var back := foot + f * 3.98 + Vector3.UP * 2.7
		BuildUp.guard(k, back - r * 0.96, back + r * 0.96, neon, false)
	# this prop rides along its own -Z, not +X
	_shown(k, "quarter", Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(1.4, 1, 1)), foot), own)
	var lip := foot + f * 2.7 + Vector3.UP * 2.7
	k.coping(PackedVector3Array([lip - r, lip + r]), PackedVector3Array([f, f]), false, "ledge", neon)
	k._foot_line(foot, f, r, neon)
	k.joins.append({"foot": foot, "dir": f})
	k.transitions.append({"foot": foot, "dir": f, "run": 2.7})
	_contact(k, foot + f * 2.025, f * 2.025, r)


## Somebody's board, left on its wheels or thrown down upside down. No collision.
static func board(k: Kit, name: String, at: Vector3, yaw: float, flipped: bool) -> void:
	var b := Basis(Vector3.UP, yaw) * (Basis(Vector3.BACK, PI) if flipped else Basis.IDENTITY)
	var c := at + Vector3.UP * (0.036 if flipped else 0.082)
	if k.props != null:
		k.prop(name, Transform3D(b, c))
		return
	var half := 0.58 if name == "long" else 0.42
	for i in 6: # kicked nose and tail
		var z0 := lerpf(-half, half, i / 6.0)
		var z1 := lerpf(-half, half, (i + 1) / 6.0)
		var y0 := 0.03 if absf(z0) > half * 0.9 else 0.0
		var y1 := 0.03 if absf(z1) > half * 0.9 else 0.0
		var w := 0.1
		for side: Array in [["wax", 0.006], ["ply_a", -0.006]]:
			var n := b * Vector3.UP * signf(side[1])
			k.quad(side[0], c + b * Vector3(-w, y0 + side[1], z0), c + b * Vector3(w, y0 + side[1], z0), c + b * Vector3(w, y1 + side[1], z1), c + b * Vector3(-w, y1 + side[1], z1), n, false)
	for z: float in [-half * 0.55, half * 0.55]:
		k.tube(PackedVector3Array([c + b * Vector3(-0.09, -0.052, z), c + b * Vector3(0.09, -0.052, z)]), 0.012, "chrome", false, 6)
		for x: float in [-0.09, 0.09]:
			k.tube(PackedVector3Array([c + b * Vector3(x - 0.018, -0.052, z), c + b * Vector3(x + 0.018, -0.052, z)]), 0.028, "ivory", false, 10)
