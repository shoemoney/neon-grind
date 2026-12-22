extends Node
## Everything that makes people sit in the scene: cloth sheen and skin scattering on Humanoids, a soft
## camera-side fill and a contact shadow for the ones nearby, breath in the cold rain, and keeping moving
## meshes out of the static global illumination.

const NPC_LAYER := 1 << 11 ## set on NPC meshes within reach of the fill light
const FILL_RANGE := 15.0
const BLOBS := 10

var _people: Array[Node3D] = []
var _blobs: Array[Decal] = []
var _fill: DirectionalLight3D
var _breath: GPUParticles3D
var _done_materials: Dictionary = {}
var _wait := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fill = DirectionalLight3D.new()
	_fill.light_color = Color(1.0, 0.9, 0.84)
	_fill.light_energy = 0.55
	_fill.light_specular = 0.35 # enough for a catch light in the eyes
	_fill.light_cull_mask = NPC_LAYER
	_fill.light_volumetric_fog_energy = 0.0
	_fill.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_fill)
	var shadow: GradientTexture2D = (load("res://look/rider_fx.gd") as GDScript).call("_blob")
	for i in BLOBS:
		var d := Decal.new()
		d.texture_albedo = shadow
		d.cull_mask = 1 # world surfaces only
		d.size = Vector3(0.9, 0.7, 0.9)
		d.upper_fade = 0.05
		d.lower_fade = 0.05
		d.modulate = Color(1, 1, 1, 0.75)
		d.visible = false
		add_child(d)
		_blobs.append(d)
	_breath = _make_breath()
	get_tree().node_added.connect(_on_node)
	_scan(get_tree().root)

func _scan(node: Node) -> void:
	_on_node(node)
	for c in node.get_children():
		_scan(c)

func _on_node(node: Node) -> void:
	if node is GeometryInstance3D:
		_dynamic_gi.call_deferred(node)
	var script: Script = node.get_script()
	if script and script.resource_path.ends_with("player/humanoid.gd"):
		_people.append(node as Node3D)
		_dress.call_deferred(node)

## Only the built city is static for global illumination; anything else may move.
func _dynamic_gi(node: GeometryInstance3D) -> void:
	if not is_instance_valid(node) or not node.is_inside_tree():
		return
	var g := get_node_or_null("/root/G")
	var city: Variant = g.get("city") if g else null
	if city is Node and is_instance_valid(city) and (city as Node).is_ancestor_of(node):
		return
	node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC

func _dress(person: Node) -> void:
	if not is_instance_valid(person):
		return
	var kind := str(person.get("kind"))
	for found: Node in person.find_children("*", "MeshInstance3D", true, false):
		var mi := found as MeshInstance3D
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m == null or _done_materials.has(m) or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue
			_done_materials[m] = true
			var title := m.resource_name
			var head := title.contains("head") or title.contains("face") or title.contains("skin")
			# sheen on cloth and leather, a soft edge scatter on skin
			m.rim_enabled = true
			m.rim = 0.18 if head else 0.3
			m.rim_tint = 0.7 if head else 0.45
			var mask := "res://assets/models/chars/%s_skin.png" % ("hero_head" if title.begins_with("hero_head") else kind)
			if not m.subsurf_scatter_enabled and ResourceLoader.exists(mask):
				m.subsurf_scatter_enabled = true
				m.subsurf_scatter_skin_mode = true
				m.subsurf_scatter_strength = 0.35
				m.subsurf_scatter_texture = load(mask)
			if head:
				m.metallic_specular = 0.45

func _make_breath() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.gravity = Vector3(0.0, 0.18, 0.0)
	pm.damping_min = 0.5
	pm.damping_max = 0.8
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.5))
	grow.add_point(Vector2(1, 2.4))
	var curve := CurveTexture.new()
	curve.curve = grow
	pm.scale_curve = curve
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.11)
	var m := ShaderMaterial.new()
	m.shader = load("res://look/shaders/puff.gdshader")
	m.set_shader_parameter("noise_tex", Look.texture("noise.png"))
	m.set_shader_parameter("glow", 0.08)
	q.material = m
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = 96
	p.lifetime = 1.1
	p.explosiveness = 0.0
	p.emitting = false
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 30, 80))
	add_child(p)
	return p

func _exhale(person: Node3D) -> void:
	if not person.has_method("bone_position"):
		return
	var head: Vector3 = person.global_transform * (person.call("bone_position", "head") as Vector3)
	var ahead := -person.global_basis.z.normalized()
	for i in 3:
		var xf := Transform3D(Basis.IDENTITY, head + ahead * 0.17 + Vector3(0.0, 0.03, 0.0))
		_breath.emit_particle(xf, ahead * (0.22 + 0.08 * i), Color(0.72, 0.78, 0.9, 0.3), Color.BLACK,
			GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_fill.global_basis = cam.global_basis.rotated(Vector3.UP, 0.35)
	_wait -= delta
	var refresh := _wait <= 0.0
	if refresh:
		_wait = 0.25
	var eye := cam.global_position
	var near: Array[Node3D] = []
	for i in range(_people.size() - 1, -1, -1):
		var p: Variant = _people[i]
		if not is_instance_valid(p):
			_people.remove_at(i)
			continue
		var person := p as Node3D
		if not person.is_inside_tree() or not person.is_visible_in_tree():
			continue
		var d := person.global_position.distance_to(eye)
		var is_hero := str(person.get("kind")) == "hero"
		if refresh and not is_hero:
			var bits := 1 | NPC_LAYER if d < FILL_RANGE else 1
			for m: Node in person.find_children("*", "MeshInstance3D", true, false):
				(m as MeshInstance3D).layers = bits
		if d < 22.0:
			if not is_hero:
				near.append(person)
			# each person breathes on their own clock
			var phase := fposmod(Time.get_ticks_msec() * 0.001 + person.get_instance_id() * 0.37, 3.2)
			if d < 12.0 and phase < delta:
				_exhale(person)
	for i in BLOBS:
		var d := _blobs[i]
		d.visible = i < near.size()
		if d.visible:
			d.global_position = near[i].global_position
