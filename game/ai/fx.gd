extends RefCounted
## Razorback-coloured effects: pooled one-shot particles, the alert glyph.

const FONT := "res://assets/fonts/BlackOpsOne-Regular.ttf"
const PER_COLOR := 10

static var _pools: Dictionary = {}
static var _next: Dictionary = {}


## Short spray of glowing chips. size scales count speed; colour is the faction's.
static func pop(pos: Vector3, color: Color, size: float = 1.0) -> void:
	var key := "%s_%.1f" % [color.to_html(), size]
	var pool: Array = _pools.get(key, [])
	var host := (Engine.get_main_loop() as SceneTree).root
	if pool.size() > 0 and not is_instance_valid(pool[0]):
		pool.clear()
	if pool.size() < PER_COLOR:
		var p := _make(color, size)
		host.add_child(p)
		pool.append(p)
		_pools[key] = pool
	var i := int(_next.get(key, 0)) % pool.size()
	_next[key] = i + 1
	var n: GPUParticles3D = pool[i]
	n.global_position = pos
	n.restart()
	n.emitting = true


static func _make(color: Color, size: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int(18 * size)
	p.lifetime = 0.45
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 2.0 * size
	pm.initial_velocity_max = 6.0 * size
	pm.gravity = Vector3(0, -12, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(color.r * 2.0, color.g * 2.0, color.b * 2.0)
	q.material = m
	p.draw_pass_1 = q
	return p


static func glyph(parent: Node3D, text: String, color: Color, height: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	if ResourceLoader.exists(FONT):
		l.font = load(FONT)
	l.font_size = 120
	l.pixel_size = 0.006
	l.outline_size = 28
	l.modulate = color
	l.outline_modulate = Color(0.05, 0.0, 0.03)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.position.y = height
	l.visible = false
	parent.add_child(l)
	return l
