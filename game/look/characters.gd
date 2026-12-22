extends Node
## Everything that makes people sit in the scene: cloth sheen and skin scattering on Humanoids, a soft
## camera-side fill and a contact shadow for the ones nearby, breath in the cold rain, and keeping moving
## meshes out of the static global illumination.

const NPC_LAYER := 1 << 11 ## set on NPC meshes within reach of the fill light
const FILL := 1.25
const Cinema := preload("res://look/cinema.gd")
const Plain := preload("res://look/plain.gd")
const FILL_RANGE := 15.0
const BLOBS := 10
const FEET := 12 ## contact shadows under single feet, for the nearest six
const RIMS := 8 ## back lights shared by the nearest people
const RIM_RANGE := 15.0
## Whose side somebody is on, in the light on their back: it cuts jacket and legs out of the dark street,
## the neutral key on the other side leaves the face its own colour.
const ROLE_RIM: Dictionary = {
	"razorback": [Color(0.94, 0.46, 0.95), 1.9], "nova": [Color(1.0, 0.74, 0.36), 1.9],
	"boss": [Color(1.0, 0.5, 0.26), 3.2], "civil": [Color(0.6, 0.78, 1.0), 1.5],
}
const GLOW_CAP := 0.85 ## luminance an unshaded actor material may reach before it burns out to white
const LAMP_CAP := 1.3
const PERSON_SHADERS: PackedStringArray = ["res://player/character.gdshader", "res://player/people.gdshader"] ## everybody but the hero wears it
const NEAR_FADE := 0.86 ## how far things between the lens and the rider melt away

var _people: Array[Node3D] = []
var _blobs: Array[Decal] = []
var _fill: DirectionalLight3D
var _feet: Array[Decal] = []
var _rims: Array[OmniLight3D] = []
var _rim_on: Array[Node3D] = [] ## who each back light stands behind
var _rim_level: PackedFloat32Array = []
var _rim_keep: Array[bool] = []
var _rim_count := RIMS
var _share := 1.0
var _breath: GPUParticles3D
var _done_materials: Dictionary = {} ## by instance id: holding the material itself would keep it for ever
var _wait := 0.0
var _fading: Dictionary = {} ## instance id -> [node, meshes, amount]
var _capped: Dictionary = {} ## by instance id, likewise
var _bodies: Dictionary = {} ## instance id -> meshes of a person near the lens

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 50 # after the camera
	_fill = DirectionalLight3D.new()
	_fill.light_color = Color(1.0, 0.94, 0.9)
	_fill.light_energy = FILL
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
		d.size = Vector3(0.9, 0.24, 0.9) # low: the box darkens his own shins too
		d.upper_fade = 0.05
		d.lower_fade = 0.05
		d.modulate = Color(1, 1, 1, 0.75)
		d.visible = false
		add_child(d)
		_blobs.append(d)
	for i in FEET:
		var d := _blobs[0].duplicate() as Decal
		d.size = Vector3(0.2, 0.12, 0.38)
		add_child(d)
		_feet.append(d)
	for i in RIMS:
		var l := OmniLight3D.new()
		l.omni_range = 1.9 # his own back, not the front of the man behind him
		l.omni_attenuation = 0.6
		l.light_specular = 0.3
		l.light_cull_mask = NPC_LAYER
		l.light_volumetric_fog_energy = 0.0
		l.visible = false
		add_child(l)
		_rims.append(l)
		_rim_on.append(null)
		_rim_level.append(0.0)
		_rim_keep.append(false)
	_breath = _make_breath()
	get_tree().node_added.connect(_on_node)
	_scan(get_tree().root)

## How much of the everyday character light a film scene keeps, 0..1.
func set_people_light(k: float) -> void:
	_fill.light_energy = FILL * k
	_share = k

func apply_quality(q: int) -> void:
	_rim_count = [3, 6, RIMS][q]

static func role(kind: String) -> String:
	if kind.begins_with("ped"):
		return "civil"
	if kind == "boss":
		return "boss"
	return "nova" if kind in ["enforcer", "drone", "cop"] else "razorback"

## A light stays with its person and fades; it only changes hands in the dark, so nobody blinks.
func _back_light(near: Array[Node3D], cam: Camera3D, refresh: bool, real: float) -> void:
	var eye := cam.global_position
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	if refresh:
		var want: Array[Node3D] = []
		var stay: Array[Node3D] = [] # a little longer than `want`, so two people at the edge do not trade it back and forth
		for p in near:
			if p.global_position.distance_to(eye) < RIM_RANGE and stay.size() < _rim_count + 2:
				stay.append(p)
			if want.size() < _rim_count and p.global_position.distance_to(eye) < RIM_RANGE:
				want.append(p)
		for i in RIMS:
			var who: Variant = _rim_on[i]
			_rim_keep[i] = is_instance_valid(who) and stay.has(who)
			if _rim_keep[i]:
				want.erase(who)
			elif _rim_level[i] <= 0.0:
				_rim_on[i] = null
		for i in RIMS:
			if _rim_on[i] == null and not want.is_empty():
				_rim_on[i] = want.pop_front()
				_rim_keep[i] = true
				var look: Array = ROLE_RIM[role(str(_rim_on[i].get("kind")))]
				_rims[i].light_color = look[0]
				_rims[i].set_meta("power", look[1])
	for i in RIMS:
		var who: Variant = _rim_on[i]
		var there: bool = is_instance_valid(who) and (who as Node3D).is_inside_tree() and (who as Node3D).is_visible_in_tree()
		var level := 0.0
		if there and _rim_keep[i]:
			var d := (who as Node3D).global_position.distance_to(eye)
			level = (1.0 - smoothstep(RIM_RANGE - 4.0, RIM_RANGE, d)) * smoothstep(1.6, 3.6, d) # nobody at the lens needs lifting out
		_rim_level[i] = move_toward(_rim_level[i], level, real * 4.0)
		_rims[i].visible = _rim_level[i] * _share > 0.01
		_rims[i].light_energy = _rim_level[i] * _share * float(_rims[i].get_meta("power", 0.0))
		if there:
			var at := (who as Node3D).get_global_transform_interpolated().origin
			var away := at - eye
			away.y = 0.0
			away = away.normalized()
			_rims[i].global_position = at + away * 0.85 + away.cross(Vector3.UP) * 0.55 + Vector3(0.0, 1.35, 0.0)

## Two soft dark prints where the soles meet the street; a lifted foot loses its print.
func _footprints(near: Array[Node3D]) -> void:
	for i in FEET:
		var d := _feet[i]
		var person: Node3D = near[i / 2] if i / 2 < near.size() else null
		d.visible = person != null and person.has_method("bone_position")
		if not d.visible:
			continue
		var foot: Vector3 = person.global_transform * (person.call("bone_position", "foot.L" if i % 2 == 0 else "foot.R") as Vector3)
		var lift := foot.y - person.global_position.y
		d.global_transform = Transform3D(person.global_basis.orthonormalized(), Vector3(foot.x, person.global_position.y, foot.z) - person.global_basis.z.normalized() * 0.06)
		d.modulate.a = 0.9 * (1.0 - smoothstep(0.12, 0.35, lift))

func _scan(node: Node) -> void:
	_on_node(node)
	for c in node.get_children():
		_scan(c)

func _on_node(node: Node) -> void:
	if node is GeometryInstance3D:
		_dynamic_gi.call_deferred(node)
	var script: Script = node.get_script()
	if script and script.resource_path.ends_with("player/humanoid.gd"):
		if not _people.has(node): # bodies from the warm-up shelf come in a second time
			_people.append(node as Node3D)
		_dress.call_deferred(node)
	if node is GeometryInstance3D or node is OmniLight3D:
		_tame.call_deferred(node)

## Glowing parts of enemies and the boss arena keep their hue instead of clipping to white-orange.
func _tame(found: Variant) -> void: # untyped: it may be freed before the deferred call
	if not is_instance_valid(found) or not (found as Node).is_inside_tree():
		return
	var node := found as Node
	var light := node as OmniLight3D
	var mi := node as MeshInstance3D
	var m := (mi.material_override if mi else null) as StandardMaterial3D
	if light == null and (m == null or m.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED or _capped.has(m.get_instance_id())):
		return
	var owned := false
	var up := node.get_parent()
	while up and not owned:
		var s: Script = up.get_script()
		owned = s != null and s.resource_path.begins_with("res://ai/")
		up = up.get_parent()
	if not owned:
		return
	if light:
		light.light_energy = minf(light.light_energy, LAMP_CAP)
		return
	_capped[m.get_instance_id()] = true
	# added light stacks, so each layer gets a smaller share
	m.albedo_color = Look.tame(m.albedo_color, GLOW_CAP * (0.5 if m.blend_mode == BaseMaterial3D.BLEND_MODE_ADD else 1.0))

## Anything standing between the lens and the rider: actors, cars and whatever joins "look_fade".
func _clear_view(cam: Camera3D, delta: float) -> void:
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	if not (player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree()):
		return
	var hero: Vector3 = (player as Node3D).global_position + Vector3(0.0, 1.0, 0.0)
	if _wait >= 0.25: # just refreshed: look for new candidates near the lens
		var scene := get_tree().current_scene
		var crowd: Variant = scene.get("crowd") if scene else null
		var list: Array = get_tree().get_nodes_in_group("vehicles") + get_tree().get_nodes_in_group("look_fade")
		if crowd is Node and is_instance_valid(crowd):
			list.append_array(crowd.get("actors"))
		for n: Variant in list:
			if is_instance_valid(n) and n is Node3D and n != player and not _fading.has((n as Node3D).get_instance_id()) and (n as Node3D).global_position.distance_to(cam.global_position) < 9.0:
				var parts := (n as Node3D).find_children("*", "GeometryInstance3D", true, false)
				if n is GeometryInstance3D:
					parts.append(n)
				_fading[(n as Node3D).get_instance_id()] = [n, parts, 0.0]
	for id: int in _fading.keys():
		var row: Array = _fading[id]
		if not is_instance_valid(row[0]) or not (row[0] as Node3D).is_inside_tree():
			_fading.erase(id)
			continue
		var node := row[0] as Node3D
		var wide: float = node.get_meta("fade_wide", 1.5 if node.is_in_group("vehicles") else 0.6)
		var lift: float = node.get_meta("fade_lift", 0.9)
		var want := blocking(cam.global_position, hero, node.global_position + Vector3(0.0, lift, 0.0), wide) * NEAR_FADE
		var now := move_toward(float(row[2]), want, delta * 6.0)
		if not is_equal_approx(now, float(row[2])):
			row[2] = now
			for m: Variant in row[1]:
				if not is_instance_valid(m):
					continue
				var body := m as MeshInstance3D
				if body and body.mesh and body.mesh.get_surface_count() > 0 and Look.cuts_away(body.get_active_material(0)):
					pass # the body dissolves in its own shader
				else:
					(m as GeometryInstance3D).transparency = now
		elif now == 0.0 and node.global_position.distance_to(cam.global_position) > 11.0:
			_fading.erase(id)

## True where any part of a body centred at `at` may be dissolving (see cut_person in sight.gdshaderinc).
static func dissolves(eye: Vector3, rider: Vector3, at: Vector3) -> bool:
	if eye.is_equal_approx(rider):
		return false
	if at.distance_to(eye) < 2.7:
		return true
	var line := rider - eye
	var reach := line.length()
	var along := (at - eye).dot(line / reach)
	return along > 0.0 and along < reach and (at - eye - line / reach * along).length() < 2.0

## The role outline is a second skin: with the body dissolved it would show as a solid blob.
func _outline(body: MeshInstance3D, on: bool) -> void:
	if not on and body.material_overlay != null:
		body.set_meta("look_outline", body.material_overlay)
		body.material_overlay = null
	elif on and body.material_overlay == null and body.has_meta("look_outline"):
		body.material_overlay = body.get_meta("look_outline")
		body.remove_meta("look_outline")

## A body that has to go goes dot by dot, as a solid figure. The transparency its owner gave it would show a
## heap of its inner surfaces instead.
func _melt(person: Node3D, bodies: Array) -> void:
	var owner_: Node = person.get_parent()
	var gone: Variant = owner_.get("_fade") if owner_ else null
	if not gone is float:
		return
	for m: Variant in bodies:
		if not is_instance_valid(m) or (m as MeshInstance3D).mesh == null:
			continue
		var mi := m as MeshInstance3D
		if mi.transparency == 0.0 and gone == 0.0 and not mi.has_meta("melting"):
			continue
		if not _melts(mi.get_active_material(0)):
			continue
		mi.transparency = 0.0
		mi.set_instance_shader_parameter("melt", gone)
		if gone > 0.0:
			mi.set_meta("melting", true)
		else:
			mi.remove_meta("melting")

static func _melts(m: Material) -> bool:
	var sm := m as ShaderMaterial
	return sm != null and sm.shader != null and sm.shader.resource_path in PERSON_SHADERS and sm.shader.code.contains("#define PERSON")

## Let the dissolve reach everyone who is not the hero.
func _open_sight(mi: MeshInstance3D) -> void:
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i) as ShaderMaterial
		if m and m.shader and m.shader.resource_path in PERSON_SHADERS:
			Look.cut_away_material(m)

## 0..1: how much a body of this half width at `at` hides the rider from the eye.
static func blocking(eye: Vector3, hero: Vector3, at: Vector3, wide: float) -> float:
	var line := hero - eye
	var reach := line.length()
	if reach < 0.5:
		return 0.0
	var along := (at - eye).dot(line / reach)
	if along < -wide or along > reach - 0.7 - wide * 0.5:
		return 0.0
	var off := (at - eye - line / reach * along).length()
	# the closer to the lens, the more of the frame it fills
	var room := wide + 0.35 + clampf(1.6 - along, 0.0, 1.6) * 0.7
	return 1.0 - smoothstep(room, room + 0.6, off)

## Only the built city is static for global illumination; anything else may move.
func _dynamic_gi(found: Variant) -> void:
	if not is_instance_valid(found) or not (found as Node).is_inside_tree():
		return
	var node := found as GeometryInstance3D
	var g := get_node_or_null("/root/G")
	var city: Variant = g.get("city") if g else null
	if city is Node and is_instance_valid(city) and (city as Node).is_ancestor_of(node):
		return
	node.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC

## Everything a person wears or is made of, finished before it is first shown: a change afterwards would be translated
## as one more shader text. Skin, body and clothes of a kind share one text each (with a normal map, without, painted).
static func wear(m: StandardMaterial3D, kind: String) -> StandardMaterial3D:
	_sheen(m, kind)
	m.set_meta("worn", "yes") # no bool: the swatch book tells materials apart by those
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return Plain.tidy(m, true)
	if m.normal_enabled:
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if not m.emission_enabled: # tinted glow masks need the product: nothing times nothing for the rest
			m.emission_enabled = true
			m.emission = Color.BLACK
		m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m
	return Plain.tidy(m, true)

## Sheen on cloth and leather, a soft edge scatter on skin.
static func _sheen(m: BaseMaterial3D, kind: String) -> void:
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return
	var title := m.resource_name
	var head := title.contains("head") or title.contains("face") or title.contains("skin")
	m.rim_enabled = true
	m.rim = 0.06 if head else 0.16
	m.rim_tint = 0.7 if head else 0.45
	var mask := "res://assets/models/chars/%s_skin.png" % ("hero_head" if title.begins_with("hero_head") else kind)
	if not m.subsurf_scatter_enabled and ResourceLoader.exists(mask):
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_skin_mode = true
		m.subsurf_scatter_strength = 0.2
		m.subsurf_scatter_texture = load(mask)
	if head:
		m.metallic_specular = 0.4
	if kind != "" and title.begins_with("hero_"):
		var k := hero_tone()
		m.albedo_color = Color(m.albedo_color.r * k, m.albedo_color.g * k, m.albedo_color.b * k)

## His lamps are set for a black jacket in a dark street; pale skin under them ran into the top of the scale and
## lost its modelling. So the skin takes less of the light: head, arm and the skin round his eyes together or not at all.
const SKIN_TONE := 0.76
const EYES := "res://player/face_eyes.gdshader"
static func hero_tone() -> float:
	return SKIN_TONE if (load(EYES) as Shader).code.contains("uniform float tone") else 1.0

func _dress(found: Variant) -> void:
	if not is_instance_valid(found):
		return
	var person := found as Node
	var kind := str(person.get("kind"))
	for part: Node in person.find_children("*", "MeshInstance3D", true, false):
		var mi := part as MeshInstance3D
		mi.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
		if mi.mesh == null:
			continue
		if kind != "hero":
			_open_sight(mi)
		for i in mi.mesh.get_surface_count():
			var lids := mi.get_active_material(i) as ShaderMaterial
			if kind == "hero" and lids and lids.shader and lids.shader.resource_path == EYES:
				lids.set_shader_parameter("tone", hero_tone())
			var m := mi.get_active_material(i) as BaseMaterial3D
			if m == null or m.has_meta("worn") or _done_materials.has(m.get_instance_id()) or m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
				continue
			_done_materials[m.get_instance_id()] = true
			if m.resource_name.begins_with("mouth_"):
				continue
			_sheen(m, kind if m.normal_enabled else "") # the skin mask belongs to the body's own texture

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
	pm.color = Color(0.2, 0.22, 0.26, 0.13) # emit_particle() cannot set it: without this every breath is a solid white ball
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
		_breath.emit_particle(xf, ahead * (0.22 + 0.08 * i), Color(0.2, 0.22, 0.26, 0.13), Color.BLACK,
			GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_fill.global_basis = (cam.global_basis * Basis(Vector3.UP, -0.95)) * Basis(Vector3.RIGHT, -0.55) # from the side and above: faces get a lit half and a shaded half
	_wait -= delta
	var refresh := _wait <= 0.0
	if refresh:
		_wait = 0.25
	_clear_view(cam, delta)
	var eye := cam.global_position
	var near: Array[Node3D] = []
	var state := get_node_or_null("/root/G")
	var player: Variant = state.get("player") if state else null
	var rider := eye # nobody is between the lens and itself
	if player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree() and state.get("state") == "play":
		rider = (player as Node3D).global_position + Vector3(0.0, 0.95, 0.0)
	for i in range(_people.size() - 1, -1, -1):
		var p: Variant = _people[i]
		if not is_instance_valid(p):
			_people.remove_at(i)
			_bodies.clear() # refilled within a quarter second
			continue
		var person := p as Node3D
		if not person.is_inside_tree() or not person.is_visible_in_tree():
			continue
		var d := person.global_position.distance_to(eye)
		var is_hero := str(person.get("kind")) == "hero"
		if refresh and not is_hero:
			var bits := 1 | NPC_LAYER if d < FILL_RANGE else 1
			var parts := person.find_children("*", "MeshInstance3D", true, false)
			_bodies[person.get_instance_id()] = parts
			for m: Node in parts:
				Look.set_layers(m as MeshInstance3D, bits | ((m as MeshInstance3D).layers & Cinema.LAYER))
		if not is_hero and d < 14.0 and _bodies.has(person.get_instance_id()):
			_melt(person, _bodies[person.get_instance_id()])
		if not is_hero and d < 9.0 and _bodies.has(person.get_instance_id()):
			var chest: Vector3 = person.global_transform * (person.call("bone_position", "chest") as Vector3) if person.has_method("bone_position") else person.global_position + Vector3.UP
			var clear := not dissolves(eye, rider, chest)
			for m: Variant in _bodies[person.get_instance_id()]:
				if is_instance_valid(m) and (m as MeshInstance3D).mesh and Look.cuts_away((m as MeshInstance3D).get_active_material(0)):
					_outline(m, clear)
		if d < 22.0:
			if not is_hero:
				near.append(person)
			# each person breathes on their own clock
			var phase := fposmod(Time.get_ticks_msec() * 0.001 + person.get_instance_id() * 0.37, 3.2)
			if d < 12.0 and phase < delta:
				_exhale(person)
	_back_light(near, cam, refresh, delta / maxf(Engine.time_scale, 0.01))
	_footprints(near)
	for i in BLOBS:
		var d := _blobs[i]
		d.visible = i < near.size()
		if d.visible:
			d.global_position = near[i].global_position
