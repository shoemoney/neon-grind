extends RefCounted
## What a night contest puts up for its crowd: a deck of steel and birch on scaffolding with a lit nose, the crew's name, a
## lamp mast at each end that lights the people and two flags over it. It stands where the camera looks, over the riding.

const BLUE := Color("19b5ff")
const GOLD := Color("ffc93c")
const DEEP := 2.6 ## front to back
const STEP := 0.45 ## the back row stands this much higher
## Where eleven people stand, two loose rows: x as a share of the width, up from the deck, z towards the front (+z looks
## at the riding)
const PLACES: Array = [[-0.42, 0.0, 0.53], [-0.25, 0.0, 0.56], [-0.08, 0.0, 0.38], [0.09, 0.0, 0.62], [0.26, 0.0, 0.46], [0.43, 0.0, 0.45],
	[-0.34, 0.45, -0.49], [-0.17, 0.45, -0.51], [0.0, 0.45, -0.6], [0.17, 0.45, -0.71], [0.34, 0.45, -0.73]]


## The place of person `k` of a stand [x, ground, z, yaw, deck height, width].
static func place(st: Array, k: int) -> Vector3:
	var p: Array = PLACES[k]
	return Vector3(st[0], st[1], st[2]) + Basis(Vector3.UP, st[3]) * Vector3(float(p[0]) * float(st[5]), 0, p[2]) + Vector3.UP * (float(st[4]) + float(p[1]))


static var _mats: Dictionary = {}


static func _mat(color: Color, rough: float, metal: float = 0.0, glow: float = 0.0) -> StandardMaterial3D:
	var key := [color, rough, metal, glow]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	_mats[key] = m
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


## Boxes of one material are one mesh in the end (_merge): a stand is a handful of draws, not fifty.
static func _box(body: Node3D, size: Vector3, at: Vector3, mat: Material, solid: bool = false) -> void:
	var box := BoxMesh.new()
	box.size = size
	var tools: Dictionary = body.get_meta("tools", {})
	if not tools.has(mat):
		tools[mat] = SurfaceTool.new()
	(tools[mat] as SurfaceTool).append_from(box, 0, Transform3D(Basis(), at))
	body.set_meta("tools", tools)
	if solid:
		var shape := CollisionShape3D.new()
		var cube := BoxShape3D.new()
		cube.size = size
		shape.shape = cube
		shape.position = at
		body.add_child(shape)


## A deck on scaffolding, high enough to ride under: only the four legs and the deck itself are solid, so nobody gets
## caught in it. [x, y of the ground, z, yaw, deck height, width]
static func build(parent: Node, st: Array) -> Node3D:
	var body := StaticBody3D.new()
	body.name = "CrowdStand"
	body.add_to_group("crowd_stand")
	body.position = Vector3(st[0], st[1], st[2])
	body.rotation.y = st[3]
	parent.add_child(body)
	var up: float = st[4]
	var wide: float = st[5]
	var birch := ShaderMaterial.new()
	birch.shader = load("res://world/parks/birch.gdshader")
	birch.set_shader_parameter("wood", Color(0.78, 0.62, 0.44))
	var steel := _mat(Color(0.13, 0.14, 0.17), 0.45, 0.7)
	var dark := _mat(Color(0.02, 0.03, 0.05), 0.9)
	var half := DEEP * 0.5
	_box(body, Vector3(wide, 0.14, DEEP), Vector3(0, up - 0.07, 0), birch, true)
	_box(body, Vector3(wide, STEP, 1.1), Vector3(0, up + STEP * 0.5, -half + 0.55), birch, true)
	_box(body, Vector3(wide, 0.09, 0.05), Vector3(0, up - 0.07, half + 0.025), _mat(BLUE, 0.4, 0.0, 1.8))
	_box(body, Vector3(wide, 0.06, 0.04), Vector3(0, up + STEP - 0.04, -half + 1.12), _mat(GOLD, 0.4, 0.0, 1.8))
	for x: float in [-1.0, 1.0]:
		var lx := x * (wide * 0.5 - 0.1)
		for z: float in [-1.15, 1.15]:
			_box(body, Vector3(0.14, up, 0.14), Vector3(lx, up * 0.5, z), steel, true)
		for slope: float in [-1.0, 1.0]:
			var brace := Basis(Vector3.RIGHT, slope * atan2(up, 2.3))
			_tilted(body, Vector3(0.05, 0.05, Vector2(up, 2.3).length()), Transform3D(brace, Vector3(lx, up * 0.5, 0)), steel)
	# the front rail, waist high: somebody to lean on it, and a line that puts the people behind it in the round
	_box(body, Vector3(wide, 0.06, 0.08), Vector3(0, up + 1.02, half - 0.05), steel)
	for i in 5:
		_box(body, Vector3(0.05, 1.0, 0.05), Vector3((i / 4.0 - 0.5) * (wide - 0.1), up + 0.5, half - 0.05), steel)
	# the back: rail and a dark screen that the people stand out against
	var high := up + STEP
	_box(body, Vector3(wide, 1.05, 0.06), Vector3(0, high + 0.52, -half - 0.02), dark, true)
	_box(body, Vector3(wide, 0.07, 0.07), Vector3(0, high + 1.08, -half), _mat(BLUE, 0.4, 0.0, 1.6))
	# the name hangs under the front edge and stands over the back rail
	_box(body, Vector3(wide * 0.62, 0.62, 0.04), Vector3(0, up - 0.45, half - 0.02), dark)
	_sign(body, Vector3(0, up - 0.45, half + 0.02), 120)
	_sign(body, Vector3(0, high + 1.5, -half + 0.02), 150)
	for side: float in [-1.0, 1.0]:
		var x := side * (wide * 0.5 + 0.1)
		_box(body, Vector3(0.1, 2.6, 0.1), Vector3(x, high + 1.3, -half + 0.05), steel)
		_box(body, Vector3(0.42, 0.24, 0.16), Vector3(x, high + 2.6, -half + 0.15), steel)
		_box(body, Vector3(0.36, 0.18, 0.02), Vector3(x, high + 2.6, -half + 0.24), _mat(Color(1.0, 0.86, 0.62), 0.5, 0.0, 6.0))
		var lamp := SpotLight3D.new()
		# a key from one mast and a cool fill from the other: two the same lit everybody flat, like a poster
		lamp.light_color = Color(1.0, 0.84, 0.62) if side < 0.0 else Color(0.45, 0.68, 1.0)
		lamp.light_energy = 1.15 if side < 0.0 else 0.35
		lamp.spot_range = 7.0
		lamp.spot_angle = 50.0
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 50.0
		lamp.distance_fade_length = 10.0
		body.add_child(lamp)
		lamp.look_at_from_position(body.to_global(Vector3(x * 0.8, high + 2.6, half + 0.6)), body.to_global(Vector3(x * 0.3, up + 1.2, -0.3)))
		flag(body, Vector3(x, high + 3.0, -half + 0.05), side, BLUE if side < 0.0 else GOLD)
	_merge(body)
	return body


static func _tilted(body: Node3D, size: Vector3, at: Transform3D, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var tools: Dictionary = body.get_meta("tools", {})
	if not tools.has(mat):
		tools[mat] = SurfaceTool.new()
	(tools[mat] as SurfaceTool).append_from(box, 0, at)
	body.set_meta("tools", tools)


static func _merge(body: Node3D) -> void:
	var tools: Dictionary = body.get_meta("tools", {})
	for mat: Material in tools:
		var mesh := MeshInstance3D.new()
		mesh.mesh = (tools[mat] as SurfaceTool).commit()
		mesh.material_override = mat
		mesh.visibility_range_end = 160.0
		body.add_child(mesh)
	body.remove_meta("tools")


static func _sign(body: Node3D, at: Vector3, size: int = 110, text: String = "SHOE CREW") -> void:
	for turn: float in [0.0, PI]:
		var l := Label3D.new()
		l.text = text
		l.font_size = size
		l.pixel_size = 0.0055
		l.modulate = Color(1.0, 0.82, 0.35) * 1.25
		l.outline_modulate = Color(0.0, 0.35, 0.65)
		l.outline_size = 22
		l.double_sided = false
		l.shaded = false
		l.position = at + Vector3(0, 0, 0.0 if turn == 0.0 else -0.09)
		l.rotation.y = turn
		body.add_child(l)


static var _cloth: Shader
static var _logo: Texture2D


## A flag large enough to read from across the park: the game's own logo, waving. Works without any bought file.
static func flag(parent: Node3D, at: Vector3, side: float, back: Color) -> void:
	if _cloth == null:
		_cloth = Shader.new()
		_cloth.code = """shader_type spatial;
render_mode cull_disabled, unshaded;
uniform sampler2D logo : source_color;
uniform vec3 back : source_color;
uniform float side = 1.0;
void vertex() {
	float free = side > 0.0 ? UV.x : 1.0 - UV.x;
	VERTEX.z += sin(free * 6.0 - TIME * 5.0 + VERTEX.y * 1.7) * 0.16 * free;
	VERTEX.y += sin(free * 4.0 - TIME * 3.7) * 0.07 * free;
}
void fragment() {
	vec2 uv = FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y);
	vec4 mark = texture(logo, (uv - 0.5) * vec2(1.35, 1.2) + 0.5);
	float inside = step(abs(uv.x - 0.5), 0.37) * step(abs(uv.y - 0.5), 0.42);
	ALBEDO = mix(back * 0.75, mark.rgb * 1.3, mark.a * inside);
}
"""
		_logo = load("res://assets/tex/logo.png")
	var cloth := ShaderMaterial.new()
	cloth.shader = _cloth
	cloth.set_shader_parameter("logo", _logo)
	cloth.set_shader_parameter("back", back)
	cloth.set_shader_parameter("side", side)
	var quad := PlaneMesh.new()
	quad.orientation = PlaneMesh.FACE_Z
	quad.size = Vector2(1.5, 1.05)
	quad.subdivide_width = 12
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.material_override = cloth
	mesh.position = at + Vector3(side * 0.78, -0.2, 0)
	mesh.visibility_range_end = 160.0
	parent.add_child(mesh)
