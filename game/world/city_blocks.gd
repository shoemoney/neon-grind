class_name CityBlocks
extends Node3D
## Everything that is not a skate park: streets, sidewalks, buildings, Neon Row market, signage, skyline, lanes.

const Kit := preload("res://world/mesh_kit.gd")
const SignKit := preload("res://world/signs.gd")
const PROPS := "res://assets/models/props/"
const WALK := 0.15
const BEVEL := 0.15
const MAX_LIGHTS := 58
const FACADES: PackedStringArray = ["facade_a", "facade_b", "facade_c", "facade_d"]
const SHOPS: PackedStringArray = [
	"YEEHAW CYBERWARE", "BIG TEX BYTES", "BBQ-BOT 9000", "DEEP ELLUM DATA", "Y'ALL-NET CAFE", "LONGHORN LOANS 400%",
	"TEXAS SIZE SUSHI", "BRISKET PROTOCOL", "HOWDY.EXE", "THE ROBO RODEO", "MAVERICK MODS", "FORT WORTHLESS CREDIT",
	"STOCKYARD SYNTHMEAT", "LUCKY ARMADILLO", "TUMBLEWEED TECH", "ALL HAT NO CATTLE", "BLUEBONNET BIONICS",
	"GIDDY-UP NOODLES", "PECOS PACHINKO", "TRINITY VAPE & TACKLE", "SPURS & FIRMWARE", "CHILI CON CARBON",
	"REUNION PAWN", "BOOTS 2.0", "SWEET TEA.AI", "OIL BARON VR", "DOC HOLOGRAM DDS", "PANTHER CITY PARTS",
]
const BLADES: PackedStringArray = ["RAMEN", "CHROME", "TACOS", "HOTEL", "BBQ", "KARAOKE", "PAWN", "BOOTS", "VOLT", "BYTES", "SYNTH", "CASINO", "DOJO", "TATTOO", "$$$"]
const ADS: PackedStringArray = ["ad_chrome", "ad_energy", "ad_noodle", "ad_skate"]
## [position, wall normal, district, free-standing wall needed]
const TAGS: Array = [
	[Vector3(-48.7, 1.75, -18), Vector3(-1, 0, 0), "Diamond Plaza", true],
	[Vector3(48.7, 1.75, 18), Vector3(1, 0, 0), "Diamond Plaza", true],
	[Vector3(-48.7, 1.75, 118), Vector3(-1, 0, 0), "Diamond Plaza", true],
	[Vector3(-108, 1.75, 0), Vector3(1, 0, 0), "The Cut", true],
	[Vector3(-108, 1.75, -104), Vector3(1, 0, 0), "The Cut", true],
	[Vector3(-108, 1.75, 104), Vector3(1, 0, 0), "The Cut", true],
	[Vector3(-74, 1.75, -100), Vector3(1, 0, 0), "The Cut", false],
	[Vector3(-74, 1.75, 118), Vector3(1, 0, 0), "The Cut", false],
	[Vector3(-10, 1.75, -100), Vector3(1, 0, 0), "Neon Row", false],
	[Vector3(10, 1.75, -124), Vector3(-1, 0, 0), "Neon Row", false],
	[Vector3(-28, 1.75, -74), Vector3(0, 0, 1), "Neon Row", false],
	[Vector3(28, 1.75, -74), Vector3(0, 0, 1), "Neon Row", false],
	[Vector3(71.5, 1.75, 104), Vector3(-1, 0, 0), "Razorback Yard", true],
	[Vector3(112, 1.75, 71.5), Vector3(0, 0, -1), "Razorback Yard", true],
	[Vector3(74, 1.75, 26), Vector3(-1, 0, 0), "Razorback Yard", false],
	[Vector3(71.5, 1.75, -104), Vector3(-1, 0, 0), "Chrome Heights", true],
	[Vector3(112, 1.75, -71.5), Vector3(0, 0, 1), "Chrome Heights", true],
	[Vector3(74, 1.75, -26), Vector3(-1, 0, 0), "Chrome Heights", false],
]

var city: City
var kit: Kit
var signs: SignKit
var rng := RandomNumberGenerator.new()
var _props: Dictionary = {"prop_vending": [], "prop_dumpster": [], "prop_ac": [], "prop_kiosk": []}
var _lights := 0
var _tag_nodes: Array[MeshInstance3D] = []
var _tag_mats: Dictionary = {}
var _spin: Array[Node3D] = []
var _shop_i := 0
var _blade_i := 0

func build(c: City) -> void:
	city = c
	rng.seed = 2089
	signs = SignKit.new()
	kit = Kit.new(signs.material)
	kit.remap = signs.remap
	kit.flat_ids = signs.is_flat
	signs.kit = kit
	_ground()
	_road_paint()
	_street_furniture()
	_clutter()
	_neon_row()
	_downtown()
	_west()
	_tag_walls()
	_perimeter()
	_sky()
	_routes()
	_marks()
	kit.commit(self)
	_place_props()

func _process(delta: float) -> void:
	for n in _spin:
		n.rotate_y(delta * 0.6)

# ------------------------------------------------------------------ helpers

## Frame on a wall: x = viewer's right, y = up, z = out of the wall. y of origin is world 0.
func _face(x: float, z: float, n: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP.cross(n), Vector3.UP, n), Vector3(x, 0, z))

func _at(f: Transform3D, u: float, v: float, w: float) -> Transform3D:
	return f * Transform3D(Basis.IDENTITY, Vector3(u, v, w))

## Box in wall coordinates.
func _fb(f: Transform3D, mat: String, u: float, v: float, w: float, du: float, dv: float, dw: float, bevel := 0.0) -> void:
	kit.add_box(mat, _at(f, u, v, w), Vector3(du, dv, dw), bevel)

func _solid(lo: Vector3, hi: Vector3) -> void:
	kit.add_collider_box(Transform3D(Basis.IDENTITY, (lo + hi) * 0.5), hi - lo)

func _box(mat: String, lo: Vector3, hi: Vector3, bevel := 0.0, solid := false) -> void:
	kit.add_aabb(mat, lo, hi, bevel, solid)

## Flat quad facing up.
func _flat(mat: String, x0: float, z0: float, x1: float, z1: float, y: float, solid := false) -> void:
	kit.add_quad(mat, Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0), solid)

func _pool(x: float, y: float, z: float, size: float, color: Color, power: float) -> void:
	_flat("pool:%s:%.2f" % [color.to_html(false), power], x - size * 0.5, z - size * 0.5, x + size * 0.5, z + size * 0.5, y + 0.02)

func _light(p: Vector3, color: Color, rng_m: float, energy: float) -> void:
	if _lights >= MAX_LIGHTS:
		return
	_lights += 1
	var l := OmniLight3D.new()
	l.position = p
	l.light_color = color
	l.omni_range = rng_m
	l.light_energy = energy
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 55.0
	l.distance_fade_length = 20.0
	add_child(l)

func _rail(a: Vector3, b: Vector3, kind: String) -> void:
	city.add_rail(Rail.new(PackedVector3Array([a, b]), kind))

func _prop(name_: String, pos: Vector3, yaw: float) -> void:
	(_props[name_] as Array).append(Transform3D(Basis(Vector3.UP, yaw), pos))

func _yaw(n: Vector3) -> float:
	return atan2(n.x, n.z)

func _shop_name() -> String:
	_shop_i = (_shop_i + 11) % SHOPS.size()
	return SHOPS[_shop_i]

func _blade_name() -> String:
	_blade_i = (_blade_i + 4) % BLADES.size()
	return BLADES[_blade_i]

func _neon() -> String:
	return SignKit.NEON_IDS[rng.randi() % 4]

func _neon_color(id: String) -> Color:
	return SignKit.NEONS[SignKit.NEON_IDS.find(id)]

# ------------------------------------------------------------------ ground

static func is_cut(x: float, z: float) -> bool:
	return x > -139.0 and x < -111.0 and absf(z) < 165.0

static func is_road(x: float, z: float) -> bool:
	return (absf(absf(x) - 60.0) < 7.0 or absf(absf(z) - 60.0) < 7.0) and not is_cut(x, z)

static func is_sidewalk(x: float, z: float) -> bool:
	return (absf(absf(x) - 60.0) < 12.0 or absf(absf(z) - 60.0) < 12.0) and not is_road(x, z) and not is_cut(x, z)

## True when CityBlocks provides the floor at this point.
static func owns_ground(x: float, z: float) -> bool:
	if is_cut(x, z):
		return false
	if is_road(x, z) or is_sidewalk(x, z):
		return true
	var plaza := absf(x) < 48.0 and absf(z) < 48.0
	var hq := absf(x) < 48.0 and z > 72.0 and z < 160.0
	var east := x > 72.0 and x < 160.0 and absf(z) > 72.0 and absf(z) < 160.0
	return not (plaza or hq or east)

func _ground() -> void:
	var xs: Array[float] = [-175, -160, -139, -111, -72, -67, -53, -48, 48, 53, 67, 72, 160, 175]
	var zs: Array[float] = [-175, -165, -160, -72, -67, -53, -48, 48, 53, 67, 72, 160, 165, 175]
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			if not owns_ground((xs[i] + xs[i + 1]) * 0.5, (zs[j] + zs[j + 1]) * 0.5):
				continue
			var nx := ceili((xs[i + 1] - xs[i]) / 30.0)
			var nz := ceili((zs[j + 1] - zs[j]) / 30.0)
			for a in nx:
				for b in nz:
					_cell(lerpf(xs[i], xs[i + 1], float(a) / nx), lerpf(zs[j], zs[j + 1], float(b) / nz), lerpf(xs[i], xs[i + 1], float(a + 1) / nx), lerpf(zs[j], zs[j + 1], float(b + 1) / nz))
	# market alley paving and the downtown cross alley
	_flat("brick", -10, -158, 10, -72, WALK + 0.004)
	_flat("plaza_tile", 72, -5, 160, 5, WALK + 0.004)

func _cell(x0: float, z0: float, x1: float, z1: float) -> void:
	var cx := (x0 + x1) * 0.5
	var cz := (z0 + z1) * 0.5
	if is_road(cx, cz):
		_flat("asphalt_wet", x0, z0, x1, z1, 0.0, true)
		return
	var l := BEVEL if is_road(x0 - 0.3, cz) else 0.0
	var r := BEVEL if is_road(x1 + 0.3, cz) else 0.0
	var t := BEVEL if is_road(cx, z0 - 0.3) else 0.0
	var b := BEVEL if is_road(cx, z1 + 0.3) else 0.0
	_flat("concrete" if is_sidewalk(cx, cz) else "concrete_dark", x0 + l, z0 + t, x1 - r, z1 - b, WALK, true)
	var o := [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
	var inr := [Vector3(x0 + l, WALK, z0 + t), Vector3(x1 - r, WALK, z0 + t), Vector3(x1 - r, WALK, z1 - b), Vector3(x0 + l, WALK, z1 - b)]
	var on := [t, r, b, l]
	for s in 4:
		if on[s] > 0.0:
			var k := (s + 1) % 4
			kit.add_quad("curb", o[k], o[s], inr[s], inr[k], true)

# ------------------------------------------------------------------ paint

## Painted rectangle in road coordinates: along the road axis (ax) and across it (off).
func _paint(mat: String, ns: bool, centre: float, along0: float, along1: float, off0: float, off1: float, y := 0.006) -> void:
	if ns:
		_flat(mat, centre + off0, along0, centre + off1, along1, y)
	else:
		_flat(mat, along0, centre + off0, along1, centre + off1, y)

func _road_paint() -> void:
	var white := "c:aab4bd"
	var yellow := "c:c59a1c"
	for ns: bool in [true, false]:
		var segs: Array = [[-168, -73], [-47, 47], [73, 168]] if ns else [[-168, -139], [-111, -73], [-47, 47], [73, 168]]
		for c: float in [-60.0, 60.0]:
			for s: Array in segs:
				var a: float = s[0]
				var b: float = s[1]
				var p := a
				while p < b - 0.1:
					var q := minf(b, p + 24.0)
					for off: float in [-0.22, 0.1]:
						_paint(yellow, ns, c, p, q, off, off + 0.12)
					for off: float in [-6.45, 6.3]:
						_paint(white, ns, c, p, q, off, off + 0.14)
					p = q
				# drains and logo manholes
				var d := a + 9.0
				while d < b - 6.0:
					for side: float in [-6.75, 6.75]:
						_paint("metal_dark", ns, c, d, d + 0.9, side - 0.18, side + 0.18, 0.012)
						for i in 4:
							_paint("c:05070a", ns, c, d + 0.1 + i * 0.2, d + 0.18 + i * 0.2, side - 0.14, side + 0.14, 0.014)
					d += 27.0
				d = a + 19.0
				var flip := 1.0
				while d < b - 8.0:
					_manhole(Vector3(c + 2.6 * flip, 0.0, d) if ns else Vector3(d, 0.0, c + 2.6 * flip))
					flip = -flip
					d += 38.0
		for c: float in [-60.0, 60.0]:
			for cross: float in [-60.0, 60.0]:
				for dir: float in [-1.0, 1.0]:
					var at := cross + dir * 9.5
					var off := -6.0
					while off < 6.0:
						_paint(white, ns, c, at - 2.0, at + 2.0, off, off + 0.6, 0.008)
						off += 1.15
					# stop line and arrow in the approaching lane (right-hand traffic)
					var lane := (dir if ns else -dir)
					var stop := cross + dir * 12.6
					_paint(white, ns, c, stop - 0.2, stop + 0.2, minf(0.3 * lane, 6.3 * lane), maxf(0.3 * lane, 6.3 * lane), 0.009)
					var base := cross + dir * 19.0
					_paint(white, ns, c, base - 1.4, base + 1.4, 3.5 * lane - 0.13, 3.5 * lane + 0.13, 0.009)
					var tip := base - dir * 2.4
					var neck := base - dir * 1.4
					var o := c + 3.5 * lane
					var pts := [Vector3(o - 0.55, 0.009, neck), Vector3(o + 0.55, 0.009, neck), Vector3(o, 0.009, tip)]
					if not ns:
						pts = [Vector3(neck, 0.009, o - 0.55), Vector3(neck, 0.009, o + 0.55), Vector3(tip, 0.009, o)]
					kit.add_quad(white, pts[0], pts[1], pts[2], pts[2])

func _manhole(p: Vector3) -> void:
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.62, 0.6, 0.014, 14)
	_flat("logo:0.35", p.x - 0.42, p.z - 0.42, p.x + 0.42, p.z + 0.42, 0.018)

# ------------------------------------------------------------------ street furniture

func _street_furniture() -> void:
	var lamp_i := 0
	for ns: bool in [true, false]:
		for c: float in [-60.0, 60.0]:
			var p := -153.0
			var side := 1.0
			while p <= 155.0:
				var crossing := absf(absf(p) - 60.0) < 13.0
				var in_cut := not ns and p > -142.0 and p < -108.0
				if not crossing and not in_cut and absf(p) > 8.0:
					var x := c + side * 7.55 if ns else p
					var z := p if ns else c + side * 7.55
					var toward := Vector3(-side, 0, 0) if ns else Vector3(0, 0, -side)
					_lamp(Vector3(x, WALK, z), toward, lamp_i)
					lamp_i += 1
				side = -side
				p += 22.0
	for cx: float in [-60.0, 60.0]:
		for cz: float in [-60.0, 60.0]:
			for sx: float in [-1.0, 1.0]:
				for sz: float in [-1.0, 1.0]:
					var p := Vector3(cx + sx * 8.2, WALK, cz + sz * 8.2)
					if sx == sz:
						_traffic_light(p, Vector3(-sx, 0, 0))
					else:
						for i in 3:
							var q := p + Vector3(-sx * 0.55, 0, -sz * 0.6 + sz * i * 1.1)
							kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, q), 0.11, 0.09, 0.85, 8)
							kit.add_cyl("neon_blue", Transform3D(Basis.IDENTITY, q + Vector3(0, 0.72, 0)), 0.115, 0.115, 0.05, 8, false)
							_solid(q + Vector3(-0.1, 0, -0.1), q + Vector3(0.1, 0.85, 0.1))
	# [ns road, centre, side, along, kind]
	var items: Array = []
	var kinds: Array[String] = ["planter", "bench", "bus", "barrier"]
	var k := 0
	for ns: bool in [true, false]:
		var slots: Array = [-140, -104, -31, 31, 100, 138] if ns else [-154, -90, -31, 31, 96, 138]
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				for along: float in slots:
					items.append([ns, c, side, along, kinds[k % 4]])
					k += 3 if k % 5 == 0 else 1
	for it: Array in items:
		var ns: bool = it[0]
		var c: float = it[1]
		var side: float = it[2]
		var along: float = it[3]
		var kind: String = it[4]
		var off := 7.9 if kind == "barrier" else (10.9 if kind != "bus" else 9.6)
		var p := Vector3(c + side * off, WALK, along) if ns else Vector3(along, WALK, c + side * off)
		# keep tag walls and the walking line clear
		var blocked := false
		for t: Array in TAGS:
			if p.distance_to(t[0]) < 5.0:
				blocked = true
		if blocked:
			continue
		var dir := Vector3(0, 0, 1) if ns else Vector3(1, 0, 0)
		var toward := Vector3(-side, 0, 0) if ns else Vector3(0, 0, -side)
		match kind:
			"planter":
				_planter(p, dir, toward, 4.6)
			"bench":
				_bench(p, dir, toward, 3.4)
			"bus":
				_bus_stop(p, dir, toward)
			"barrier":
				_barrier(p, dir, 7.0)

## Small things that make a pavement read as lived in, plus glowing ad totems.
func _clutter() -> void:
	var i := 0
	for ns: bool in [true, false]:
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				for along: float in [-149.0, -118.0, -84.0, -17.0, 19.0, 84.0, 118.0, 149.0]:
					i += 1
					var p := Vector3(c + side * 8.0, WALK, along) if ns else Vector3(along, WALK, c + side * 8.0)
					if is_cut(p.x, p.z) or (not ns and along < -108.0 and along > -142.0):
						continue
					var skip := false
					for t: Array in TAGS:
						if p.distance_to(t[0]) < 5.0:
							skip = true
					if skip:
						continue
					var toward := Vector3(-side, 0, 0) if ns else Vector3(0, 0, -side)
					var f := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), p)
					match i % 4:
						0:
							# totem: ad on both broad faces, read along the pavement
							var turned := _at(f, 0, 0, 0) * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
							_fb(turned, "metal_dark", 0, 1.3, 0, 1.15, 2.6, 0.22, 0.06)
							for s: float in [0.0, PI]:
								var face := turned * Transform3D(Basis(Vector3.UP, s), Vector3.ZERO)
								signs.panel(_at(face, 0, 1.45, 0.115), Vector2(0.95, 1.7), "p:ad_wanted" if p.x > 48.0 else "p:ad_tower")
								signs.neon_frame(_at(face, 0, 1.45, 0.12), Vector2(1.02, 1.77), "neon_blue", 0.035)
							kit.add_collider_box(_at(turned, 0, 1.3, 0), Vector3(1.15, 2.6, 0.24))
							_pool(p.x, p.y, p.z, 3.4, SignKit.BLUE, 0.2)
						1:
							kit.add_cyl("c:8c2a22", Transform3D(Basis.IDENTITY, p), 0.17, 0.15, 0.6, 10)
							kit.add_cyl("chrome", Transform3D(Basis.IDENTITY, p + Vector3(0, 0.6, 0)), 0.2, 0.06, 0.18, 10)
							_fb(f, "chrome", 0, 0.38, 0, 0.5, 0.14, 0.14, 0.03)
							_solid(p - Vector3(0.18, 0, 0.18), p + Vector3(0.18, 0.75, 0.18))
						2:
							for k in 3:
								var tone: String = ["c:12507a", "c:7a1844", "c:866010"][(k + i) % 3]
								_fb(f, tone, -0.55 + k * 0.55, 0.55, 0, 0.45, 1.1, 0.42, 0.06)
								_fb(f, "g:cfe8ff:0.9", -0.55 + k * 0.55, 0.82, 0.22, 0.3, 0.24, 0.01)
							kit.add_collider_box(_at(f, 0, 0.55, 0), Vector3(1.6, 1.1, 0.44))
						3:
							kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.3, 0.36, 0.95, 10)
							kit.add_cyl("neon_teal", Transform3D(Basis.IDENTITY, p + Vector3(0, 0.8, 0)), 0.365, 0.367, 0.04, 10, false)
							_solid(p - Vector3(0.3, 0, 0.3), p + Vector3(0.3, 0.95, 0.3))

func _lamp(p: Vector3, toward: Vector3, i: int) -> void:
	var color := Color("9fd4ff")
	if p.x > 48.0 and p.z > 48.0:
		color = Color("ff6fb4")
	elif p.x > 48.0 and p.z < -48.0:
		color = Color("ffc468")
	var glow := "g:%s:2.6" % color.to_html(false)
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.22, 0.2, 0.45, 8)
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.11, 0.07, 6.2, 8)
	kit.add_cyl("neon_blue", Transform3D(Basis.IDENTITY, p + Vector3(0, 1.1, 0)), 0.125, 0.125, 0.06, 8, false)
	var head := p + Vector3(0, 6.15, 0) + toward * 1.6
	var f := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), p + Vector3(0, 6.15, 0))
	kit.add_box("metal_dark", _at(f, 0, 0.05, 0.8), Vector3(0.1, 0.09, 1.6), 0.02)
	kit.add_box("metal_dark", _at(f, 0, 0.0, 1.7), Vector3(0.34, 0.14, 0.75), 0.05)
	kit.add_box(glow, _at(f, 0, -0.085, 1.7), Vector3(0.24, 0.03, 0.62))
	# light cone and ground pool
	var seg := 10
	var cone := "cone:%s:0.035" % color.to_html(false)
	for s in seg:
		var a := TAU * s / seg
		var b := TAU * (s + 1) / seg
		var da := Vector3(cos(a), 0, sin(a))
		var db := Vector3(cos(b), 0, sin(b))
		var top := head + Vector3(0, -0.1, 0)
		var bot := Vector3(head.x, p.y - 0.1, head.z)
		kit.add_quad(cone, bot + da * 2.1, bot + db * 2.1, top + db * 0.18, top + da * 0.18)
	_pool(head.x, p.y, head.z, 8.0, color, 0.16)
	_solid(p + Vector3(-0.12, 0, -0.12), p + Vector3(0.12, 6.0, 0.12))
	if absf(p.x) < 100.0 and absf(p.z) < 100.0:
		_light(head + Vector3(0, -0.4, 0), color, 11.0, 1.6)
	if i % 3 == 0:
		var across := Vector3.UP.cross(toward)
		for s: float in [-1.0, 1.0]:
			var bf := Transform3D(Basis(Vector3.UP.cross(across * s), Vector3.UP, across * s), p + Vector3(0, 4.1, 0) - toward * 0.55 + across * s * 0.03)
			kit.add_box("c:0b1430", _at(bf, 0, 0, -0.02), Vector3(0.85, 1.9, 0.02))
			signs.panel(_at(bf, 0, 0.45, 0.0), Vector2(0.75, 0.75), "logo:1.0")
			signs.text(_at(bf, 0, -0.25, 0.0), "SHOE\nMONEY", 0.55, "neon_white", 0.72, SignKit.FONT_BIG)
			signs.text(_at(bf, 0, -0.75, 0.0), "OWN THE STREETS", 0.1, "neon_blue", 0.76)

func _traffic_light(p: Vector3, toward: Vector3) -> void:
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.16, 0.12, 5.9, 8)
	var f := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), p)
	_fb(f, "metal_dark", 0, 5.75, 2.2, 0.14, 0.14, 4.4)
	for w: float in [2.4, 4.3]:
		_fb(f, "metal_dark", 0, 5.2, w, 0.42, 1.05, 0.34, 0.06)
		var on := rng.randi() % 3
		var cols: Array[String] = ["ff3040", "ffb020", "2effa0"]
		for i in 3:
			for s: float in [-1.0, 1.0]:
				_fb(f, "g:%s:%.1f" % [cols[i], 3.0 if i == on else 0.12], 0, 5.52 - i * 0.32, w + s * 0.18, 0.22, 0.22, 0.02, 0.0)
	board_both(f, 0, 3.4, 0.0, ["MAIN ST", "ELM ST", "COMMERCE", "AKARD"][rng.randi() % 4])
	_solid(p + Vector3(-0.15, 0, -0.15), p + Vector3(0.15, 5.9, 0.15))

func board_both(f: Transform3D, u: float, v: float, w: float, s: String) -> void:
	_fb(f, "c:0c5a45", u, v, w, 1.7, 0.38, 0.06)
	for side: float in [1.0, -1.0]:
		var g := _at(f, u, v, w + side * 0.035) * Transform3D(Basis(Vector3.UP, 0.0 if side > 0.0 else PI), Vector3.ZERO)
		signs.text(g, s, 0.2, "neon_white", 1.55)

func _planter(p: Vector3, dir: Vector3, toward: Vector3, length: float) -> void:
	var f := Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), p)
	_fb(f, "concrete", 0, 0.25, 0, length, 0.5, 1.0, 0.04)
	_fb(f, "metal_dark", 0, 0.52, 0, length, 0.05, 1.0, 0.02)
	_fb(f, "c:0d1a12", 0, 0.55, 0, length - 0.35, 0.02, 0.65)
	for i in int(length * 3.0):
		var q := f * Vector3(rng.randf_range(-length * 0.42, length * 0.42), 0.54, rng.randf_range(-0.22, 0.22))
		kit.add_cyl("c:14452c", Transform3D(Basis.IDENTITY, q), rng.randf_range(0.14, 0.26), 0.0, rng.randf_range(0.35, 0.75), 5, false)
	for s: float in [-1.0, 1.0]:
		_fb(f, "neon_blue" if s > 0.0 else "neon_magenta", 0, 0.09, s * 0.505, length - 0.3, 0.04, 0.02)
		_rail(f * Vector3(-length * 0.5, 0.55, s * 0.46), f * Vector3(length * 0.5, 0.55, s * 0.46), "ledge")
	kit.add_collider_box(_at(f, 0, 0.27, 0), Vector3(length, 0.54, 1.0))

func _bench(p: Vector3, dir: Vector3, toward: Vector3, length: float) -> void:
	var f := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), p)
	for u: float in [-length * 0.38, length * 0.38]:
		_fb(f, "metal_dark", u, 0.2, 0, 0.12, 0.4, 0.5, 0.02)
		_fb(f, "metal_dark", u, 0.62, -0.3, 0.08, 0.6, 0.08, 0.02)
	for i in 3:
		_fb(f, "ramp_ply", 0, 0.44, -0.17 + i * 0.17, length, 0.07, 0.14, 0.015)
	for i in 2:
		_fb(f, "ramp_ply", 0, 0.66 + i * 0.19, -0.33, length, 0.13, 0.05, 0.015)
	_fb(f, "chrome", 0, 0.45, 0.26, length, 0.06, 0.04)
	_rail(f * Vector3(-length * 0.5, 0.49, 0.26), f * Vector3(length * 0.5, 0.49, 0.26), "ledge")
	kit.add_collider_box(_at(f, 0, 0.23, 0), Vector3(length, 0.46, 0.52))

func _bus_stop(p: Vector3, dir: Vector3, toward: Vector3) -> void:
	var f := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), p)
	for u: float in [-2.2, 2.2]:
		_fb(f, "metal_dark", u, 1.35, -0.7, 0.12, 2.7, 0.12, 0.02)
		_solid(f * Vector3(u, 0, -0.7) - Vector3(0.08, 0, 0.08), f * Vector3(u, 2.6, -0.7) + Vector3(0.08, 0, 0.08))
	_fb(f, "metal_dark", 0, 2.7, 0, 5.0, 0.14, 1.9, 0.04)
	_fb(f, "neon_blue", 0, 2.62, 0.9, 4.8, 0.04, 0.04)
	_fb(f, "glass", -0.95, 1.3, -0.74, 2.3, 1.9, 0.04)
	signs.poster(_at(f, 1.2, 1.4, -0.66), "ad_wanted" if p.x > 48.0 else "ad_tower", 1.05, "")
	signs.board(_at(f, -0.95, 2.4, -0.62), "DART // LINE 89", Vector2(2.2, 0.34), "neon_teal")
	_fb(f, "chrome", -0.95, 0.48, -0.55, 2.2, 0.09, 0.42, 0.02)
	_rail(f * Vector3(-2.5, 2.77, 0.93), f * Vector3(2.5, 2.77, 0.93), "rail")
	_fb(f, "chrome", 0, 2.76, 0.93, 5.0, 0.06, 0.06)
	kit.add_collider_box(_at(f, 0, 2.7, 0), Vector3(5.0, 0.14, 1.9))
	_pool(p.x, p.y, p.z, 4.0, SignKit.BLUE, 0.2)

func _barrier(p: Vector3, dir: Vector3, length: float) -> void:
	var profile := PackedVector2Array([Vector2(-0.3, 0), Vector2(0.3, 0), Vector2(0.14, 0.24), Vector2(0.09, 0.58), Vector2(-0.09, 0.58), Vector2(-0.14, 0.24)])
	var a := p - dir * length * 0.5
	var b := p + dir * length * 0.5
	kit.add_extrude("concrete", profile, PackedVector3Array([a, b]))
	for e: Vector3 in [a, b]:
		kit.add_box("hazard", Transform3D(Basis(dir.cross(Vector3.UP), Vector3.UP, dir), e + Vector3(0, 0.3, 0)), Vector3(0.34, 0.6, 0.1), 0.02)
	kit.add_extrude("chrome", PackedVector2Array([Vector2(-0.05, 0.57), Vector2(0.05, 0.57), Vector2(0.05, 0.62), Vector2(-0.05, 0.62)]), PackedVector3Array([a, b]))
	_rail(a + Vector3(0, 0.62, 0), b + Vector3(0, 0.62, 0), "ledge")
	kit.add_collider_box(Transform3D(Basis(dir.cross(Vector3.UP), Vector3.UP, dir), p + Vector3(0, 0.29, 0)), Vector3(0.3, 0.58, length))

# ------------------------------------------------------------------ shopfronts and walls

## Street level of one wall, 0.15..4.2. The building core behind it must be inset 0.45.
## blanks: wall positions (u) that stay a plain panel, for tags.
func _shopfront(f: Transform3D, width: float, blanks: Array[float] = [], awnings := true) -> void:
	var n := maxi(1, roundi(width / 6.2))
	var w := width / n
	var trim := "brick" if rng.randf() < 0.45 else "concrete_dark"
	for i in n + 1:
		var u := -width * 0.5 + i * w
		var uu := clampf(u, -width * 0.5 + 0.26, width * 0.5 - 0.26)
		_fb(f, trim, uu, 2.17, -0.2, 0.5, 4.05, 0.46, 0.05)
		_fb(f, "metal_dark", uu, 0.4, -0.18, 0.62, 0.5, 0.56, 0.05)
		_fb(f, "metal_dark", uu, 3.05, -0.18, 0.62, 0.2, 0.56, 0.04)
	_fb(f, "concrete_dark", 0, 4.12, -0.12, width, 0.28, 0.62, 0.05)
	for i in n:
		var u := -width * 0.5 + (i + 0.5) * w
		var blank := false
		for b in blanks:
			if absf(b - u) < w * 0.5 + 1.7:
				blank = true
		var nid := _neon()
		var col := _neon_color(nid)
		_fb(f, "metal_dark", u, 3.56, -0.2, w - 0.5, 0.82, 0.46, 0.03)
		if blank:
			_fb(f, "concrete", u, 1.65, -0.12, w - 0.45, 3.0, 0.24)
			_fb(f, trim, u, 0.3, -0.04, w - 0.45, 0.3, 0.14, 0.02)
			_fb(f, nid, u, 3.14, 0.05, w - 0.8, 0.05, 0.05)
			_fb(f, "metal_dark", u + w * 0.3, 3.5, 0.08, 0.6, 0.45, 0.14, 0.03)
			continue
		signs.text(_at(f, u, 3.57, 0.05), _shop_name(), 0.46, nid, w - 0.9, SignKit.FONT_BIG if rng.randf() < 0.5 else SignKit.FONT)
		_fb(f, nid, u, 3.14, 0.05, w - 0.8, 0.045, 0.045)
		var style := rng.randi() % 10
		if style < 2:
			# rolled-down shutter
			for r in 13:
				_fb(f, "metal_dark", u, 0.35 + r * 0.21, -0.2 + (0.025 if r % 2 == 0 else 0.0), w - 0.55, 0.19, 0.08, 0.02)
			_fb(f, "hazard", u, 0.22, -0.13, w - 0.55, 0.12, 0.08)
			_fb(f, "neon_red", u + w * 0.32, 2.85, -0.1, 0.14, 0.08, 0.04)
		else:
			var door := 1.25
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var gw := w - 0.55 - door
			var gu := u - side * door * 0.5
			var tint: Color = [Color("ffb566"), Color("6fd8ff"), Color("ff7ac0"), Color("8dffd0"), Color("e8eeff")][rng.randi() % 5]
			signs.panel(_at(f, gu, 1.82, -0.4), Vector2(gw, 2.45), "win:%s" % tint.to_html(false))
			_fb(f, "metal_dark", gu, 0.38, -0.3, gw, 0.45, 0.22, 0.03)
			_fb(f, "chrome", gu, 0.62, -0.32, gw, 0.05, 0.16)
			_fb(f, "metal_dark", gu, 2.62, -0.36, gw, 0.07, 0.07)
			for m in maxi(1, int(gw / 1.5)) + 1:
				_fb(f, "metal_dark", gu - gw * 0.5 + m * gw / maxi(1, int(gw / 1.5)), 1.82, -0.36, 0.08, 2.45, 0.08)
			# recessed door
			var du := u + side * (w * 0.5 - 0.25 - door * 0.5)
			_fb(f, "c:06080d", du, 1.55, -0.42, door, 2.8, 0.04)
			_fb(f, "metal_dark", du, 1.4, -0.38, door - 0.22, 2.5, 0.06, 0.02)
			signs.panel(_at(f, du, 1.85, -0.34), Vector2(0.28, 1.1), "win:%s" % tint.to_html(false))
			_fb(f, "chrome", du - side * 0.32, 1.25, -0.31, 0.06, 0.4, 0.06)
			_fb(f, "concrete", du, 0.19, -0.2, door, 0.08, 0.45, 0.02)
			_pool((f * Vector3(gu, 0, 1.0)).x, WALK + 0.008, (f * Vector3(gu, 0, 1.0)).z, 3.6, tint, 0.17)
		if awnings and rng.randf() < 0.4:
			var cloth: String = ["c:7a1038", "c:0f4f7c", "c:6b4a06", "c:0f5c4c", "c:3a1c6e"][rng.randi() % 5]
			var a := f * Vector3(u - w * 0.5 + 0.3, 2.72, 1.15)
			var b := f * Vector3(u + w * 0.5 - 0.3, 2.72, 1.15)
			var c := f * Vector3(u + w * 0.5 - 0.3, 3.12, 0.02)
			var d := f * Vector3(u - w * 0.5 + 0.3, 3.12, 0.02)
			var low := Vector3(0, -0.04, 0)
			kit.add_quad(cloth, a, b, c, d)
			kit.add_quad(cloth, b + low, a + low, d + low, c + low)
			_fb(f, cloth, u, 2.62, 1.15, w - 0.6, 0.2, 0.03)
			_fb(f, nid, u, 2.51, 1.15, w - 0.6, 0.03, 0.035)

## Detail on an upper facade between v0 and v1.
func _facade_detail(f: Transform3D, width: float, v0: float, v1: float, fins: bool) -> void:
	var v := v0 + 3.6
	var j := 0
	while v < v1 - 1.0:
		if j % 2 == 0:
			_fb(f, "concrete_dark", 0, v, 0.08, width + 0.12, 0.22, 0.2, 0.05)
		else:
			_fb(f, "metal_dark", 0, v, 0.04, width + 0.04, 0.08, 0.1)
		v += 3.6
		j += 1
	if fins:
		var step := rng.randf_range(4.5, 7.5)
		var u := -width * 0.5 + 0.6
		while u < width * 0.5 - 0.4:
			_fb(f, "metal_dark", u, (v0 + v1) * 0.5, 0.22, 0.2, v1 - v0, 0.44, 0.05)
			u += step
	else:
		for i in rng.randi_range(1, 3):
			var u := rng.randf_range(-width * 0.4, width * 0.4)
			var by := v0 + 3.6 * rng.randi_range(0, maxi(0, int((v1 - v0) / 3.6) - 2)) + 0.2
			var bw := rng.randf_range(2.6, 4.4)
			_fb(f, "concrete", u, by, 0.55, bw, 0.16, 1.1, 0.04)
			_fb(f, "metal_dark", u, by + 1.05, 1.06, bw, 0.07, 0.07)
			for k in 7:
				_fb(f, "metal_dark", u - bw * 0.5 + 0.04 + k * (bw - 0.08) / 6.0, by + 0.55, 1.06, 0.05, 1.0, 0.05)
			_fb(f, _neon(), u, by - 0.1, 1.08, bw - 0.2, 0.03, 0.03)
	for i in rng.randi_range(2, 4):
		var u := rng.randf_range(-width * 0.42, width * 0.42)
		var y := v0 + rng.randf_range(1.0, maxf(1.5, minf(14.0, v1 - v0 - 1.0)))
		_prop("prop_ac", f * Vector3(u, y, 0.34), _yaw(f.basis.z) + PI * 0.5)
		_fb(f, "metal_dark", u, y - 0.06, 0.3, 1.3, 0.08, 0.6)
	for i in rng.randi_range(1, 2):
		var u := (width * 0.5 - rng.randf_range(0.35, 1.6)) * (1.0 if rng.randf() < 0.5 else -1.0)
		var base := f * Vector3(u, v0, 0.24)
		kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, base), 0.13, 0.13, v1 - v0, 6)
		var y := 1.5
		while y < v1 - v0:
			_fb(f, "chrome", u, v0 + y, 0.2, 0.36, 0.1, 0.34)
			y += 3.2

## Blade signs, billboards and neon strips at readable height.
func _facade_signs(f: Transform3D, width: float, top: float) -> void:
	if width > 8.0 and rng.randf() < 0.75:
		var u := (width * 0.5 - 1.2) * (1.0 if rng.randf() < 0.5 else -1.0)
		var word := _blade_name()
		if 5.0 + word.length() * 0.6 < top:
			signs.blade(_at(f, u, 5.0 + word.length() * 0.3, 0.0), word, _neon(), 0.55)
	if width > 10.0 and top > 11.0 and rng.randf() < 0.7:
		var bw := minf(width * 0.55, rng.randf_range(6.0, 10.0))
		var y := 4.9 + bw * 0.29 + rng.randf_range(0.0, 2.5)
		var u := rng.randf_range(-width * 0.15, width * 0.15)
		if rng.randf() < 0.22:
			signs.poster(_at(f, u, minf(top - 4.0, 9.5), 0.62), "ad_wanted" if f.origin.x > 48.0 else "ad_tower", 3.6, "neon_red")
		else:
			signs.poster(_at(f, u, y, 0.62), ADS[rng.randi() % ADS.size()], bw, _neon())
	if rng.randf() < 0.5:
		var nid := _neon()
		var h := minf(top - 5.0, rng.randf_range(8.0, 26.0))
		var u := (width * 0.5 - 0.12) * (1.0 if rng.randf() < 0.5 else -1.0)
		_fb(f, nid, u, 4.6 + h * 0.5, 0.13, 0.09, h, 0.09)

# ------------------------------------------------------------------ towers

## A full building on rect (x/z). faces = outward normals that front a street.
func _building(rect: Rect2, height: float, faces: Array[Vector3], blanks: Dictionary = {}) -> void:
	var x0 := rect.position.x
	var z0 := rect.position.y
	var x1 := rect.end.x
	var z1 := rect.end.y
	var core_lo := Vector3(x0, WALK, z0)
	var core_hi := Vector3(x1, 4.2, z1)
	for n in faces:
		if n.x < 0:
			core_lo.x += 0.45
		elif n.x > 0:
			core_hi.x -= 0.45
		elif n.z < 0:
			core_lo.z += 0.45
		else:
			core_hi.z -= 0.45
	_box("concrete_dark", core_lo, core_hi)
	_solid(Vector3(x0, WALK, z0), Vector3(x1, 4.2, z1))
	for n in faces:
		var fw := rect.size.y if n.x != 0.0 else rect.size.x
		var mid := rect.get_center()
		var f := _face(mid.x + n.x * rect.size.x * 0.5, mid.y + n.z * rect.size.y * 0.5, n)
		var bl: Array[float] = []
		if blanks.has(n):
			for world: Vector3 in blanks[n]:
				bl.append((world - f.origin).dot(f.basis.x))
		_shopfront(f, fw, bl)
	var podium := minf(height, rng.randf_range(11.0, 18.0))
	var tiers: Array = [[rect, 4.2, podium]]
	if height - podium > 8.0:
		var shaft := rect.grow(-rng.randf_range(1.2, 2.8))
		var crown_h := rng.randf_range(4.0, 9.0) if height > 34.0 else 0.0
		tiers.append([shaft, podium, height - crown_h])
		if crown_h > 0.0:
			tiers.append([shaft.grow(-rng.randf_range(1.5, 3.0)), height - crown_h, height])
	var first := rng.randi() % 4
	for t in tiers.size():
		var r: Rect2 = tiers[t][0]
		var y0: float = tiers[t][1]
		var y1: float = tiers[t][2]
		var mat: String = FACADES[(first + t) % 4]
		_box(mat, Vector3(r.position.x, y0, r.position.y), Vector3(r.end.x, y1, r.end.y), 0.12)
		_solid(Vector3(r.position.x, y0, r.position.y), Vector3(r.end.x, y1, r.end.y))
		_cap(r, y1)
		for cx: float in [r.position.x, r.end.x]:
			for cz: float in [r.position.y, r.end.y]:
				_box("metal_dark", Vector3(cx - 0.22, y0, cz - 0.22), Vector3(cx + 0.22, y1 + 0.5, cz + 0.22), 0.07)
		for n in faces:
			var fw := r.size.y if n.x != 0.0 else r.size.x
			var mid := r.get_center()
			var f := _face(mid.x + n.x * r.size.x * 0.5, mid.y + n.z * r.size.y * 0.5, n)
			_facade_detail(f, fw, y0, y1, rng.randf() < 0.4)
			if t == 0:
				_facade_signs(f, fw, y1)
	var top: Rect2 = tiers[tiers.size() - 1][0]
	_roof(top, height)
	if tiers.size() > 1 and rng.randf() < 0.6:
		_neon_ring(top, height + 0.56, _neon())
		_neon_ring(tiers[0][0], podium + 0.56, _neon())

func _cap(r: Rect2, y: float) -> void:
	var a := r.position
	var b := r.end
	_box("concrete_dark", Vector3(a.x - 0.2, y - 0.15, a.y - 0.2), Vector3(b.x + 0.2, y + 0.5, a.y + 0.15), 0.06)
	_box("concrete_dark", Vector3(a.x - 0.2, y - 0.15, b.y - 0.15), Vector3(b.x + 0.2, y + 0.5, b.y + 0.2), 0.06)
	_box("concrete_dark", Vector3(a.x - 0.2, y - 0.15, a.y + 0.15), Vector3(a.x + 0.15, y + 0.5, b.y - 0.15), 0.06)
	_box("concrete_dark", Vector3(b.x - 0.15, y - 0.15, a.y + 0.15), Vector3(b.x + 0.2, y + 0.5, b.y - 0.15), 0.06)

func _neon_ring(r: Rect2, y: float, nid: String) -> void:
	var a := r.position - Vector2(0.22, 0.22)
	var b := r.end + Vector2(0.22, 0.22)
	_box(nid, Vector3(a.x, y, a.y), Vector3(b.x, y + 0.1, a.y + 0.1))
	_box(nid, Vector3(a.x, y, b.y - 0.1), Vector3(b.x, y + 0.1, b.y))
	_box(nid, Vector3(a.x, y, a.y), Vector3(a.x + 0.1, y + 0.1, b.y))
	_box(nid, Vector3(b.x - 0.1, y, a.y), Vector3(b.x, y + 0.1, b.y))

func _roof(r: Rect2, y: float) -> void:
	var mid := r.get_center()
	var tank := Vector3(mid.x - r.size.x * 0.2, y, mid.y + r.size.y * 0.18)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		kit.add_box("metal_dark", Transform3D(Basis.IDENTITY, tank + Vector3(s.x * 1.1, 0.9, s.y * 1.1)), Vector3(0.18, 1.8, 0.18))
	kit.add_cyl("container_rust", Transform3D(Basis.IDENTITY, tank + Vector3(0, 1.8, 0)), 1.8, 1.8, 2.6, 12)
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, tank + Vector3(0, 4.4, 0)), 1.9, 0.1, 0.9, 12)
	for i in 3:
		_prop("prop_ac", Vector3(mid.x + rng.randf_range(-0.3, 0.3) * r.size.x, y, mid.y - rng.randf_range(0.05, 0.35) * r.size.y), rng.randf() * TAU)
	var ant := Vector3(mid.x + r.size.x * 0.28, y, mid.y + r.size.y * 0.25)
	var h := rng.randf_range(4.0, 11.0)
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, ant), 0.16, 0.05, h, 6)
	for i in 3:
		kit.add_box("metal_dark", Transform3D(Basis.IDENTITY, ant + Vector3(0, h * (0.45 + i * 0.18), 0)), Vector3(1.3 - i * 0.35, 0.06, 0.06))
	kit.add_box("beacon:ff3040", Transform3D(Basis.IDENTITY, ant + Vector3(0, h + 0.12, 0)), Vector3(0.24, 0.24, 0.24), 0.08)

## Rooftop neon logo on a steel frame.
func _roof_logo(x: float, y: float, z: float, n: Vector3, size: float, word := "SHOEMONEY") -> void:
	var f := _face(x, z, n)
	for u: float in [-size * 0.45, size * 0.45]:
		_fb(f, "metal_dark", u, y + size * 0.6, -0.4, 0.3, size * 1.2, 0.3)
	_fb(f, "c:07090f", 0, y + size * 0.82, -0.2, size * 1.05, size * 0.95, 0.12)
	signs.panel(_at(f, 0, y + size * 0.88, 0.0), Vector2(size * 0.8, size * 0.8), "logo:1.15")
	signs.neon_frame(_at(f, 0, y + size * 0.82, -0.05), Vector2(size * 1.05, size * 0.95), "neon_blue", size * 0.022)
	_fb(f, "metal_dark", 0, y + size * 0.16, -0.1, size * 1.5, size * 0.28, 0.2)
	signs.text(_at(f, 0, y + size * 0.16, 0.03), word, size * 0.2, "neon_white", size * 1.4, SignKit.FONT_BIG)

# ------------------------------------------------------------------ Neon Row

func _neon_row() -> void:
	for side: float in [-1.0, 1.0]:
		var x0 := -46.0 if side < 0 else 10.0
		var x1 := x0 + 36.0
		# roofs are exactly y = 6: ground floor recessed, upper floor solid block
		_box("concrete_dark", Vector3(x0 + 0.45, WALK, -157.55), Vector3(x1 - 0.45, 4.2, -74.45))
		for k in 6:
			_box(["facade_c", "brick", "facade_a", "concrete", "facade_d", "brick"][(k + (2 if side > 0 else 0)) % 6], Vector3(x0, 4.2, -158.0 + k * 14.0), Vector3(x1, 6.0, -144.0 + k * 14.0))
		_flat("concrete_dark", x0, -158, x1, -74, 6.001)
		_solid(Vector3(x0, WALK, -158), Vector3(x1, 6.0, -74))
		var alley_x := x1 if side < 0 else x0
		var outer_x := x0 if side < 0 else x1
		# parapet on the three outer edges; the alley edge stays open
		for seg: Array in [[Vector3(x0, 6, -74.3), Vector3(x1, 6.3, -74)], [Vector3(x0, 6, -158), Vector3(x1, 6.3, -157.7)], [Vector3(minf(outer_x, outer_x - side * 0.3), 6, -157.7), Vector3(maxf(outer_x, outer_x - side * 0.3), 6.3, -74.3)]]:
			_box("concrete", seg[0], seg[1], 0.05)
			_solid(seg[0], seg[1])
		var an := Vector3(-side, 0, 0)
		var alley := _face(alley_x, -116, an)
		var blanks: Array[float] = [(Vector3(alley_x, 0, -100 if side < 0 else -124) - alley.origin).dot(alley.basis.x)]
		_shopfront(alley, 84.0, blanks)
		var south := _face((x0 + x1) * 0.5, -74, Vector3(0, 0, 1))
		var sb: Array[float] = [(Vector3(-28 if side < 0 else 28, 0, 0) - south.origin).dot(south.basis.x)]
		_shopfront(south, 36.0, sb)
		_shopfront(_face(outer_x, -116, -an), 84.0)
		for f: Transform3D in [alley, south, _face(outer_x, -116, -an)]:
			var width := 36.0 if f.basis.z.z > 0.5 else 84.0
			_fb(f, "concrete_dark", 0, 5.82, 0.02, width, 0.34, 0.08, 0.03)
			var u := -width * 0.5 + 3.0
			while u < width * 0.5 - 2.0:
				var nid := _neon()
				match rng.randi() % 4:
					0:
						signs.board(_at(f, u, 4.95, 0.14), _shop_name(), Vector2(4.4, 0.95), nid, SignKit.FONT_BIG)
					1:
						signs.poster(_at(f, u, 4.95, 0.2), ADS[rng.randi() % ADS.size()], 2.5, nid)
					2:
						_prop("prop_ac", f * Vector3(u, 4.45, 0.36), _yaw(f.basis.z) + PI * 0.5)
						_fb(f, "metal_dark", u, 4.4, 0.3, 1.3, 0.08, 0.6)
					3:
						var p := f * Vector3(u, 4.2, 0.2)
						kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.12, 0.12, 1.6, 6)
						_fb(f, nid, u + 1.2, 5.2, 0.08, 1.8, 0.08, 0.06)
				u += rng.randf_range(5.5, 7.5)
		# stacked vertical signs stay below the roof line
		for z: float in ([-88.0, -104.0] if side < 0 else [-96.0, -136.0, -152.0]):
			signs.blade(_at(_face(alley_x, z, an), 0, 4.45, 0.0), ["BBQ", "DOJO", "VOLT"][rng.randi() % 3], _neon(), 0.6)
	_market()
	for z: float in [-84.0, -108.0, -132.0]:
		_light(Vector3(-6.5, 3.4, z), SignKit.MAGENTA, 11.0, 1.5)
		_light(Vector3(6.5, 3.4, z - 12.0), SignKit.BLUE, 11.0, 1.5)
		_light(Vector3(0, 5.0, z - 6.0), SignKit.AMBER, 10.0, 0.9)
	# entrance arch
	for x: float in [-9.6, 9.6]:
		_box("metal_dark", Vector3(x - 0.3, WALK, -73.6), Vector3(x + 0.3, 7.0, -73.0), 0.08, true)
		_box("neon_magenta", Vector3(x - 0.05, 0.6, -73.0), Vector3(x + 0.05, 6.8, -72.96))
	var gate := _face(0, -73.1, Vector3(0, 0, 1))
	signs.board(_at(gate, 0, 6.35, 0.0), "NEON ROW NIGHT MARKET", Vector2(19.0, 1.3), "neon_magenta", SignKit.FONT_BIG)
	signs.text(_at(gate, 0, 5.45, 0.0), "OPEN 25 HOURS  //  NO COPS  //  CASH $ ONLY", 0.3, "neon_teal", 17.0)
	signs.panel(_at(gate, 0, 7.75, 0.0), Vector2(1.7, 1.7), "logo:1.1")

func _market() -> void:
	var kiosks: Array = [[-7.3, -89.0, 1.0], [7.3, -108.0, -1.0], [7.3, -131.0, -1.0]]
	for k: Array in kiosks:
		_prop("prop_kiosk", Vector3(k[0], WALK, k[1]), _yaw(Vector3(k[2], 0, 0)))
		_solid(Vector3(k[0] - 1.2, WALK, k[1] - 1.2), Vector3(k[0] + 1.2, 2.8, k[1] + 1.2))
		_pool(k[0] + k[2] * 1.5, WALK + 0.01, k[1], 5.0, SignKit.AMBER, 0.22)
	var stalls: Array = [[-7.8, -80.0, 1.0], [7.8, -81.0, -1.0], [7.8, -94.0, -1.0], [7.8, -118.0, -1.0], [7.8, -142.0, -1.0]]
	for s: Array in stalls:
		_stall(Vector3(s[0], WALK, s[1]), Vector3(s[2], 0, 0))
	var z := -79.0
	var i := 0
	while z > -108.0:
		_cable(Vector3(-9.9, 5.55, z), Vector3(9.9, 5.55, z + (2.5 if i % 2 == 0 else -2.5)), 0.6, true)
		z -= 8.5
		i += 1
	for p: Vector3 in [Vector3(-9.1, WALK, -96), Vector3(9.1, WALK, -100), Vector3(9.1, WALK, -153), Vector3(-9.1, WALK, -155.5)]:
		var n := Vector3(-signf(p.x), 0, 0)
		if rng.randf() < 0.6:
			_prop("prop_vending", p + n * 0.05, _yaw(n))
			_solid(p + Vector3(-0.5, 0, -0.6), p + Vector3(0.5, 2.1, 0.6))
			_pool(p.x + n.x * 1.2, p.y + 0.01, p.z, 3.0, SignKit.TEAL, 0.25)
		else:
			_prop("prop_dumpster", p + n * 0.1, _yaw(n))
			_solid(p + Vector3(-0.7, 0, -1.1), p + Vector3(0.7, 1.4, 1.1))
	for p: Vector3 in [Vector3(-6, WALK, -97), Vector3(5.5, WALK, -126), Vector3(5, WALK, -147)]:
		_steam(p)

func _stall(p: Vector3, front: Vector3) -> void:
	var f := Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), p)
	var cloth: String = ["g:8a1246:0.7", "g:11598c:0.7", "g:7d5708:0.7", "g:116b58:0.7"][rng.randi() % 4]
	var nid := _neon()
	_fb(f, "ramp_ply", 0, 0.95, 0.35, 3.2, 0.09, 1.0, 0.02)
	_fb(f, "metal_dark", 0, 0.45, 0.35, 3.0, 0.9, 0.85, 0.04)
	_fb(f, nid, 0, 0.12, 0.8, 2.9, 0.04, 0.03)
	for u: float in [-1.55, 1.55]:
		for w: float in [-0.7, 0.9]:
			_fb(f, "metal_dark", u, 1.35, w, 0.07, 2.7, 0.07)
	var a := f * Vector3(-1.8, 2.5, 1.35)
	var b := f * Vector3(1.8, 2.5, 1.35)
	var c := f * Vector3(1.8, 2.95, -0.8)
	var d := f * Vector3(-1.8, 2.95, -0.8)
	kit.add_quad(cloth, a, b, c, d)
	var low := Vector3(0, -0.04, 0)
	kit.add_quad(cloth, b + low, a + low, d + low, c + low)
	for i in 9:
		_fb(f, cloth if i % 2 == 0 else "c:cfd6df", -1.6 + i * 0.4, 2.38, 1.35, 0.38, 0.22, 0.02)
	signs.board(_at(f, 0, 2.95, 0.5), ["TACOS $4", "SYNTH BBQ", "PHONE UNLOCK", "EYES FIXED", "KOLACHE.SYS", "BOOTLEG RAM"][rng.randi() % 6], Vector2(2.6, 0.55), nid)
	for i in 14:
		var q := Vector3(rng.randf_range(-1.35, 1.35), 1.0, rng.randf_range(0.05, 0.7))
		var h := rng.randf_range(0.1, 0.35)
		if rng.randf() < 0.5:
			kit.add_cyl(["c:b0522a", "c:4a8a3a", "c:c9a227", "chrome"][rng.randi() % 4], _at(f, q.x, q.y, q.z), 0.11, 0.08, h, 7)
		else:
			_fb(f, ["c:8b2f4a", "c:2f5d8b", "metal_dark", "neon_teal"][rng.randi() % 4], q.x, q.y + h * 0.4, q.z, 0.22, h * 0.8, 0.2, 0.015)
	_fb(f, "neon_amber", 0, 2.45, 0.2, 2.4, 0.05, 0.08)
	_fb(f, "g:ffd9a0:1.6", 0, 2.6, 0.1, 2.8, 0.03, 0.5)
	_fb(f, "g:5a3a20:0.5", 0, 1.55, -0.68, 3.0, 1.9, 0.04)
	for r in 3:
		_fb(f, "metal_dark", 0, 1.1 + r * 0.45, -0.58, 2.9, 0.05, 0.18)
		for i in 12:
			_fb(f, ["c:b0522a", "c:4a8a3a", "c:c9a227", "c:2f7d9b", "c:9b2f6a"][rng.randi() % 5], -1.3 + i * 0.235, 1.25 + r * 0.45, -0.58, 0.13, rng.randf_range(0.12, 0.28), 0.12)
	for u: float in [-1.75, 1.75]:
		_lantern(f * Vector3(u, 1.95, 1.3), "g:ff3a4a:1.1")
	_solid(p + Vector3(-0.8, 0, -1.6), p + Vector3(0.8, 1.0, 1.6))
	_pool((f * Vector3(0, 0, 1.6)).x, p.y + 0.01, p.z, 4.0, SignKit.AMBER, 0.18)

func _cable(a: Vector3, b: Vector3, sag: float, lanterns: bool) -> void:
	var path := PackedVector3Array()
	for i in 9:
		var t := i / 8.0
		path.append(a.lerp(b, t) + Vector3(0, -sag * 4.0 * t * (1.0 - t), 0))
	kit.add_extrude("c:050609", PackedVector2Array([Vector2(-0.02, -0.02), Vector2(0.02, -0.02), Vector2(0, 0.02)]), path)
	if not lanterns:
		return
	var glow: String = ["g:ff3a4a:1.2", "g:ff8a30:1.2", "g:ff2e6a:1.1"][rng.randi() % 3]
	for i: int in [1, 3, 5, 7]:
		var q := path[i] + Vector3(0, -0.5, 0)
		kit.add_box("c:050609", Transform3D(Basis.IDENTITY, q + Vector3(0, 0.4, 0)), Vector3(0.015, 0.2, 0.015))
		_lantern(q, glow)

## Ribbed paper lantern, base at q.
func _lantern(q: Vector3, glow: String) -> void:
	kit.add_cyl(glow, Transform3D(Basis.IDENTITY, q), 0.07, 0.125, 0.11, 10)
	kit.add_cyl(glow, Transform3D(Basis.IDENTITY, q + Vector3(0, 0.11, 0)), 0.125, 0.125, 0.08, 10, false)
	kit.add_cyl(glow, Transform3D(Basis.IDENTITY, q + Vector3(0, 0.19, 0)), 0.125, 0.07, 0.11, 10)
	for y: float in [0.11, 0.18]:
		kit.add_cyl("c:2a0b10", Transform3D(Basis.IDENTITY, q + Vector3(0, y, 0)), 0.129, 0.129, 0.012, 10, false)
	for y: float in [-0.035, 0.3]:
		kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, q + Vector3(0, y, 0)), 0.075, 0.075, 0.035, 10)

func _steam(p: Vector3) -> void:
	_fb(Transform3D(Basis.IDENTITY, p), "metal_dark", 0, 0.015, 0, 1.0, 0.03, 0.6)
	for i in 4:
		_fb(Transform3D(Basis.IDENTITY, p), "c:020304", -0.36 + i * 0.24, 0.034, 0, 0.1, 0.008, 0.46)
	var g := Gradient.new()
	g.set_color(0, Color(0.6, 0.7, 0.95, 0.09))
	g.set_color(1, Color(0.75, 0.85, 1.0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = gt
	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.3)
	quad.material = mat
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 14.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.0
	pm.gravity = Vector3(0.12, 0.25, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.0))
	fade.add_point(0.2, Color(1, 1, 1, 0.8))
	fade.set_color(fade.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var gp := GPUParticles3D.new()
	gp.position = p + Vector3(0, 0.2, 0)
	gp.amount = 18
	gp.lifetime = 2.8
	gp.preprocess = 3.0
	gp.process_material = pm
	gp.draw_pass_1 = quad
	gp.visibility_range_end = 70.0
	add_child(gp)

# ------------------------------------------------------------------ downtown (E block)

func _downtown() -> void:
	var xs: Array[float] = [74, 102, 130, 158]
	for half: float in [-1.0, 1.0]:
		for i in 3:
			var z0 := -46.0 if half < 0 else 5.0
			var faces: Array[Vector3] = [Vector3(0, 0, half), Vector3(0, 0, -half)]
			var blanks: Dictionary = {}
			if i == 0:
				faces.append(Vector3(-1, 0, 0))
				blanks[Vector3(-1, 0, 0)] = [Vector3(74, 0, half * 26.0)]
			if i == 2:
				faces.append(Vector3(1, 0, 0))
			_building(Rect2(xs[i], z0, 28.0 if i < 2 else 28.0, 41.0), [34.0, 62.0, 44.0, 52.0, 26.0, 70.0][i + (3 if half > 0 else 0)], faces, blanks)
	_roof_logo(77.0, 34.5, -26.0, Vector3(-1, 0, 0), 9.0)
	signs.poster(_face(73.3, 22.0, Vector3(-1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 13.0, 0)), "ad_skate", 14.0, "neon_blue")
	signs.poster(_face(73.3, -24.0, Vector3(-1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 12.0, 0)), "ad_wanted", 5.0, "neon_amber")
	# cross alley dressing
	var x := 82.0
	var i := 0
	while x < 155.0:
		_cable(Vector3(x, 8.0 + (i % 3), -4.9), Vector3(x + 2.0, 8.0 + ((i + 1) % 3), 4.9), 0.7, i % 2 == 0)
		x += 9.0
		i += 1
	for q: Array in [[88.0, -4.0, 1.0], [116.0, 4.0, -1.0], [144.0, -4.0, 1.0]]:
		var p := Vector3(q[0], WALK, q[1])
		_prop("prop_dumpster", p, _yaw(Vector3(0, 0, q[2])))
		_solid(p + Vector3(-1.1, 0, -0.7), p + Vector3(1.1, 1.4, 0.7))
		var v := p + Vector3(5.0, 0, -0.25 * q[2])
		_prop("prop_vending", v, _yaw(Vector3(0, 0, q[2])))
		_solid(v + Vector3(-0.6, 0, -0.5), v + Vector3(0.6, 2.1, 0.5))
		_steam(p + Vector3(-5.0, 0, 3.0 * q[2]))
	_light(Vector3(96, 4.5, 0), SignKit.MAGENTA, 13.0, 1.6)
	_light(Vector3(130, 4.5, 0), SignKit.BLUE, 13.0, 1.6)
	_light(Vector3(71.5, 4.0, 0), SignKit.AMBER, 10.0, 1.2)

# ------------------------------------------------------------------ west strips and the Cut's rim

func _west() -> void:
	var lots: Array = [[-158.0, -130.0], [-130.0, -103.0], [-103.0, -74.0], [-46.0, -15.0], [-15.0, 18.0], [18.0, 46.0], [74.0, 101.0], [101.0, 130.0], [130.0, 158.0]]
	var heights: Array[float] = [22, 48, 30, 26, 66, 36, 40, 24, 56]
	for i in lots.size():
		var z0: float = lots[i][0]
		var z1: float = lots[i][1]
		var faces: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0)]
		var blanks: Dictionary = {}
		if i % 3 == 0:
			faces.append(Vector3(0, 0, -1))
		if i % 3 == 2:
			faces.append(Vector3(0, 0, 1))
		for t: Array in TAGS:
			var p: Vector3 = t[0]
			if p.x == -74.0 and p.z > z0 and p.z < z1:
				blanks[Vector3(1, 0, 0)] = [p]
		_building(Rect2(-103.0, z0, 29.0, z1 - z0), heights[i], faces, blanks)
	_roof_logo(-78.0, 26.5, -30.0, Vector3(1, 0, 0), 10.0)
	_roof_logo(-90.0, 6.0 + 24.0, 87.0, Vector3(1, 0, 0), 7.0, "OWN THE STREETS")
	# low warehouses beyond the Cut
	var z := -158.0
	var k := 0
	while z < 150.0:
		var d := rng.randf_range(20.0, 34.0)
		d = minf(d, 158.0 - z)
		if absf(z + d * 0.5) - d * 0.5 > 72.0 or (z > -46.0 and z + d < 46.0):
			var h := rng.randf_range(7.0, 17.0)
			var lo := Vector3(-159.0, WALK, z + 0.5)
			var hi := Vector3(-144.0, h, z + d - 0.5)
			_box(["brick", "concrete", "container_blue", "container_rust"][k % 4], lo, hi, 0.12, false)
			_solid(lo, hi)
			_cap(Rect2(lo.x, lo.z, hi.x - lo.x, hi.z - lo.z), h)
			var f := _face(-144.0, z + d * 0.5, Vector3(1, 0, 0))
			var u := -d * 0.5 + 1.0
			while u < d * 0.5 - 1.0:
				_fb(f, "metal_dark", u, h * 0.5, 0.12, 0.3, h - 0.2, 0.3, 0.05)
				u += 5.0
			var wu := -d * 0.5 + 3.5
			while wu < d * 0.5 - 1.5:
				var tint: String = ["ffb566", "6fd8ff", "8dffd0"][rng.randi() % 3]
				_fb(f, "metal_dark", wu, 1.85, 0.03, 3.3, 3.4, 0.08, 0.02)
				for r in 9:
					_fb(f, "c:222834", wu, 0.45 + r * 0.32, 0.09, 3.0, 0.27, 0.05)
				_fb(f, "g:%s:1.6" % tint, wu, 3.75, 0.12, 1.4, 0.1, 0.12)
				_pool(-142.2, WALK, (f * Vector3(wu, 0, 0)).z, 4.0, Color(tint), 0.22)
				var wy := 7.4
				while wy < h - 1.2:
					if rng.randf() < 0.65:
						signs.panel(_at(f, wu, wy, 0.04), Vector2(3.0, 1.1), "win:%s" % Color(tint).darkened(0.45).to_html(false))
						_fb(f, "metal_dark", wu, wy, 0.07, 3.1, 0.06, 0.04)
						for m in 5:
							_fb(f, "metal_dark", wu - 1.5 + m * 0.75, wy, 0.08, 0.07, 1.2, 0.06)
						_fb(f, "concrete_dark", wu, wy - 0.62, 0.1, 3.3, 0.1, 0.22, 0.02)
					wy += 2.6
				wu += 5.0
			signs.board(_at(f, 0, minf(h - 1.5, 5.6), 0.34), ["DOCK 7", "VOSS FREIGHT", "DEEP ELLUM DATA", "COLD STORAGE $", "TRINITY WATERWORKS"][k % 5], Vector2(minf(d - 4.0, 11.0), 1.6), _neon(), SignKit.FONT_BIG)
			if k % 3 == 1:
				signs.poster(_at(f, 0, h + 3.0, -1.0), ADS[k % ADS.size()], 10.0, _neon())
		z += d
		k += 1
	# rim promenade: low ledges and lamps
	for side_x: float in [-109.9, -141.2]:
		var zz := -150.0
		while zz <= 150.0:
			if absf(absf(zz) - 60.0) > 18.0:
				_barrier(Vector3(side_x, WALK, zz), Vector3(0, 0, 1), 8.0)
			zz += 30.0
	for lz: float in [-135.0, -88.0, -30.0, 30.0, 88.0, 135.0]:
		_lamp(Vector3(-106.3, WALK, lz), Vector3(-1, 0, 0), int(lz))

# ------------------------------------------------------------------ tags

func _tag_walls() -> void:
	for t: Array in TAGS:
		var pos: Vector3 = t[0]
		var n: Vector3 = t[1]
		var f := _face(pos.x, pos.z, n)
		if t[3]:
			_fb(f, "concrete", 0, 1.3, -0.2, 4.2, 2.6, 0.36, 0.04)
			_fb(f, "metal_dark", 0, 2.66, -0.2, 4.4, 0.14, 0.5, 0.03)
			_fb(f, "neon_blue" if pos.x < 0.0 else "neon_amber", 0, 2.76, -0.2, 4.2, 0.05, 0.05)
			for u: float in [-2.2, 2.2]:
				_fb(f, "metal_dark", u, 1.4, -0.2, 0.24, 2.8, 0.52, 0.05)
			kit.add_collider_box(_at(f, 0, 1.45, -0.2), Vector3(4.5, 2.6, 0.45))
			# something on the back so it reads from both sides
			var back := _at(f, 0, 0, -0.39) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
			signs.board(_at(back, 0, 1.65, 0.08), _shop_name(), Vector2(3.4, 0.8), _neon(), SignKit.FONT_BIG)
		# spray brackets
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				_fb(f, "neon_amber", su * 1.62, pos.y + sv * 0.8, 0.012, 0.3, 0.025, 0.012)
				_fb(f, "neon_amber", su * 1.76, pos.y + sv * 0.66, 0.012, 0.025, 0.3, 0.012)
		city.tag_spots.append({"pos": pos, "normal": n, "district": t[2]})
		_tag_quad(pos, n)

func _tag_quad(pos: Vector3, n: Vector3) -> void:
	var q := QuadMesh.new()
	q.size = Vector2(3.2, 1.38)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.FORWARD
	var right := up.cross(n).normalized()
	mi.transform = Transform3D(Basis(right, n.cross(right), n), pos + n * 0.02)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 120.0
	add_child(mi)
	_tag_nodes.append(mi)
	set_tag(_tag_nodes.size() - 1, "rival")

## Quads for the spots added after ours (the parks), so set_tag works for every index.
func finish_tags() -> void:
	for i in range(_tag_nodes.size(), city.tag_spots.size()):
		var spot: Dictionary = city.tag_spots[i]
		_tag_quad(spot.pos, (spot.normal as Vector3).normalized())

func _tag_material(owner: String) -> StandardMaterial3D:
	if not _tag_mats.has(owner):
		var m := StandardMaterial3D.new()
		var tex := signs.tex(SignKit.ADS + ("tag_shoe.png" if owner == "shoe" else "tag_rival.png"))
		m.albedo_texture = tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		m.roughness = 0.55
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission = Color.WHITE
		m.emission_energy_multiplier = 1.0 if owner == "shoe" else 0.22
		m.albedo_color = Color(1, 1, 1, 1.0 if owner == "shoe" else 0.82)
		_tag_mats[owner] = m
	return _tag_mats[owner]

func set_tag(index: int, owner: String) -> void:
	if index >= 0 and index < _tag_nodes.size():
		_tag_nodes[index].material_override = _tag_material(owner)

# ------------------------------------------------------------------ perimeter and sky

func _perimeter() -> void:
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(s * 168.0 - 0.5, -8, -169), Vector3(s * 168.0 + 0.5, 120, 169))
		_solid(Vector3(-169, -8, s * 168.0 - 0.5), Vector3(169, 120, s * 168.0 + 0.5))
		for c: float in [-60.0, 60.0]:
			_checkpoint(_face(c, s * 166.5, Vector3(0, 0, -s)))
			_checkpoint(_face(s * 166.5, c, Vector3(-s, 0, 0)))
	for side in 4:
		var n := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI * 0.5).snappedf(1.0)
		var tangent := Vector3.UP.cross(n)
		var t := -205.0
		var k := 0
		while t < 200.0:
			var w := rng.randf_range(20.0, 30.0)
			var centre := -n * rng.randf_range(188.0, 204.0) + tangent * (t + w * 0.5)
			_tower(centre, n, w, rng.randf_range(60.0, 160.0), k + side * 3)
			t += w + rng.randf_range(2.0, 7.0)
			k += 1
	# below everything, so no gap ever shows sky underfoot
	_flat("c:04050a", -600, -600, 600, 600, -9.0)

func _checkpoint(f: Transform3D) -> void:
	_fb(f, "concrete_dark", 0, 0.55, 0, 15.0, 1.1, 0.8, 0.12)
	_fb(f, "hazard", 0, 1.16, 0, 15.0, 0.12, 0.84)
	for u: float in [-7.2, 7.2]:
		_fb(f, "metal_dark", u, 2.8, 0, 0.6, 5.6, 0.6, 0.08)
		_fb(f, "beacon:ffb020", u, 5.75, 0, 0.3, 0.3, 0.3, 0.1)
	signs.board(_at(f, 0, 4.7, 0.1), "NOVA SECURITY // CITY LIMIT", Vector2(13.8, 1.3), "neon_amber", SignKit.FONT_BIG)
	for u in 9:
		_fb(f, "neon_amber", -6.0 + u * 1.5, 2.4, 0, 0.06, 2.4, 0.06)

func _tower(c: Vector3, n: Vector3, w: float, h: float, k: int) -> void:
	var tangent := Vector3.UP.cross(n)
	var half := tangent.abs() * w * 0.5 + n.abs() * 11.0
	var mid := h * rng.randf_range(0.55, 0.8)
	_box(FACADES[k % 4], c - half + Vector3(0, -8, 0), c + half + Vector3(0, mid, 0), 0.4)
	var top := half * 0.72
	_box(FACADES[(k + 1) % 4], c - top + Vector3(0, mid, 0), c + top + Vector3(0, h, 0), 0.4)
	var f := _face((c + n * 11.0).x, (c + n * 11.0).z, n)
	var nid := _neon()
	_neon_ring(Rect2(c.x - half.x, c.z - half.z, half.x * 2.0, half.z * 2.0), mid, nid)
	_neon_ring(Rect2(c.x - top.x, c.z - top.z, top.x * 2.0, top.z * 2.0), h, _neon())
	for u: float in [-w * 0.5 + 0.4, w * 0.5 - 0.4]:
		if rng.randf() < 0.55:
			_fb(f, nid, u, mid * 0.5, 0.2, 0.22, mid - 6.0, 0.2)
	for i in int(mid / 9.0):
		_fb(f, "concrete_dark", 0, 9.0 + i * 9.0, 0.15, w + 0.2, 0.5, 0.4)
	kit.add_box("beacon:ff3040", Transform3D(Basis.IDENTITY, c + Vector3(0, h + 3.0, 0)), Vector3(0.8, 0.8, 0.8), 0.2)
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, c + Vector3(0, h, 0)), 0.5, 0.2, 3.0, 6)
	match k % 5:
		0:
			signs.poster(_at(f, 0, rng.randf_range(16.0, 30.0), 0.8), ADS[rng.randi() % ADS.size()], w * 0.85, _neon())
		2:
			signs.poster(_at(f, 0, rng.randf_range(24.0, 36.0), 0.8), "ad_wanted" if c.x > 48.0 else "ad_tower", w * 0.4, "neon_red")
		4:
			signs.panel(_at(f, 0, mid - w * 0.42, 0.5), Vector2(w * 0.62, w * 0.62), "logo:1.1")

func _sky() -> void:
	var count := 30
	for i in count:
		var a := TAU * i / count
		var b := TAU * (i + 1) / count
		var p := Vector3(cos(a), 0, sin(a)) * 330.0
		var q := Vector3(cos(b), 0, sin(b)) * 330.0
		var up := Vector3(0, 150.0 + 40.0 * float(i % 3), 0)
		var down := Vector3(0, -10, 0)
		kit.add_quad("skyline", p + down, q + down, q + up, p + up, false, Rect2(i, 0, 1, 1))
	var lanes_sky: Array = [
		[Vector3(-320, 74, -90), Vector3(320, 74, -30), "4fc8ff"], [Vector3(320, 92, 50), Vector3(-320, 92, 100), "ff5aa0"],
		[Vector3(-60, 108, 320), Vector3(40, 108, -320), "ffc060"], [Vector3(150, 63, -320), Vector3(110, 63, 320), "8fe8ff"],
		[Vector3(-320, 130, 180), Vector3(320, 130, 140), "ff5aa0"], [Vector3(-150, 84, -320), Vector3(-200, 84, 320), "4fc8ff"],
	]
	for l: Array in lanes_sky:
		var a: Vector3 = l[0]
		var b: Vector3 = l[1]
		var right := (b - a).cross(Vector3.UP).normalized() * 0.9
		kit.add_quad("stream:" + l[2], a - right, b - right, b + right, a + right)
	_hologram(Vector3(0, 17.5, -60), 10.0)
	_hologram(Vector3(62, 30, 0), 7.0)

func _hologram(p: Vector3, size: float) -> void:
	var root := Node3D.new()
	root.position = p
	add_child(root)
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = signs.holo_material()
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	for r: float in [0.62, 0.72]:
		var torus := TorusMesh.new()
		torus.inner_radius = size * r
		torus.outer_radius = size * r + 0.07
		torus.rings = 48
		torus.ring_segments = 4
		torus.material = signs.material("neon_blue")
		var t := MeshInstance3D.new()
		t.mesh = torus
		t.position.y = -size * (r - 0.05)
		t.scale = Vector3(1, 0.6, 1)
		root.add_child(t)
	_spin.append(root)
	_light(p, SignKit.BLUE, 24.0, 1.6)

# ------------------------------------------------------------------ props

func _place_props() -> void:
	var heights := {"prop_vending": 2.1, "prop_dumpster": 1.45, "prop_ac": 0.72, "prop_kiosk": 3.3}
	var fallback := {"prop_vending": Vector3(1.1, 2.1, 0.8), "prop_dumpster": Vector3(2.1, 1.4, 1.2), "prop_ac": Vector3(1.6, 1.0, 0.8), "prop_kiosk": Vector3(2.4, 2.8, 1.8)}
	for name_: String in _props:
		var list: Array = _props[name_]
		if list.is_empty():
			continue
		var mesh: Mesh = null
		var fit := Transform3D.IDENTITY
		var path := PROPS + name_ + ".glb"
		if ResourceLoader.exists(path):
			var scene: Node = (load(path) as PackedScene).instantiate()
			for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
				var mi := node as MeshInstance3D
				var xf := mi.transform
				var up := mi.get_parent()
				while up != scene and up is Node3D:
					xf = (up as Node3D).transform * xf
					up = up.get_parent()
				mesh = mi.mesh
				var box := xf * mesh.get_aabb()
				var s: float = heights[name_] / maxf(0.01, box.size.y)
				var mid := box.get_center()
				fit = Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(-mid.x, -box.position.y, -mid.z) * s) * xf
				break
			scene.free()
		if mesh == null:
			var size: Vector3 = fallback[name_]
			var bm := BoxMesh.new()
			bm.size = size
			bm.material = signs.material("metal_dark")
			mesh = bm
			fit = Transform3D(Basis.IDENTITY, Vector3(0, size.y * 0.5, 0))
		var shade: Color = Color(0.42, 0.44, 0.52) if name_ != "prop_kiosk" else Color(0.75, 0.72, 0.78)
		var dim: Mesh = mesh.duplicate()
		for i in dim.get_surface_count():
			var m := dim.surface_get_material(i)
			if m is BaseMaterial3D:
				var copy := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				copy.albedo_color = shade
				dim.surface_set_material(i, copy)
		mesh = dim
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, (list[i] as Transform3D) * fit)
		var node := MultiMeshInstance3D.new()
		node.name = name_
		node.multimesh = mm
		add_child(node)

# ------------------------------------------------------------------ routes and marks

## Closed rounded rectangle, corner radius r, height from the ground underneath.
func _loop(lo: Vector2, hi: Vector2, r: float, clockwise: bool, step := 4.0) -> Rail:
	var pts := PackedVector3Array()
	var corners: Array = [[Vector2(hi.x - r, lo.y + r), -PI * 0.5], [Vector2(hi.x - r, hi.y - r), 0.0], [Vector2(lo.x + r, hi.y - r), PI * 0.5], [Vector2(lo.x + r, lo.y + r), PI]]
	var ring := PackedVector2Array()
	for c: Array in corners:
		for i in 9:
			var a: float = c[1] + PI * 0.5 * i / 8.0
			ring.append((c[0] as Vector2) + Vector2(cos(a), sin(a)) * r)
	if not clockwise:
		ring.reverse()
	for i in ring.size():
		var a := ring[i]
		var b := ring[(i + 1) % ring.size()]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			var p := a.lerp(b, float(k) / n)
			pts.append(Vector3(p.x, 0.0 if is_road(p.x, p.y) else WALK, p.y))
	return Rail.new(pts, "rail", true)

func _routes() -> void:
	# right-hand traffic: clockwise (seen from above) keeps to the inside lane
	for cw: bool in [true, false]:
		var h := 56.5 if cw else 63.5
		city.lanes.append(_loop(Vector2(-h, -h), Vector2(h, h), 9.0, cw))
	for cw: bool in [true, false]:
		city.walks.append(_loop(Vector2(-50.6, -50.6), Vector2(50.6, 50.6), 1.5, cw, 2.0))
		city.walks.append(_loop(Vector2(-69.4, -69.4), Vector2(69.4, 69.4), 1.5, cw, 1.0))
	city.walks.append(_loop(Vector2(-50.6, -163.0), Vector2(50.6, -69.4), 1.5, true, 2.0))
	city.walks.append(_loop(Vector2(69.4, -50.6), Vector2(163.0, 50.6), 1.5, false, 2.0))
	city.walks.append(_loop(Vector2(-4.2, -154.0), Vector2(4.2, -76.0), 2.0, true, 2.0))
	city.walks.append(_loop(Vector2(-106.5 - 0.0, -50.6), Vector2(-69.4, 50.6), 1.0, true, 2.0))

func _marks() -> void:
	city.marks["neon_row"] = Vector3(0, 0.2, -77)
	city.marks["roof_west"] = Vector3(-28, 6.05, -112)
	city.marks["roof_east"] = Vector3(28, 6.05, -112)
