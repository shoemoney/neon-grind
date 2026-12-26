class_name Car
extends AnimatableBody3D
## One vehicle: model, lights, solid roof to ollie onto, rear bumper to skitch on.

const Plain := preload("res://look/plain.gd")
const U := preload("ai_util.gd")
const Kit := preload("car_kit.gd")
const Weld := preload("res://core/weld.gd")
const LENGTHS := {"car_muscle": 4.6, "car_van": 5.6, "car_cop": 4.8, "car_lux": 6.2}
const SIZES := {"car_muscle": Vector3(2.0, 1.26, 4.6), "car_van": Vector3(2.3, 2.6, 5.6), "car_cop": Vector3(2.1, 1.5, 4.8), "car_lux": Vector3(2.1, 1.7, 6.2)}
const TAIL := {"car_muscle": U.BLUE, "car_van": Color("ff3355"), "car_cop": Color("ff2222"), "car_lux": U.GOLD}

static var _models: Dictionary = {}
static var _cone_mesh: ArrayMesh
static var _cone_mat: StandardMaterial3D
static var _lamps: Dictionary = {} ## type and part -> the welded mesh every car of the type shows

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
var blink := 0 ## the indicator: 1 left, -1 right, set by whoever drives
var braking := false
var steer := 0.0
var spin := 0.0 ## how far the wheels have rolled, radians
var body: Node3D
var shell: MeshInstance3D ## the bodywork itself: what a towed hand feels for (RiderVisual), not the light cones or the spray
var wheels: MultiMesh
var wheel_at: Array[Transform3D] = [] ## front left, front right, rear left, rear right: what `wheels` shows
var driver: Node3D
var spray: MeshInstance3D
var _wheel_node: MultiMeshInstance3D
var _brake: Node3D
var _turn: Array[Node3D] = [] ## left lamps, right lamps
var _lights: Node3D
var _bar: Array[MeshInstance3D] = []
var _shake := 0.0
var _prev_speed := 0.0
var _prev_yaw := 0.0
var _pitch := 0.0
var _pitch_v := 0.0
var _blink_t := 0.0
var _roll := 0.0
var unseen := false ## well behind the lens: not drawn, and nothing on it is moved for the eye
var _stepped := false ## far off or unseen: placed where the physics has him, not between two steps of it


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
	var model := _model(type)
	body.add_child(model)
	_fit(model)
	_lights = Node3D.new()
	body.add_child(_lights)
	var hw := size.x * 0.32
	var z := size.z * 0.5
	_fixed(_welded("lamps"), _lights)
	_fixed(_welded("beams"), _lights).visibility_range_end = 70.0
	# stop lamps: a bar right across, one up high, and the red they throw on the wet road behind
	_brake = _fixed(_welded("brake"), _lights)
	var splash := Kit.pool(Vector2(size.x * 1.7, 3.4), Color(1.0, 0.08, 0.05, 0.55))
	splash.position = Vector3(0, 0.04, z + 1.4)
	_brake.add_child(splash)
	_brake.visible = false
	for s: float in [-1.0, 1.0]:
		var side := _fixed(_welded("left" if s < 0.0 else "right"), _lights)
		var glint := Kit.pool(Vector2(1.6, 2.2), Color(1.0, 0.5, 0.0, 0.4))
		glint.position = Vector3(s * size.x * 0.62, 0.05, z - 0.2)
		side.add_child(glint)
		side.visible = false
		_turn.append(side)
	if type == "car_cop":
		for s: float in [-1.0, 1.0]:
			var col := Color(1, 0.1, 0.1) if s < 0 else Color(0.1, 0.35, 1.0)
			_bar.append(U.mesh_node(U.box(Vector3(0.45, 0.12, 0.25)), U.glow(col, 2.5), _lights, Vector3(s * 0.28, size.y + 0.02, 0.1)))


func _fixed(mesh: Mesh, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## The lit parts that never move against each other, one mesh each: the head and tail lamps, the two beams with their
## patch on the road, the stop lamps, the indicators of a side.
func _welded(part: String) -> ArrayMesh:
	var key := type + part
	if _lamps.has(key):
		return _lamps[key]
	var parts: Array = []
	var hw := size.x * 0.32
	var z := size.z * 0.5
	var y := 0.62
	var add := func(mesh: Mesh, mat: Material, at: Vector3) -> void:
		parts.append([mesh, Transform3D(Basis(), at), mat])
	match part:
		"lamps":
			for s: float in [-1.0, 1.0]:
				add.call(U.box(Vector3(0.34, 0.08, 0.06)), U.glow(Color(0.85, 0.93, 1.0), 1.6), Vector3(s * hw, y, -z + 0.03))
				add.call(U.box(Vector3(0.42, 0.07, 0.06)), U.glow(TAIL[type], 1.8), Vector3(s * hw, y + 0.08, z - 0.02))
		"beams":
			var cone := Kit.beam()
			for s: float in [-1.0, 1.0]:
				add.call(cone, cone.surface_get_material(0), Vector3(s * hw, y, -z))
			var lamp := Kit.pool(Vector2(size.x * 1.5, 6.0), Color(0.55, 0.7, 1.0, 0.2))
			var road := lamp.mesh as PlaneMesh
			add.call(road, road.material, Vector3(0, 0.03, -z - 3.6))
			lamp.free()
		"brake":
			var red := U.glow(Color(1.0, 0.06, 0.04), 5.0)
			for s: float in [-1.0, 1.0]:
				add.call(U.box(Vector3(0.46, 0.17, 0.08)), red, Vector3(s * hw, y + 0.08, z + 0.02))
			add.call(U.box(Vector3(0.5, 0.07, 0.06)), red, Vector3(0, size.y * (0.93 if type == "car_van" else 0.86), z * (1.0 if type == "car_van" else 0.55)))
		_:
			var s := -1.0 if part == "left" else 1.0
			var amber := U.glow(Color(1.0, 0.55, 0.02), 6.0)
			for end: float in [-1.0, 1.0]:
				add.call(U.box(Vector3(0.14, 0.15, 0.16)), amber, Vector3(s * (size.x * 0.5 - 0.06), y + 0.1, end * (z - 0.08)))
	_lamps[key] = Weld.weld(parts)
	return _lamps[key]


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


## Real wheels for the baked ones, somebody behind the glass, water off the back tyres.
func _fit(model: Node3D) -> void:
	var tris := PackedVector3Array()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not ResourceLoader.exists("res://assets/models/cars/%s.glb" % type):
			break
		var xf := mi.transform
		var up := mi.get_parent() as Node3D
		while up != null and up != body:
			xf = up.transform * xf
			up = up.get_parent() as Node3D
		Kit.strip(type, mi, xf)
		shell = mi
		for p in mi.mesh.get_faces():
			tris.append(xf * p)
	wheels = MultiMesh.new()
	wheels.transform_format = MultiMesh.TRANSFORM_3D
	wheels.mesh = Kit.wheel(type)
	wheels.instance_count = 4
	_wheel_node = MultiMeshInstance3D.new() # on the car, not the body: the body dips, the wheels stay on the road
	_wheel_node.multimesh = wheels
	_wheel_node.visibility_range_end = 140.0
	add_child(_wheel_node)
	_roll_wheels()
	driver = Node3D.new()
	body.add_child(driver)
	for pane: Array in Kit.glass(type, tris):
		var mi := MeshInstance3D.new()
		mi.mesh = pane[0]
		mi.material_override = pane[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 40.0
		driver.add_child(mi)
	spray = MeshInstance3D.new()
	spray.mesh = Kit.spray(type)
	spray.position = Vector3(0, 0, float(Kit.WHEELS[type][2]) + 0.15)
	spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spray.visibility_range_end = 45.0
	spray.visible = false
	add_child(spray)


func _roll_wheels() -> void:
	var w: Array = Kit.WHEELS[type]
	for i in 4:
		var front := i < 2
		var turn := Basis(Vector3.UP, steer if front else 0.0) * Basis(Vector3.RIGHT, -spin)
		var at := Transform3D(turn, Vector3(float(w[0]) * (1.0 if i % 2 else -1.0), w[3], w[1] if front else w[2]))
		wheels.set_instance_transform(i, at)
		if wheel_at.size() < 4:
			wheel_at.append(at)
		else:
			wheel_at[i] = at


## Soft cone: additive, fading out along its length through vertex colour. Voss borrows it for his hover-limo's lamps.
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
	driver.visible = false
	spray.visible = false
	braking = false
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
	driver.visible = true
	for g: Node in body.find_children("*", "MeshInstance3D", true, false):
		(g as MeshInstance3D).material_overlay = null


func set_pose(pos: Vector3, fwd: Vector3) -> void:
	forward = fwd
	global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), pos)


## What the lens can do without: `behind` it, the car is put away whole; `stepped`, nothing is smoothed between two
## physics steps. Where he is and what he does stays as it was (Traffic calls this every picture).
func in_view(behind: bool, stepped: bool) -> void:
	if behind != unseen:
		unseen = behind
		visible = not behind
	if stepped != _stepped:
		_stepped = stepped
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF if stepped else Node.PHYSICS_INTERPOLATION_MODE_INHERIT
		reset_physics_interpolation()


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
	# springs, not a tilt: the nose dives when he brakes, and comes back up past level once he has stopped
	var lean := clampf(acc * 0.0058, -0.07, 0.045)
	var left := minf(delta, 0.1)
	while left > 0.0:
		var h := minf(left, 1.0 / 60.0)
		_pitch_v += ((lean - _pitch) * 80.0 - _pitch_v * 7.0) * h
		_pitch += _pitch_v * h
		left -= h
	_roll = lerpf(_roll, clampf(-yaw_rate * speed * 0.005, -0.07, 0.07), k)
	var t: float = U.clock
	if not unseen:
		body.rotation = Vector3(_pitch, 0, _roll + sin(t * 60.0) * _shake * 0.12)
		body.position = Vector3(sin(t * 47.0) * _shake * 0.2, sin(t * 9.0 + dist) * 0.012 * minf(1.0, speed) - absf(_pitch) * 0.5, 0)
	if not wreck:
		braking = acc < -1.0 or absf(speed) < 0.4
		_brake.visible = braking
		_blink_t = _blink_t + delta if blink != 0 else 0.0
		var flashing := fmod(_blink_t, 0.66) < 0.36
		_turn[0].visible = blink > 0 and flashing
		_turn[1].visible = blink < 0 and flashing
		# the wheels point where the car is going
		var want := atan(3.0 * yaw_rate / speed) if speed > 1.0 else 0.0
		steer = lerpf(steer, clampf(want + 0.12 * blink, -0.5, 0.5), k)
		spin = fposmod(spin + speed * delta / float(Kit.WHEELS[type][3]), TAU)
		if not unseen:
			_roll_wheels()
		var wet := clampf((absf(speed) - 3.0) / 8.0, 0.0, 1.0)
		spray.visible = wet > 0.05
		if spray.visible:
			spray.scale = Vector3(1.0, 0.4 + 0.6 * wet, 0.3 + 0.7 * wet)
	if _bar.size() == 2:
		var on := chasing and fmod(t, 0.3) < 0.15
		_bar[0].visible = on or not chasing
		_bar[1].visible = not on
