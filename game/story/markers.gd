class_name Markers
extends RefCounted
## Code-mesh visuals for missions: thin holograms that never fill the screen. Meshes and materials are shared.

const Plain := preload("res://look/plain.gd")
const LOGO_GLB := "res://assets/models/statue.glb"
const LOGO_TEX := "res://assets/tex/logo.png"
const QUIET := Color(0.45, 0.66, 0.72)

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}

## Thin-line glow. Energy stays low so bloom cannot fatten it.
static func holo(c: Color, energy: float = 1.2) -> Material:
	var key := "holo%s%s" % [c.to_html(), energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0, 0, 0)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = Plain.tidy(m, true)
	return _mats[key]

## Additive column that is invisible close up and only reads from far away.
static func _beam_mat(c: Color) -> Material:
	var key := "beam" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_color = Color(c.r, c.g, c.b, 0.12)
		m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
		m.distance_fade_min_distance = 6.0
		m.distance_fade_max_distance = 12.0
		_mats[key] = Plain.tidy(m)
	return _mats[key]

static func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _box(size: Vector3) -> Mesh:
	var key := "box%s" % size
	if not _meshes.has(key):
		var b := BoxMesh.new()
		b.size = size
		_meshes[key] = b
	return _meshes[key]

static func _cyl(radius: float, height: float, segments: int, caps: bool) -> Mesh:
	var key := "cyl%s %s %d %s" % [radius, height, segments, caps]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.top_radius = radius
		c.bottom_radius = radius
		c.height = height
		c.radial_segments = segments
		c.rings = 0
		c.cap_top = caps
		c.cap_bottom = caps
		_meshes[key] = c
	return _meshes[key]

## Flat dashed annulus, one mesh.
static func _dashes(radius: float, width: float, count: int, fill: float) -> Mesh:
	var key := "dash%s %s %d %s" % [radius, width, count, fill]
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var inner := radius - width * 0.5
	var outer := radius + width * 0.5
	for i in count:
		for s in 4:
			var a := TAU * (i + fill * s / 4.0) / count
			var b := TAU * (i + fill * (s + 1) / 4.0) / count
			var u := Vector3(cos(a), 0, sin(a))
			var v := Vector3(cos(b), 0, sin(b))
			for p: Vector3 in [u * inner, u * outer, v * outer, u * inner, v * outer, v * inner]:
				st.add_vertex(p)
	_meshes[key] = st.commit()
	return _meshes[key]

## The 3D extruded ShoeMoney logo, `height` metres tall, facing +Z.
static func logo(height: float) -> Node3D:
	var holder := Node3D.new()
	if not ResourceLoader.exists(LOGO_GLB):
		return holder
	var s := height / 5.1
	# the back of the model is a black plate: two copies back to back look right from both sides
	for yaw: float in [0.0, PI]:
		var model: Node3D = (load(LOGO_GLB) as PackedScene).instantiate()
		model.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), Basis(Vector3.UP, yaw) * Vector3(0, -2.5 * s, 0.36 * s))
		holder.add_child(model)
		for mi: Node in model.find_children("*", "GeometryInstance3D", true, false):
			(mi as GeometryInstance3D).visibility_range_end = 70.0
			(mi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return holder

## Story start: thin rotating dashed ring ("dash"), small floating logo ("logo"), far-only light column.
static func ring(c: Color) -> Node3D:
	var n := Node3D.new()
	var dash := _part(n, _dashes(1.5, 0.05, 14, 0.62), holo(c), Vector3(0, 0.06, 0))
	dash.name = "dash"
	_part(n, _dashes(1.25, 0.02, 48, 0.4), holo(c, 0.8), Vector3(0, 0.05, 0))
	var l := logo(0.55)
	l.name = "logo"
	l.position.y = 1.6
	n.add_child(l)
	_part(n, _cyl(0.05, 9.0, 8, false), _beam_mat(c), Vector3(0, 6.5, 0))
	return n

const SIGN_HEIGHT := 2.25 ## over his head: nothing to ride through, and it never covers him
const SIGN_WORDS: Dictionary = {"line": "LEGEND LINE", "score": "SCORE ATTACK"}

## Side activity: quieter colour, no column, and a sign that says what it is: a way with an arrow for a Legend Line,
## a stopwatch for a score attack. turn_sign() keeps it facing the camera and folds it away when he is there.
static func side_ring(kind := "line") -> Node3D:
	var n := Node3D.new()
	var dash := _part(n, _dashes(1.0, 0.04, 6, 0.8), holo(QUIET, 0.6), Vector3(0, 0.06, 0))
	dash.name = "dash"
	var plate := Node3D.new()
	plate.name = "logo"
	plate.position.y = SIGN_HEIGHT
	n.add_child(plate)
	var icon := _part(plate, _icon(kind), _faint(), Vector3(0, 0.68, 0))
	icon.name = "icon"
	icon.visibility_range_end = 45.0
	var word := Label3D.new()
	word.name = "word"
	word.text = SIGN_WORDS[kind]
	word.font_size = 64
	word.pixel_size = 0.0058
	word.outline_size = 22
	word.outline_modulate = Color(0.0, 0.015, 0.03, 0.92)
	word.modulate = Color(0.86, 0.97, 1.0)
	word.visibility_range_end = 32.0
	plate.add_child(word)
	return n

## How much of a sign at `spot` may show, 0..1: soft at the rim of the picture, gone behind the lens and wherever it would lie
## over one of `taken` (people and the skater, in screen pixels, feet to head). `reach` is what it covers in metres: half its width, up, down.
static func room_for(cam: Camera3D, spot: Vector3, reach: Vector3, taken: Array[Rect2]) -> float:
	if cam.is_position_behind(spot):
		return 0.0
	var p := cam.unproject_position(spot)
	var px := absf(cam.unproject_position(spot + cam.global_basis.y).y - p.y)
	var r := Rect2(p.x - reach.x * px, p.y - reach.y * px, reach.x * 2.0 * px, (reach.y + reach.z) * px)
	var view := cam.get_viewport().get_visible_rect().size
	var a := smoothstep(0.0, view.x * 0.05, minf(minf(r.position.x, view.x - r.end.x), minf(r.position.y, view.y - r.end.y)))
	for b in taken:
		if a <= 0.0:
			break
		if b.size.y < 1.2 * px:
			continue # far behind the sign and small: in a busy square there would never be a sign otherwise
		a *= smoothstep(0.0, 24.0, maxf(maxf(b.position.x - r.end.x, r.position.x - b.end.x), maxf(b.position.y - r.end.y, r.position.y - b.end.y)))
	return a

const SIGN_REACH := Vector3(1.2, 1.1, 0.25)
const WORD_REACH := Vector3(1.05, 0.2, 0.2)

## Eases a sign, or the bare word over a phone, towards `a`. Hidden at 0.
static func fade_sign(sign_: Node3D, a: float, dt: float) -> void:
	var now := move_toward(float(sign_.get_meta(&"a", 0.0)), a, dt * 5.0)
	sign_.set_meta(&"a", now)
	sign_.visible = now > 0.01 and (sign_ is Label3D or sign_.visible)
	var word := (sign_ if sign_ is Label3D else sign_.get_node(^"word")) as Label3D
	word.modulate.a = now
	word.outline_modulate.a = 0.92 * now
	if sign_ != word:
		((sign_.get_node(^"icon") as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.a = 0.85 * now

## The beam's own shader, so nothing is compiled for it; one each, because each sign fades alone.
static func _faint() -> Material:
	var m: StandardMaterial3D = _beam_mat(Color(0.8, 0.95, 1.0)).duplicate()
	m.distance_fade_min_distance = 0.0
	m.distance_fade_max_distance = 0.01
	return m

## Keeps a sign over its ring whatever the ring's scale, turned to the camera. Gone within two metres of him, and before it fills the lens.
static func turn_sign(ring_: Node3D, eye: Vector3, him: Vector3) -> void:
	var plate := ring_.get_node_or_null(^"logo") as Node3D
	if plate == null:
		return
	var k := smoothstep(2.0, 4.0, him.distance_to(ring_.global_position)) * smoothstep(3.5, 6.5, eye.distance_to(ring_.global_position + Vector3.UP * SIGN_HEIGHT))
	plate.visible = k > 0.02
	if not plate.visible:
		return
	var size := ring_.scale.x
	plate.position.y = SIGN_HEIGHT / size
	var to := eye - ring_.global_position
	plate.basis = Basis(Vector3.UP, atan2(to.x, to.z) - ring_.global_rotation.y).scaled(Vector3.ONE * k / size)

## Thin strokes in the plane that faces +Z, about 0.7 m tall.
static func _icon(kind: String) -> Mesh:
	var key := "icon_" + kind
	if _meshes.has(key):
		return _meshes[key]
	var strokes: Array[PackedVector2Array] = []
	if kind == "score":
		var dial := PackedVector2Array()
		for i in 25:
			dial.append(Vector2.from_angle(TAU * i / 24.0) * 0.27)
		strokes = [dial, PackedVector2Array([Vector2(0, 0.27), Vector2(0, 0.38)]), PackedVector2Array([Vector2(-0.09, 0.38), Vector2(0.09, 0.38)]),
			PackedVector2Array([Vector2.ZERO, Vector2(0.11, 0.15)]), PackedVector2Array([Vector2.ZERO, Vector2(0, 0.08)])]
	else:
		var way := PackedVector2Array()
		for i in 21:
			var u := i / 20.0
			way.append(Vector2(lerpf(-0.38, 0.3, u), sin(u * TAU * 0.9) * 0.13 + lerpf(-0.16, 0.2, u)))
		var tip := way[-1]
		var on := (tip - way[-3]).normalized()
		var start := PackedVector2Array()
		for i in 13:
			start.append(way[0] + Vector2.from_angle(TAU * i / 12.0) * 0.06)
		strokes = [way, PackedVector2Array([tip + on.rotated(2.5) * 0.2, tip + on * 0.05, tip + on.rotated(-2.5) * 0.2]), start]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.BACK)
	for line: PackedVector2Array in strokes:
		for i in line.size() - 1:
			var along := (line[i + 1] - line[i]).normalized() * 0.032
			var a := line[i] - along * 0.5
			var b := line[i + 1] + along * 0.5
			var side := along.orthogonal()
			for p: Vector2 in [a - side, b + side, a + side, a - side, b - side, b + side]:
				st.add_vertex(Vector3(p.x, p.y, 0))
	_meshes[key] = st.commit()
	return _meshes[key]

## The phone keeps out of a fight: with somebody after him near by its lights go out, closer still it folds into the
## ground and offers no job (Missions asks by where it stands, so it stands SUNK below its place), and comes back when
## they are done.
class Booth extends Node3D:
	const RANGE := 14.0 ## metres; the reach of a fight, as the camera counts it
	const DARK := 26.0 ## and this near it goes dark, so that nothing bright stands behind the brawl
	const SUNK := 10.0 ## below the 4 m of Missions.near()
	const QUIET_TIME := 1.5 ## seconds of peace before it comes back
	const FOLD := 5.0 ## per second
	var shut := false
	var fold := 0.0 ## 0 standing, 1 gone
	var _quiet := 0.0
	var dark := false
	var _calm := 0.0

	func _process(delta: float) -> void:
		step(delta / maxf(Engine.time_scale, 0.05))

	func step(delta: float) -> void:
		var fight := _engaged(RANGE)
		var near := fight or _engaged(DARK)
		_calm = 0.0 if near else _calm + delta
		dark = near or dark and _calm < QUIET_TIME
		(get_node(^"post/lamps") as Node3D).visible = not dark
		(get_node(^"light") as Node3D).visible = not dark
		_quiet = 0.0 if fight else _quiet + delta
		var want := fight or shut and _quiet < QUIET_TIME
		if want != shut:
			shut = want
			position.y += -SUNK if shut else SUNK
		if not shut and fold <= 0.0:
			return
		fold = move_toward(fold, 1.0 if shut else 0.0, delta * FOLD)
		# the pieces stay where the phone stood while they shrink into the ground
		var left := 1.0 - smoothstep(0.0, 1.0, fold)
		visible = left > 0.0
		for part: Node3D in [get_node(^"post"), get_node(^"light"), get_node(^"dash"), get_node(^"word")]:
			part.position.y = float(part.get_meta("y")) * left + (SUNK if shut else 0.0)
			part.scale = Vector3.ONE * maxf(0.001, left)

	func _engaged(reach: float) -> bool:
		var crowd := get_tree().get_first_node_in_group("crowd") if is_inside_tree() else null
		var list: Variant = crowd.get("actors") if crowd else null
		if not list is Array:
			return false
		var here := global_position + Vector3.UP * (SUNK if shut else 0.0)
		for a: Variant in list:
			if not is_instance_valid(a) or not a is Node3D or a.get("alive") == false:
				continue
			var kind: Variant = a.get("kind")
			var hostile: Variant = a.get("hostile")
			if not (bool(hostile) if hostile != null else str(kind) in ["thug", "enforcer", "boss", "drone"]):
				continue
			# (0 is Gangster.IDLE: standing about, not after anybody)
			if a.get("mode") != 0 and (a as Node3D).global_position.distance_to(here) < reach:
				return true
		return false


## Fixer phone for Street Jobs.
static func phone() -> Node3D:
	var n := Booth.new()
	# the camera keeps clear of the post. Slim enough for Skater._is_post(): he slips round it and rides on
	var body := StaticBody3D.new()
	body.name = "body"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var round_ := CylinderShape3D.new()
	round_.radius = 0.12
	round_.height = 1.75
	shape.shape = round_
	shape.position.y = 0.875
	body.add_child(shape)
	n.add_child(body)
	var post := Node3D.new()
	post.name = "post"
	post.add_to_group("occluders")
	n.add_child(post)
	var steel: Material = Look.mat("metal_dark")
	# a slim post on a foot plate, the housing on top of it under a little hood
	_part(post, _cyl(0.17, 0.04, 10, true), steel, Vector3(0, 0.02, 0))
	_part(post, _cyl(0.045, 1.05, 8, true), steel, Vector3(0, 0.55, 0))
	_part(post, _box(Vector3(0.32, 0.46, 0.15)), _case(Color(0.09, 0.17, 0.19)), Vector3(0, 1.3, 0))
	var hood := _part(post, _box(Vector3(0.37, 0.035, 0.27)), _case(Color(0.05, 0.08, 0.09)), Vector3(0, 1.56, 0.02))
	hood.rotation.x = 0.16
	# screen and keys are lit from behind: in the dark a black box on a post is not a telephone
	var glass := holo(Color("#3CFFB4"), 0.32)
	var key := holo(Color("#9CFFDA"), 0.75)
	for side: float in [1.0, -1.0]:
		_part(post, _box(Vector3(0.23, 0.14, 0.012)), glass, Vector3(0, 1.42, 0.078 * side))
		_part(post, _box(Vector3(0.17, 0.15, 0.012)), _case(Color(0.16, 0.18, 0.2)), Vector3(-0.02, 1.215, 0.078 * side))
		for i in 12:
			_part(post, _box(Vector3(0.035, 0.024, 0.012)), key, Vector3((i % 3 - 1) * 0.047 - 0.02, 1.265 - (i / 3) * 0.033, 0.086 * side))
	# the handset on its hook and the curl of its cord
	_part(post, _box(Vector3(0.055, 0.21, 0.07)), steel, Vector3(0.195, 1.3, 0.02))
	for y: float in [1.4, 1.2]:
		_part(post, _box(Vector3(0.075, 0.055, 0.085)), steel, Vector3(0.2, y, 0.02))
	for i in 9:
		_part(post, _cyl(0.022, 0.012, 6, false), steel, Vector3(0.2 - i * 0.011, 1.15 - sin(i / 8.0 * PI) * 0.17 - i * 0.002, 0.03))
	# what is lit: a few lines of text, one call key and a lens over the screen
	var c := Color("#3CFFB4")
	var lamps := Node3D.new()
	lamps.name = "lamps"
	post.add_child(lamps)
	for side: float in [1.0, -1.0]:
		for i in 3:
			_part(lamps, _box(Vector3([0.17, 0.12, 0.15][i], 0.016, 0.006)), holo(c, 2.2), Vector3([0.0, -0.025, -0.01][i] * side, 1.465 - i * 0.042, 0.086 * side))
		_part(lamps, _box(Vector3(0.04, 0.045, 0.014)), holo(c, 1.4), Vector3(0.09 * side, 1.17, 0.08 * side))
		_part(lamps, _box(Vector3(0.24, 0.008, 0.012)), holo(c, 0.7), Vector3(0, 1.085, 0.078 * side))
	# the thin light he finds it by: a whip aerial and a hair of a beam over it, gone when he is close
	var light := Node3D.new()
	light.name = "light"
	n.add_child(light)
	_part(light, _cyl(0.008, 0.45, 5, false), holo(c, 0.6), Vector3(0.11, 1.8, -0.02))
	_part(light, _box(Vector3(0.05, 0.05, 0.05)), holo(c, 3.0), Vector3(0.11, 2.05, -0.02))
	_part(light, _cyl(0.05, 9.0, 6, false), _thread(c), Vector3(0.11, 6.6, -0.02))
	_part(n, _dashes(0.55, 0.02, 10, 0.5), holo(c, 0.45), Vector3(0, 0.06, 0)).name = "dash"
	var l := Label3D.new()
	l.text = "STREET JOBS"
	l.name = "word"
	l.font_size = 64
	l.pixel_size = 0.0038
	l.outline_size = 22
	l.outline_modulate = Color(0.0, 0.03, 0.02, 0.92)
	l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	l.modulate = c
	l.position.y = 1.86
	l.visibility_range_end = 26.0
	n.add_child(l)
	for part: Node3D in [post, light, n.get_node(^"dash"), l]:
		part.set_meta("y", part.position.y)
	return n

## Painted metal, glass, keys: things the street lights, not things that shine.
static func _case(c: Color) -> Material:
	var key := "case" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = 0.5
		m.roughness = 0.35
		_mats[key] = Plain.tidy(m)
	return _mats[key]

## The phone's beam: stronger than a mission's column for being a hair wide, and gone within ten metres.
static func _thread(c: Color) -> Material:
	var key := "thread" + c.to_html()
	if not _mats.has(key):
		var m: StandardMaterial3D = _beam_mat(c).duplicate()
		m.albedo_color = Color(c.r, c.g, c.b, 0.7)
		m.distance_fade_min_distance = 8.0
		m.distance_fade_max_distance = 16.0
		_mats[key] = m
	return _mats[key]

## A gold strip on both sides of a rail and arrows on the ground beside it that say which way it runs.
static func rail_light(r: Rail) -> Node3D:
	var n := Node3D.new()
	var steps := maxi(1, ceili(r.length / 2.0))
	for k in steps:
		var a := r.sample(r.length * k / steps)
		var b := r.sample(r.length * (k + 1) / steps)
		var side := (b - a).cross(Vector3.UP).normalized() * 0.075
		for s: float in [1.0, -1.0]:
			var strip := _part(n, _box(Vector3(0.03, 0.05, 1.0)), holo(Color("#FFC93C"), 2.6))
			strip.transform = Transform3D(Basis.looking_at(b - a).scaled_local(Vector3(1, 1, a.distance_to(b))), (a + b) * 0.5 + side * s + Vector3.DOWN * 0.03)
	return n

## Small spinning collectible coin with the logo on both faces.
static func coin() -> Node3D:
	var n := Node3D.new()
	if not _mats.has("coin"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.62, 0.7)
		m.metallic = 0.9
		m.roughness = 0.25
		m.emission_enabled = true
		m.emission = Color("#19B5FF")
		m.emission_energy_multiplier = 0.25
		_mats["coin"] = m
		var f := StandardMaterial3D.new()
		f.albedo_texture = load(LOGO_TEX)
		f.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		f.emission_enabled = true
		f.emission_texture = f.albedo_texture
		f.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		f.emission = Color.WHITE
		f.emission_energy_multiplier = 0.6
		_mats["coin_face"] = f
		var q := QuadMesh.new()
		q.size = Vector2(0.46, 0.46)
		_meshes["coin_face"] = q
	_part(n, _cyl(0.3, 0.06, 20, true), _mats["coin"]).rotation.x = PI * 0.5
	for side: float in [1.0, -1.0]:
		var face := _part(n, _meshes["coin_face"], _mats["coin_face"], Vector3(0, 0, 0.032 * side))
		face.rotation.y = 0.0 if side > 0.0 else PI
	for c: GeometryInstance3D in n.get_children():
		c.visibility_range_end = 90.0
	return n

## A gold hoop round a coin.
static func edge(coin_: Node3D) -> void:
	var hoop := _part(coin_, _dashes(0.36, 0.05, 1, 1.0), holo(Color("#FFC93C"), 2.4))
	hoop.rotation.x = PI * 0.5
	hoop.visibility_range_end = 110.0

static func beam(c: Color) -> Node3D:
	var n := Node3D.new()
	_part(n, _cyl(0.22, 40.0, 10, false), _beam_mat(c), Vector3(0, 22, 0))
	return n

## On the ground before a wall: ride through this and the paint takes. Unlike the beam it stays when he is close.
static func reach(c: Color, radius: float) -> Node3D:
	var n := Node3D.new()
	_part(n, _dashes(radius, 0.09, 22, 0.6), holo(c), Vector3(0, 0.07, 0))
	_part(n, _dashes(radius * 0.55, 0.05, 14, 0.5), holo(c), Vector3(0, 0.07, 0))
	return n

## Neon checkpoint arch, 7 m wide, opening faces local Z.
static func arch(c: Color) -> Node3D:
	var n := Node3D.new()
	var mat := holo(c, 1.5)
	for side: float in [-3.5, 3.5]:
		_part(n, _box(Vector3(0.1, 2.5, 0.1)), mat, Vector3(side, 1.25, 0))
	var segs := 16
	for i in segs:
		var a := PI * i / segs
		var b := PI * (i + 1) / segs
		var p := Vector3(cos(a) * 3.5, 2.5 + sin(a) * 2.0, 0)
		var q := Vector3(cos(b) * 3.5, 2.5 + sin(b) * 2.0, 0)
		var mi := _part(n, _box(Vector3(1.0, 0.1, 0.1)), mat, (p + q) * 0.5)
		mi.rotation.z = atan2(q.y - p.y, q.x - p.x)
		mi.scale.x = p.distance_to(q) + 0.04
	return n

static func bag() -> Node3D:
	var n := Node3D.new()
	var s := SphereMesh.new()
	s.radius = 0.28
	s.height = 0.5
	var m := holo(Color("#C89A2C"), 0.7)
	_part(n, s, m)
	_part(n, _box(Vector3(0.15, 0.18, 0.15)), m, Vector3(0, 0.3, 0))
	var l := Label3D.new()
	l.text = "$"
	l.font_size = 96
	l.pixel_size = 0.005
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 0.75
	l.modulate = Color("#7CFF8A")
	n.add_child(l)
	return n

static func crate_mesh(parent: Node3D) -> void:
	_part(parent, _box(Vector3(1.2, 1.2, 1.2)), Look.mat("ramp_ply"), Vector3(0, 0.6, 0))
	for y: float in [0.1, 1.1]:
		_part(parent, _box(Vector3(1.24, 0.04, 1.24)), holo(Color("#FF2E88"), 1.0), Vector3(0, y, 0))

## Stand-in wall spray for cities without set_tag(). Faces +Z.
static func tag(painted: bool) -> Node3D:
	var n := Node3D.new()
	var c := Color("#19B5FF") if painted else Color("#FF2E88")
	for y: float in [-0.9, 0.9]:
		_part(n, _box(Vector3(3.0, 0.05, 0.03)), holo(c), Vector3(0, y, 0.06))
	var l := Label3D.new()
	l.text = "$HOE MONEY" if painted else "RAZORBACKS"
	l.font_size = 96
	l.pixel_size = 0.0045
	l.outline_size = 16
	l.modulate = c
	l.position.z = 0.08
	n.add_child(l)
	return n
