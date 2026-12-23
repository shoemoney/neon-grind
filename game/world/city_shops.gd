class_name CityShops
extends RefCounted
## Street level: what each district's frontages are built from, lit by and sell.

const SignKit := preload("res://world/signs.gd")
const DEPTH := 1.5 ## recess between the building line and the shop glass's door
const GLASS := -0.42

## Room order of the rendered interiors (tools/rooms.py) and the names over the door.
const ROOMS: PackedStringArray = ["ramen", "market", "arcade", "barber", "clinic", "pawn", "garage", "tea", "gallery", "lobby", "bar", "servers", "plants", "boots", "laundry", "synth"]
const NAMES: Dictionary = {
	"ramen": ["GIDDY-UP NOODLES", "CHILI CON CARBON", "TEXAS SIZE SUSHI", "BRISKET PROTOCOL"],
	"market": ["HOWDY.EXE", "STOCKYARD SYNTHMEAT", "Y'ALL-NET MART", "TRINITY VAPE & TACKLE"],
	"arcade": ["PECOS PACHINKO", "THE ROBO RODEO", "OIL BARON VR"],
	"barber": ["BALD & PROUD", "HIGH NOON CUTS", "FADE TO CHROME"],
	"clinic": ["YEEHAW CYBERWARE", "BLUEBONNET BIONICS", "DOC HOLOGRAM DDS"],
	"pawn": ["REUNION PAWN", "LONGHORN LOANS 400%", "LUCKY ARMADILLO"],
	"garage": ["MAVERICK MODS", "PANTHER CITY PARTS", "SPURS & FIRMWARE", "TORQUE & GRITS"],
	"tea": ["SWEET TEA.AI", "JADE MUSTANG", "LANTERN & SPUR"],
	"gallery": ["ALL HAT NO CATTLE", "OLD MONEY", "MARBLE & CO"],
	"lobby": ["FORT WORTHLESS CREDIT", "VOSS TRUST", "BLACKLAND CAPITAL"],
	"bar": ["THE LAST SPUR", "BARREL PROOF", "NEON ARMADILLO"],
	"servers": ["DEEP ELLUM DATA", "BIG TEX BYTES", "TUMBLEWEED TECH", "COLD AISLE"],
	"plants": ["PHOTOSYNTHETIC", "TUMBLEWEED FLORIST", "FERN BANK", "LEAF ME ALONE"],
	"boots": ["BOOTS 2.0", "FRESH SOLES"],
	"laundry": ["SPIN CYCLE", "WASH THE TOWN", "SUDS & SPURS", "COLD RINSE CLUB"],
	"synth": ["TWANG THEORY", "LOUD PEDAL"],
}

## Rooms painted white are lit less, so every window sits at the same level in the street.
const GLOW: Dictionary = {"clinic": 0.42, "market": 0.5, "boots": 0.5, "laundry": 0.55, "barber": 0.62, "plants": 0.6, "lobby": 0.75}

## One vocabulary per district. pier/base/band = [wall material, tint]; neon and window colours; share of shutters and
## awnings; which shops trade here. Colours follow look/shaders/common.gdshaderinc city_spill.
const ZONES: Dictionary = {
	"Diamond Plaza": {
		"pier": ["marble", "8fa3bd"], "base": ["stone", "5a6474"], "band": ["plate", "2a3850"], "trim": "9fb6d8",
		"neon": ["neon_blue", "neon_white", "neon_blue", "neon_teal"], "lamp": "9fd4ff", "accent": ["19b5ff", "dff0ff"],
		"window": ["9fd8ff", "dff0ff", "bfe4ff"], "stone": ["5e6c84", "74829a", "4a586e"], "wall": "marble",
		"shut": 0.05, "awning": 0.3, "rooms": ["boots", "plants", "barber", "market"], "flag": "DIAMOND\nPLAZA", "flag2": "PLEASE FALL RESPONSIBLY",
	},
	"Neon Row": {
		"pier": ["tile", "9a2a1c"], "base": ["tile", "14463c"], "band": ["darkbrick", "6a2a20"], "trim": "c8963c",
		"neon": ["neon_red", "neon_magenta", "neon_amber", "neon_red", "neon_teal"], "lamp": "ff8f86", "accent": ["ff4a30", "ff2e88", "ffb020"],
		"window": ["ff9a4a", "ffb866", "ff7a5a", "ffd090"], "stone": ["7a3428", "8a5a3a", "2c5a4a", "8a7a5a"], "wall": "plaster",
		"shut": 0.08, "awning": 0.75, "rooms": ["ramen", "tea", "arcade", "ramen", "bar", "synth", "market", "laundry", "barber"], "flag": "NIGHT\nMARKET", "flag2": "OPEN 25 HOURS",
	},
	"The Cut": {
		"pier": ["ribbed", "6c756f"], "base": ["concrete", "4c5450"], "band": ["ribbed", "3c4843"], "trim": "5a7a70",
		"neon": ["neon_teal", "neon_teal", "neon_white", "neon_amber"], "lamp": "8dffc4", "accent": ["2effd0", "8dffc4"],
		"window": ["a8ffd8", "d8ffe8", "8fe0c0", "ffd9a0"], "stone": ["6a706c", "565e5a", "7a7c74"], "wall": "concrete",
		"shut": 0.34, "awning": 0.15, "rooms": ["servers", "clinic", "laundry", "garage", "market", "plants"], "flag": "TRINITY\nWORKS", "flag2": "MIND THE FLOOD",
	},
	"Razorback Yard": {
		"pier": ["oldiron", "8a4a30"], "base": ["plate", "4a3a32"], "band": ["rust", "7a4226"], "trim": "c86a20",
		"neon": ["neon_magenta", "neon_magenta", "neon_amber", "neon_red"], "lamp": "ff9a4a", "accent": ["ff2e88", "ff8a20"],
		"window": ["ff8a40", "ffb060", "ff5a90"], "stone": ["6a3a24", "7a4a2c", "4a3c38"], "wall": "oldiron",
		"shut": 0.42, "awning": 0.25, "rooms": ["garage", "pawn", "arcade", "synth", "bar", "garage"], "flag": "RAZOR\nBACKS", "flag2": "PAY THE HOGS",
	},
	"Chrome Heights": {
		"pier": ["marble", "24242c"], "base": ["marble", "16161c"], "band": ["marble", "1c1a1e"], "trim": "d8a040",
		"neon": ["neon_amber", "neon_white", "neon_amber"], "lamp": "ffe0a8", "accent": ["ffc24a", "ffe8c0"],
		"window": ["ffe2b0", "ffd890", "fff0d8"], "stone": ["26262e", "3a3028", "1e1e26"], "wall": "marble",
		"shut": 0.0, "awning": 0.0, "rooms": ["gallery", "lobby", "bar", "gallery", "clinic", "boots"], "flag": "VOSS\nCARES", "flag2": "ABOUT YOUR DATA",
	},
}

const PIER_LIGHT := 0.26 ## what the lamps between the shops throw on the pavement: a shuttered row still shows its ground

var b: CityBlocks
var rng: RandomNumberGenerator
var used: Dictionary = {} ## room -> panes showing it
var _next: Dictionary = {}
var _own := RandomNumberGenerator.new() ## what was added later draws from here: the streets keep the order they had
var _tag_u := INF ## where the spray spot of this wall is: keep paper off it

func _init(blocks: CityBlocks) -> void:
	b = blocks
	rng = b.rng
	_own.seed = 5150

func _pick(zone: Dictionary, key: String) -> Variant:
	var list: Array = zone[key]
	return list[rng.randi() % list.size()]

## Rooms and names come round in turn, so neighbours never sell the same thing.
func _turn(key: String, list: Array) -> Variant:
	var i: int = _next.get(key, rng.randi() % list.size())
	_next[key] = i + 1
	return list[i % list.size()]

## Textured box in wall coordinates. skin = [wall material, tint].
func _tb(f: Transform3D, skin: Array, u: float, v: float, w: float, du: float, dv: float, dw: float) -> void:
	b._p(f, u, v, w, du, dv, dw, SignKit.wall(skin[0], Color(skin[1] as String)))

## Lit pane of a room. v0..v1 is the glass, power scales the light.
func _glass(f: Transform3D, u: float, gw: float, v0: float, v1: float, room: String, power: float, w := GLASS) -> void:
	used[room] = int(used.get(room, 0)) + 1
	var c := Color(power, power, power, (ROOMS.find(room) + 0.5) / 32.0)
	b._part("room", Transform3D(f.basis * Basis.from_scale(Vector3(gw, v1 - v0, 1.0)), f * Vector3(u, (v0 + v1) * 0.5, w)), c)

## Street level of one wall, 0.15..4.2. blanks: wall positions (u) that stay a plain panel, for tags.
func front(f: Transform3D, width: float, zone_name: String, blanks: Array[float]) -> void:
	var z: Dictionary = ZONES[zone_name]
	var usable := width - DEPTH * 2.0
	var n := maxi(1, roundi(usable / (5.2 if zone_name == "Neon Row" else 6.6)))
	var w := usable / n
	var trim := Color(z.trim as String)
	for s: float in [-1.0, 1.0]:
		_tb(f, z.pier, s * (width - DEPTH) * 0.5, 2.17, -DEPTH * 0.5, DEPTH, 4.05, DEPTH - 0.02)
	_tb(f, z.band, 0, 4.0, -DEPTH * 0.5, usable, 0.4, DEPTH)
	# the string course that closes the storey, throwing a shadow line on the shops
	_tb(f, z.band, 0, 4.14, 0.02, width, 0.26, 0.9)
	b._p(f, 0, 4.3, 0.1, width, 0.07, 1.06, trim.darkened(0.35))
	for i in n + 1:
		var u := -usable * 0.5 + i * w
		_tb(f, z.pier, u, 2.17, -0.24, 0.56, 4.05, 0.62)
		_tb(f, z.base, u, 0.42, -0.22, 0.7, 0.55, 0.74)
		_tb(f, z.base, u, 3.72, -0.22, 0.7, 0.2, 0.74)
		match zone_name:
			"Chrome Heights":
				for s: float in [-0.2, 0.2]:
					b._p(f, u + s, 2.1, 0.08, 0.035, 3.0, 0.03, trim, "gloss")
				b._g(f, u, 2.9, 0.1, 0.14, 0.7, 0.06, Color("ffdfa0"), 5.0)
				b._glow(f, u, 1.9, w * 0.95, 6.2, Color("ffdfa0"), PIER_LIGHT * 0.7)
			"Razorback Yard", "The Cut":
				b.street.put("walllamp", b._at(f, u, 2.55, 0.12))
				b._g(f, u, 2.76, 0.2, 0.1, 0.16, 0.08, Color(z.lamp as String), 5.0)
				b._glow(f, u, 1.9, w * 0.95, 6.2, Color(z.lamp as String), PIER_LIGHT * (0.45 if zone_name == "The Cut" else 1.0)) # its slabs are pale
			"Neon Row":
				b._lantern(f * Vector3(u, 2.45, 0.32), "g:%s:1.5" % ["ff3a2a", "ff7a2a"][i % 2])
				b._p(f, u, 2.86, 0.2, 0.04, 0.04, 0.36, Color("14161c"))
			_:
				b._g(f, u, 2.5, 0.1, 0.1, 0.9, 0.05, Color(z.lamp as String), 3.2)
	_tag_u = blanks[0] if not blanks.is_empty() else INF
	for i in n:
		var u := -usable * 0.5 + (i + 0.5) * w
		var blank := false
		for bl in blanks:
			if absf(bl - u) < w * 0.5 + 1.7:
				blank = true
		_bay(f, u, w, zone_name, z, blank)
	_street_wall(f, width, usable, n, w, zone_name, z, blanks)
	if zone_name != "Chrome Heights":
		for i in n + 1:
			_paste(f, -usable * 0.5 + i * w, 0.44, 0.075)

func _bay(f: Transform3D, u: float, w: float, zone_name: String, z: Dictionary, blank: bool) -> void:
	var nid: String = _pick(z, "neon")
	var col := b._neon_color(nid)
	var clear := w - 0.56
	if blank:
		b._fb(f, "t:%s:%s" % ["concrete" if zone_name != "Neon Row" else "whitebrick", "8a8c92"], u, 1.75, -0.12, clear + 0.1, 3.2, 0.24)
		_tb(f, z.base, u, 0.3, -0.04, clear, 0.3, 0.14)
		_tb(f, z.band, u, 3.62, -0.16, clear, 0.6, 0.42)
		b._fb(f, nid, u, 3.24, 0.05, w - 0.8, 0.05, 0.05)
		if absf(_tag_u - u) > 3.2 and zone_name != "Chrome Heights":
			_paste(f, u, clear * 0.4, 0.004)
		return
	var room: String = _turn(zone_name, z.rooms)
	var title: String = _turn(room, NAMES[room])
	var closed := rng.randf() < float(z.shut)
	# fascia
	_tb(f, z.band, u, 3.56, -0.2, clear, 0.8, 0.46)
	match zone_name:
		"Chrome Heights":
			# gilt letters stand on the lip of the canopy
			b.signs.text(b._at(f, u, 3.38, 1.5), title, 0.36, "b:ffcf7a:1.6", clear - 1.0, SignKit.FONT)
			b._p(f, u, 3.18, 0.05, clear, 0.05, 0.05, Color(z.trim as String), "gloss")
		"The Cut":
			b._p(f, u, 3.56, 0.06, clear - 0.6, 0.66, 0.06, Color("10181a"))
			b.signs.text(b._at(f, u, 3.56, 0.1), title, 0.4, nid, clear - 1.2, SignKit.FONT)
			for s: float in [-1.0, 1.0]:
				b._fb(f, "hazard", u + s * (clear * 0.5 - 0.16), 3.56, 0.05, 0.28, 0.78, 0.05)
		"Razorback Yard":
			b._p(f, u, 3.56, 0.08, clear - 0.4, 0.72, 0.08, SignKit.wall("sheet", Color("5a2a18")))
			b.signs.text(b._at(f, u, 3.56, 0.13), title, 0.5, nid, clear - 0.9, SignKit.FONT_BIG)
			b._fb(f, nid, u, 3.17, 0.1, clear - 0.4, 0.045, 0.045)
		"Neon Row":
			b._p(f, u, 3.56, 0.1, clear - 0.2, 0.7, 0.1, Color("1a0a0c"))
			b.signs.text(b._at(f, u, 3.56, 0.16), title, 0.46, nid, clear - 0.7, SignKit.FONT_BIG if rng.randf() < 0.6 else SignKit.FONT)
			b.signs.neon_frame(b._at(f, u, 3.56, 0.16), Vector2(clear - 0.32, 0.6), nid, 0.035)
		_:
			b.signs.text(b._at(f, u, 3.56, 0.05), title, 0.44, nid, clear - 0.6, SignKit.FONT_BIG)
			b._fb(f, nid, u, 3.15, 0.05, clear, 0.045, 0.045)
	if closed:
		b._p(f, u, 1.72, -0.3, clear, 3.1, 0.1, SignKit.wall("shutter", Color(_pick(z, "stone") as String).lightened(0.1)))
		b._p(f, u, 3.1, -0.16, clear, 0.3, 0.34, SignKit.wall("plate", Color("3a3e46")))
		b._fb(f, "hazard", u, 0.24, -0.22, clear, 0.13, 0.1)
		b._fb(f, "neon_red", u + w * 0.32, 2.75, -0.2, 0.14, 0.08, 0.04)
		if rng.randf() < 0.6:
			b.signs.panel(b._at(f, u, 1.55, -0.235), Vector2(minf(clear * 0.8, 3.8), minf(clear * 0.8, 3.8) * 0.43), "decal:tag_rival")
		_shut_front(f, u, clear, room, z, zone_name)
		return
	var heights := zone_name == "Chrome Heights"
	var door := 1.35
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var gw := clear - door
	var gu := u - side * door * 0.5
	var du := u + side * (clear - door) * 0.5
	var sill := 0.24 if heights else 0.62
	var power: float = GLOW.get(room, 1.3)
	_glass(f, gu, gw, sill, 3.12, room, power)
	# the stall riser, sill and glazing bars stand proud of the glass
	if not heights:
		_tb(f, z.base, gu, sill * 0.5 + 0.06, -0.28, gw, sill - 0.1, 0.3)
	b._p(f, gu, sill, -0.24, gw + 0.06, 0.07, 0.42, Color(z.trim as String).darkened(0.3), "gloss" if heights else "matte")
	var bars := 1 if heights else maxi(1, int(gw / 1.6))
	for m in bars + 1:
		b._p(f, gu - gw * 0.5 + m * gw / bars, (sill + 3.12) * 0.5, GLASS + 0.05, 0.07, 3.12 - sill, 0.1, Color("14161c"))
	if not heights:
		b._p(f, gu, 2.55, GLASS + 0.05, gw, 0.06, 0.09, Color("14161c"))
	# door set back in its own lobby, a step up, a mat of light
	for s: float in [-1.0, 1.0]:
		b._p(f, du + s * door * 0.5, 1.7, -0.75, 0.08, 3.1, 0.75, SignKit.wall(z.band[0], Color(z.band[1] as String)))
	_glass(f, du, door - 0.36, 0.35, 2.5, room, power * 0.9, -1.06)
	b._p(f, du, 1.62, -1.12, door, 3.0, 0.06, Color("0c0e14"))
	for s: float in [-1.0, 1.0]:
		b._p(f, du + s * (door * 0.5 - 0.12), 1.4, -1.03, 0.12, 2.4, 0.08, Color("20242e"))
	b._p(f, du - side * 0.36, 1.3, -0.98, 0.04, 0.6, 0.05, Color("c8ccd4"), "gloss")
	b._p(f, du, 2.62, -1.03, door, 0.16, 0.1, Color("20242e"))
	b._g(f, du, 2.98, -0.7, door - 0.3, 0.05, 0.3, Color("fff0d8"), 7.0)
	_tb(f, z.base, du, 0.21, -0.5, door + 0.1, 0.13, 1.0)
	_tb(f, z.base, du, 0.18, 0.1, door + 0.3, 0.06, 0.4)
	b._pool((f * Vector3(du, 0, 0.9)).x, CityBlocks.WALK + 0.01, (f * Vector3(du, 0, 0.9)).z, 2.6, Color("ffe0b0"), 0.12)
	# light from the window falling across the pavement, stretched along the shop
	b._glow(f, gu, 1.25, gw + 1.2, 3.4, _room_tint(room), 0.2)
	# open sign, menu, stickers on the glass
	if rng.randf() < 0.7 and not heights:
		b.signs.text(b._at(f, gu + (gw * 0.5 - 0.6) * side, 2.25, GLASS + 0.08), ["OPEN", "24/7", "CASH $", "HOT", "EAT"][rng.randi() % 5], 0.24, "neon_red" if rng.randf() < 0.5 else nid, 0.9, SignKit.FONT)
	if rng.randf() < float(z.awning):
		_awning(f, u, clear, zone_name, nid)
	elif not heights and _own.randf() < 0.6:
		var keep := rng
		rng = _own
		_awning(f, u, clear, zone_name, nid)
		rng = keep
	elif heights:
		# thin bronze canopy with a lit soffit
		b._p(f, u, 3.1, 0.75, clear + 0.4, 0.09, 1.5, Color("1a1612"), "gloss")
		b._p(f, u, 3.1, 1.5, clear + 0.4, 0.13, 0.05, Color(z.trim as String), "gloss")
		b._g(f, u, 3.04, 0.8, clear - 0.4, 0.02, 0.9, Color("ffe8c0"), 2.2)
	_window_goods(f, gu, gw, sill, room, heights)
	if not heights:
		_out_front(f, gu, gw, room, z, zone_name, nid)
	if zone_name == "Neon Row":
		# hanging shop signs over the pavement, two deep
		b.signs.blade(b._at(f, u + side * (w * 0.5 - 0.3), 3.05, 0.35), ["ROLL", "HOT", "SAKE", "BBQ", "$$$", "TEA", "OPEN"][rng.randi() % 7], _pick(z, "neon"), 0.3)

const WARES: Dictionary = { ## what stands in the window, by trade: [colours], tallest, narrowest, hung from a rail
	"ramen": [["c8a070", "a83a28", "e8dcc0"], 0.24, 0.16, true], "market": [["d8b040", "4a8a4a", "b83a30", "3a6aa8"], 0.4, 0.14, false], "arcade": [["3a2a6a", "a83a8a", "2a8a9a"], 0.5, 0.3, false],
	"barber": [["2a5a9a", "c8c8d0", "a83a3a"], 0.32, 0.09, false], "clinic": [["c8dce0", "5ab0b8", "e0e4e8"], 0.3, 0.2, false], "pawn": [["b8902a", "6a6a72", "7a4a2a", "2a2a30"], 0.42, 0.2, true],
	"garage": [["1a1a1e", "8a3a20", "6a7078"], 0.5, 0.26, true], "tea": [["7a3a20", "3a6a4a", "c8a050"], 0.3, 0.16, false], "gallery": [["c8b070", "e8e4da", "2a2a30"], 0.62, 0.3, false], "lobby": [["c8a050", "2a2420"], 0.4, 0.34, false],
	"bar": [["3a6a3a", "a8702a", "7a2a2a", "c8d8d0"], 0.34, 0.09, false], "servers": [["1c2228", "2a4a4a"], 0.55, 0.32, false], "plants": [["3a7a3a", "5a9a4a", "2a5a34"], 0.5, 0.2, true], "boots": [["8a4a24", "2a1c16", "c89a60"], 0.36, 0.17, false],
	"laundry": [["d8d8e0", "a0b8d0", "d0a0a8"], 0.3, 0.3, true], "synth": [["2a2430", "6a5a7a", "a8322a"], 0.34, 0.4, true]}

## The sill is a shelf: goods on it in front of the lit room, some hung from a rail, a price card or two.
func _window_goods(f: Transform3D, u: float, w: float, sill: float, room: String, heights: bool) -> void:
	var kind: Array = WARES[room]
	var x := -w * 0.5 + 0.22
	while x < w * 0.5 - 0.2:
		var wide := float(kind[2]) * _own.randf_range(0.85, 1.6)
		var tall := float(kind[1]) * _own.randf_range(0.45, 1.0)
		if _own.randf() < (0.4 if heights else 0.78):
			var tone := Color((kind[0] as Array)[_own.randi() % (kind[0] as Array).size()] as String)
			b._p(f, u + x + wide * 0.5, sill + 0.035 + tall * 0.5, -0.2 + _own.randf_range(-0.05, 0.05), wide, tall, 0.14, tone)
			b._p(f, u + x + wide * 0.5, sill + 0.035 + tall * 1.08, -0.2, wide * 0.42, tall * 0.18, 0.08, tone.lightened(0.25))
			if _own.randf() < 0.3:
				b._p(f, u + x + wide * 0.5, sill + 0.1, -0.1, 0.11, 0.08, 0.006, Color("e8e0c8"))
		x += wide + _own.randf_range(0.05, 0.3)
	if kind[3]:
		b._p(f, u, 2.98, -0.24, w - 0.2, 0.025, 0.025, Color("20242c"), "gloss")
		x = -w * 0.5 + 0.35
		while x < w * 0.5 - 0.3:
			var tone := Color((kind[0] as Array)[_own.randi() % (kind[0] as Array).size()] as String)
			var drop := _own.randf_range(0.22, 0.5)
			b._p(f, u + x, 2.95 - drop * 0.5, -0.24, _own.randf_range(0.1, 0.26), drop, 0.09, tone)
			x += _own.randf_range(0.32, 0.8)

## What a trade puts on the pavement under its own window, close enough to the wall that nobody rides into it.
func _out_front(f: Transform3D, u: float, w: float, room: String, z: Dictionary, zone_name: String, nid: String) -> void:
	# a run of duct and a fan over the door height, straps to the wall
	if zone_name == "The Cut" or zone_name == "Razorback Yard":
		var tin := SignKit.wall("oldiron", Color("8a7a70"))
		b._p(f, u, 3.02, 0.22, w * 0.8, 0.2, 0.2, tin)
		for s: float in [-0.36, 0.0, 0.36]:
			b._p(f, u + s * w, 3.02, 0.21, 0.05, 0.25, 0.24, Color("20232a"))
	match _own.randi() % 4:
		0: # sloping trays of goods
			var kind: Array = WARES[room]
			var trays := maxi(2, int(w / 0.8))
			for i in trays:
				var at := u - w * 0.4 + i * (w * 0.8 / maxf(1.0, trays - 1.0))
				b._p(f, at, 0.42, 0.24, 0.66, 0.06, 0.4, Color("5a4028"))
				b._p(f, at, 0.28, 0.24, 0.05, 0.3, 0.3, Color("3a2a1c"))
				for q in 6:
					b._p(f, at - 0.22 + (q % 3) * 0.22, 0.5, 0.15 + (q / 3) * 0.17, 0.17, _own.randf_range(0.07, 0.14), 0.13, Color((kind[0] as Array)[(i + q / 3) % (kind[0] as Array).size()] as String))
				b._p(f, at, 0.66, 0.1, 0.16, 0.11, 0.008, Color("e8e0c8"))
		1: # a bench and a board with the day's price
			b._p(f, u - w * 0.15, 0.6, 0.26, 1.5, 0.05, 0.34, Color("6a4428"))
			for s: float in [-0.6, 0.6]:
				b._p(f, u - w * 0.15 + s, 0.37, 0.26, 0.06, 0.42, 0.3, Color("20232a"))
			var board := b._at(f, u + w * 0.34, 0.15, 0.5) * Transform3D(Basis(Vector3.RIGHT, -0.2), Vector3.ZERO)
			b._p(board, 0, 0.48, 0, 0.56, 0.9, 0.04, Color("3a2418"))
			b._p(board, 0, 0.5, 0.024, 0.48, 0.76, 0.006, Color("14181a"))
			b.signs.text(b._at(board, 0, 0.7, 0.03), ["HOT", "2 FOR 1", "FRESH", "TODAY"][_own.randi() % 4], 0.12, nid, 0.42, SignKit.FONT)
			for q in 3:
				b._p(board, -0.03 * q, 0.5 - q * 0.1, 0.03, 0.36 - q * 0.07, 0.022, 0.004, Color("d8d4c4"))
		2: # stock that came this morning
			for q in 5:
				var side := (q % 3) * 0.44 - 0.44
				b._p(f, u + w * 0.12 + side, 0.32 + (q / 3) * 0.33, 0.24, 0.4, 0.31, 0.32, Color(["7a5a3a", "8a6a44", "4a5a68"][(q + int(absf(u))) % 3]).darkened(_own.randf() * 0.3))
				b._p(f, u + w * 0.12 + side, 0.32 + (q / 3) * 0.33, 0.405, 0.2, 0.1, 0.004, Color("d8d0b8"))
		3: # planters
			for s: float in [-0.3, 0.3]:
				b._p(f, u + s * w, 0.36, 0.26, 0.9, 0.36, 0.3, SignKit.wall(z.base[0], Color(z.base[1] as String).lightened(0.12)))
				for q in 4:
					b._card(f * Vector3(u + s * w - 0.33 + q * 0.22, 0.74, 0.26), 0.5, q * 0.8, Color("5a8a4a"))

## A shuttered shop is still somebody's front: a frame, a padlocked hatch, the step, what was left outside; one in three
## is not quite down, with the light on inside.
func _shut_front(f: Transform3D, u: float, w: float, room: String, z: Dictionary, _zone_name: String) -> void:
	var iron := SignKit.wall("plate", Color("4a4e58"))
	for i in int(2.7 / 0.2): # slats that catch the street light
		b._p(f, u, 0.42 + i * 0.2, -0.243, w - 0.1, 0.035, 0.02, Color("2a2e36"))
	for s: float in [-1.0, 1.0]:
		b._p(f, u + s * (w * 0.5 - 0.05), 1.7, -0.2, 0.12, 3.0, 0.16, iron)
	match _own.randi() % 3:
		0: # not quite shut
			b._p(f, u, 0.46, -0.232, w - 0.24, 0.5, 0.012, Color("07080a"))
			b._g(f, u, 0.3, -0.224, w - 0.3, 0.08, 0.01, _room_tint(room), 3.2)
			b._glow(f, u, 0.5, w, 2.6, _room_tint(room), 0.16)
			b._p(f, u, 0.74, -0.2, w - 0.16, 0.07, 0.07, iron)
		1: # boarded where the glass went
			for i in 4:
				var tilt := b._at(f, u + (i - 1.5) * 0.1, 0.75 + i * 0.52, -0.2) * Transform3D(Basis(Vector3.BACK, (i % 2 - 0.5) * 0.09), Vector3.ZERO)
				b._p(tilt, 0, 0, 0, w - 0.3 - i * 0.15, 0.24, 0.035, Color(["6a4a2c", "54381f", "7a5a38", "4a3220"][i] as String))
				for s: float in [-0.44, 0.44]:
					b._p(tilt, s * w, 0, 0.02, 0.03, 0.03, 0.012, Color("14161a"))
		2: # a door in the shutter, a roll of mail, a chair somebody sits on in the daytime
			b._p(f, u + w * 0.2, 1.35, -0.228, 0.95, 2.2, 0.03, iron)
			b._p(f, u + w * 0.2, 1.35, -0.21, 0.8, 2.04, 0.02, SignKit.wall("plate", Color("3a4048")))
			b._p(f, u + w * 0.2 - 0.32, 1.25, -0.18, 0.07, 0.16, 0.06, Color("b89a4a"), "gloss")
			b._p(f, u - w * 0.22, 0.58, 0.22, 0.42, 0.04, 0.4, Color("8a3a2a"))
			b._p(f, u - w * 0.22, 0.85, 0.03, 0.42, 0.42, 0.03, Color("8a3a2a"))
			for sx: float in [-0.18, 0.18]:
				for sz: float in [0.05, 0.38]:
					b._p(f, u - w * 0.22 + sx, 0.36, sz, 0.025, 0.42, 0.025, Color("9a9ea8"), "gloss")
	var keep := rng
	rng = _own
	_paste(f, u - w * 0.36, 0.3, -0.225)
	rng = keep

## Gig posters and stickers, layered, some half torn. half = how far they spread either side of u.
func _paste(f: Transform3D, u: float, half: float, w: float) -> void:
	for i in rng.randi_range(2, 4):
		var su := u + rng.randf_range(-1.0, 1.0) * (half - 0.14)
		var sv := rng.randf_range(1.0, 2.3)
		var sw := rng.randf_range(0.14, 0.3)
		var sh := sw * rng.randf_range(1.2, 1.5)
		var at := w + i * 0.004
		b._p(f, su, sv, at, sw, sh, 0.004, Color.from_hsv(rng.randf(), rng.randf_range(0.2, 0.6), rng.randf_range(0.25, 0.6)))
		b._p(f, su, sv + sh * 0.22, at + 0.003, sw * 0.8, sh * 0.2, 0.002, Color("c8c8c0"))
		for line in 3:
			b._p(f, su - sw * 0.06 * line, sv - sh * (0.06 + line * 0.13), at + 0.003, sw * (0.7 - line * 0.14), sh * 0.05, 0.002, Color("101014"))

func _room_tint(room: String) -> Color:
	return {"ramen": Color("ff8a4a"), "market": Color("e0f0ff"), "arcade": Color("9a60ff"), "barber": Color("ffeedd"), "clinic": Color("b0f4ff"), "pawn": Color("ffb868"), "garage": Color("ffe8cc"), "tea": Color("ff7a40"),
		"gallery": Color("ffe0a0"), "lobby": Color("ffd890"), "bar": Color("ff9a50"), "servers": Color("50ffc8"), "plants": Color("ffd0f0"), "boots": Color("a0d0ff"), "laundry": Color("ffe0a8"), "synth": Color("ff70c0")}[room]

## Cloth in stripes on the Row, bare tin in the Yard and the Cut. Slats keep it from reading as one plane.
func _awning(f: Transform3D, u: float, w: float, zone_name: String, nid: String) -> void:
	var tin := zone_name == "Razorback Yard" or zone_name == "The Cut"
	var pair: Array = [["a01f2a", "d8c8a8"], ["1c6a58", "d8c8a8"], ["b8641c", "3a1410"], ["7a1838", "e0a040"]][rng.randi() % 4]
	var strips := int(w / 0.42)
	var sw := w / strips
	var reach := 1.35 if tin else 1.7
	var tilt := Basis(Vector3.RIGHT, 0.3)
	if not tin:
		for i in strips:
			var tone := Color(pair[i % 2] as String)
			var at := u - w * 0.5 + (i + 0.5) * sw
			b._cloth(f, at, sw * 1.01, 3.22, 0.1, 2.72, 0.1 + reach * 0.96, tone)
			b._cloth(f, at, sw * 1.01, 2.72, 0.1 + reach * 0.96, 2.46 + (i % 2) * 0.05, 0.12 + reach * 0.96, tone)
	if tin:
		b._part("matte", Transform3D(f.basis * tilt * Basis.from_scale(Vector3(w, 0.04, reach)), f * Vector3(u, 2.98, 0.1 + reach * 0.48)), SignKit.wall("oldiron", Color("9a7a68")))
	for s: float in [-1.0, 1.0]:
		b._strut(f * Vector3(u + s * w * 0.48, 2.35, 0.08), f * Vector3(u + s * w * 0.48, 2.74, reach * 0.95), 0.045, Color("14161c"))
	b._g(f, u, 2.66, 0.35, w * 0.8, 0.04, 0.1, Color("ffd9a8"), 7.0)
	if zone_name == "Neon Row":
		b._fb(f, nid, u, 2.44, 0.08 + reach * 0.96, w, 0.03, 0.03)

## What climbs and collects against the wall between shops: pipes, meters, AC, cameras, cables, vents, bins.
func _street_wall(f: Transform3D, width: float, usable: float, n: int, w: float, zone_name: String, z: Dictionary, blanks: Array[float]) -> void:
	var heights := zone_name == "Chrome Heights"
	for i in n + 1:
		var u := -usable * 0.5 + i * w
		var tagged := false
		for bl in blanks:
			if absf(bl - u) < 4.0:
				tagged = true
		if heights:
			if not tagged and i % 2 == 0:
				_clipped_tree(f, u)
			continue
		# downpipe with brackets, kicked out at the foot
		var pipe: Color = Color(z.stone[i % (z.stone as Array).size()] as String).darkened(0.25)
		b._strut(f * Vector3(u + 0.2, 0.5, 0.15), f * Vector3(u + 0.2, 4.0, 0.15), 0.11, pipe)
		b._strut(f * Vector3(u + 0.2, 0.5, 0.15), f * Vector3(u + 0.2, 0.22, 0.34), 0.11, pipe)
		for y: float in [1.2, 2.4]:
			b._p(f, u + 0.2, y, 0.12, 0.2, 0.05, 0.12, Color("20232a"))
		match (i * 7 + n) % 5:
			0:
				b.street.put("utility_a" if i % 2 == 0 else "utility_b", b._at(f, u - 0.1, CityBlocks.WALK, 0.34))
			1:
				b.street.put("aircon", b._at(f, u, 2.95, 0.42))
				for s: float in [-0.3, 0.3]:
					b._strut(f * Vector3(u + s, 2.93, 0.1), f * Vector3(u + s, 2.93, 0.62), 0.04, Color("3a3e46"))
			2:
				if not tagged:
					b.street.put("trashbag", b._at(f, u - 0.35, CityBlocks.WALK, 0.34) * Transform3D(Basis(Vector3.UP, i * 1.3), Vector3.ZERO))
					b.street.put("trashbag", b._at(f, u + 0.2, CityBlocks.WALK, 0.42) * Transform3D(Basis(Vector3.UP, i * 2.1), Vector3.ZERO))
					b.street.put("carton", b._at(f, u + 0.62, CityBlocks.WALK, 0.3))
			3:
				b.street.put("camera", b._at(f, u, 3.0, 0.34))
				b._p(f, u, 1.55, 0.16, 0.34, 0.55, 0.2, SignKit.wall("plate", Color("6a727c")))
			4:
				if not tagged:
					b.street.put(["lpg", "propane"][i % 2], b._at(f, u - 0.2, CityBlocks.WALK, 0.32))
					b.street.put("crate_plastic", b._at(f, u + 0.4, CityBlocks.WALK, 0.34))
					b.street.put("crate_plastic", b._at(f, u + 0.4, CityBlocks.WALK + 0.25, 0.34) * Transform3D(Basis(Vector3.UP, 0.3), Vector3.ZERO))
		# cable swag from pier to pier, three slack lines
		if i < n:
			for c in 3:
				var prev := f * Vector3(u, 3.96 + c * 0.06, 0.5)
				for k in range(1, 5):
					var t := k / 4.0
					var q := f * Vector3(u + t * w, 3.96 + c * 0.06 - sin(t * PI) * (0.16 + c * 0.07), 0.5)
					b._strut(prev, q, 0.03, Color("07080c"))
					prev = q
	var word := {"Neon Row": 4, "Razorback Yard": 9, "The Cut": 8}.get(zone_name, 0) as int
	if word > 0 and b._vents < 9 and rng.randf() < 0.7:
		b._vents += 1
		b._steam_puff(f * Vector3(rng.randf_range(-0.3, 0.3) * width, 2.9, 0.45))

## Clipped tree in a lit stone tub: the only thing Chrome Heights allows on its pavement.
func _clipped_tree(f: Transform3D, u: float) -> void:
	var at := b._at(f, u, CityBlocks.WALK, 0.62)
	b._p(at, 0, 0.3, 0, 0.62, 0.6, 0.62, SignKit.wall("marble", Color("2a2a32")))
	b._g(at, 0, 0.04, 0, 0.7, 0.05, 0.7, Color("ffd890"), 6.0)
	b._strut(at * Vector3(0, 0.6, 0), at * Vector3(0, 1.5, 0), 0.05, Color("32241a"))
	for i in 7:
		var a := TAU * i / 7.0
		b._card(at * Vector3(cos(a) * 0.13, 1.75 + sin(a * 2.0) * 0.12, sin(a) * 0.13), 0.75, a, Color("6a9a5a"))
