extends "actor.gd"
## Nova drone: hovers with lag, sweeps a spotlight, telegraphs a dash-tase. Heavy = spotlight gunship.

enum { HOVER, WARN, DASH, CLIMB }

var heavy := false
var mode := HOVER
var mode_t := 0.0
var cool := 2.5
var orbit := 0.0
var hover_h := 3.4
var dash_to := Vector3.ZERO
var _model: Node3D
var _cone: MeshInstance3D
var _spot: MeshInstance3D ## where the searchlight lands
var _lamp: SpotLight3D
var _laser: MeshInstance3D
var _mark: MeshInstance3D
var _fall_spin := 0.0


func _init() -> void:
	super()
	hostile = true
	kind = "drone"
	collision_mask = 0
	height = 0.9
	radius = 0.6
	orbit = randf() * TAU


func _ready() -> void:
	if heavy:
		hp = maxf(hp, 160.0)
		max_hp = hp
		radius = 1.3
		height = 1.8
		hover_h = 7.5
	super()
	_laser = U.beam(self, U.AMBER, 0.03)
	_mark = U.ring(self, U.AMBER, 1.4)
	_mark.visible = false


func make_visual() -> Node3D:
	var root := Node3D.new()
	root.position.y = height * 0.5
	var path := "res://assets/models/cars/drone.glb"
	if ResourceLoader.exists(path):
		_model = (load(path) as PackedScene).instantiate()
	else:
		_model = Node3D.new()
		U.mesh_node(U.box(Vector3(1.4, 0.4, 1.0)), U.glow(Color(0.1, 0.13, 0.25), 1.0), _model)
	root.add_child(_model)
	var s := 2.4 if heavy else 1.0
	_model.scale = Vector3.ONE * s
	U.mesh_node(U.sphere(0.09), U.glow(Color(1, 0.15, 0.1), 2.0), root, Vector3(0, 0.02, -0.74) * s)
	for x: float in [-0.66, 0.66]:
		U.mesh_node(U.box(Vector3(0.3, 0.03, 0.1)), U.glow(U.AMBER, 1.6), root, Vector3(x, 0.14, 0.1) * s)
	_cone = _beam(root, s)
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.85, 0.55)
	_lamp.light_energy = 6.0 if heavy else 3.0
	_lamp.spot_range = hover_h + 4.0
	_lamp.spot_angle = 26.0
	_lamp.rotation.x = -PI * 0.5
	_lamp.distance_fade_enabled = true
	_lamp.distance_fade_begin = 50.0
	root.add_child(_lamp)
	return root


## The searchlight: light in the air (assets/tex/vfx/beam.gdshader), not a solid cone, and its round on the ground.
func _beam(root: Node3D, s: float) -> MeshInstance3D:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.1 * s
	cone.bottom_radius = 1.5 * s
	cone.height = hover_h
	cone.radial_segments = 40
	cone.rings = 4
	cone.cap_top = false
	cone.cap_bottom = false
	var air := ShaderMaterial.new()
	air.shader = load("res://assets/tex/vfx/beam.gdshader")
	air.set_shader_parameter("noise_tex", Look.texture("noise.png"))
	air.set_shader_parameter("tall", hover_h)
	var mi: MeshInstance3D = U.mesh_node(cone, air, root, Vector3(0, -hover_h * 0.5, 0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var round_ := PlaneMesh.new()
	round_.size = Vector2.ONE * 3.3 * s
	var ground := ShaderMaterial.new()
	ground.shader = load("res://assets/tex/vfx/spot.gdshader")
	ground.set_shader_parameter("noise_tex", Look.texture("noise.png"))
	_spot = U.mesh_node(round_, ground, root)
	_spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spot.top_level = true
	_spot.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_spot.visible = false
	return mi


## The beam reaches the ground it falls on, however high he is, and its round lies there.
func _aim_beam(on: bool) -> void:
	_cone.visible = on
	_lamp.visible = on
	var root := _cone.get_parent() as Node3D
	var from := root.global_position
	var floor_y := U.ground_y(self, from - Vector3.UP * 1.0)
	var reach := clampf(from.y - floor_y, 0.6, 22.0)
	_cone.scale = Vector3(1.0, reach / hover_h, 1.0)
	_cone.position.y = -reach * 0.5
	_spot.visible = on and from.y - floor_y < 22.0
	var down := -root.global_basis.y.normalized()
	var at := from + down * (reach / maxf(0.5, -down.y))
	_spot.global_position = Vector3(at.x, floor_y + 0.04, at.z)


func aim_point() -> Vector3:
	return global_position + Vector3.UP * height * 0.5


func _set_mode(m: int) -> void:
	mode = m
	mode_t = 0.0
	_laser.visible = false
	_mark.visible = m == WARN


func winding() -> bool:
	return alive and mode == WARN


func urgency() -> float:
	return clampf(mode_t / 0.7, 0.0, 1.0)


func think(dt: float) -> void:
	cool -= dt
	if U.player_down_now():
		return
	if mode != HOVER or cool > 0.0 or (tag == "police" and U.nova_lost):
		return
	var p := U.player_pos()
	if Vector2(p.x - global_position.x, p.z - global_position.z).length() > 14.0:
		return
	_set_mode(WARN)
	# aim a little ahead of the skater; changing line dodges
	dash_to = p + U.player_vel() * 0.45
	dash_to.y = p.y + 0.3
	U.place(_mark, Vector3(dash_to.x, U.ground_y(self, dash_to) + 0.08, dash_to.z))
	U.sfx_at("lock_on", global_position)


func step(delta: float) -> void:
	mode_t += delta
	orbit += delta * (0.35 if heavy else 0.8)
	var searching := tag == "police" and U.nova_lost
	var p := U.quarry() if tag == "police" else U.player_pos()
	match mode:
		HOVER, CLIMB:
			# looking for him it sweeps wide circles over the spot where he was seen last
			var r := (7.0 if heavy else 4.0) if not searching else 11.0
			var want := p + Vector3(cos(orbit) * r, hover_h, sin(orbit) * r)
			if tag == "police" and U.nova_blind:
				want.y = 4.2 # they patrol over the streets, not down in the drain and not above the roofs
			var rate := 1.3 if mode == HOVER else 2.5
			var next := global_position.lerp(want, 1.0 - exp(-rate * delta))
			global_position += (next - global_position).limit_length((14.0 if heavy else 11.0) * (1.0 if not searching else 0.65) * delta)
			if mode == CLIMB and mode_t > 1.0:
				_set_mode(HOVER)
		WARN:
			U.aim_beam(_laser, aim_point(), dash_to)
			_mark.scale = Vector3(1, 0.2, 1) * (1.6 - mode_t)
			_mark.scale.y = 0.2
			if mode_t > 0.7:
				_set_mode(DASH)
				U.sfx_at("laser", global_position)
		DASH:
			global_position = global_position.move_toward(dash_to - Vector3.UP * 0.3, 18.0 * delta)
			if aim_point().distance_to(p + Vector3.UP * 0.9) < 1.5:
				U.hurt(10.0, global_position, "melee", "Nova Security")
				U.burst(aim_point(), "ricochet")
				_finish_dash()
			elif mode_t > 0.9:
				_finish_dash()
	face(p - global_position, delta, 4.0)
	knock = knock.move_toward(Vector3.ZERO, 20.0 * delta)
	global_position += knock * delta
	vis.position.y = height * 0.5 + sin(U.clock * 4.0 + orbit) * 0.08
	vis.rotation.z = lerpf(vis.rotation.z, -cos(orbit) * 0.12, 1.0 - exp(-4.0 * delta))
	_aim_beam(mode != DASH)


func _finish_dash() -> void:
	cool = randf_range(2.5, 4.0) * (0.7 if heavy else 1.0)
	_set_mode(CLIMB)


func die(impulse: Vector3, source: String) -> void:
	alive = false
	collision_layer = 0
	dead_t = 0.0
	knock = impulse * 0.5 + Vector3.UP * 3.0
	_fall_spin = randf_range(6.0, 12.0)
	_cone.visible = false
	_spot.visible = false
	_lamp.visible = false
	_laser.visible = false
	_mark.visible = false
	U.sfx_at("drone_down", global_position)
	U.burst(aim_point(), "ricochet")
	if crowd:
		crowd.call("notify_down", self, source)


func _fly(delta: float) -> void:
	dead_t += delta
	knock.y -= GRAVITY * 0.7 * delta
	global_position += knock * delta
	vis.rotation.z += _fall_spin * delta
	vis.rotation.x += _fall_spin * 0.6 * delta
	if dead_t > 0.9 or (dead_t > 0.15 and global_position.y <= U.ground_y(self, global_position)):
		load("res://ai/blast.gd").call("at", global_position, 1.15 if heavy else 0.75)
		U.sfx_at("explosion", global_position, -2.0)
		Juice.shake(0.35)
		G.add_money(60 if heavy else 25)
		queue_free()
