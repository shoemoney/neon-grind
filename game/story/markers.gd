class_name Markers
extends RefCounted
## Code-mesh visuals for missions. Meshes and materials are shared.

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}

static func neon(c: Color, energy: float = 2.5) -> Material:
	var key := "%s_%s" % [c.to_html(), energy]
	if not _mats.has(key):
		_mats[key] = Look.neon(c, energy)
	return _mats[key]

static func _beam_mat(c: Color) -> Material:
	var key := "beam_" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(c.r, c.g, c.b, 0.1)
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

static func _diamond_mesh() -> Mesh:
	if not _meshes.has("diamond"):
		var s := SphereMesh.new()
		s.radius = 0.45
		s.height = 1.1
		s.radial_segments = 4
		s.rings = 1
		_meshes["diamond"] = s
	return _meshes["diamond"]

static func diamond(c: Color) -> Node3D:
	var n := Node3D.new()
	_part(n, _diamond_mesh(), neon(c, 2.0))
	var l := Label3D.new()
	l.text = "$"
	l.font_size = 96
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = false
	l.position.y = 0.85
	l.modulate = Color.WHITE
	n.add_child(l)
	return n

## Start ring with a floating logo. The logo is child "logo" so it can spin.
static func ring(c: Color) -> Node3D:
	var n := Node3D.new()
	if not _meshes.has("ring"):
		var t := TorusMesh.new()
		t.inner_radius = 2.2
		t.outer_radius = 2.5
		_meshes["ring"] = t
	_part(n, _meshes["ring"], neon(c), Vector3(0, 0.12, 0))
	var logo := diamond(c)
	logo.name = "logo"
	logo.position.y = 2.2
	n.add_child(logo)
	return n

static func beam(c: Color) -> Node3D:
	var n := Node3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.6
	cyl.bottom_radius = 0.6
	cyl.height = 60.0
	cyl.cap_top = false
	cyl.cap_bottom = false
	_part(n, cyl, _beam_mat(c), Vector3(0, 30, 0))
	return n

## Neon checkpoint arch, 7 m wide, opening faces local Z.
static func arch(c: Color) -> Node3D:
	var n := Node3D.new()
	var mat := neon(c, 3.0)
	for side: float in [-3.5, 3.5]:
		_part(n, _box(Vector3(0.25, 2.5, 0.25)), mat, Vector3(side, 1.25, 0))
	var segs := 10
	for i in segs:
		var a := PI * (float(i) + 0.5) / segs
		var mi := _part(n, _box(Vector3(0.25, PI * 3.5 / segs + 0.05, 0.25)), mat, Vector3(cos(a) * 3.5, 2.5 + sin(a) * 2.0, 0))
		mi.rotation.z = atan2(sin(a) * 3.5, cos(a) * 2.0)
	return n

static func bag() -> Node3D:
	var n := Node3D.new()
	var s := SphereMesh.new()
	s.radius = 0.4
	s.height = 0.7
	_part(n, s, neon(Color("#FFC93C"), 1.4))
	_part(n, _box(Vector3(0.22, 0.25, 0.22)), neon(Color("#FFC93C"), 1.4), Vector3(0, 0.45, 0))
	var l := Label3D.new()
	l.text = "$"
	l.font_size = 128
	l.pixel_size = 0.006
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = 1.1
	l.modulate = Color("#7CFF8A")
	n.add_child(l)
	return n

static func crate_mesh(parent: Node3D) -> void:
	_part(parent, _box(Vector3(1.2, 1.2, 1.2)), Look.mat("ramp_ply"), Vector3(0, 0.6, 0))
	for y: float in [0.1, 1.1]:
		_part(parent, _box(Vector3(1.26, 0.08, 1.26)), neon(Color("#FF2E88"), 1.6), Vector3(0, y, 0))

## Wall spray spot facing +Z. Magenta until painted, then ours.
static func tag(painted: bool) -> Node3D:
	var n := Node3D.new()
	var c := Color("#19B5FF") if painted else Color("#FF2E88")
	var mat := neon(c, 2.0)
	for y: float in [-0.9, 0.9]:
		_part(n, _box(Vector3(3.0, 0.1, 0.04)), mat, Vector3(0, y, 0.06))
	var l := Label3D.new()
	l.text = "$HOE MONEY" if painted else "RAZORBACKS"
	l.font_size = 96
	l.pixel_size = 0.0045
	l.outline_size = 16
	l.modulate = c
	l.position.z = 0.08
	n.add_child(l)
	return n
