class_name Board
extends Node3D
## Skateboard built in code. Origin is on the ground between the wheels; nose points to -Z.

const Plain := preload("res://look/plain.gd")
const DECK_Y := 0.108 ## grip tape height at the middle of the deck
const HALF_LENGTH := 0.40
const HALF_WIDTH := 0.1025
const THICKNESS := 0.012
const WHEEL_RADIUS := 0.028
const TRUCK_Z := 0.2
const BLUE := Color("19b5ff")
const LENGTH_STEPS := 64
const WIDTH_STEPS := 10

static var _deck_mesh: ArrayMesh
static var _truck_mesh: ArrayMesh
static var _wheel_mesh: ArrayMesh

var _wheels: Array[Node3D] = []
var _roll := 0.0
var _deck: Node3D ## grip, art, rim and light strips: tilts on the trucks while the wheels stay down
var _glow_materials: Array[StandardMaterial3D] = []
var _light: OmniLight3D
var _art: StandardMaterial3D ## this board's own copy of the underside


func _init() -> void:
	name = "Board"
	if _deck_mesh == null:
		_deck_mesh = _build_deck()
		_truck_mesh = _build_trucks()
		_wheel_mesh = _build_wheel()
	_deck = Node3D.new()
	_deck.position.y = DECK_Y
	add_child(_deck)
	var deck_mesh := _add_mesh(_deck_mesh, Vector3(0, -DECK_Y, 0), _deck)
	_add_mesh(_truck_mesh, Vector3.ZERO, self)
	# per-board copies of everything that glows, so one board's colour never leaks into another
	var rim := _deck_mesh.surface_get_material(2).duplicate() as StandardMaterial3D
	deck_mesh.set_surface_override_material(2, rim)
	_art = _deck_mesh.surface_get_material(1).duplicate() as StandardMaterial3D
	deck_mesh.set_surface_override_material(1, _art)
	var hub := _wheel_mesh.surface_get_material(1).duplicate() as StandardMaterial3D
	for x: float in [-0.095, 0.095]:
		for z: float in [-TRUCK_Z, TRUCK_Z]:
			var wheel := _add_mesh(_wheel_mesh, Vector3(x, WHEEL_RADIUS, z), self)
			wheel.set_surface_override_material(1, hub)
			_wheels.append(wheel)
	var glow := _material(BLUE, 0.4, 0.0)
	glow.emission_enabled = true
	glow.emission = BLUE
	glow.emission_energy_multiplier = 3.5
	_glow_materials = [rim, hub, glow]
	for x: float in [-0.06, 0.06]:
		var strip := BoxMesh.new()
		strip.size = Vector3(0.007, 0.004, 0.3)
		strip.material = glow
		_add_mesh(strip, Vector3(x, -THICKNESS - 0.001, 0.0), _deck)
	_light = OmniLight3D.new()
	_light.light_color = BLUE
	_light.light_energy = 0.35
	_light.omni_range = 0.9
	_light.position = Vector3(0, 0.06, 0)
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 25.0
	_light.distance_fade_length = 10.0
	add_child(_light)


## Colour of the underglow, hubs and rim.
func set_glow(color: Color) -> void:
	for m in _glow_materials:
		m.emission = color
	_glow_materials[1].albedo_color = color
	_glow_materials[2].albedo_color = color
	_light.light_color = color


## 0..1: light the underside art and rim, so a turning deck flashes grip, art, grip from far away.
func flare(amount: float) -> void:
	_art.emission_energy_multiplier = 0.35 + 0.75 * amount
	_glow_materials[0].emission_energy_multiplier = 0.12 + 1.1 * amount


## Tilt of the deck on its trucks (radians, about the length axis).
func set_deck_roll(angle: float) -> void:
	_deck.rotation.z = angle


func _add_mesh(mesh: Mesh, at: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	parent.add_child(mi)
	return mi


## Spin the wheels for distance travelled.
func roll(speed: float, delta: float) -> void:
	_roll = fposmod(_roll - speed * delta / WHEEL_RADIUS, TAU)
	for w in _wheels:
		w.rotation.x = _roll


static func half_width(z: float) -> float:
	var t := clampf((absf(z) - 0.3) / (HALF_LENGTH - 0.3), 0.0, 1.0)
	return HALF_WIDTH * maxf(sqrt(1.0 - t * t), 0.1)


## Height of the grip tape at a point, with kicked nose/tail and concave.
static func top_y(x: float, z: float) -> float:
	var t := maxf(0.0, absf(z) - 0.27) / (HALF_LENGTH - 0.27)
	var u := x / HALF_WIDTH
	return DECK_Y + 0.056 * pow(t, 1.6) + 0.008 * (u * u - 0.25)


static func _material(color: Color, roughness: float, metallic: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return Plain.tidy(m)


static func _grid_point(i: int, j: int, drop: float) -> Vector3:
	# samples crowd toward the rounded ends
	var z := -cos(PI * i / float(LENGTH_STEPS)) * 0.35 + (i / float(LENGTH_STEPS) - 0.5) * 2.0 * 0.05
	var x := (j / float(WIDTH_STEPS) * 2.0 - 1.0) * half_width(z)
	return Vector3(x, top_y(x, z) - drop, z)


static func _surface(mesh: ArrayMesh, top: bool, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in LENGTH_STEPS + 1:
		for j in WIDTH_STEPS + 1:
			var p := _grid_point(i, j, 0.0 if top else THICKNESS)
			if top:
				st.set_uv(Vector2(p.x, p.z) * 9.0)
			else:
				var across := (HALF_WIDTH - p.x) / (2.0 * HALF_WIDTH)
				st.set_uv(Vector2((HALF_LENGTH - p.z) / (2.0 * HALF_LENGTH), 0.16 + 0.68 * across))
			st.add_vertex(p)
	var row := WIDTH_STEPS + 1
	for i in LENGTH_STEPS:
		for j in WIDTH_STEPS:
			var a := i * row + j
			var b := a + row
			var tris := [a, a + 1, b + 1, a, b + 1, b] if top else [a, b + 1, a + 1, a, b, b + 1]
			for v: int in tris:
				st.add_index(v)
	st.generate_normals()
	st.generate_tangents()
	st.set_material(mat)
	st.commit(mesh)


static func _build_deck() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var noise := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for y in 128:
		for x in 128:
			var v := 0.035 + rng.randf() * rng.randf() * 0.14
			noise.set_pixel(x, y, Color(v, v, v * 1.1))
	noise.generate_mipmaps()
	var grip := _material(Color.WHITE, 0.92, 0.0)
	grip.albedo_texture = ImageTexture.create_from_image(noise)
	_surface(mesh, true, grip)
	var art := _material(Color.WHITE, 0.3, 0.1)
	var path := "res://assets/tex/deck.png"
	if ResourceLoader.exists(path):
		art.albedo_texture = load(path)
		art.emission_enabled = true
		art.emission_texture = art.albedo_texture
		art.emission_energy_multiplier = 0.35
		art.emission = Color.BLACK
	else:
		art.albedo_color = Color("08121f")
	_surface(mesh, false, art)
	# the rim joins the two faces all the way round
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	var ring: Array[Vector2i] = []
	for i in LENGTH_STEPS + 1:
		ring.append(Vector2i(i, WIDTH_STEPS))
	for i in range(LENGTH_STEPS, -1, -1):
		ring.append(Vector2i(i, 0))
	ring.append(ring[0])
	for k in ring.size() - 1:
		var a := _grid_point(ring[k].x, ring[k].y, 0.0)
		var b := _grid_point(ring[k + 1].x, ring[k + 1].y, 0.0)
		var down := Vector3(0, THICKNESS, 0)
		for p: Vector3 in [a, a - down, b - down, a, b - down, b]:
			st.add_vertex(p)
	st.generate_normals()
	var edge := _material(Color("14324a"), 0.45, 0.2)
	edge.cull_mode = BaseMaterial3D.CULL_DISABLED
	edge.emission_enabled = true
	edge.emission = BLUE
	edge.emission_energy_multiplier = 0.12
	st.set_material(edge)
	st.commit(mesh)
	return mesh


static func _build_trucks() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := func(size: Vector3, at: Vector3, tilt: float) -> void:
		var b := BoxMesh.new()
		b.size = size
		st.append_from(b, 0, Transform3D(Basis(Vector3.RIGHT, tilt), at))
	var under := DECK_Y - THICKNESS - 0.002
	for z: float in [-TRUCK_Z, TRUCK_Z]:
		box.call(Vector3(0.062, 0.01, 0.085), Vector3(0, under - 0.004, z), 0.0)
		box.call(Vector3(0.028, 0.055, 0.022), Vector3(0, under - 0.032, z), 0.4 * signf(z))
		box.call(Vector3(0.13, 0.022, 0.028), Vector3(0, WHEEL_RADIUS + 0.01, z), 0.0)
		var axle := CylinderMesh.new()
		axle.top_radius = 0.006
		axle.bottom_radius = 0.006
		axle.height = 0.215
		axle.radial_segments = 8
		axle.rings = 0
		st.append_from(axle, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, WHEEL_RADIUS, z)))
	var mesh := st.commit()
	mesh.surface_set_material(0, _material(Color("9aa6b4"), 0.28, 0.95))
	return mesh


static func _build_wheel() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var side := Basis(Vector3.BACK, PI * 0.5)
	var tyre := CylinderMesh.new()
	tyre.top_radius = WHEEL_RADIUS
	tyre.bottom_radius = WHEEL_RADIUS
	tyre.height = 0.032
	tyre.radial_segments = 20
	tyre.rings = 0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(tyre, 0, Transform3D(side, Vector3.ZERO))
	st.set_material(_material(Color("dce8f2"), 0.35, 0.0))
	st.commit(mesh)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# hub bars make the spin readable
	for a in 3:
		var bar := BoxMesh.new()
		bar.size = Vector3(0.035, 0.034, 0.007)
		st.append_from(bar, 0, Transform3D(Basis(Vector3.RIGHT, PI * a / 3.0), Vector3.ZERO))
	var hub := _material(BLUE, 0.3, 0.4)
	hub.emission_enabled = true
	hub.emission = BLUE
	hub.emission_energy_multiplier = 0.6
	st.set_material(hub)
	st.commit(mesh)
	return mesh
