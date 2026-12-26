extends Node3D
## Rain that travels with the camera: a few short soft drops near the lens, a fine dim fall behind them, and in the
## distance only a haze that moves (it is in fog.gdshader). What says "rain" is the ground: rings and crowns round the rider, drips off the
## rails and ledges nearby. freeze() holds it for Overclock.

# radius, drops, width, length, alpha, fall speed, wind share
const LAYERS: Array = [[5.0, 136, 0.018, 0.15, 0.85, 11.0, 1.6], [13.0, 1300, 0.01, 0.34, 0.65, 18.0, 1.0]]
const WIND := Vector3(0.22, 0.0, 0.1)
const DRIP_POINTS := 96
const HITS := 256 ## places near the camera where drops are bursting, on whatever is really there: floor, bank, car, ledge
const HITS_A_TURN := 24
const HIT_REACH := 7.0

var _layers: Array[GPUParticles3D] = []
var _eye := Vector3.INF ## where the lens was, for its speed
var _drift := Vector3.ZERO
var _splash: GPUParticles3D
var _drops: GPUParticles3D
var _drips: GPUParticles3D
var _cover: GPUParticlesCollisionHeightField3D
var _drip_map: ImageTexture
const RAILS_A_FRAME := 80
var _drip_wait := 0.0
var _rail_mids: PackedVector4Array = [] ## middle of each rail, and how near the camera must be for it to matter
var _rail_i := 0
var _found := PackedVector3Array()
var _hit_map: ImageTexture
var _hit_img: Image
var _flat_map: ImageTexture ## the same hits, level ones only: a ring lies on still water, not on a slope
var _flat_img: Image
var _hit_i := 0
var _hit_wait := 0.0
var _time := 0.0
var _frozen := 0.0
var _quality_ratio := 1.0
var _heavy := 1.0 ## district share: The Cut is a downpour, Chrome Heights a drizzle

func _ready() -> void:
	for l: Array in LAYERS:
		var r: float = l[0]
		var pm := ParticleProcessMaterial.new()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(r, 3.0, r)
		pm.spread = 10.0 # no two drops quite parallel
		pm.initial_velocity_min = l[5] * 0.8
		pm.initial_velocity_max = l[5] * 1.2
		pm.gravity = Vector3.ZERO
		pm.scale_min = 0.3
		pm.scale_max = 1.3
		pm.color = Color(0.64, 0.74, 1.0, l[4])
		pm.color_initial_ramp = _ramp(Color(1, 1, 1, 0.15), Color(1, 1, 1, 1.0))
		var p := _emitter(pm, l[1], 0.62, _streak(l[2], l[3], 2.4), r + 8.0)
		((p.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("fall", l[5])
		p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
		p.preprocess = 0.7
		p.randomness = 1.0
		_layers.append(p)

	var sm := ParticleProcessMaterial.new()
	_hit_img = Image.create_empty(HITS, 1, false, Image.FORMAT_RGBAF)
	_hit_img.fill(Color(0.0, -50.0, 0.0))
	_hit_map = ImageTexture.create_from_image(_hit_img)
	_flat_img = _hit_img.duplicate()
	_flat_map = ImageTexture.create_from_image(_flat_img)
	sm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS # a ring where the drop bursts, whatever that ground is
	sm.emission_point_texture = _flat_map
	sm.emission_point_count = HITS
	sm.gravity = Vector3.ZERO
	sm.scale_min = 0.45
	sm.scale_max = 1.4
	sm.color = Color(0.65, 0.75, 1.0, 1.0)
	sm.color_ramp = _ramp(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	var ring := PlaneMesh.new()
	ring.size = Vector2(0.17, 0.17)
	# near: at the lens a ring is a washer lying on the street
	ring.material = Look.light("splash", {"glow": 0.16, "thickness": 0.17, "near": Vector2(1.4, 3.0), "strength": 0.75})
	_splash = _emitter(sm, 340, 0.34, ring, 18.0)

	# little crowns: several droplets jump from the same spot, so the eye reads one drop bursting
	var dm := ParticleProcessMaterial.new()
	dm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	dm.emission_point_texture = _hit_map
	dm.emission_point_count = HITS
	dm.direction = Vector3.UP
	dm.spread = 48.0
	dm.initial_velocity_min = 0.4
	dm.initial_velocity_max = 1.6
	dm.gravity = Vector3(0.0, -9.8, 0.0)
	dm.color = Color(0.6, 0.72, 0.95, 0.7)
	_drops = _emitter(dm, 1100, 0.2, _streak(0.016, 0.032, 2.0), 60.0) # round specks: any longer and each crown is a star of needles
	_drops.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY

	var img := Image.create_empty(DRIP_POINTS, 1, false, Image.FORMAT_RGBAF)
	_drip_map = ImageTexture.create_from_image(img)
	var fm := ParticleProcessMaterial.new()
	fm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_POINTS
	fm.emission_point_texture = _drip_map
	fm.emission_point_count = DRIP_POINTS
	fm.direction = Vector3.DOWN
	fm.spread = 0.0
	fm.initial_velocity_min = 0.1
	fm.initial_velocity_max = 0.6
	fm.gravity = Vector3(0.0, -9.8, 0.0)
	fm.color = Color(0.75, 0.86, 1.0, 0.7)
	_drips = _emitter(fm, 90, 0.42, _streak(0.011, 0.09, 1.0), 28.0)
	_drips.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	_drips.randomness = 1.0
	_drips.visible = false

	# Roofs, bridge decks and awnings: a top-down height map around the camera swallows every drop
	# and splash beneath them, while rain outside an opening still shows. It is only re-rendered
	# when the camera crosses a grid step, so it costs next to nothing.
	_cover = GPUParticlesCollisionHeightField3D.new()
	_cover.size = Vector3(72.0, 40.0, 72.0)
	_cover.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	_cover.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	_cover.heightfield_mask = 0xFFFFF & ~(1 << 10) # the hero is not a roof
	add_child(_cover)
	for p: GPUParticles3D in _layers: # rings and crowns are placed by rays from above, which stop at any roof
		(p.process_material as ParticleProcessMaterial).collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
		p.collision_base_size = 0.01

func apply_quality(q: int) -> void:
	var ratio: float = [0.35, 0.7, 1.0][q]
	_quality_ratio = ratio
	_drips.amount_ratio = ratio
	set_heavy(_heavy)
	_drops.visible = q > 0

func set_heavy(k: float) -> void:
	_heavy = k
	var r := clampf(_quality_ratio * k, 0.05, 1.0)
	for p in _layers:
		p.amount_ratio = r
	_splash.amount_ratio = r
	_drops.amount_ratio = r

## Keep the drops off the rider: view-space centre and radius, applied in the rain shader.
func _shield(cam: Camera3D, g: Node) -> void:
	var player: Variant = g.get("player") if g else null
	if get_parent().has_method("in_cine") and get_parent().call("in_cine"): # in a film it is whoever the shot is about
		player = (get_parent().get("_cinema") as Node).get("_subject")
	if not is_instance_valid(player): # he may be freed in the middle of the shot
		player = null
	var hero := Vector4.ZERO
	if player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree():
		var at := cam.global_transform.affine_inverse() * ((player as Node3D).get_global_transform_interpolated().origin + Vector3(0.0, 0.95, 0.0))
		if at.z < -0.5:
			hero = Vector4(at.x, at.y, at.z, 0.95)
	for p in _layers:
		((p.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("hero", hero)
	var foe := Vector4.ZERO
	var scene := get_tree().current_scene
	var crowd: Variant = scene.get("crowd") if scene else null
	var voss: Variant = crowd.call("boss") if crowd is Node and is_instance_valid(crowd) and (crowd as Node).has_method("boss") else null
	if voss is Node3D and is_instance_valid(voss):
		var at := cam.global_transform.affine_inverse() * (voss.call("focus_point") as Vector3)
		if at.z < -0.5:
			foe = Vector4(at.x, at.y, at.z, 1.7)
	VFX.shield(hero, foe)

## 0 = falling, 1 = hanging in the air (Overclock): slow, and gathered into short beads. Drawn out they hung like strings.
func freeze(k: float) -> void:
	if absf(k - _frozen) < 0.02 and not (k == 0.0 and _frozen > 0.0):
		return
	_frozen = k
	for i in _layers.size():
		_layers[i].speed_scale = lerpf(1.0, 0.07, k)
		var m := (_layers[i].draw_pass_1 as QuadMesh).material as ShaderMaterial
		m.set_shader_parameter("size", Vector2(float(LAYERS[i][2]) * lerpf(1.0, 1.6, k), float(LAYERS[i][3]) * lerpf(1.0, 0.22, k)))
		m.set_shader_parameter("energy", 1.0 + k)
	for p: GPUParticles3D in [_splash, _drops, _drips]:
		p.speed_scale = lerpf(1.0, 0.07, k)

static func _streak(width: float, length: float, near_fade: float) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	q.material = Look.light("rain", {"near_fade": near_fade, "size": Vector2(width, length)})
	return q

static func _ramp(from: Color, to: Color) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t

func _emitter(pm: ParticleProcessMaterial, amount: int, life: float, mesh: Mesh, reach: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.amount = amount
	p.lifetime = life
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.fixed_fps = 0
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-reach, -22.0, -reach), Vector3(reach * 2.0, 34.0, reach * 2.0))
	add_child(p)
	return p

## Where the next drops land: rays straight down round the point the camera looks at. Positions are the world's,
## the emitter stands at the origin.
func _find_hits(at: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	for i in HITS_A_TURN:
		var off := Vector2.from_angle(randf() * TAU) * sqrt(randf()) * HIT_REACH
		var top := at + Vector3(off.x, 9.0, off.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 22.0, 1))
		var p: Vector3 = (hit.position as Vector3) + (hit.normal as Vector3) * 0.015 if not hit.is_empty() else Vector3(0.0, -50.0, 0.0)
		_hit_img.set_pixel(_hit_i, 0, Color(p.x, p.y, p.z))
		var level := p if not hit.is_empty() and (hit.normal as Vector3).y > 0.985 else Vector3(0.0, -50.0, 0.0)
		_flat_img.set_pixel(_hit_i, 0, Color(level.x, level.y, level.z))
		_hit_i = (_hit_i + 1) % HITS
	_hit_map.update(_hit_img)
	_flat_map.update(_flat_img)

## Sample the rails near the camera so water can fall from their undersides.
## A share of the city's 630 rails each frame: all of them in one took 2 to 4 ms.
func _find_drips(city: Node, eye: Vector3) -> void:
	var rails: Array = city.get("rails")
	if _rail_mids.size() != rails.size():
		_rail_mids.clear()
		for rail: Rail in rails:
			var mid := rail.sample(rail.length * 0.5)
			_rail_mids.append(Vector4(mid.x, mid.y, mid.z, rail.length * 0.5 + 24.0))
	var last := mini(_rail_i + RAILS_A_FRAME, rails.size())
	for i in range(_rail_i, last):
		var m := _rail_mids[i]
		if Vector3(m.x, m.y, m.z).distance_squared_to(eye) > m.w * m.w:
			continue
		var rail: Rail = rails[i]
		var d := randf()
		while d < rail.length:
			var p := rail.sample(d)
			if p.y > 0.6 and p.distance_squared_to(eye) < 500.0:
				_found.append(p)
			d += 0.9
	_rail_i = last
	if last < rails.size():
		return
	_rail_i = 0
	_drip_wait = 0.6
	var found := _found
	_found = PackedVector3Array()
	_drips.visible = not found.is_empty()
	if found.is_empty():
		return
	_drips.global_position = eye
	var img := Image.create_empty(DRIP_POINTS, 1, false, Image.FORMAT_RGBAF)
	for i in DRIP_POINTS:
		var p := found[randi() % found.size()] - eye
		img.set_pixel(i, 0, Color(p.x, p.y - 0.06, p.z))
	_drip_map.update(img)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_time += delta
	# wind leans and gusts; new drops pick up the current direction
	var gust := 1.0 + 0.9 * maxf(0.0, sin(_time * 0.53) * sin(_time * 0.21 + 1.3)) + 0.2 * sin(_time * 2.3)
	var eye := cam.global_position
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	ahead = ahead.normalized()
	# seen from something that moves, rain comes towards it: the speed of the lens, eased
	var way := (eye - _eye) / maxf(delta, 0.001) if _eye.is_finite() else Vector3.ZERO
	_eye = eye
	if way.length() < 60.0: # a cut is no speed
		_drift = _drift.lerp(way.limit_length(16.0) * (1.0 - _frozen), 1.0 - exp(-6.0 * delta))
	for i in _layers.size():
		var r: float = LAYERS[i][0]
		var share: float = LAYERS[i][6]
		var pm := _layers[i].process_material as ParticleProcessMaterial
		pm.direction = (Vector3.DOWN + WIND * gust * share).normalized()
		((_layers[i].draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("drift", _drift)
		_layers[i].global_position = eye + ahead * r * 0.7 + Vector3(0.0, 3.0 if i == 0 else 5.0, 0.0)
	_cover.global_position = Vector3(snappedf(eye.x, 6.0), snappedf(eye.y, 4.0), snappedf(eye.z, 6.0))
	var g := get_node_or_null("/root/G")
	_shield(cam, g)
	var city: Variant = g.get("city") if g else null
	var has_city: bool = city is Object and is_instance_valid(city)
	# round the rider when he is in the picture, otherwise where the lens looks
	var at := eye + ahead * 7.5
	var rider: Variant = g.get("player") if g else null
	if rider is Node3D and is_instance_valid(rider) and (rider as Node3D).is_inside_tree():
		var to := (rider as Node3D).global_position - eye
		if to.length() < 12.0 and to.dot(ahead) > 0.0:
			at = (rider as Node3D).global_position + ahead * 1.5
	at += Vector3(_drift.x, 0.0, _drift.z) * 0.35 # the places are half a second old when their turn comes
	_splash.global_position = Vector3.ZERO
	_splash.visibility_aabb = AABB(eye - Vector3.ONE * 30.0, Vector3.ONE * 60.0)
	_drops.global_position = Vector3.ZERO
	_drops.visibility_aabb = AABB(eye - Vector3.ONE * 30.0, Vector3.ONE * 60.0)
	_hit_wait -= delta
	if _hit_wait <= 0.0 and _drops.visible and _frozen < 0.5:
		_hit_wait = 0.05
		_find_hits(at)
	_drip_wait -= delta
	if _drip_wait <= 0.0 and has_city and city.get("rails") != null:
		_find_drips(city, eye)
