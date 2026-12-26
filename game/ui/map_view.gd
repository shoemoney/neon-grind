extends Control
## The city map: a top-down render of the live world under neon overlays, with pan and zoom.

const Kit := preload("res://ui/ui_kit.gd")
const Rails := preload("res://ui/rail_layer.gd")
const HALF := 170.0 ## metres from the centre to the map edge
const MAX_ZOOM := 4.0
const ART_SIZE := 2048
const LEGEND_H := 78.0
const SHADER := """
shader_type canvas_item;
void fragment() {
	float alpha = COLOR.a;
	vec3 c = texture(TEXTURE, UV).rgb;
	vec3 bloom = textureLod(TEXTURE, UV, 3.6).rgb;
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	float mx = max(c.r, max(c.g, c.b));
	float neon = smoothstep(0.16, 0.5, mx - min(c.r, min(c.g, c.b))) * smoothstep(0.3, 0.75, mx);
	vec3 base = mix(vec3(0.014, 0.026, 0.058), vec3(0.13, 0.2, 0.33), smoothstep(0.02, 0.7, lum));
	// edges drawn harder than the camera saw them: the picture is shown at a third of its size
	float soft = dot(textureLod(TEXTURE, UV, 2.2).rgb, vec3(0.299, 0.587, 0.114));
	vec3 col = base + c * neon * 0.3 + max(bloom - vec3(0.45), vec3(0.0)) * vec3(0.3, 0.45, 0.65) + vec3(0.2, 0.34, 0.55) * (lum - soft) * 1.6;
	COLOR = vec4(col, alpha);
}
"""
## World positions of the skyline landmarks (x, z); those past the edge pin to it.
const LANDMARKS := [["boot", "THE BOOT", Vector2(20, -212)], ["sphere", "SPHERE TOWER", Vector2(-196, -196)], ["tower", "VOSS TOWER", Vector2(196, -196)], ["diamond", "DIAMOND WALL", Vector2(0, 206)], ["statue", "THE STATUE", Vector2(0, 0)]]
## Where a district's plate hangs: on the empty ground beside it, off its border and what is built in it. Between The
## Cut and the middle column there is only room for a word at a time, east of the Plaza for the whole name.
const LABELS := {"Diamond Plaza": Vector2(-79, -12), "The Cut": Vector2(-79, 112), "Razorback Yard": Vector2(118, 36), "Chrome Heights": Vector2(118, -38), "Neon Row": Vector2(-79, -116)}
const STACKED: PackedStringArray = ["Diamond Plaza", "The Cut", "Neon Row"] ## one word to a line

static var art: ImageTexture
static var _art_city := 0

var zoom := 1.0
var focus := Vector2.ZERO
var rows: Array = []
var kind := "!" ## pin symbol of the current tab
var chosen := "": ## id of the highlighted row
	set(v):
		if v != chosen:
			chosen = v
			_over.queue_redraw() # in the same frame: its pin must not stand there twice
var gate := "" ## the mission that opens the highlighted row, when it is locked

var _art := Control.new()
var _wash := Control.new() ## turf colour and its marching border
var _rails: MeshInstance2D = Rails.new()
var _over := Control.new() ## labels, icons, pins, legend: redrawn only when something on them changes
var _live := Control.new() ## the pulsing choice
var _drawn: Array = [] ## what _over last showed
var still_draws := 0 ## for the test
var next_plate := Rect2() ## where "NEXT" was last written
var _follow := ""
var _t := 0.0
var _capturing := false
var _placed: Array[Rect2] = [] ## drawn pins and labels, so the next label finds room


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	_art.material = mat
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for c: CanvasItem in [_art, _wash, _rails, _over, _live]:
		add_child(c)
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
			(c as Control).set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wash.draw.connect(_turf.bind(_wash))
	_live.draw.connect(_draw_live)
	_art.draw.connect(_draw_art)
	_over.draw.connect(_draw_over)


## Whether the picture of this city has been taken.
func ready_for(city: Node) -> bool:
	return city != null and _art_city == city.get_instance_id()


func busy() -> bool:
	return _capturing


## Renders the world once from straight above. Safe to call every frame.
func capture() -> void:
	while _capturing:
		await get_tree().process_frame
	if DisplayServer.get_name() == "headless" or G.city == null or _art_city == G.city.get_instance_id():
		return
	var rails: Variant = G.city.get("rails")
	if rails == null or (rails as Array).is_empty():
		return
	_capturing = true
	var vp := SubViewport.new()
	# Twice the size and halved again: smooth edges without a set of MSAA shaders used nowhere else.
	vp.size = Vector2i(ART_SIZE, ART_SIZE) * 2
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.world_3d = get_viewport().find_world_3d()
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = HALF * 2.0
	cam.far = 900.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 1.0)
	env.ambient_light_energy = 1.3
	cam.environment = env
	cam.position = Vector3(0, 420, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	vp.add_child(cam)
	add_child(vp)
	cam.current = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	_capturing = false
	if img == null or img.is_empty():
		return
	img.convert(Image.FORMAT_RGB8)
	img.shrink_x2()
	img.generate_mipmaps()
	art = ImageTexture.create_from_image(img)
	_art_city = G.city.get_instance_id()


func reset_view() -> void:
	zoom = 1.0
	focus = Vector2.ZERO
	_follow = ""


func _k() -> float:
	return (size.x - LEGEND_H) / (HALF * 2.0) * zoom


## Screen centre of the map, lifted so the legend strip covers no streets.
func _mid() -> Vector2:
	return size * 0.5 - Vector2(0, LEGEND_H * 0.5)


func to_map(w: Vector2) -> Vector2:
	return _mid() + (w - focus) * _k()


func _clamp_focus() -> void:
	var room := HALF * (1.0 - 1.0 / zoom)
	focus = focus.clamp(Vector2(-room, -room), Vector2(room, room))


## `at` in local pixels stays put while the scale changes.
func zoom_by(factor: float, at: Vector2 = Vector2(-1, -1)) -> void:
	var pivot := _mid() if at.x < 0 else at
	var world := focus + (pivot - _mid()) / _k()
	zoom = clampf(zoom * factor, 1.0, MAX_ZOOM)
	focus = world - (pivot - _mid()) / _k()
	_clamp_focus()


func pan(pixels: Vector2) -> void:
	focus += pixels / _k()
	_clamp_focus()


## Id of the row whose marker is under `at`, or "".
func poi_at(at: Vector2) -> String:
	for row: Dictionary in rows:
		if row.has("pos") and to_map(Vector2(row.pos.x, row.pos.z)).distance_to(at) < 18.0:
			return row.id
	return ""


func tick(delta: float) -> void:
	_t += delta
	# A new selection glides into view when zoomed in.
	if chosen != _follow and zoom > 1.01:
		var room := HALF * (1.0 - 1.0 / zoom)
		for row: Dictionary in rows:
			if row.id == chosen and row.has("pos"):
				var want := Vector2(row.pos.x, row.pos.z).clamp(Vector2(-room, -room), Vector2(room, room))
				focus = focus.lerp(want, 1.0 - exp(-10.0 * delta))
				if focus.distance_to(want) < 2.0:
					_follow = chosen
	Kit.city_geo(G.city)
	_rails.refresh()
	_rails.position = to_map(Vector2.ZERO)
	_rails.scale = Vector2.ONE * _k()
	(_rails as Rails).set_scale_px(_k())
	var now := [zoom, focus, size, chosen, kind, rows, str(G.turf), Kit.using_pad, Kit.text_k, Kit.MAGENTA, art, Kit._geo_city, G.player.global_position if is_instance_valid(G.player) else Vector3.ZERO]
	if now != _drawn:
		_drawn = now
		_art.queue_redraw()
		_over.queue_redraw()
	_wash.queue_redraw()
	_live.queue_redraw()


func _draw_art() -> void:
	if art:
		_art.draw_texture_rect(art, Rect2(to_map(Vector2(-HALF, -HALF)), Vector2.ONE * HALF * 2.0 * _k()), false)
	else:
		Kit.xform(_art, to_map(Vector2.ZERO), 0.0, Vector2.ONE * _k())
		Kit.district_map(_art, G.turf)
		Kit.xform(_art)


func _draw_over() -> void:
	var ci := _over
	still_draws += 1
	_placed.clear()
	for row: Dictionary in rows:
		if row.has("pos"):
			var half := Vector2(30, 30) if row.id == chosen else Vector2(18, 20) # the lit one wears a ring
			_placed.append(Rect2(to_map(Vector2(row.pos.x, row.pos.z)) - half, half * 2.0))
	var spots: Variant = G.city.get("marks") if G.city else null
	if spots is Dictionary and (spots as Dictionary).has("shop"):
		_placed.append(Rect2(to_map(Vector2(spots["shop"].x, spots["shop"].z)) - Vector2(62, 20), Vector2(36, 40)))
	if is_instance_valid(G.player):
		_placed.append(Rect2(to_map(Vector2(G.player.global_position.x, G.player.global_position.z)) - Vector2(20, 20), Vector2(40, 40)))
	for l: Array in LANDMARKS:
		var p := to_map(l[2])
		var inside := Rect2(Vector2(90, 30), size - Vector2(180, 122))
		# Zoomed in, a landmark out of view stays out rather than stacking on the frame.
		if zoom > 1.01 and not inside.has_point(p):
			continue
		p = p.clamp(inside.position, inside.end)
		if l[0] == "statue" and (not names_landmarks() or _placed.any(func(o: Rect2) -> bool: return o.grow(20.0).has_point(p))):
			continue
		var named := names_landmarks()
		var tw := Kit.text_size(l[1], 20, Kit.NUM).x if named else 34.0
		var box := _room(Rect2(p - Vector2(tw * 0.5 + 4, 24), Vector2(tw + 8, 74 if named else 48)), [Vector2(100, 0), Vector2(-100, 0), Vector2(0, -80), Vector2(0, 80), Vector2(150, 0), Vector2(-150, 0)])
		p = box.position + Vector2(tw * 0.5 + 4, 24)
		Kit.xform(ci, p, 0.0, Vector2.ONE * (1.0 if named else 0.7))
		_landmark(ci, l[0], Vector2.ZERO)
		Kit.xform(ci)
		if named:
			Kit.text(ci, p + Vector2(0, 42), l[1], 20, Color(0.85, 0.93, 1.0), Kit.NUM, 1, 1.0)
	for d: String in LABELS:
		var fs := int(16 + zoom * 2)
		var share := "%d%% YOURS" % roundi(float(G.turf.get(d, 0.0)) * 100.0)
		var names: PackedStringArray = d.to_upper().split(" ") if d in STACKED else PackedStringArray([d.to_upper()])
		var tw := Kit.text_size(share, 18, Kit.NUM).x
		for n in names:
			tw = maxf(tw, Kit.text_size(n, fs, Kit.NUM).x)
		tw += 14.0
		var line := Kit.fs(fs) + 2.0
		var h := names.size() * line + Kit.fs(18) + 14.0
		var box := _room(Rect2(to_map(LABELS[d]) - Vector2(tw, h) * 0.5, Vector2(tw, h)), [Vector2(0, -30), Vector2(0, 30), Vector2(0, -60), Vector2(0, 60), Vector2(0, 90), Vector2(0, -90)])
		ci.draw_colored_polygon(Kit.panel_points(box, 8), Color(0.006, 0.012, 0.03, 0.78))
		var cx := box.get_center().x
		for k in names.size():
			Kit.text(ci, Vector2(cx, box.position.y + Kit.fs(fs) + 3.0 + k * line), names[k], fs, Kit.WHITE, Kit.NUM, 1, 0.0)
		Kit.text(ci, Vector2(cx, box.end.y - 7.0), share, 18, _turf_ink(float(G.turf.get(d, 0.0))), Kit.NUM, 1, 0.0)
	# Pins never pile up: the open ones first, and one that would lie on another waits for the zoom or its own row.
	var pinned: Array[Vector2] = [] # the lit row and what to do next have their places first; _draw_live puts them there
	for row: Dictionary in rows:
		if row.has("pos") and (row.id == chosen or row.id == next_row().get("id", "")):
			pinned.append(to_map(Vector2(row.pos.x, row.pos.z)))
	var first: Array = rows.filter(func(r: Dictionary) -> bool: return r.get("unlocked", true) and not r.get("done", false))
	for row: Dictionary in first + rows.filter(func(r: Dictionary) -> bool: return not r in first):
		if not row.has("pos") or row.id == chosen or row.id == next_row().get("id", ""):
			continue
		var at := to_map(Vector2(row.pos.x, row.pos.z))
		if pinned.any(func(q: Vector2) -> bool: return q.distance_to(at) < 24.0):
			continue
		pinned.append(at)
		_poi(ci, row, 13.0)
	var marks: Variant = G.city.get("marks") if G.city else null
	if marks is Dictionary and (marks as Dictionary).has("shop"):
		var s: Vector3 = marks["shop"]
		Kit.pin(ci, to_map(Vector2(s.x, s.z)) + Vector2(-44, 0), "$", Kit.WHITE, Kit.BLUE_DEEP, 13.0)
	if is_instance_valid(G.player):
		var p := to_map(Vector2(G.player.global_position.x, G.player.global_position.z))
		var h: Variant = G.player.get("heading")
		var a: float = Vector2(h.x, h.z).angle() if h is Vector3 else -PI / 2
		var arrow := PackedVector2Array([p + Vector2(15, 0).rotated(a), p + Vector2(-10, 11).rotated(a), p + Vector2(-4, 0).rotated(a), p + Vector2(-10, -11).rotated(a)])
		ci.draw_circle(p, 18.0, Color(Kit.BLUE, 0.3))
		ci.draw_colored_polygon(arrow, Kit.BLUE)
		Kit.outline(ci, arrow, Kit.WHITE, 2.0)
	_legend(ci)


## Zoomed out the landmarks are their signs alone: the names would lie over the districts.
func names_landmarks() -> bool:
	return zoom >= 1.5


## The story mission to do now, with a place on this map, or {}.
func next_row() -> Dictionary:
	if kind == "!":
		for row: Dictionary in rows:
			if row.get("unlocked", true) and not row.get("done", false):
				return row if row.has("pos") else {}
	return {}


func _draw_live() -> void:
	_draw_chosen()
	_draw_next() # last of all: nothing lies over what to do next


func _draw_next() -> void:
	var row := next_row()
	if row.is_empty():
		return
	var p := to_map(Vector2(row.pos.x, row.pos.z))
	if not Rect2(Vector2.ZERO, size - Vector2(0, LEGEND_H)).has_point(p):
		return
	if row.id != chosen:
		_poi(_live, row, 20.0)
	var words := "NEXT"
	var tw := Kit.text_size(words, 22, Kit.NUM).x + 24.0
	var high := Kit.fs(22) + 14.0
	# above the pin, else below or beside it: the first of these that covers no district's plate and not him
	var box := Rect2()
	for at: Vector2 in [Vector2(-tw * 0.5, -30.0 - high), Vector2(-tw * 0.5, 30.0), Vector2(30.0, -high * 0.5), Vector2(-30.0 - tw, -high * 0.5), Vector2(-tw * 0.5, -70.0 - high), Vector2(-tw * 0.5, 70.0)]:
		var tried := Rect2(p + at, Vector2(tw, high))
		tried.position.x = clampf(tried.position.x, 4.0, size.x - tw - 4.0)
		if not box.has_area():
			box = tried
		if Rect2(Vector2.ZERO, size - Vector2(0, LEGEND_H)).encloses(tried) and not _placed.any(func(o: Rect2) -> bool: return o.size.x > 39.0 and o.intersects(tried)):
			box = tried
			break
	next_plate = box
	_live.draw_colored_polygon(Kit.panel_points(box, 6), Kit.BLUE)
	Kit.text(_live, Vector2(box.get_center().x, box.end.y - 9.0), words, 22, Kit.INK, Kit.NUM, 1, 0.0)


func _draw_chosen() -> void:
	for row: Dictionary in rows:
		if row.id != chosen or not row.has("pos"):
			continue
		var p := to_map(Vector2(row.pos.x, row.pos.z))
		var pulse := fposmod(_t * 0.9, 1.0)
		_live.draw_arc(p, 24.0 + pulse * 30.0 * Kit.motion, 0, TAU, 40, Color(Kit.WHITE, 1.0 - pulse), 3.0, true)
		_live.draw_arc(p, 27.0, 0, TAU, 32, Kit.WHITE, 3.0, true)
		_poi(_live, row, 19.0)
		if row.get("unlocked", true):
			continue
		var words := "LOCKED" if gate.is_empty() else "AFTER " + gate.to_upper()
		var tw := Kit.text_size(words, 22, Kit.NUM).x + 24.0
		var high := Kit.fs(22) + 14.0
		var box := Rect2(clampf(p.x - tw * 0.5, 4.0, size.x - tw - 4.0), p.y + 34.0 if p.y < size.y * 0.6 else p.y - 34.0 - high, tw, high)
		_live.draw_colored_polygon(Kit.panel_points(box, 6), Color(0.006, 0.012, 0.03, 0.96))
		Kit.outline(_live, Kit.panel_points(box, 6), Kit.SKY, 1.5)
		Kit.text(_live, Vector2(box.get_center().x, box.end.y - 9.0), words, 22, Kit.WHITE, Kit.NUM, 1, 0.0)


## First of the given shifts that touches nothing drawn so far.
func _room(want: Rect2, shifts: Array) -> Rect2:
	var frame := Rect2(Vector2.ZERO, size - Vector2(0, LEGEND_H))
	for s: Vector2 in [Vector2.ZERO] + shifts:
		var r := Rect2(want.position + s, want.size)
		if frame.encloses(r) and not _placed.any(func(o: Rect2) -> bool: return o.intersects(r)):
			_placed.append(r)
			return r
	_placed.append(want)
	return want


func _turf_ink(control: float) -> Color:
	return Kit.MAGENTA.lerp(Color.WHITE, 0.5).lerp(Color("8fd6ff"), control)


## Colour wash per district with a marching dashed border.
func _turf(ci: CanvasItem) -> void:
	for d: String in Kit.ZONES:
		var control: float = G.turf.get(d, 0.0)
		var col := Kit.MAGENTA.lerp(Kit.BLUE, control)
		var z: Rect2 = Kit.ZONES[d]
		var r := Rect2(to_map(z.position), z.size * _k())
		ci.draw_rect(r, Color(col, 0.13))
		var dashes := PackedVector2Array()
		var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			var a: Vector2 = corners[i]
			var b: Vector2 = corners[(i + 1) % 4]
			var len := a.distance_to(b)
			var dir := (b - a) / maxf(len, 1.0)
			var at := fposmod(_t * 18.0, 22.0) - 22.0
			while at < len:
				if at + 13.0 > 0.0:
					dashes.append(a + dir * maxf(at, 0.0))
					dashes.append(a + dir * minf(at + 13.0, len))
				at += 22.0
		ci.draw_multiline(dashes, Color(col, 0.95), 2.5)


func _poi(ci: CanvasItem, row: Dictionary, r: float) -> void:
	var p := to_map(Vector2(row.pos.x, row.pos.z))
	var fill := Kit.BLUE
	var symbol := kind
	if row.get("done", false):
		fill = Kit.WHITE
		symbol = "✓"
	elif not row.get("unlocked", true):
		fill = Color(0.6, 0.68, 0.8)
		symbol = "×"
	Kit.pin(ci, p, symbol, fill, Color(0.01, 0.03, 0.08), r)


func _landmark(ci: CanvasItem, id: String, c: Vector2) -> void:
	var w := Kit.WHITE
	var ink := Color(0.01, 0.03, 0.08, 0.85)
	ci.draw_circle(c, 21.0, ink)
	ci.draw_arc(c, 21.0, 0, TAU, 32, Color(Kit.BLUE, 0.9), 1.5, true)
	match id:
		"boot":
			var pts := PackedVector2Array()
			for p: Vector2 in [Vector2(-7, -13), Vector2(3, -13), Vector2(3, -1), Vector2(12, 4), Vector2(12, 9), Vector2(2, 9), Vector2(-1, 6), Vector2(-5, 9), Vector2(-9, 9), Vector2(-7, -1)]:
				pts.append(c + p)
			ci.draw_colored_polygon(pts, w)
		"sphere":
			ci.draw_line(c + Vector2(0, -1), c + Vector2(-6, 14), w, 2.0, true)
			ci.draw_line(c + Vector2(0, -1), c + Vector2(6, 14), w, 2.0, true)
			ci.draw_arc(c + Vector2(0, -6), 8.0, 0, TAU, 24, w, 2.0, true)
			ci.draw_line(c + Vector2(-8, -6), c + Vector2(8, -6), w, 1.5)
			ci.draw_line(c + Vector2(0, -14), c + Vector2(0, 2), w, 1.5)
		"tower":
			for t: Array in [[11.0, 4.0, 9.0], [8.0, -3.0, 7.0], [5.0, -9.0, 6.0], [1.5, -16.0, 7.0]]:
				ci.draw_rect(Rect2(c + Vector2(-t[0], t[1]), Vector2(t[0] * 2.0, t[2])), w)
		"diamond":
			ci.draw_colored_polygon(Kit.diamond_points(Rect2(c - Vector2(14, 11), Vector2(28, 23))), w)
			Kit.text(ci, c + Vector2(1, 6), "$", 17, Kit.BLUE_DEEP, Kit.NUM, 1, 0.0)
		"statue":
			ci.draw_rect(Rect2(c + Vector2(-9, 8), Vector2(18, 5)), w)
			ci.draw_rect(Rect2(c + Vector2(-5, 3), Vector2(10, 5)), w)
			ci.draw_colored_polygon(Kit.diamond_points(Rect2(c - Vector2(9, 13), Vector2(18, 15))), Kit.BLUE)


## Two rows of three, in columns: every sign has the same air round it.
func _legend(ci: CanvasItem) -> void:
	var r := Rect2(0, size.y - LEGEND_H, size.x, LEGEND_H)
	ci.draw_rect(r, Color(0.006, 0.012, 0.03, 0.9))
	var col := size.x / 3.0
	var entries := [["!", Kit.BLUE, "MISSION"], ["J", Kit.WHITE, "JOB"], ["L", Kit.WHITE, "LINE"], ["$", Kit.WHITE, "SHOP"], ["×", Color(0.6, 0.68, 0.8), "LOCKED"]]
	for i in entries.size():
		var e: Array = entries[i]
		var at := Vector2(col * (i % 3) + 30.0, r.position.y + 21.0 + (i / 3) * 36.0)
		Kit.pin(ci, at, e[0], e[1], Color(0.01, 0.03, 0.08), 14.0)
		Kit.text(ci, at + Vector2(22, 8), e[2], 22, Kit.WHITE, Kit.NUM, 0, 0.0)
	var y := r.position.y + 57.0
	if Kit.using_pad:
		var gx := col * 2.0 + 16.0
		for g: String in ["RS", "LT", "RT"]:
			Kit.token(ci, Vector2(gx, y), g, 28)
			gx += Kit.token_width(g, 28) + 6.0
	else:
		Kit.text(ci, Vector2(col * 2.0 + 16.0, y + 8), "DRAG  WHEEL", 22, Color("7fd4ff"), Kit.NUM, 0, 0.0)
	Kit.outline(ci, PackedVector2Array([Vector2(1, 1), Vector2(size.x - 1, 1), size - Vector2(1, 1), Vector2(1, size.y - 1)]), Color(Kit.BLUE, 0.8), 2.0)
