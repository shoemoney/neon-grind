extends RefCounted
## Shared identity for HUD and menus: palette, fonts, angled diamond panels, input glyphs, district map.

const BLUE := Color("19b5ff")
const BLUE_DEEP := Color("005ea8")
const WHITE := Color("f4f9ff")
const DIM := Color(0.62, 0.7, 0.8, 1.0)
const GLASS := Color(0.018, 0.03, 0.055, 0.82)
const GLASS_SOFT := Color(0.018, 0.03, 0.055, 0.6)
const EDGE := Color(0.75, 0.88, 1.0, 0.16)
const MAGENTA := Color("ff2e88") ## Razorbacks only (and the critical balance state)
const AMBER := Color("ffb020") ## Nova only
const CRIMSON := Color("d0203c") ## Voss only
const GOLD := Color("e8b84a") ## Voss only, and gold medals

const SLANT := 0.2126 ## tan(12 degrees)
const WORDMARK: Font = preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
const NUM: Font = preload("res://assets/fonts/ChakraPetch-BoldItalic.ttf")
const BOLD: Font = preload("res://assets/fonts/ChakraPetch-Bold.ttf")
const BODY: Font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")

## Outline of the logo diamond, normalised to its bounding box.
const DIAMOND: Array[Vector2] = [Vector2(0.0, 0.4), Vector2(0.25, 0.0), Vector2(0.78, 0.07), Vector2(1.0, 0.42), Vector2(0.6, 1.0)]

static var using_pad := false

const KEY_NAMES := {"Escape": "ESC", "Enter": "ENTER", "Space": "SPACE", "Shift": "SHIFT", "Ctrl": "CTRL", "Tab": "TAB"}
const PAD_NAMES := {JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_BACK: "BACK", JOY_BUTTON_START: "START", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "D-UP", JOY_BUTTON_DPAD_DOWN: "D-DOWN", JOY_BUTTON_DPAD_LEFT: "D-LEFT", JOY_BUTTON_DPAD_RIGHT: "D-RIGHT"}


static func watch_device(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton:
		using_pad = false


## Label for an input action on the current device, read from the InputMap so it is never wrong.
## Menu pseudo actions: accept, back, nav, adjust.
static func key_label(action: String) -> String:
	match action:
		"accept": return "A" if using_pad else "ENTER"
		"back": return "B" if using_pad else "ESC"
		"nav": return "STICK" if using_pad else "W S"
		"adjust": return "STICK" if using_pad else "A D"
	if not InputMap.has_action(action):
		return action.to_upper()
	for e in InputMap.action_get_events(action):
		if using_pad:
			if e is InputEventJoypadButton:
				var b: int = (e as InputEventJoypadButton).button_index
				return PAD_NAMES.get(b, "B%d" % b)
			if e is InputEventJoypadMotion:
				var axis: int = (e as InputEventJoypadMotion).axis
				if axis == JOY_AXIS_TRIGGER_LEFT:
					return "LT"
				if axis == JOY_AXIS_TRIGGER_RIGHT:
					return "RT"
				return "STICK"
		elif e is InputEventKey:
			var k := e as InputEventKey
			var code: int = k.physical_keycode if k.physical_keycode != 0 else k.keycode
			var s := OS.get_keycode_string(code)
			return KEY_NAMES.get(s, s.to_upper())
	if using_pad:
		return "PAUSE" if action == "map" else "-"
	return action.to_upper()


static func text_size(s: String, size: int, font: Font = BOLD) -> Vector2:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size)


## `pos` is the baseline. align: 0 left, 1 centre, 2 right. Returns the drawn width.
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color = WHITE, font: Font = BOLD, align: int = 0, shadow: float = 0.7) -> float:
	var w := text_size(s, size, font).x
	var p := Vector2(pos.x - w * 0.5 * align, pos.y).round()
	if shadow > 0.0:
		ci.draw_string_outline(font, p + Vector2(0, maf(size)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(4, size / 7), Color(0, 0.01, 0.03, shadow * color.a))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	return w


static func maf(size: int) -> float:
	return maxf(1.0, size * 0.045)


## Greedy word wrap, returns the lines.
static func wrap(s: String, width: float, size: int, font: Font = BODY) -> PackedStringArray:
	var out: PackedStringArray = []
	var cur := ""
	for word in s.split(" ", false):
		var next := word if cur.is_empty() else cur + " " + word
		if not cur.is_empty() and text_size(next, size, font).x > width:
			out.append(cur)
			cur = word
		else:
			cur = next
	if not cur.is_empty():
		out.append(cur)
	return out


## Parallelogram leaning 12 degrees.
static func bar_points(r: Rect2) -> PackedVector2Array:
	var s := r.size.y * SLANT
	return PackedVector2Array([r.position + Vector2(s, 0), Vector2(r.end.x + s, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## Glass panel with two opposite corners cut at 12 degrees off vertical: the house shape.
static func panel_points(r: Rect2, cut: float = 22.0) -> PackedVector2Array:
	var p := r.position
	var e := r.end
	var cx := cut
	var cy := minf(cut * 1.6, r.size.y * 0.5)
	return PackedVector2Array([Vector2(p.x + cx, p.y), Vector2(e.x, p.y), Vector2(e.x, e.y - cy), Vector2(e.x - cx, e.y), Vector2(p.x, e.y), Vector2(p.x, p.y + cy)])


static func outline(ci: CanvasItem, pts: PackedVector2Array, color: Color, width: float = 1.5) -> void:
	var loop := pts.duplicate()
	loop.append(pts[0])
	ci.draw_polyline(loop, color, width, true)


static func panel(ci: CanvasItem, r: Rect2, fill: Color = GLASS, accent: Color = BLUE, cut: float = 22.0) -> void:
	var pts := panel_points(r, cut)
	ci.draw_colored_polygon(pts, fill)
	outline(ci, pts, EDGE, 1.0)
	if accent.a > 0.0:
		var cy := minf(cut * 1.6, r.size.y * 0.5)
		ci.draw_polyline(PackedVector2Array([Vector2(r.position.x, r.end.y - 2), Vector2(r.position.x, r.position.y + cy), Vector2(r.position.x + cut, r.position.y), Vector2(r.position.x + cut + minf(90.0, r.size.x * 0.3), r.position.y)]), accent, 3.0, true)


static func diamond_points(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for v in DIAMOND:
		pts.append(r.position + v * r.size)
	return pts


static func bar(ci: CanvasItem, r: Rect2, fraction: float, color: Color, back: Color = Color(1, 1, 1, 0.1), segments: int = 0) -> void:
	ci.draw_colored_polygon(bar_points(r), back)
	var w := r.size.x * clampf(fraction, 0.0, 1.0)
	if w > 0.5:
		ci.draw_colored_polygon(bar_points(Rect2(r.position, Vector2(w, r.size.y))), color)
	for i in range(1, segments):
		var x := r.position.x + r.size.x * i / segments
		ci.draw_line(Vector2(x + r.size.y * SLANT, r.position.y), Vector2(x, r.end.y), Color(0.01, 0.02, 0.04, 0.9), 2.0)


## Key cap or pad button centred vertically on pos.y, left edge at pos.x. Returns its width.
static func glyph(ci: CanvasItem, pos: Vector2, action: String, h: float = 30.0, color: Color = WHITE) -> float:
	var label := key_label(action)
	var size := int(h * 0.56)
	var w := glyph_width(action, h)
	if using_pad and label.length() == 1:
		ci.draw_circle(pos + Vector2(h * 0.5, 0), h * 0.5, Color(0.05, 0.08, 0.13, 0.95))
		ci.draw_arc(pos + Vector2(h * 0.5, 0), h * 0.5 - 1.0, 0, TAU, 28, color, 2.0, true)
	else:
		var r := Rect2(pos - Vector2(0, h * 0.5), Vector2(w, h))
		ci.draw_rect(r, Color(0.05, 0.08, 0.13, 0.95))
		ci.draw_rect(r, color, false, 2.0)
	text(ci, pos + Vector2(w * 0.5, size * 0.36), label, size, color, BOLD, 1, 0.0)
	return w


static func glyph_width(action: String, h: float = 30.0) -> float:
	var label := key_label(action)
	if label.length() <= 1:
		return h
	return maxf(h, text_size(label, int(h * 0.56)).x + h * 0.55)


## Row of [glyph] LABEL pairs. hints: Array of [action, label]. align as in text(). Returns width.
static func hint_row(ci: CanvasItem, pos: Vector2, hints: Array, align: int = 0, h: float = 30.0, size: int = 20) -> float:
	var total := 0.0
	for hint: Array in hints:
		total += glyph_width(hint[0], h) + 10.0 + text_size(hint[1], size, BODY).x + 34.0
	total = maxf(0.0, total - 34.0)
	var x := pos.x - total * 0.5 * align
	for hint: Array in hints:
		x += glyph(ci, Vector2(x, pos.y), hint[0], h) + 10.0
		x += text(ci, Vector2(x, pos.y + size * 0.36), hint[1], size, DIM, BODY) + 34.0
	return total


static func money_str(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-$" if v < 0 else "$") + s + out


static func num_str(v: int) -> String:
	return money_str(v).replace("$", "")


static func faction_color(speaker: String) -> Color:
	var s := speaker.to_upper()
	if s.contains("VOSS"):
		return Color("ff5066")
	if s.contains("RAZOR"):
		return MAGENTA
	if s.contains("NOVA"):
		return AMBER
	if s.contains("SHOE"):
		return BLUE
	return WHITE


## Nova Security badge: shield with a four point star.
static func nova_badge(ci: CanvasItem, c: Vector2, r: float, on: bool, pulse: float = 0.0, a: float = 1.0) -> void:
	var k := r * (1.0 + 0.12 * pulse)
	var shield := PackedVector2Array([c + Vector2(-k * 0.8, -k * 0.85), c + Vector2(k * 0.8, -k * 0.85), c + Vector2(k * 0.95, k * 0.1), c + Vector2(0, k), c + Vector2(-k * 0.95, k * 0.1)])
	ci.draw_colored_polygon(shield, Color(AMBER, 0.95 * a) if on else Color(0.03, 0.05, 0.08, 0.7 * a))
	outline(ci, shield, Color(AMBER, a) if on else Color(1, 1, 1, 0.2 * a), 2.0)
	var star := PackedVector2Array()
	for i in 8:
		var rad := k * (0.56 if i % 2 == 0 else 0.15)
		star.append(c + Vector2.from_angle(-PI / 2 + i * PI / 4) * rad + Vector2(0, -k * 0.08))
	ci.draw_colored_polygon(star, Color(0.04, 0.06, 0.12, a) if on else Color(1, 1, 1, 0.14 * a))


const ZONES := {"Diamond Plaza": Rect2(-48, -48, 96, 96), "The Cut": Rect2(-139, -170, 28, 340), "Razorback Yard": Rect2(72, 72, 88, 88), "Chrome Heights": Rect2(72, -160, 88, 88), "Neon Row": Rect2(-48, -160, 96, 88)}

static var _geo_city := 0
static var buildings: Array[Rect2] = [] ## tall collider boxes of the built city, x/z
static var rail_lines: Array[Dictionary] = [] ## {points, color, width}


## Reads footprints and rails off the city once it is built. Returns true when it changed.
static func city_geo(city: Node) -> bool:
	if city == null:
		return false
	var rails: Variant = city.get("rails")
	if rails == null or (rails as Array).is_empty() or _geo_city == city.get_instance_id():
		return false
	_geo_city = city.get_instance_id()
	buildings = []
	rail_lines = []
	for n in city.find_children("*", "CollisionShape3D", true, false):
		var cs := n as CollisionShape3D
		var box := cs.shape as BoxShape3D
		if box == null or box.size.y < 2.4 or box.size.x * box.size.z < 12.0 or maxf(box.size.x, box.size.z) > 120.0:
			continue
		var xf := cs.global_transform
		var ex := xf.basis.x.abs() * box.size.x + xf.basis.y.abs() * box.size.y + xf.basis.z.abs() * box.size.z
		buildings.append(Rect2(xf.origin.x - ex.x * 0.5, xf.origin.z - ex.z * 0.5, ex.x, ex.z))
	for rail: Object in rails:
		var kind: String = rail.get("kind")
		if kind == "curb" or kind == "wire":
			continue
		var pts := PackedVector2Array()
		for p: Vector3 in rail.get("points"):
			pts.append(Vector2(p.x, p.z))
		if rail.get("closed") and pts.size() > 2:
			pts.append(pts[0])
		if pts.size() < 2:
			continue
		var ledge := kind == "ledge"
		rail_lines.append({"points": pts, "color": Color(BLUE, 0.55) if ledge else Color("7fd4ff"), "width": 0.6 if ledge else 0.9})
	return true


## Top down district drawing in world metres (x east, z south). Set the canvas transform first.
static func district_map(ci: CanvasItem, turf: Dictionary) -> void:
	ci.draw_rect(Rect2(-170, -170, 340, 340), Color(0.045, 0.065, 0.1))
	for c: float in [-60.0, 60.0]:
		for r: Rect2 in [Rect2(c - 12, -170, 24, 340), Rect2(-170, c - 12, 340, 24)]:
			ci.draw_rect(r, Color(0.13, 0.17, 0.24))
	for c: float in [-60.0, 60.0]:
		ci.draw_rect(Rect2(c - 7, -170, 14, 340), Color(0.22, 0.28, 0.38))
		ci.draw_rect(Rect2(-170, c - 7, 340, 14), Color(0.22, 0.28, 0.38))
	for c: float in [-60.0, 60.0]:
		for i in range(-170, 170, 10):
			ci.draw_rect(Rect2(c - 0.3, i, 0.6, 5), Color(0.7, 0.8, 0.95, 0.35))
			ci.draw_rect(Rect2(i, c - 0.3, 5, 0.6), Color(0.7, 0.8, 0.95, 0.35))
	ci.draw_rect(Rect2(-130, -170, 10, 340), Color(0.05, 0.2, 0.32)) # water in The Cut
	for district: String in ZONES:
		var control: float = turf.get(district, 0.0)
		var col := MAGENTA.lerp(BLUE, control)
		ci.draw_rect(ZONES[district], Color(col, 0.09))
		ci.draw_rect(ZONES[district], Color(col, 0.6), false, 1.2)
	for b in buildings:
		ci.draw_rect(b, Color(0.012, 0.02, 0.038))
		ci.draw_rect(b.grow(-0.9), Color(0.1, 0.135, 0.2))
	for line in rail_lines:
		ci.draw_polyline(line.points, line.color, line.width)


## Small square icon with a letter or symbol: "$" shop, "!" mission, "J" job.
static func pin(ci: CanvasItem, p: Vector2, symbol: String, fill: Color, ink: Color = Color(0.01, 0.03, 0.08), r: float = 10.0) -> void:
	var d := PackedVector2Array([p + Vector2(0, -r * 1.2), p + Vector2(r, -r * 0.1), p + Vector2(0, r * 1.15), p + Vector2(-r, -r * 0.1)])
	ci.draw_colored_polygon(d, fill)
	outline(ci, d, Color(0, 0, 0, 0.75), 2.0)
	text(ci, p + Vector2(0, r * 0.45), symbol, int(r * 1.3), ink, NUM, 1, 0.0)
