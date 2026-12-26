class_name CityFacades
extends RefCounted
## Building types that belong to one district each, so a skyline says where you are: waterworks concrete for the Cut,
## stacked shophouses for Neon Row, refinery frames for the Yard, round and finned towers for Chrome Heights and the Plaza.

const SignKit := preload("res://world/signs.gd")
var b: CityBlocks
var rng: RandomNumberGenerator

func _init(blocks: CityBlocks) -> void:
	b = blocks
	rng = b.rng

## Dice of their own, by place: the street's layout is rolled from rng and must not move for a balcony.
func _own(rect: Rect2, y1: float) -> RandomNumberGenerator:
	var d := RandomNumberGenerator.new()
	d.seed = hash(Vector3i(roundi(rect.position.x * 4.0), roundi(rect.position.y * 4.0), roundi(y1)))
	return d

## Iron stair down a face, proud of it by `out`: landings with rails, flights between, a lamp at every other door.
func _fire_stair(f: Transform3D, u: float, y0: float, y1: float, out: float) -> void:
	var iron := Color("3c3430")
	var y := y0 + 3.2
	var side := 1.0
	var i := 0
	while y < y1 - 3.4:
		b._p(f, u, y, out + 0.6, 3.6, 0.12, 1.2, iron.lightened(0.12))
		b._p(f, u, y + 1.1, out + 1.18, 3.6, 0.07, 0.07, Color("b08a50"))
		for q in 5:
			b._p(f, u + (q - 2) * 0.88, y + 0.55, out + 1.18, 0.05, 1.1, 0.05, iron.lightened(0.2))
		if y + 3.6 < y1 - 3.4:
			b._strut(f * Vector3(u - side * 1.4, y + 0.1, out + 0.65), f * Vector3(u + side * 1.4, y + 3.6, out + 0.65), 0.28, iron.lightened(0.08))
			b._strut(f * Vector3(u - side * 1.4, y + 1.1, out + 1.1), f * Vector3(u + side * 1.4, y + 4.6, out + 1.1), 0.06, Color("b08a50"))
		if i % 2 == 0:
			b._g(f, u + side * 1.3, y + 2.3, out + 0.12, 0.22, 0.34, 0.14, Color("ffbe70"), 3.0)
		side = -side
		y += 3.6
		i += 1

## Ducts, coolers, chimneys and a lit hut on a flat roof.
func _plant(k: MeshKit, rect: Rect2, y: float, tone: Color, d: RandomNumberGenerator) -> void:
	var c := rect.get_center()
	var f := b._face(c.x, c.y, Vector3(0, 0, 1))
	var hx := rect.size.x * 0.5
	var hz := rect.size.y * 0.5
	var sx := 1.0 if d.randf() < 0.5 else -1.0
	var at := Vector3(sx * hx * 0.45, y + 1.9, -hz * 0.45)
	b._p(f, at.x, at.y, at.z, hx * 0.6, 3.8, hz * 0.5, _w("concrete", tone))
	b._p(f, at.x, y + 3.95, at.z, hx * 0.6 + 0.6, 0.3, hz * 0.5 + 0.6, Color("34343a"))
	b._g(f, at.x, y + 2.3, at.z + hz * 0.25 + 0.04, hx * 0.3, 0.8, 0.04, Color("ffd090"), 1.5)
	for i in 3:
		var z := -hz * 0.5 + i * hz * 0.45
		b._p(f, -sx * hx * 0.55, y + 0.75, z, 2.0, 1.4, 1.7, Color("80848c"), "gloss")
		b._p(f, -sx * hx * 0.55, y + 1.55, z, 1.2, 0.2, 1.2, Color("22242a"))
	b._strut(f * Vector3(-sx * hx * 0.55, y + 0.7, hz * 0.6), f * Vector3(at.x, y + 0.7, hz * 0.6), 0.7, Color("8e9298"), "gloss")
	b._strut(f * Vector3(at.x, y + 0.7, hz * 0.6), f * Vector3(at.x, y + 0.7, at.z + hz * 0.25), 0.7, Color("8e9298"), "gloss")
	for i in 2:
		var p := f * Vector3(-sx * hx * (0.1 + i * 0.22), y, hz * 0.1)
		k.add_cyl("t:rust:8a5a40", Transform3D(Basis.IDENTITY, p), 0.45, 0.38, 2.2 + i * 0.9, 8)
	var mast := f * Vector3(at.x, y + 4.0, at.z)
	var tall := d.randf_range(4.0, 9.0)
	b._strut(mast, mast + Vector3(0, tall, 0), 0.16, Color("5a555e"))
	b._strut(mast + Vector3(-1.1, tall * 0.7, 0), mast + Vector3(1.1, tall * 0.7, 0), 0.08, Color("5a555e"))
	b._g(f, at.x, y + 4.0 + tall + 0.2, at.z, 0.3, 0.3, 0.3, Color("ff3040"), 3.0)

func _w(mat: String, tint: Color) -> Color:
	return SignKit.wall(mat, tint)

## The Cut. Board-marked concrete: deep fins, slot windows, blind service towers, painted numerals, pipes down the face.
func brutal(k: MeshKit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var tone := Color(["6a716c", "5c6460", "74766e"][rng.randi() % 3])
	var core := rect.grow(-1.6)
	b._core(k, "t:ribbed:" + tone.darkened(0.12).to_html(false), core, y0, y1)
	var h := y1 - y0
	var d := _own(rect, y1)
	# round off the corners: a drum of stairs on each, so no edge is a knife
	for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
		var at := core.position + core.size * q
		k.add_cyl("t:ribbed:" + tone.darkened(0.05).to_html(false), Transform3D(Basis.IDENTITY, Vector3(at.x, y0, at.y)), 1.45, 1.45, h + 1.6, 10)
	var first := true
	for n in faces:
		var f := b._face_of(core, n)
		var width := core.size.y if n.x != 0.0 else core.size.x
		var bays := maxi(3, roundi(width / (3.4 if fine else 5.0)))
		var bw := width / bays
		var blind := rng.randi() % bays ## this bay is a service tower
		var step := 3.7 if fine else 5.0
		if first and fine:
			_fire_stair(f, -width * 0.5 + (0.5 + (blind + 1) % bays) * bw, y0, y1, 1.55)
		for i in bays + 1:
			var u := -width * 0.5 + i * bw
			_fin(f, u, y0, y1, tone)
		for i in bays:
			var u := -width * 0.5 + (i + 0.5) * bw
			if i == blind:
				b._p(f, u, y0 + h * 0.5 + 2.0, 0.9, bw - 0.3, h + 4.0, 1.8, _w("concrete", tone.lightened(0.08)))
				b._g(f, u, y0 + h * 0.5, 1.96, 0.2, h * 0.86, 0.2, Color("2effd0"), 1.2) # well proud of the wall, or the two fight for depth from afar
				if first:
					k.add_box("hazard", b._at(f, u, y0 + 6.0, 1.84), Vector3(bw - 0.9, 0.5, 0.04))
					var keep := b.signs.kit
					b.signs.kit = k
					b.signs.text(b._at(f, u, y1 - 5.0, 1.86), "%02d" % rng.randi_range(1, 19), minf(bw * 0.62, 3.4), "c:b8c4bc", bw - 0.7, SignKit.FONT_BIG)
					b.signs.kit = keep
				continue
			var y := y0 + 0.6
			var row := 0
			while y < y1 - 3.0:
				var lit := rng.randf() < 0.5
				# a long slot under a heavy lip; every third storey is blind panel
				if row % 3 == 2:
					b._p(f, u, y + step * 0.5, 0.32, bw - 0.55, step - 0.3, 0.6, _w("concrete", tone.darkened(0.08 * (i % 2))))
				else:
					b._win(f, u, y + 1.9, 0.05, bw - 0.6, 1.25, b._lamp_tint(), 0.85 if lit else 0.0)
					b._p(f, u, y + 0.62, 0.42, bw - 0.5, 1.2, 0.8, _w("concrete", tone))
					b._p(f, u, y + 2.72, 0.55, bw - 0.4, 0.3, 1.1, _w("concrete", tone.lightened(0.1)))
					if fine and d.randf() < 0.13:
						# a balcony hung off the slot, rail and washing
						b._p(f, u, y + 1.05, 1.45, bw - 0.45, 0.16, 1.3, _w("concrete", tone.lightened(0.14)))
						b._p(f, u, y + 2.1, 2.06, bw - 0.45, 0.07, 0.07, Color("b0a890"))
						for q in 4:
							b._p(f, u + (q - 1.5) * (bw - 0.55) / 3.0, y + 1.6, 2.06, 0.05, 1.0, 0.05, Color("6a6a60"))
						b._p(f, u + d.randf_range(-0.4, 0.4), y + 1.65, 1.7, 0.7, 0.8, 0.04, Color(["c8b890", "8a3a34", "3a6a7a"][d.randi() % 3]))
					if rng.randf() < 0.35:
						b._drip(f, u, y + 1.2, bw * 0.7, 2.4, 0.84)
				y += step
				row += 1
		if fine:
			# feed pipes strapped to the face
			var pu := -width * 0.5 + (0.5 + rng.randi() % bays) * bw
			for p in 3:
				var x := pu - 0.5 + p * 0.5
				b._strut(f * Vector3(x, y0, 1.35), f * Vector3(x, y0 + h * (0.55 + p * 0.12), 1.35), 0.3, _w("plate", Color(["3f7a6c", "8a5a2a", "5a6a70"][p])))
				b._strut(f * Vector3(x, y0 + h * (0.55 + p * 0.12), 1.4), f * Vector3(x, y0 + h * (0.55 + p * 0.12), 0.0), 0.3, _w("plate", Color("3f7a6c")))
			var sy := y0 + 4.0
			while sy < y0 + h * 0.5:
				b._p(f, pu, sy, 1.36, 1.7, 0.12, 0.42, Color("20262a"))
				sy += 4.5
		first = false
	# cooling drums on the roof
	var c := core.get_center()
	for s: float in [-1.0, 1.0]:
		var at := Vector3(c.x + s * core.size.x * 0.24, y1, c.y)
		k.add_cyl("t:ribbed:" + tone.lightened(0.05).to_html(false), Transform3D(Basis.IDENTITY, at), 3.4, 2.5, 3.6, 18, false)
		k.add_cyl("t:ribbed:" + tone.lightened(0.05).to_html(false), Transform3D(Basis.IDENTITY, at + Vector3(0, 3.6, 0)), 2.5, 3.0, 2.6, 18, false)
		k.add_cyl("neon_teal", Transform3D(Basis.IDENTITY, at + Vector3(0, 5.9, 0)), 3.02, 3.06, 0.14, 18, false)
	b._p(b._face(c.x, c.y, Vector3(0, 0, 1)), 0, y1 + 0.5, 0, core.size.x + 1.4, 1.0, core.size.y + 1.4, _w("concrete", tone.darkened(0.2)))
	_plant(k, core.grow(-1.0), y1 + 1.0, tone, d)

func _fin(f: Transform3D, u: float, y0: float, y1: float, tone: Color) -> void:
	b._p(f, u, (y0 + y1) * 0.5 + 0.8, 0.8, 0.42, y1 - y0 + 1.6, 1.6, _w("ribbed", tone.lightened(0.05)))

## Neon Row. Shophouses piled on each other: every bay its own colour, jutting rooms, tiled eaves, signs cascading down.
func shophouse(k: MeshKit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var core := rect.grow(-1.4)
	b._core(k, "t:darkbrick:4a2a24", core, y0, y1)
	var paints: Array = [["plaster", "a8442e"], ["tile", "1f6a58"], ["damaged", "c8884a"], ["plaster", "8a6a3a"], ["whitebrick", "a85a4a"], ["tile", "a02a22"], ["plaster", "5a3a4a"]]
	var floor_h := 3.3 if fine else 4.4
	var at := rng.randi() % paints.size()
	var d := _own(rect, y1)
	var stair := fine
	for n in faces:
		var f := b._face_of(core, n)
		var width := core.size.y if n.x != 0.0 else core.size.x
		var bays := maxi(2, roundi(width / (4.6 if fine else 6.0)))
		var bw := width / bays
		var floors := int((y1 - y0) / floor_h)
		for c in bays:
			at += 1
			var skin: Array = paints[at % paints.size()]
			var u := -width * 0.5 + (c + 0.5) * bw
			var top := floors - (rng.randi() % 3 if fine else 0)
			for i in top:
				var y := y0 + i * floor_h
				var jut := 1.25 if (i + c) % 3 == 0 else 0.35
				var tint := Color(skin[1] as String)
				if i % 5 == 4:
					at += 2
					skin = paints[at % paints.size()]
				b._p(f, u, y + floor_h * 0.5, jut * 0.5, bw - 0.12, floor_h, jut, _w(skin[0], tint))
				var lit := rng.randf() < 0.42
				b._win(f, u, y + floor_h * 0.52, jut + 0.03, bw * 0.62, floor_h * 0.5, b._lamp_tint(), rng.randf_range(0.7, 1.0) if lit else 0.0)
				b._p(f, u, y + floor_h * 0.52, jut + 0.06, 0.07, floor_h * 0.5, 0.05, Color("2a1410"))
				if fine and lit and d.randf() < 0.75:
					# curtains: drawn to one side or both, and a rod across
					var cloth := Color(["a8343c", "c88a38", "2f7a70", "7a4a86", "d8c8a0"][d.randi() % 5])
					var side := 1.0 if d.randf() < 0.5 else -1.0
					b._p(f, u + side * bw * 0.235, y + floor_h * 0.52, jut + 0.07, bw * 0.15, floor_h * 0.5, 0.05, cloth)
					if d.randf() < 0.45:
						b._p(f, u - side * bw * 0.265, y + floor_h * 0.52, jut + 0.07, bw * 0.09, floor_h * 0.5, 0.05, cloth)
					b._p(f, u, y + floor_h * 0.79, jut + 0.09, bw * 0.66, 0.1, 0.08, Color("3a2a22"))
				if jut > 1.0:
					# tiled eave over the jutting room
					b._part("matte", Transform3D(f.basis * Basis(Vector3.RIGHT, 0.42) * Basis.from_scale(Vector3(bw + 0.25, 0.12, 1.0)), f * Vector3(u, y + floor_h - 0.12, jut + 0.32)), _w("tile", Color("2a7a62")))
				elif fine:
					# iron balcony with a railing and somebody's life on it
					b._p(f, u, y + 0.08, 0.85, bw - 0.3, 0.14, 1.0, Color("2a2420"))
					b._p(f, u, y + 1.05, 1.32, bw - 0.3, 0.06, 0.06, Color("c8963c"))
					b._p(f, u, y + 0.58, 1.31, bw - 0.3, 0.08, 0.03, Color("c8963c"))
					for q in 6:
						b._p(f, u + (q - 2.5) * (bw - 0.4) / 6.0, y + 0.56, 1.31, 0.04, 0.98, 0.04, Color("5a2018"))
					match rng.randi() % 4:
						0:
							b.street.put("aircon", b._at(f, u + bw * 0.28, y + 0.14, 0.8))
						1:
							for q in 4:
								b._p(f, u - bw * 0.3 + q * bw * 0.2, y + 2.2, 1.1, bw * 0.15, 0.8, 0.03, Color(["d8c8a8", "a02a3a", "2a6a8a", "e0a040"][q]))
						2:
							for q in 3:
								b._card(f * Vector3(u - bw * 0.25 + q * bw * 0.25, y + 0.75, 1.0), 0.8, q * 1.3, Color("5a9a5a"))
				if i % 4 == 0:
					b._g(f, u, y + 0.02, jut + 0.05, bw - 0.4, 0.08, 0.06, Color(["ff4a30", "ff8a30", "ff2e88"][(c + i / 4) % 3]), 1.1)
		if stair and width > 9.0:
			stair = false
			_fire_stair(f, -width * 0.5 + bw * (1.0 + d.randi() % maxi(1, bays - 1)), y0, y1, 1.3)
		# signs cascade between bays
		for c in range(1, bays):
			if rng.randf() > (0.7 if fine else 0.85):
				continue
			var u := -width * 0.5 + c * bw
			var word: String = ["NOODLE", "HOTEL", "LUCKY 8", "KARAOKE", "SAUNA", "DOJO", "RAMEN", "TACOS", "JADE", "MASSAGE"][rng.randi() % 10]
			var size := 0.85 if fine else 1.5
			var keep := b.signs.kit
			b.signs.kit = k
			b.signs.blade(b._at(f, u, y0 + (y1 - y0) * rng.randf_range(0.25, 0.75), 1.3), word, ["neon_red", "neon_amber", "neon_magenta", "neon_teal"][rng.randi() % 4], size)
			b.signs.kit = keep
	# swept hip roof in jade tile, two tiers, lit under the eaves
	var c := core.get_center()
	for t in 2:
		var r := core.grow(1.8 - t * 5.0)
		var y := y1 + t * 3.4
		k.add_cyl("t:tile:2a7a62", Transform3D(Basis.from_scale(Vector3(r.size.x * 0.5, 1, r.size.y * 0.5)) * Basis(Vector3.UP, PI * 0.25), Vector3(c.x, y, c.y)), sqrt(2.0), sqrt(2.0) * 0.62, 2.6, 4)
		b._part("glow", Transform3D(Basis.from_scale(Vector3(r.size.x + 0.2, 0.14, r.size.y + 0.2)), Vector3(c.x, y, c.y)), b._lin(Color("ff6a30"), 0.9))
	# chimneys and aerials through the tiles
	for i in 5:
		var p := Vector3(c.x + core.size.x * d.randf_range(-0.4, 0.4), y1, c.y + core.size.y * d.randf_range(-0.4, 0.4))
		var tall := d.randf_range(4.5, 9.0)
		if i < 3:
			k.add_cyl("t:darkbrick:8a4a3a", Transform3D(Basis.IDENTITY, p), 0.55, 0.5, tall * 0.7, 8)
			k.add_cyl("t:plate:3a302a", Transform3D(Basis.IDENTITY, p + Vector3(0, tall * 0.7, 0)), 0.75, 0.2, 0.6, 8)
		else:
			b._strut(p, p + Vector3(0, tall + 3.0, 0), 0.12, Color("4a4048"))
			b._strut(p + Vector3(-1.0, tall + 2.0, 0), p + Vector3(1.0, tall + 2.0, 0), 0.07, Color("4a4048"))

## The Yard. A process tower: steel frame, tin-clad boxes at different depths, tanks, gantries, a flare.
func refinery(k: MeshKit, rect: Rect2, y0: float, y1: float, faces: Array[Vector3], fine: bool) -> void:
	var core := rect.grow(-3.2)
	b._core(k, "t:oldiron:5a3426", core, y0, y1 * 0.94)
	var steel := _w("rust", Color("8a4a2a"))
	var lift := 6.4 if fine else 9.0
	for n in faces:
		var f := b._face_of(core, n)
		var width := core.size.y if n.x != 0.0 else core.size.x
		var bays := maxi(2, roundi(width / (6.4 if fine else 8.5)))
		var bw := width / bays
		var deep := 3.0
		for i in bays + 1:
			var u := -width * 0.5 + i * bw
			b._strut(f * Vector3(u, y0, deep), f * Vector3(u, y1, deep), 0.42, steel)
		var y := y0
		var level := 0
		while y < y1 - 2.0:
			var top := minf(y + lift, y1)
			b._p(f, 0, y, deep * 0.5, width + 0.4, 0.22, deep, _w("plate", Color("3a302a")))
			b._p(f, 0, y + 1.1, deep + 0.05, width, 0.07, 0.07, Color("d08a20"))
			if level % 3 == 0:
				b._g(f, 0, y - 0.16, deep, width, 0.07, 0.08, Color("ff8a30") if level % 2 == 0 else Color("ff2e88"), 1.2)
			for i in bays:
				var u := -width * 0.5 + (i + 0.5) * bw
				var mid := (y + top) * 0.5
				match rng.randi() % 5:
					0, 1:
						# tin room
						var out := rng.randf_range(1.6, 3.6)
						var room: Array[PackedVector3Array] = []
						for v: float in [y + 0.2, top - 1.0]:
							var ring := PackedVector3Array()
							for c: Vector2 in [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(-0.5, 1)]:
								ring.append(f * Vector3(u + c.x * (bw - 0.7), v, c.y * out))
							room.append(ring)
						k.add_shell("w:3:%s:0.60" % ["8a4a30", "6a6a62", "a8622a", "5a3a34"][rng.randi() % 4], room, Vector2(2.9, 3.4), true, float(rng.randi() % 300))
						b._p(f, u, mid + 0.95, out + 0.25, bw * 0.6, 0.08, 0.55, Color("3a2a22"))
					2:
						# pressure tank standing on its deck
						var r := minf(bw * 0.3, 1.45)
						var at := f * Vector3(u, y + 0.4, 1.5)
						k.add_cyl("t:plate:9a8a7a", Transform3D(Basis.IDENTITY, at), r, r, top - y - 1.6, 14)
						k.add_cyl("t:plate:9a8a7a", Transform3D(Basis.IDENTITY, at + Vector3(0, top - y - 1.6, 0)), r, r * 0.35, 0.6, 14)
						k.add_cyl("hazard", Transform3D(Basis.IDENTITY, at + Vector3(0, (top - y) * 0.4, 0)), r + 0.02, r + 0.02, 0.4, 14, false)
					3:
						# cross-braced opening with pipes behind
						b._strut(f * Vector3(u - bw * 0.5, y, deep), f * Vector3(u + bw * 0.5, top, deep), 0.18, steel)
						b._strut(f * Vector3(u + bw * 0.5, y, deep), f * Vector3(u - bw * 0.5, top, deep), 0.18, steel)
						for p in 3:
							b._strut(f * Vector3(u - bw * 0.5, y + 1.6 + p * 0.7, 0.7), f * Vector3(u + bw * 0.5, y + 1.6 + p * 0.7, 0.7), 0.34, _w("plate", Color(["a85a22", "7a7a72", "8a2a22"][p])))
					4:
						b._strut(f * Vector3(u - bw * 0.35, y + 0.2, deep + 0.1), f * Vector3(u + bw * 0.35, top, deep + 0.1), 0.24, _w("plate", Color("5a4a40")))
						b._g(f, u, top - 1.4, 0.3, 0.7, 0.3, 0.2, Color("ffb060"), 5.0)
			y = top
			level += 1
	var c := core.get_center()
	# flare and column on the roof
	for s: float in [-1.0, 1.0]:
		var at := Vector3(c.x + s * core.size.x * 0.28, y1 * 0.94, c.y + s * core.size.y * 0.2)
		var tall := 15.0 if s > 0.0 else 9.0
		k.add_cyl("t:rust:9a5a34", Transform3D(Basis.IDENTITY, at), 1.5 if s < 0.0 else 0.6, 1.2 if s < 0.0 else 0.4, tall, 14)
		for i in 3:
			k.add_cyl("t:plate:3a302a", Transform3D(Basis.IDENTITY, at + Vector3(0, 2.5 + i * tall * 0.27, 0)), 2.1 if s < 0.0 else 1.0, 2.1 if s < 0.0 else 1.0, 0.18, 14)
		if s > 0.0:
			k.add_cyl("g:ff7a20:3.4", Transform3D(Basis.IDENTITY, at + Vector3(0, tall, 0)), 0.45, 0.9, 0.9, 10)
			k.add_cyl("g:ffc060:4.0", Transform3D(Basis.IDENTITY, at + Vector3(0, tall + 0.9, 0)), 0.9, 0.0, 2.8, 10, false)

## Chrome Heights and the Plaza. A drum of glass: thin plates, curved ribbons of light, a sky garden and a crown.
func round_tower(k: MeshKit, rect: Rect2, y0: float, y1: float, _faces: Array[Vector3], fine: bool, gold: bool) -> void:
	var c := rect.get_center()
	var rx := rect.size.x * 0.5 - 0.8
	var rz := rect.size.y * 0.5 - 0.8
	var seg := 26 if fine else 20
	var glass := "c:0a0a0e" if gold else "c:0c1624"
	var plate := "t:marble:2a2a32" if gold else "t:marble:8296b4"
	var edge := Color("ffc864") if gold else Color("4ac4ff")
	k.add_cyl(glass, Transform3D(Basis.from_scale(Vector3(rx - 0.5, 1, rz - 0.5)), Vector3(c.x, y0, c.y)), 1.0, 1.0, y1 - y0, seg)
	var floor_h := 4.2 if fine else 5.6
	var floors := int((y1 - y0) / floor_h)
	var garden := int(floors * rng.randf_range(0.5, 0.7))
	for i in floors:
		var y := y0 + i * floor_h
		var swell := 1.0 + 0.05 * sin(i * 0.55)
		k.add_cyl(plate, Transform3D(Basis.from_scale(Vector3(rx * swell, 1, rz * swell)), Vector3(c.x, y, c.y)), 1.0, 1.0, 0.42, seg)
		if i % 5 == 0:
			k.add_cyl("g:%s:%.2f" % [edge.to_html(false), 0.6 if y < 14.0 else 1.0], Transform3D(Basis.from_scale(Vector3(rx * swell + 0.04, 1, rz * swell + 0.04)), Vector3(c.x, y + 0.14, c.y)), 1.0, 1.0, 0.12, seg, false)
		var from := rng.randi() % seg
		var run := rng.randi_range(0, seg / 2) if rng.randf() < 0.6 else 0
		var tint := b._lamp_tint()
		for s in seg:
			var a := TAU * (s + 0.5) / seg
			var out := Vector3(cos(a) / rx, 0, sin(a) / rz).normalized()
			var at := Vector3(c.x + cos(a) * (rx - 0.42), y + 0.42 + (floor_h - 0.42) * 0.5, c.y + sin(a) * (rz - 0.42))
			var f := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), Vector3(at.x, 0, at.z))
			var chord := TAU / seg * sqrt(pow(rx * sin(a), 2) + pow(rz * cos(a), 2))
			var on := i == garden or posmod(s - from, seg) < run or posmod(hash(Vector3i(s, i, int(c.x))), 100) < 22
			b._win(f, 0, at.y, 0, chord, floor_h - 0.45, tint, 0.8 if on else 0.0)
			if i == garden and fine:
				b._card(f * Vector3(0, y + 1.0, 0.5), 1.3, a, Color("5a9a68"))
			elif gold and s % 2 == 0:
				b._p(f, chord * 0.5, at.y, 0.3, 0.16, floor_h, 0.5, Color("c8963c"), "gloss")
	for i in 3:
		k.add_cyl("g:%s:%.1f" % [edge.to_html(false), 1.8 - i * 0.4], Transform3D(Basis.from_scale(Vector3(rx * (0.9 - i * 0.22), 1, rz * (0.9 - i * 0.22))), Vector3(c.x, y1 + 1.0 + i * 2.0, c.y)), 1.0, 1.0, 0.18, seg, false)
		k.add_cyl(plate, Transform3D(Basis.from_scale(Vector3(rx * (0.88 - i * 0.22), 1, rz * (0.88 - i * 0.22))), Vector3(c.x, y1 - 0.8 + i * 2.0, c.y)), 1.0, 1.0, 1.9, seg)
	for s: float in [-1.0, 1.0]:
		b._strut(Vector3(c.x + s * rx * 0.3, y1 + 2.0, c.y), Vector3(c.x + s * rx * 0.3, y1 + 9.0, c.y), 0.16, Color("8a90a0"), "gloss")
		b._g(b._face(c.x, c.y, Vector3(0, 0, 1)), s * rx * 0.3, y1 + 9.2, 0, 0.3, 0.3, 0.3, Color("ff3040"), 3.0)
	b._strut(Vector3(c.x, y1 + 4.0, c.y), Vector3(c.x, y1 + 17.0, c.y), 0.35, Color("c8a050") if gold else Color("b8c8e0"), "gloss")
	if fine:
		# square podium so the shopfronts below meet the pavement
		b._box(plate, Vector3(rect.position.x, y0 - 0.1, rect.position.y), Vector3(rect.end.x, y0 + 0.55, rect.end.y), 0.1)
