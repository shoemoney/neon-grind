class_name Markers
extends RefCounted
## Code-mesh visuals for missions: thin holograms that never fill the screen. Meshes and materials are shared.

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
		_mats[key] = m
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
		_mats[key] = m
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

## Side activity: quieter colour, hexagon, no column.
static func side_ring() -> Node3D:
	var n := Node3D.new()
	var dash := _part(n, _dashes(1.0, 0.04, 6, 0.8), holo(QUIET, 0.6), Vector3(0, 0.06, 0))
	dash.name = "dash"
	var token := Node3D.new()
	token.name = "logo"
	token.position.y = 1.3
	n.add_child(token)
	_part(token, _cyl(0.2, 0.05, 6, true), holo(QUIET, 0.6)).rotation.x = PI * 0.5
	return n

## Fixer phone for Street Jobs.
static func phone() -> Node3D:
	var n := Node3D.new()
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
	_part(post, _box(Vector3(0.12, 1.1, 0.12)), Look.mat("metal_dark"), Vector3(0, 0.55, 0))
	_part(post, _box(Vector3(0.52, 0.66, 0.18)), Look.mat("metal_dark"), Vector3(0, 1.38, 0))
	var c := Color("#3CFFB4")
	# lit on both sides and round the edge: from behind it must not read as a black box
	_part(post, _box(Vector3(0.56, 0.05, 0.22)), holo(c, 0.9), Vector3(0, 1.73, 0))
	_part(post, _box(Vector3(0.56, 0.03, 0.22)), holo(c, 0.7), Vector3(0, 1.04, 0))
	for side: float in [1.0, -1.0]:
		_part(post, _box(Vector3(0.42, 0.22, 0.02)), holo(c, 0.9), Vector3(0, 1.55, 0.095 * side)) # screen
		for i in 9: # keypad
			_part(post, _box(Vector3(0.07, 0.045, 0.02)), holo(c, 0.7), Vector3((i % 3 - 1) * 0.11, 1.35 - (i / 3) * 0.09, 0.095 * side))
		_part(post, _box(Vector3(0.02, 0.95, 0.03)), holo(c, 0.7), Vector3(0, 0.52, 0.066 * side)) # strip down the post
	_part(post, _box(Vector3(0.07, 0.34, 0.09)), holo(c, 0.7), Vector3(-0.31, 1.36, 0)) # receiver
	_part(n, _dashes(0.8, 0.03, 10, 0.5), holo(c, 0.7), Vector3(0, 0.06, 0)).name = "dash"
	var l := Label3D.new()
	l.text = "STREET JOBS"
	l.font_size = 48
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = c
	l.position.y = 2.0
	l.visibility_range_end = 25.0
	n.add_child(l)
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

static func beam(c: Color) -> Node3D:
	var n := Node3D.new()
	_part(n, _cyl(0.22, 40.0, 10, false), _beam_mat(c), Vector3(0, 22, 0))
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
