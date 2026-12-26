class_name CityMassing
extends RefCounted
## The shapes of the skyline. Every district has its own forms and its own way of making a window (signs.gd SHADER_FACE),
## so it can be told apart with every sign switched off:
##   Diamond Plaza   curved glass: sails, shifted discs, paired blades, hanging gardens    curtain wall
##   Neon Row        piled up: pagodas, leaning shop stacks, laced twins, a lantern        shutters, loggias
##   The Cut         waterworks: cooling towers, silos, spillways, a lift gate             slots
##   Razorback Yard  open steel: frames with rooms, furnaces, turned stacks, a gas holder  portholes, works windows
##   Chrome Heights  stepped stone and gilt: ziggurats, obelisks, portals, organ pipes     fins
## Local frame of a building: x along the street, z towards the city, y up from 0.

const SignKit := preload("res://world/signs.gd")
const KINDS: Dictionary = {
	"Diamond Plaza": ["sail", "gardens", "discs", "blades"],
	"Neon Row": ["pagoda", "pile", "twins", "lantern", "cliff"],
	"The Cut": ["cooler", "liftgate", "spillway", "watertower", "silos"],
	"Razorback Yard": ["frame", "gasholder", "furnace", "turned"],
	"Chrome Heights": ["ziggurat", "organ", "obelisk", "portal"],
}
## Tallest each form may be; wide low forms next to thin tall ones make the roof line.
const LIMIT: Dictionary = {"cooler": 58.0, "watertower": 50.0, "spillway": 66.0, "silos": 74.0, "furnace": 80.0, "pagoda": 92.0, "gasholder": 52.0, "liftgate": 88.0, "lantern": 96.0}
const BAY: Array[Vector2] = [Vector2(1.7, 3.9), Vector2(3.0, 3.4), Vector2(4.0, 4.4), Vector2(3.6, 3.6), Vector2(1.5, 4.0)]
## Height of a district's far towers against the others.
const REACH: Dictionary = {"Diamond Plaza": 1.05, "Neon Row": 0.94, "The Cut": 0.68, "Razorback Yard": 0.78, "Chrome Heights": 1.18}
## Colour of the lit air over each district, and how strong it is.
const AIR: Dictionary = {"Diamond Plaza": "3a78c0", "Neon Row": "b0407c", "The Cut": "2a9a78", "Razorback Yard": "c06a2a", "Chrome Heights": "8a78b0"}
const HAZE := 0.22
## Share of rooms lit, on top of what each form asks for: the light of a tower comes out of its windows.
const AWAKE := 1.35
const GLASS := 0
const SHUTTER := 1
const SLOT := 2
const PORT := 3
const FIN := 4

var b: CityBlocks
var rng := RandomNumberGenerator.new() ## its own, so the skyline never reshuffles the street
var x: Transform3D
var backed := false ## nobody can see the rear of what is being raised: leave it plain
var _turn: Dictionary = {}
var raised: Dictionary = {} ## form -> how many stand
var deco := RandomNumberGenerator.new() ## roof plant and stairs roll their own dice, so the forms keep theirs
var roofs := 0 ## how many roofs carry plant
var stairs := 0 ## how many walls carry a fire stair

func _init(blocks: CityBlocks) -> void:
	b = blocks
	rng.seed = 512

## The next form for a district.
func next(zone: String) -> String:
	var list: Array = KINDS[zone]
	var i: int = _turn.get(zone, 0)
	_turn[zone] = i + 1
	return list[i % list.size()]

## centre at ground level, n towards the city, w along the street, d deep, from y0 up to y1.
func raise(kind: String, centre: Vector3, n: Vector3, w: float, d: float, y0: float, y1: float) -> void:
	raised[kind] = int(raised.get(kind, 0)) + 1
	x = Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), Vector3(centre.x, 0, centre.z))
	deco.seed = hash(Vector3i(roundi(centre.x * 4.0), roundi(centre.z * 4.0), roundi(y1)))
	# the horizon reads by direction: low wide waterworks to the west, tall stone to the east
	if y0 < -7.0:
		y1 = y0 + (y1 - y0) * float(REACH.get(b.zone, 1.0))
	call("_" + kind, w, d, y0, minf(y1, y0 + float(LIMIT.get(kind, 500.0))))
	if y0 < -7.0:
		_air(w, d)

# ------------------------------------------------------------------ tools

## The air between here and there: each district's street light hanging at the foot of its far towers, so that
## whatever stands nearer is cut out dark against it. One soft additive sheet a tower, very faint.
func _air(w: float, d: float) -> void:
	var half := w * 1.1
	var z := d * 0.62
	b.kit.add_quad("pool:%s:%.2f" % [AIR.get(b.zone, "4a5a90"), HAZE], x * Vector3(-half, -30.0, z), x * Vector3(half, -30.0, z), x * Vector3(half, 62.0, z), x * Vector3(-half, 62.0, z))

func _face(lang: int, tint: String, lit: float) -> String:
	return "w:%d:%s:%.2f" % [lang, tint, minf(lit * AWAKE, 0.97)]

func _pick(list: Array) -> Variant:
	return list[rng.randi() % list.size()]

## Rectangle with cut corners, turned by yaw.
func _rect(c: Vector2, hx: float, hz: float, y: float, cut := 0.0, yaw := 0.0) -> PackedVector3Array:
	var pts: Array[Vector2] = [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	if cut > 0.0:
		pts = [Vector2(-hx + cut, -hz), Vector2(hx - cut, -hz), Vector2(hx, -hz + cut), Vector2(hx, hz - cut), Vector2(hx - cut, hz), Vector2(-hx + cut, hz), Vector2(-hx, hz - cut), Vector2(-hx, -hz + cut)]
	var out := PackedVector3Array()
	for p in pts:
		p = p.rotated(yaw) + c
		out.append(x * Vector3(p.x, y, p.y))
	return out

func _round(c: Vector2, rx: float, rz: float, y: float, seg := 24) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in seg:
		var a := TAU * i / seg
		out.append(x * Vector3(c.x + cos(a) * rx, y, c.y + sin(a) * rz))
	return out

func _shell(mat: String, rings: Array[PackedVector3Array], cap := true) -> void:
	var bay := Vector2(3.0, 3.6)
	if mat.begins_with("w:"):
		bay = BAY[int(mat.get_slice(":", 1))]
	b.kit.add_shell(mat, rings, bay, cap, float(rng.randi() % 400))

func _slab(mat: String, c: Vector2, hx: float, hz: float, y: float, tall: float, cut := 0.0, yaw := 0.0) -> void:
	var rooms := mat.begins_with("w:")
	if rooms and cut == 0.0 and minf(hx, hz) > 2.0:
		cut = minf(minf(hx, hz) * 0.2, 1.3) # no house has a knife's corner
	_shell(mat, [_rect(c, hx, hz, y, cut, yaw), _rect(c, hx, hz, y + tall, cut, yaw)])
	if rooms and tall > 22.0 and hx > 4.0:
		# ledges break the wall into storeys that catch the light and throw a shadow
		var v := y + deco.randf_range(11.0, 16.0)
		while v < y + tall - 7.0:
			_shell("t:marble:6f6a70", [_rect(c, hx + 0.55, hz + 0.55, v, cut, yaw), _rect(c, hx + 0.55, hz + 0.55, v + 0.55, cut, yaw)])
			v += deco.randf_range(14.0, 21.0)

func _drum(mat: String, c: Vector2, rx: float, rz: float, y: float, tall: float, seg := 24) -> void:
	_shell(mat, [_round(c, rx, rz, y, seg), _round(c, rx, rz, y + tall, seg)])

func _bar(p: Vector3, q: Vector3, thick: float, tone: String, kind := "matte") -> void:
	b._strut(x * p, x * q, thick, Color(tone), kind)

func _wallbar(p: Vector3, q: Vector3, thick: float, wall: String, tone: String) -> void:
	b._strut(x * p, x * q, thick, SignKit.wall(wall, Color(tone)))

## Line of light.
func _line(p: Vector3, q: Vector3, thick: float, tone: String, power: float) -> void:
	b._strut(x * p, x * q, thick, b._lin(Color(tone), power), "glow")

func _loop(ring: PackedVector3Array, thick: float, tone: String, power: float) -> void:
	for i in ring.size():
		b._strut(ring[i], ring[(i + 1) % ring.size()], thick, b._lin(Color(tone), power), "glow")

func _dot(p: Vector3, size: float, tone: String, power: float) -> void:
	b._part("glow", Transform3D(Basis.from_scale(Vector3.ONE * size), x * p), b._lin(Color(tone), power))

## A point on the front edge of a block, left (-1) to right (1).
func x_front(c: Vector2, hx: float, hz: float, y: float, side: float) -> Vector3:
	return Vector3(c.x + side * hx, y, c.y + hz)

func _tree(p: Vector3, size: float) -> void:
	b._card(x * (p + Vector3(0, size * 0.5, 0)), size, rng.randf() * PI, Color("5a9a68"))

## What lives on a flat roof: a rim to stand behind, a lit lift house, ducts, coolers, a tank and a mast.
func _roof(c: Vector2, hx: float, hz: float, y: float, tone := "6a6a72") -> void:
	roofs += 1
	for s: float in [-1.0, 1.0]:
		_slab("t:concrete:" + tone, c + Vector2(0, s * hz), hx + 0.2, 0.25, y, 1.2)
		_slab("t:concrete:" + tone, c + Vector2(s * hx, 0), 0.25, hz, y, 1.2)
	var side := 1.0 if deco.randf() < 0.5 else -1.0
	var house := Vector2(hx * 0.52, hz * 0.55)
	var at := c + Vector2(side * hx * 0.42, -hz * 0.25)
	var tall := deco.randf_range(4.0, 9.0)
	# a penthouse with the lights on: from the ground it is what says "somebody is up there"
	_slab(_face(FIN if deco.randf() < 0.5 else GLASS, "8a8078", 0.95), at, house.x, house.y, y, tall, 0.5)
	_slab("t:plate:3c3a40", at, house.x + 0.4, house.y + 0.4, y + tall, 0.35, 0.5)
	_dot(Vector3(at.x - side * house.x, y + 2.4, at.y + house.y + 0.15), 0.5, "ffd9a0", 2.6)
	# coolers in a row and the duct that feeds them
	var z := c.y + hz * 0.55
	for i in 3:
		var u := c.x - side * hx * (0.72 - i * 0.28)
		b._p(x, u, y + 0.9, z, minf(hx * 0.2, 2.2), 1.5, 1.6, Color("7c8088"), "gloss")
		b._p(x, u, y + 1.75, z, minf(hx * 0.12, 1.3), 0.2, 1.1, Color("23252b"))
	_bar(Vector3(c.x - side * hx * 0.8, y + 0.8, z - 1.4), Vector3(at.x, y + 0.8, z - 1.4), 0.75, "8a8e94", "gloss")
	_bar(Vector3(at.x, y + 0.8, z - 1.4), Vector3(at.x, y + 0.8, at.y + house.y), 0.75, "8a8e94", "gloss")
	if minf(hx, hz) > 2.4:
		_tank(x_front(c, hx, -hz * 0.35, y, -side * 0.45), clampf(minf(hx, hz) * 0.28, 0.9, 2.6))
	# mast with its cross arms and the red lamp aircraft steer by
	var foot := Vector3(at.x, y + tall, at.y)
	var mast := deco.randf_range(5.0, 13.0)
	_bar(foot, foot + Vector3(0, mast, 0), 0.22, "55505a")
	for v: float in [0.55, 0.78]:
		_bar(foot + Vector3(-1.4, mast * v, 0), foot + Vector3(1.4, mast * v, 0), 0.1, "55505a")
	_dot(foot + Vector3(0, mast + 0.3, 0), 0.55, "ff3040", 3.0)

## Iron stair down a wall that faces +z (or -z): landings with rails, flights between them, a lamp on every other one.
func _stair(c: Vector2, z: float, y0: float, y1: float, wide: float, face := 1.0) -> void:
	stairs += 1
	var y := y0 + 3.0
	var side := 1.0
	var i := 0
	var out := z + face * 0.75
	while y < y1 - 3.4:
		_slab("t:sheet:5c5650", Vector2(c.x, out), wide, 0.75, y, 0.16)
		_bar(Vector3(c.x - wide, y + 1.1, out + face * 0.7), Vector3(c.x + wide, y + 1.1, out + face * 0.7), 0.09, "9a7a50")
		for q: float in [-1.0, 0.0, 1.0]:
			_bar(Vector3(c.x + q * wide, y, out + face * 0.7), Vector3(c.x + q * wide, y + 1.1, out + face * 0.7), 0.07, "6a5440")
		_bar(Vector3(c.x - side * wide * 0.75, y + 0.1, out), Vector3(c.x + side * wide * 0.75, y + 3.5, out), 0.3, "4a3e38")
		if i % 2 == 0:
			_dot(Vector3(c.x + side * wide * 0.8, y + 2.6, z + face * 0.2), 0.34, "ffc070", 2.6)
		side = -side
		y += 3.5
		i += 1

# ------------------------------------------------------------------ Diamond Plaza

## A lens in plan, cut off on a slant, swelling at the waist.
func _sail(w: float, d: float, y0: float, y1: float) -> void:
	var mat := _face(GLASS, _pick(["5f7ea6", "46648e", "7d93b0"]), rng.randf_range(0.38, 0.5))
	var lean := 1.0 if rng.randf() < 0.5 else -1.0
	var rings: Array[PackedVector3Array] = []
	var seg := 11
	for l in 9:
		var t := l / 8.0
		var ring := PackedVector3Array()
		for side: float in [1.0, -1.0]:
			for i in seg:
				var s := (i / float(seg)) * 2.0 - 1.0
				var bow := (1.0 - s * s) * d * (0.5 if side > 0.0 else 0.2)
				var px := s * side * w * 0.5 * (0.9 + 0.12 * sin(t * PI))
				var top := lerpf(y1 * 0.66, y1, smoothstep(-1.0, 1.0, px * lean / (w * 0.5)))
				ring.append(x * Vector3(px, lerpf(y0, top, t), bow * side))
		rings.append(ring)
	_shell(mat, rings)
	_loop(rings[8], 0.3, "6fd0ff", 1.2)
	_bar(Vector3(lean * w * 0.3, y1 - 3.0, 0), Vector3(lean * w * 0.3, y1 + 11.0, 0), 0.3, "b8c8e0", "gloss")
	_dot(Vector3(lean * w * 0.3, y1 + 11.4, 0), 0.6, "ff3040", 3.0)
	for e: int in [0, seg]:
		for l in 8:
			b._strut(rings[l][e], rings[l + 1][e], 0.6, SignKit.wall("marble", Color("9fb0c8")))
	# open garden decks bitten out of the bow
	for v: float in [0.34, 0.6]:
		var y := lerpf(y0, y1 * 0.8, v)
		_drum("t:marble:93a5c0", Vector2(0, d * 0.16), w * 0.36, d * 0.42, y, 0.7, 20)
		_drum("t:marble:93a5c0", Vector2(0, d * 0.16), w * 0.34, d * 0.4, y + 5.2, 0.6, 20)
		_drum("c:0a1220", Vector2(0, d * 0.12), w * 0.33, d * 0.36, y + 0.7, 4.6, 20)
		for i in 5:
			_tree(Vector3((i - 2) * w * 0.12, y + 0.7, d * (0.54 - absf(i - 2.0) * 0.05)), 2.6)
		_line(Vector3(-w * 0.26, y + 5.0, d * 0.46), Vector3(w * 0.26, y + 5.0, d * 0.46), 0.25, "dff0ff", 1.6)

## Glass drums slid over one another with open storeys between them.
func _discs(w: float, d: float, y0: float, y1: float) -> void:
	var n := 5 if y1 - y0 > 70.0 else 4
	var y := y0
	var gap := 4.6
	var side := 1.0
	for i in n:
		var tall: float = (y1 - y0 - gap * (n - 1)) * [0.3, 0.17, 0.25, 0.12, 0.16][i] / (1.0 if n == 5 else 0.84)
		var s: float = [0.5, 0.42, 0.46, 0.34, 0.27][i]
		var c := Vector2(side * w * 0.09, side * d * 0.06)
		_drum(_face(GLASS, ["5f7ea6", "88a0bc", "46648e"][i % 3], 0.42), c, w * s, d * s, y, tall, 26)
		for v: float in [y - 0.2, y + tall - 0.2]:
			_drum("t:marble:a4b4cc", c, w * s + 0.9, d * s + 0.9, v, 0.7, 26)
		if i == n - 1:
			_loop(_round(c, w * s + 0.95, d * s + 0.95, y + tall + 0.1, 26), 0.18, "8fdcff", 1.0)
			_roof(c, w * s * 0.6, d * s * 0.6, y + tall + 0.5, "8a94a8")
		y += tall
		if i < n - 1:
			_drum("c:0c1420", c * 0.5, w * 0.2, d * 0.2, y, gap, 14)
			for k in 8:
				var a := TAU * k / 8.0
				_bar(Vector3(cos(a) * w * 0.3, y, sin(a) * d * 0.3), Vector3(cos(a) * w * 0.3, y + gap, sin(a) * d * 0.3), 0.5, "9fb0c8")
				_tree(Vector3(c.x + cos(a + 0.3) * w * s * 0.82, y + 0.5, c.y + sin(a + 0.3) * d * s * 0.82), 2.4)
		y += gap
		side = -side
	_bar(Vector3(0, y - gap, 0), Vector3(0, y + 12.0, 0), 0.4, "b8c8e0", "gloss")

## Two curved slabs back to back, bridges between them, one ring of light hung across the top.
func _blades(w: float, d: float, y0: float, y1: float) -> void:
	for s: float in [-1.0, 1.0]:
		var top := y1 if s > 0.0 else lerpf(y0, y1, 0.8)
		var rings: Array[PackedVector3Array] = []
		for l in 6:
			var t := l / 5.0
			var ring := PackedVector3Array()
			var flare := 1.0 + 0.35 * t * t
			for i in 9:
				var a := lerpf(-1.0, 1.0, i / 8.0)
				ring.append(x * Vector3(s * w * (0.24 * flare + 0.14 * cos(a * 1.3)), lerpf(y0, top, t), a * d * 0.46))
			for i in 9:
				var a := lerpf(1.0, -1.0, i / 8.0)
				ring.append(x * Vector3(s * w * (0.1 * flare + 0.06 * cos(a * 1.3)), lerpf(y0, top, t), a * d * 0.42))
			rings.append(ring)
		_shell(_face(GLASS, "5a78a2" if s > 0.0 else "8ca2be", 0.44), rings)
		_loop(rings[5], 0.25, "8fdcff", 1.1)
	for v: float in [0.3, 0.5, 0.68]:
		var y := lerpf(y0, y1, v)
		_slab(_face(GLASS, "b4c4d8", 0.9), Vector2(0, 0), w * 0.2, 2.2, y, 3.9)
		_slab("t:marble:93a5c0", Vector2(0, 0), w * 0.2, 2.8, y - 0.6, 0.6)
	var halo := PackedVector3Array()
	for i in 32:
		var a := TAU * i / 32.0
		halo.append(x * Vector3(cos(a) * w * 0.46, y1 * 0.93 + sin(a) * w * 0.2, d * 0.1 + sin(a) * d * 0.3))
	_loop(halo, 0.45, "19b5ff", 1.3)

## A slab with every other flat pushed out as a garden: trays at uneven heights, a tree or two on each, planted roof.
func _gardens(w: float, d: float, y0: float, y1: float) -> void:
	var hx := w * 0.4
	var hz := d * 0.26
	var top := lerpf(y0, y1, 0.86)
	_slab(_face(GLASS, "5a6f86", 0.42), Vector2.ZERO, hx, hz, y0, top - y0, 1.6)
	_slab(_face(GLASS, "7d93b0", 0.5), Vector2(-hx * 0.36, 0), hx * 0.5, hz * 0.9, top, y1 - top, 1.2)
	for s: float in [-1.0, 1.0]:
		_wallbar(Vector3(s * hx, y0, hz * 0.2), Vector3(s * hx, top + 3.0, hz * 0.2), 2.2, "marble", "8fa0b6")
	var y := y0 + 7.0
	var i := 0
	while y < top - 5.0:
		for face: float in ([1.0] if backed else [1.0, -1.0]):
			for q in 3:
				if (i * 5 + q * 3) % 4 == 3:
					continue
				var u := (q - 1) * hx * 0.66 + rng.randf_range(-0.7, 0.7)
				var out := rng.randf_range(1.5, 3.2)
				var v := y + ((q * 2 + i) % 3) * 1.3
				var half := hx * rng.randf_range(0.2, 0.3)
				_slab("t:marble:a8b6cc", Vector2(u, face * (hz + out * 0.5)), half, out * 0.5 + 0.2, v, 0.45)
				_slab("t:marble:6c7c94", Vector2(u, face * (hz + out)), half, 0.16, v + 0.45, 0.8)
				_tree(Vector3(u + half * rng.randf_range(-0.6, 0.6), v + 0.6, face * (hz + out * 0.6)), rng.randf_range(2.4, 3.6))
				if (i + q) % 3 == 0:
					_line(Vector3(u - half, v - 0.1, face * (hz + out + 0.1)), Vector3(u + half, v - 0.1, face * (hz + out + 0.1)), 0.16, "dff0ff", 1.3)
		y += rng.randf_range(5.6, 7.4)
		i += 1
	# roof: a grove, a pergola, the lift house
	for q in 5:
		_tree(Vector3(hx * (0.2 + q * 0.18), top + 0.2, rng.randf_range(-0.5, 0.5) * hz), 4.2)
	_slab("t:marble:a8b6cc", Vector2(hx * 0.5, 0), hx * 0.48, hz * 0.96, top + 5.4, 0.35)
	for s: Vector2 in [Vector2(0.08, -0.8), Vector2(0.92, -0.8), Vector2(0.92, 0.8), Vector2(0.08, 0.8)]:
		_bar(Vector3(hx * s.x, top, hz * s.y), Vector3(hx * s.x, top + 5.4, hz * s.y), 0.4, "9fb0c8")
	_roof(Vector2(-hx * 0.36, 0), hx * 0.46, hz * 0.8, y1, "8a94a8")

# ------------------------------------------------------------------ Neon Row

## Roof with swept corners. hx, hz: the wall it covers.
func _eave(c: Vector2, hx: float, hz: float, y: float, out: float, rise: float, tile: String) -> void:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	var steps: Array[float] = [-1.0, -0.72, 0.0, 0.72]
	for side in 4:
		for s in steps:
			var p := Vector2(s, -1.0).rotated(side * PI * 0.5)
			var lift := 1.7 if absf(s) == 1.0 else (0.35 if absf(s) > 0.5 else 0.0)
			low.append(x * Vector3(c.x + p.x * (hx + out), y + lift, c.y + p.y * (hz + out)))
			high.append(x * Vector3(c.x + p.x * hx * 0.72, y + rise, c.y + p.y * hz * 0.72))
	_shell("t:tile:" + tile, [low, high] as Array[PackedVector3Array])
	_loop(low, 0.1, "ff6a30", 0.7)
	for i in 4:
		_dot(x.affine_inverse() * low[i * 4] + Vector3(0, -0.9, 0), 0.8, "ff3a2a", 2.2)

func _pagoda(w: float, d: float, y0: float, y1: float) -> void:
	var n := clampi(int((y1 - y0) / 13.0), 4, 7)
	var y := y0
	for i in n:
		var t := i / float(n - 1)
		var k := lerpf(0.42, 0.2, t)
		var tall := (y1 - y0) / n * (1.25 - 0.5 * t)
		_slab(_face(SHUTTER, ["8a4030", "7a5a34", "8a3a2c"][i % 3], 0.5), Vector2.ZERO, w * k, d * k, y, tall, w * 0.05)
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_wallbar(Vector3(s.x * w * k, y, s.y * d * k), Vector3(s.x * w * k, y + tall, s.y * d * k), 0.7, "tile", "a02a22")
		# gallery under the roof
		_slab("c:1c100e", Vector2.ZERO, w * k + 1.2, d * k + 1.2, y + tall - 4.0, 0.35)
		_line(Vector3(-w * k - 1.2, y + tall - 3.0, d * k + 1.2), Vector3(w * k + 1.2, y + tall - 3.0, d * k + 1.2), 0.14, "ffb84a", 1.2)
		_eave(Vector2.ZERO, w * k, d * k, y + tall, 3.6 - t * 1.2, 2.8, ["2a7a62", "1f6a58"][i % 2])
		y += tall + 1.0
	_bar(Vector3(0, y, 0), Vector3(0, y + 11.0, 0), 0.5, "c8963c", "gloss")
	for i in 3:
		_dot(Vector3(0, y + 3.0 + i * 3.0, 0), 1.5 - i * 0.35, "ffb020", 2.0)

## Buildings dropped on buildings: nothing lines up.
func _pile(w: float, d: float, y0: float, y1: float) -> void:
	var y := y0
	var i := 0
	var tints: Array = ["8a4030", "2f6a5c", "8a6a3a", "6a3a4a", "7a4a34", "35505e"]
	while y < y1:
		var t := (y - y0) / (y1 - y0)
		var parts := 2 if t < 0.65 else 1
		var tall := rng.randf_range(8.0, 17.0)
		var most := 0.0
		for p in parts:
			var hx := w * rng.randf_range(0.2, 0.3) * (1.25 if parts == 1 else 1.0)
			var hz := d * rng.randf_range(0.26, 0.42)
			var c := Vector2((p - (parts - 1) * 0.5) * w * 0.44 + rng.randf_range(-0.06, 0.06) * w, rng.randf_range(-0.08, 0.1) * d)
			var h := tall * rng.randf_range(0.75, 1.2)
			most = maxf(most, h)
			var yaw := rng.randf_range(-0.12, 0.12)
			_slab(_face(SHUTTER, tints[(i + p * 2) % 6], rng.randf_range(0.35, 0.62)), c, hx, hz, y - 0.4, h + 0.4, 0.0, yaw)
			_slab("t:damaged:7a6a5a", c, hx + 0.5, hz + 0.5, y + h, 0.5, 0.0, yaw)
			match (i + p) % 4:
				0:
					_eave(c, hx, hz, y + h + 0.4, 1.8, 3.0, _pick(["2a7a62", "8a2a22", "2a5a6a"]))
				1:
					# a room on brackets, hanging out over the street
					var v := y + h * 0.4
					_slab(_face(SHUTTER, tints[(i + 3) % 6], 0.95), c + Vector2(hx * 0.3, hz + 1.2), 2.8, 1.8, v, 3.4)
					_slab("t:tile:8a2a22", c + Vector2(hx * 0.3, hz + 1.4), 3.3, 2.3, v + 3.4, 0.35)
					for s: float in [-2.0, 2.0]:
						_bar(Vector3(c.x + hx * 0.3 + s, v, c.y + hz + 2.6), Vector3(c.x + hx * 0.3 + s, v - 3.0, c.y + hz), 0.3, "2a1a16")
				2:
					_tank(Vector3(c.x - hx * 0.3, y + h + 0.5, c.y + hz * 0.3), 2.1)
				3:
					# washing between two poles
					var z := c.y + hz * 0.8
					for s: float in [-0.8, 0.8]:
						_bar(Vector3(c.x + s * hx, y + h, z), Vector3(c.x + s * hx, y + h + 3.4, z), 0.16, "1c1a1c")
					for q in 7:
						b._p(x, c.x + (q - 3) * hx * 0.22, y + h + 2.4, z, hx * 0.17, 1.6, 0.06, Color(_pick(["d8c8a8", "a02a3a", "2a6a8a", "e0a040"])))
			_line(Vector3(c.x - hx, y + 0.3, c.y + hz + 0.2), Vector3(c.x + hx, y + 0.3, c.y + hz + 0.2), 0.16, _pick(["ff4a30", "ff8a30", "ff2e88"]), 1.4)
		# stairs up the outside
		_stair(Vector2(-w * 0.28 if i % 2 == 0 else w * 0.26, 0), d * 0.4, y, y + most, 1.7)
		y += most * 0.92
		i += 1
	_roof(Vector2.ZERO, w * 0.22, d * 0.24, y + 0.5, "6a5a52")
	for k in 4:
		_bar(Vector3((k - 1.5) * w * 0.12, y - 2.0, 0), Vector3((k - 1.5) * w * 0.12, y + 4.0 + (k * 7 % 5) * 1.6, 0), 0.16, "3a3038")

## Two thin tenements with covered bridges and lanterns between.
func _twins(w: float, d: float, y0: float, y1: float) -> void:
	for s: float in [-1.0, 1.0]:
		var top := y1 if s < 0.0 else lerpf(y0, y1, 0.78)
		var c := Vector2(s * w * 0.31, s * d * 0.08)
		_slab(_face(SHUTTER, "7a3c2e" if s < 0.0 else "2f6458", 0.5), c, w * 0.16, d * 0.36, y0, top - y0)
		var y := y0 + 16.0
		while y < top - 6.0:
			_slab("t:tile:%s" % ("1f6a58" if s < 0.0 else "8a2a22"), c, w * 0.16 + 1.5, d * 0.36 + 1.5, y, 0.5)
			y += rng.randf_range(9.0, 16.0)
		_eave(c, w * 0.16, d * 0.36, top, 2.4, 4.0, "2a7a62" if s < 0.0 else "8a2a22")
	var y := y0 + 22.0
	var i := 0
	while y < lerpf(y0, y1, 0.74):
		_slab(_face(SHUTTER, "8a6a3a", 0.9), Vector2(0, (i % 3 - 1) * d * 0.16), w * 0.17, 1.9, y, 3.4)
		_slab("t:tile:2a7a62", Vector2(0, (i % 3 - 1) * d * 0.16), w * 0.17, 2.7, y + 3.4, 0.5)
		for q in 5:
			_dot(Vector3((q - 2) * w * 0.06, y - 1.2 - absf(q - 2.0) * -0.3, (i % 3 - 1) * d * 0.16 + 2.2), 0.7, "ff3a2a", 2.0)
		y += rng.randf_range(10.0, 15.0)
		i += 1

## A street wall of tenements packed shoulder to shoulder: every one its own width, height, colour and age.
func _cliff(w: float, d: float, y0: float, y1: float) -> void:
	var tints: Array = ["7a3c2e", "2f5e54", "7a5e34", "5c3444", "6e4232", "35505e", "6a5a4a"]
	var words: Array = ["HOTEL", "NOODLE", "LUCKY 8", "SAUNA", "KARAOKE", "JADE", "PAWN", "DENTIST", "TACOS", "MAHJONG"]
	var u := -w * 0.5
	var i := rng.randi() % 7
	while u < w * 0.5 - 2.0:
		var bw := minf(rng.randf_range(4.6, 8.8), w * 0.5 - u)
		if w * 0.5 - u - bw < 3.0:
			bw = w * 0.5 - u
		var top := lerpf(y0, y1, [1.0, 0.62, 0.84, 0.55, 0.93, 0.7, 0.78][i % 7] * rng.randf_range(0.92, 1.0))
		# every third house stands well back, and the tall ones step in half way up with a terrace on the step
		var hz := d * (rng.randf_range(0.44, 0.49) if i % 3 != 1 else rng.randf_range(0.27, 0.32))
		var c := Vector2(u + bw * 0.5, rng.randf_range(-0.03, 0.03) * d)
		var hx := bw * 0.5 - 0.06 - (0.45 if i % 4 == 2 else 0.0)
		var lit: float = [0.42, 0.12, 0.3, 0.2, 0.36, 0.08, 0.26][i % 7]
		if top - y0 > 34.0 and i % 2 == 0:
			var step := lerpf(y0, top, rng.randf_range(0.5, 0.66))
			_slab(_face(SHUTTER, tints[i % 7], lit), c, hx, hz, y0, step - y0)
			_slab("t:damaged:7a6a5a", c, hx + 0.3, hz + 0.3, step, 0.5)
			_bar(x_front(c, hx, hz, step + 1.5, -1.0), x_front(c, hx, hz, step + 1.5, 1.0), 0.09, "a87c34")
			for q in 3:
				_tree(Vector3(c.x + (q - 1) * hx * 0.6, step + 0.4, c.y + hz * 0.86), 1.7)
			hz *= 0.72
			hx *= 0.9
			_slab(_face(SHUTTER, tints[(i + 4) % 7], lit * 0.7), c, hx, hz, step, top - step)
		else:
			_slab(_face(SHUTTER, tints[i % 7], lit), c, hx, hz, y0, top - y0)
		_slab("t:damaged:7a6a5a", c, hx + 0.25, hz + 0.25, top, 0.6)
		# corner pipes and a drain
		for q: float in [-1.0, 1.0]:
			_wallbar(Vector3(c.x + q * (hx - 0.3), y0, c.y + hz + 0.16), Vector3(c.x + q * (hx - 0.3), top - 1.0, c.y + hz + 0.16), 0.22, "plate", ["5a4a3a", "3f5a56"][i % 2])
		for face: float in ([1.0] if backed else [1.0, -1.0]):
			var z := c.y + face * hz
			var y := y0 + rng.randf_range(2.0, 6.0)
			while y < top - 4.5:
				match rng.randi() % 7:
					0, 1:
						# a room somebody added
						var rx := rng.randf_range(0.28, 0.42) * bw
						var ru := c.x + rng.randf_range(-0.3, 0.3) * (bw - rx * 2.0)
						_slab(_face(SHUTTER, tints[(i + 3) % 7], 0.8), Vector2(ru, z + face * 0.8), rx, 0.9, y, 3.1)
						_slab("t:sheet:6a6258", Vector2(ru, z + face * 0.95), rx + 0.2, 1.1, y + 3.1, 0.14)
					2, 3:
						# gallery with a rail and plants
						_slab("t:concrete:5a5450", Vector2(c.x, z + face * 0.6), hx - 0.2, 0.65, y, 0.16)
						_bar(Vector3(c.x - hx + 0.3, y + 1.05, z + face * 1.2), Vector3(c.x + hx - 0.3, y + 1.05, z + face * 1.2), 0.07, "a87c34")
						for q in 5:
							_bar(Vector3(c.x + (q - 2) * hx * 0.44, y, z + face * 1.2), Vector3(c.x + (q - 2) * hx * 0.44, y + 1.05, z + face * 1.2), 0.05, "4a2a20")
						_tree(Vector3(c.x + hx * 0.5, y + 0.1, z + face * 0.8), 1.3)
					4:
						_slab("t:tile:%s" % _pick(["2a7a62", "8a2a22", "2a5a6a"]), Vector2(c.x, z + face * 0.6), hx, 0.75, y, 0.3)
						_line(Vector3(c.x - hx, y - 0.08, z + face * 1.3), Vector3(c.x + hx, y - 0.08, z + face * 1.3), 0.08, _pick(["ff4a30", "ff8a30", "ff2e88"]), 1.2)
					5:
						var frame := x * Transform3D(Basis(Vector3.UP, 0.0 if face > 0.0 else PI), Vector3(c.x - hx * 0.6, y + 2.0, z))
						var keep := b.signs.kit
						b.signs.kit = b.kit
						b.signs.blade(frame, words[rng.randi() % words.size()], _pick(["neon_red", "neon_magenta", "neon_amber", "neon_teal"]), 0.85)
						b.signs.kit = keep
					_:
						for q in 3:
							b._p(x, c.x + (q - 1) * hx * 0.55, y + 0.5, z + face * 0.3, 0.8, 0.55, 0.5, Color("5a5e60"))
				y += rng.randf_range(3.6, 6.8)
		if i % 3 == 1 and not backed:
			_stair(Vector2(c.x, 0), c.y + hz, y0, top, minf(hx - 0.3, 1.8))
		# a rim round every roof, a chimney and a vent on it
		_slab("t:concrete:5a5248", c + Vector2(0, hz), hx + 0.2, 0.2, top + 0.6, 0.7)
		b._p(x, c.x - hx * 0.55, top + 1.5, c.y - hz * 0.4, 0.8, 1.9, 0.8, Color("6a4438"))
		_bar(Vector3(c.x + hx * 0.55, top + 0.6, c.y - hz * 0.2), Vector3(c.x + hx * 0.55, top + 2.8, c.y - hz * 0.2), 0.4, "8a8e94", "gloss")
		match i % 4:
			0:
				_eave(c, hx, hz, top + 0.5, 1.2, 2.6, "2a7a62")
			1:
				_tank(Vector3(c.x, top + 0.5, c.y), minf(hx * 0.6, 1.9))
			2:
				_slab(_face(SHUTTER, tints[(i + 2) % 7], 0.9), c + Vector2(hx * 0.2, 0), hx * 0.55, hz * 0.6, top + 0.6, 3.4)
			3:
				_bar(Vector3(c.x, top, c.y), Vector3(c.x, top + 7.0, c.y), 0.16, "3a3038")
				_dot(Vector3(c.x, top + 7.1, c.y), 0.4, "ff3040", 3.0)
		u += bw
		i += 1

## A paper lantern the size of a hotel: ribbed bellies between tiled collars, on a street block, lit from inside.
func _lantern(w: float, d: float, y0: float, y1: float) -> void:
	var r := minf(w, d) * 0.42
	var foot := lerpf(y0, y1, 0.34)
	_slab(_face(SHUTTER, "7a3c2e", 0.4), Vector2(-w * 0.06, 0), w * 0.42, d * 0.36, y0, foot - y0 - 3.0, 1.0)
	_slab(_face(SHUTTER, "2f5e54", 0.35), Vector2(w * 0.24, d * 0.06), w * 0.2, d * 0.4, y0, (foot - y0) * 0.6)
	_eave(Vector2(-w * 0.06, 0), w * 0.42, d * 0.36, foot - 3.0, 2.2, 3.0, "2a5a6a")
	var y := foot
	for i in 3:
		var tall: float = (y1 - foot) * [0.42, 0.33, 0.25][i] - 2.6
		var k: float = [1.0, 0.78, 0.55][i]
		var rings: Array[PackedVector3Array] = []
		for l in 9:
			var t := l / 8.0
			rings.append(_round(Vector2.ZERO, r * k * (0.58 + 0.42 * sin(t * PI)), r * k * (0.58 + 0.42 * sin(t * PI)), y + tall * t, 20))
		_shell(_face(SHUTTER, ["9a3024", "a8502a", "8a2a3a"][i], 0.66), rings)
		for q in 20: # bamboo ribs
			if q % 2 == 0:
				for l in 8:
					b._strut(rings[l][q], rings[l + 1][q], 0.4, SignKit.wall("tile", Color("3a1812")))
		for l: int in [2, 6]:
			_loop(rings[l], 0.14, "ff7a30", 1.0)
		_drum("t:tile:2a7a62", Vector2.ZERO, r * k * 0.72, r * k * 0.72, y + tall, 0.7, 20)
		_drum("c:1c100e", Vector2.ZERO, r * k * 0.46, r * k * 0.46, y + tall + 0.7, 1.9, 14)
		y += tall + 2.6
	_bar(Vector3(0, y, 0), Vector3(0, y + 9.0, 0), 0.5, "c8963c", "gloss")
	_dot(Vector3(0, y + 9.4, 0), 1.3, "ffb020", 2.2)

func _tank(p: Vector3, r: float) -> void:
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_bar(p + Vector3(s.x * r * 0.7, 0, s.y * r * 0.7), p + Vector3(s.x * r * 0.6, 3.0, s.y * r * 0.6), 0.22, "2a2224")
	_drum("t:rust:7a4a34", Vector2(p.x, p.z), r, r, p.y + 3.0, r * 1.5, 12)
	_shell("t:rust:5a3a2c", [_round(Vector2(p.x, p.z), r + 0.2, r + 0.2, p.y + 3.0 + r * 1.5, 12), _round(Vector2(p.x, p.z), 0.1, 0.1, p.y + 3.8 + r * 1.9, 12)])

# ------------------------------------------------------------------ The Cut

## Hyperbolic cooling tower on splayed legs, lit from inside its throat.
func _cooler(w: float, d: float, y0: float, y1: float) -> void:
	var r := minf(w, d) * 0.5
	var foot := y0 + 6.0
	var rings: Array[PackedVector3Array] = []
	for l in 11:
		var t := l / 10.0
		rings.append(_round(Vector2.ZERO, r * _waist(t), r * _waist(t), lerpf(foot, y1, t), 30))
	_shell("t:ribbed:7c8780", rings, false)
	# the inside of the mouth
	var mouth: Array[PackedVector3Array] = [_round(Vector2.ZERO, r * _waist(0.86) - 0.5, r * _waist(0.86) - 0.5, y1 - 5.0, 30), _round(Vector2.ZERO, r * _waist(1.0) - 0.4, r * _waist(1.0) - 0.4, y1 - 0.1, 30)]
	b.kit.add_shell("g:2effd0:0.55", mouth, Vector2(3, 3), true)
	for i in 15:
		var a := TAU * i / 15.0
		var c := TAU * (i + 0.5) / 15.0
		var e := TAU * (i + 1) / 15.0
		var k := r * _waist(0.0)
		_wallbar(Vector3(cos(c) * k * 1.06, y0, sin(c) * k * 1.06), Vector3(cos(a) * k, foot + 0.3, sin(a) * k), 0.7, "concrete", "7c8780")
		_wallbar(Vector3(cos(c) * k * 1.06, y0, sin(c) * k * 1.06), Vector3(cos(e) * k, foot + 0.3, sin(e) * k), 0.7, "concrete", "7c8780")
	for t: float in [0.0, 0.5, 1.0]:
		var k := r * _waist(t) + 0.5
		var y := lerpf(foot, y1, t)
		_drum("t:concrete:59645d", Vector2.ZERO, k, k, y - 0.5, 0.7, 30)
		if t == 1.0:
			_loop(_round(Vector2.ZERO, k + 0.1, k + 0.1, y - 0.2, 30), 0.14, "2effd0", 0.7)
	# the service ladder in its cage, up one side, and a gallery half way
	for q in 14:
		var p := lerpf(foot, y1 - 4.0, q / 14.0)
		var p2 := lerpf(foot, y1 - 4.0, (q + 1) / 14.0)
		_bar(Vector3(0, p, r * _waist(q / 15.0) + 0.4), Vector3(0, p2, r * _waist((q + 1) / 15.0) + 0.4), 0.55, "aab0a6")
		if q % 3 == 0:
			_dot(Vector3(0.9, p, r * _waist(q / 15.0) + 0.6), 0.4, "ffe0a0", 2.4)
	_drum("t:sheet:3c4843", Vector2.ZERO, r * _waist(0.3) + 1.3, r * _waist(0.3) + 1.3, lerpf(foot, y1, 0.3), 0.3, 30)
	_loop(_round(Vector2.ZERO, r * _waist(0.3) + 1.3, r * _waist(0.3) + 1.3, lerpf(foot, y1, 0.3) + 1.2, 30), 0.1, "ffc070", 0.5)
	for i in 4:
		var a := PI * 0.25 + PI * 0.5 * i
		_dot(Vector3(cos(a) * r * _waist(0.75), lerpf(foot, y1, 0.75), sin(a) * r * _waist(0.75)), 0.45, "ff3040", 3.0)

func _waist(t: float) -> float:
	return 0.62 * sqrt(1.0 + pow((t - 0.76) / 0.6, 2.0))

## A cluster of grain-blind concrete drums, a head house across the top, a conveyor coming up to it.
func _silos(w: float, d: float, y0: float, y1: float) -> void:
	var r := w * 0.135
	var tops: Array[float] = [0.7, 0.7, 0.84, 0.58]
	for i in 4:
		for row in 2:
			var c := Vector2((i - 1.5) * r * 2.02, (row - 0.5) * r * 2.02)
			var top := lerpf(y0, y1, tops[(i + row * 2) % 4])
			_drum("t:%s:%s" % [["concrete", "ribbed"][(i + row) % 2], ["88938a", "727d76", "9aa08f"][(i * 2 + row) % 3]], c, r, r, y0, top - y0, 18)
			_shell("t:plate:5f6d66", [_round(c, r + 0.15, r + 0.15, top, 18), _round(c, r * 0.3, r * 0.3, top + r * 0.45, 18)])
			for v in 3:
				_drum("t:plate:4a5650", c, r + 0.14, r + 0.14, lerpf(y0, top, 0.3 + v * 0.27), 0.5, 18)
			if row == 1:
				_line(Vector3(c.x, y0 + 8.0, c.y + r + 0.1), Vector3(c.x, y0 + 8.0 + (top - y0) * (0.25 + 0.2 * (i % 3)), c.y + r + 0.1), 0.35, "2effd0", 1.3)
	var hy := lerpf(y0, y1, 0.86)
	_slab(_face(SLOT, "7a857e", 0.7), Vector2(-r * 1.0, 0), r * 2.3, r * 1.1, hy, y1 - hy)
	for s: float in [-1.0, 1.0]:
		for q: float in [-1.0, 1.0]:
			_bar(Vector3(-r + s * r * 2.0, hy - 14.0, q * r), Vector3(-r + s * r * 2.0, hy, q * r), 0.7, "46524c")
	_slab("t:plate:4a5650", Vector2(-r, 0), r * 2.5, r * 1.3, y1, 0.6)
	_roof(Vector2(-r, 0), r * 2.2, r * 1.1, y1 + 0.6, "59645d")
	# conveyor
	var foot := Vector3(w * 0.62, y0 + 4.0, d * 0.42)
	var head := Vector3(r * 1.2, hy + 3.0, r * 0.4)
	_truss(foot, head, 3.4, "5a6a62", "8dffc4")

## Covered lattice bridge between two points.
func _truss(p: Vector3, q: Vector3, deep: float, tone: String, lamp: String) -> void:
	var n := maxi(3, int(p.distance_to(q) / (deep * 1.4)))
	var up := Vector3(0, deep, 0)
	for k: Vector3 in [Vector3.ZERO, up]:
		_bar(p + k, q + k, 0.45, tone)
	for i in n:
		var a := p.lerp(q, i / float(n))
		var c := p.lerp(q, (i + 1) / float(n))
		_bar(a, a + up, 0.24, tone)
		_bar(a if i % 2 == 0 else a + up, c + up if i % 2 == 0 else c, 0.24, tone)
		_dot(a + up * 0.8, 0.45, lamp, 1.8)
	_bar(p + up * 0.45 + Vector3(0, 0, -0.5), q + up * 0.45 + Vector3(0, 0, -0.5), deep * 0.72, "39443e")

## A dam: buttresses on a leaning face, water coming down between them, control rooms along the top.
func _spillway(w: float, d: float, y0: float, y1: float) -> void:
	var crest := lerpf(y0, y1, 0.66)
	var hx := w * 0.52
	var back := -d * 0.4
	var lower := PackedVector3Array([x * Vector3(-hx, y0, back), x * Vector3(hx, y0, back), x * Vector3(hx, y0, d * 0.5), x * Vector3(-hx, y0, d * 0.5)])
	var upper := PackedVector3Array([x * Vector3(-hx, crest, back), x * Vector3(hx, crest, back), x * Vector3(hx, crest, -d * 0.08), x * Vector3(-hx, crest, -d * 0.08)])
	_shell("t:concrete:6d7871", [lower, upper] as Array[PackedVector3Array])
	var n := 5
	for i in n + 1:
		var u := (i / float(n) - 0.5) * hx * 2.0
		_wallbar(Vector3(u, y0, d * 0.62), Vector3(u, crest + 3.0, -d * 0.02), 1.6, "ribbed", "8a958d")
		_wallbar(Vector3(u, crest - 1.0, -d * 0.04), Vector3(u, crest + 9.0, -d * 0.04), 1.5, "ribbed", "8a958d")
		_dot(Vector3(u, crest + 9.6, -d * 0.04), 0.9, "8dffc4", 2.2)
	for i in n:
		var u := ((i + 0.5) / n - 0.5) * hx * 2.0
		var half := hx / n - 1.1
		if i % 2 == 0:
			var lip := Vector3(u, crest, -d * 0.08 + 0.4)
			var foot := Vector3(u, y0, d * 0.5 + 0.4)
			b.kit.add_quad("fall:2fd0b4:0.70", x * (foot + Vector3(-half, 0, 0)), x * (foot + Vector3(half, 0, 0)), x * (lip + Vector3(half, 0, 0)), x * (lip + Vector3(-half, 0, 0)))
			_line(lip + Vector3(-half, 0.3, 0), lip + Vector3(half, 0.3, 0), 0.25, "8dffe0", 1.6)
		else:
			# shut gate with its wheel house
			_slab("t:plate:3f7a6c", Vector2(u, -d * 0.04), half, 0.9, crest - 9.0, 9.0)
			_slab("hazard", Vector2(u, -d * 0.02), half, 0.8, crest - 9.4, 0.5)
	_slab("t:concrete:59645d", Vector2(0, -d * 0.12), hx + 1.0, d * 0.13, crest + 9.0, 1.0)
	_slab(_face(SLOT, "7a857e", 0.75), Vector2(-w * 0.12, -d * 0.2), w * 0.3, d * 0.16, crest + 10.0, (y1 - crest) * 0.45)
	_slab(_face(SLOT, "6a756e", 0.6), Vector2(-w * 0.26, -d * 0.2), w * 0.12, d * 0.13, crest + 10.0, y1 - crest - 10.0)
	_line(Vector3(-hx, crest + 9.5, d * 0.02), Vector3(hx, crest + 9.5, d * 0.02), 0.18, "2effd0", 0.9)
	_roof(Vector2(-w * 0.12, -d * 0.2), w * 0.28, d * 0.15, crest + 10.0 + (y1 - crest) * 0.45, "59645d")

## A lift gate: two shafts with the wheel house across their heads and tonnes of steel hanging between them.
func _liftgate(w: float, d: float, y0: float, y1: float) -> void:
	var hx := w * 0.5
	var leg := w * 0.13
	var house := lerpf(y0, y1, 0.82)
	for s: float in [-1.0, 1.0]:
		var c := Vector2(s * (hx - leg), 0)
		_slab(_face(SLOT, "78847c", 0.5), c, leg, d * 0.24, y0, house - y0, leg * 0.3)
		for q: float in [-1.0, 1.0]:
			_wallbar(Vector3(c.x + q * leg * 0.7, y0, d * 0.25), Vector3(c.x + q * leg * 0.7, house, d * 0.25), 1.3, "ribbed", "8a958d")
		_line(Vector3(s * (hx - leg * 2.0 - 0.4), y0 + 6.0, d * 0.2), Vector3(s * (hx - leg * 2.0 - 0.4), house - 4.0, d * 0.2), 0.3, "2effd0", 1.3)
		# buttress at the foot, stairs zigzagging up the outside
		_shell("t:concrete:6d7871", [_rect(c, leg * 1.5, d * 0.46, y0), _rect(c, leg * 1.05, d * 0.27, lerpf(y0, y1, 0.3))] as Array[PackedVector3Array])
		var y := lerpf(y0, y1, 0.32)
		var side := 1.0
		while y < house - 5.0:
			_bar(Vector3(c.x - side * leg * 0.8, y, d * 0.31), Vector3(c.x + side * leg * 0.8, y + 5.0, d * 0.31), 0.5, "39443e")
			_bar(Vector3(c.x - leg, y + 5.0, d * 0.31), Vector3(c.x + leg, y + 5.0, d * 0.31), 0.35, "4a5a52")
			side = -side
			y += 5.0
	_slab(_face(SLOT, "8a958d", 0.8), Vector2.ZERO, hx + 1.5, d * 0.3, house, (y1 - house) * 0.7, 1.0)
	_slab("t:plate:3c4843", Vector2.ZERO, hx + 2.4, d * 0.34, house - 0.7, 0.8)
	_roof(Vector2.ZERO, hx + 1.0, d * 0.27, house + (y1 - house) * 0.7, "59645d")
	for i in 3: # sheaves on the roof
		var u := (i - 1) * hx * 0.62
		b.kit.add_cyl("t:plate:5f7a70", x * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(u, lerpf(house, y1, 0.86), 1.2)), 3.0, 3.0, 2.4, 16)
	# the gate, half way up, ribbed and striped, dripping light on its lower lip
	var low := lerpf(y0, y1, 0.36)
	var inner := hx - leg * 2.0 - 0.8
	_slab("t:plate:3f7a6c", Vector2.ZERO, inner, 1.0, low, (house - low) * 0.46)
	for i in 5:
		_slab("t:plate:2e5a50", Vector2(0, 1.2), inner, 0.4, low + 1.5 + i * (house - low) * 0.1, 0.9)
	_slab("hazard", Vector2(0, 0.3), inner, 1.2, low - 0.8, 1.0)
	for s: float in [-0.7, 0.7]:
		_bar(Vector3(inner * s, lerpf(low, house, 0.46), 0), Vector3(inner * s, house, 0), 0.35, "1c2422")
	for i in 5:
		_dot(Vector3((i - 2) * inner * 0.45, low - 1.4, 1.4), 0.7, "bfffe0", 2.4)

## A bulb on stilts.
func _watertower(w: float, d: float, y0: float, y1: float) -> void:
	var r := minf(w, d) * 0.44
	var belly := lerpf(y0, y1, 0.62)
	var profile: Array = [[0.22, 0.52], [0.7, 0.58], [1.0, 0.66], [1.0, 0.8], [0.82, 0.88], [0.28, 0.97], [0.05, 1.0]]
	var rings: Array[PackedVector3Array] = []
	for p: Array in profile:
		rings.append(_round(Vector2.ZERO, r * float(p[0]), r * float(p[0]), lerpf(y0, y1, p[1]), 24))
	_shell("t:plate:7c9288", rings)
	_drum(_face(SLOT, "56625c", 0.9), Vector2.ZERO, r + 0.5, r + 0.5, lerpf(y0, y1, 0.69), 4.4, 24)
	for v: float in [0.685, 0.79]:
		_drum("t:plate:3c4843", Vector2.ZERO, r + 1.5, r + 1.5, lerpf(y0, y1, v), 0.4, 24)
		_loop(_round(Vector2.ZERO, r + 1.5, r + 1.5, lerpf(y0, y1, v) + 1.0, 24), 0.1, "8dffc4", 0.8)
	_drum("t:ribbed:6c756f", Vector2.ZERO, r * 0.2, r * 0.2, y0, belly - y0, 14)
	for i in 8:
		var a := TAU * i / 8.0
		var e := TAU * (i + 1) / 8.0
		var foot := Vector3(cos(a) * r * 1.12, y0, sin(a) * r * 1.12)
		var head := Vector3(cos(a) * r * 0.93, belly, sin(a) * r * 0.93)
		_wallbar(foot, head, 0.7, "plate", "5f7a70")
		for v: float in [0.35, 0.7]:
			_bar(foot.lerp(head, v), Vector3(cos(e) * r * 1.12, y0, sin(e) * r * 1.12).lerp(Vector3(cos(e) * r * 0.93, belly, sin(e) * r * 0.93), v), 0.3, "4a5a52")
			_bar(foot.lerp(head, v), Vector3(cos(e) * r * 1.12, y0, sin(e) * r * 1.12).lerp(Vector3(cos(e) * r * 0.93, belly, sin(e) * r * 0.93), v - 0.35), 0.14, "4a5a52")
	_dot(Vector3(0, y1 + 1.0, 0), 1.0, "ff3040", 3.0)

# ------------------------------------------------------------------ Razorback Yard

const STEEL := "7a4228"

## Open steel frame, half of it empty: rooms, tanks and nothing at all.
func _frame(w: float, d: float, y0: float, y1: float) -> void:
	var nx := maxi(3, roundi(w / 7.5))
	var nz := 2
	var bw := w * 0.92 / nx
	var bd := d * 0.8 / nz
	var floors := int((y1 - y0) / 8.0)
	var lift := (y1 - y0) / floors
	for i in nx + 1:
		for j in nz + 1:
			var p := Vector3((i - nx * 0.5) * bw, 0, (j - nz * 0.5) * bd)
			# columns stop at different heights
			var top := y1 - lift * float((i * 5 + j * 3) % 3)
			_wallbar(p + Vector3(0, y0, 0), p + Vector3(0, top + 1.5, 0), 0.7, "rust", STEEL)
	for l in floors:
		var y := y0 + l * lift
		for j in nz + 1:
			_wallbar(Vector3(-nx * 0.5 * bw, y, (j - nz * 0.5) * bd), Vector3(nx * 0.5 * bw, y, (j - nz * 0.5) * bd), 0.5, "rust", STEEL)
		for i in nx + 1:
			_wallbar(Vector3((i - nx * 0.5) * bw, y, -nz * 0.5 * bd), Vector3((i - nx * 0.5) * bw, y, nz * 0.5 * bd), 0.4, "rust", STEEL)
		if l % 3 == 1:
			# a work light strip along part of the deck
			var a := rng.randf_range(-0.5, 0.0) * nx * bw
			_line(Vector3(a, y - 0.3, nz * 0.5 * bd + 0.3), Vector3(a + nx * bw * 0.45, y - 0.3, nz * 0.5 * bd + 0.3), 0.14, "ff8a30" if l % 2 else "ff2e88", 1.2)
		for i in nx:
			for j in nz:
				var c := Vector2((i + 0.5 - nx * 0.5) * bw, (j + 0.5 - nz * 0.5) * bd)
				var roll := rng.randf()
				if roll < 0.36 - 0.12 * (l / float(floors)):
					var push := rng.randf_range(-0.6, 2.2) if j == nz - 1 else 0.0
					_slab(_face(PORT, _pick(["8a4a30", "6a5a50", "9a5a2a", "5a3438"]), 0.7), c + Vector2(0, push), bw * 0.47, bd * 0.46, y + 0.4, lift - rng.randf_range(1.0, 3.0))
				elif roll < 0.48:
					_drum("t:plate:9a8a7a", c, minf(bw, bd) * 0.36, minf(bw, bd) * 0.36, y + 0.6, lift * 0.66, 14)
					_drum("hazard", c, minf(bw, bd) * 0.365, minf(bw, bd) * 0.365, y + lift * 0.36, 0.6, 14)
				elif roll < 0.68:
					_slab("t:plate:4a3a30", c, bw * 0.5, bd * 0.5, y, 0.3)
					_dot(Vector3(c.x, y + lift - 1.2, c.y), 0.8, "ffb060", 2.6)
				elif j == nz - 1:
					var z := nz * 0.5 * bd
					_bar(Vector3(c.x - bw * 0.5, y, z), Vector3(c.x + bw * 0.5, y + lift, z), 0.26, "5a3424")
					_bar(Vector3(c.x + bw * 0.5, y, z), Vector3(c.x - bw * 0.5, y + lift, z), 0.26, "5a3424")
	# derrick on the roof, reaching over the edge
	var foot := Vector3(-w * 0.2, y1, 0)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_bar(foot + Vector3(s.x * 2.4, -4.0, s.y * 2.4), foot + Vector3(s.x * 0.6, 14.0, s.y * 0.6), 0.36, "c86a20")
	_bar(foot + Vector3(-7.0, 11.0, 0), foot + Vector3(w * 0.62, 15.0, 3.0), 0.6, "c86a20")
	_bar(foot + Vector3(0, 19.0, 0), foot + Vector3(w * 0.6, 15.2, 3.0), 0.14, "1a1614")
	_bar(foot + Vector3(0, 12.0, 0), foot + Vector3(0, 19.0, 0), 0.4, "c86a20")
	_bar(foot + Vector3(w * 0.55, 14.6, 2.8), foot + Vector3(w * 0.55, 3.0, 2.8), 0.14, "1a1614")
	_slab(_face(PORT, "9a5a2a", 0.9), Vector2(foot.x + w * 0.55, 2.8), 2.6, 1.6, y1 - 0.6, 3.6)

## Chimneys, a gas sphere, and a hopper wider at the top than the bottom.
func _furnace(w: float, d: float, y0: float, y1: float) -> void:
	for i in 3:
		var c := Vector2(float([-0.36, -0.12, 0.05][i]) * w, float([-0.12, -0.24, -0.02][i]) * d)
		var top := lerpf(y0, y1, [0.86, 1.0, 0.7][i])
		var r: float = w * [0.085, 0.1, 0.07][i]
		_shell("t:rust:%s" % ["8a4a30", "9a5a34", "6a4a3e"][i], [_round(c, r * 1.5, r * 1.5, y0, 16), _round(c, r, r, lerpf(y0, top, 0.4), 16), _round(c, r * 0.78, r * 0.78, top, 16)])
		for v in 4:
			_drum("hazard" if v == 3 else "t:plate:3a302a", c, r * 1.02 + 0.3, r * 1.02 + 0.3, lerpf(y0, top, 0.5 + v * 0.15), 0.6, 16)
		_drum("g:ff6a20:1.3", c, r * 0.72, r * 0.72, top, 0.25, 16)
		_dot(Vector3(c.x, top - 2.0, c.y + r), 0.9, "ff3040", 3.0)
	var hy := lerpf(y0, y1, 0.3)
	var hop := Vector2(w * 0.27, 0)
	_shell(_face(PORT, "8a4a30", 0.75), [_rect(hop, w * 0.12, d * 0.18, hy, 1.0), _rect(hop, w * 0.24, d * 0.36, hy + 12.0, 1.0), _rect(hop, w * 0.24, d * 0.36, hy + 24.0, 1.0), _rect(hop, w * 0.16, d * 0.26, hy + 29.0, 1.0)])
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_wallbar(Vector3(hop.x + s.x * w * 0.2, y0, s.y * d * 0.32), Vector3(hop.x + s.x * w * 0.2, hy + 11.0, s.y * d * 0.32), 0.8, "rust", STEEL)
	_loop(_rect(hop, w * 0.245, d * 0.365, hy + 12.0, 1.0), 0.14, "ff2e88", 1.0)
	_roof(hop, w * 0.15, d * 0.24, hy + 29.0, "6a5a50")
	# gas sphere in front
	var g := Vector3(-w * 0.2, y0 + 17.0, d * 0.3)
	var gr := w * 0.19
	var rings: Array[PackedVector3Array] = []
	for l in 9:
		var a := lerpf(-PI * 0.48, PI * 0.48, l / 8.0)
		rings.append(_round(Vector2(g.x, g.z), cos(a) * gr, cos(a) * gr, g.y + sin(a) * gr, 18))
	_shell("t:sheet:a08a78", rings)
	_drum("hazard", Vector2(g.x, g.z), gr + 0.1, gr + 0.1, g.y - 0.4, 0.8, 18)
	for i in 7:
		var a := TAU * i / 7.0
		_bar(Vector3(g.x + cos(a) * gr * 1.05, y0, g.z + sin(a) * gr * 1.05), Vector3(g.x + cos(a) * gr * 0.97, g.y, g.z + sin(a) * gr * 0.97), 0.5, "6a4434")
	_truss(Vector3(-w * 0.55, y0 + 10.0, d * 0.4), Vector3(hop.x - w * 0.1, hy + 24.0, d * 0.2), 3.2, "8a4a2a", "ffb060")

## A gas holder: a bell of riveted plate riding up and down in a cage of columns. Low, wide and round where the rest is tall.
func _gasholder(w: float, d: float, y0: float, y1: float) -> void:
	var r := minf(w, d) * 0.5
	var bell := lerpf(y0, y1, 0.7)
	for i in 3: # telescoped lifts
		var k := 0.92 - i * 0.045
		_drum("t:%s:%s" % [["rust", "plate", "rust"][i], ["7a4634", "8a7a6a", "93543a"][i]], Vector2.ZERO, r * k, r * k, lerpf(y0, bell, i / 3.0), (bell - y0) / 3.0, 30)
		_drum("t:plate:3a302a", Vector2.ZERO, r * k + 0.5, r * k + 0.5, lerpf(y0, bell, (i + 1) / 3.0) - 0.9, 0.9, 30)
	var dome: Array[PackedVector3Array] = []
	for l in 5:
		var a := l / 4.0 * PI * 0.46
		dome.append(_round(Vector2.ZERO, r * 0.83 * cos(a), r * 0.83 * cos(a), bell + sin(a) * r * 0.2, 30))
	_shell("t:sheet:a08a78", dome)
	var n := 14
	for i in n:
		var a := TAU * i / n
		var c := TAU * (i + 1) / n
		var p := Vector3(cos(a) * r * 1.04, 0, sin(a) * r * 1.04)
		var q := Vector3(cos(c) * r * 1.04, 0, sin(c) * r * 1.04)
		_wallbar(p + Vector3(0, y0, 0), p + Vector3(0, y1, 0), 0.8, "rust", STEEL)
		for v: float in [0.4, 0.7, 0.99]:
			_wallbar(p + Vector3(0, lerpf(y0, y1, v), 0), q + Vector3(0, lerpf(y0, y1, v), 0), 0.55, "rust", STEEL)
		for v: float in [0.4, 0.7]:
			_bar(p + Vector3(0, lerpf(y0, y1, v), 0), q + Vector3(0, lerpf(y0, y1, v + 0.29), 0), 0.2, "5a3424")
			_bar(q + Vector3(0, lerpf(y0, y1, v), 0), p + Vector3(0, lerpf(y0, y1, v + 0.29), 0), 0.2, "5a3424")
		if i % 2 == 0:
			_dot(p + Vector3(0, y1 + 0.8, 0), 0.8, "ffb060", 2.4)
	_loop(_round(Vector2.ZERO, r * 0.95, r * 0.95, lerpf(y0, bell, 0.66) + 0.5, 30), 0.14, "ff2e88", 0.9)
	# a stair winding up the bell, and the valve house at its foot
	for i in 12:
		var a := PI * 0.3 + i * 0.13
		var c := a + 0.13
		_bar(Vector3(cos(a) * r * 0.97, lerpf(y0, bell, i / 12.0), sin(a) * r * 0.97), Vector3(cos(c) * r * 0.97, lerpf(y0, bell, (i + 1) / 12.0), sin(c) * r * 0.97), 0.5, "c86a20")
	_slab(_face(PORT, "6a5a50", 0.8), Vector2(-r * 0.5, d * 0.52), r * 0.34, r * 0.2, y0, (y1 - y0) * 0.34)
	_truss(Vector3(-r * 0.5, lerpf(y0, y1, 0.34), d * 0.5), Vector3(r * 0.7, bell, r * 0.4), 2.6, "8a4a2a", "ffb060")

## Storeys of tin turned a little further each time round one mast, some left out.
func _turned(w: float, d: float, y0: float, y1: float) -> void:
	_slab("t:oldiron:4a3028", Vector2.ZERO, w * 0.13, d * 0.13, y0, y1 - y0 + 5.0)
	var lift := 8.4
	var n := int((y1 - y0) / lift)
	var yaw := rng.randf_range(-0.4, 0.4)
	for i in n:
		var y := y0 + i * lift
		yaw += 0.3
		if i % 5 == 3:
			# open deck
			_slab("t:plate:4a3a30", Vector2.ZERO, w * 0.34, d * 0.3, y, 0.5, 0.0, yaw)
			for k in 4:
				var a := yaw + PI * 0.25 + k * PI * 0.5
				_bar(Vector3(cos(a) * w * 0.3, y, sin(a) * w * 0.3), Vector3(cos(a) * w * 0.3, y + lift, sin(a) * w * 0.3), 0.5, "5a3424")
			_dot(Vector3(0, y + lift - 1.5, d * 0.2), 1.2, "ffb060", 3.0)
			continue
		var slide := Vector2(w * 0.08 * (1.0 if i % 2 == 0 else -1.0), 0).rotated(yaw)
		_slab(_face(PORT, ["8a4a30", "5a6058", "9a5a2a", "5a3438"][i % 4], 0.62), slide, w * 0.42, d * 0.25, y + 0.4, lift - 0.9, 0.0, yaw)
		var hem := _rect(slide, w * 0.425, d * 0.255, y + 0.2, 0.0, yaw)
		if i % 3 == 0:
			b._strut(hem[2], hem[3], 0.18, b._lin(Color("ff8a30" if i % 2 == 0 else "ff2e88"), 1.2), "glow")
	for k in 3:
		_bar(Vector3((k - 1) * w * 0.07, y1 + 4.0, 0), Vector3((k - 1) * w * 0.07, y1 + 10.0 + k * 3.0, 0), 0.3, "5a3424")

# ------------------------------------------------------------------ Chrome Heights

## Stepped tower with buttress piers and a lantern.
func _ziggurat(w: float, d: float, y0: float, y1: float) -> void:
	var steps: Array[float] = [0.36, 0.25, 0.17, 0.13, 0.09]
	var y := y0
	for i in 5:
		var k: float = [0.5, 0.4, 0.3, 0.2, 0.11][i]
		var tall := (y1 - y0) * steps[i]
		var hx := w * k
		var hz := d * k
		_slab(_face(FIN, "1e1c22" if i % 2 == 0 else "2c2622", 0.42), Vector2.ZERO, hx, hz, y, tall, hx * 0.28)
		_slab("t:marble:3a342e", Vector2.ZERO, hx + 0.4, hz + 0.4, y + tall - 0.8, 1.2, hx * 0.28)
		if i == 4:
			_loop(_rect(Vector2.ZERO, hx + 0.45, hz + 0.45, y + tall + 0.5, hx * 0.28), 0.14, "ffc24a", 1.1)
		elif i < 3:
			# a terrace on every step: trees behind a rail, lamps in the parapet
			for q in 4:
				var u := (q - 1.5) * hx * 0.45
				_tree(Vector3(u, y + tall + 0.4, hz * 0.86), 2.6)
				_dot(Vector3(u, y + tall - 0.1, hz + 0.55), 0.4, "ffd9a0", 2.4)
		# piers run past the step and end in small lamps
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var p := Vector3(s.x * (hx - hx * 0.14), y, s.y * (hz - hz * 0.14))
			_wallbar(p, p + Vector3(0, tall + 5.0 - i * 0.6, 0), 1.5 - i * 0.2, "marble", "6a5a40")
			_dot(p + Vector3(0, tall + 5.4 - i * 0.6, 0), 0.9 - i * 0.1, "ffe0a0", 2.4)
		y += tall
	_shell("t:marble:c8963c", [_rect(Vector2.ZERO, w * 0.08, d * 0.08, y, w * 0.02), _rect(Vector2.ZERO, w * 0.012, d * 0.012, y + 15.0, w * 0.003)])
	_dot(Vector3(0, y + 15.5, 0), 1.0, "ffe0a0", 3.0)

## A bundle of pipes, no two the same height, like an organ: the tallest in the middle, each with a lit mouth.
func _organ(w: float, d: float, y0: float, y1: float) -> void:
	var r := minf(w * 0.17, d * 0.24)
	var tops: Array[float] = [1.0, 0.86, 0.72, 0.8, 0.58, 0.66, 0.44]
	var spots: Array[Vector2] = [Vector2(0, 0), Vector2(1.72, 0.3), Vector2(-1.72, 0.3), Vector2(0.86, -1.4), Vector2(-0.86, -1.4), Vector2(-0.86, 1.6), Vector2(0.86, 1.6)]
	for i in 7:
		var c := spots[i] * r
		var top := lerpf(y0, y1, tops[i])
		var tone: String = ["1c1a20", "2a2430", "241e1a"][i % 3]
		var neck := top - 7.0
		_shell(_face(FIN, tone, 0.4 - 0.03 * i), [_round(c, r, r, y0, 8), _round(c, r, r, neck, 8)] as Array[PackedVector3Array])
		# belts tie the bundle together
		for v: float in [0.3, 0.62]:
			var y := lerpf(y0, neck, v)
			_drum("t:marble:4a3e2c", c, r + 0.4, r + 0.4, y, 2.2, 8)
		# the mouth: a slanted gold lip over a lit throat
		_drum(_face(FIN, "5a3e18", 0.95), c, r * 0.78, r * 0.78, neck, 3.4, 8)
		var lip := _round(c, r * 1.06, r * 1.06, neck + 3.4, 8)
		var cut := PackedVector3Array()
		for q in 8:
			var a := TAU * q / 8.0
			cut.append(x * Vector3(c.x + cos(a) * r * 1.06, neck + 5.2 + sin(a) * 2.4, c.y + sin(a) * r * 1.06))
		_shell("t:marble:6a5430", [lip, cut] as Array[PackedVector3Array])
		_loop(lip, 0.16, "ffc24a", 1.2)
		_loop(cut, 0.18, "ffc24a", 0.8)
		for q in 8:
			if q % 2 == i % 2:
				b._strut(x * Vector3(c.x + cos(TAU * q / 8.0) * r * 1.02, y0, c.y + sin(TAU * q / 8.0) * r * 1.02), x * Vector3(c.x + cos(TAU * q / 8.0) * r * 1.02, neck, c.y + sin(TAU * q / 8.0) * r * 1.02), 0.5, Color("b08434"), "gloss")
	_bar(Vector3(0, y1, 0), Vector3(0, y1 + 16.0, 0), 0.6, "c8963c", "gloss")
	_dot(Vector3(0, y1 + 16.4, 0), 1.1, "ff3040", 3.0)

## Tapering shaft with gilded edges, split by one open storey, a glass point.
func _obelisk(w: float, d: float, y0: float, y1: float) -> void:
	var slit := 0.6
	var parts: Array = [[0.0, slit - 0.045], [slit + 0.045, 0.87]]
	var at := func(t: float) -> float: return lerpf(0.42, 0.26, t)
	for p: Array in parts:
		var a: float = at.call(p[0])
		var c: float = at.call(p[1])
		_shell(_face(FIN, "1c1a20", 0.46), [_rect(Vector2.ZERO, w * a, d * a, lerpf(y0, y1, p[0]), w * a * 0.3), _rect(Vector2.ZERO, w * c, d * c, lerpf(y0, y1, p[1]), w * c * 0.3)])
	var s := lerpf(y0, y1, slit)
	var k: float = at.call(slit)
	var half := (y1 - y0) * 0.045
	_slab(_face(FIN, "3a2c18", 0.97), Vector2.ZERO, w * k * 0.62, d * k * 0.62, s - half, half * 2.0)
	for v: float in [-half, half - 0.8]:
		_slab("t:marble:4a3e2c", Vector2.ZERO, w * k + 1.0, d * k + 1.0, s + v, 0.8, w * k * 0.3)
	_loop(_rect(Vector2.ZERO, w * k + 1.05, d * k + 1.05, s + half, w * k * 0.3), 0.16, "ffc24a", 1.2)
	var top: float = at.call(0.87)
	var tip := lerpf(y0, y1, 0.87)
	_shell(_face(FIN, "6a4c20", 0.95), [_rect(Vector2.ZERO, w * top, d * top, tip, w * top * 0.3), _rect(Vector2.ZERO, 0.4, 0.4, y1 + 6.0, 0.1)])
	var low := _rect(Vector2.ZERO, w * 0.42 + 0.1, d * 0.42 + 0.1, y0, w * 0.42 * 0.3)
	var high := _rect(Vector2.ZERO, w * top + 0.1, d * top + 0.1, tip, w * top * 0.3)
	for i in 8:
		b._strut(low[i], high[i], 0.55, Color("c8963c"), "gloss")
		b._strut(high[i], x * Vector3(0, y1 + 6.0, 0), 0.4, Color("c8963c"), "gloss")
	for i: int in [4, 5]:
		b._strut(low[i], high[i], 0.2, b._lin(Color("ffc24a"), 1.8), "glow")

## A gate as tall as a street is long: two legs, an arch, a crown of three shells.
func _portal(w: float, d: float, y0: float, y1: float) -> void:
	var spring := lerpf(y0, y1, 0.52)
	var lintel := lerpf(y0, y1, 0.76)
	var leg := w * 0.15
	var span := w * 0.5 - leg * 2.0
	for s: float in [-1.0, 1.0]:
		_slab(_face(FIN, "201e24", 0.44), Vector2(s * (w * 0.5 - leg), 0), leg, d * 0.32, y0, lintel - y0)
		_wallbar(Vector3(s * w * 0.5, y0, d * 0.32), Vector3(s * w * 0.5, y1 - 4.0, d * 0.32), 1.6, "marble", "6a5a40")
		_line(Vector3(s * span * 1.0, y0 + 8.0, d * 0.33), Vector3(s * span * 1.0, spring, d * 0.33), 0.3, "ffc24a", 1.8)
	# the arch, stepped in like corbels
	var prev := Vector3(-span, spring, d * 0.33)
	for i in 8:
		var a := PI * (i + 1) / 8.0
		var q := Vector3(-cos(a) * span, spring + sin(a) * (lintel - spring - 2.0), d * 0.33)
		_line(prev, q, 0.4, "ffc24a", 1.9)
		prev = q
		var u := -cos(PI * (i + 0.5) / 8.0) * span
		var v := spring + sin(PI * (i + 0.5) / 8.0) * (lintel - spring - 2.0)
		_slab("t:marble:2e2a2c", Vector2(u, 0), span * PI / 16.0 * absf(sin(PI * (i + 0.5) / 8.0)) + 0.3, d * 0.3, v, lintel - v)
	_slab(_face(FIN, "201e24", 0.5), Vector2.ZERO, w * 0.5, d * 0.32, lintel, (y1 - lintel) * 0.7)
	_slab("t:marble:4a3e2c", Vector2.ZERO, w * 0.5 + 0.7, d * 0.32 + 0.7, lintel - 0.6, 1.2)
	var roof := lerpf(lintel, y1, 0.7)
	_loop(_rect(Vector2.ZERO, w * 0.5 + 0.5, d * 0.32 + 0.5, roof), 0.16, "ffc24a", 1.0)
	for i in 3:
		# half discs standing one behind another
		var r := w * (0.4 - i * 0.1)
		var z := d * (0.2 - i * 0.14)
		var ring := PackedVector3Array()
		var behind := PackedVector3Array()
		for k in 13:
			var a := PI * k / 12.0
			ring.append(x * Vector3(cos(a) * r, roof + sin(a) * r * 0.8, z))
			behind.append(x * Vector3(cos(a) * r, roof + sin(a) * r * 0.8, z - 1.6))
		for k in 12:
			b.kit.add_quad("t:marble:3a342e", behind[k], behind[k + 1], ring[k + 1], ring[k])
			b.kit.add_quad("t:marble:%s" % ("5a4a32" if k % 2 == 0 else "2a2628"), x * Vector3(0, roof, z), ring[k], ring[k + 1], x * Vector3(0, roof, z))
			b._strut(ring[k], ring[k + 1], 0.35, b._lin(Color("ffc24a"), 1.8 - i * 0.4), "glow")
