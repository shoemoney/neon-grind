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
var _spray: GPUParticles3D
var _slide: GPUParticles3D
var _tail: Node3D
var _ribbon: Node3D
var _shadow: Decal
var _contact: Decal ## the tight dark line right under the board
var _rush: GPUParticles3D
var _mist: GPUParticles3D
var _was_boosting := false
var _was_over := false
var _warm := false

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_sparks = VFX.sparks(self, Color(1.0, 0.52, 0.1))
	_spray = VFX.spray_emitter(self, 220, 0.36, 0.3)
	_slide = VFX.spray_emitter(self, 420, 0.5, 0.55)
	_mist = _make_mist()
	_tail = Node3D.new()
	add_child(_tail)
	_ribbon = VFX.trail(_tail, Color(0.1, 0.71, 1.0, 0.8), 0.2, 0.3)
	_ribbon.set("active", false)
	_shadow = _dark()
	_contact = _dark()
	_rush = _streaks()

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
	var m := ShaderMaterial.new()
	m.shader = load("res://look/shaders/streak.gdshader")
	m.set_shader_parameter("near_fade", 3.0)
	q.material = m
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
	d.cull_mask = 0xFFFFF & ~HERO_LAYER
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.visible = false
	add_child(d)
	return d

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
	_sparks.emitting = state == GRIND and speed > 1.5

	var rolling := (state == GROUND or state == MANUAL) and speed > 3.0
	_spray.global_transform = Transform3D(aim, at + back * 0.38 + Vector3(0.0, 0.05, 0.0))
	_spray.emitting = rolling
	_spray.amount_ratio = clampf((speed - 3.0) / 10.0, 0.15, 1.0)
	_mist.global_transform = _spray.global_transform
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
	var flow: Variant = _player.get("flow")
	var cam := get_viewport().get_camera_3d()
	_rush.emitting = cam != null and speed > 6.0 and ((flow != null and int(flow) >= 3) or _player.get("boosting") == true)
	if cam:
		_rush.global_transform = cam.global_transform.translated_local(Vector3(0.0, 0.0, -11.0))

	if _warm:
		for emitter: GPUParticles3D in [_sparks, _spray, _slide, _mist, _rush]:
			emitter.emitting = true
		_ribbon.set("active", true)

func _drop_shadow(at: Vector3, state: int) -> void:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3(0.0, 0.4, 0.0), at + Vector3(0.0, -18.0, 0.0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	_shadow.visible = not hit.is_empty() and state != GRIND
	_contact.visible = _shadow.visible and at.y - (hit.position as Vector3).y < 0.6
	if hit.is_empty():
		return
	var ground: Vector3 = hit.position
	var height := maxf(0.0, at.y - ground.y)
	var size := 0.95 + minf(height, 6.0) * 0.09
	_shadow.size = Vector3(size, 0.5, size * 1.15)
	# laid along the slope he stands on, the dark line along his board
	var up: Vector3 = hit.normal
	var along := (-_player.global_basis.z).slide(up).normalized()
	if along.length() > 0.5:
		_contact.global_transform = Transform3D(Basis(along.cross(up), up, -along), ground)
	_contact.size = Vector3(0.36, 0.4, 1.05)
	_contact.modulate = Color(1, 1, 1, 0.95 * (1.0 - smoothstep(0.08, 0.6, height)))
	_shadow.global_position = ground
	_shadow.modulate = Color(1, 1, 1, clampf(0.55 + height * 0.3, 0.55, 0.95) - clampf((height - 3.0) * 0.05, 0.0, 0.3))

func _on_landed(impact: Variant = 0.0) -> void:
	if float(impact) > 2.0:
		VFX.burst(_player.global_position + Vector3(0.0, 0.05, 0.0), "shockwave" if float(impact) > 9.0 else "land")
