extends RefCounted
## Shared identity for HUD and menus: palette, fonts, angled diamond panels, input glyphs, district map.

const BLUE := Color("19b5ff")
const BLUE_DEEP := Color("005ea8")
const WHITE := Color("f4f9ff")
const DIM := Color(0.76, 0.83, 0.92, 1.0) ## second-rank words: 10:1 on the glass
const SKY := Color("7fd4ff") ## blue light enough for small type
const GLASS := Color(0.018, 0.03, 0.055, 0.82)
const GLASS_SOFT := Color(0.018, 0.03, 0.055, 0.6)
const EDGE := Color(0.75, 0.88, 1.0, 0.16)
const INK := Color(0.01, 0.03, 0.08)
const GOLD := Color("e8b84a") ## Voss only, and gold medals

## Faction cues. These move with the colour-blind setting; every use also has its own shape or word.
static var MAGENTA := Color("ff2e88") ## Razorbacks (and the critical balance state)
static var AMBER := Color("ffb020") ## Nova
static var CRIMSON := Color("d0203c") ## Voss
static var BAD := Color("ff6161") ## damage, failure, not enough money
## Razorbacks, Nova, Voss, bad news: standard, red-green safe, blue-yellow safe.
const CUES := [["ff2e88", "ffb020", "d0203c", "ff6161"], ["ff8a1f", "fff06a", "c9560a", "ff9b4a"], ["ff3d6e", "f2f2f2", "b3122f", "ff5a5a"]]

const MIN_TEXT := 20 ## 13 px on a 720p screen
static var text_k := 1.0 ## accessibility text size
static var motion := 1.0 ## 0 with reduced motion: fades stay, travel goes
static var flash := 1.0 ## lower with reduced flashes
static var pad_icons := 0 ## 0 auto, then PAD_FACES index + 1

const SLANT := 0.2126 ## tan(12 degrees)
const WORDMARK: Font = preload("res://assets/fonts/BlackOpsOne-Regular.ttf")
const NUM: Font = preload("res://assets/fonts/ChakraPetch-BoldItalic.ttf")
const BOLD: Font = preload("res://assets/fonts/ChakraPetch-Bold.ttf")
const BODY: Font = preload("res://assets/fonts/ChakraPetch-SemiBold.ttf")

## Outline of the logo diamond, normalised to its bounding box.
const DIAMOND: Array[Vector2] = [Vector2(0.0, 0.4), Vector2(0.25, 0.0), Vector2(0.78, 0.07), Vector2(1.0, 0.42), Vector2(0.6, 1.0)]

static var using_pad := false
static var rev := 0 ## goes up whenever a drawn key or button may have changed; whoever keeps a drawing compares it
static var _pad_name := ""

const KEY_NAMES := {"Escape": "ESC", "Enter": "ENTER", "Space": "SPACE", "Shift": "SHIFT", "Ctrl": "CTRL", "Tab": "TAB", "Backspace": "BKSP", "CapsLock": "CAPS", "Up": "↑", "Down": "↓", "Left": "←", "Right": "→"}
## Face buttons by position (bottom, right, left, top) for the three layouts in use.
const PAD_FACES := [["A", "B", "X", "Y"], ["cross", "circle", "square", "triangle"], ["B", "A", "Y", "X"]]
const FACE_INK := {"A": Color("7be06a"), "B": Color("ff6b5e"), "X": Color("5cb8ff"), "Y": Color("ffd23c"), "cross": Color("8fb8ff"), "circle": Color("ff7a7a"), "square": Color("f59ad6"), "triangle": Color("62e0b8")}
const PAD_NAMES := {JOY_BUTTON_BACK: "view", JOY_BUTTON_START: "menu", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down", JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right"}
const STYLED := ["cross", "circle", "square", "triangle", "view", "menu", "up", "down", "left", "right", "LS", "RS", "LSX", "LSY", "TABS", "MOUSE1", "MOUSE2", "MOUSE3"]


static func apply_settings(s: Dictionary) -> void:
	text_k = [1.0, 1.15, 1.3][clampi(int(s.get("text_size", 0)), 0, 2)]
	motion = 0.0 if s.get("reduce_motion", false) else 1.0
	flash = 0.2 if s.get("reduce_flash", false) else 1.0
	pad_icons = clampi(int(s.get("pad_icons", 0)), 0, 3)
	rev += 1
	var cue: Array = CUES[clampi(int(s.get("colour_cues", 0)), 0, 2)]
	MAGENTA = Color(cue[0])
	AMBER = Color(cue[1])
	CRIMSON = Color(cue[2])
	BAD = Color(cue[3])


## Follows the device in the player's hands. Returns true when it changed.
static func watch_device(event: InputEvent) -> bool:
	var was := using_pad
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.4):
		using_pad = true
		var pad_name := Input.get_joy_name(event.device)
		if pad_name != _pad_name:
			_pad_name = pad_name
			rev += 1
			return true
	elif event is InputEventKey or event is InputEventMouseButton or (event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 3.0):
		using_pad = false
	if was != using_pad:
		rev += 1
	return was != using_pad


## Trigger or stick of whichever pad is pushed furthest; a pad plugged back in may have another number.
static func pad_axis(axis: JoyAxis) -> float:
	var out := 0.0
	for id in Input.get_connected_joypads():
		var v := Input.get_joy_axis(id, axis)
		out = v if absf(v) > absf(out) else out
	return out


static func _faces() -> Array:
	if pad_icons > 0:
		return PAD_FACES[pad_icons - 1]
	var n := _pad_name.to_lower()
	for word: String in ["dualshock", "dualsense", "playstation", "ps3", "ps4", "ps5", "sony"]:
		if n.contains(word):
			return PAD_FACES[1]
	for word: String in ["nintendo", "switch", "joy-con", "joycon"]:
		if n.contains(word):
			return PAD_FACES[2]
	return PAD_FACES[0]


## What the player's own keyboard has printed on the key at this place: KEY_W is Z on a French one.
static func key_at(place: int) -> String:
	# Ctrl, Shift, Esc and the arrows are the same on every layout, and without one the system names them wrongly.
	if (place & KEY_SPECIAL) != 0 or DisplayServer.get_name() == "headless":
		return _key_name(place)
	var name := _key_name(int(DisplayServer.keyboard_get_keycode_from_physical(place)))
	return name if name != "" else _key_name(place)


static func _key_name(code: int) -> String:
	var s := OS.get_keycode_string(code)
	return KEY_NAMES.get(s, s.to_upper().replace(" ", "\u00a0")) # a plain space means two keys


static func keys_at(places: Array) -> String:
	return " ".join(places.map(key_at))


## Glyph token of one InputEvent: what is printed on the key or button.
static func event_token(e: InputEvent) -> String:
	if e is InputEventKey:
		var k := e as InputEventKey
		return key_at(k.physical_keycode) if k.physical_keycode != 0 else _key_name(k.keycode)
	if e is InputEventMouseButton:
		var m: int = (e as InputEventMouseButton).button_index
		return "MOUSE%d" % m
	if e is InputEventJoypadButton:
		var b: int = (e as InputEventJoypadButton).button_index
		if b < 4:
			return _faces()[b]
		var shapes: bool = _faces()[0] == "cross"
		if b in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER] and shapes:
			return "L1" if b == JOY_BUTTON_LEFT_SHOULDER else "R1"
		return PAD_NAMES.get(b, "B%d" % b)
	if e is InputEventJoypadMotion:
		var axis: int = (e as InputEventJoypadMotion).axis
		if axis >= JOY_AXIS_TRIGGER_LEFT:
			var side := "L" if axis == JOY_AXIS_TRIGGER_LEFT else "R"
			return side + ("2" if _faces()[0] == "cross" else "T")
		return "LS" if axis < 2 else "RS"
	return "-"


## Glyph token for an action on the current device, read from the InputMap so it is never wrong.
## Menu pseudo actions: accept, back, nav, adjust, tabs, steer.
static func key_label(action: String) -> String:
	match action:
		"accept": return _faces()[0] if using_pad else "ENTER"
		"back": return _faces()[1] if using_pad else "ESC"
		"nav": return "LS" if using_pad else keys_at([KEY_W, KEY_S])
		"adjust": return "LSX" if using_pad else keys_at([KEY_A, KEY_D])
		"steer": return "LSX" if using_pad else _pair("left", "right")
		"level": return "LSY" if using_pad else _pair("fwd", "brake")
		"tabs": return "TABS" if using_pad else keys_at([KEY_Q, KEY_E])
		"brake": action = "back" # the riding action; plain "back" is the menu's way out
		"look": return "RS" if using_pad else "MOUSE1"
	if not InputMap.has_action(action):
		return action.to_upper()
	for e in InputMap.action_get_events(action):
		if using_pad == (e is InputEventJoypadButton or e is InputEventJoypadMotion):
			# Movement reads better as the stick than as one arm of the d-pad.
			if using_pad and action in ["fwd", "back", "left", "right"]:
				return "RS" if InputMap.action_get_events(action).any(func(x: InputEvent) -> bool: return x is InputEventJoypadMotion and (x as InputEventJoypadMotion).axis in [2, 3]) else "LS"
			return event_token(e)
	# On a pad a tap of the grab button on the ground is the bash.
	if using_pad and action == "attack":
		return key_label("grab")
	return "-"


static func _pair(a: String, b: String) -> String:
	return key_label(a) + " " + key_label(b)


## Font size after the accessibility scale. Headlines already read well and keep their size.
static func fs(size: int) -> int:
	return roundi(maxi(size, MIN_TEXT) * lerpf(text_k, 1.0, clampf((size - 34) / 16.0, 0.0, 1.0)))


static func text_size(s: String, size: int, font: Font = BOLD) -> Vector2:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs(size))


## Largest size up to `size` at which the text fits `width`: names keep inside their card at every text scale.
static func fit(s: String, size: int, width: float, font: Font = BOLD) -> int:
	while size > 16 and text_size(s, size, font).x > width:
		size -= 1
	return size


## Set by tests/play_overlap.gd: every word drawn is noted here, {ci id: [[rect, alpha, word]]}. Null in the game.
static var probe: Variant = null
static var _xf := {}


## draw_set_transform that the probe knows about.
static func xform(ci: CanvasItem, at: Vector2 = Vector2.ZERO, rot: float = 0.0, scale: Vector2 = Vector2.ONE) -> void:
	ci.draw_set_transform(at, rot, scale)
	if probe != null:
		_xf[ci.get_instance_id()] = Transform2D(rot, scale, 0.0, at)


static func _note(ci: CanvasItem, p: Vector2, s: String, size: int, font: Font, alpha: float) -> void:
	var id := ci.get_instance_id()
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	# the ink of the letters, not the line box with its air above and below
	var r := Rect2(p.x, p.y - size * 0.72, w, size * 0.9)
	r = (_xf.get(id, Transform2D.IDENTITY) as Transform2D) * r
	if not (probe as Dictionary).has(id):
		probe[id] = []
	(probe[id] as Array).append([r, alpha, s])


## `pos` is the baseline. align: 0 left, 1 centre, 2 right. Returns the drawn width.
static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color = WHITE, font: Font = BOLD, align: int = 0, shadow: float = 0.7) -> float:
	var w := text_size(s, size, font).x
	size = fs(size)
	var p := Vector2(pos.x - w * 0.5 * align, pos.y)
	if shadow > 0.0:
		ci.draw_string_outline(font, p + Vector2(0, maf(size)), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(4, size / 7), Color(0, 0.01, 0.03, shadow * color.a))
	ci.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	if probe != null and not s.strip_edges().is_empty():
		_note(ci, p, s, size, font, color.a)
	return w


const GLYPH_SIZES: PackedInt32Array = [20, 22, 24, 26, 28, 30, 32, 34, 36, 38, 44, 66]


## Makes the letters of the HUD before play (Main._warm_up). A letter in a size not seen yet is drawn by the processor when it
## is first asked for: up to 6 ms of a frame when a line of tricks changed size in a fight.
static func warm_glyphs(parent: Node) -> void:
	var ci := Control.new()
	parent.add_child(ci)
	ci.draw.connect(func() -> void:
		for size: int in [76, 86, 96, 84, 52]:
			text(ci, Vector2(0, -900), "0123456789,.:$×%-+ ", size, WHITE, NUM)
		for size in GLYPH_SIZES:
			for font: Font in [NUM, BOLD, BODY]:
				text(ci, Vector2(0, -900), "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 .,:;!?'/+-×·$%&()", size, WHITE, font))
	for i in 2:
		await parent.get_tree().process_frame
	ci.queue_free()


static func maf(size: int) -> float:
	return maxf(1.0, size * 0.045)


## Greedy word wrap, returns the lines. Button marks from rich_text() count at their glyph width.
static func wrap(s: String, width: float, size: int, font: Font = BODY) -> PackedStringArray:
	var out: PackedStringArray = []
	var cur := ""
	for word in s.split(" ", false):
		var next := word if cur.is_empty() else cur + " " + word
		if not cur.is_empty() and rich_width(next, size, font) > width:
			out.append(cur)
			cur = word
		else:
			cur = next
	if not cur.is_empty():
		out.append(cur)
	return out


const MARK := "\u0001" ## starts a button mark: MARK action END suffix
const MARK_END := "\u0002"
## Key names mission text is written with, and the action each stands for.
const TEXT_KEYS := {"w": "fwd", "s": "brake", "a": "left", "d": "right", "space": "ollie", "j": "flip", "k": "grab", "l": "grind", "shift": "boost", "ctrl": "manual", "q": "overclock", "e": "attack", "f": "blast", "c": "interact", "l3": "interact", "r": "respawn", "tab": "map", "esc": "pause"}
static var _marks: RegEx


## Turns "[C] / (L3)" and "Hold C:" in game text into marks drawn as the live binding.
static func rich_text(s: String) -> String:
	if not (s.contains("[") or s.begins_with("Hold ")):
		return s
	if _marks == null:
		_marks = RegEx.new()
		_marks.compile("\\[([A-Za-z0-9]+)\\](?:\\s*(?:/|or)\\s*(?:\\([^)]*\\)|LMB|RMB))?|(?<=^Hold )(C|L3)(?=:)")
	var out := ""
	var at := 0
	for m in _marks.search_all(s):
		var key := (m.get_string(1) + m.get_string(2)).to_lower()
		if not TEXT_KEYS.has(key):
			continue
		out += s.substr(at, m.get_start() - at) + MARK + str(TEXT_KEYS[key]) + MARK_END
		at = m.get_end()
	return out + s.substr(at)


static func rich_width(line: String, size: int, font: Font = BODY) -> float:
	return rich(null, Vector2.ZERO, line, size, WHITE, font)


## Draws a line with its button marks. A null canvas only measures.
static func rich(ci: CanvasItem, pos: Vector2, line: String, size: int, color: Color = WHITE, font: Font = BODY, align: int = 0) -> float:
	if not line.contains(MARK):
		return text(ci, pos, line, size, color, font, align) if ci else text_size(line, size, font).x
	if ci and align > 0:
		pos.x -= rich_width(line, size, font) * 0.5 * align
	var h := fs(size) * 1.35
	var x := pos.x
	for part in line.split(MARK):
		var end := part.find(MARK_END)
		if end >= 0:
			var action := part.left(end)
			x += glyph(ci, Vector2(x, pos.y - fs(size) * 0.35), action, h, color) if ci else glyph_width(action, h)
			part = part.substr(end + 1)
		if not part.is_empty():
			x += text(ci, Vector2(x, pos.y), part, size, color, font) if ci else text_size(part, size, font).x
	return x - pos.x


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


static var _box := StyleBoxFlat.new()


static func _cap(ci: CanvasItem, r: Rect2, corners: Vector4, fill: Color, edge: Color, width: int = 2) -> void:
	_box.bg_color = fill
	_box.border_color = edge
	_box.set_border_width_all(width)
	_box.corner_radius_top_left = int(corners.x)
	_box.corner_radius_top_right = int(corners.y)
	_box.corner_radius_bottom_right = int(corners.z)
	_box.corner_radius_bottom_left = int(corners.w)
	ci.draw_style_box(_box, r)


## Key cap or pad button for an action, centred vertically on pos.y, left edge at pos.x. Returns its width.
static func glyph(ci: CanvasItem, pos: Vector2, action: String, h: float = 30.0, color: Color = WHITE) -> float:
	return token(ci, pos, key_label(action), h, color)


static func glyph_width(action: String, h: float = 30.0) -> float:
	return token_width(key_label(action), h)


static func token_width(label: String, h: float = 30.0) -> float:
	if label.contains(" "):
		var sum := -4.0
		for part in label.split(" "):
			sum += token_width(part, h) + 4.0
		return sum
	match label:
		"TABS": return token_width("LB", h) * 2.0 + 4.0
		"LB", "RB", "LT", "RT", "L1", "R1", "L2", "R2": return h * 1.25
		"menu", "view": return h * 1.1
		"MOUSE1", "MOUSE2", "MOUSE3": return h * 0.78
	if label in STYLED or label.length() <= 1:
		return h
	return maxf(h, BOLD.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.56)).x + h * 0.55)


static func token(ci: CanvasItem, pos: Vector2, label: String, h: float = 30.0, color: Color = WHITE) -> float:
	var w := token_width(label, h)
	if label.contains(" "):
		var x := pos.x
		for part in label.split(" "):
			x += token(ci, Vector2(x, pos.y), part, h, color) + 4.0
		return w
	var a := color.a
	var dark := Color(0.04, 0.065, 0.11, 0.95 * a)
	var c := pos + Vector2(w * 0.5, 0)
	var r := Rect2(pos - Vector2(0, h * 0.5), Vector2(w, h))
	var line := maxf(2.0, h * 0.075)
	var size := int(h * 0.56)
	if using_pad and FACE_INK.has(label) or label in ["cross", "circle", "square", "triangle"]:
		var ink := Color(FACE_INK[label], a)
		ci.draw_circle(c, h * 0.5, dark, true, -1.0, true)
		ci.draw_arc(c, h * 0.5 - line * 0.5, 0, TAU, 32, ink, line, true)
		var q := h * 0.19
		match label:
			"cross":
				ci.draw_line(c - Vector2(q, q), c + Vector2(q, q), ink, line * 1.2, true)
				ci.draw_line(c + Vector2(-q, q), c + Vector2(q, -q), ink, line * 1.2, true)
			"circle": ci.draw_arc(c, q * 1.15, 0, TAU, 24, ink, line * 1.2, true)
			"square": outline(ci, PackedVector2Array([c + Vector2(-q, -q), c + Vector2(q, -q), c + Vector2(q, q), c + Vector2(-q, q)]), ink, line * 1.2)
			"triangle": outline(ci, PackedVector2Array([c + Vector2(0, -q * 1.25), c + Vector2(q * 1.2, q * 0.85), c + Vector2(-q * 1.2, q * 0.85)]), ink, line * 1.2)
			_: _letter(ci, c, label, int(h * 0.62), ink)
		return w
	match label:
		"TABS":
			var one := token(ci, pos, "L1" if _faces()[0] == "cross" else "LB", h, color)
			token(ci, pos + Vector2(one + 4.0, 0), "R1" if _faces()[0] == "cross" else "RB", h, color)
		"LB", "L1", "RB", "R1":
			var left := label.begins_with("L")
			_cap(ci, r.grow_individual(0, -h * 0.14, 0, -h * 0.08), Vector4(h * 0.4 if left else h * 0.14, h * 0.14 if left else h * 0.4, h * 0.14, h * 0.14), dark, color, int(line))
			_letter(ci, c + Vector2(0, h * 0.03), label, int(h * 0.48), color)
		"LT", "L2", "RT", "R2":
			_cap(ci, r.grow_individual(-h * 0.08, 0, -h * 0.08, 0), Vector4(h * 0.46, h * 0.46, h * 0.12, h * 0.12), dark, color, int(line))
			_letter(ci, c + Vector2(0, h * 0.08), label, int(h * 0.48), color)
		"L3", "R3":
			# The stick pressed in: one solid cap with its full name, so it is never taken for "move the stick".
			ci.draw_circle(c, h * 0.5, color, true, -1.0, true)
			ci.draw_arc(c, h * 0.41, 0, TAU, 32, Color(INK, a), maxf(1.5, h * 0.04), true)
			_letter(ci, c, label, int(h * 0.46), Color(INK, a))
		"LS", "RS", "LSX", "LSY":
			ci.draw_circle(c, h * 0.5, dark, true, -1.0, true)
			ci.draw_arc(c, h * 0.5 - line * 0.5, 0, TAU, 32, Color(color, a * 0.55), line, true)
			ci.draw_circle(c, h * 0.27, color, true, -1.0, true)
			_letter(ci, c, label.left(1), int(h * 0.4), Color(INK, a))
			var tips: Array = [Vector2.LEFT, Vector2.RIGHT] if label == "LSX" else [Vector2.UP, Vector2.DOWN] if label == "LSY" else [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]
			for d: Vector2 in tips:
				var tip := c + d * h * 0.43
				ci.draw_colored_polygon(PackedVector2Array([tip, tip - d * h * 0.1 + d.orthogonal() * h * 0.09, tip - d * h * 0.1 - d.orthogonal() * h * 0.09]), color)
		"up", "down", "left", "right":
			var arm := h * 0.17
			var reach := h * 0.46
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				var lit: bool = d == {"up": Vector2.UP, "down": Vector2.DOWN, "left": Vector2.LEFT, "right": Vector2.RIGHT}[label]
				var s := d.orthogonal() * arm
				ci.draw_colored_polygon(PackedVector2Array([c, c + d * arm + s, c + d * reach + s, c + d * reach - s, c + d * arm - s]), color if lit else Color(0.36, 0.43, 0.54, a))
		"menu":
			_cap(ci, r.grow_individual(0, -h * 0.12, 0, -h * 0.12), Vector4.ONE * h * 0.38, dark, color, int(line))
			for y: float in [-0.13, 0.0, 0.13]:
				ci.draw_line(c + Vector2(-h * 0.2, y * h), c + Vector2(h * 0.2, y * h), color, line * 0.8)
		"view":
			_cap(ci, r.grow_individual(0, -h * 0.12, 0, -h * 0.12), Vector4.ONE * h * 0.38, dark, color, int(line))
			ci.draw_rect(Rect2(c + Vector2(-h * 0.2, -h * 0.17), Vector2(h * 0.24, h * 0.22)), color, false, line * 0.7)
			ci.draw_rect(Rect2(c + Vector2(-h * 0.04, -h * 0.05), Vector2(h * 0.24, h * 0.22)), color)
		"MOUSE1", "MOUSE2", "MOUSE3":
			_cap(ci, r, Vector4.ONE * w * 0.5, dark, color, int(line))
			var side := -1.0 if label == "MOUSE1" else (1.0 if label == "MOUSE2" else 0.0)
			var pad := line * 1.6
			var lit := Rect2(c.x - (w * 0.5 - pad if side <= 0.0 else -1.0), r.position.y + pad, w * 0.5 - pad - 1.0, h * 0.36)
			if side == 0.0:
				lit = Rect2(c.x - w * 0.1, r.position.y + pad, w * 0.2, h * 0.32)
			_cap(ci, lit, Vector4(w * 0.36 if side < 0.0 else 2.0, w * 0.36 if side > 0.0 else 2.0, 2, 2), color, color, 0)
		_:
			# A key cap: a lip under the face so it reads as a key, not a box.
			_cap(ci, r, Vector4.ONE * h * 0.2, Color(0.32, 0.4, 0.52, a), Color(0, 0, 0, 0), 0)
			_cap(ci, r.grow_individual(0, 0, 0, -h * 0.1), Vector4.ONE * h * 0.2, Color(0.93, 0.96, 1.0, a), Color(0, 0, 0, 0), 0)
			_letter(ci, c - Vector2(0, h * 0.05), label, size, Color(INK, a))
	return w


static func _letter(ci: CanvasItem, c: Vector2, s: String, size: int, color: Color) -> void:
	var w := BOLD.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	ci.draw_string(BOLD, c + Vector2(-w * 0.5, size * 0.355), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
	if probe != null:
		_note(ci, c + Vector2(-w * 0.5, size * 0.355), s, size, BOLD, color.a)


## Quick start, soft stop.
static func ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)


## Frame-rate independent approach; `rate` 28 settles in about 150 ms.
static func glide(from: float, to: float, rate: float, dt: float) -> float:
	var v := lerpf(from, to, 1.0 - exp(-rate * dt))
	return to if absf(v - to) < 0.004 * maxf(1.0, absf(to)) else v


## Row of [glyph] LABEL pairs. hints: Array of [action, label]. align as in text(). Returns width.
static func hint_row(ci: CanvasItem, pos: Vector2, hints: Array, align: int = 0, h: float = 34.0, size: int = 22) -> float:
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


## Number whose digits sit in equal cells, so a running score does not shiver. Returns its width.
static func digits(ci: CanvasItem, pos: Vector2, s: String, size: int, color: Color = WHITE, align: int = 0, shadow: float = 0.7, font: Font = NUM) -> float:
	var cell := text_size("0", size, font).x
	var w := 0.0
	for ch in s:
		w += cell if ch >= "0" and ch <= "9" else text_size(ch, size, font).x
	if ci == null:
		return w
	var x := pos.x - w * 0.5 * align
	for ch in s:
		var own := text_size(ch, size, font).x
		var step := cell if ch >= "0" and ch <= "9" else own
		text(ci, Vector2(x + (step - own) * 0.5, pos.y), ch, size, color, font, 0, shadow)
		x += step
	return w


static func check_mark(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r, -r * 0.05), c + Vector2(-r * 0.25, r * 0.65), c + Vector2(r, -r * 0.7)]), color, maxf(2.5, r * 0.42), true)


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


## A string another system offers as a method or a variable, "" when it does not.
static func supplied(from: Object, key: String) -> String:
	if from == null:
		return ""
	var v: Variant = from.call(key) if from.has_method(key) else from.get(key)
	return v if v is String else ""


## Everyone who is a danger or could be: the "npcs" group, else whoever the crowd is running.
static func npcs(tree: SceneTree) -> Array:
	var out: Array = tree.get_nodes_in_group("npcs")
	if out.is_empty():
		var crowd := tree.get_first_node_in_group("crowd")
		var actors: Variant = crowd.get("actors") if crowd else null
		if actors is Array:
			out = actors
	return out.filter(func(n: Variant) -> bool: return is_instance_valid(n) and n.get("dead") != true and n.get("alive") != false)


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
static func district_map(ci: CanvasItem, turf: Dictionary, simple: bool = false) -> void:
	if simple:
		_simple_map(ci, turf)
		return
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


## Big shapes only, light roads on dark blocks: readable at a glance at speed.
static func _simple_map(ci: CanvasItem, turf: Dictionary) -> void:
	ci.draw_rect(Rect2(-190, -190, 380, 380), Color(0.075, 0.1, 0.155))
	for district: String in ZONES:
		ci.draw_rect(ZONES[district], Color(0.075, 0.1, 0.155).lerp(MAGENTA.lerp(BLUE, float(turf.get(district, 0.0))), 0.26))
	for b in buildings:
		if b.size.x * b.size.y > 90.0:
			ci.draw_rect(b, Color(0.025, 0.036, 0.062))
	ci.draw_rect(Rect2(-130, -170, 10, 340), Color(0.1, 0.36, 0.55))
	for c: float in [-60.0, 60.0]:
		ci.draw_rect(Rect2(c - 8, -170, 16, 340), Color(0.4, 0.49, 0.62))
		ci.draw_rect(Rect2(-170, c - 8, 340, 16), Color(0.4, 0.49, 0.62))


## Small square icon with a letter or symbol: "$" shop, "!" mission, "J" job.
static func pin(ci: CanvasItem, p: Vector2, symbol: String, fill: Color, ink: Color = Color(0.01, 0.03, 0.08), r: float = 10.0) -> void:
	var d := PackedVector2Array([p + Vector2(0, -r * 1.2), p + Vector2(r, -r * 0.1), p + Vector2(0, r * 1.15), p + Vector2(-r, -r * 0.1)])
	ci.draw_colored_polygon(d, fill)
	outline(ci, d, Color(0, 0, 0, 0.75), 2.0)
	if symbol == "✓":
		check_mark(ci, p, r * 0.42, ink)
	else:
		_letter(ci, p, symbol, int(r * 1.35), ink)
