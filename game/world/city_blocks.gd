class_name CityBlocks
extends Node3D
## Everything that is not a skate park: streets, sidewalks, buildings, Neon Row market, signage, skyline, lanes.

const Kit := preload("res://world/mesh_kit.gd")
const Plain := preload("res://look/plain.gd")
const SignKit := preload("res://world/signs.gd")
const Tags := preload("res://world/tags.gd")
const PROPS := "res://assets/models/props/"
const WALK := 0.15
const BEVEL := 0.15
const MAX_LIGHTS := 58
const SHOP_DEPTH := CityShops.DEPTH
## Building archetypes.
const BALCONY := 0
const DECO := 1
const DIAGRID := 2
const BRICK := 3
const CAPSULE := 4
const BRUTAL := 5
const SHOPHOUSE := 6
const REFINERY := 7
const ROUND := 8
const BLADES: PackedStringArray = ["RAMEN", "CHROME", "TACOS", "HOTEL", "BBQ", "KARAOKE", "PAWN", "BOOTS", "VOLT", "BYTES", "SYNTH", "CASINO", "DOJO", "TATTOO", "$$$"]
const ADS: PackedStringArray = ["ad_chrome", "ad_energy", "ad_noodle", "ad_rodeo", "ad_catfish", "ad_armadillo", "ad_dental"]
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
var far: Kit ## everything beyond the walls, one mesh per material
var signs: SignKit
var rng := RandomNumberGenerator.new()
var street := StreetProps.new()
var shops: CityShops
var facades: CityFacades
var massing: CityMassing
var life: CityLife
var zone := "Diamond Plaza" ## district the builder is working in: picks colours, materials and lamps
var _props: Dictionary = {"prop_dumpster": []}
var _lights := 0
var _tag_nodes: Array[MeshInstance3D] = []
var _tag_mats: Dictionary = {}
var _spin: Array[Node3D] = []
var _sweep: Array[Node3D] = []
var _time := 0.0
var _blade_i := 0
var _vents := 0
var _vend_i := 0
var _small := false ## street clutter: no shadows, culled at distance
var _prop_count := 0
var _edge_props: Dictionary = {}
var _drones: Array[Node3D] = []
var beside: Array[Rail] = [] ## the parks' rails, laid already but not yet the city's
var ads: Array[Vector3] = [] ## middle of every ad panel a rider could meet: test_parks holds them clear of the lines
var _parts: Dictionary = {} ## sector|kind -> [Array[Transform3D], PackedColorArray]

func build(c: City) -> void:
	city = c
	rng.seed = 2089
	signs = SignKit.new()
	shops = CityShops.new(self)
	facades = CityFacades.new(self)
	massing = CityMassing.new(self)
	life = CityLife.new(signs)
	add_child(life)
	kit = Kit.new(signs.material)
	kit.remap = signs.remap
	kit.flat_ids = signs.is_flat
	signs.kit = kit
	far = Kit.new(signs.material)
	far.chunk_size = 5000.0
	far.remap = signs.remap
	far.flat_ids = func(_id: String) -> bool: return true
	for step: Callable in [_ground, _road_paint, _street_furniture, _clutter, _neon_row, _downtown, _west, _tag_walls, _perimeter, _districts, _sidewalk_kit, _gutters, _line_lights, _rim_life, _mid_air, _street_life, _wild_life, _in_far.bind(_landmarks), _in_far.bind(_yard_works), _in_far.bind(_freeway), _sky, _hover_traffic, _routes, _marks]:
		step.call()
		if c.breathe.is_valid():
			await c.breathe.call()
	kit.commit(self)
	if c.breathe.is_valid():
		await c.breathe.call()
	print_verbose("city: %d street props, per block edge %s" % [_prop_count, str(_edge_props.values())])
	far.commit(self, false)
	_commit_parts()
	if c.breathe.is_valid():
		await c.breathe.call()
	life.commit()
	_place_props()
	if c.breathe.is_valid():
		await c.breathe.call()
	street.commit(self, signs.street_material())
	var game := get_node_or_null("/root/G") if is_inside_tree() else null
	if game != null:
		game.connect("boss_hp", _on_boss_hp)

const HUSH := 0.72
var _hush := 0.0
var _hush_to := 0.0

func _on_boss_hp(title: String, fraction: float) -> void:
	_hush_to = HUSH if fraction >= 0.0 and title.begins_with("BARON VOSS") else 0.0

func _process(delta: float) -> void:
	_time += delta
	if _hush != _hush_to:
		_hush = move_toward(_hush, _hush_to, delta * 0.5)
		signs.hush(_hush)
	for n in _spin:
		if n.has_meta("roll"):
			n.rotate_z(delta * float(n.get_meta("roll")))
		else:
			n.rotate_y(delta * float(n.get_meta("spin", 0.6)))
	for d in _drones:
		var w: Array = d.get_meta("home")
		var t := _time * float(w[3]) + float(w[2])
		var r: float = w[1]
		d.position = (w[0] as Vector3) + Vector3(sin(t) * r, sin(_time * 0.9 + float(w[2])) * 0.5, sin(t * 2.0) * r * 0.45)
		d.rotation.y = atan2(cos(t), 2.0 * cos(t * 2.0) * 0.45) + PI * 0.5
	for n in _sweep:
		var w: Array = n.get_meta("sweep")
		n.rotation.y = float(w[0]) + sin(_time * float(w[1])) * 1.1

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

## Pool of light stretched along a frame: u and w place its centre, du along the wall, dw out of it.
func _glow(f: Transform3D, u: float, w: float, du: float, dw: float, color: Color, power: float) -> void:
	var x := f.basis.x * du * 0.5
	var z := f.basis.z * dw * 0.5
	var o := f * Vector3(u, 0, w)
	o.y = f.origin.y + (WALK if f.origin.y < 0.01 else 0.0) + 0.021
	kit.add_quad("pool:%s:%.2f" % [color.to_html(false), power], o - x + z, o + x + z, o + x - z, o - x - z)

## Light thrown up or down a wall: a soft patch in its own plane.
func _wash(f: Transform3D, u: float, v: float, w: float, du: float, dv: float, color: Color, power: float) -> void:
	kit.add_quad("pool:%s:%.2f" % [color.to_html(false), power], f * Vector3(u - du * 0.5, v - dv * 0.5, w), f * Vector3(u + du * 0.5, v - dv * 0.5, w), f * Vector3(u + du * 0.5, v + dv * 0.5, w), f * Vector3(u - du * 0.5, v + dv * 0.5, w))

## Soft contact shadow under something standing on the ground.
func _shade(f: Transform3D, du: float, dw: float, strength := 0.55) -> void:
	var x := f.basis.x * du * 0.5
	var z := f.basis.z * dw * 0.5
	var o := f.origin + Vector3(0, 0.012, 0)
	kit.add_quad("shade:%.2f" % strength, o - x + z, o + x + z, o + x - z, o - x - z)

## Leaf cluster: two crossed cards.
func _card(p: Vector3, size: float, yaw: float, tint: Color) -> void:
	for i in 2:
		_part("card", Transform3D(Basis(Vector3.UP, yaw + i * PI * 0.5) * Basis(Vector3.RIGHT, 0.25 - i * 0.5) * Basis.from_scale(Vector3(size, size, 1.0)), p), tint)

func _lin(color: Color, energy: float) -> Color:
	var out := color.srgb_to_linear() * energy
	out.a = 1.0
	return out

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
	var room: String = shops._turn("sign" + zone, CityShops.ZONES[zone].rooms)
	return shops._turn(room, CityShops.NAMES[room])

## Work in the district that owns this point.
func _enter(x: float, z: float) -> void:
	zone = city.district_at(Vector3(x, 0, z))

func _zone_pick(key: String) -> String:
	var list: Array = CityShops.ZONES[zone][key]
	return list[rng.randi() % list.size()]

func _blade_name() -> String:
	_blade_i = (_blade_i + 4) % BLADES.size()
	return BLADES[_blade_i]

func _neon() -> String:
	return _zone_pick("neon")

func _neon_color(id: String) -> Color:
	return SignKit.NEONS[SignKit.NEON_IDS.find(id)]

## The Crosstown cable (world/parks/secrets.gd) crosses the street here, y 6.8 falling to 4.0, with a rider on it.
const CABLE_A := Vector2(48.0, -88.0)
const CABLE_B := Vector2(72.9, -113.0)
var tall: PackedVector3Array = [] ## where everything over head height on the pavements stands, for the test

func _under_cable(x: float, z: float, pad := 3.4) -> bool:
	var p := Vector2(x, z)
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, CABLE_A, CABLE_B)) < pad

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
	# block interiors: paving in the district's own stone, cast slabs along the Cut
	# every district walks on its own stuff: pale stone, red brick, green-grey concrete, rusted plate, black marble
	var ground: Array = GROUND[city.district_at(Vector3(cx, 0, cz))]
	_flat(ground[0] if is_sidewalk(cx, cz) else ground[1], x0 + l, z0 + t, x1 - r, z1 - b, WALK, true)
	var o := [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)]
	var inr := [Vector3(x0 + l, WALK, z0 + t), Vector3(x1 - r, WALK, z0 + t), Vector3(x1 - r, WALK, z1 - b), Vector3(x0 + l, WALK, z1 - b)]
	var on := [t, r, b, l]
	for s in 4:
		if on[s] > 0.0:
			var k := (s + 1) % 4
			kit.add_quad("curb", o[k], o[s], inr[s], inr[k], true)

## [pavement, block floor] per district.
const GROUND: Dictionary = {
	"Diamond Plaza": ["concrete", "t:stone:5c5f69"], "Neon Row": ["concrete", "t:brick:6e3a30"], "The Cut": ["t:concrete:56685c", "t:concrete:44544a"],
	"Razorback Yard": ["t:plate:8a5a3c", "t:rust:74482e"], "Chrome Heights": ["concrete", "t:marble:38323a"],
}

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
				# drains and manholes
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
	for i in 5:
		var u := (i - 2) * 0.2
		var half := sqrt(0.24 - u * u)
		_flat("c:3a404c", p.x - half, p.z + u - 0.045, p.x + half, p.z + u + 0.045, 0.018)

# ------------------------------------------------------------------ street furniture

func _street_furniture() -> void:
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
	# lamps last: they step aside for the ledges and rails just laid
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
					if _under_cable(x, z, 5.0):
						z += 7.4
					# along the kerb until it stands clear of every line
					for off: float in [0.0, -2.0, 2.0, -4.0, 4.0]:
						var at := Vector3(x + (0.0 if ns else off), WALK, z + (off if ns else 0.0))
						if _line_clear(at):
							_lamp(at, toward, lamp_i)
							break
					lamp_i += 1
				side = -side
				p += 22.0

## Is this spot of pavement out of every rider's way: not beside a rail, nor in the `past` m he flies on from its end.
func _line_clear(p: Vector3, past := 4.0, rails: Array[Rail] = city.rails) -> bool:
	var at := Vector2(p.x, p.z)
	for r: Rail in rails:
		var n := r.points.size()
		if n < 2 or r.kind == "post" or absf(r.points[0].y - p.y) > 2.5:
			continue
		var line := r.points.duplicate()
		if not r.closed:
			var head := line[0] - line[1]
			var tail := line[n - 1] - line[n - 2]
			line.insert(0, line[0] + Vector3(head.x, 0, head.z).normalized() * past)
			line.append(line[n] + Vector3(tail.x, 0, tail.z).normalized() * past)
		for i in line.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, Vector2(line[i].x, line[i].z), Vector2(line[i + 1].x, line[i + 1].z))) < 1.5:
				return false
	return true

const STREET_LIFE: Array[float] = [-132.0, -98.0, -75.0, 78.0, 112.0, 134.0]
const CIVIC_TREES: Array[float] = [-25.5, -12.0, 12.0, 25.5]
const CLUTTER: Array[float] = [-149.0, -118.0, -84.0, -17.0, 19.0, 84.0, 118.0, 149.0]

## Small things that make a pavement read as lived in, plus glowing ad totems.
func _clutter() -> void:
	var i := 0
	for ns: bool in [true, false]:
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				for along: float in CLUTTER:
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
					# a panel fills the view of whoever comes off a line: eight metres, and the parks' lines count
					match i % 4 if i % 4 != 0 or _line_clear(p, 8.0, city.rails + beside) else 3:
						0:
							# totem: ad on both broad faces, read along the pavement
							var turned := _at(f, 0, 0, 0) * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
							_fb(turned, "metal_dark", 0, 1.3, 0, 1.15, 2.6, 0.22, 0.06)
							for s: float in [0.0, PI]:
								var face := turned * Transform3D(Basis(Vector3.UP, s), Vector3.ZERO)
								signs.panel(_at(face, 0, 1.45, 0.115), Vector2(0.95, 1.7), "p:ad_wanted" if p.x > 48.0 else "p:ad_lost")
								signs.neon_frame(_at(face, 0, 1.45, 0.12), Vector2(1.02, 1.77), "neon_blue", 0.035)
							kit.add_collider_box(_at(turned, 0, 1.3, 0), Vector3(1.15, 2.6, 0.24))
							ads.append(p + Vector3.UP * 1.45)
							_pool(p.x, p.y, p.z, 3.4, SignKit.BLUE, 0.2)
						1:
							_drop("hydrant", f, 0, 0, 0.0)
						2:
							# payphone on a post under a lit hood
							_p(f, 0, 0.55, -0.12, 0.12, 1.1, 0.12, Color("2a2e38"))
							street.put("payphone", _at(f, 0, 1.0, 0.06))
							_p(f, 0, 2.12, 0.1, 0.8, 0.08, 0.7, Color("20242e"))
							_p(f, 0, 1.55, -0.2, 0.8, 1.2, 0.05, Color("20242e"))
							_g(f, 0, 2.06, 0.1, 0.5, 0.03, 0.4, Color("dff0ff"), 5.0)
							_shade(f, 1.1, 1.0)
							kit.add_collider_box(_at(f, 0, 1.05, 0), Vector3(0.7, 2.1, 0.5))
						3:
							_drop("trashcan", f, 0, 0, i * 1.1)

func _lamp(p: Vector3, toward: Vector3, i: int) -> void:
	tall.append(p)
	tall.append(p + toward * 1.9)
	_enter(p.x, p.z)
	var style: Dictionary = CityShops.ZONES[zone]
	var color := Color(style.lamp as String)
	if zone == "The Cut" and i % 2 != 0:
		color = Color("ffb46a") # every other lamp down there is still sodium
	var glow := "g:%s:2.6" % color.to_html(false)
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.22, 0.2, 0.45, 8)
	kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, p), 0.11, 0.07, 6.2, 8)
	kit.add_cyl(glow, Transform3D(Basis.IDENTITY, p + Vector3(0, 1.1, 0)), 0.125, 0.125, 0.06, 8, false)
	_shade(Transform3D(Basis.IDENTITY, p), 1.0, 1.0, 0.7)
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
	# the pool runs along the kerb, so a row of lamps reads as a lit line to follow
	_glow(Transform3D(f.basis, Vector3(p.x, p.y - WALK if p.y > WALK else 0.0, p.z)), 0, 1.3, 19.0, 7.5, color, 0.2)
	_solid(p + Vector3(-0.12, 0, -0.12), p + Vector3(0.12, 6.0, 0.12))
	if absf(p.x) < 100.0 and absf(p.z) < 100.0:
		_light(head + Vector3(0, -0.4, 0), color, 13.0, 2.2)
	if i % 3 == 0:
		var across := Vector3.UP.cross(toward)
		for s: float in [-1.0, 1.0]:
			var bf := Transform3D(Basis(Vector3.UP.cross(across * s), Vector3.UP, across * s), p + Vector3(0, 4.1, 0) - toward * 0.55 + across * s * 0.03)
			kit.add_box("c:0b1430", _at(bf, 0, 0, -0.02), Vector3(0.85, 1.9, 0.02))
			_g(bf, 0, 0.88, 0.0, 0.85, 0.05, 0.03, color, 3.0)
			_g(bf, 0, 0.42, 0.0, 0.5, 0.5, 0.02, Color(style.accent[0] as String), 0.0 if SignKit.mute else 2.2)
			_p(bf, 0, 0.42, 0.012, 0.36, 0.36, 0.02, Color("0b1430"))
			signs.text(_at(bf, 0, -0.25, 0.0), style.flag, 0.55, "neon_white", 0.72, SignKit.FONT_BIG)
			signs.text(_at(bf, 0, -0.75, 0.0), style.flag2, 0.1, "g:%s:2.0" % color.to_html(false), 0.76)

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
	_fb(f, "t:stone:8a8e98", 0, 0.25, 0, length, 0.5, 1.0, 0.04)
	_fb(f, "metal_dark", 0, 0.52, 0, length, 0.05, 1.0, 0.02)
	_fb(f, "c:0d1a12", 0, 0.55, 0, length - 0.35, 0.02, 0.65)
	for i in int(length * 1.7):
		var q := f * Vector3(rng.randf_range(-length * 0.42, length * 0.42), 0.8, rng.randf_range(-0.15, 0.15))
		_card(q, rng.randf_range(0.6, 0.95), rng.randf() * PI, Color("6a9a5a"))
	_shade(f, length + 0.7, 1.9)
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
		_fb(f, "t:shutter:a8683a", 0, 0.44, -0.17 + i * 0.17, length, 0.07, 0.14, 0.015)
	for i in 2:
		_fb(f, "ramp_ply", 0, 0.66 + i * 0.19, -0.33, length, 0.13, 0.05, 0.015)
	_fb(f, "chrome", 0, 0.45, 0.26, length, 0.06, 0.04)
	_rail(f * Vector3(-length * 0.5, 0.49, 0.26), f * Vector3(length * 0.5, 0.49, 0.26), "ledge")
	kit.add_collider_box(_at(f, 0, 0.23, 0), Vector3(length, 0.46, 0.52))

func _bus_stop(p: Vector3, dir: Vector3, toward: Vector3) -> void:
	var f := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), p)
	for u: float in [-2.2, 2.2]:
		_fb(f, "metal_dark", u, 1.35, -0.7, 0.12, 2.7, 0.12, 0.02)
		# a black column beside a line reads too late: amber at board height, a lit edge above
		for v: float in [0.55, 0.95]:
			_fb(f, "g:ffb020:2.4", u, v, -0.7, 0.15, 0.2, 0.15)
		_fb(f, "g:dff4ff:1.6", u, 1.9, -0.63, 0.03, 1.3, 0.02)
		_solid(f * Vector3(u, 0, -0.7) - Vector3(0.08, 0, 0.08), f * Vector3(u, 2.6, -0.7) + Vector3(0.08, 0, 0.08))
	_fb(f, "metal_dark", 0, 2.7, 0, 5.0, 0.14, 1.9, 0.04)
	_fb(f, "neon_blue", 0, 2.62, 0.9, 4.8, 0.04, 0.04)
	_fb(f, "glass", -0.95, 1.3, -0.74, 2.3, 1.9, 0.04)
	signs.poster(_at(f, 1.2, 1.4, -0.66), "ad_wanted" if p.x > 48.0 else "ad_lost", 1.05, "")
	ads.append(f * Vector3(1.2, 1.4, -0.66))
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

# ------------------------------------------------------------------ towers
func _cap(r: Rect2, y: float) -> void:
	var a := r.position
	var b := r.end
	_box("concrete_dark", Vector3(a.x - 0.2, y - 0.15, a.y - 0.2), Vector3(b.x + 0.2, y + 0.5, a.y + 0.15), 0.06)
	_box("concrete_dark", Vector3(a.x - 0.2, y - 0.15, b.y - 0.15), Vector3(b.x + 0.2, y + 0.5, b.y + 0.2), 0.06)
	_box("concrete_dark", Vector3(a.x - 0.2, y - 0.15, a.y + 0.15), Vector3(a.x + 0.15, y + 0.5, b.y - 0.15), 0.06)
	_box("concrete_dark", Vector3(b.x - 0.15, y - 0.15, a.y + 0.15), Vector3(b.x + 0.2, y + 0.5, b.y - 0.15), 0.06)

## A drawing in glass tube on a roof frame: the city's own businesses have their own marks. paths are in metres round (u, v).
func _tube_art(f: Transform3D, u: float, v: float, w: float, scale_: float, paths: Array, thick: float, mat: String) -> void:
	for path: Array in paths:
		for i in path.size() - 1:
			var a: Vector2 = path[i]
			var b: Vector2 = path[i + 1]
			_beam(f * Vector3(u + a.x * scale_, v + a.y * scale_, w), f * Vector3(u + b.x * scale_, v + b.y * scale_, w), thick, mat)

const FISH: Array = [[Vector2(-1.0, 0.0), Vector2(-0.8, 0.2), Vector2(-0.5, 0.32), Vector2(-0.1, 0.34), Vector2(0.3, 0.24), Vector2(0.62, 0.06), Vector2(0.8, 0.02),
	Vector2(1.02, 0.26), Vector2(0.96, 0.0), Vector2(1.02, -0.26), Vector2(0.8, -0.02), Vector2(0.6, -0.08), Vector2(0.3, -0.2), Vector2(-0.1, -0.28), Vector2(-0.5, -0.26), Vector2(-0.8, -0.16), Vector2(-1.0, 0.0)],
	[Vector2(-0.24, 0.35), Vector2(-0.04, 0.58), Vector2(0.12, 0.54), Vector2(0.08, 0.32)], [Vector2(-0.56, 0.28), Vector2(-0.48, 0.03), Vector2(-0.56, -0.22)]]
const WHISKERS: Array = [[Vector2(-0.98, 0.03), Vector2(-1.16, 0.12), Vector2(-1.3, 0.26), Vector2(-1.42, 0.22)], [Vector2(-0.98, -0.04), Vector2(-1.14, -0.1), Vector2(-1.26, -0.26), Vector2(-1.4, -0.24)],
	[Vector2(-0.94, -0.07), Vector2(-1.02, -0.22), Vector2(-1.1, -0.38), Vector2(-1.24, -0.42)], [Vector2(-0.82, 0.06), Vector2(-0.76, 0.12), Vector2(-0.7, 0.06), Vector2(-0.76, 0.0), Vector2(-0.82, 0.06)]]
const BOWL: Array = [[Vector2(-0.5, 0.0), Vector2(0.5, 0.0), Vector2(0.42, -0.22), Vector2(0.24, -0.38), Vector2(-0.24, -0.38), Vector2(-0.42, -0.22), Vector2(-0.5, 0.0)], [Vector2(0.1, 0.02), Vector2(0.44, 0.52)], [Vector2(0.22, 0.02), Vector2(0.54, 0.48)]]
const BOWL_STEAM: Array = [[Vector2(-0.3, 0.1), Vector2(-0.38, 0.22), Vector2(-0.26, 0.34), Vector2(-0.34, 0.48)], [Vector2(-0.08, 0.1), Vector2(-0.16, 0.22), Vector2(-0.04, 0.34), Vector2(-0.12, 0.48)]]

## The cold store's catfish over its name, on a steel frame.
func _roof_fish(x: float, y: float, z: float, n: Vector3) -> void:
	if SignKit.mute:
		return
	var f := _face(x, z, n)
	for u: float in [-5.0, 5.0]:
		_fb(f, "metal_dark", u, y + 4.5, -0.4, 0.3, 9.0, 0.3)
	for v: float in [3.4, 5.6, 8.0]:
		_fb(f, "metal_dark", 0, y + v, -0.3, 12.5, 0.14, 0.14)
	_tube_art(f, 0.6, y + 6.0, 0.0, 5.0, FISH, 0.2, "b:5aebff:2.0")
	_tube_art(f, 0.6, y + 6.0, 0.05, 5.0, WHISKERS, 0.15, "b:ffb040:1.9")
	_fb(f, "c:07090f", 0, y + 1.7, -0.1, 14.0, 2.6, 0.2)
	signs.text(_at(f, 0, y + 2.1, 0.03), "CATFISH COLD STORAGE", 1.2, "b:ffb040:1.8", 13.0, SignKit.FONT_BIG)
	signs.text(_at(f, 0, y + 0.9, 0.03), "WE KEEP THINGS", 0.5, "b:5aebff:1.6", 12.0)

## District name in open letters on a roof frame: the first thing that tells you where you are heading.
func _roof_name(x: float, y: float, z: float, n: Vector3, word: String, width: float, mat: String) -> void:
	if SignKit.mute:
		return
	var f := _face(x, z, n)
	var tall := signs.text(_at(f, 0, y + 3.4, 0.2), word, 3.4, mat, width, SignKit.FONT_BIG)
	for i in 7:
		var u := (i / 6.0 - 0.5) * tall
		_strut(f * Vector3(u, y, -0.2), f * Vector3(u, y + 5.3, -0.2), 0.16, Color("20242e"))
		_strut(f * Vector3(u, y, -2.4), f * Vector3(u, y + 4.0, -0.2), 0.12, Color("20242e"))
	for v: float in [1.3, 5.2]:
		_strut(f * Vector3(-tall * 0.5, y + v, -0.2), f * Vector3(tall * 0.5, y + v, -0.2), 0.14, Color("20242e"))

# ------------------------------------------------------------------ Neon Row

func _neon_row() -> void:
	_enter(0, -110)
	for side: float in [-1.0, 1.0]:
		var x0 := -46.0 if side < 0 else 10.0
		var x1 := x0 + 36.0
		# roofs are exactly y = 6: ground floor recessed, upper floor solid block
		_box("concrete_dark", Vector3(x0 + SHOP_DEPTH, WALK, -158.0 + SHOP_DEPTH), Vector3(x1 - SHOP_DEPTH, 4.2, -74.0 - SHOP_DEPTH))
		for k in 6:
			_box(["t:plaster:a8442e", "t:brick:9a4a34", "t:tile:1f6a58", "t:damaged:c8884a", "t:plaster:7a4a3a", "t:whitebrick:a85a4a"][(k + (2 if side > 0 else 0)) % 6], Vector3(x0, 4.2, -158.0 + k * 14.0), Vector3(x1, 6.0, -144.0 + k * 14.0))
		_flat("t:concrete:6c6468", x0, -158, x1, -74, 6.001)
		# what falls on the roofs from the windows over them, and old tar in lanes
		for k in 9:
			var rz := -80.0 - k * 9.0
			_pool(side * (38.0 - (k % 3) * 9.0), 5.99, rz, 13.0, Color(["ff8a4a", "ff4a6a", "ffc070"][k % 3]), 0.17)
			_flat("t:damaged:3a3438", x0 + 1.0, rz - 0.5, x1 - 5.0, rz - 0.14, 6.004)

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
		shops.front(alley, 84.0, zone, blanks)
		var south := _face((x0 + x1) * 0.5, -74, Vector3(0, 0, 1))
		var sb: Array[float] = [(Vector3(-28 if side < 0 else 28, 0, 0) - south.origin).dot(south.basis.x)]
		shops.front(south, 36.0, zone, sb)
		shops.front(_face(outer_x, -116, -an), 84.0, zone, [] as Array[float])
		for f: Transform3D in [alley, south, _face(outer_x, -116, -an)]:
			var width := 36.0 if f.basis.z.z > 0.5 else 84.0
			_fb(f, "concrete_dark", 0, 5.82, 0.02, width, 0.34, 0.08, 0.03)
			var u := -width * 0.5 + 3.0
			while u < width * 0.5 - 2.0:
				var nid := _neon()
				# sash windows between the signs
				_bay(f, u + 3.1, 5.0, 1.1, 0.95, _lamp_tint(), 0.8 if rng.randf() < 0.55 else 0.0, SignKit.wall("shutter", Color("6a3a24")), 0.16)
				match rng.randi() % 4:
					0:
						signs.board(_at(f, u, 4.95, 0.14), _shop_name(), Vector2(4.4, 0.95), nid, SignKit.FONT_BIG)
					1:
						signs.poster(_at(f, u, 4.95, 0.2), ADS[rng.randi() % ADS.size()], 2.5, nid)
					2:
						for s: float in [-0.5, 0.5]:
							street.put("aircon", _at(f, u + s, 4.5, 0.36))
						_fb(f, "metal_dark", u, 4.46, 0.3, 2.0, 0.06, 0.6)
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
		_light(Vector3(-6.5, 3.4, z), Color("ff9a5a"), 11.0, 1.5)
		_light(Vector3(6.5, 3.4, z - 12.0), Color("ff7a9a"), 11.0, 1.4)
		_light(Vector3(0, 5.0, z - 6.0), SignKit.AMBER, 10.0, 0.9)
	_canyon()
	# entrance arch
	for x: float in [-9.6, 9.6]:
		_box("metal_dark", Vector3(x - 0.3, WALK, -73.6), Vector3(x + 0.3, 7.0, -73.0), 0.08, true)
		_solid(Vector3(minf(x, signf(x) * 10.3), WALK, -74.2), Vector3(maxf(x, signf(x) * 10.3), 6.0, -73.1))
		_box("neon_magenta", Vector3(x - 0.05, 0.6, -73.0), Vector3(x + 0.05, 6.8, -72.96))
	var gate := _face(0, -73.1, Vector3(0, 0, 1))
	signs.board(_at(gate, 0, 6.35, 0.0), "NEON ROW NIGHT MARKET", Vector2(19.0, 1.3), "neon_magenta", SignKit.FONT_BIG)
	signs.text(_at(gate, 0, 5.45, 0.0), "OPEN 25 HOURS  //  NO COPS  //  CASH $ ONLY", 0.3, "neon_teal", 17.0)
	var back := _face(0, -73.32, Vector3(0, 0, -1)) # what you read on the way out
	signs.board(_at(back, 0, 6.35, 0.0), "Y'ALL COME BACK HUNGRY", Vector2(15.0, 1.1), "neon_amber", SignKit.FONT_BIG)
	if not SignKit.mute:
		_tube_art(gate, 0, 7.75, 0.0, 1.9, BOWL, 0.1, "neon_amber")
		_tube_art(gate, 0, 7.75, 0.0, 1.9, BOWL_STEAM, 0.08, "neon_white")

## Tall tenements right behind the ridden roofs: they stand on the outer four metres and hang out over the pavement on
## brackets. The roof lines (x 13 to 41) and the Crosstown cable's way off the east roof (z -80 to -100) stay open.
func _canyon() -> void:
	for wall: Array in [[1.0, -158.0, -102.0, 66.0], [-1.0, -158.0, -96.0, 74.0]]:
		var s: float = wall[0]
		var z0: float = wall[1]
		var z1: float = wall[2]
		var mid := Vector3(s * 46.9, 0, (z0 + z1) * 0.5)
		massing.raise("cliff", mid, Vector3(-s, 0, 0), z1 - z0, 8.6, 6.4, wall[3])
		_box("c:171a20", Vector3(mid.x - 4.3, 6.0, z0), Vector3(mid.x + 4.3, 6.4, z1))
		_soffit(s, z0, z1)
		_solid(Vector3(mid.x - 4.3, 6.0, z0), Vector3(mid.x + 4.3, 40.0, z1))
		var z := z0 + 3.0
		while z < z1:
			_strut(Vector3(s * 46.1, 4.5, z), Vector3(s * 50.9, 6.0, z), 0.26, Color("2a2e36"))
			_strut(Vector3(s * 46.1, 5.9, z), Vector3(s * 51.0, 5.9, z), 0.2, Color("2a2e36"))
			_g(Transform3D(Basis.IDENTITY, Vector3(s * 49.0, 0, z + 3.0)), 0, 5.95, 0, 0.5, 0.05, 1.6, Color("ffb070"), 4.0)
			_pool(s * 49.4, WALK, z + 3.0, 5.0, Color("ff9a5a"), 0.16)
			z += 7.0
	massing.backed = true
	# the head of the alley: walls on both sides, a house across the top and a last row of shops under it
	for s: float in [-1.0, 1.0]:
		massing.raise("cliff", Vector3(s * 28.0, 0, -163.2), Vector3(0, 0, 1), 36.0, 9.4, 0.15, 54.0 if s < 0.0 else 62.0)
		_solid(Vector3(minf(s * 10.0, s * 46.0), WALK, -168.0), Vector3(maxf(s * 10.0, s * 46.0), 40.0, -158.4))
	massing.raise("cliff", Vector3(0, 0, -164.0), Vector3(0, 0, 1), 20.0, 7.6, 7.0, 40.0)
	massing.backed = false
	_box("c:171a20", Vector3(-10, 6.6, -168), Vector3(10, 7.0, -160.2))
	_box("concrete_dark", Vector3(-10, WALK, -168), Vector3(10, 6.6, -164.4 - SHOP_DEPTH))
	shops.front(_face(0, -164.4, Vector3(0, 0, 1)), 20.0, zone, [] as Array[float])
	_solid(Vector3(-10, WALK, -168), Vector3(10, 7.0, -164.4))

## The underside of the houses over the pavement. It was one black slab: now rusty sheets between joists, a string of
## paper lanterns, pipes and the light the street throws up at it.
func _soffit(s: float, z0: float, z1: float) -> void:
	var tins: Array = ["7a5a44", "5a6a60", "8a4a34", "6a6258", "4f5e66"]
	var z := z0 + 0.4
	var i := 0
	while z < z1 - 2.0:
		var long := minf(3.5, z1 - z)
		var f := Transform3D(Basis.IDENTITY, Vector3(s * 48.65, 0, z + long * 0.5))
		_p(f, 0, 5.985, 0, 4.9, 0.03, long - 0.08, SignKit.wall("sheet" if i % 3 else "shutter", Color(tins[(i * 3) % 5] as String)))
		_p(f, 0, 5.86, long * 0.5, 4.9, 0.24, 0.2, SignKit.wall("oldiron", Color("8a6a54")))
		# street light thrown up between the joists: quads that look down
		var tone: Color = [Color("ff8a4a"), Color("ff4a7a"), Color("ffb870"), Color("38d8c0")][i % 4]
		var a := Vector3(s * 48.65 - 2.4, 5.95, z)
		kit.add_quad("pool:%s:0.32" % tone.to_html(false), a + Vector3(0, 0, long), a, a + Vector3(4.8, 0, 0), a + Vector3(4.8, 0, long))
		if i % 2 == 0:
			_lantern(Vector3(s * 47.4, 5.4, z + 1.2), "g:%s:1.4" % ["ff3a2a", "ff8a2a", "ff4a6a"][i % 3])
		z += 3.5
		i += 1
	for q in 3:
		_strut(Vector3(s * (50.0 + q * 0.3), 5.7 - q * 0.08, z0), Vector3(s * (50.0 + q * 0.3), 5.7 - q * 0.08, z1), 0.13, SignKit.wall("plate", Color(["8a5a2a", "5a7a70", "7a7a72"][q])))

## The bare flank of the ramp up to the west roof (world/parks/rooftops.gd): it fills the alley view, so it gets a wall's
## worth of posters, lamps and pipes. Flat on the steel, nothing solid.
func _ramp_side() -> void:
	var own := RandomNumberGenerator.new()
	own.seed = 88
	var n := Vector3(1, 0, 0)
	_ramp_foot(n)
	var z := -141.0
	var i := 0
	while z < -112.0:
		# the ramp climbs from z -152 to -120
		var high := 5.85 * clampf((z + 152.0) / 32.0 * 1.2 - 0.2, 0.0, 1.0) - 0.5
		var f := _face(-4.97, z, n)
		var wide := 3.6
		_p(f, 0, 0.55, 0.02, wide + 0.1, 0.8, 0.05, SignKit.wall("sheet", Color(["5a2a20", "24403c", "4a3a22"][i % 3])))
		_g(f, 0, 0.98, 0.06, wide, 0.05, 0.05, Color(["ff4a30", "ff8a30", "ff2e88"][i % 3]), 1.6)
		if high > 1.6:
			_glow(f, 0, 1.3, 4.6, 3.0, Color(["ff6a40", "ffb060", "ff4a80"][i % 3]), 0.2)
		if high > 2.4:
			match i % 3:
				0:
					signs.poster(_at(f, 0, minf(high - 0.6, 2.1), 0.14), ADS[i % ADS.size()], minf(3.2, (high - 1.4) * 1.7), _neon())
				1:
					signs.board(_at(f, 0, minf(high - 0.5, 3.0), 0.12), _shop_name(), Vector2(3.3, 0.85), _neon(), SignKit.FONT_BIG)
					for q in 3:
						_p(f, (q - 1) * 1.1, 1.55, 0.03, 0.9, 1.0, 0.02, Color(["c8b48a", "7a2a2a", "4a7a7a"][(q + i) % 3]))
				2:
					signs.panel(_at(f, 0, 1.9, 0.03), Vector2(3.2, 1.38), "decal:tag_rival")
		if high > 3.9:
			signs.board(_at(f, 0, high - 0.35, 0.12), ["COLD BEER", "EARS PIERCED", "NOODLE BAR >>", "24 H PHO", "SAUNA UPSTAIRS"][i % 5], Vector2(3.0, 0.62), _neon())
		for q in 3:
			_strut(f * Vector3(-wide * 0.5, 1.12 + q * 0.09, 0.05), f * Vector3(wide * 0.5, 1.12 + q * 0.09, 0.05), 0.05, Color("14100f"))
		if high > 2.0:
			_lantern(f * Vector3(1.9, minf(high - 0.5, 2.7), 0.24), "g:ff3a4a:1.3")
		z += 4.1
		i += 1

## The low end of the same flank, seen head on from the north of the alley: it was one black slab. Sheets in three
## paints up to the ramp's edge, each with its crew's mark, a tube along the top and the light of it on the ground.
func _ramp_foot(n: Vector3) -> void:
	var z := -147.0
	var i := 0
	while z < -119.0:
		var high := 5.85 * clampf((z + 152.0) / 32.0, 0.0, 1.0)
		var f := _face(-4.96, z, n)
		var tall := high - 0.2
		var rim := Color(["ff4a30", "19d6ff", "ff2e88"][i % 3])
		_p(f, 0, tall * 0.5 + 0.1, 0.006, 2.4, tall - 0.2, 0.01, SignKit.wall("sheet" if i % 2 else "shutter", Color(["b05a3a", "3f8a80", "a8804a"][i % 3])))
		_g(f, 0, tall, 0.07, 2.3, 0.06, 0.05, rim, 1.8)
		_glow(f, 0, 0.9, 2.6, 2.0, rim, 0.3)
		if tall > 1.1 and z < -137.0: # further up, _ramp_side hangs its own
			signs.panel(_at(f, 0, tall * 0.55, 0.06), Vector2(2.0, 0.86), "decal:tag_rival" if i % 2 else "decal:tag_shoe")
		z += 2.5
		i += 1

## The back of the logo over Shoe HQ (world/parks/hq.gd): from the roof behind it was a black square.
func _hq_back() -> void:
	if SignKit.mute:
		return
	var f := _face(0.0, 140.47, Vector3(0, 0, 1))
	_tube(PackedVector3Array([f * Vector3(-2.7, 6.45, 0.04), f * Vector3(2.7, 6.45, 0.04), f * Vector3(2.7, 11.05, 0.04), f * Vector3(-2.7, 11.05, 0.04)]), 0.07, "b:19b5ff:2.0", true)
	signs.panel(_at(f, 0, 8.95, 0.03), Vector2(3.6, 3.6), "logofar")
	signs.text(_at(f, 0, 6.85, 0.05), "SHOE HQ", 0.55, "b:dff4ff:1.6", 4.8, SignKit.FONT_BIG)

func _market() -> void:
	_ramp_side()
	var kiosks: Array = [[-7.3, -89.0, 1.0], [7.3, -108.0, -1.0], [7.3, -131.0, -1.0]]
	for k: Array in kiosks:
		_noodle_cart(Vector3(k[0], WALK, k[1]), Vector3(k[2], 0, 0))
	var stalls: Array = [[-7.8, -80.0, 1.0], [7.8, -81.0, -1.0], [7.8, -94.0, -1.0], [-7.8, -118.0, 1.0], [7.8, -142.0, -1.0]]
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
			_vending(_face(p.x, p.z, n) * Transform3D(Basis.IDENTITY, Vector3(0, WALK, 0)), 0.9)
			_pool(p.x + n.x * 1.2, p.y + 0.01, p.z, 3.0, SignKit.TEAL, 0.25)
		else:
			_prop("prop_dumpster", p + n * 0.1, _yaw(n))
			_solid(p.min(p - n * 0.9) + Vector3(0, 0, -1.1) + n.min(Vector3.ZERO) * 0.7, p.max(p - n * 0.9) + Vector3(0, 1.4, 1.1) + n.max(Vector3.ZERO) * 0.7)
	for p: Vector3 in [Vector3(-6, WALK, -97), Vector3(5.5, WALK, -126), Vector3(5, WALK, -147)]:
		_steam(p)

## Drinks machine: lit window with rows of cans, a brand panel, keypad and delivery flap.
## behind = distance from its middle to a wall: closed off, so nobody slides into the slot and stops dead.
func _vending(f: Transform3D, behind := 0.4) -> void:
	var hue: Array = [[Color("c81e34"), Color("ff5a5a")], [Color("1a62c8"), Color("7ad0ff")], [Color("0f8a6a"), Color("8affd0")], [Color("d08a14"), Color("ffe0a0")]][_vend_i % 4]
	_vend_i += 1
	var body := SignKit.wall("plate", (hue[0] as Color).lightened(0.05))
	_p(f, 0, 1.0, 0, 1.1, 1.9, 0.76, body)
	_p(f, 0, 0.06, 0, 1.0, 0.12, 0.66, Color("101216"))
	_p(f, 0, 1.97, 0.0, 1.14, 0.08, 0.8, body.darkened(0.3))
	_p(f, -0.14, 1.28, 0.37, 0.74, 1.1, 0.06, Color("0a0c10"))
	_p(f, -0.14, 1.28, 0.395, 0.68, 1.04, 0.02, _lin((hue[1] as Color).lerp(Color.WHITE, 0.6), 0.55), "glow")
	for row in 4:
		_p(f, -0.14, 0.82 + row * 0.26, 0.43, 0.68, 0.02, 0.06, Color("c8ccd4"))
		for i in 6:
			var can := Color.from_hsv(fposmod(row * 0.27 + (i / 2) * 0.17 + _vend_i * 0.1, 1.0), 0.75, 0.75)
			_can(f * Vector3(-0.42 + i * 0.112, 0.83 + row * 0.26, 0.43), 0.036, 0.15, can)
	_p(f, 0.4, 1.3, 0.39, 0.22, 0.34, 0.03, Color("16181e"))
	_g(f, 0.4, 1.4, 0.41, 0.14, 0.07, 0.01, Color("2effd0"), 8.0)
	_p(f, 0.4, 1.02, 0.39, 0.12, 0.05, 0.03, Color("9aa0aa"))
	_p(f, -0.05, 0.42, 0.385, 0.8, 0.24, 0.03, Color("0a0c10"))
	_g(f, 0, 1.86, 0.39, 1.0, 0.1, 0.02, hue[1], 9.0)
	_shade(f, 1.8, 1.4)
	_glow(f, 0, 1.0, 2.0, 1.9, hue[1], 0.26)
	kit.add_collider_box(_at(f, 0, 1.0, (0.4 - behind) * 0.5), Vector3(1.1, 2.0, 0.4 + behind))

## Noodle counter on wheels: hot pots, bowls, stools, a cloth roof and paper lanterns.
func _noodle_cart(p: Vector3, front: Vector3) -> void:
	var f := Transform3D(Basis(Vector3.UP.cross(front), Vector3.UP, front), p)
	var wood := SignKit.wall("shutter", Color("9a4a2a"))
	_p(f, 0, 0.62, 0, 2.6, 0.8, 1.0, wood)
	_p(f, 0, 1.05, 0.12, 2.8, 0.06, 1.4, Color("c89058"))
	for u: float in [-0.95, 0.95]:
		_part("cyl", Transform3D(f.basis * Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(0.62, 0.1, 0.62)), f * Vector3(u, 0.31, 0.55)), Color("1a1c22"))
	for u: float in [-1.3, 1.3]:
		for w: float in [-0.5, 0.5]:
			_p(f, u, 1.75, w, 0.07, 1.4, 0.07, SignKit.wall("shutter", Color("6a2a1a")))
	for i in 9:
		var tone := Color("a01f2a") if i % 2 == 0 else Color("d8c8a8")
		_part("matte", Transform3D(f.basis * Basis(Vector3.RIGHT, 0.22) * Basis.from_scale(Vector3(0.36, 0.04, 2.0)), f * Vector3(-1.44 + i * 0.36, 2.52, 0.2)), tone)
		_p(f, -1.44 + i * 0.36, 2.2, 1.16, 0.36, 0.24, 0.025, tone)
	for i in 3:
		_can(f * Vector3(-0.8 + i * 0.55, 1.08, -0.2), 0.2, 0.28, Color("8a9098"))
	for i in 5:
		_can(f * Vector3(-1.0 + i * 0.5, 1.08, 0.55), 0.085, 0.08, Color("e0d8c8"))
	_g(f, 0, 2.32, 0.1, 2.2, 0.04, 0.12, Color("ffd9a0"), 9.0)
	_g(f, 0, 1.0, 0.83, 2.6, 0.04, 0.02, Color("ff5a30"), 6.0)
	signs.board(_at(f, 0, 2.95, 0.7), ["CHILI RAMEN $5", "HOT KOLACHE", "BRISKET BAO"][int(absf(p.z)) % 3], Vector2(2.4, 0.5), "neon_amber")
	for u: float in [-1.4, -0.7, 0.7, 1.4]:
		_lantern(f * Vector3(u, 1.78, 1.2), "g:ff5a2a:1.4")
	for u: float in [-0.9, 0.0, 0.9]:
		_drop("stool", f, u, 1.35, u, false)
	_steam_puff(f * Vector3(-0.5, 1.4, -0.2))
	_shade(f, 4.0, 3.0)
	_glow(f, 0, 1.6, 5.0, 4.0, Color("ffb060"), 0.26)
	kit.add_collider_box(_at(f, 0, 1.3, 0.1), Vector3(2.7, 2.6, 1.3))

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
			kit.add_cyl(["c:6e331a", "c:2f5624", "c:7d6418", "chrome"][rng.randi() % 4], _at(f, q.x, q.y, q.z), 0.11, 0.08, h, 7)
		else:
			_fb(f, ["c:4e1a2a", "c:1a3450", "metal_dark", "neon_teal"][rng.randi() % 4], q.x, q.y + h * 0.4, q.z, 0.22, h * 0.8, 0.2, 0.015)
	_fb(f, "neon_amber", 0, 2.45, 0.2, 2.4, 0.05, 0.08)
	_fb(f, "g:ffd9a0:1.6", 0, 2.6, 0.1, 2.8, 0.03, 0.5)
	_fb(f, "g:5a3a20:0.3", 0, 1.55, -0.68, 3.0, 1.9, 0.04)
	for r in 3:
		_fb(f, "metal_dark", 0, 1.1 + r * 0.45, -0.58, 2.9, 0.05, 0.18)
		for i in 12:
			_fb(f, ["c:5a2a18", "c:24421e", "c:66521a", "c:183f4e", "c:4e1836"][rng.randi() % 5], -1.3 + i * 0.235, 1.25 + r * 0.45, -0.58, 0.13, rng.randf_range(0.12, 0.28), 0.12)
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

func _steam_puff(p: Vector3) -> void:
	life.steam(p, 1.0, 2.2, Color(0.95, 0.8, 0.66, 0.3))

## A grate and the steam standing on it.
func _steam(p: Vector3, tall := 3.6) -> void:
	_fb(Transform3D(Basis.IDENTITY, p), "metal_dark", 0, 0.015, 0, 1.0, 0.03, 0.6)
	for i in 4:
		_fb(Transform3D(Basis.IDENTITY, p), "c:020304", -0.36 + i * 0.24, 0.034, 0, 0.1, 0.008, 0.46)
	life.steam(p + Vector3(0, 0.03, 0), 2.6, tall)

func rider_at(p: Vector3, v: Vector3) -> void:
	life.rider_at(p, v)

## Where the rider passes close: paper in the gutters, steam out of the road, pigeons on the open pavements.
func _wild_life() -> void:
	var own := RandomNumberGenerator.new()
	own.seed = 1313
	for ns: bool in [true, false]:
		var dir := Vector3(0, 0, 1) if ns else Vector3(1, 0, 0)
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				var t := -154.0
				while t < 154.0:
					for off: float in [6.7, 8.6, 11.2]:
						var p := Vector3(c + side * off, 0, t) if ns else Vector3(t, 0, c + side * off)
						if own.randf() < 0.5 and not is_cut(p.x, p.z) and owns_ground(p.x, p.z) and is_road(p.x + dir.z * side * 0.4, p.z + dir.x * side * 0.4) == is_road(p.x - dir.z * side * 0.4, p.z - dir.x * side * 0.4):
							p.y = 0.0 if is_road(p.x, p.z) else WALK
							life.litter(p, dir, own.randi_range(2, 5), 0.35)
					t += 9.0
			for t: float in [-128.0, -96.0, -36.0, 14.0, 38.0, 92.0, 126.0]:
				var p := Vector3(c + own.randf_range(-3.0, 3.0), 0, t + own.randf_range(-6.0, 6.0))
				if not ns:
					p = Vector3(p.z, 0, p.x)
				if not is_cut(p.x, p.z) and is_road(p.x, p.z):
					_steam(p, own.randf_range(3.4, 5.4))
	for z in 14:
		life.litter(Vector3(own.randf_range(-6.0, 6.0), WALK, -78.0 - z * 5.6), Vector3(0, 0, 1), 4, 1.6)
	for span: Array in [[-156.0, -74.0], [-46.0, 46.0], [74.0, 156.0]]:
		var z: float = span[0]
		while z < float(span[1]):
			for x: float in [-105.0, -108.9, -142.6]:
				if own.randf() < 0.55:
					life.litter(Vector3(x, WALK, z), Vector3(0, 0, 1), own.randi_range(2, 5), 0.6)
			z += 7.0
	for home: Vector3 in [Vector3(-51.0, WALK, 22.0), Vector3(-51.0, WALK, -28.0), Vector3(51.0, WALK, -6.0), Vector3(9.0, WALK, 50.6), Vector3(-20.0, WALK, -50.6), Vector3(-69.6, WALK, 18.0), Vector3(-69.6, WALK, -34.0),
			Vector3(69.4, WALK, 8.0), Vector3(69.4, WALK, -30.0), Vector3(-107.4, WALK, 24.0), Vector3(-107.4, WALK, -20.0), Vector3(-107.0, WALK, 96.0), Vector3(-1.0, WALK, -98.0), Vector3(3.0, WALK, -138.0), Vector3(24.0, 6.02, -106.0), Vector3(-24.0, 6.02, -128.0), Vector3(86.0, WALK, 69.4)]:
		life.flock(home)
		life.litter(home, Vector3(0, 0, 1), 3, 1.0)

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
			var n := i + (3 if half > 0 else 0)
			var out := Vector3(0, 0, half)
			var crown: Array = [["ziggurat", Vector3(-1, 0, 0), 30.0, 24.0, Vector3(1.5, 0, 0), 88.0], [], ["obelisk", out, 30.0, 30.0, Vector3.ZERO, 92.0], [], ["turned", Vector3(-1, 0, 0), 27.0, 27.0, Vector3.ZERO, 66.0], ["furnace", Vector3(-1, 0, 0), 34.0, 25.0, Vector3.ZERO, 82.0]][n]
			_midrise(Rect2(xs[i], z0, 28.0, 41.0), [34.0, 62.0, 22.0, 52.0, 21.0, 24.0][n], faces, blanks, [DECO, ROUND, DIAGRID, REFINERY, CAPSULE, BRICK][n], crown)
	_roof_name(75.5, 35.5, -26.0, Vector3(-1, 0, 0), "CHROME HEIGHTS", 30.0, "b:ffc24a:1.8")
	_roof_name(76.0, 53.0, 26.0, Vector3(-1, 0, 0), "RAZORBACK YARD", 32.0, "b:ff2e88:1.9")
	_lcd(kit, _face(72.3, 24.0, Vector3(-1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 13.5, 0)), "ad_dental:ad_energy", 17.0)
	# the big one, facing the plaza
	var wanted := _face(72.2, -25.0, Vector3(-1, 0, 0))
	_lcd(kit, _at(wanted, 0, 17.0, 0), "ad_wanted", 12.0)
	signs.board(_at(wanted, 0, 5.0 + 0.6, 0.3), "NOVA SECURITY  //  REWARD $50,000", Vector2(13.0, 0.9), "neon_red", SignKit.FONT_BIG)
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
		_solid(Vector3(p.x - 1.1, p.y, minf(p.z + 0.7 * q[2], -5.0 * q[2])), Vector3(p.x + 1.1, p.y + 1.4, maxf(p.z + 0.7 * q[2], -5.0 * q[2])))
		var v := p + Vector3(5.0, 0, -0.25 * q[2])
		_vending(_face(v.x, v.z, Vector3(0, 0, q[2])) * Transform3D(Basis.IDENTITY, Vector3(0, WALK, 0)), 0.75)
		_steam(p + Vector3(-5.0, 0, 3.0 * q[2]))
	_light(Vector3(96, 4.5, 0), SignKit.MAGENTA, 13.0, 1.6)
	_light(Vector3(130, 4.5, 0), SignKit.BLUE, 13.0, 1.6)
	_light(Vector3(71.5, 4.0, 0), SignKit.AMBER, 10.0, 1.2)

# ------------------------------------------------------------------ west strips and the Cut's rim

func _west() -> void:
	var lots: Array = [[-158.0, -130.0], [-130.0, -103.0], [-103.0, -74.0], [-46.0, -15.0], [-15.0, 18.0], [18.0, 46.0], [74.0, 101.0], [101.0, 130.0], [130.0, 158.0]]
	# a street wall of uneven height, and the waterworks standing on it
	var heights: Array[float] = [22, 26, 15, 20, 29, 14, 25, 30, 24]
	var east := Vector3(1, 0, 0)
	var crowns: Array = [["silos", east, 26.0, 22.0, Vector3.ZERO, 54.0], ["watertower", east, 22.0, 22.0, Vector3(2, 0, 0), 60.0], ["cooler", east, 27.0, 27.0, Vector3.ZERO, 54.0],
		["spillway", east, 28.0, 17.0, Vector3(-4, 0, 0), 56.0], [], ["cooler", east, 26.0, 26.0, Vector3.ZERO, 58.0], ["watertower", east, 24.0, 24.0, Vector3(-3, 0, 0), 62.0], [], ["silos", east, 26.0, 22.0, Vector3.ZERO, 62.0]]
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
		_midrise(Rect2(-103.0, z0, 29.0, z1 - z0), heights[i], faces, blanks, [BRUTAL, BRICK, BALCONY, BRICK, BRUTAL, BALCONY, BRUTAL, BALCONY, BRUTAL][i], crowns[i])
	# one slim slab behind the plaza's west side, set back from the wall below
	_arch(kit, BRUTAL, Rect2(-97.0, 2.0, 13.0, 11.0), 29.0, 56.0, [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1)] as Array[Vector3], false)
	_arch(kit, BRUTAL, Rect2(-102.0, -11.0, 14.0, 14.0), 29.0, 74.0, [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)] as Array[Vector3], false)
	_solid(Vector3(-101, 29, -10), Vector3(-86, 56, 12))
	_roof_fish(-76.5, 20.5, -30.0, Vector3(1, 0, 0))
	_roof_name(-76.0, 26.0, 87.0, Vector3(1, 0, 0), "TRINITY WATERWORKS", 24.0, "b:2effd0:1.7")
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
			_shed(f, d - 1.0, 15.0, h, k)
			var u := -d * 0.5 + 1.0
			while u < d * 0.5 - 1.0:
				_fb(f, "metal_dark", u, h * 0.5, 0.12, 0.3, h - 0.2, 0.3, 0.05)
				u += 5.0
			var wu := -d * 0.5 + 3.5
			while wu < d * 0.5 - 1.5:
				var tint: String = ["ffb566", "6fd8ff", "8dffd0"][rng.randi() % 3]
				_fb(f, "metal_dark", wu, 1.85, 0.03, 3.3, 3.4, 0.08, 0.02)
				if posmod(roundi(wu / 5.0) + k, 3) == 0:
					shops._glass(f, wu, 3.0, 0.3, 3.4, ["garage", "servers", "pawn", "synth"][(k + roundi(wu / 5.0)) % 4 if wu > 0.0 else k % 4], 1.5, 0.08)
					_glow(f, wu, 2.2, 6.0, 4.4, Color("ffd2a0"), 0.3)
				else:
					for r in 9:
						_fb(f, "t:shutter:4a5450", wu, 0.45 + r * 0.32, 0.09, 3.0, 0.27, 0.05)
				_fb(f, "g:%s:1.6" % tint, wu, 3.75, 0.12, 1.4, 0.1, 0.12)
				_pool(-142.2, WALK, (f * Vector3(wu, 0, 0)).z, 4.0, Color(tint), 0.22)
				var wy := 7.4
				while wy < h - 1.2:
					if rng.randf() < 0.65:
						_win(f, wu, wy, 0.04, 3.0, 1.15, Color(tint), 0.85 if rng.randf() < 0.7 else 0.0)
						_fb(f, "metal_dark", wu, wy, 0.07, 3.1, 0.06, 0.04)
						for m in 5:
							_fb(f, "metal_dark", wu - 1.5 + m * 0.75, wy, 0.08, 0.07, 1.2, 0.06)
						_fb(f, "concrete_dark", wu, wy - 0.62, 0.1, 3.3, 0.1, 0.22, 0.02)
					wy += 2.6
				_wash(f, wu, 5.4, 0.3, 5.0, 4.6, Color(tint), 0.34)
				wu += 5.0
			_fb(f, "concrete", 0, 4.3, 0.22, d - 1.0, 0.18, 0.45, 0.03)
			_fb(f, "concrete", 0, h - 0.35, 0.2, d - 1.0, 0.22, 0.4, 0.03)
			_g(f, 0, 4.18, 0.4, d - 1.4, 0.04, 0.04, Color("2effd0"), 1.1)
			signs.board(_at(f, 0, minf(h - 1.5, 5.45), 1.0), ["DOCK 7", "VOSS FREIGHT", "DEEP ELLUM DATA", "COLD STORAGE $", "TRINITY WATERWORKS"][k % 5], Vector2(minf(d - 4.0, 11.0), 1.6), "g:%s:0.9" % _neon_color(_neon()).to_html(false), SignKit.FONT_BIG) # letters a metre high, passed at arm's length: painted light, not a tube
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
	var turn := 0
	for lz: float in [-135.0, -88.0, -30.0, 30.0, 88.0, 135.0]:
		_lamp(Vector3(-106.3, WALK, lz), Vector3(-1, 0, 0), turn)
		turn += 1

## What stands on and hangs off a dockside shed. f = its street wall, w along it, d deep, h to the eaves.
func _shed(f: Transform3D, w: float, d: float, h: float, k: int) -> void:
	var iron := Color("39423f")
	var sheet := SignKit.wall("sheet", Color(["5a665f", "6a5a48", "4e5a62"][k % 3]))
	# a gantry over the doors: deck, rail, brackets, lamps under it, stairs up to it
	var deck := 6.6
	if h > 9.0:
		_p(f, 0, deck, 1.0, w - 1.0, 0.12, 1.7, SignKit.wall("plate", Color("4a5450")))
		for v: float in [0.55, 1.05]:
			_p(f, 0, deck + v, 1.8, w - 1.0, 0.06, 0.06, Color("c89a30") if v > 1.0 else iron)
		var n := int(w / 2.4)
		for i in n + 1:
			var u := (i / float(n) - 0.5) * (w - 1.0)
			_p(f, u, deck + 0.5, 1.8, 0.06, 1.05, 0.06, iron)
			if i % 2 == 0:
				_strut(f * Vector3(u, deck - 1.4, 0.1), f * Vector3(u, deck - 0.05, 1.7), 0.12, iron)
				_g(f, u, deck - 0.12, 1.2, 0.5, 0.05, 0.12, Color("d8ffe8"), 5.0)
		# doors on to it
		for i in 3:
			var u := (i - 1) * w * 0.3
			_p(f, u, deck + 1.2, 0.1, 1.2, 2.3, 0.12, SignKit.wall("shutter", Color("4a6a60")))
			_g(f, u, deck + 2.5, 0.2, 0.5, 0.1, 0.12, Color("ffb060"), 4.0)
		var su := -w * 0.5 + 2.0
		for flight in 2:
			var a := deck + flight * 3.0
			if a + 3.0 > h:
				break
			var dir := 1.0 if flight == 0 else -1.0
			_strut(f * Vector3(su - dir * 1.8, a, 0.9), f * Vector3(su + dir * 1.8, a + 3.0, 0.9), 0.2, iron)
			_strut(f * Vector3(su - dir * 1.8, a + 1.0, 1.4), f * Vector3(su + dir * 1.8, a + 4.0, 1.4), 0.06, Color("c89a30"))
	# floodlight thrown up the wall from the gantry, so the ironwork shows as a silhouette
	for i in 3:
		var u := (i - 1) * w * 0.32
		var tone: Color = [Color("e8c8a0"), Color("b8dcc8"), Color("e0d4b8")][(i + k) % 3]
		kit.add_quad("pool:%s:0.09" % tone.to_html(false), f * Vector3(u - 4.5, deck - 3.0, 0.42), f * Vector3(u + 4.5, deck - 3.0, 0.42), f * Vector3(u + 4.5, h + 3.0, 0.42), f * Vector3(u - 4.5, h + 3.0, 0.42))
	# ducts and downpipes across the blank wall
	for i in 3:
		var v := 9.7 + i * 0.42 # over the gantry doors, clear of the firm's sign
		if v > h - 0.6:
			break
		_strut(f * Vector3(-w * 0.5, v, 0.34), f * Vector3(w * (0.5 - i * 0.22), v, 0.34), 0.3, SignKit.wall("plate", Color(["5a7a70", "7a5a34", "5f686a"][i])))
	for u: float in [-0.5, -0.16, 0.18, 0.5]:
		_p(f, u * (w - 0.8), h * 0.5, 0.2, 0.5, h, 0.4, SignKit.wall("concrete", Color("58625c")))
	match k % 4:
		0:
			# saw-tooth roof, north lights glowing
			var n := maxi(3, int(w / 5.0))
			var tw := w / n
			for i in n:
				var u := -w * 0.5 + i * tw
				var tone := "t:sheet:5a665f"
				kit.add_quad(tone, f * Vector3(u, h + 0.4, 0.2), f * Vector3(u, h + 0.4, -d), f * Vector3(u + tw, h + 3.6, -d), f * Vector3(u + tw, h + 3.6, 0.2))
				kit.add_quad(tone, f * Vector3(u, h + 0.4, 0.2), f * Vector3(u + tw, h + 0.4, 0.2), f * Vector3(u + tw, h + 3.6, 0.2), f * Vector3(u + tw, h + 3.6, 0.2))
				var side := Transform3D(f.basis.rotated(Vector3.UP, PI * 0.5), f * Vector3(u + tw, 0, 0))
				for q in 4:
					_win(side, 1.9 + q * 3.5, h + 2.0, 0.05, 3.2, 2.6, Color("bfe8d8"), 0.6 if (i + q) % 3 else 0.0)
				_strut(f * Vector3(u, h + 0.5, 0.35), f * Vector3(u + tw, h + 3.7, 0.35), 0.22, iron)
				_strut(f * Vector3(u + tw, h + 0.5, 0.35), f * Vector3(u + tw, h + 3.7, 0.35), 0.22, iron)
		1:
			# barrel vault with a glazed end
			var rise := minf(w * 0.24, 6.0)
			var prev := Vector3(-w * 0.5, h + 0.3, 0.2)
			for i in 10:
				var a := PI * (i + 1) / 10.0
				var q := Vector3(-cos(a) * w * 0.5, h + 0.3 + sin(a) * rise, 0.2)
				var back := Vector3(0, 0, -d - 0.2)
				kit.add_quad("t:sheet:4e5a62", f * prev, f * q, f * (q + back), f * (prev + back))
				kit.add_quad("c:161c1c", f * Vector3(0, h + 0.3, 0.1), f * (prev + Vector3(0, 0, -0.1)), f * (q + Vector3(0, 0, -0.1)), f * Vector3(0, h + 0.3, 0.1))
				_strut(f * prev, f * q, 0.34, iron)
				prev = q
			for i in 7:
				var u := (i - 3) * w * 0.12
				var tall := sqrt(maxf(0.05, 1.0 - pow(u / (w * 0.5), 2.0))) * rise - 0.7
				if tall > 0.8:
					_win(f, u, h + 0.5 + tall * 0.5, 0.16, w * 0.11, tall, Color("9fe8d0"), 0.55 if i % 3 else 0.0)
		2:
			# tank deck behind a pipe rack
			for i in 2:
				var c := Vector3((i - 0.5) * w * 0.44, h + 2.6, -5.0)
				kit.add_cyl("t:plate:52625b", Transform3D(f.basis * Basis(Vector3.BACK, PI * 0.5), f * (c + Vector3(w * 0.18, 0, 0))), 2.1, 2.1, w * 0.36, 16)
				for q: float in [-0.12, 0.12]:
					_p(f, c.x + q * w, h + 0.7, -5.0, 0.6, 1.4, 3.2, SignKit.wall("concrete", Color("58625c")))
					kit.add_cyl("hazard" if i == 0 else "t:plate:3c4843", Transform3D(f.basis * Basis(Vector3.BACK, PI * 0.5), f * (c + Vector3(q * w, 0, 0))), 2.14, 2.14, 0.4, 16, false)
			var n := int(w / 4.0)
			for i in n + 1:
				var u := (i / float(n) - 0.5) * (w - 0.6)
				_strut(f * Vector3(u, h, -0.4), f * Vector3(u, h + 4.4, -0.4), 0.22, iron)
				if i < n:
					_strut(f * Vector3(u, h + 0.4, -0.4), f * Vector3(u + (w - 0.6) / n, h + 4.4, -0.4), 0.1, iron)
			for i in 4:
				_strut(f * Vector3(-w * 0.5, h + 3.2 + (i % 2) * 0.9, -0.2 - (i / 2) * 0.5), f * Vector3(w * 0.5, h + 3.2 + (i % 2) * 0.9, -0.2 - (i / 2) * 0.5), 0.36, SignKit.wall("plate", Color(["5a7a70", "8a5a2a", "5f686a", "3f7a6c"][i])))
		3:
			# hoist tower at one end, monitor roof along the rest
			_p(f, -w * 0.32, h + 4.0, -3.6, w * 0.28, 8.0, 6.6, sheet)
			_p(f, -w * 0.32, h + 8.2, -3.4, w * 0.3, 0.4, 7.4, iron)
			_win(f, -w * 0.32, h + 5.6, -0.26, w * 0.2, 1.8, Color("ffd9a0"), 0.7)
			_strut(f * Vector3(-w * 0.32, h + 7.4, -2.0), f * Vector3(-w * 0.32, h + 7.4, 4.2), 0.36, Color("c86a20"))
			_strut(f * Vector3(-w * 0.32, h + 7.2, 3.8), f * Vector3(-w * 0.32, deck + 2.2, 3.8), 0.06, Color("14181a"))
			_p(f, -w * 0.32, deck + 1.6, 3.8, 1.5, 1.2, 1.2, SignKit.wall("sheet", Color("8a5a2a")))
			_p(f, w * 0.18, h + 1.3, -5.0, w * 0.6, 2.4, 5.4, sheet)
			_part("matte", Transform3D(f.basis * Basis(Vector3.RIGHT, 0.3) * Basis.from_scale(Vector3(w * 0.64, 0.2, 3.6)), f * Vector3(w * 0.18, h + 2.9, -3.4)), sheet)
			for i in 5:
				_win(f, w * 0.18 + (i - 2) * w * 0.11, h + 1.4, -2.26, w * 0.09, 1.5, Color("bfe8d8"), 0.7 if i % 2 else 0.0)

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
			# solid through to the park wall half a metre behind it
			var thick := 0.45 if pos.x == -108.0 else 1.05
			kit.add_collider_box(_at(f, 0, 1.45, 0.025 - thick * 0.5), Vector3(4.5, 2.6, thick))
			if thick > 1.0:
				_lean_ends(f, AABB(Vector3(-2.25, 0.15, 0.025 - thick), Vector3(4.5, 2.6, thick)), "concrete")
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
	var mi := MeshInstance3D.new()
	var up := Vector3.UP if absf(n.y) < 0.95 else Vector3.FORWARD
	var right := up.cross(n).normalized()
	mi.transform = Transform3D(Basis(right, n.cross(right), n), pos + n * 0.02)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 55.0
	add_child(mi)
	_tag_nodes.append(mi)
	set_tag(_tag_nodes.size() - 1, "rival")

## Quads for the spots added after ours (the parks), so set_tag works for every index.
func finish_tags() -> void:
	_fade_statue()
	for i in range(_tag_nodes.size(), city.tag_spots.size()):
		var spot: Dictionary = city.tag_spots[i]
		_tag_quad(spot.pos, (spot.normal as Vector3).normalized())

## The plaza logo turns to a thin dither as the camera comes past it, so it never hides the line behind it.
func _fade_statue() -> void:
	for node: Node in city.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not mi.mesh.resource_path.contains("statue"):
			continue
		if String(mi.name).begins_with("inlay") or String(mi.name).begins_with("rim"): # inside the outline of the rest
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m != null: # a copy: every change to the imported one would be translated on its own
				m = Plain.tidy(m.duplicate() as StandardMaterial3D)
				m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
				m.distance_fade_min_distance = 2.5
				m.distance_fade_max_distance = 8.0
				mi.set_surface_override_material(i, m)

func _tag_material(owner: String) -> StandardMaterial3D:
	if not _tag_mats.has(owner):
		var m := StandardMaterial3D.new()
		var tex := signs.tex(SignKit.ADS + "tags_%s.png" % ("shoe" if owner == "shoe" else "rival"))
		m.albedo_texture = tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		m.roughness = 0.55
		m.emission_enabled = true
		m.emission_texture = tex
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.emission = Color.WHITE
		m.emission_energy_multiplier = 1.0 if owner == "shoe" else 0.22
		m.albedo_color = Color(1, 1, 1, 1.0 if owner == "shoe" else 0.82)
		_tag_mats[owner] = Plain.tidy(m, true)
	return _tag_mats[owner]

func set_tag(index: int, owner: String) -> void:
	if index >= 0 and index < _tag_nodes.size():
		var crew := "shoe" if owner == "shoe" else "rival"
		var quad := _tag_nodes[index]
		if not quad.has_meta(crew): # each spot keeps its two pieces, however often it changes hands
			quad.set_meta(crew, Tags.pick(crew, quad.position))
		quad.mesh = Tags.quad(crew, quad.get_meta(crew))
		quad.material_override = _tag_material(owner)

# ------------------------------------------------------------------ perimeter and sky

func _perimeter() -> void:
	for s: float in [-1.0, 1.0]:
		_solid(Vector3(s * 168.0 - 0.5, -8, -169), Vector3(s * 168.0 + 0.5, 120, 169))
		_solid(Vector3(-169, -8, s * 168.0 - 0.5), Vector3(169, 120, s * 168.0 + 0.5))
		for c: float in [-60.0, 60.0]:
			_checkpoint(_face(c, s * 166.5, Vector3(0, 0, -s)))
			_checkpoint(_face(s * 166.5, c, Vector3(-s, 0, 0)))
	_in_far(_perimeter_towers)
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

## Where the landmarks stand: perimeter towers leave these clear.
const LANDMARK_SITES: Array[Vector3] = [Vector3(-196, 30, -196), Vector3(-205, 24, 185), Vector3(196, 36, -196), Vector3(212, 56, 12), Vector3(0, 34, -212), Vector3(-54, 20, -188), Vector3(54, 20, -188), Vector3(0, 70, 212)]

func _perimeter_towers() -> void:
	var k := 0
	for side in 4:
		var n := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI * 0.5).snappedf(1.0)
		var tangent := Vector3.UP.cross(n)
		var t := -205.0
		while t < 200.0:
			var w := rng.randf_range(19.0, 30.0)
			# the west side sits back behind the freeway
			var out := rng.randf_range(290.0, 310.0) if n.x > 0.5 else rng.randf_range(188.0, 206.0)
			var centre := -n * out + tangent * (t + w * 0.5)
			var clear := true
			for site in LANDMARK_SITES:
				if Vector2(centre.x - site.x, centre.z - site.z).length() < site.y + w * 0.5:
					clear = false
			if clear:
				_tower(centre, n, w, rng.randf_range(48.0, 118.0), k)
				k += 1
			t += w + rng.randf_range(3.0, 11.0)
	massing.raise("pagoda", Vector3(-54, 0, -190), Vector3(0, 0, 1), 34.0, 30.0, -8.0, 98.0)
	massing.raise("lantern", Vector3(54, 0, -190), Vector3(0, 0, 1), 34.0, 30.0, -8.0, 94.0)
	# a second row further back, so the Row has depth
	massing.raise("twins", Vector3(-22, 0, -240), Vector3(0, 0, 1), 36.0, 26.0, -8.0, 128.0)
	massing.raise("pile", Vector3(88, 0, -238), Vector3(0, 0, 1), 34.0, 26.0, -8.0, 112.0)
	# the street below was laid out from this point of the row of dice: a new form on the skyline must not reshuffle it
	rng.state = -6221596035029765069

## One distant building in the forms of the district it stands behind.
func _tower(c: Vector3, n: Vector3, w: float, h: float, k: int) -> void:
	_enter(c.x, c.z)
	var kind := massing.next(zone)
	massing.raise(kind, c, n, w, w * 0.9, -8.0, h)
	# signs only where the form has a flat front to carry them
	var f := _face((c + n * w * 0.45).x, (c + n * w * 0.45).z, n)
	if kind == "ziggurat" or kind == "frame":
		if k % 2 == 0:
			_lcd(far, _at(f, 0, rng.randf_range(20.0, 30.0), 1.8), ADS[k % ADS.size()], w * 0.8)
		else:
			_banner(far, _at(f, w * 0.2, h * 0.24, 1.8), ["OPEN LATE", "VOSS CARES", "NOVA SEES", "HOWDY", "YEEHAW"][k % 5], h * 0.3)
	elif kind == "portal":
		_banner(far, _at(f, w * 0.35, h * 0.34, 1.6), ["VOSS CARES", "NOVA SEES", "HOWDY"][k % 3], h * 0.34)

func _sky() -> void:
	var count := 30
	for i in count:
		var a := TAU * i / count
		var b := TAU * (i + 1) / count
		var p := Vector3(cos(a), 0, sin(a)) * 330.0
		var q := Vector3(cos(b), 0, sin(b)) * 330.0
		var up := Vector3(0, 150.0 + 40.0 * float(i % 3), 0)
		var down := Vector3(0, -10, 0)
		far.add_quad("skyline", p + down, q + down, q + up, p + up, false, Rect2(i, 0, 1, 1))
	for l: Array in [[Vector3(-320, 130, 180), Vector3(320, 130, 140), "ff5aa0"], [Vector3(-60, 150, 320), Vector3(40, 150, -320), "ffc060"]]:
		var a: Vector3 = l[0]
		var b: Vector3 = l[1]
		var right := (b - a).cross(Vector3.UP).normalized() * 0.9
		far.add_quad("stream:" + l[2], a - right, b - right, b + right, a + right)
	_hologram(Vector3(0, 17.5, -60), 5.5)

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
	var heights := {"prop_dumpster": 1.45}
	var fallback := {"prop_dumpster": Vector3(2.1, 1.4, 1.2)}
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
		var shade: Color = Color(0.95, 0.98, 1.0)
		var dim: Mesh = mesh.duplicate()
		for i in dim.get_surface_count():
			var m := dim.surface_get_material(i)
			if m is BaseMaterial3D:
				var copy := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				copy.albedo_color = shade
				# painted steel: as bare metal it mirrored the night and stood there as a black hole
				copy.metallic = 0.2
				copy.roughness = 0.85
				if copy is StandardMaterial3D:
					Plain.tidy(copy as StandardMaterial3D)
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

# ------------------------------------------------------------------ shared dressing

## Run a builder with the far mesh as the active kit, so signs and helpers land in it.
func _in_far(build_it: Callable) -> void:
	var near := kit
	kit = far
	signs.kit = far
	build_it.call()
	kit = near
	signs.kit = near

func _fb_on(k: Kit, f: Transform3D, mat: String, u: float, v: float, w: float, du: float, dv: float, dw: float) -> void:
	k.add_box(mat, _at(f, u, v, w), Vector3(du, dv, dw))

## Straight strut between two points.
func _beam(a: Vector3, b: Vector3, thick: float, mat: String) -> void:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT
	kit.add_box(mat, Transform3D(Basis.looking_at(d.normalized(), up), (a + b) * 0.5), Vector3(thick, thick, d.length()))

func _tube(path: PackedVector3Array, thick: float, mat: String, closed := false) -> void:
	for i in (path.size() if closed else path.size() - 1):
		_beam(path[i], path[(i + 1) % path.size()], thick, mat)

## Framed animated LED wall; height follows the first advert. ads = "a" or "a:b" (slideshow).
func _lcd(k: Kit, frame: Transform3D, ads: String, width: float) -> void:
	if SignKit.mute:
		return
	var t := signs.tex(SignKit.ADS + ads.get_slice(":", 0) + ".png")
	var size := Vector2(width, width * (float(t.get_height()) / t.get_width() if t != null else 0.56))
	k.add_box("metal_dark", frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.5)), Vector3(size.x + 0.8, size.y + 0.8, 0.9))
	var x := frame.basis.x * size.x * 0.5
	var y := frame.basis.y * size.y * 0.5
	k.add_quad("lcd:" + ads, frame.origin - x - y, frame.origin + x - y, frame.origin + x + y, frame.origin - x + y)
	for s: float in [-1.0, 1.0]:
		k.add_box("neon_blue", frame * Transform3D(Basis.IDENTITY, Vector3(0, s * (size.y * 0.5 + 0.3), 0)), Vector3(size.x + 0.6, 0.14, 0.14))

## Tall cloth banner with stacked letters. height in metres.
func _banner(k: Kit, frame: Transform3D, word: String, height: float) -> void:
	if SignKit.mute:
		return
	var w := clampf(height * 0.14, 1.4, 5.0)
	var tone: String = ["c:101a44", "c:4a0c2a", "c:3a2a06", "c:06302c"][rng.randi() % 4]
	var rim: String = ["neon_blue", "neon_magenta", "neon_amber", "neon_teal"][["c:101a44", "c:4a0c2a", "c:3a2a06", "c:06302c"].find(tone)]
	k.add_box(tone, frame, Vector3(w, height, 0.15))
	var step := minf(height * 0.9 / word.length(), w * 1.15)
	var keep := signs.kit
	signs.kit = k
	for i in word.length():
		if word[i] != " ":
			signs.text(frame * Transform3D(Basis.IDENTITY, Vector3(0, (word.length() - 1) * step * 0.5 - i * step, 0.1)), word[i], step * 0.72, "neon_white", w * 0.8, SignKit.FONT_BIG)
	signs.kit = keep
	for s: float in [-1.0, 1.0]:
		k.add_box(rim, frame * Transform3D(Basis.IDENTITY, Vector3(s * w * 0.5, 0, 0.05)), Vector3(0.14, height, 0.14))

## Glass lift shaft up a wall with two cars riding it (moved in the vertex shader).
func _lift(k: Kit, base: Transform3D, travel: float) -> void:
	for u: float in [-1.1, 1.1]:
		k.add_box("metal_dark", base * Transform3D(Basis.IDENTITY, Vector3(u, travel * 0.5, 0)), Vector3(0.25, travel + 3.0, 0.5))
	k.add_box("b:2a6a9a:0.7", base * Transform3D(Basis.IDENTITY, Vector3(0, travel * 0.5, -0.2)), Vector3(0.12, travel, 0.1))
	for i in 2:
		var x := base.basis.x * 0.9
		var y := base.basis.y * 2.4
		var o := base.origin + base.basis.z * (0.32 + i * 0.02)
		var tone := "lift:bfe8ff" if i == 0 else "lift:ffc870"
		k.add_quad(tone, o - x, o + x, o + x + y, o - x + y, false, Rect2(travel - 2.4, i * 0.47 + rng.randf() * 0.2, 0, 0))

func _spinner(p: Vector3, speed_scale: float, fill: Callable) -> Node3D:
	var root := Node3D.new()
	root.position = p
	add_child(root)
	var k := Kit.new(signs.material)
	k.chunk_size = 5000.0
	k.remap = signs.remap
	k.flat_ids = func(_id: String) -> bool: return true
	var near := kit
	kit = k
	fill.call()
	kit = near
	k.commit(root, false)
	root.set_meta("spin", speed_scale)
	_spin.append(root)
	return root

## Sweeping searchlight from a rooftop.
func _searchlight(p: Vector3, color: Color, lean: float, turn: float, length: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var a := TAU * i / 14.0
		var b := TAU * (i + 1) / 14.0
		var quad: Array = [[Vector3(cos(a) * 0.7, 0, sin(a) * 0.7), 1.0, a], [Vector3(cos(b) * 0.7, 0, sin(b) * 0.7), 1.0, b], [Vector3(cos(b) * 7.0, length, sin(b) * 7.0), 0.0, b], [Vector3(cos(a) * 7.0, length, sin(a) * 7.0), 0.0, a]]
		for j: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(Vector2(0, quad[j][1]))
			st.set_normal(Vector3(cos(quad[j][2]), 0, sin(quad[j][2])))
			st.add_vertex(quad[j][0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = signs.spot_material(color.darkened(0.45))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.rotation.z = lean
	var root := Node3D.new()
	root.position = p
	root.rotation.y = turn
	root.add_child(mi)
	root.set_meta("sweep", [turn, rng.randf_range(0.12, 0.28)])
	add_child(root)
	_sweep.append(root)

func _plume(p: Vector3, scale_: float, tone: Color) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(tone, 0.32))
	g.set_color(1, Color(tone, 0.0))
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
	quad.size = Vector2(scale_, scale_)
	quad.material = Plain.tidy(mat, true)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 10.0
	pm.initial_velocity_min = scale_ * 0.35
	pm.initial_velocity_max = scale_ * 0.55
	pm.gravity = Vector3(0.9, 0.2, 0.3)
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.9))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var gp := GPUParticles3D.new()
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gp.position = p
	gp.amount = 22
	gp.lifetime = 6.0
	gp.preprocess = 6.0
	gp.process_material = pm
	gp.draw_pass_1 = quad
	gp.visibility_aabb = AABB(Vector3(-30, -5, -30), Vector3(70, 60, 70))
	if scale_ < 1.0:
		gp.amount = 10
		gp.lifetime = 2.5
		gp.visibility_range_end = 45.0
	add_child(gp)

## Rooftop tower crane: mast, jib, counterweight, hanging load.
func _crane(base: Vector3, height: float, reach: float, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var top := base + Vector3(0, height, 0)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		_beam(base + Vector3(s.x, 0, s.y), top + Vector3(s.x, 0, s.y), 0.22, "hazard")
	for i in int(height / 3.0):
		var y := Vector3(0, i * 3.0, 0)
		_beam(base + y + Vector3(-1, 0, 1), base + y + Vector3(1, 3, 1), 0.12, "hazard")
		_beam(base + y + Vector3(1, 0, -1), base + y + Vector3(-1, 3, -1), 0.12, "hazard")
	var tip := top + b * Vector3(reach, 1.0, 0)
	var tail := top + b * Vector3(-reach * 0.34, 1.0, 0)
	var peak := top + Vector3(0, 6.0, 0)
	_beam(tail, tip, 0.45, "hazard")
	_beam(peak, tip, 0.08, "metal_dark")
	_beam(peak, tail, 0.08, "metal_dark")
	_beam(top, peak, 0.3, "hazard")
	kit.add_box("concrete_dark", Transform3D(b, tail + Vector3(0, -0.8, 0)), Vector3(3.4, 1.8, 2.0), 0.2)
	var hook := top + b * Vector3(reach * 0.78, 1.0, 0)
	_beam(hook, hook + Vector3(0, -height * 0.45, 0), 0.07, "metal_dark")
	kit.add_box("container_rust", Transform3D(b, hook + Vector3(0, -height * 0.45 - 0.7, 0)), Vector3(3.0, 1.3, 1.4), 0.1)
	kit.add_box("beacon:ffb020", Transform3D(b, tip + Vector3(0, 0.6, 0)), Vector3(0.5, 0.5, 0.5), 0.1)

# ------------------------------------------------------------------ landmarks

## Six silhouettes beyond the walls (the freeway is the seventh); each sits on its own compass bearing.
func _landmarks() -> void:
	_sphere_tower(Vector3(-196, -9, -196))
	_twist_tower(Vector3(-205, -9, 185))
	_voss_tower(Vector3(196, -9, -196))
	_arch_building(_face(208.0, 12.0, Vector3(-1, 0, 0)))
	_boot_sign(Vector3(0, -9, -214))
	_diamond_face(_face(0.0, 206.0, Vector3(0, 0, -1)))
	_hq_back()

## North-west: a lattice shaft carrying a wire sphere, ringed by orbiting lamps.
func _sphere_tower(c: Vector3) -> void:
	var hub := c + Vector3(0, 214, 0)
	for leg in 3:
		var a := TAU * leg / 3.0 + 0.3
		var na := TAU * (leg + 1) / 3.0 + 0.3
		var prev := c + Vector3(cos(a) * 24, 0, sin(a) * 24)
		var prev_n := c + Vector3(cos(na) * 24, 0, sin(na) * 24)
		for i in range(1, 12):
			var rad := lerpf(24.0, 6.0, pow(i / 11.0, 0.6))
			var y := i * 16.5
			var p := c + Vector3(cos(a) * rad, y, sin(a) * rad)
			var pn := c + Vector3(cos(na) * rad, y, sin(na) * rad)
			_beam(prev, p, 1.5, "l:6a7596")
			_beam(prev, pn, 0.5, "l:4a5274")
			_beam(prev_n, p, 0.5, "l:4a5274")
			_beam(p, pn, 0.6, "l:4a5274")
			if i % 3 == 0:
				kit.add_box("b:ff3040:1.4", Transform3D(Basis.IDENTITY, p), Vector3(1.6, 1.6, 1.6))
			prev = p
			prev_n = pn
	kit.add_cyl("l:2b3050:0.9", Transform3D(Basis.IDENTITY, c), 4.0, 3.2, 196.0, 12)
	var r := 27.0
	for i in 6:
		var a0 := -PI * 0.5 + PI * i / 6.0
		var a1 := -PI * 0.5 + PI * (i + 1) / 6.0
		kit.add_cyl("l:141a34", Transform3D(Basis.IDENTITY, hub + Vector3(0, sin(a0) * r * 0.88, 0)), cos(a0) * r * 0.88, cos(a1) * r * 0.88, (sin(a1) - sin(a0)) * r * 0.88, 18, false)
	for i in range(1, 8):
		var lat := -PI * 0.5 + PI * i / 8.0
		var ring := PackedVector3Array()
		for k in 28:
			var a := TAU * k / 28.0
			ring.append(hub + Vector3(cos(a) * cos(lat), sin(lat), sin(a) * cos(lat)) * r)
		_tube(ring, 0.5, "b:19b5ff:1.5", true)
	for m in 7:
		var arc := PackedVector3Array()
		for k in 29:
			var a := TAU * k / 28.0
			var yaw := PI * m / 7.0
			var p := hub + Vector3(cos(a) * cos(yaw), sin(a), cos(a) * sin(yaw)) * r
			arc.append(p)
			if k % 2 == 0:
				kit.add_box("b:dff4ff:2.4", Transform3D(Basis.IDENTITY, p), Vector3(1.1, 1.1, 1.1))
		_tube(arc, 0.35, "l:7c8cb8")
	_beam(hub + Vector3(0, r, 0), hub + Vector3(0, r + 26, 0), 0.9, "l:7c8cb8")
	kit.add_box("beacon:ff3040", Transform3D(Basis.IDENTITY, hub + Vector3(0, r + 27, 0)), Vector3(2, 2, 2))
	_spinner(hub, 0.5, func() -> void:
		var halo := PackedVector3Array()
		for k in 40:
			var a := TAU * k / 40.0
			halo.append(Vector3(cos(a) * 41.0, sin(a) * 7.0, sin(a) * 41.0))
		_tube(halo, 0.8, "b:ff2e88:1.8", true)
		for k in 8:
			kit.add_box("b:ffffff:3.0", Transform3D(Basis.IDENTITY, halo[k * 5]), Vector3(2.4, 2.4, 2.4)))

## South-west: floor plates that rotate a little each storey.
func _twist_tower(c: Vector3) -> void:
	var floors := 44
	var corners: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	for i in floors:
		var t := float(i) / floors
		var side := lerpf(34.0, 19.0, t) + sin(t * PI) * 5.0
		var yaw := t * PI * 0.85
		var b := Basis(Vector3.UP, yaw)
		var y := i * 4.8
		kit.add_box("l:1c4a5e:0.8", Transform3D(b, c + Vector3(0, y + 2.3, 0)), Vector3(side, 4.2, side))
		kit.add_box("l:0b1020", Transform3D(b, c + Vector3(0, y + 4.55, 0)), Vector3(side * 0.9, 0.6, side * 0.9))
		var j := 0
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			corners[j].append(c + Vector3(0, y + 2.3, 0) + b * Vector3(s.x * side * 0.5, 0, s.y * side * 0.5))
			j += 1
	for j in 4:
		_tube(corners[j], 0.9, "b:2effd0:1.6" if j % 2 == 0 else "b:19b5ff:1.6")
	var top := c + Vector3(0, floors * 4.8, 0)
	kit.add_cyl("l:1c4a5e", Transform3D(Basis.IDENTITY, top), 7.0, 0.2, 24.0, 4)
	kit.add_box("beacon:2effd0", Transform3D(Basis.IDENTITY, top + Vector3(0, 25, 0)), Vector3(1.6, 1.6, 1.6))

## North-east, Chrome Heights: Voss's stepped gold tower with a sunburst crown.
func _voss_tower(c: Vector3) -> void:
	var f := Transform3D(Basis(Vector3.UP, -PI * 0.25), c)
	var tiers: Array = [[46.0, 0.0, 96.0], [36.0, 96.0, 142.0], [27.0, 142.0, 178.0], [18.0, 178.0, 204.0], [10.0, 204.0, 222.0]]
	for tier: Array in tiers:
		var side: float = tier[0]
		var y0: float = tier[1]
		var y1: float = tier[2]
		kit.add_box("l:2a1c08:0.7", _at(f, 0, (y0 + y1) * 0.5, 0), Vector3(side, y1 - y0, side))
		kit.add_box("l:c8922c", _at(f, 0, y1, 0), Vector3(side + 2.0, 1.8, side + 2.0))
		for turn in 2:
			var face := f * Transform3D(Basis(Vector3.UP, turn * PI * 0.5 - PI * 0.5 * 0.0), Vector3.ZERO)
			for k in 5:
				var u := (k - 2) * side * 0.21
				var rise := (y1 - y0) * (1.0 if k == 2 else (0.92 if k % 2 == 1 else 0.82))
				kit.add_box("l:e0a83a", _at(face, u, y0 + rise * 0.5, side * 0.5 + 0.5), Vector3(side * 0.055, rise, 1.2))
				kit.add_box("b:ffc24a:1.3", _at(face, u, y0 + rise * 0.5, side * 0.5 + 1.2), Vector3(0.45, rise, 0.3))
	var crown := c + Vector3(0, 222, 0)
	var out := f.basis.z
	var right := f.basis.x
	for k in 13:
		var a := PI * k / 12.0
		var len := 30.0 if k % 2 == 0 else 20.0
		var d := right * cos(a) + Vector3.UP * sin(a)
		_beam(crown + out * 5.2 + d * 7.0, crown + out * 5.2 + d * len, 1.5, "l:e8b445")
		kit.add_box("b:ffd36a:2.2", Transform3D(f.basis, crown + out * 6.2 + d * len), Vector3(1.6, 1.6, 1.0))
	_beam(crown, crown + Vector3(0, 46, 0), 1.6, "l:e8b445")
	kit.add_box("beacon:ff1830", Transform3D(Basis.IDENTITY, crown + Vector3(0, 47, 0)), Vector3(3, 3, 3))
	kit.add_box("l:2a0610", _at(f, 0, 116.0, 18.6), Vector3(34, 13, 1.0))
	signs.text(_at(f, 0, 116.0, 19.3), "VOSS", 9.0, "b:ff2440:2.2", 30.0, SignKit.FONT_BIG)

## East: a stone tower with an arched window cut through it and a longhorn hologram turning inside. Shoulders step
## down on both sides; piers, belts, ledges and lit floors give the size away.
func _arch_building(f: Transform3D) -> void:
	_enter(f.origin.x, 40.0)
	var hole := 27.0
	var sill := 82.0
	var spring := 116.0
	var depth := 22.0
	var top_at := func(um: float) -> float:
		var a := absf(um)
		return 172.0 if a < 33.0 else (146.0 if a < 42.0 else 112.0)
	var stone := SignKit.wall("stone", Color("5a4640"))
	var pale := SignKit.wall("stone", Color("8a7060"))
	var lip_at := func(um: float) -> float:
		return spring + sqrt(maxf(0.0, hole * hole - um * um))
	for i in 34:
		var um := -49.5 + i * 3.0
		var top: float = top_at.call(um)
		var spans: Array = [[-9.0, top]]
		if absf(um) < hole:
			spans = [[-9.0, sill], [lip_at.call(um), top]]
		for s: Array in spans:
			var y0: float = s[0]
			var y1: float = s[1]
			kit.add_box("l:2c2630", _at(f, um, (y0 + y1) * 0.5, -depth * 0.5), Vector3(3.0, y1 - y0, depth))
			if i % 3 == 0:
				# full-height pier, buttressed at the foot
				_p(f, um - 1.5, (y0 + y1) * 0.5 + 0.8, 0.9, 1.1, y1 - y0 + 1.6, 1.8, pale)
				if y0 < 0.0:
					_p(f, um - 1.5, 6.0, 1.9, 1.7, 30.0, 3.4, pale.darkened(0.15))
	# storeys: panes sit back between the piers, floors in use light up end to end
	for level in 41:
		var y := 4.0 + level * 4.0
		var busy := rng.randf() < 0.3
		var belt := level % 7 == 6
		for b in 11:
			var u := -49.5 + b * 9.0 + 3.0
			var inside := absf(u) < hole + 3.0 and y > sill - 4.0 and y < float(lip_at.call(clampf(u, -hole, hole))) + 3.0
			if y > float(top_at.call(u)) - 4.0 or inside or absf(u) > 48.0:
				continue
			if belt:
				_p(f, u, y, 0.9, 9.0, 1.5, 2.2, stone.lightened(0.1))
				_g(f, u, y - 0.95, 1.9, 8.4, 0.16, 0.12, Color("ffb060"), 1.4)
				continue
			for k in 3:
				_win(f, u - 2.6 + k * 2.6, y, 0.12, 2.35, 2.9, _lamp_tint(), rng.randf_range(0.6, 1.0) if (busy and rng.randf() < 0.85) or rng.randf() < 0.06 else 0.0)
			_p(f, u, y - 1.85, 0.4, 7.9, 0.7, 0.8, stone)
	# roof terraces on the shoulders: parapet, water tank, trees, a crane on the west one
	for s: float in [-1.0, 1.0]:
		for t: Array in [[37.5, 146.0, 9.0], [46.0, 112.0, 9.0]]:
			var at := _at(f, s * float(t[0]), float(t[1]), -depth * 0.5)
			_p(at, 0, 0.7, depth * 0.5, float(t[2]) + 1.0, 1.4, 0.8, pale)
			_can(at * Vector3(0, 0, 4.0), 2.6, 5.0, SignKit.wall("shutter", Color("7a4a30")))
			for k in 4:
				_card(at * Vector3(-3.6 + k * 2.4, 1.8, 9.0), 4.4, k * 1.3, Color("5a8a50"))
	_crane(f * Vector3(37.5, 146.0, -12.0), 20.0, 17.0, 2.2)
	_lift(kit, _at(f, -31.5, 6.0, 2.6), 150.0)
	var rim := PackedVector3Array([f * Vector3(-hole, sill, 1.4)])
	for i in 17:
		var a := PI - PI * i / 16.0
		rim.append(f * Vector3(cos(a) * hole, spring + sin(a) * hole, 1.4))
	rim.append(f * Vector3(hole, sill, 1.4))
	_tube(rim, 1.2, "b:ff2e88:1.6", true)
	for i in rim.size() - 2:
		# voussoirs round the arch
		_beam(rim[i + 1], rim[i + 1] + (rim[i + 1] - f * Vector3(0, spring, 1.4)).normalized() * 3.2, 1.3, "l:6a5548")
	for s: float in [-1.0, 1.0]:
		kit.add_box("b:ffc24a:1.2", _at(f, s * 33.2, 160.0, 1.9), Vector3(0.6, 24.0, 0.6))
	kit.add_box("l:16121c", _at(f, 0, 163.0, 2.0), Vector3(60.0, 9.0, 1.2))
	signs.text(_at(f, 0, 163.0, 2.8), "BIG TEX TOWER", 6.0, "b:ffe2b0:1.9", 54.0, SignKit.FONT_BIG)
	if SignKit.mute:
		return
	_spinner(f * Vector3(0, 117.0, -depth * 0.5), 0.55, func() -> void:
		for s: float in [-1.0, 1.0]:
			var horn: PackedVector3Array = []
			var low: PackedVector3Array = []
			for p: Vector2 in [Vector2(5, 7), Vector2(11, 6), Vector2(17, 7), Vector2(22, 10), Vector2(24, 16)]:
				horn.append(Vector3(p.x * s, p.y, 0))
			for p: Vector2 in [Vector2(5, 3), Vector2(12, 2), Vector2(19, 4), Vector2(23, 9), Vector2(24, 16)]:
				low.append(Vector3(p.x * s, p.y, 0))
			_tube(horn, 0.9, "b:ffc24a:2.0")
			_tube(low, 0.9, "b:ffc24a:2.0")
			var skull: PackedVector3Array = []
			for p: Vector2 in [Vector2(0, 9), Vector2(5, 7), Vector2(7, 2), Vector2(4, -4), Vector2(3.4, -13), Vector2(0, -17)]:
				skull.append(Vector3(p.x * s, p.y, 0))
			_tube(skull, 0.8, "b:2effd0:1.8")
			var eye: PackedVector3Array = []
			for p: Vector2 in [Vector2(1.8, 2), Vector2(4.8, 3), Vector2(4, -1), Vector2(2, -0.5)]:
				eye.append(Vector3(p.x * s, p.y, 0))
			_tube(eye, 0.7, "b:ff2e88:2.4", true))

## North: a cowboy boot the size of a tower, with a spinning spur.
func _boot_sign(c: Vector3) -> void:
	if SignKit.mute:
		return
	var boot_front: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	_arch(kit, DIAGRID, Rect2(c.x - 20.0, c.z - 12.0, 40.0, 24.0), c.y, 43.0, boot_front, false)
	kit.add_box("l:221630:0.45", Transform3D(Basis.IDENTITY, c + Vector3(0, 58, 0)), Vector3(28, 14, 18))
	var f := _face(c.x, c.z + 14.0, Vector3(0, 0, 1))
	var base := 64.0
	var k := 56.0
	var pts: Array = [Vector2(-0.36, 1.02), Vector2(-0.22, 0.95), Vector2(-0.11, 0.9), Vector2(0.0, 0.95), Vector2(0.15, 1.02), Vector2(0.11, 0.72), Vector2(0.1, 0.48), Vector2(0.2, 0.33), Vector2(0.42, 0.24), Vector2(0.66, 0.18), Vector2(0.82, 0.09), Vector2(0.83, 0.0), Vector2(0.34, 0.0), Vector2(0.14, 0.09), Vector2(-0.04, 0.09), Vector2(-0.08, -0.09), Vector2(-0.34, -0.09), Vector2(-0.33, 0.18), Vector2(-0.38, 0.34), Vector2(-0.3, 0.55)]
	var outline := PackedVector3Array()
	for p: Vector2 in pts:
		outline.append(f * Vector3(p.x * k - 8.0, base + p.y * k, 0.8))
	for b: Array in [[-0.34, 0.14, 0.42, 0.98], [-0.32, 0.6, 0.06, 0.4], [-0.3, 0.24, -0.07, 0.3], [-0.05, 0.75, 0.02, 0.14]]:
		var x0: float = b[0]
		var x1: float = b[1]
		kit.add_box("l:4a1638", _at(f, (x0 + x1) * 0.5 * k - 8.0, base + (float(b[2]) + float(b[3])) * 0.5 * k, -0.4), Vector3((x1 - x0) * k, (float(b[3]) - float(b[2])) * k, 1.0))
	_tube(outline, 1.5, "b:ffb020:2.0", true)
	for row: Array in [[0.82, 0.04], [0.7, -0.02], [0.58, -0.04]]:
		var stitch := PackedVector3Array()
		for p: Vector2 in [Vector2(-0.3, 0.06), Vector2(-0.12, -0.05), Vector2(0.08, 0.06)]:
			stitch.append(f * Vector3((p.x + row[1]) * k - 8.0, base + (p.y + row[0]) * k, 1.0))
		_tube(stitch, 0.8, "b:ff2e88:2.0")
	var sole := PackedVector3Array([f * Vector3(-0.34 * k - 8.0, base + 0.02 * k, 1.0), f * Vector3(0.83 * k - 8.0, base + 0.035 * k, 1.0)])
	_tube(sole, 0.9, "b:19b5ff:1.8")
	var heel := f * Vector3(-0.42 * k - 8.0, base + 0.08 * k, 2.0)
	_beam(f * Vector3(-0.34 * k - 8.0, base + 0.12 * k, 1.0), heel, 1.2, "b:dff4ff:2.0")
	var wheel := _spinner(heel, 0.0, func() -> void:
		for i in 10:
			var a := TAU * i / 10.0
			var tip := Vector3(cos(a), sin(a), 0) * 11.0
			_beam(Vector3.ZERO, tip, 1.0, "b:dff4ff:2.2")
			kit.add_box("b:19b5ff:2.6", Transform3D(Basis(Vector3.BACK, a + PI * 0.25), tip), Vector3(1.8, 1.8, 1.0)))
	wheel.set_meta("roll", 1.4)
	kit.add_box("l:160a22", _at(f, 0, 50.0, -0.2), Vector3(44, 11, 1.0))
	signs.text(_at(f, 0, 50.0, 0.5), "GIDDY UP, DALLAS", 6.0, "b:ff2e88:2.0", 41.0, SignKit.FONT_BIG)

## South: the ShoeMoney diamond on an open steel gantry, in front of a cluster of real buildings at different depths.
func _diamond_face(f: Transform3D) -> void:
	_enter(0.0, 100.0)
	var o := f.origin
	var faces: Array[Vector3] = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	_arch(kit, DIAGRID, Rect2(o.x - 17.0, o.z + 20.0, 34.0, 26.0), -9.0, 176.0, faces, false)
	for t: Array in [["discs", -42.0, 25.0, 36.0, 118.0], ["sail", 42.0, 26.0, 36.0, 148.0], ["blades", -77.0, 30.0, 32.0, 84.0], ["gardens", -112.0, 28.0, 34.0, 112.0]]:
		massing.raise(t[0], Vector3(o.x + float(t[1]), 0, o.z + float(t[2])), Vector3(0, 0, -1), t[3], 30.0, -9.0, t[4])
	# podium joining them, with a lit arcade
	_part("matte", Transform3D(f.basis * Basis.from_scale(Vector3(118.0, 30.0, 12.0)), f * Vector3(0, 6.0, -7.0)), SignKit.wall("marble", Color("4a586e")))
	for i in 13:
		var u := -54.0 + i * 9.0
		_p(f, u - 4.5, 6.0, 0.0, 1.0, 30.0, 2.6, SignKit.wall("marble", Color("74829a")))
		for row in 3:
			_win(f, u, 3.0 + row * 6.0, -0.9, 7.4, 4.4, _lamp_tint(), rng.randf_range(0.5, 0.9) if rng.randf() < 0.6 else 0.0)
	# gantry: four lattice masts, cross beams, catwalks with rails and lamps, stays back to the towers
	var steel := "l:4a5470"
	for u: float in [-39.0, -13.0, 13.0, 39.0]:
		var high := 154.0 if absf(u) < 20.0 else 136.0
		for w: float in [-3.2, 0.0]:
			_beam(f * Vector3(u, 18.0, w), f * Vector3(u, high, w), 0.7, steel)
		for i in int((high - 18.0) / 8.0):
			var y := 18.0 + i * 8.0
			_beam(f * Vector3(u, y, 0.0 if i % 2 == 0 else -3.2), f * Vector3(u, y + 8.0, -3.2 if i % 2 == 0 else 0.0), 0.35, steel)
		_beam(f * Vector3(u, high - 8.0, -3.2), f * Vector3(u * 0.8, high - 22.0, -20.0), 0.45, steel)
	for y: float in [34.0, 62.0, 80.0, 136.0]:
		_beam(f * Vector3(-41.0, y, -1.6), f * Vector3(41.0, y, -1.6), 1.1, steel)
		_beam(f * Vector3(-41.0, y + 1.8, 0.6), f * Vector3(41.0, y + 1.8, 0.6), 0.18, "l:8a96b4")
		for i in 14:
			_p(f, -39.0 + i * 6.0, y + 0.9, 0.6, 0.14, 1.8, 0.14, Color("8a96b4"))
			if i % 2 == 0:
				kit.add_box("b:ffd9a0:2.0", _at(f, -39.0 + i * 6.0, y - 0.9, 0.3), Vector3(0.5, 0.25, 0.5))
	if SignKit.mute:
		return
	# the sign itself: three quarters of its old size, on a slatted dark board
	var k := 0.36
	var aside := -27.0 ## off the line down the middle of the street, into the west bay of the gantry
	var mid := 100.0
	var shape: Array = [Vector2(0, -71), Vector2(-62, 9), Vector2(-36, 47), Vector2(36, 47), Vector2(62, 9)]
	var outer := PackedVector3Array()
	var inner := PackedVector3Array()
	for p: Vector2 in shape:
		outer.append(f * Vector3(aside + p.x * k, mid + p.y * k, 1.6))
		inner.append(f * Vector3(aside + p.x * k * 0.88, mid + p.y * k * 0.88, 1.6))
	for i in outer.size():
		var j := (i + 1) % outer.size()
		kit.add_quad("l:0b1226", f * Vector3(aside, mid, 0.8), outer[i] - f.basis.z * 0.8, outer[j] - f.basis.z * 0.8, f * Vector3(aside, mid, 0.8))
	for i in 15:
		var y := -46.0 + i * 5.6
		var half := (62.0 * (y + 71.0) / 80.0 if y < 9.0 else 62.0 - 26.0 * (y - 9.0) / 38.0) * k * 0.95
		kit.add_box("l:18213c", _at(f, aside, mid + y * k, 1.0), Vector3(half * 2.0, 0.5, 0.5))
	_tube(outer, 1.7, "b:19b5ff:2.0", true)
	_tube(inner, 0.6, "b:dff4ff:1.8", true)
	signs.panel(_at(f, aside, mid - 2.0, 1.9), Vector2(29, 29), "logofar")
	# the name stays small: the diamond is the landmark, and the Yard next door is not his turf
	kit.add_box("l:0a0f1e", _at(f, aside, 64.0, 0.2), Vector3(26.0, 5.0, 0.8))
	signs.text(_at(f, aside, 64.0, 0.9), "SHOEMONEY", 3.2, "b:dff4ff:1.4", 23.0, SignKit.FONT_BIG)

# ------------------------------------------------------------------ the Yard's horizon

## What nobody else has on the skyline: portal cranes over the wall with their loads hanging lit, gas flares burning
## behind them, and a tin stack that keeps the plaza's glass out of the picture.
func _yard_works() -> void:
	_enter(120.0, 120.0)
	massing.raise("turned", Vector3(63.0, 0, 197.0), Vector3(0, 0, -1), 27.0, 24.0, -9.0, 122.0)
	_portal_crane(Vector3(121.0, 0, 176.0), Vector3(1, 0, 0), 62.0, 46.0, 0.3)
	_portal_crane(Vector3(177.0, 0, 118.0), Vector3(0, 0, 1), 54.0, 38.0, 0.72)
	# the Razorbacks' firm, across the whole girder: on their side of town the biggest name is theirs
	if not SignKit.mute:
		var girder := _face(125.0, 172.6, Vector3(0, 0, -1))
		kit.add_box("y:1a0c12", _at(girder, 0, 48.4, 0.1), Vector3(50.0, 6.4, 0.5), 0.05)
		signs.text(_at(girder, 0, 48.4, 0.5), "RAZORBACK FREIGHT", 4.6, "b:ff2e88:1.7", 47.0, SignKit.FONT_BIG)
		for s: float in [-3.0, 3.0]:
			kit.add_box("b:ffb05a:1.6", _at(girder, 0, 48.4 + s, 0.45), Vector3(49.0, 0.16, 0.16))
	# containers waiting under them, three to five high
	var tints: PackedStringArray = ["7a2a1c", "1e4a5a", "6a5a24", "4a4a50", "2c5a44", "7a4a1c"]
	for i in 22:
		var south := i < 11
		var at := Vector3(77.0 + i * 8.2, 0, 173.4) if south else Vector3(173.4, 0, 74.0 + (i - 11) * 8.2)
		for y in 3 + (i * 7) % 3:
			var tint := tints[(i * 5 + y * 3) % tints.size()]
			var shift := 0.35 * ((i + y) % 3 - 1)
			var size := Vector3(7.6, 2.5, 2.6) if south else Vector3(2.6, 2.5, 7.6)
			var o := at + Vector3(shift if south else 0.0, 1.3 + y * 2.6, 0.0 if south else shift)
			kit.add_box("y:" + tint, Transform3D(Basis.IDENTITY, o), size, 0.05)
			for r in 7:
				var u := (r - 3) * 1.05
				kit.add_box("y:" + Color(tint).darkened(0.35).to_html(false), Transform3D(Basis.IDENTITY, o + (Vector3(u, 0, 0) if south else Vector3(0, 0, u))), size * (Vector3(0.03, 0.9, 1.03) if south else Vector3(1.03, 0.9, 0.03)))
	for s: Array in [[Vector3(84.0, 0, 175.0), 34.0, 11.0], [Vector3(174.0, 0, 160.0), 58.0, 17.0], [Vector3(175.0, 0, 78.0), 44.0, 13.0]]:
		_flare(s[0], s[1], s[2])

## along = the way its beam runs. load = where on the beam the trolley stands, 0..1.
func _portal_crane(c: Vector3, along: Vector3, span: float, high: float, load_at: float) -> void:
	var paint := "y:8f7420"
	var dark := "y:2e1a10"
	var side := along.cross(Vector3.UP)
	var y0 := -8.0
	for s: float in [-1.0, 1.0]:
		var top := c + along * s * span * 0.5 + Vector3(0, high, 0)
		for w: float in [-1.0, 1.0]:
			var foot := c + along * s * (span * 0.5 + 2.0) + side * w * 7.0 + Vector3(0, y0, 0)
			_beam(foot, top + side * w * 2.4, 1.7, paint)
		for i in 4:
			var v := (i + 1) / 5.0
			var half := lerpf(7.0, 2.4, v)
			var mid := c + along * s * (span * 0.5 + 2.0 * (1.0 - v)) + Vector3(0, lerpf(y0, high, v), 0)
			_beam(mid - side * half, mid + side * half, 0.7, dark)
	# two girders with lacing, run out past the legs
	var a := c + Vector3(0, high, 0) - along * (span * 0.5 + 9.0)
	var b := c + Vector3(0, high, 0) + along * (span * 0.5 + 15.0)
	for w: float in [-2.4, 2.4]:
		for v: float in [0.0, 4.6]:
			_beam(a + side * w + Vector3(0, v, 0), b + side * w + Vector3(0, v, 0), 0.95, paint)
		var n := int(a.distance_to(b) / 5.0)
		for i in n:
			var p := a.lerp(b, float(i) / n) + side * w
			var q := a.lerp(b, float(i + 1) / n) + side * w
			_beam(p + Vector3(0, 4.6 * (i % 2), 0), q + Vector3(0, 4.6 * ((i + 1) % 2), 0), 0.45, dark)
			if i % 3 == 1:
				kit.add_box("b:ffb05a:2.0", Transform3D(Basis.IDENTITY, p + Vector3(0, -0.7, 0)), Vector3(0.7, 0.35, 0.7))
	for end: Vector3 in [a, b]:
		kit.add_box("beacon:ff3020", Transform3D(Basis.IDENTITY, end + Vector3(0, 6.0, 0)), Vector3(0.9, 0.9, 0.9))
	# mast over one leg with stays to both ends of the girders, as on a dockside crane, and a lit cab under them
	var peak := c + along * span * 0.5 + Vector3(0, high + 24.0, 0)
	for w: float in [-2.4, 2.4]:
		for u: float in [-6.0, 6.0]:
			_beam(c + along * (span * 0.5 + u) + side * w + Vector3(0, high + 4.6, 0), peak + side * w * 0.3, 0.8, paint)
		_beam(peak + side * w * 0.3, b + side * w + Vector3(0, 4.6, 0), 0.3, dark)
		_beam(peak + side * w * 0.3, a.lerp(b, 0.42) + side * w + Vector3(0, 4.6, 0), 0.3, dark)
		_beam(peak + side * w * 0.3, a + side * w + Vector3(0, 4.6, 0), 0.3, dark)
	kit.add_box("beacon:ff3020", Transform3D(Basis.IDENTITY, peak + Vector3(0, 0.8, 0)), Vector3(1.0, 1.0, 1.0))
	var cab := c + along * (span * 0.5 - 7.0) + Vector3(0, high - 3.4, 0)
	kit.add_box("y:3a3a3e", Transform3D(Basis.IDENTITY, cab), Vector3(4.6, 4.2, 4.6), 0.2)
	kit.add_box("b:ffd890:1.3", Transform3D(Basis.IDENTITY, cab + Vector3(0, 0.3, 0)), Vector3(4.8, 1.5, 4.8))
	# trolley, ropes and a container in the air
	var car := a.lerp(b, load_at)
	var turn := Basis(along, Vector3.UP, along.cross(Vector3.UP))
	kit.add_box("y:c8922c", Transform3D(turn, car + Vector3(0, -1.6, 0)), Vector3(6.0, 2.2, 6.4), 0.2)
	kit.add_box("b:ffe0a8:1.6", Transform3D(turn, car + Vector3(0, -1.7, 0)), Vector3(4.2, 0.9, 6.6))
	var hang := car + Vector3(0, -high * 0.42, 0)
	for u: float in [-4.6, 4.6]:
		for w: float in [-1.0, 1.0]:
			_beam(car + side * w, hang + along * u + side * w * 1.1 + Vector3(0, 2.0, 0), 0.14, dark)
	kit.add_box("y:8a2a1a", Transform3D(turn, hang), Vector3(13.0, 3.6, 3.2), 0.12)
	for i in 12:
		kit.add_box("y:5a1a10", Transform3D(turn, hang + along * (i - 5.5) * 1.05), Vector3(0.3, 3.3, 3.4))

## A lattice stack with a flame on top.
func _flare(foot: Vector3, high: float, flame: float) -> void:
	var steel := "y:4a2c1c"
	var top := foot + Vector3(0, high, 0)
	for i in 3:
		var a := TAU * i / 3.0
		var o := Vector3(cos(a), 0, sin(a))
		var a2 := TAU * (i + 1) / 3.0
		var o2 := Vector3(cos(a2), 0, sin(a2))
		_beam(foot + o * 4.0 + Vector3(0, -8.0, 0), top + o * 0.9, 0.55, steel)
		var n := int(high / 7.0)
		for k in n:
			var p := float(k) / n
			var q := float(k + 1) / n
			_beam(foot.lerp(top, p) + o * lerpf(4.0, 0.9, p), foot.lerp(top, q) + o2 * lerpf(4.0, 0.9, q), 0.28, steel)
	_beam(foot, top + Vector3(0, 1.6, 0), 1.0, "y:6a3a22")
	kit.add_cyl("y:2a1a14", Transform3D(Basis.IDENTITY, top + Vector3(0, 0.8, 0)), 1.5, 1.1, 1.6, 10)
	kit.add_box("b:ff8a30:2.2", Transform3D(Basis.IDENTITY, top + Vector3(0, 2.5, 0)), Vector3(1.6, 0.3, 1.6))
	for i in 3:
		var u := Vector3(cos(PI * i / 3.0), 0, sin(PI * i / 3.0)) * flame * 0.42
		var up := Vector3(flame * 0.18, flame, flame * 0.08)
		var o := top + Vector3(0, 2.3, 0)
		kit.add_quad("flame:ff8a30:0.75", o - u, o + u, o + u + up, o - u + up)

# ------------------------------------------------------------------ freeway (west)

func _freeway() -> void:
	_deck(Vector3(-196, 24, -300), Vector3(-262, 30, 0), Vector3(-190, 24, 300))
	_deck(Vector3(-290, 46, -230), Vector3(-160, 52, 0), Vector3(-270, 40, 260))
	_deck(Vector3(-182, 62, -260), Vector3(-250, 70, -40), Vector3(-330, 58, 190))

## One curved carriageway (quadratic curve) with pillars, edge light and two streams of traffic.
func _deck(a: Vector3, b: Vector3, c: Vector3) -> void:
	var path := PackedVector3Array()
	for i in 33:
		var t := i / 32.0
		path.append(a.lerp(b, t).lerp(b.lerp(c, t), t))
	kit.add_extrude("l:262b44", PackedVector2Array([Vector2(-6.5, -1.6), Vector2(6.5, -1.6), Vector2(8, 0), Vector2(-8, 0)]), path)
	var d := 0.0
	for i in path.size() - 1:
		var p := path[i]
		var q := path[i + 1]
		var right := (q - p).cross(Vector3.UP).normalized()
		var step := p.distance_to(q)
		for s: float in [-1.0, 1.0]:
			_beam(p + right * s * 7.8 + Vector3(0, 0.6, 0), q + right * s * 7.8 + Vector3(0, 0.6, 0), 0.45, "b:ff8a3a:2.0" if s > 0 else "b:19b5ff:2.0")
			_beam(p + right * s * 7.0 + Vector3(0, -1.7, 0), q + right * s * 7.0 + Vector3(0, -1.7, 0), 0.3, "l:4a5274")
		for lane: Array in [[3.6, "stream:ffd9a0", 1.0], [-3.6, "stream:ff3a3a", -1.0]]:
			var off := right * float(lane[0])
			var half := right * 1.3
			var up := Vector3(0, 0.25, 0)
			var u0 := d * float(lane[2]) / 120.0
			var u1 := (d + step) * float(lane[2]) / 120.0
			kit.add_quad(lane[1], p + off - half + up, q + off - half + up, q + off + half + up, p + off + half + up, false, Rect2(u0, 0, u1 - u0, 1))
		d += step
		if i % 2 == 0:
			kit.add_box("b:ffd9a0:1.6", Transform3D(Basis.IDENTITY, p + Vector3(0, -1.85, 0)), Vector3(1.6, 0.25, 1.6))
		if i % 3 == 1:
			kit.add_box("l:1c2138", Transform3D(Basis.IDENTITY, Vector3(p.x, (p.y - 1.6 - 9.0) * 0.5, p.z)), Vector3(3.2, p.y - 1.6 + 9.0, 3.2))
			kit.add_box("l:1c2138", Transform3D(Basis.looking_at((q - p).normalized(), Vector3.UP), p + Vector3(0, -2.4, 0)), Vector3(13.0, 1.6, 2.4))

# ------------------------------------------------------------------ district character

func _districts() -> void:
	_row_character()
	_cut_character()
	_yard_character()
	_civic_character()
	_city_character()
	_gold_ring()
	_north_street()

## Neon Row: warm, low, cluttered.
func _row_character() -> void:
	for side: float in [-1.0, 1.0]:
		var x := side * 9.75
		var z := -76.0
		var limit := -150.0 if side > 0 else -108.0
		while z > limit:
			var sag := PackedVector3Array()
			for i in 6:
				var t := i / 5.0
				sag.append(Vector3(x, 3.98 - sin(t * PI) * 0.22, z - t * 5.0))
			_tube(sag, 0.02, "c:050609")
			for i: int in [1, 2, 3, 4]:
				kit.add_box("g:ffb860:2.0", Transform3D(Basis.IDENTITY, sag[i] + Vector3(0, -0.07, 0)), Vector3(0.06, 0.09, 0.06), 0.02)
			z -= 5.0
	for p: Vector3 in [Vector3(9.4, WALK, -87), Vector3(-9.4, WALK, -85), Vector3(9.4, WALK, -113), Vector3(9.4, WALK, -147), Vector3(-9.4, WALK, -105), Vector3(9.4, WALK, -77)]:
		_junk(p, Vector3(-signf(p.x), 0, 0))

## Bags, cartons and crates heaped against a wall.
func _junk(p: Vector3, out: Vector3) -> void:
	var f := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), p)
	for i in 2:
		_drop("trashbag", f, -0.75 + i * 0.5, 0.05 + i * 0.1, rng.randf() * TAU, false)
	_drop("carton", f, 0.3, 0.0, rng.randf_range(-0.4, 0.4), false)
	if rng.randf() < 0.6:
		_drop("crate_plastic", f, 0.85, 0.05, rng.randf_range(-0.3, 0.3), false)
		street.put("crate_plastic", _at(f, 0.85, 0.25, 0.05) * Transform3D(Basis(Vector3.UP, 0.4), Vector3.ZERO))
	else:
		_drop("crate_wood", f, 0.95, 0.1, PI * 0.5, false)

## Baked street prop on the ground of a frame, with contact shadow and, when solid, a box collider.
func _drop(id: String, f: Transform3D, u: float, w: float, yaw := 0.0, solid := true) -> void:
	var at := _at(f, u, 0, w) * Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	var box := street.bounds(id)
	street.put(id, at)
	_shade(at, box.size.x * 1.5 + 0.1, box.size.z * 1.5 + 0.1, 0.6)
	if solid:
		# nothing shorter than a board can hop stays a trip edge: low props collide as a knee-high block
		var tall := maxf(box.size.y, 0.5)
		kit.add_collider_box(at * Transform3D(Basis.IDENTITY, Vector3(0, tall * 0.5, 0)), Vector3(box.size.x * 0.96, tall, box.size.z * 0.96))

## The Cut: pipework, chimneys, graffiti, cranes and steam on the warehouse side.
func _cut_character() -> void:
	# lamps under both lips: the banks you wallride were two black slopes with a rider-shaped hole in them
	for lz: float in [-108.0, -84.0, -34.0, -10.0, 14.0, 38.0, 84.0, 108.0]:
		for s: float in [-1.0, 1.0]:
			var at := Vector3(-125.0 + s * 13.2, -0.55, lz + s * 4.0)
			kit.add_box("metal_dark", Transform3D(Basis.IDENTITY, at + Vector3(s * 0.62, 0, 0)), Vector3(0.14, 0.22, 1.9), 0.03)
			kit.add_box("g:d8fff0:3.0", Transform3D(Basis.IDENTITY, at + Vector3(s * 0.53, -0.02, 0)), Vector3(0.05, 0.12, 1.7))
			_light(at + Vector3(-s * 2.6, 0.4, 0), Color(0.72, 1.0, 0.9), 12.0, 4.5)
	for y: float in [3.0, 3.55]:
		kit.add_box("container_rust" if y < 3.2 else "ramp_steel", Transform3D(Basis.IDENTITY, Vector3(-143.5, y, 0)), Vector3(0.34, 0.34, 100.0), 0.1)
	var z := -150.0
	var i := 0
	while z <= 150.0:
		if absf(absf(z) - 60.0) > 12.0:
			kit.add_cyl("ramp_steel", Transform3D(Basis.IDENTITY, Vector3(-143.6, WALK, z)), 0.3, 0.3, 4.6, 8)
			kit.add_cyl("metal_dark", Transform3D(Basis.IDENTITY, Vector3(-143.6, 2.0, z)), 0.42, 0.42, 0.2, 8)
			var f := _face(-143.9, z + 6.0, Vector3(1, 0, 0))
			var tex := "tag_shoe" if i % 3 == 0 else "tag_rival"
			if i % 2 == 0:
				signs.panel(_at(f, 0, 1.55, 0.06), Vector2(5.2, 2.2), "decal:" + tex)
			i += 1
		z += 17.0
	for st: Array in [[-157.0, -122.0, 34.0], [-157.0, 34.0, 42.0], [-157.0, 122.0, 30.0]]:
		var p := Vector3(st[0], WALK, st[1])
		var h: float = st[2]
		kit.add_cyl("brick", Transform3D(Basis.IDENTITY, p), 1.9, 1.3, h, 12)
		for k in 3:
			kit.add_cyl("hazard" if k < 2 else "metal_dark", Transform3D(Basis.IDENTITY, p + Vector3(0, h - 1.0 - k * 2.4, 0)), 1.45, 1.42, 0.8, 12, false)
		kit.add_box("beacon:ff3040", Transform3D(Basis.IDENTITY, p + Vector3(1.3, h + 0.2, 0)), Vector3(0.35, 0.35, 0.35))
		_plume(p + Vector3(0, h + 1.0, 0), 5.0, Color(0.55, 0.5, 0.7))
	_crane(Vector3(-152, 10.0, -84), 26.0, 18.0, -0.3)
	_crane(Vector3(-152, 12.0, 88), 30.0, 20.0, 0.5)

## Razorback Yard: floodlight masts over the fence, rust all round.
func _yard_character() -> void:
	for spot: Array in [[Vector3(70.6, WALK, 70.6), Vector3(1, 0, 1)], [Vector3(164, WALK, 70.6), Vector3(-1, 0, 1)], [Vector3(70.6, WALK, 164), Vector3(1, 0, -1)], [Vector3(164, WALK, 164), Vector3(-1, 0, -1)]]:
		var p: Vector3 = spot[0]
		var toward: Vector3 = (spot[1] as Vector3).normalized()
		var f := Transform3D(Basis(Vector3.UP.cross(toward), Vector3.UP, toward), p)
		kit.add_cyl("container_rust", Transform3D(Basis.IDENTITY, p), 0.34, 0.18, 19.0, 8)
		_fb(f, "metal_dark", 0, 19.3, 0, 3.4, 1.7, 0.3, 0.05)
		for u: float in [-1.15, 0.0, 1.15]:
			for v: float in [18.9, 19.7]:
				_fb(f, "g:fff0d8:3.2", u, v, 0.17, 0.8, 0.55, 0.06)
		var cone := "cone:ffd9a8:0.05"
		for s in 10:
			var a0 := TAU * s / 10.0
			var a1 := TAU * (s + 1) / 10.0
			var head := p + Vector3(0, 19.0, 0) + toward * 0.6
			var end := p + toward * 13.0
			kit.add_quad(cone, end + Vector3(cos(a0), 0, sin(a0)) * 7.0, end + Vector3(cos(a1), 0, sin(a1)) * 7.0, head + Vector3(cos(a1), 0, sin(a1)) * 0.5, head + Vector3(cos(a0), 0, sin(a0)) * 0.5)
		_solid(p - Vector3(0.3, 0, 0.3), p + Vector3(0.3, 8.0, 0.3))
	_searchlight(Vector3(178, 40, 120), Color(1.0, 0.18, 0.5), 0.5, 2.1, 160.0)

## Diamond Plaza: trees and light art on the civic pavement.
func _civic_character() -> void:
	var spots: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		for t: float in CIVIC_TREES:
			# along the kerb: between a trunk and the plaza wall a rider would stick
			spots.append(Vector3(s * 52.3, WALK, t))
			spots.append(Vector3(t, WALK, s * 52.3))
	for p in spots:
		var close := false
		for tag: Array in TAGS:
			if p.distance_to(tag[0]) < 4.0:
				close = true
		if close:
			continue
		_street_tree(p)
		kit.add_cyl("neon_blue", Transform3D(Basis.IDENTITY, p), 0.62, 0.62, 0.05, 12, false)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var p := Vector3(sx * 49.4, WALK, sz * 49.4)
			kit.add_cyl("chrome", Transform3D(Basis.IDENTITY, p), 0.12, 0.05, 6.0, 8)
			for i in 5:
				var ring := PackedVector3Array()
				var b := Basis(Vector3(sx, 0, -sz).normalized(), i * 0.28 - 0.56)
				for k in 20:
					var a := TAU * k / 20.0
					ring.append(p + Vector3(0, 3.0 + i * 0.7, 0) + b * Vector3(cos(a), 0, sin(a)) * (1.0 - i * 0.12))
				_tube(ring, 0.045, ["neon_blue", "neon_teal", "neon_white", "neon_teal", "neon_blue"][i], true)
			_solid(p - Vector3(0.14, 0, 0.14), p + Vector3(0.14, 3.0, 0.14))

## Sky bridges, roof gardens, banners, LCDs, lifts and searchlights over the built blocks.
func _city_character() -> void:
	for b: Array in [[88.0, 17.0, 0], [118.0, 27.0, 1], [144.0, 20.0, 2]]:
		var x: float = b[0]
		var y: float = b[1]
		var plan: Array[PackedVector3Array] = []
		for v: float in [y, y + 3.4]:
			plan.append(PackedVector3Array([Vector3(x - 2.6, v, -5.4), Vector3(x + 2.6, v, -5.4), Vector3(x + 2.6, v, 5.4), Vector3(x - 2.6, v, 5.4)]))
		kit.add_shell("w:0:46648e:0.90", plan, Vector2(1.7, 3.9))
		for s: float in [-2.62, 2.62]:
			_box("neon_blue" if b[2] != 1 else "neon_amber", Vector3(x + s - 0.06, y + 0.1, -5.0), Vector3(x + s + 0.06, y + 0.22, 5.0))
		_box("metal_dark", Vector3(x - 2.9, y + 3.4, -5.4), Vector3(x + 2.9, y + 3.7, 5.4), 0.1)
	_banner(kit, _face(72.3, -42.0, Vector3(-1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 19.0, 0.6)), "RODEO BANK", 22.0)
	_banner(kit, _face(-72.3, -3.0, Vector3(1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 18.0, 0.6)), "VOSS LOVES YOU", 20.0)
	_banner(kit, _face(-72.3, 107.0, Vector3(1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 17.0, 0.6)), "YEEHAW", 16.0)
	_lcd(kit, _face(-72.3, -143.0, Vector3(1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 14.0, 0.9)), "ad_energy:ad_chrome", 15.0)
	_lcd(kit, _face(-72.3, 143.0, Vector3(1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 16.0, 0.9)), "ad_noodle:ad_armadillo", 17.0)
	_lcd(kit, _face(72.3, 40.0, Vector3(-1, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 24.0, 1.0)), "ad_chrome:ad_noodle", 16.0)
	_garden(Rect2(-103, 101, 29, 29), 30.2)
	_garden(Rect2(-103, -130, 29, 27), 26.2)
	_searchlight(Vector3(-90, 36, -30), Color(0.2, 0.65, 1.0), 0.45, 0.4, 170.0)
	_searchlight(Vector3(116, 62, -28), Color(1.0, 0.75, 0.3), -0.4, 1.7, 160.0)
	_searchlight(Vector3(-205, 4, -40), Color(0.3, 1.0, 0.85), 0.35, 3.6, 200.0)
	_searchlight(Vector3(60, 60, 200), Color(0.25, 0.55, 1.0), -0.3, 0.9, 190.0)
	_plume(Vector3(140, 84, 30), 6.0, Color(0.6, 0.45, 0.65))
	_plume(Vector3(-88.5, 57, 32), 8.0, Color(0.42, 0.6, 0.58))

## Planted roof: a rim of shrubs and small trees under string lights.
func _garden(r: Rect2, y: float) -> void:
	var a := r.position + Vector2(1.2, 1.2)
	var b := r.end - Vector2(1.2, 1.2)
	for i in 34:
		var t := rng.randf()
		var p := Vector2(lerpf(a.x, b.x, t), a.y if i % 2 == 0 else b.y)
		if i % 3 == 0:
			p = Vector2(b.x if i % 2 == 0 else a.x, lerpf(a.y, b.y, t))
		var h := rng.randf_range(1.2, 3.4)
		_card(Vector3(p.x, y + h * 0.5, p.y), h, t * PI, Color("6aa05a"))
	for x: float in [a.x, b.x]:
		var path := PackedVector3Array()
		for i in 13:
			var t := i / 12.0
			path.append(Vector3(x, y + 3.6 - sin(t * PI * 3.0) * sin(t * PI * 3.0) * 0.5, lerpf(a.y, b.y, t)))
		_tube(path, 0.05, "c:050609")
		for p in path:
			kit.add_box("g:ffb860:2.4", Transform3D(Basis.IDENTITY, p + Vector3(0, -0.16, 0)), Vector3(0.24, 0.24, 0.24), 0.08)

# ------------------------------------------------------------------ street level

## Stickers, cartons, parked bikes and cars: the layer you only notice up close.
func _street_life() -> void:
	for ns: bool in [true, false]:
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				for along: float in STREET_LIFE:
					var p := Vector3(c + side * 11.4, WALK, along) if ns else Vector3(along, WALK, c + side * 11.4)
					var near_tag := false
					for t: Array in TAGS:
						if p.distance_to(t[0]) < 5.0:
							near_tag = true
					if near_tag or is_cut(p.x, p.z) or (not ns and along < -105.0) or (absf(p.x) < 14.0 and absf(p.z) < 76.0):
						continue
					if rng.randf() < 0.55:
						_junk(p, Vector3(-side, 0, 0) if ns else Vector3(0, 0, -side))
					elif rng.randf() < 0.6:
						_bike(p, Vector3(0, 0, 1) if ns else Vector3(1, 0, 0))
	# parked cars on the dead-end stubs, out of the traffic ring and on the outer kerb: riders drop off the roofs
	# of Neon Row and Shoe HQ on to the inner one
	for c: float in [-60.0, 60.0]:
		for t: float in [-142.0, -116.0, 118.0, 144.0]:
			if rng.randf() < 0.75:
				_parked(Vector3(c + 5.0 * signf(c), 0, t), Vector3(0, 0, 1))
			if absf(t) > 80.0 and not is_cut(t, c) and rng.randf() < 0.55:
				_parked(Vector3(t, 0, c + 5.0 * signf(c)), Vector3(1, 0, 0))

func _bike(p: Vector3, dir: Vector3) -> void:
	var f := Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), p)
	_drop("bike", f, 0, 0, rng.randf_range(-0.12, 0.12))
	_g(f, 0.6, 0.97, 0, 0.05, 0.1, 0.1, Color("fff0d0"), 5.0)

func _parked(p: Vector3, dir: Vector3) -> void:
	var f := Transform3D(Basis(dir, Vector3.UP, dir.cross(Vector3.UP)), p)
	_shade(f, 5.6, 2.9, 0.75)
	kit.add_collider_box(_at(f, 0, 0.75, 0), Vector3(4.4, 1.4, 1.95))
	var id: String = ["covered_car", "car_muscle", "covered_car", "car_lux"][_prop_count % 4]
	_prop_count += 1
	var turned := f * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3.ZERO)
	if id == "covered_car":
		street.put(id, turned)
		return
	var car: Node3D = (load("res://assets/models/cars/%s.glb" % id) as PackedScene).instantiate()
	car.transform = turned
	for node: Node in car.find_children("*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).visibility_range_end = 90.0
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(car)

# ------------------------------------------------------------------ hover traffic

## Side silhouette (x forward, y up) swept across the width, narrower at the roof. Colour alpha 0 = hull.
func _hull(st: SurfaceTool, outline: PackedVector2Array, half: float, tuck: float, color: Color) -> void:
	var top := -INF
	var low := INF
	for q in outline:
		top = maxf(top, q.y)
		low = minf(low, q.y)
	var at := func(q: Vector2, s: float) -> Vector3:
		return Vector3(q.x, q.y, s * (half - tuck * (q.y - low) / maxf(0.01, top - low)))
	var mid := Vector2.ZERO
	for q in outline:
		mid += q / outline.size()
	for i in outline.size():
		var q0 := outline[i]
		var q1 := outline[(i + 1) % outline.size()]
		var e := (q1 - q0).normalized()
		var n := Vector2(e.y, -e.x)
		if n.dot((q0 + q1) * 0.5 - mid) < 0.0:
			n = -n
		_tri_to(st, at.call(q0, -1.0), at.call(q0, 1.0), at.call(q1, 1.0), Vector3(n.x, n.y, 0), color)
		_tri_to(st, at.call(q0, -1.0), at.call(q1, 1.0), at.call(q1, -1.0), Vector3(n.x, n.y, 0), color)
		for s: float in [-1.0, 1.0]:
			_tri_to(st, at.call(mid, s), at.call(q0, s), at.call(q1, s), Vector3(0, 0.25, s).normalized(), color)

func _tri_to(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	for v: Vector3 in ([a, b, c] if (b - a).cross(c - a).dot(n) < 0.0 else [a, c, b]):
		st.set_color(color)
		st.set_normal(n)
		st.add_vertex(v)

func _side_lamp(st: SurfaceTool, p: Vector3, h: Vector3, color: Color) -> void:
	for s: float in [-1.0, 1.0]:
		var a := Vector3(p.x + s * h.x, p.y - h.y, p.z - h.z)
		var b := Vector3(p.x + s * h.x, p.y - h.y, p.z + h.z)
		var up := Vector3(0, h.y * 2.0, 0)
		_tri_to(st, a, b, b + up, Vector3(s, 0, 0), color)
		_tri_to(st, a, b + up, a + up, Vector3(s, 0, 0), color)

## Streak from x0 to x1 at height y, lying flat and standing up, so it shows from below and from the side.
func _streak(st: SurfaceTool, x0: float, x1: float, y: float, z: float, wide: float, color: Color) -> void:
	for side: Vector3 in [Vector3(0, 0, wide), Vector3(0, wide, 0)]:
		var o := Vector3(0, y, z)
		var q: Array = [[Vector3(x0, 0, 0) - side, Vector2(0, 0)], [Vector3(x0, 0, 0) + side, Vector2(0, 1)], [Vector3(x1, 0, 0) + side, Vector2(1, 1)], [Vector3(x1, 0, 0) - side, Vector2(1, 0)]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_color(color)
			st.set_uv(q[i][1])
			st.add_vertex(o + (q[i][0] as Vector3))

## Cars in the sky lanes: one MultiMesh for the bodies and one for their light streaks, moved in the vertex shader.
func _hover_traffic() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paint := Color(0.05, 0.06, 0.09, 0.0)
	_hull(st, PackedVector2Array([Vector2(-2.3, 0.05), Vector2(-1.7, -0.28), Vector2(1.5, -0.28), Vector2(2.55, 0.0), Vector2(1.9, 0.3), Vector2(-1.9, 0.42), Vector2(-2.35, 0.32)]), 0.98, 0.12, paint)
	_hull(st, PackedVector2Array([Vector2(-1.7, 0.4), Vector2(1.35, 0.3), Vector2(0.45, 0.78), Vector2(-0.95, 0.82)]), 0.82, 0.24, Color(0.02, 0.035, 0.06, 0.0))
	for s: float in [-1.0, 1.0]:
		# thruster pods, lamps
		for x: float in [-1.45, 1.35]:
			_hull(st, PackedVector2Array([Vector2(x - 0.5, -0.42), Vector2(x + 0.5, -0.42), Vector2(x + 0.36, -0.1), Vector2(x - 0.36, -0.1)]), 1.12, 0.1, Color(0.025, 0.03, 0.045, 0.0))
		_side_lamp(st, Vector3(2.28, 0.06, s * 0.66), Vector3(0.05, 0.055, 0.2), Color(0.9, 0.95, 1.0, 1.0))
		_side_lamp(st, Vector3(-2.36, 0.24, s * 0.55), Vector3(0.03, 0.04, 0.36), Color(1.0, 0.08, 0.1, 0.75))
	_hull(st, PackedVector2Array([Vector2(-1.8, -0.44), Vector2(1.7, -0.44), Vector2(1.7, -0.42), Vector2(-1.8, -0.42)]), 0.5, 0.0, Color(0.1, 0.55, 1.0, 0.22))
	var mesh := st.commit()
	mesh.surface_set_material(0, signs.hover_material())
	var ts := SurfaceTool.new()
	ts.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		_streak(ts, -2.4, -13.0, 0.24, s * 0.55, 0.11, Color(1.0, 0.07, 0.09, 1.0))
		_streak(ts, 2.35, 7.5, 0.04, s * 0.62, 0.24, Color(0.7, 0.85, 1.0, 0.5))
	var trails := ts.commit()
	trails.surface_set_material(0, signs.trail_material())
	# [from, to, cars, speed]: high enough never to fill a skater's view
	var lanes: Array = [
		[Vector3(-330, 46, -54), Vector3(330, 46, -54), 13, 19.0], [Vector3(330, 52, -66), Vector3(-330, 52, -66), 12, 23.0],
		[Vector3(66, 58, -330), Vector3(66, 58, 330), 13, 21.0], [Vector3(54, 50, 330), Vector3(54, 50, -330), 11, 17.0],
		[Vector3(-66, 68, 330), Vector3(-66, 68, -330), 12, 26.0], [Vector3(-330, 80, 60), Vector3(330, 80, 120), 11, 31.0],
		[Vector3(330, 92, -20), Vector3(-330, 92, 40), 11, 28.0], [Vector3(-140, 108, -330), Vector3(-20, 108, 330), 10, 34.0],
	]
	var total := 0
	for l: Array in lanes:
		total += int(l[2])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = total
	var n := 0
	for l: Array in lanes:
		var from: Vector3 = l[0]
		var to: Vector3 = l[1]
		var dir := (to - from).normalized()
		var right := dir.cross(Vector3.UP).normalized()
		var basis_ := Basis(dir, right.cross(dir), right)
		var length := from.distance_to(to)
		for i in int(l[2]):
			var jitter := right * rng.randf_range(-1.5, 1.5) + Vector3(0, rng.randf_range(-1.0, 1.0), 0)
			mm.set_instance_transform(n, Transform3D(basis_, from + jitter))
			mm.set_instance_custom_data(n, Color(length, float(l[3]), (i + rng.randf() * 0.7) * length / float(l[2]), rng.randf()))
			n += 1
	var glow := MultiMesh.new()
	glow.transform_format = MultiMesh.TRANSFORM_3D
	glow.use_custom_data = true
	glow.mesh = trails
	glow.instance_count = total
	for i in total:
		glow.set_instance_transform(i, mm.get_instance_transform(i))
		glow.set_instance_custom_data(i, mm.get_instance_custom_data(i))
	for each: Array in [["HoverTraffic", mm], ["HoverTrails", glow]]:
		var node := MultiMeshInstance3D.new()
		node.name = each[0]
		node.multimesh = each[1]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-340, 40, -340), Vector3(680, 80, 680))
		add_child(node)

# ------------------------------------------------------------------ parts (MultiMesh)

## One instance of a part. kind: matte gloss glow leaf cyl win drip.
func _part(kind: String, xf: Transform3D, color: Color) -> void:
	var cell := 90.0 if _small or kind == "card" or kind == "room" else 240.0
	if (_small or kind == "card" or kind == "room") and kind != "drip":
		kind = "s" + kind
	var key := "%d,%d|%s" % [floori(xf.origin.x / cell + 0.5), floori(xf.origin.z / cell + 0.5), kind]
	if not _parts.has(key):
		var list: Array[Transform3D] = []
		_parts[key] = [list, PackedColorArray()]
	var entry: Array = _parts[key]
	(entry[0] as Array[Transform3D]).append(xf)
	var colors: PackedColorArray = entry[1]
	colors.append(color)
	entry[1] = colors

## Box part in wall coordinates.
func _p(f: Transform3D, u: float, v: float, w: float, du: float, dv: float, dw: float, color: Color, kind := "matte") -> void:
	_part(kind, Transform3D(f.basis * Basis.from_scale(Vector3(du, dv, dw)), f * Vector3(u, v, w)), color)

## Glowing part; storeys behind the skate lines burn lower.
func _g(f: Transform3D, u: float, v: float, w: float, du: float, dv: float, dw: float, color: Color, energy: float) -> void:
	var lin := color.srgb_to_linear() * (energy * 0.75 * lerpf(0.35, 1.0, smoothstep(6.0, 15.0, v)))
	lin.a = 1.0
	_p(f, u, v, w, du, dv, dw, lin, "glow")

## A window pane in wall coordinates: lit is 0 for dark glass.
func _win(f: Transform3D, u: float, v: float, w: float, du: float, dv: float, tint: Color, lit: float) -> void:
	var c := tint
	c.a = lit * 0.85 * lerpf(0.45, 1.0, smoothstep(6.0, 15.0, v))
	_part("win", Transform3D(f.basis * Basis.from_scale(Vector3(du, dv, 1.0)), f * Vector3(u, v, w)), c)

## A recessed bay: pane set back inside jambs, lintel and a projecting sill, often with a stain under it.
func _bay(f: Transform3D, u: float, v: float, du: float, dv: float, tint: Color, lit: float, stone: Color, depth := 0.28) -> void:
	# its own throw of the dice, so the city's layout does not move
	var roll := posmod(hash(Vector3i(roundi(u * 10.0), roundi(v * 10.0), roundi((f.origin.x + f.origin.z * 7.0) * 10.0))), 100)
	var close := v < 15.0
	if close and ((lit > 0.0 and roll < 70) or (v < 12.0 and roll >= 76)):
		# a lit room you look into, not a lit sheet: it slides behind its frame as you ride by
		shops._glass(f, u, du, v - dv * 0.5, v + dv * 0.5, ["tea", "lobby", "plants", "laundry", "barber", "gallery"][roll % 6], 0.75, 0.03)
	else:
		_win(f, u, v, 0.025, du, dv, tint, lit)
	if close:
		depth += 0.16
		_p(f, u, v, 0.07, 0.07, dv, 0.04, Color("15161c"))
		_p(f, u, v + dv * 0.18, 0.07, du, 0.06, 0.04, Color("15161c"))
		if roll % 9 == 4:
			_p(f, u + du * 0.22, v - dv * 0.5 - 0.42, 0.3, 0.74, 0.46, 0.5, Color("7a7e88"))
			for i in 4:
				_p(f, u + du * 0.22, v - dv * 0.5 - 0.56 + i * 0.1, 0.56, 0.6, 0.03, 0.02, Color("25272e"))
		elif roll % 11 == 3:
			_p(f, u - du * 0.5 - 0.3, v - 0.4, 0.16, 0.14, dv + 1.4, 0.14, Color("4a3a30"))
	for s: float in [-1.0, 1.0]:
		_p(f, u + s * (du * 0.5 + 0.08), v, depth * 0.5, 0.16, dv + 0.1, depth, stone.darkened(0.15))
	_p(f, u, v + dv * 0.5 + 0.12, depth * 0.55, du + 0.36, 0.2, depth * 1.1, stone)
	_p(f, u, v - dv * 0.5 - 0.08, depth * 0.65, du + 0.46, 0.14, depth * 1.3, stone.lightened(0.12))
	if rng.randf() < 0.3:
		_drip(f, u + rng.randf_range(-0.3, 0.3) * du, v - dv * 0.5 - 0.15, rng.randf_range(0.5, du), rng.randf_range(0.6, 1.5), 0.02)

## Grime running down from (u, top).
func _drip(f: Transform3D, u: float, top: float, width: float, length: float, w: float, rust := false) -> void:
	var tone := Color("5a2a10") if rust or rng.randf() < 0.3 else Color("0a0806")
	tone.a = rng.randf_range(0.55, 0.95)
	_part("drip", Transform3D(f.basis * Basis.from_scale(Vector3(width, length, 1.0)), f * Vector3(u, top - length * 0.5, w)), tone)

func _lamp_tint() -> Color:
	return Color(_zone_pick("window"))

func _strut(a: Vector3, b: Vector3, thick: float, color: Color, kind := "matte") -> void:
	var d := b - a
	var up := Vector3.UP if absf(d.normalized().y) < 0.99 else Vector3.RIGHT
	_part(kind, Transform3D(Basis.looking_at(d.normalized(), up) * Basis.from_scale(Vector3(thick, thick, d.length())), (a + b) * 0.5), color)

## Tapered bark-covered limb between two points.
func _taper(a: Vector3, b: Vector3, r0: float, r1: float, seg: int) -> void:
	var up := (b - a).normalized()
	var side := up.cross(Vector3.RIGHT).normalized()
	kit.add_cyl("t:damaged:5a4634", Transform3D(Basis(up.cross(side), up, side), a - up * 0.03), r0, r1, a.distance_to(b) + 0.06, seg, false)

func _can(p: Vector3, radius: float, height: float, color: Color) -> void:
	_part("cyl", Transform3D(Basis.from_scale(Vector3(radius * 2.0, height, radius * 2.0)), p + Vector3(0, height * 0.5, 0)), color)

func _commit_parts() -> void:
	var box := BoxMesh.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 10
	cyl.rings = 0
	var leaf := SphereMesh.new()
	leaf.radius = 0.62
	leaf.height = 1.24
	leaf.radial_segments = 7
	leaf.rings = 3
	var pane := QuadMesh.new()
	pane.size = Vector2.ONE
	for key: String in _parts:
		var kind := key.get_slice("|", 1)
		var small := kind.begins_with("s")
		if small:
			kind = kind.substr(1)
		var list: Array[Transform3D] = _parts[key][0]
		var colors: PackedColorArray = _parts[key][1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		match kind:
			"cyl":
				mm.mesh = cyl
			"leaf":
				mm.mesh = leaf
			"win", "drip", "room", "card", "cloth":
				mm.mesh = pane
			_:
				mm.mesh = box
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
			mm.set_instance_color(i, colors[i])
		var node := MultiMeshInstance3D.new()
		node.name = "parts_" + key.replace("|", "_")
		node.multimesh = mm
		node.material_override = signs.part_material(kind, small)
		var sector := key.get_slice("|", 0).split(",")
		var far_off := absi(int(sector[0])) > 0 or absi(int(sector[1])) > 0
		if small or not (kind == "matte" or kind == "gloss") or far_off:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if small:
			# measured to the middle of a 90 m cell, so add half its diagonal
			node.visibility_range_end = 190.0 if kind == "room" or kind == "card" else SignKit.CLUTTER_REACH + 58.0
		add_child(node)
	_parts.clear()

# ------------------------------------------------------------------ building archetypes

## A street-fronting mid-rise: shopfronts below, one of the five archetypes above.
## crown: [form, front, width, depth, offset, top], what stands on the street wall.
func _midrise(rect: Rect2, height: float, faces: Array[Vector3], blanks: Dictionary, kind: int, crown := []) -> void:
	_enter(rect.get_center().x, rect.get_center().y)
	var core_lo := Vector3(rect.position.x, WALK, rect.position.y)
	var core_hi := Vector3(rect.end.x, 4.2, rect.end.y)
	for n in faces:
		if n.x < 0:
			core_lo.x += SHOP_DEPTH
		elif n.x > 0:
			core_hi.x -= SHOP_DEPTH
		elif n.z < 0:
			core_lo.z += SHOP_DEPTH
		else:
			core_hi.z -= SHOP_DEPTH
	_box("concrete_dark", core_lo, core_hi)
	_solid(Vector3(rect.position.x, WALK, rect.position.y), Vector3(rect.end.x, 4.2, rect.end.y))
	_solid(Vector3(rect.position.x, 4.2, rect.position.y), Vector3(rect.end.x, height, rect.end.y))
	for n in faces:
		var fw := rect.size.y if n.x != 0.0 else rect.size.x
		var f := _face_of(rect, n)
		var bl: Array[float] = []
		if blanks.has(n):
			for world: Vector3 in blanks[n]:
				bl.append((world - f.origin).dot(f.basis.x))
		shops.front(f, fw, zone, bl)
		if fw > 8.0 and rng.randf() < 0.8:
			var word := _blade_name()
			signs.blade(_at(f, (fw * 0.5 - 2.2) * (1.0 if rng.randf() < 0.5 else -1.0), 5.0 + word.length() * 0.3, 0.6), word, _neon(), 0.55)
	_arch(kit, kind, rect, 4.2, height, faces, true)
	if zone == "Chrome Heights":
		for n in faces:
			_gilt(_face_of(rect, n), rect.size.y if n.x != 0.0 else rect.size.x)
	if crown.is_empty():
		return
	var at := Vector3(rect.get_center().x, 0, rect.get_center().y) + (crown[4] as Vector3)
	massing.raise(crown[0], at, crown[1], crown[2], crown[3], height, crown[5])
	_solid(at + Vector3(-6, height, -6), at + Vector3(6, float(crown[5]) * 0.9, 6))

## Chrome Heights' rule at street level: brass blades over the shop fronts, each lit from its foot.
func _gilt(f: Transform3D, width: float) -> void:
	var n := maxi(2, int(width / 4.2))
	for i in n + 1:
		var u := -width * 0.5 + 0.3 + i * (width - 0.6) / n
		_p(f, u, 8.0, 0.55, 0.22, 7.6, 1.1, Color("b8862e"), "gloss")
		_g(f, u, 4.35, 0.9, 0.3, 0.14, 0.5, Color("ffc86a"), 2.0)
		_wash(f, u, 8.0, 0.62, 3.2, 7.6, Color("ffc86a"), 0.3)
	_p(f, 0, 11.9, 0.6, width, 0.22, 1.2, Color("b8862e"), "gloss")

## The Heights' mark over its west street: a gold ring hung on cables between the towers.
## The lane behind the Heights terraces, against the city limit: shop fronts, a wet road, kerb, lane marks and lamps.
## It takes no dice from the streets laid before it.
func _north_street() -> void:
	var dice := rng.state
	var x := 73.0
	for spec: Array in [[21.0, 13.0, 2], [20.0, 17.0, 0], [23.0, 11.0, 2], [21.0, 15.0, 0]]:
		_midrise(Rect2(x, -175.0, float(spec[0]) - 0.6, 7.4), spec[1], [Vector3(0, 0, 1)] as Array[Vector3], {}, spec[2])
		x += float(spec[0])
	_flat("asphalt_wet", 72.0, -165.4, 160.0, -160.0, WALK + 0.004)
	_box("t:stone:8a8478", Vector3(72, WALK - 0.02, -165.62), Vector3(160, WALK + 0.05, -165.4))
	_flat("c:aab4bd", 72.0, -160.35, 160.0, -160.22, WALK + 0.008)
	var u := 74.0
	while u < 158.0:
		_flat("c:c59a1c", u, -162.76, u + 2.2, -162.62, WALK + 0.008)
		u += 4.0
	for i in 5:
		_lamp(Vector3(80.0 + i * 18.0, WALK, -166.6), Vector3(0, 0, 1), i * 3 + 1)
	for lx: float in [98.0, 134.0]:
		_light(Vector3(lx, 5.4, -163.0), Color(1.0, 0.86, 0.62), 24.0, 3.2)
	rng.state = dice

func _gold_ring() -> void:
	_enter(60.0, -38.0)
	var c := Vector3(60.0, 13.5, -38.0)
	var spin := _spinner(c, 0.0, func() -> void:
		for spec: Array in [[5.6, 0.34, "b:ffc24a:1.5"], [4.3, 0.16, "b:fff0d0:1.2"]]:
			var ring := PackedVector3Array()
			for i in 40:
				ring.append(Vector3(cos(TAU * i / 40.0), sin(TAU * i / 40.0), 0) * float(spec[0]))
			_tube(ring, spec[1], spec[2], true)
		# the name on a bar across the middle, readable from both ways
		kit.add_box("l:120c08", Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3(8.6, 2.4, 0.3))
		var keep := signs.kit
		signs.kit = kit
		signs.text(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.2)), "VOSS", 1.7, "b:ffe8b0:1.8", 7.6, SignKit.FONT_BIG)
		signs.text(Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.2)), "VOSS", 1.7, "b:ffe8b0:1.8", 7.6, SignKit.FONT_BIG)
		signs.kit = keep)
	spin.set_meta("spin", 0.0)
	for s: float in [-1.0, 1.0]:
		_beam(c + Vector3(s * 4.0, 4.0, 0), Vector3(60.0 + s * 12.0, 24.0, -38.0), 0.06, "l:8a7a50")

func _face_of(r: Rect2, n: Vector3) -> Transform3D:
	var mid := r.get_center()
	return _face(mid.x + n.x * r.size.x * 0.5, mid.y + n.z * r.size.y * 0.5, n)

## Archetype mass and geometry from y0 to y1. fine = the near level of detail.
func _arch(k: Kit, kind: int, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	match kind:
		BALCONY:
			_balcony_block(k, rect, y0, y1, faces, fine)
		DECO:
			_deco_tower(k, rect, y0, y1, faces, fine)
		DIAGRID:
			_diagrid_tower(k, rect, y0, y1, faces, fine)
		BRICK:
			_brick_block(k, rect, y0, y1, faces, fine)
		BRUTAL:
			facades.brutal(k, rect, y0, y1, faces, fine)
			return
		SHOPHOUSE:
			facades.shophouse(k, rect, y0, y1, faces, fine)
			return
		REFINERY:
			facades.refinery(k, rect, y0, y1, faces, fine)
			return
		ROUND:
			facades.round_tower(k, rect, y0, y1, faces, fine, zone == "Chrome Heights")
			return
		_:
			_capsule_stack(k, rect, y0, y1, faces, fine)
	_dress(k, rect, y0, y1, faces, fine, kind)

func _core(k: Kit, mat: String, r: Rect2, y0: float, y1: float) -> void:
	var centre := Vector3(r.get_center().x, (y0 + y1) * 0.5, r.get_center().y)
	if mat == "brick":
		mat = "t:%s" % {"The Cut": "darkbrick:a8a292", "Neon Row": "brick:b85c42", "Razorback Yard": "brick:a84c2a"}.get(zone, "darkbrick:9a98aa")
		k.add_box(mat, Transform3D(Basis.IDENTITY, centre), Vector3(r.size.x, y1 - y0, r.size.y), 0.15)
		return
	var a := mat.split(":")
	var tint := Color(a[1]) if a[0] == "c" else SignKit.wall(a[1], Color(a[2]))
	_part("matte", Transform3D(Basis.from_scale(Vector3(r.size.x, y1 - y0, r.size.y)), centre), tint)

## Lit state of the bays of one floor: a whole floor in use, a flat or two, or dark.
func _floor_lights(bays: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(bays)
	var roll := rng.randf()
	if roll < 0.14:
		for i in bays:
			out[i] = 1 if rng.randf() < 0.85 else 0
	elif roll < 0.5:
		var at := rng.randi() % bays
		for i in rng.randi_range(1, 2):
			out[mini(bays - 1, at + i)] = 1
	return out

func _roof_gear(r: Rect2, y: float, tank: bool) -> void:
	var c := Vector3(r.get_center().x, y, r.get_center().y)
	var flat := _face(c.x, c.z, Vector3(0, 0, 1))
	for s: float in [-1.0, 1.0]:
		_p(flat, 0, y + 0.35, s * (r.size.y * 0.5 - 0.15), r.size.x, 0.7, 0.3, Color("23252e"))
		_p(flat, s * (r.size.x * 0.5 - 0.15), y + 0.35, 0, 0.3, 0.7, r.size.y - 0.6, Color("23252e"))
	for i in 4:
		var at := c + Vector3(rng.randf_range(-0.32, 0.32) * r.size.x, 0, rng.randf_range(-0.32, 0.32) * r.size.y)
		_p(flat, at.x - c.x, y + 0.6, at.z - c.z, 2.4, 1.2, 1.8, Color("3a3f48"))
		_can(at + Vector3(0, 1.2, 0), 0.6, 0.18, Color("15171c"))
	if tank:
		var t := c + Vector3(-r.size.x * 0.22, 0, r.size.y * 0.2)
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_strut(t + Vector3(s.x * 1.4, 0, s.y * 1.4), t + Vector3(s.x * 1.2, 3.0, s.y * 1.2), 0.2, Color("2a2d35"))
		_can(t + Vector3(0, 3.0, 0), 2.0, 3.2, Color("5a3220"))
		for h: float in [3.4, 4.6, 5.8]:
			_can(t + Vector3(0, h, 0), 2.06, 0.12, Color("1c1e24"))
	var ant := c + Vector3(r.size.x * 0.28, 0, -r.size.y * 0.24)
	var mast := rng.randf_range(4.0, 10.0)
	_strut(ant, ant + Vector3(0, mast, 0), 0.14, Color("3a3f48"))
	for i in 3:
		_strut(ant + Vector3(-0.8 + i * 0.2, mast * (0.45 + i * 0.2), 0), ant + Vector3(0.8 - i * 0.2, mast * (0.45 + i * 0.2), 0), 0.07, Color("3a3f48"))
	var red := Color("ff3040").srgb_to_linear() * 5.0
	red.a = 1.0
	_part("glow", Transform3D(Basis.from_scale(Vector3(0.3, 0.3, 0.3)), ant + Vector3(0, mast, 0)), red)

## (a) Slab block: balconies with rails, party walls, AC units, washing.
func _balcony_block(k: Kit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var core := rect.grow(-0.9)
	var skin := SignKit.wall("damaged" if zone != "Chrome Heights" else "marble", Color(_zone_pick("stone")))
	_core(k, "t:%s:%s" % ["damaged", skin.to_html(false)], core, y0, y1)
	var floor_h := 3.2 if fine else 4.2
	for n in faces:
		var f := _face_of(core, n)
		var width := core.size.y if n.x != 0.0 else core.size.x
		var bays := maxi(2, roundi(width / (4.4 if fine else 5.5)))
		var bw := width / bays
		var floors := int((y1 - y0) / floor_h)
		for i in floors:
			var y := y0 + i * floor_h
			var lit := _floor_lights(bays)
			_p(f, 0, y + 0.1, 0.55, width, 0.2, 1.1, skin.lightened(0.1))
			if fine and rng.randf() < 0.5:
				_drip(f, rng.randf_range(-0.4, 0.4) * width, y, rng.randf_range(1.0, 3.0), 1.8, 1.12)
			_p(f, 0, y + 1.15, 1.07, width, 0.09, 0.07, Color("8a93a6"))
			_p(f, 0, y + 0.62, 1.06, width, 0.55, 0.04, Color("252a36"), "gloss")
			for b in bays:
				var u := -width * 0.5 + (b + 0.5) * bw
				var door := Color("10141e")
				_win(f, u - bw * 0.14, y + 1.45, 0.04, bw * 0.55, 2.4, _lamp_tint(), rng.randf_range(0.6, 0.95) if lit[b] == 1 else 0.0)
				_p(f, u - bw * 0.14, y + 2.72, 0.09, bw * 0.6, 0.14, 0.18, Color("5a5560"))
				if not fine:
					continue
				var roll := rng.randf()
				if roll < 0.3:
					street.put("aircon", _at(f, u + bw * 0.29, y + 0.2, 0.62))
					_drip(f, u + bw * 0.29, y, 0.5, 2.0, 1.12)
				elif roll < 0.45:
					_p(f, u + bw * 0.1, y + 2.55, 0.9, bw * 0.7, 0.03, 0.03, Color("101216"))
					for c in 4:
						var h := rng.randf_range(0.5, 1.0)
						_p(f, u + bw * 0.1 - bw * 0.28 + c * bw * 0.18, y + 2.53 - h * 0.5, 0.9, bw * 0.13, h, 0.04, Color(["9a2a4a", "2a6a8a", "a8842a", "c8ccd4", "2a7a5a"][rng.randi() % 5]))
			for b in bays + 1:
				var u := -width * 0.5 + b * bw
				_p(f, clampf(u, -width * 0.5 + 0.1, width * 0.5 - 0.1), y + floor_h * 0.5, 0.55, 0.16, floor_h, 1.1, skin.darkened(0.12))
				if fine and b < bays:
					for post in 3:
						_p(f, u + (post + 1) * bw * 0.25, y + 0.68, 1.07, 0.05, 0.95, 0.05, Color("8a93a6"))
	_roof_gear(core, y1, true)

## (b) Art deco setbacks: stone piers, slot windows, lit crown.
func _deco_tower(k: Kit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var stone := SignKit.wall("marble" if zone == "Chrome Heights" else "stone", Color(_zone_pick("stone")))
	var gold := Color("ffc24a") if zone == "Chrome Heights" else Color(_zone_pick("accent"))
	var h := y1 - y0
	var tiers: Array = [[rect.grow(-0.6), y0, y0 + h * 0.62], [rect.grow(-2.6), y0 + h * 0.62, y0 + h * 0.86], [rect.grow(-4.6), y0 + h * 0.86, y1]]
	for t: Array in tiers:
		var r: Rect2 = t[0]
		var a: float = t[1]
		var b: float = t[2]
		_core(k, "t:marble:" + stone.darkened(0.25).to_html(false), r, a, b)
		for n in faces:
			var f := _face_of(r, n)
			var width := r.size.y if n.x != 0.0 else r.size.x
			var bays := maxi(2, roundi(width / (2.8 if fine else 3.6)))
			var bw := width / bays
			for i in bays + 1:
				var u := clampf(-width * 0.5 + i * bw, -width * 0.5 + 0.3, width * 0.5 - 0.3)
				_p(f, u, (a + b) * 0.5 + 0.6, 0.28, 0.55, b - a + 1.2, 0.56, stone)
				_p(f, u, b + 1.6, 0.28, 0.28, 0.9, 0.34, stone)
				if zone == "Chrome Heights":
					_p(f, u, (a + b) * 0.5 + 0.6, 0.6, 0.12, b - a + 1.2, 0.1, Color("c8963c"), "gloss")
			var y := a + 0.4
			if zone == "Chrome Heights":
				# glass runs up between the fins, four storeys at a time
				while y < b - 4.0:
					var run := minf(15.2, b - y - 0.6)
					var from := rng.randi() % bays
					for i in bays:
						var u := -width * 0.5 + (i + 0.5) * bw
						var on := posmod(i - from, bays) < bays / 5
						for v in int(run / 3.8):
							_win(f, u, y + 1.9 + v * 3.8, 0.035, bw - 0.95, 3.7, _lamp_tint(), 0.8 if on or rng.randf() < 0.05 else 0.0)
						_p(f, u, y + run + 0.3, 0.2, bw - 0.5, 0.7, 0.36, stone.lightened(0.1))
						_p(f, u, y + run + 0.3, 0.4, bw * 0.4, 0.45, 0.06, Color("a87c34"), "gloss")
					y += run + 0.8
				y = b
			while y < b - 2.6:
				var lit := _floor_lights(bays)
				var floor_tint := _lamp_tint()
				for i in bays:
					var u := -width * 0.5 + (i + 0.5) * bw
					_win(f, u, y + 2.25, 0.035, bw - 0.85, 2.3, floor_tint, 0.75 if lit[i] == 1 else 0.0)
					_p(f, u, y + 0.55, 0.11, bw - 0.6, 1.0, 0.16, stone.darkened(0.05))
					_p(f, u, y + 0.55, 0.22, bw - 1.1, 0.55, 0.08, Color("7a6030"), "gloss")
					_p(f, u, y + 3.5, 0.18, bw - 0.6, 0.18, 0.32, stone.lightened(0.1))
					if rng.randf() < 0.12:
						_drip(f, u, y, bw * 0.6, 1.6, 0.21)
				y += 4.0
			_p(f, 0, b + 0.3, 0.2, width + 0.3, 0.7, 0.5, stone.lightened(0.08))
			_g(f, 0, b + 0.72, 0.46, width, 0.12, 0.06, gold, 1.6)
			if b >= y1 - 0.1:
				for i in bays:
					_g(f, -width * 0.5 + (i + 0.5) * bw, b - 3.2, 0.12, 0.3, 4.6, 0.08, gold, 2.4)
	var top: Rect2 = tiers[2][0]
	var c := Vector3(top.get_center().x, y1, top.get_center().y)
	_can(c, minf(top.size.x, top.size.y) * 0.22, 3.0, stone)
	_strut(c + Vector3(0, 3, 0), c + Vector3(0, 13, 0), 0.4, Color("c8a050"), "gloss")

## (c) Glass prism held in an exposed diagrid.
func _diagrid_tower(k: Kit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var core := rect.grow(-0.8)
	_core(k, "c:0c1826", core, y0, y1)
	var accent := Color(_zone_pick("accent"))
	var steel := Color("c8963c") if zone == "Chrome Heights" else Color("8fa0bc")
	var mod_h := 10.5 if fine else 14.0
	var floor_h := 3.5
	for n in faces:
		var f := _face_of(core, n)
		var width := core.size.y if n.x != 0.0 else core.size.x
		var bays := maxi(2, roundi(width / (8.0 if fine else 10.0)))
		var bw := width / bays
		var panes := maxi(3, roundi(width / 3.4))
		var y := y0 + 0.2
		var pw := width / panes
		while y < y1 - floor_h:
			_p(f, 0, y, 0.12, width, 0.22, 0.24, Color("2a3448"))
			var lit := _floor_lights(panes)
			var cool := _lamp_tint()
			for i in panes:
				_win(f, -width * 0.5 + (i + 0.5) * pw, y + 1.75, 0.05, pw - 0.1, 3.05, cool, 0.55 if lit[i] == 1 else 0.0)
			y += floor_h
		var base := y0
		while base < y1 - 2.0:
			var top := minf(y1, base + mod_h)
			for b in bays:
				var u0 := -width * 0.5 + b * bw
				var um := u0 + bw * 0.5
				_strut(f * Vector3(u0, base, 0.5), f * Vector3(um, top, 0.5), 0.36, steel, "gloss")
				_strut(f * Vector3(um, top, 0.5), f * Vector3(u0 + bw, base, 0.5), 0.36, steel, "gloss")
				_g(f, um, top, 0.55, 0.55, 0.55, 0.3, accent, 2.2)
			_p(f, 0, base, 0.42, width, 0.3, 0.3, steel, "gloss")
			base += mod_h
		for s: float in [-1.0, 1.0]:
			_g(f, s * (width * 0.5 - 0.1), (y0 + y1) * 0.5, 0.55, 0.16, y1 - y0, 0.1, accent, 1.4)
	_roof_gear(core, y1, false)

## (d) Industrial brick: punched windows, fire escapes, tanks and a painted ghost advert.
func _brick_block(k: Kit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var core := rect.grow(-0.5)
	_core(k, "brick", core, y0, y1)
	var iron := Color("1a1c22")
	var stone := SignKit.wall("stone", Color("8a7a6a"))
	var floor_h := 3.6
	var face_i := 0
	for n in faces:
		var f := _face_of(core, n)
		var width := core.size.y if n.x != 0.0 else core.size.x
		var bays := maxi(2, roundi(width / (3.6 if fine else 4.6)))
		var bw := width / bays
		var floors := int((y1 - y0 - 1.0) / floor_h)
		var escape := rng.randi() % maxi(1, bays - 1)
		# one blind stretch of wall carries the old painted advert
		var ghost := face_i == 0 and width > 16.0
		var gfrom := int(bays * 0.55)
		for i in floors:
			var y := y0 + i * floor_h + 0.9
			var lit := _floor_lights(bays)
			for b in bays:
				if ghost and b >= gfrom and i >= floors / 3:
					continue
				var u := -width * 0.5 + (b + 0.5) * bw
				var warm := _lamp_tint()
				var awake := lit[b] == 1 or (fine and posmod(hash(Vector3i(i, b, face_i + int(rect.position.x))), 4) == 0)
				_bay(f, u, y + 1.15, bw * 0.55, 2.05, warm, 0.75 if awake else 0.0, stone, 0.3)
				if fine and i < 2 and b % 2 == 0:
					_wash(f, u + bw * 0.5, y0 + 2.6 + i * floor_h, 0.34, bw * 1.5, 5.0, Color("ffb878"), 0.3 if i == 0 else 0.16)
			if fine and i > 0:
				var u := -width * 0.5 + (escape + 1) * bw
				_p(f, u, y - 0.16, 0.65, bw * 1.8, 0.1, 1.3, iron)
				_p(f, u, y + 0.82, 1.28, bw * 1.8, 0.06, 0.06, iron)
				for post in 8:
					_p(f, u - bw * 0.9 + post * bw * 1.8 / 7.0, y + 0.35, 1.28, 0.04, 0.95, 0.04, iron)
				var dir := 1.0 if i % 2 == 0 else -1.0
				_strut(f * Vector3(u - dir * bw * 0.6, y - floor_h - 0.1, 0.95), f * Vector3(u + dir * bw * 0.6, y - 0.2, 0.95), 0.12, iron)
				_strut(f * Vector3(u - dir * bw * 0.6, y - floor_h + 0.85, 1.2), f * Vector3(u + dir * bw * 0.6, y + 0.75, 1.2), 0.05, iron)
		for i in range(1, floors if fine else 0, 2):
			_p(f, 0, y0 + i * floor_h + 0.55, 0.16, width + 0.2, 0.12, 0.34, stone.darkened(0.2))
		_p(f, 0, y1 - 0.4, 0.22, width + 0.4, 0.55, 0.45, stone.darkened(0.3))
		_p(f, 0, y1 + 0.05, 0.3, width + 0.55, 0.22, 0.6, stone.darkened(0.15))
		if ghost:
			var gu := -width * 0.5 + (gfrom + (bays - gfrom) * 0.5) * bw
			var gw := (bays - gfrom) * bw - 0.6
			var gv := y0 + (floors / 3) * floor_h + (y1 - y0 - (floors / 3) * floor_h) * 0.5
			var lines: PackedStringArray = [["BLUEBONNET", "FLOUR CO.", "EST. 2031"], ["LONE STAR", "ROBOT FEED", "5\u00a2 A SCOOP"], ["DR. TUMBLEWEED'S", "CHROME TONIC", "CURES MOST"]][rng.randi() % 3]
			var keep := signs.kit
			signs.kit = k
			_p(f, gu, gv, 0.03, gw, 8.6, 0.04, Color("3a2a26"))
			for l in 3:
				signs.text(_at(f, gu, gv + 2.6 - l * 2.5, 0.08), lines[l], 1.7 if l < 2 else 0.9, "c:8d7c66", gw - 0.8, SignKit.FONT_BIG)
			signs.kit = keep
		for i in int(width / 4.0):
			_drip(f, rng.randf_range(-0.46, 0.46) * width, y1 - 0.7, rng.randf_range(0.6, 2.2), rng.randf_range(2.0, 6.0), 0.06, true)
		face_i += 1
	_roof_gear(core, y1, true)

## (e) Capsules and containers hung off a service spine.
func _capsule_stack(k: Kit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var core := rect.grow(-2.2)
	_core(k, "c:15171f", core, y0, y1)
	var tin := SignKit.wall_code("iron")
	var paints: Array[Color] = [Color("7a3a18"), Color("1c4a6a"), Color("8a8e96"), Color("5a1830"), Color("2a5a48"), Color("9a7a20")]
	var floor_h := 3.1 if fine else 4.0
	for n in faces:
		var f := _face_of(core, n)
		var width := (core.size.y if n.x != 0.0 else core.size.x) + 2.4
		var cols := maxi(2, roundi(width / (5.2 if fine else 6.4)))
		var cw := width / cols
		var floors := int((y1 - y0) / floor_h)
		for i in floors:
			var y := y0 + i * floor_h
			var lit := _floor_lights(cols)
			for c in cols:
				if rng.randf() < 0.14:
					continue
				var u := -width * 0.5 + (c + 0.5) * cw + rng.randf_range(-0.25, 0.25)
				var out := rng.randf_range(1.2, 2.3)
				var paint := Color(paints[rng.randi() % paints.size()].darkened(0.1), tin)
				_p(f, u, y + floor_h * 0.5, out * 0.5, cw - 0.4, floor_h - 0.35, out, paint)
				for s: float in [-1.0, 1.0]:
					_p(f, u, y + floor_h * 0.5 + s * (floor_h * 0.5 - 0.24), out + 0.04, cw - 0.35, 0.14, 0.12, paint.lightened(0.25))
				_win(f, u - cw * 0.14, y + floor_h * 0.52, out + 0.05, cw * 0.46, floor_h * 0.45, _lamp_tint(), 0.8 if lit[c] == 1 else 0.0)
				_p(f, u - cw * 0.14, y + floor_h * 0.78, out + 0.18, cw * 0.52, 0.09, 0.3, paint.lightened(0.15))
				if rng.randf() < 0.3:
					_drip(f, u + cw * 0.15, y + floor_h - 0.3, cw * 0.4, floor_h * 0.8, out + 0.08, true)
				if fine:
					for r in 4:
						_p(f, u + cw * 0.18 + r * 0.22, y + floor_h * 0.5, out + 0.03, 0.08, floor_h - 0.6, 0.05, paint.darkened(0.3))
			if i % 3 == 0:
				_p(f, 0, y + 0.05, 1.3, width + 0.4, 0.14, 2.6, Color("20232c"))
				_p(f, 0, y + 1.0, 2.55, width + 0.4, 0.07, 0.07, Color("8a93a6"))
				_g(f, 0, y - 0.05, 2.5, width, 0.06, 0.08, Color(_zone_pick("accent")), 1.3)
		for c in 4:
			var u := -width * 0.5 + rng.randf_range(0.5, width - 0.5)
			var prev := f * Vector3(u, y1, 2.45)
			for i in 6:
				var y := lerpf(y1, y0, (i + 1) / 6.0)
				var next := f * Vector3(u + rng.randf_range(-0.6, 0.6), y, 2.45 + rng.randf_range(-0.15, 0.15))
				_strut(prev, next, 0.1, Color("0c0d12"))
				prev = next
	_roof_gear(core, y1, false)

# ------------------------------------------------------------------ street level kit

## Furniture on the strips either side of the 3 m skating lane of every sidewalk.
func _sidewalk_kit() -> void:
	var slot := 0
	_small = true
	for ns: bool in [true, false]:
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				var inner := side * signf(c) < 0.0
				var along := -158.0
				while along < 158.0:
					# the stretch broken by the Cut packs tighter to keep its count
					along += 1.55 if not ns and along < -60.0 else (1.85 if not ns and along < 48.0 else 2.2)
					slot += 1
					# curb strip 0.2..1.2 m from the kerb, back strip against the block edge
					var back := slot % 2 == 0
					var off := 11.55 if back else 7.75
					var p := Vector3(c + side * off, WALK, along) if ns else Vector3(along, WALK, c + side * off)
					if absf(absf(along) - 60.0) < 12.6 or is_cut(p.x, p.z) or (not ns and along < -104.0 and along > -143.0):
						continue
					if inner and absf(along) > 28.0 and absf(along) < 47.5:
						continue # loop kickers and their run-ups
					if not inner and back and absf(along) < 48.0:
						var on_pylon := false
						for q: float in [-44.0, -20.0, 4.0, 28.0]:
							if absf(along - q) < 2.2:
								on_pylon = true
						if on_pylon:
							continue
					var near := absf(along) < 9.0
					for t: Array in TAGS:
						if p.distance_to(t[0]) < 3.6:
							near = true
					var lamp := -153.0
					while lamp <= 155.0:
						if not back and absf(along - lamp) < 1.75:
							near = true
						lamp += 22.0
					for spot in CLUTTER:
						if not back and absf(along - spot) < 2.1:
							near = true
					if not back and _under_cable(p.x, p.z - 7.4, 5.0):
						near = true # the lamp moved out of the cable's way stands here
					for spot in STREET_LIFE:
						if back and absf(along - spot) < 2.6:
							near = true
					for spot in CIVIC_TREES:
						if not back and inner and absf(along - spot) < 2.0:
							near = true
					if near:
						continue
					var toward := Vector3(-side, 0, 0) if ns else Vector3(0, 0, -side)
					var face_in := toward if back else -toward
					var f := Transform3D(Basis(Vector3.UP.cross(face_in), Vector3.UP, face_in), p)
					# riders pour in and out of the parks here: nothing solid on the line, the kerb strip carries the dressing
					var behind := p - f.basis.z * 1.5
					if back and not owns_ground(behind.x, behind.z):
						continue
					var open_kerb := false
					for spot in KERB_CLEAR:
						open_kerb = open_kerb or (not back and Vector2(p.x - spot.x, p.z - spot.z).length() < KERB_GAP)
					if open_kerb:
						continue
					_enter(p.x, p.z)
					_street_item(f, p, slot / 2, back)
					_prop_count += 1
					var edge := "%s %d %d %d" % ["x" if ns else "z", int(c), int(side), 0 if along < -60.0 else (1 if along < 60.0 else 2)]
					_edge_props[edge] = int(_edge_props.get(edge, 0)) + 1
				# painted kerb, in runs
				var z := -150.0
				var run := 0
				while z < 150.0:
					if absf(absf(z) - 60.0) > 14.0 and not is_cut(z, c + side * 7.3) and run % 3 != 2:
						var col: String = "g:b8901c:0.55" if run % 3 == 0 else "g:a82a34:0.55"
						if not ns and z < -104.0 and z > -143.0:
							col = "c:1a1c22"
						for d in 3:
							_paint(col, ns, c + side * 7.3, z + d * 2.0, z + d * 2.0 + 1.4, -0.07, 0.07, WALK + 0.004)
					run += 1
					z += 9.0
	_block_dressing()
	_small = false

## What stands on each district's pavement, back strip against the block and strip along the kerb, taken in turn.
const FURNITURE: Dictionary = {
	"Diamond Plaza": [["tree", "bench", "vending", "planter", "tree", "news", "boxes"], ["tree", "racks", "bike", "bollards", "tree", "hydrant"]],
	"Neon Row": [["vending", "stools", "cart", "junk", "planter", "news", "crates", "scaffold", "lpg"], ["bike", "chalk", "tree", "racks", "crates", "bollards", "wetfloor", "junk"]],
	"The Cut": [["boxes", "drums", "junk", "army", "vending", "pipes", "generator", "scaffold"], ["bollards", "barrier", "drums", "tree", "hydrant", "bike", "crates"]],
	"Razorback Yard": [["drums", "tyres", "junk", "army", "generator", "handtruck", "vending", "lpg", "scaffold"], ["barrier", "tyres", "bike", "crates", "drums", "block", "racks"]],
	"Chrome Heights": [["tree", "bench", "planter", "tree", "planter"], ["bollards", "tree", "bollards", "bollards", "tree"]], # no tubs on the kerb: a rider hopping up from the road meets their long side flat
	"rim": [["bench", "planter", "boxes", "stools", "vending", "planter", "pipes", "cart", "bench", "crates", "news", "generator"], []],
	"dock": [["army", "drums", "pipes", "crates", "handtruck", "junk", "tyres", "generator", "lpg", "boxes"], []],
}
## Where riders come up off the road: nothing solid on the kerb strip within KERB_GAP.
const KERB_CLEAR: Array[Vector3] = [Vector3(108.3, 0.4, -52.7),
	# the Cut's promenade crosses both roads here
	Vector3(-104.4, 0.4, 52.3), Vector3(-107.6, 0.4, 52.3), Vector3(-104.4, 0.4, 67.7), Vector3(-107.6, 0.4, 67.7),
	Vector3(-104.4, 0.4, -52.3), Vector3(-107.6, 0.4, -52.3), Vector3(-104.4, 0.4, -67.7), Vector3(-107.6, 0.4, -67.7)]
const KERB_GAP := 2.6
var _strip := "" ## set while dressing a strip that has a list of its own

func _street_item(f: Transform3D, p: Vector3, turn: int, back: bool) -> void:
	# whatever stands in one spot collides as one block, closed to the block line behind it: a slot between two
	# crates, or between a trunk and a park wall, holds a rider fast
	var from := kit.box_count()
	var open_ := _furnish(f, p, turn, back)
	if open_ or kit.box_count() == from:
		return
	var box := kit.take_boxes(from, f)
	if back:
		var front := box.end.z
		box.position.z = minf(box.position.z, -0.64 if _strip != "" else -0.5)
		box.end.z = front
		if _strip != "" and box.size.z > 0.3:
			_lean_ends(f, box)
	kit.add_collider_box(f * Transform3D(Basis.IDENTITY, box.get_center()), box.size)

## The ends of a block standing against a wall lean back to it at 45 degrees: a rider sliding along that wall is turned
## out past the block instead of stopped by it. With a material the slope is there to see as well.
func _lean_ends(f: Transform3D, box: AABB, mat := "") -> void:
	var depth := box.size.z
	for s: float in [-1.0, 1.0]:
		var end := box.end.x if s > 0.0 else box.position.x
		var out := Vector3(s, 0, 1).normalized()
		var mid := Vector3(end + s * depth * 0.5, box.get_center().y, box.position.z + depth * 0.5) - out * 0.15
		var at := f * Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), mid)
		var size := Vector3(depth * sqrt(2.0), box.size.y, 0.3)
		kit.add_collider_box(at, size)
		if mat != "":
			kit.add_box(mat, at, size, 0.04)

## Returns true for things you can ride between.
func _furnish(f: Transform3D, p: Vector3, turn: int, back: bool) -> bool:
	var list: Array = FURNITURE[_strip if _strip != "" else zone][0 if back else 1]
	var what: String = list[turn % list.size()]
	if what in ["tree", "scaffold", "news"] and _under_cable(p.x, p.z):
		what = "bollards"
	match what:
		"tree":
			# a metre clear of whatever stands on the block line, so a rider hugging that wall slips behind the trunk
			_street_tree(p + f.basis.z * (0.7 if back else 0.0))
		"boxes":
			_drop("utility_b", f, -0.5, 0)
			_drop("utility_a", f, 0.4, 0)
		"vending":
			_vending(f)
		"news":
			_newsstand(f)
		"junk":
			_junk(p, f.basis.z)
			kit.add_collider_box(_at(f, 0.1, 0.3, 0), Vector3(2.0, 0.6, 0.6))
		"crates":
			_drop("crate_wood", f, -0.45, 0, PI * 0.5)
			_drop("crate_plastic", f, 0.5, 0, 0.2)
			street.put("crate_plastic", _at(f, 0.52, 0.25, 0) * Transform3D(Basis(Vector3.UP, -0.15), Vector3.ZERO))
			street.put("carton", _at(f, -0.45, 0.46, 0))
		"army":
			_drop("crate_army", f, -0.45, 0, 0.1)
			street.put("crate_army", _at(f, -0.4, 0.3, 0) * Transform3D(Basis(Vector3.UP, -0.12), Vector3.ZERO))
			_drop("rack", f, 0.75, 0, 0.0)
			street.put("carton", _at(f, 0.6, 0.55, 0))
			street.put("boombox", _at(f, 0.75, 1.02, 0))
		"bench":
			_slat_bench(f)
		"cart":
			_drop("cart", f, 0, 0)
			_p(f, 0, 2.3, 0.1, 2.3, 0.06, 1.3, Color("9a2a1c"))
			for u: float in [-1.05, 1.05]:
				_p(f, u, 1.15, -0.4, 0.05, 2.3, 0.05, Color("8a93a6"))
			_g(f, 0, 2.24, 0.0, 1.8, 0.03, 0.12, Color("ffd9a0"), 8.0)
			_glow(f, 0, 0.9, 3.2, 2.6, Color("ffb060"), 0.25)
		"stools":
			for u: float in [-0.6, 0.6]:
				_drop("stool", f, u, 0.1)
			_drop("barrel", f, 0, 0)
			_p(f, 0, 0.96, 0, 0.8, 0.05, 0.8, Color("6a3418"))
			_g(f, 0, 1.06, 0, 0.09, 0.14, 0.09, Color("ff8a40"), 8.0)
		"chalk":
			_drop("chalkboard", f, 0, 0, 0.0)
			signs.text(_at(f, 0, 0.95, 0.27) * Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3.ZERO), ["TODAY\nBRISKET", "NOODLES\n$4", "NO\nCOPS"][turn % 3], 0.34, "c:d8d8c8", 0.5)
		"wetfloor":
			_drop("wetfloor", f, 0, 0, 0.4)
			_drop("chair", f, 0.8, 0, 0.3)
		"drums":
			_drop("barrel", f, -0.35, 0)
			_drop("barrel_b", f, 0.32, 0.05, 1.0)
			if turn % 2 == 0:
				_drop("barrel_b", f, 0.95, -0.02, 2.2)
		"tyres":
			for i in 4:
				street.put("tyre", _at(f, -0.3 + (i % 2) * 0.05, 0.17 * i + 0.17, 0) * Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0, 0)))
			_shade(_at(f, -0.3, 0, 0), 1.0, 1.0)
			_drop("tyre", f, 0.5, 0.1, 0.5)
			kit.add_collider_box(_at(f, -0.3, 0.35, 0), Vector3(0.6, 0.7, 0.6))
		"lpg":
			for i in 3:
				_drop("lpg" if i != 1 else "propane", f, -0.5 + i * 0.5, (i % 2) * 0.08, i * 1.4)
		"generator":
			_drop("generator", f, 0, 0)
			_strut(f * Vector3(0.3, 0.4, 0), f * Vector3(0.9, 0.03, 0.25), 0.035, Color("0a0b10"))
			_drop("propane", f, -0.8, 0)
		"handtruck":
			_drop("handtruck", f, 0, 0, PI)
			_drop("carton", f, 0.6, 0.05, 0.3)
		"pipes":
			for i in 5:
				_part("cyl", Transform3D(f.basis * Basis(Vector3.BACK, PI * 0.5) * Basis.from_scale(Vector3(0.24, 2.4, 0.24)), f * Vector3(0, 0.13 + (i / 3) * 0.21, -0.25 + (i % 3) * 0.25 + (i / 3) * 0.12)), SignKit.wall("plate", Color(["4a8a78", "8a5a2a", "6a7a80"][i % 3])))
			_shade(f, 3.0, 1.3)
			kit.add_collider_box(_at(f, 0, 0.23, 0), Vector3(2.4, 0.46, 0.75))
		"block":
			_drop("barrier", f, 0, 0)
		"hydrant":
			_drop("hydrant", f, 0, 0)
		"scaffold":
			_scaffold(f, p)
		"planter":
			_tub(f)
		"racks":
			for i in 3:
				var tone := SignKit.wall("plate", Color(["12507a", "7a1844", "866010", "0f6a50"][(i + turn) % 4]).lightened(0.15))
				var u := -0.5 + i * 0.5
				_p(f, u, 0.62, 0, 0.42, 0.86, 0.38, tone)
				_p(f, u, 1.08, -0.02, 0.44, 0.08, 0.42, tone.darkened(0.3))
				_p(f, u, 0.84, 0.2, 0.32, 0.3, 0.02, Color(0.4, 0.42, 0.4), "glow")
				_p(f, u, 0.84, 0.212, 0.24, 0.05, 0.004, Color("101014"))
				for leg: float in [-0.15, 0.15]:
					_p(f, u + leg, 0.1, 0, 0.04, 0.2, 0.3, Color("14161c"))
			_shade(f, 2.0, 0.9)
			kit.add_collider_box(_at(f, 0, 0.55, 0), Vector3(1.5, 1.1, 0.42))
		"bike":
			_bike(p, f.basis.x)
		"bollards":
			for i in 3:
				var q := f * Vector3(-1.0 + i * 1.0, 0, 0)
				_can(q, 0.1, 0.8, Color("2a2e38"))
				_can(q + Vector3(0, 0.8, 0), 0.115, 0.05, Color("9aa0aa"))
				kit.add_cyl("g:%s:2.2" % CityShops.ZONES[zone].lamp, Transform3D(Basis.IDENTITY, q + Vector3(0, 0.66, 0)), 0.104, 0.104, 0.06, 10, false)
				_shade(Transform3D(f.basis, q), 0.6, 0.6)
				_solid(q - Vector3(0.1, 0, 0.1), q + Vector3(0.1, 0.8, 0.1))
			_glow(f, 0, 0, 4.0, 1.8, Color(CityShops.ZONES[zone].lamp as String), 0.16)
		"barrier":
			_barrier_prop(f)
	return what in ["bollards", "tree"]

## Newsstand with a lit counter, magazine racks and a pitched roof.
func _newsstand(f: Transform3D) -> void:
	var skin := SignKit.wall("plate", Color("2a4a5a"))
	_p(f, 0, 1.25, -0.2, 2.4, 2.5, 0.3, skin)
	_p(f, 0, 0.5, 0.15, 2.4, 1.0, 0.42, skin)
	_p(f, 0, 1.02, 0.2, 2.5, 0.05, 0.56, Color("8a5a34"))
	for s: float in [-1.17, 1.17]:
		_p(f, s, 1.75, 0.05, 0.06, 1.5, 0.42, skin.lightened(0.1))
	_p(f, 0, 1.78, -0.03, 2.25, 1.4, 0.03, Color(0.34, 0.24, 0.13), "glow")
	for i in 18:
		var tone := Color.from_hsv(rng.randf(), rng.randf_range(0.3, 0.7), rng.randf_range(0.35, 0.7))
		_p(f, -1.0 + (i % 6) * 0.4, 1.34 + (i / 6) * 0.42, 0.02, 0.27, 0.35, 0.02, tone)
		_p(f, -1.0 + (i % 6) * 0.4, 1.45 + (i / 6) * 0.42, 0.033, 0.21, 0.05, 0.004, Color("e8e8e0"))
	_part("matte", Transform3D(f.basis * Basis(Vector3.RIGHT, 0.16) * Basis.from_scale(Vector3(2.8, 0.07, 1.25)), f * Vector3(0, 2.6, 0.2)), SignKit.wall("iron", Color("6a7a80")))
	_g(f, 0, 2.46, 0.45, 2.3, 0.04, 0.08, Color("fff0d0"), 8.0)
	signs.text(_at(f, 0, 2.86, 0.55), ["NEWS $", "DALLAS DRIFT", "THE DAILY SPUR"][rng.randi() % 3], 0.24, _neon(), 2.2, SignKit.FONT_BIG)
	_shade(f, 3.2, 1.6)
	_glow(f, 0, 1.1, 3.4, 2.6, Color("ffe0b0"), 0.2)
	kit.add_collider_box(_at(f, 0, 1.25, 0), Vector3(2.4, 2.5, 0.7))

func _slat_bench(f: Transform3D) -> void:
	var wood := SignKit.wall("shutter", Color("a8683a"))
	for u: float in [-0.85, 0.85]:
		_p(f, u, 0.22, 0, 0.07, 0.44, 0.5, Color("23262e"))
		_p(f, u, 0.68, -0.28, 0.07, 0.62, 0.07, Color("23262e"))
		_p(f, u, 0.62, 0.0, 0.07, 0.05, 0.52, Color("23262e"))
	for i in 4:
		_p(f, 0, 0.45, -0.18 + i * 0.13, 2.1, 0.045, 0.11, wood)
	for i in 3:
		_p(f, 0, 0.62 + i * 0.13, -0.25, 2.1, 0.1, 0.035, wood)
	_shade(f, 2.7, 1.1)
	kit.add_collider_box(_at(f, 0, 0.25, 0), Vector3(2.1, 0.5, 0.55))

## Planted tub: stone in the Heights, timber elsewhere.
func _tub(f: Transform3D) -> void:
	if zone == "Chrome Heights" or zone == "Diamond Plaza":
		_p(f, 0, 0.3, 0, 1.9, 0.6, 0.62, SignKit.wall("marble", Color("34343e") if zone == "Chrome Heights" else Color("8a9ab0")))
		_g(f, 0, 0.05, 0, 2.0, 0.04, 0.7, Color(CityShops.ZONES[zone].lamp as String), 6.0)
	else:
		for u: float in [-0.65, 0.65]:
			street.put("planter", _at(f, u, 0, 0))
	for i in 7:
		_card(f * Vector3(-0.75 + i * 0.25, 0.78 + (i % 2) * 0.12, rng.randf_range(-0.08, 0.08)), rng.randf_range(0.6, 0.85), i * 0.9, Color(["6aa05a", "8aa050", "5a9068"][i % 3]))
	_shade(f, 2.9, 1.4)
	kit.add_collider_box(_at(f, 0, 0.3, 0), Vector3(1.9, 0.6, 0.6))

## Street tree: a leaning trunk that forks, a crown of leaf cards and a few warm lamps in it.
func _street_tree(p: Vector3) -> void:
	if not _line_clear(p): # a trunk at the end of a ledge is a post in the rider's face
		return
	tall.append(p)
	_p(Transform3D(Basis.IDENTITY, p), 0, 0.012, 0, 1.25, 0.03, 1.25, SignKit.wall("plate", Color("30343c")))
	_p(Transform3D(Basis.IDENTITY, p), 0, 0.022, 0, 0.8, 0.03, 0.8, Color("0c0a08"))
	_shade(Transform3D(Basis.IDENTITY, p), 2.8, 2.8, 0.4)
	var lean := Vector3(rng.randf_range(-0.22, 0.22), 0, rng.randf_range(-0.22, 0.22))
	var at := p
	for i in 4:
		var next := p + lean * (i + 1) * (0.6 if i % 2 == 0 else 0.9) + Vector3(0, (i + 1) * 0.72, 0)
		_taper(at, next, 0.105 - i * 0.013, 0.105 - (i + 1) * 0.013, 9)
		at = next
	var green := Color(["7aa860", "8aa858", "6a9a70"][rng.randi() % 3])
	var warm := _lin(Color("ffd8a0"), 3.0)
	for i in 5:
		var a := i * TAU / 5.0 + rng.randf() * 0.7
		var tip := at + Vector3(cos(a) * rng.randf_range(0.7, 1.05), rng.randf_range(0.35, 0.95), sin(a) * rng.randf_range(0.7, 1.05))
		_taper(at - Vector3(0, 0.35, 0), tip, 0.045, 0.015, 6)
		for k in 2:
			_card(tip + Vector3(rng.randf_range(-0.3, 0.3), k * 0.3 - 0.1, rng.randf_range(-0.3, 0.3)), rng.randf_range(1.3, 1.7), a + k, green.darkened(rng.randf_range(0.0, 0.3)))
		_part("glow", Transform3D(Basis.from_scale(Vector3(0.06, 0.08, 0.06)), tip + Vector3(0, -0.45, 0)), warm)
	for i in 3:
		_card(at + Vector3(rng.randf_range(-0.35, 0.35), 0.55 + i * 0.35, rng.randf_range(-0.35, 0.35)), 2.0 - i * 0.2, i * 1.1, green)
	# smaller sprays all round the outside, tilted every way: they break the outline of the big cards
	var own := RandomNumberGenerator.new()
	own.seed = int(absf(p.x) * 17.0 + absf(p.z) * 5.0)
	for i in 22:
		var a := i * 2.4
		var y := own.randf_range(-0.45, 1.5)
		var wide := sqrt(maxf(0.05, 1.0 - pow((y - 0.45) / 1.25, 2.0))) * own.randf_range(1.0, 1.4)
		var size := own.randf_range(0.6, 0.95)
		_part("card", Transform3D(Basis(Vector3.UP, own.randf() * TAU) * Basis(Vector3.RIGHT, own.randf_range(-0.9, 0.9)) * Basis.from_scale(Vector3(size, size, 1.0)), at + Vector3(cos(a) * wide, y, sin(a) * wide)), green.darkened(own.randf_range(0.0, 0.35)))
	_solid(p - Vector3(0.15, 0, 0.15), p + Vector3(0.15, 2.4, 0.15))

## Water running along every kerb, and a worn granite edge to the pavement above it.
func _gutters() -> void:
	for ns: bool in [true, false]:
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				for seg: Array in [[-168.0, -67.0], [-53.0, 53.0], [67.0, 168.0]]:
					var a: float = seg[0]
					while a < float(seg[1]) - 0.1:
						var e := minf(a + 21.0, seg[1])
						var x := c + side * 6.99
						var y := c + side * 6.2
						var mid := (a + e) * 0.5
						if not ns and (is_cut(a + 0.5, c) or is_cut(e - 0.5, c)):
							a = e
							continue
						var q: Array[Vector3] = [Vector3(x, 0.01, a), Vector3(x, 0.01, e), Vector3(y, 0.01, e), Vector3(y, 0.01, a)]
						var g: Array[Vector3] = [Vector3(c + side * 7.17, WALK + 0.003, a), Vector3(c + side * 7.17, WALK + 0.003, e), Vector3(c + side * 7.52, WALK + 0.003, e), Vector3(c + side * 7.52, WALK + 0.003, a)]
						if not ns:
							for i in 4:
								q[i] = Vector3(q[i].z, q[i].y, q[i].x)
								g[i] = Vector3(g[i].z, g[i].y, g[i].x)
						if absf(mid) < 168.0:
							_up_quad("gutter:%d" % (0 if ns else 1), q)
							_up_quad("t:stone:7a7e88", g)
						a = e

## Four corners listed round the quad, first edge = v 0. Always faces up.
func _up_quad(mat: String, q: Array[Vector3]) -> void:
	if (q[1] - q[0]).cross(q[3] - q[0]).y > 0.0:
		kit.add_quad(mat, q[0], q[1], q[2], q[3], false, Rect2(0, 1, 1, -1))
	else:
		kit.add_quad(mat, q[1], q[0], q[3], q[2], false, Rect2(0, 1, 1, -1))

## The promenade between the Cut and its shops: slabs of many ages, standing water, warm and cold light in turn,
## tarpaulins and seats against the shop fronts. The strip a rider uses, x -110 to -105, stays clear.
func _rim_life() -> void:
	_enter(-107.0, 0.0)
	var own := RandomNumberGenerator.new()
	own.seed = 77
	var slabs: Array[String] = ["concrete", "concrete", "concrete", "t:concrete:5b5f6a", "t:concrete:444852", "t:stone:58606c", "t:concrete:68666c", "t:stone:4a4e58", "t:stone:484e58"]
	for span: Array in [[-158.0, -73.0], [-47.0, 47.0], [73.0, 158.0]]:
		var z: float = span[0]
		while z < float(span[1]) - 2.6:
			for col in 3:
				if own.randf() < 0.62:
					_flat(slabs[own.randi() % slabs.size()], -110.3 + col * 2.42, z + 0.02, -107.92 + col * 2.42, z + 2.58, WALK + 0.004)
			if own.randf() < 0.16:
				# service cover let into the slab
				var cx := own.randf_range(-109.4, -105.4)
				_flat("c:14181a", cx - 0.62, z + 0.5, cx + 0.62, z + 1.74, WALK + 0.006)
				_flat("t:plate:5a625e", cx - 0.56, z + 0.56, cx + 0.56, z + 1.68, WALK + 0.008)
			# drain, one slab wide
			_flat("c:0a0d0d", -108.0, z, -107.7, z + 2.6, WALK + 0.007)
			for g in 20:
				_flat("c:2e3735", -107.98, z + g * 0.13, -107.72, z + g * 0.13 + 0.075, WALK + 0.009)
			for col in 2:
				if own.randf() < 0.6:
					_flat(slabs[own.randi() % slabs.size()], -143.9 + col * 2.2, z + 0.02, -141.72 + col * 2.2, z + 2.58, WALK + 0.004)
			z += 2.6
		# puddles
		var pz: float = float(span[0]) + own.randf_range(2.0, 6.0)
		while pz < float(span[1]) - 7.0:
			var px := own.randf_range(-108.4, -105.0)
			var long := own.randf_range(3.5, 7.5)
			var half := own.randf_range(1.0, 1.9)
			var y := WALK + 0.012
			kit.add_quad("puddle", Vector3(px - half, y, pz + long), Vector3(px + half, y, pz + long), Vector3(px + half, y, pz), Vector3(px - half, y, pz))
			pz += long + own.randf_range(3.0, 9.0)
		# light, seats and cover against the shops, freight against the warehouses on the far bank
		for bank: Array in [[-103.0, -1.0, "rim", 0.14], [-144.0, 1.0, "dock", 0.24]]:
			var out := Vector3(bank[1], 0, 0)
			var i := own.randi() % 5
			var lz: float = float(span[0]) + 5.0
			while lz < float(span[1]) - 4.0:
				var f := _face(bank[0], lz, out)
				var tone: Color = [Color("ffb060"), Color("ff6a4a"), Color("ffd9a0"), Color("6ad8ff"), Color("ffb060")][i % 5]
				_glow(f, 0, 2.4, 6.4, 4.6, tone, bank[3])
				var spot := Vector3(float(bank[0]) + out.x * 0.62, WALK, lz + 2.0)
				var free := true
				for tag: Array in TAGS:
					if spot.distance_to(tag[0]) < 5.0:
						free = false
				if free:
					_strip = bank[2]
					_small = true
					_street_item(_face(spot.x, spot.z, out) * Transform3D(Basis.IDENTITY, Vector3(0, WALK, 0)), spot, i, true)
					_small = false
					_strip = ""
				if i % 3 == 0:
					_tarp(f, own.randf_range(5.0, 7.0), Color(["8a3a22", "2a6a62", "a07a2a", "5a3a6a"][own.randi() % 4]), tone)
				i += 1
				lz += own.randf_range(6.6, 8.6)
		# lamps strung from the shops to posts of the rail and back
		var a: float = float(span[0]) + 3.0
		while a < float(span[1]) - 12.0:
			var from := Vector3(-103.0, 5.0, a)
			var to := Vector3(-103.0, 5.0, a + 11.0)
			var tip := Vector3(-106.6, 5.6, a + 5.5)
			_strut(Vector3(-103.0, 4.9, a + 5.5), tip, 0.07, Color("20262a"))
			_strut(Vector3(-103.0, 6.6, a + 5.5), tip, 0.03, Color("20262a"))
			for leg: Array in [[from, tip], [tip, to]]:
				var prev: Vector3 = leg[0]
				for q in range(1, 9):
					var t := q / 8.0
					var at := (leg[0] as Vector3).lerp(leg[1], t) + Vector3(0, -sin(t * PI) * 0.55, 0)
					_strut(prev, at, 0.025, Color("0a0b10"))
					if q < 8:
						_part("glow", Transform3D(Basis.from_scale(Vector3(0.11, 0.15, 0.11)), at + Vector3(0, -0.1, 0)), Color(3.2, 1.8, 0.7) if (q + int(a)) % 3 else Color(0.7, 2.6, 1.9))
					prev = at
			a += 22.0
	_roll_in_sides()
	for sz: float in [-120.0, -28.0, 22.0, 96.0]:
		_steam(Vector3(-107.85, WALK, sz))
	for l: Array in [[-112.0, "ffb060"], [-18.0, "ff8a5a"], [12.0, "ffc890"], [104.0, "ffb060"]]:
		_light(Vector3(-104.6, 3.0, l[0]), Color(l[1] as String), 9.0, 1.3)

## The bare flanks of the Cut's three roll-ins (world/parks/cut.gd): gauge, pipes, lamps and paint. Nothing solid.
func _roll_in_sides() -> void:
	var n := 0
	for r: Array in [[-100.0, -94.0], [12.0, 18.0], [94.0, 100.0]]:
		for s: float in [-1.0, 1.0]:
			n += 1
			var f := _face(-119.0, float(r[0]) - 0.012 if s < 0.0 else float(r[1]) + 0.012, Vector3(0, 0, s))
			# u runs with x on the south flank and against it on the north one: keep the tall end on the bank side
			var up := s
			signs.panel(_at(f, up * 0.6, -3.75, 0.015), Vector2(3.6, 1.55), "decal:" + ("tag_shoe" if n % 2 == 0 else "tag_rival"))
			_p(f, up * 3.0, -3.1, 0.01, 1.1, 3.4, 0.02, SignKit.wall("plate", Color("3a4a46")))
			for i in 7:
				_p(f, up * 3.0 - 0.3, -4.6 + i * 0.5, 0.025, 0.5 if i % 2 == 0 else 0.28, 0.06, 0.01, Color("d8c060"))
			signs.text(_at(f, up * 3.0 + 0.15, -2.0, 0.03), "%d" % (n + 1), 0.8, "c:d8c060", 0.6, SignKit.FONT_BIG)
			for i in 2:
				_strut(f * Vector3(-5.5, -4.72 + i * 0.2, 0.06), f * Vector3(4.4, -4.72 + i * 0.2, 0.06), 0.09, SignKit.wall("plate", Color(["8a5a2a", "5a7a70"][i])))
			_g(f, up * 1.9, -2.55, 0.05, 0.5, 0.1, 0.06, Color("ffc070"), 6.0)
			_drip(f, up * 0.4, -2.3, 2.4, 1.8, 0.012)
			_drip(f, up * -2.6, -3.2, 1.6, 1.3, 0.012, true)

## A strip of cloth fixed along (v0, w0), free along (v1, w1).
func _cloth(f: Transform3D, u: float, wide: float, v0: float, w0: float, v1: float, w1: float, tone: Color) -> void:
	var id := "cloth:" + tone.to_html(false)
	var rows := 4
	for r in rows:
		var a := r / float(rows)
		var b := (r + 1) / float(rows)
		var sag := sin(a * PI) * 0.06
		var sag2 := sin(b * PI) * 0.06
		kit.add_quad(id, f * Vector3(u - wide * 0.5, lerpf(v0, v1, b) - sag2, lerpf(w0, w1, b)), f * Vector3(u + wide * 0.5, lerpf(v0, v1, b) - sag2, lerpf(w0, w1, b)),
			f * Vector3(u + wide * 0.5, lerpf(v0, v1, a) - sag, lerpf(w0, w1, a)), f * Vector3(u - wide * 0.5, lerpf(v0, v1, a) - sag, lerpf(w0, w1, a)), false, Rect2(0, a, 1, b - a))

## Sagging tarpaulin on poles from the wall, a bulb or two under it.
func _tarp(f: Transform3D, wide: float, cloth: Color, tone: Color) -> void:
	# steep and short, fixed under the fascia: seen from down in the Cut the cloth stays clear of the shop's name
	_cloth(f, 0.0, wide, 3.02, 0.1, 2.36, 1.58, cloth)
	for u: float in [-wide * 0.5, 0.0, wide * 0.5]:
		_strut(f * Vector3(u, 3.03, 0.0), f * Vector3(u, 2.37, 1.6), 0.05, Color("2a3032"))
	for n in 9:
		var hem := (n - 4) * wide / 9.0
		_cloth(f, hem, wide / 9.0 - 0.06, 2.36, 1.6, 2.18, 1.62, cloth if n % 2 == 0 else Color("a8a494"))
	for u: float in [-wide * 0.28, wide * 0.28]:
		_g(f, u, 2.5, 0.9, 0.12, 0.16, 0.12, tone, 9.0)

## Every ledge and low rail of ours lies in its own strip of light, so the next line shows before the obstacle does.
func _line_lights() -> void:
	for r in city.rails:
		if r.points.size() != 2 or r.length < 2.5:
			continue
		var a := r.points[0]
		var e := r.points[1]
		if a.y > 1.3 or absf(a.y - e.y) > 0.2:
			continue
		var mid := (a + e) * 0.5
		_enter(mid.x, mid.z)
		var along := (e - a).normalized()
		var out := along.cross(Vector3.UP)
		_glow(Transform3D(Basis(along, Vector3.UP, out), Vector3(mid.x, 0, mid.z)), 0, 0, r.length + 3.0, 3.4, Color(CityShops.ZONES[zone].accent[0] as String), 0.17)

# ------------------------------------------------------------------ architectural dressing

## What turns a mass into a building: piers, cornices, stair core, sky lobby, crown, entrance, sign frame.
func _dress(k: Kit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool, kind: int) -> void:
	var stone := SignKit.wall(CityShops.ZONES[zone].wall, Color(_zone_pick("stone")))
	var tall := y1 - y0
	var lobby := y0 + tall * rng.randf_range(0.42, 0.6)
	var accent := Color(_zone_pick("accent"))
	var front := true
	for n in faces:
		var f := _face_of(rect, n)
		var width := rect.size.y if n.x != 0.0 else rect.size.x
		var half := width * 0.5
		# chamfered corner piers, the full height
		for s: float in [-1.0, 1.0]:
			var at := f * Vector3(s * (half - 0.25), (y0 + y1) * 0.5, 0.05)
			_part("matte", Transform3D(f.basis * Basis(Vector3.UP, PI * 0.25) * Basis.from_scale(Vector3(0.85, tall + 0.6, 0.85)), at), stone)
		var y := y0 + 13.0
		while y < y1 - 4.0:
			_p(f, 0, y, 0.45, width + 0.3, 0.3, 0.9, stone.lightened(0.06))
			_p(f, 0, y - 0.32, 0.3, width + 0.1, 0.34, 0.6, stone.darkened(0.2))
			_drip(f, rng.randf_range(-0.3, 0.3) * width, y - 0.5, rng.randf_range(2.0, 5.0), rng.randf_range(2.0, 4.0), 1.0)
			y += 13.0
		if not front:
			continue
		front = false
		if tall > 30.0 and (kind == DECO or kind == DIAGRID) and rng.randf() < 0.6:
			_sky_lobby(f, width, lobby, stone, accent)
		if width > 14.0 and tall > 24.0:
			_stair_core(f, (half - 3.0) * (1.0 if rng.randf() < 0.5 else -1.0), maxf(y0, 0.15), y1, stone, accent)
		if y0 < 1.0:
			_entrance(f, width, stone, accent)
		if fine and tall > 26.0:
			_sign_frame(k, f, -half * 0.45, maxf(y0, 0.0) + rng.randf_range(12.0, 18.0), accent)
	_crown(rect, y1, stone, accent)

func _sky_lobby(f: Transform3D, width: float, v: float, stone: Color, accent: Color) -> void:
	_p(f, 0, v - 0.3, 1.1, width + 1.6, 0.6, 2.2, stone)
	_p(f, 0, v + 6.4, 1.1, width + 1.6, 0.6, 2.2, stone)
	var bays := maxi(2, int(width / 4.5))
	var bw := (width - 1.0) / bays
	for i in bays:
		_win(f, -width * 0.5 + 0.5 + (i + 0.5) * bw, v + 3.05, 1.05, bw - 0.3, 6.0, Color("ffcf96"), 0.9)
	_p(f, 0, v + 3.05, 0.5, width - 0.4, 6.1, 1.0, Color("14161e"))
	for i in bays + 1:
		_p(f, -width * 0.5 + 0.5 + i * bw, v + 3.05, 1.9, 0.35, 6.1, 0.35, stone.lightened(0.15))
	_p(f, 0, v + 0.9, 2.15, width + 1.4, 0.09, 0.09, Color("9aa4b8"))
	for i in int(width / 1.2):
		_p(f, -width * 0.5 + 0.6 + i * 1.2, v + 0.45, 2.15, 0.05, 0.9, 0.05, Color("5a6478"))
	_g(f, 0, v - 0.64, 2.0, width + 1.2, 0.1, 0.1, accent, 2.2)

## A glazed bay standing proud of the wall with the stair flights showing inside.
func _stair_core(f: Transform3D, u: float, y0: float, y1: float, stone: Color, accent: Color) -> void:
	var h := y1 - y0 + 2.4
	_p(f, u, y0 + h * 0.5, 0.4, 4.2, h, 0.8, Color("11131a"))
	for s: float in [-1.0, 1.0]:
		_p(f, u + s * 2.25, y0 + h * 0.5, 1.0, 0.35, h, 2.0, stone)
	var y := y0 + 3.2
	var dir := 1.0
	while y < y1 - 1.0:
		_p(f, u, y, 1.3, 4.2, 0.16, 1.2, stone.darkened(0.25))
		_strut(f * Vector3(u - dir * 1.7, y - 3.2, 1.35), f * Vector3(u + dir * 1.7, y, 1.35), 0.28, Color("4a505c"))
		_strut(f * Vector3(u - dir * 1.7, y - 2.2, 1.85), f * Vector3(u + dir * 1.7, y + 1.0, 1.85), 0.06, Color("8a93a6"))
		_g(f, u - dir * 1.5, y - 0.35, 1.0, 0.5, 0.22, 0.2, Color("ffd9a0"), 2.6)
		dir = -dir
		y += 3.2
	_p(f, u, y1 + 1.6, 0.9, 4.8, 1.0, 2.2, stone)
	_g(f, u, y1 + 2.15, 2.05, 4.6, 0.12, 0.08, accent, 2.0)

## Double-height portal with a canopy on tie rods.
func _entrance(f: Transform3D, width: float, stone: Color, accent: Color) -> void:
	var w := minf(width * 0.55, 12.0)
	_p(f, 0, 3.6, 0.25, w + 1.6, 7.4, 0.5, stone)
	for i in 3:
		_win(f, -w / 3.0 + i * w / 3.0, 2.3, 0.53, w / 3.0 - 0.25, 4.0, Color("ffd2a0"), 0.95)
	for s: float in [-1.0, 1.0]:
		_p(f, s * (w * 0.5 + 0.9), 4.0, 0.7, 0.9, 8.2, 1.4, stone.lightened(0.1))
		_strut(f * Vector3(s * w * 0.45, 7.2, 0.5), f * Vector3(s * w * 0.45, 4.9, 3.1), 0.08, Color("8a93a6"))
		_g(f, s * (w * 0.5 + 0.42), 2.5, 1.35, 0.09, 4.2, 0.09, accent, 2.0)
	_p(f, 0, 4.75, 1.7, w + 1.0, 0.3, 3.2, Color("23262f"))
	_g(f, 0, 4.58, 3.2, w + 0.8, 0.07, 0.12, accent, 2.4)
	_g(f, 0, 4.58, 1.6, w - 1.0, 0.05, 0.9, Color("fff0d8"), 1.3)
	for i in 3:
		_p(f, 0, 0.3 - i * 0.14, 0.9 + i * 0.45, w + 1.2 - i * 0.3, 0.14, 0.5, stone.darkened(0.1))

## A steel outrigger frame carrying a lit sign, bolted through the facade.
func _sign_frame(k: Kit, f: Transform3D, u: float, v: float, accent: Color) -> void:
	var steel := Color("3a4050")
	for dv: float in [-1.6, 1.6]:
		for du: float in [-3.6, 3.6]:
			_strut(f * Vector3(u + du, v + dv, 0.0), f * Vector3(u + du, v + dv, 2.0), 0.16, steel)
		_strut(f * Vector3(u - 3.6, v + dv, 2.0), f * Vector3(u + 3.6, v + dv, 2.0), 0.14, steel)
	for du: float in [-3.6, 0.0, 3.6]:
		_strut(f * Vector3(u + du, v - 1.6, 2.0), f * Vector3(u + du, v + 1.6, 2.0), 0.12, steel)
		_strut(f * Vector3(u + du, v - 3.4, 0.0), f * Vector3(u + du, v - 1.6, 2.0), 0.1, steel)
	_p(f, u, v, 2.12, 7.0, 2.5, 0.14, Color("0c0e16"))
	var keep := signs.kit
	signs.kit = k
	signs.text(_at(f, u, v + 0.15, 2.22), _shop_name(), 1.1, _neon(), 6.4, SignKit.FONT_BIG)
	signs.kit = keep
	for du: float in [-3.5, 3.5]:
		_g(f, u + du, v, 2.2, 0.1, 2.5, 0.08, accent, 2.2)
	_g(f, u, v - 1.05, 2.22, 5.6, 0.09, 0.06, accent, 1.6)

func _crown(rect: Rect2, y: float, stone: Color, accent: Color) -> void:
	var c := Vector3(rect.get_center().x, y, rect.get_center().y)
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	var flat := _face(c.x, c.z, Vector3(0, 0, 1))
	_p(flat, 0, y + 0.1, hz, rect.size.x + 1.4, 0.45, 0.9, stone.lightened(0.08))
	_p(flat, 0, y + 0.1, -hz, rect.size.x + 1.4, 0.45, 0.9, stone.lightened(0.08))
	_p(flat, hx, y + 0.1, 0, 0.9, 0.45, rect.size.y - 0.4, stone.lightened(0.08))
	_p(flat, -hx, y + 0.1, 0, 0.9, 0.45, rect.size.y - 0.4, stone.lightened(0.08))
	var lin := accent.srgb_to_linear() * 2.4
	lin.a = 1.0
	match rng.randi() % 3:
		0:
			# open steel lantern
			var tip := c + Vector3(0, minf(hx, hz) * 0.9 + 3.0, 0)
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var foot := c + Vector3(s.x * hx * 0.7, 0.6, s.y * hz * 0.7)
				_strut(foot, tip, 0.35, Color("6a7488"))
				_strut(foot.lerp(tip, 0.45), c + Vector3(s.x * hx * 0.7, 0.6, -s.y * hz * 0.7).lerp(tip, 0.45), 0.2, Color("6a7488"))
				_part("glow", Transform3D(Basis.from_scale(Vector3(0.5, 0.5, 0.5)), foot.lerp(tip, 0.45)), lin)
			_strut(tip, tip + Vector3(0, 6, 0), 0.18, Color("6a7488"))
		1:
			# ring of blades
			for i in 16:
				var a := TAU * i / 16.0
				var at := c + Vector3(cos(a) * hx * 0.75, 2.4, sin(a) * hz * 0.75)
				_part("matte", Transform3D(Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(1.6, 4.4, 0.22)), at), stone.lightened(0.15))
				_part("glow", Transform3D(Basis(Vector3.UP, -a) * Basis.from_scale(Vector3(1.7, 0.14, 0.26)), at + Vector3(0, 2.25, 0)), lin)
		_:
			# stepped penthouse
			for i in 3:
				var s := 0.75 - i * 0.2
				_p(flat, 0, y + 1.2 + i * 2.2, 0, rect.size.x * s, 2.2, rect.size.y * s, stone.darkened(0.1 * i))
				_part("glow", Transform3D(Basis.from_scale(Vector3(rect.size.x * s + 0.2, 0.12, rect.size.y * s + 0.2)), c + Vector3(0, 2.3 + i * 2.2, 0)), lin)

# ------------------------------------------------------------------ mid-air

## Cable cars, advertising drones and banners strung over the streets.
func _mid_air() -> void:
	# two ropeways crossing the district high above the loop
	_ropeway(Vector3(-190, 33, 128), Vector3(190, 39, -52), 7, 5.0)
	_ropeway(Vector3(118, 30, 190), Vector3(-34, 44, -190), 6, -4.0)
	for b: Array in [[Vector3(96, 14, -5.2), Vector3(96, 14, 5.2), "BIG TEX SAYS HOWDY", "c:6a1036"], [Vector3(130, 12, -5.2), Vector3(130, 12, 5.2), "$ 2-FOR-1 BRISKET", "c:0e3a6a"],
			[Vector3(-73, 15, -58), Vector3(-47, 13.6, -73), "NEON ROW MARKET  >>", "c:6a4a08"], [Vector3(73, 16, 47), Vector3(73, 16, 73), "VOSS OWNS NOTHING", "c:5a0c14"]]:
		_banner_line(b[0], b[1], b[2], b[3])
	var ads: PackedStringArray = ["ad_energy", "ad_noodle", "ad_catfish", "ad_rodeo", "ad_wanted", "ad_armadillo"]
	var homes: Array = [[Vector3(0, 19, 20), 30.0], [Vector3(98, 22, -130), 26.0], [Vector3(-90, 17, 0), 34.0], [Vector3(30, 24, 100), 28.0], [Vector3(100, 20, -20), 40.0], [Vector3(-10, 27, -115), 24.0]]
	for i in 6:
		_drone(homes[i][0], homes[i][1], ads[i], i)

func _ropeway(a: Vector3, b: Vector3, cars: int, speed: float) -> void:
	var dir := (b - a).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	for s: float in [-1.0, 1.0]:
		_strut(a + side * s * 0.8, b + side * s * 0.8, 0.09, Color("20242e"))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# egg-shaped cabin: dark shell, a low band of windows with mullions, hanger arm, running light
	var shell := Color(0.07, 0.03, 0.05, 0.0)
	_hull(st, PackedVector2Array([Vector2(-1.7, -2.3), Vector2(-1.2, -2.85), Vector2(1.2, -2.85), Vector2(1.7, -2.3), Vector2(1.75, -1.95), Vector2(-1.75, -1.95)]), 1.1, -0.1, shell)
	_hull(st, PackedVector2Array([Vector2(-1.75, -1.3), Vector2(1.75, -1.3), Vector2(1.2, -0.75), Vector2(-1.2, -0.75)]), 1.18, 0.45, shell)
	_hull(st, PackedVector2Array([Vector2(-1.68, -1.95), Vector2(1.68, -1.95), Vector2(1.68, -1.3), Vector2(-1.68, -1.3)]), 1.12, 0.0, Color(1.0, 0.66, 0.34, 0.09))
	for x: float in [-1.7, -0.85, 0.0, 0.85, 1.7]:
		_hull(st, PackedVector2Array([Vector2(x - 0.05, -1.97), Vector2(x + 0.05, -1.97), Vector2(x + 0.05, -1.28), Vector2(x - 0.05, -1.28)]), 1.17, 0.0, shell)
	_hull(st, PackedVector2Array([Vector2(-0.07, -0.8), Vector2(0.07, -0.8), Vector2(0.07, 0.1), Vector2(-0.07, 0.1)]), 0.07, 0.0, shell)
	_hull(st, PackedVector2Array([Vector2(-0.9, -2.9), Vector2(0.9, -2.9), Vector2(0.9, -2.86), Vector2(-0.9, -2.86)]), 0.12, 0.0, Color(0.1, 0.7, 1.0, 0.6))
	var mesh := st.commit()
	mesh.surface_set_material(0, signs.hover_material())
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = cars
	var from := a if speed > 0.0 else b
	var along := dir * signf(speed)
	var right := along.cross(Vector3.UP).normalized()
	var length := a.distance_to(b)
	for i in cars:
		mm.set_instance_transform(i, Transform3D(Basis(along, right.cross(along), right), from))
		mm.set_instance_custom_data(i, Color(length, absf(speed), i * length / cars, 0.0))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-200, 20, -200), Vector3(400, 30, 400))
	add_child(node)

func _banner_line(a: Vector3, b: Vector3, words: String, tone: String) -> void:
	var mid := (a + b) * 0.5
	var across := b - a
	var length := Vector2(across.x, across.z).length()
	_strut(a + Vector3(0, 1.0, 0), b + Vector3(0, 1.0, 0), 0.05, Color("0a0b10"))
	var n := Vector3(across.z, 0, -across.x).normalized()
	for s: float in [1.0, -1.0]:
		var face := _face(mid.x, mid.z, n * s)
		face.origin += n * s * 0.03
		_fb(face, tone, 0, mid.y, 0, length * 0.86, 1.6, 0.02)
		signs.text(_at(face, 0, mid.y, 0.04), words, 0.85, "neon_white", length * 0.78, SignKit.FONT_BIG)
		_fb(face, "neon_amber", 0, mid.y - 0.82, 0.02, length * 0.86, 0.06, 0.02)

## A hovering billboard drone on a slow figure of eight.
func _drone(home: Vector3, radius: float, ad: String, i: int) -> void:
	var root := Node3D.new()
	add_child(root)
	var k := Kit.new(signs.material)
	k.chunk_size = 5000.0
	k.remap = signs.remap
	k.flat_ids = func(_id: String) -> bool: return true
	k.add_box("c:2a2e3a", Transform3D(Basis.IDENTITY, Vector3(0, 1.5, 0)), Vector3(2.6, 0.5, 0.9), 0.15)
	for s: float in [-1.0, 1.0]:
		k.add_box("c:14161e", Transform3D(Basis.IDENTITY, Vector3(s * 1.9, 1.7, 0)), Vector3(1.2, 0.08, 0.18))
		k.add_cyl("neon_blue", Transform3D(Basis.IDENTITY, Vector3(s * 2.4, 1.72, 0)), 0.65, 0.65, 0.05, 12, false)
		k.add_box("g:ff3040:3.0", Transform3D(Basis.IDENTITY, Vector3(s * 1.2, 1.5, 0.47)), Vector3(0.14, 0.14, 0.06))
		k.add_box("c:14161e", Transform3D(Basis.IDENTITY, Vector3(s * 1.55, 0.6, 0)), Vector3(0.08, 1.6, 0.08))
	var t := signs.tex(SignKit.ADS + ad + ".png")
	var aspect := float(t.get_height()) / t.get_width() if t != null else 0.56
	var w := 3.4 if aspect < 1.0 else 1.8
	for s: float in [1.0, -1.0]:
		var x := Vector3(w * 0.5 * s, 0, 0)
		var z := Vector3(0, 0, 0.06 * s)
		var top := Vector3(0, 0.9, 0)
		var bot := Vector3(0, 0.9 - w * aspect, 0)
		k.add_quad("p:" + ad, z - x + bot, z + x + bot, z + x + top, z - x + top)
	k.commit(root, false)
	root.set_meta("home", [home, radius, i * 1.7, 0.09 + i * 0.012])
	root.position = home
	_drones.append(root)

## Pole scaffold with plank decks and a hanging tarp against the frontage.
func _scaffold(f: Transform3D, p: Vector3) -> void:
	# only where there is a building behind to work on
	if not ((absf(p.x) > 68.0 and p.x < -68.0 and absf(p.z) > 12.0) or (p.x > 68.0 and absf(p.z) < 47.0) or absf(p.z + 71.5) < 1.0):
		_street_tree(p)
		return
	var pole := Color("8a93a6")
	for u: float in [-1.5, 0.0, 1.5]:
		for w: float in [-0.38, 0.22]:
			_p(f, u, 2.6, w, 0.07, 5.2, 0.07, pole)
	for y: float in [2.6, 5.0]:
		_p(f, 0, y, -0.08, 3.2, 0.07, 0.72, Color("5a4630"))
		_p(f, 0, y + 0.9, 0.22, 3.1, 0.05, 0.05, pole)
	for u: float in [-0.75, 0.75]:
		_strut(f * Vector3(u - 0.7, 0.1, 0.22), f * Vector3(u + 0.7, 2.55, 0.22), 0.04, pole)
	var tarp := Color(["1c5a8a", "2a6a3a", "8a5a14"][rng.randi() % 3])
	for i in 5:
		_p(f, -1.2 + i * 0.6, 4.0 - (i % 2) * 0.08, 0.26 + (i % 2) * 0.05, 0.62, 2.1 + rng.randf_range(-0.15, 0.15), 0.03, tarp.darkened((i % 2) * 0.18))
	kit.add_collider_box(_at(f, 0, 1.3, -0.1), Vector3(3.1, 2.6, 0.65))

func _barrier_prop(f: Transform3D) -> void:
	for u: float in [-0.65, 0.65]:
		_p(f, u, 0.45, 0, 0.09, 0.9, 0.09, Color("9aa0aa"))
		_p(f, u, 0.05, 0, 0.14, 0.1, 0.55, Color("23262e"))
	for i in 7:
		_p(f, -0.66 + i * 0.22, 0.75, 0.02, 0.22, 0.22, 0.05, Color("c88a10") if i % 2 == 0 else Color("15171c"))
		_p(f, -0.66 + i * 0.22, 0.42, 0.02, 0.22, 0.14, 0.05, Color("15171c") if i % 2 == 0 else Color("c88a10"))
	_p(f, 0.65, 0.98, 0, 0.12, 0.12, 0.12, Color(3.0, 1.4, 0.1), "glow")
	kit.add_collider_box(_at(f, 0, 0.45, 0), Vector3(1.45, 0.9, 0.3))

## Per block edge: string lights over the pavement, posters and stickers low on the walls, washing overhead.
func _block_dressing() -> void:
	for ns: bool in [true, false]:
		for c: float in [-60.0, 60.0]:
			for side: float in [-1.0, 1.0]:
				for seg: Array in [[-156.0, -76.0], [-44.0, 44.0], [76.0, 156.0]]:
					var a: float = seg[0]
					var z := a
					while z < float(seg[1]) - 1.0:
						var p0 := Vector3(c + side * 7.3, 4.7, z) if ns else Vector3(z, 4.7, c + side * 7.3)
						var p1 := Vector3(c + side * 11.9, 4.4, z + 5.5) if ns else Vector3(z + 5.5, 4.4, c + side * 11.9)
						if not is_cut(p0.x, p0.z) and not is_cut(p1.x, p1.z) and not (_under_cable(p0.x, p0.z) or _under_cable(p1.x, p1.z)):
							tall.append(p0)
							tall.append(p1)
							var prev := p0
							for i in range(1, 7):
								var t := i / 6.0
								var q := p0.lerp(p1, t) + Vector3(0, -sin(t * PI) * 0.45, 0)
								_strut(prev, q, 0.025, Color("0a0b10"))
								if i < 6:
									_part("glow", Transform3D(Basis.from_scale(Vector3(0.09, 0.12, 0.09)), q + Vector3(0, -0.09, 0)), Color(3.0, 1.9, 0.8))
								prev = q
						z += 17.0
	# washing strung across the gaps high over the west pavement and downtown
	for z: float in [-140.0, -112.0, -88.0, -34.0, 6.0, 34.0, 92.0, 116.0, 146.0]:
		var p0 := Vector3(-73.6, 7.6, z)
		var p1 := Vector3(-68.0, 6.4, z + 3.0)
		_strut(p0, p1, 0.03, Color("101216"))
		for i in 6:
			var q := p0.lerp(p1, (i + 0.5) / 6.0)
			var h := rng.randf_range(0.55, 1.05)
			_part("cloth", Transform3D(Basis(Vector3.UP, atan2(-(p1.z - p0.z), p1.x - p0.x)) * Basis.from_scale(Vector3(0.62, h, 1.0)), q + Vector3(0, -h * 0.5, 0)), Color(["9a2a4a", "2a6a8a", "a8842a", "c8ccd4", "2a7a5a"][rng.randi() % 5]))
