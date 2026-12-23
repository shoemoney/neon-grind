class_name Car
extends AnimatableBody3D
## One vehicle: model, lights, solid roof to ollie onto, rear bumper to skitch on.

const Plain := preload("res://look/plain.gd")
const U := preload("ai_util.gd")
const LENGTHS := {"car_muscle": 4.6, "car_van": 5.6, "car_cop": 4.8, "car_lux": 6.2}
const SIZES := {"car_muscle": Vector3(2.0, 1.26, 4.6), "car_van": Vector3(2.3, 2.6, 5.6), "car_cop": Vector3(2.1, 1.5, 4.8), "car_lux": Vector3(2.1, 1.7, 6.2)}
const TAIL := {"car_muscle": U.BLUE, "car_van": Color("ff3355"), "car_cop": Color("ff2222"), "car_lux": U.GOLD}

static var _models: Dictionary = {}
static var _cone_mesh: ArrayMesh
static var _cone_mat: StandardMaterial3D

var type := "car_muscle"
var size := Vector3(2.0, 1.3, 4.6)
var speed := 0.0
var cruise := 11.0
var forward := Vector3.FORWARD
var bumper: Marker3D
var lane := -1
var dist := 0.0
var hits := 0
var wreck := false
var wreck_t := 0.0
var chasing := false
var stuck_t := 0.0
var reverse_t := 0.0
var ignore_t := 0.0
var horn_cool := 0.0
var hit_cool := 0.0
var swerve := 0.0 ## metres right of the lane centre, steering round the skater
var panic_t := 0.0 ## bashed or shot at: the driver floors it
var flash_t := 0.0 ## headlight flash
var near_cool := 0.0
var owed := 0.0 ## time since the driver last thought
var number := 0 ## which car this is; the lower one goes first at a crossing
var people: PackedVector3Array = [] ## who he has to watch for, listed by Traffic
var others: Array = [] ## and the cars that cross his lane
var body: Node3D
var _lights: Node3D
var _bar: Array[MeshInstance3D] = []
var _shake := 0.0
var _prev_speed := 0.0
var _prev_yaw := 0.0
var _pitch := 0.0
var _roll := 0.0


func setup(car_type: String) -> void:
	type = car_type
	size = SIZES[type]


func _init() -> void:
	collision_layer = 2
	collision_mask = 0
	sync_to_physics = false


func _ready() -> void:
	add_to_group("vehicles")
	var deck := size.y * (0.92 if type == "car_van" else 0.62)
	_box(Vector3(size.x * 0.94, deck - 0.3, size.z * 0.98), Vector3(0, 0.3 + (deck - 0.3) * 0.5, 0))
	if type != "car_van":
		_box(Vector3(size.x * 0.76, size.y - deck, size.z * 0.46), Vector3(0, (size.y + deck) * 0.5, size.z * 0.06))
	bumper = Marker3D.new()
	bumper.position = Vector3(0, 0.6, size.z * 0.5 + 0.15)
	add_child(bumper)
	body = Node3D.new()
	add_child(body)
	body.add_child(_model(type))
	_lights = Node3D.new()
	body.add_child(_lights)
	var hw := size.x * 0.32
	var z := size.z * 0.5
	var y := 0.62
	for s: float in [-1.0, 1.0]:
		U.mesh_node(U.box(Vector3(0.34, 0.08, 0.06)), U.glow(Color(0.85, 0.93, 1.0), 1.6), _lights, Vector3(s * hw, y, -z + 0.03))
		U.mesh_node(U.box(Vector3(0.42, 0.07, 0.06)), U.glow(TAIL[type], 1.8), _lights, Vector3(s * hw, y + 0.08, z - 0.02))
		var cone := MeshInstance3D.new()
		cone.mesh = _cone()
		cone.material_override = _cone_mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cone.position = Vector3(s * hw, y, -z)
		cone.visibility_range_end = 70.0
		_lights.add_child(cone)
	if type == "car_cop":
		for s: float in [-1.0, 1.0]:
			var col := Color(1, 0.1, 0.1) if s < 0 else Color(0.1, 0.35, 1.0)
			_bar.append(U.mesh_node(U.box(Vector3(0.45, 0.12, 0.25)), U.glow(col, 2.5), _lights, Vector3(s * 0.28, size.y + 0.02, 0.1)))


func _box(s: Vector3, at: Vector3) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = s
	c.shape = b
	c.position = at
	add_child(c)


static func _model(t: String) -> Node3D:
	if not _models.has(t):
		var path := "res://assets/models/cars/%s.glb" % t
		_models[t] = load(path) if ResourceLoader.exists(path) else null
	if _models[t]:
		return (_models[t] as PackedScene).instantiate()
	# stand-in until the mesh lands
	var root := Node3D.new()
	var s: Vector3 = SIZES[t]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.05, 0.07, 0.13)
	m.metallic = 0.7
	m.roughness = 0.3
	Plain.tidy(m)
	U.mesh_node(U.box(Vector3(s.x, s.y * 0.6, s.z)), m, root, Vector3(0, s.y * 0.45, 0))
	U.mesh_node(U.box(Vector3(s.x * 0.8, s.y * 0.35, s.z * 0.55)), m, root, Vector3(0, s.y * 0.82, s.z * 0.08))
	U.mesh_node(U.box(Vector3(s.x + 0.02, 0.06, s.z * 0.9)), U.glow(TAIL[t], 2.0), root, Vector3(0, s.y * 0.5, 0))
	return root


## Soft headlight cone: additive, fading out along its length through vertex colour.
static func _cone() -> ArrayMesh:
	if _cone_mesh:
		return _cone_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	for i in n:
		var a := TAU * i / n
		var b := TAU * (i + 1) / n
		var near_a := Vector3(cos(a) * 0.12, sin(a) * 0.06, 0)
		var near_b := Vector3(cos(b) * 0.12, sin(b) * 0.06, 0)
		var far_a := Vector3(cos(a) * 0.9, sin(a) * 0.35 - 0.35, -5.5)
		var far_b := Vector3(cos(b) * 0.9, sin(b) * 0.35 - 0.35, -5.5)
		var on := Color(1, 1, 1, 1)
		var off := Color(1, 1, 1, 0)
		for v: Array in [[near_a, on], [far_a, off], [far_b, off], [near_a, on], [far_b, off], [near_b, on]]:
			st.set_color(v[1])
			st.add_vertex(v[0])
	_cone_mesh = st.commit()
	_cone_mat = StandardMaterial3D.new()
	_cone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cone_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cone_mat.disable_fog = true
	_cone_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_cone_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cone_mat.vertex_color_use_as_albedo = true
	_cone_mat.albedo_color = Color(0.55, 0.7, 1.0, 0.03)
	Plain.tidy(_cone_mat)
	return _cone_mesh


func half_length() -> float:
	return size.z * 0.5


func take_hit(_damage: float, impulse: Vector3, source: String) -> void:
	if wreck:
		return
	hits += 1
	_shake = 0.35
	if source != "player":
		panic_t = 5.0
		flash_t = 0.6
	U.burst(global_position + Vector3.UP * 0.8 - impulse.normalized() * 1.1, "ricochet")
	U.sfx_at("coin_hit" if source == "coin" else "hit", global_position)
	if hits == 1:
		U.sfx_at("horn", global_position, 0.0, 1.4)
	if hits >= 5:
		explode()


func explode() -> void:
	wreck = true
	wreck_t = 0.0
	speed = 0.0
	_lights.visible = false
	var soot := U.glow(Color(0.02, 0.012, 0.01, 0.85), 1.0)
	for g: Node in body.find_children("*", "MeshInstance3D", true, false):
		(g as MeshInstance3D).material_overlay = soot
	U.burst(global_position + Vector3.UP, "explosion")
	U.sfx_at("explosion", global_position)
	Juice.shake(0.5)
	var crowd := get_tree().get_first_node_in_group("crowd")
	if type.contains("van"):
		var story := get_tree().get_first_node_in_group("missions")
		if story:
			story.call("bark", ["yard_block"] as Array[String], "van", 300.0)
	if crowd:
		crowd.call("panic", global_position, 22.0)
	G.add_heat(1.0)
	G.add_money(50)


func repair() -> void:
	wreck = false
	hits = 0
	_lights.visible = true
	for g: Node in body.find_children("*", "MeshInstance3D", true, false):
		(g as MeshInstance3D).material_overlay = null


func set_pose(pos: Vector3, fwd: Vector3) -> void:
	forward = fwd
	global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), pos)


## Suspension, body roll and dent shake: visual only.
func animate(delta: float) -> void:
	horn_cool -= delta
	hit_cool -= delta
	near_cool -= delta
	panic_t -= delta
	if flash_t > 0.0:
		flash_t -= delta
		_lights.visible = not wreck and (flash_t <= 0.0 or fmod(flash_t, 0.2) < 0.1)
	_shake = maxf(0.0, _shake - delta)
	var yaw := atan2(-forward.x, -forward.z)
	var yaw_rate := wrapf(yaw - _prev_yaw, -PI, PI) / maxf(delta, 0.001)
	_prev_yaw = yaw
	var acc := (speed - _prev_speed) / maxf(delta, 0.001)
	_prev_speed = speed
	var k := 1.0 - exp(-6.0 * delta)
	_pitch = lerpf(_pitch, clampf(acc * 0.004, -0.05, 0.05), k)
	_roll = lerpf(_roll, clampf(-yaw_rate * speed * 0.005, -0.07, 0.07), k)
	var t: float = U.clock
	body.rotation = Vector3(_pitch, 0, _roll + sin(t * 60.0) * _shake * 0.12)
	body.position = Vector3(sin(t * 47.0) * _shake * 0.2, sin(t * 9.0 + dist) * 0.008 * minf(1.0, speed), 0)
	if _bar.size() == 2:
		var on := chasing and fmod(t, 0.3) < 0.15
		_bar[0].visible = on or not chasing
		_bar[1].visible = not on
