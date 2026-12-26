extends Node3D
## Effects driven by the skater's state: grind sparks, wheel and powerslide spray, landing splash,
## boost ribbon and a contact shadow that stays under the rider in the air. Reads G.player only.

const GROUND := 0
const AIR := 1
const GRIND := 2
const MANUAL := 3
const HERO_LAYER := 1 << 10

var _player: Node3D
var _sparks: GPUParticles3D
var _scrape: GPUParticles3D ## off the chrome hand where it drags a wall
var _spray: GPUParticles3D
var _slide: GPUParticles3D
var _tail: Node3D
var _ribbon: Node3D
var _shadow: Decal
var _contact: Decal ## the tight dark line right under the board
var _trucks: Array[Decal] = [] ## and where the wheels stand
var _rush: GPUParticles3D
var _mist: GPUParticles3D
var _glints: GPUParticles3D ## speed on the ground: light drawn out along his path
var _floor := Transform3D.IDENTITY ## the ground under him, y up from it
var _was_boosting := false
var _was_over := false
var _warm := false
var _carved := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sparks = VFX.sparks(self, Color(1.0, 0.52, 0.1))
	_scrape = VFX.sparks(self, Color(1.0, 0.62, 0.18))
	_spray = VFX.spray_emitter(self, 220, 0.36, 0.3)
	_slide = VFX.spray_emitter(self, 420, 0.5, 0.55)
	_mist = _make_mist()
	_tail = Node3D.new()
	add_child(_tail)
	_ribbon = VFX.trail(_tail, Color(0.1, 0.71, 1.0, 0.8), 0.2, 0.3)
	_ribbon.set("active", false)
	_shadow = _dark()
	_contact = _dark()
	for i in 2:
		var d := _dark()
		d.texture_albedo = _sole()
		d.size = Vector3(0.34, 0.3, 0.15)
		_trucks.append(d)
	_rush = _streaks()
	_glints = _make_glints()

## 0 up to a relaxed 6.5 m/s, clear at 9.
static func glint_strength(speed: float) -> float:
	return smoothstep(6.5, 9.0, speed) * lerpf(0.8, 1.0, smoothstep(9.0, 14.0, speed))

static func glint_length(speed: float) -> float:
	return clampf(speed * 0.085, 0.5, 1.3)

func apply_quality(q: int) -> void:
	((_glints.draw_pass_1 as PlaneMesh).material as ShaderMaterial).shader = load("res://look/shaders/%s.gdshader" % ("glint_low" if q == 0 else "glint"))

func _make_glints() -> GPUParticles3D:
	var pm := ShaderMaterial.new()
	pm.shader = load("res://look/shaders/glint_seed.gdshader")
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE
	sheet.material = VFX._shader("glint", {"energy": 0.75})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = sheet
	p.amount = 72
	p.lifetime = 0.36
	p.randomness = 1.0
	p.local_coords = false
	p.fixed_fps = 0
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 2, 12))
	add_child(p)
	return p

## The soft layer under the droplets: a low veil of tyre mist that dies within half a second.
func _make_mist() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 0.35, 1.0)
	pm.spread = 16.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.5
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.gravity = Vector3.ZERO
	pm.scale_curve = VFX._ramp([Vector2(0, 0.35), Vector2(1, 1.9)])
	pm.color = Color(0.5, 0.57, 0.7, 0.085)
	pm.color_ramp = VFX._life_ramp()
	var q := QuadMesh.new()
	q.size = Vector2(0.2, 0.2)
	q.material = VFX._shader("puff", {"noise_tex": Look.texture("noise.png"), "glow": 0.0})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = 40
	p.lifetime = 0.45
	p.local_coords = false
	p.emitting = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 8, 16))
	add_child(p)
	return p

## Thin lines rushing past the edges of the frame, in camera space.
func _streaks() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 0, 1)
	pm.emission_ring_radius = 6.5
	pm.emission_ring_inner_radius = 3.0
	pm.emission_ring_height = 6.0
	pm.direction = Vector3(0, 0, 1)
	pm.spread = 0.0
	pm.initial_velocity_min = 30.0
	pm.initial_velocity_max = 45.0
	pm.gravity = Vector3.ZERO
	pm.color = Color(0.65, 0.85, 1.0, 0.3)
	var q := QuadMesh.new()
	q.size = Vector2(0.014, 1.3)
	q.material = Look.light("streak", {"near_fade": 3.0})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = 46
	p.lifetime = 0.3
	p.local_coords = true
	p.fixed_fps = 0
	p.emitting = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-10, -10, -20), Vector3(20, 20, 30))
	add_child(p)
	return p

func _dark() -> Decal:
	var d := Decal.new()
	d.texture_albedo = _blob()
	d.texture_orm = _dull()
	d.cull_mask = 1
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.visible = false
	add_child(d)
	return d

static var _made: Dictionary = {}

## Darkest right at the contact, gone within a finger's breadth of the edge.
static func _sole() -> GradientTexture2D:
	if not _made.has("sole"):
		var t := _blob().duplicate(true) as GradientTexture2D
		t.gradient.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
		t.gradient.colors = PackedColorArray([Color(0, 0, 0, 1.0), Color(0, 0, 0, 0.92), Color(0, 0, 0, 0)])
		_made["sole"] = t
	return _made["sole"]

## Occlusion, roughness, metal of ground in a contact shadow. Black metal, because a wet street shows hardly any
## colour of its own: only this takes the mirror out of it.
static func _dull() -> ImageTexture:
	if not _made.has("dull"):
		var img := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0.0, 0.9, 1.0, 1.0))
		_made["dull"] = ImageTexture.create_from_image(img)
	return _made["dull"]

static func _blob() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0.95), Color(0, 0, 0, 0.7), Color(0, 0, 0, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	return t

## Every emitter on for the loading frames.
func warm(_at: Vector3) -> void:
	_warm = true

func cool() -> void:
	_warm = false

func _process(_delta: float) -> void:
	var g := get_node_or_null("/root/G")
	var p: Variant = g.get("player") if g else null
	if not (p is Node3D and is_instance_valid(p) and (p as Node3D).is_inside_tree()):
		return
	if p != _player:
		_player = p
		if _player.has_signal("landed"):
			_player.connect("landed", _on_landed)
	var state := int(_player.get("state"))
	var at := _player.get_global_transform_interpolated().origin
	var vel: Vector3 = _player.get("velocity")
	var speed := vel.length()
	var forward := -_player.global_basis.z
	var travel := vel / speed if speed > 0.5 else forward
	var back := Vector3(-travel.x, 0.0, -travel.z).normalized() if Vector2(travel.x, travel.z).length() > 0.05 else Vector3.BACK
	var aim := Basis(Vector3.UP.cross(back), Vector3.UP, back)

	_sparks.global_transform = Transform3D(aim, at + back * 0.24 + Vector3(0.0, 0.04, 0.0))
	# his body rides the last tenth of a second onto the rail: no sparks before the trucks touch
	var scene := get_tree().current_scene
	var visual: Variant = scene.get("visual") if scene else null
	var touching: bool = not (visual is Node and is_instance_valid(visual)) or visual.get("on_rail") != false
	_sparks.emitting = state == GRIND and speed > 1.5 and touching

	var drag: Variant = visual.get("drag_hand") if visual is Node and is_instance_valid(visual) else null
	var scraping: bool = drag is Vector3 and (drag as Vector3).is_finite()
	if scraping:
		_scrape.global_transform = Transform3D(aim, drag as Vector3)
	_scrape.emitting = scraping

	var rolling := (state == GROUND or state == MANUAL) and speed > 3.0
	# in a hard carve the wheels scrub: more water, thrown to the outside of the turn
	var carve := clampf(float(_player.get("carve_load")), 0.0, 1.0) if _player.get("carve_load") != null else 0.0
	var thrown := aim
	if carve > 0.01:
		var away := Vector3.UP.cross(back) * -signf(float(_player.get("carve_g"))) # + is a turn to the right, so the water goes left
		var z := (back + away * carve * 1.4).normalized()
		thrown = Basis(Vector3.UP.cross(z), Vector3.UP, z)
	_spray.global_transform = Transform3D(thrown, at + back * 0.38 + Vector3(0.0, 0.05, 0.0))
	_spray.emitting = rolling
	_spray.amount_ratio = maxf(clampf((speed - 3.0) / 10.0, 0.15, 1.0), carve)
	if absf(carve - _carved) > 0.05 or (carve == 0.0 and _carved > 0.0):
		_carved = carve
		var water := _spray.process_material as ParticleProcessMaterial
		water.initial_velocity_max = lerpf(3.4, 5.6, carve)
		water.color.a = lerpf(0.4, 0.75, carve)
	_mist.global_transform = Transform3D(aim, _spray.global_position)
	_mist.emitting = rolling and speed > 7.0
	# board turned across the direction of travel: powerslide, throw water ahead of the wheels
	var sideways := 1.0 - absf(forward.dot(travel))
	_slide.global_transform = Transform3D(Basis(Vector3.UP.cross(-back), Vector3.UP, -back), at + Vector3(0.0, 0.05, 0.0))
	_slide.emitting = rolling and sideways > 0.12
	_slide.amount_ratio = clampf(sideways * 2.0, 0.25, 1.0)

	_tail.global_position = at + back * 0.4 + Vector3(0.0, 0.08, 0.0)
	var boosting: bool = _player.get("boosting") == true
	var over: bool = _player.get("overclock") == true
	_ribbon.set("active", boosting or over)
	# in a fight the trail is a short hint, not a banner across the enemies
	_ribbon.set("width", lerpf(0.3 if over else 0.2, 0.13, Look.fight))
	_ribbon.set("seconds", lerpf(0.55 if over else 0.3, 0.16, Look.fight))
	# wider and longer, so it must burn bluer: white over an orange floor turns to butter
	var glow: ShaderMaterial = (_ribbon as MeshInstance3D).material_override
	glow.set_shader_parameter("core", 0.25 if over else 0.6)
	glow.set_shader_parameter("energy", (1.7 if over else 2.5) * lerpf(1.0, 0.5, Look.fight))
	if boosting and not _was_boosting and not over:
		VFX.burst(_tail.global_position, "boost")
	if over and not _was_over:
		VFX.burst(at + Vector3(0.0, 0.1, 0.0), "overclock")
	_was_boosting = boosting
	_was_over = over
	_drop_shadow(at, state)
	var lit := glint_strength(speed) * smoothstep(0.86, 0.97, _floor.basis.y.y) * lerpf(1.0, 0.5, Look.fight)
	_glints.emitting = (state == GROUND or state == MANUAL) and lit > 0.01
	if _glints.emitting:
		var up := _floor.basis.y
		var z := back.slide(up).normalized()
		_glints.global_transform = Transform3D(Basis(up.cross(z), up, z), _floor.origin)
		var seed_mat := _glints.process_material as ShaderMaterial
		seed_mat.set_shader_parameter("strength", lit)
		seed_mat.set_shader_parameter("reach", glint_length(speed))
	var flow: Variant = _player.get("flow")
	var cam := get_viewport().get_camera_3d()
	_rush.emitting = cam != null and speed > 6.0 and ((flow != null and int(flow) >= 3) or _player.get("boosting") == true)
	if cam:
		_rush.global_transform = cam.global_transform.translated_local(Vector3(0.0, 0.0, -11.0))

	if _warm:
		for emitter: GPUParticles3D in [_sparks, _scrape, _spray, _slide, _mist, _rush, _glints]:
			emitter.emitting = true
		_ribbon.set("active", true)

## How dark the ground is straight below him. It pales as he leaves it: the low lens behind him sees that spot far in front
## of his feet, and a dark disc there belonged to nobody. From high up it says where he will come down, so a little stays.
static func under_him(height: float) -> float:
	return lerpf(0.7, 0.12, smoothstep(0.05, 0.55, height)) + 0.2 * smoothstep(2.0, 3.5, height)

func _drop_shadow(at: Vector3, state: int) -> void:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3(0.0, 0.4, 0.0), at + Vector3(0.0, -18.0, 0.0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_shadow.visible = not hit.is_empty() and state != GRIND
	_contact.visible = _shadow.visible and at.y - (hit.position as Vector3).y < 0.6
	if hit.is_empty():
		for d in _trucks:
			d.visible = false
		return
	var ground: Vector3 = hit.position
	var height := maxf(0.0, at.y - ground.y)
	var size := 0.95 + minf(height, 6.0) * 0.22
	_shadow.size = Vector3(size, 0.5, size * 1.15)
	# laid along the slope he stands on, the dark line along his board
	var up: Vector3 = hit.normal
	_floor = Transform3D(Basis(Quaternion(Vector3.UP, up)), ground)
	var along := (-_player.global_basis.z).slide(up).normalized()
	if along.length() > 0.5:
		_contact.global_transform = Transform3D(Basis(along.cross(up), up, -along), ground)
	_contact.size = Vector3(0.36, 0.4, 1.05)
	_contact.modulate = Color(1, 1, 1, 0.95 * (1.0 - smoothstep(0.08, 0.6, height)))
	for i in 2:
		_trucks[i].visible = _contact.visible
		if _contact.visible and along.length() > 0.5:
			_trucks[i].global_transform = Transform3D(_contact.global_basis, ground + along * (0.21 if i == 0 else -0.21))
			_trucks[i].modulate = Color(1, 1, 1, 1.0 - smoothstep(0.04, 0.3, height))
	_shadow.global_position = ground
	_shadow.modulate = Color(1, 1, 1, under_him(height))

func _on_landed(impact: Variant = 0.0) -> void:
	if float(impact) > 2.0:
		VFX.burst(_player.global_position + Vector3(0.0, 0.05, 0.0), "shockwave" if float(impact) > 9.0 else "land")
