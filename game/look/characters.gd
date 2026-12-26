extends Node
## Everything that makes people sit in the scene: cloth sheen and skin scattering on Humanoids, a soft
## camera-side fill and a contact shadow for the ones nearby, breath in the cold rain, and keeping moving
## meshes out of the static global illumination.

const DISSOLVE := 0.08 ## seconds a man near the lens takes to go or to come back
const NEAR_LENS := 5.5 ## metres
const NPC_LAYER := 1 << 11 ## set on NPC meshes within reach of the fill light
const PEOPLE := 1 << 14 ## instead of the world's layer 1: shadows laid on the ground must not lie on shins
const FILL := 1.25
const Cinema := preload("res://look/cinema.gd")
const Plain := preload("res://look/plain.gd")
const FILL_RANGE := 15.0
const SHADOWS := 16 ## people near the lens with a shadow under body and soles
const SHADOW_RANGE := 20.0
const SHADOW_TIER := [6, 10, SHADOWS]
const RIMS := 8 ## back lights shared by the nearest people
const RIM_RANGE := 15.0
const BOSS_RANGE := 45.0 ## he is the one to be seen from across the arena
## Whose side somebody is on, in the light on their back: it cuts jacket and legs out of the dark street,
## the neutral key on the other side leaves the face its own colour.
const ROLE_RIM: Dictionary = {
	"razorback": [Color(0.94, 0.46, 0.95), 1.9], "nova": [Color(1.0, 0.74, 0.36), 1.9],
	"boss": [Color(0.72, 0.84, 1.0), 4.5], "civil": [Color(0.6, 0.78, 1.0), 1.5],
}
const GLOW_CAP := 0.85 ## luminance an unshaded actor material may reach before it burns out to white
const LAMP_CAP := 1.3
const PERSON_SHADERS: PackedStringArray = ["res://player/character.gdshader", "res://player/people.gdshader", GEAR, "res://assets/tex/gang/gang_gear.gdshader"] ## everybody but the hero wears it
const GEAR := "res://player/gear.gdshader"
const NEAR_FADE := 0.86 ## how far things between the lens and the rider melt away

var _people: Array[Node3D] = []
var _blobs: Array[Decal] = []
var _fill: DirectionalLight3D
var _feet: Array[Decal] = [] ## two for each of _blobs
var _ground: Dictionary = {} ## instance id -> [Plane under him, when to look again]
var _shadow_count := SHADOWS
var _rims: Array[OmniLight3D] = []
var _rim_on: Array[Node3D] = [] ## who each back light stands behind
var _rim_level: PackedFloat32Array = []
var _rim_keep: Array[bool] = []
var _rim_count := RIMS
var _share := 1.0
var near_people: Array[Node3D] = [] ## within 22 m of the lens, nearest first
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
	for i in SHADOWS:
		_blobs.append(_print(Vector3(0.95, 0.5, 0.95), false))
		for k in 2:
			_feet.append(_print(Vector3(0.2, 0.3, 0.4), true))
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

func _print(size: Vector3, sole: bool) -> Decal:
	var d := Decal.new()
	var fx: GDScript = load("res://look/rider_fx.gd")
	d.texture_albedo = fx.call("_sole" if sole else "_blob")
	d.texture_orm = fx.call("_dull")
	d.cull_mask = 1 # world surfaces only
	d.size = size
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.distance_fade_enabled = true
	d.distance_fade_begin = SHADOW_RANGE - 5.0
	d.distance_fade_length = 5.0
	d.visible = false
	add_child(d)
	return d

func apply_quality(q: int) -> void:
	_shadow_count = SHADOW_TIER[q]
	_rim_count = [3, 6, RIMS][q]

static func role(kind: String) -> String:
	if kind.begins_with("ped"):
		return "civil"
	if kind == "boss":
		return "boss"
	return "nova" if kind in ["enforcer", "drone", "cop"] else "razorback"

static func _is_boss(who: Node3D) -> bool:
	return role(str(who.get("kind"))) == "boss"

static func _rim_reach(who: Node3D) -> float:
	return BOSS_RANGE if _is_boss(who) else RIM_RANGE

## A light stays with its person and fades; it only changes hands in the dark, so nobody blinks.
func _back_light(near: Array[Node3D], cam: Camera3D, refresh: bool, real: float) -> void:
	var eye := cam.global_position
	near.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	if refresh:
		var want: Array[Node3D] = []
		var stay: Array[Node3D] = [] # a little longer than `want`, so two people at the edge do not trade it back and forth
		for p in near:
			if p.global_position.distance_to(eye) < _rim_reach(p) and stay.size() < _rim_count + 2:
				stay.append(p)
			if want.size() < _rim_count and p.global_position.distance_to(eye) < _rim_reach(p):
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
			var reach := _rim_reach(who)
			level = (1.0 - smoothstep(reach - 4.0, reach, d)) * smoothstep(1.6, 3.6, d) # nobody at the lens needs lifting out
		_rim_level[i] = move_toward(_rim_level[i], level, real * 4.0)
		_rims[i].visible = _rim_level[i] * _share > 0.01
		_rims[i].light_energy = _rim_level[i] * _share * float(_rims[i].get_meta("power", 0.0))
		if there:
			var at := (who as Node3D).get_global_transform_interpolated().origin
			var away := at - eye
			away.y = 0.0
			away = away.normalized()
			var big := _is_boss(who)
			_rims[i].omni_range = 5.0 if big else 1.9
			if big: # over his shoulder: head and coat get a cold edge against all the gold
				var chest: Vector3 = (who as Node3D).global_transform * ((who as Node3D).call("bone_position", "chest") as Vector3)
				_rims[i].global_position = chest + away * 2.2 + away.cross(Vector3.UP) * 1.0 + Vector3(0.0, 1.5, 0.0) # well behind him: an edge, not a wash
			else:
				_rims[i].global_position = at + away * 0.85 + away.cross(Vector3.UP) * 0.55 + Vector3(0.0, 1.35, 0.0)

## The ground under somebody, asked for ten times a second: he runs up banks and over kerbs.
func _under(person: Node3D, now: float) -> Plane:
	var id := person.get_instance_id()
	var known: Variant = _ground.get(id)
	if known and now < float(known[1]):
		return known[0]
	var at := person.global_position
	var hit := person.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.7, at + Vector3.DOWN * 2.5, 1))
	var plane := Plane(hit.normal, hit.position) if not hit.is_empty() else Plane(Vector3.UP, at + Vector3.DOWN * 50.0)
	_ground[id] = [plane, now + 0.08 + fmod(id * 0.013, 0.05)]
	return plane

static func _drop(on: Plane, p: Vector3) -> Vector3:
	return Vector3(p.x, (on.d - on.normal.x * p.x - on.normal.z * p.z) / maxf(on.normal.y, 0.2), p.z)

## Dark where he meets the street: a tight print under each sole that dies as the foot lifts, dull, so it takes the
## shine off wet ground too; and a soft patch under the body, longer when he lies.
func _shade(near: Array[Node3D]) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if _ground.size() > 80:
		_ground.clear()
	for i in SHADOWS:
		var person: Node3D = near[i] if i < mini(near.size(), _shadow_count) else null
		var body := _blobs[i]
		var there := person != null and person.has_method("bone_position")
		body.visible = there
		_feet[i * 2].visible = there
		_feet[i * 2 + 1].visible = there
		if not there:
			continue
		var gone: Variant = person.get_parent().get("_fade")
		var left: float = 1.0 - (gone if gone is float else 0.0) # his dark on the ground goes with him
		var on := _under(person, now)
		var ahead := (-person.global_basis.z).slide(on.normal).normalized()
		if ahead.length() < 0.5:
			ahead = Vector3.FORWARD
		var lay := Basis(ahead.cross(on.normal), on.normal, -ahead)
		var sole: float = person.call("ankle_height") if person.has_method("ankle_height") else 0.09
		for k in 2:
			var foot: Vector3 = person.global_transform * (person.call("bone_position", "foot.L" if k == 0 else "foot.R") as Vector3)
			var at := _drop(on, foot)
			var lift := foot.y - at.y - sole
			_feet[i * 2 + k].global_transform = Transform3D(lay, at + ahead * 0.06)
			_feet[i * 2 + k].modulate.a = left * (1.0 - smoothstep(0.03, 0.22, lift))
		var hips: Vector3 = person.global_transform * (person.call("bone_position", "hips") as Vector3)
		var under := _drop(on, hips)
		var high := hips.y - under.y
		var lying := 1.0 - smoothstep(0.35, 0.65, high)
		body.global_transform = Transform3D(lay, under)
		body.size = Vector3(lerpf(0.95, 1.15, lying), 0.5, lerpf(0.95, 1.9, lying))
		body.modulate.a = left * lerpf(0.8, 0.92, lying) * (1.0 - smoothstep(1.1, 2.4, high))

## Where people stand on screen, nearest first: [middle x, y, half width, half height] in screen shares.
static func boxes(cam: Camera3D, list: Array, size: Vector2) -> PackedVector4Array:
	var out: PackedVector4Array = []
	out.resize(8)
	var n := 0
	for p: Variant in list:
		if n >= 8:
			break
		if not is_instance_valid(p) or not (p as Node3D).is_inside_tree():
			continue
		var mid := (p as Node3D).global_position + Vector3.UP * 0.9
		if cam.is_position_behind(mid):
			continue
		var at := cam.unproject_position(mid) / size
		var tall := 1.05 / maxf(cam.global_position.distance_to(mid), 0.8) / tan(deg_to_rad(cam.fov) * 0.5) * 0.5
		out[n] = Vector4(at.x, at.y, tall * 0.6 * size.y / size.x, tall)
		n += 1
	return out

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
	var mats: Array[StandardMaterial3D] = []
	if mi:
		var over := mi.material_override as StandardMaterial3D
		if over:
			mats.append(over)
		elif mi.mesh and mi.mesh.has_meta("welded"): # its parts' materials are on its surfaces (core/weld.gd)
			for i in mi.mesh.get_surface_count():
				var own := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if own:
					mats.append(own)
	mats = mats.filter(func(m: StandardMaterial3D) -> bool: return m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED and not _capped.has(m.get_instance_id()))
	if light == null and mats.is_empty():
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
	for m in mats:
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
			if "_fade" in node: # a person: _melt() has the last word on all of him, or two hands pull at his gear
				node.set_meta("look_near", now)
				continue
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

## Everything on somebody whose body goes dot by dot goes the same way: hats, bags, weapons, what hangs beside him on his actor
## (a shield, a hover-board). Plain materials are swapped here for player/gear.gdshader with the same numbers, so new gear needs
## no word about it. Left alone: things that blend (flames, the flare on a shield) and the sign over his head.
## Returns all that belongs to him.
func _fit(person: Node3D, parts: Array) -> Array:
	var owner_: Node = person.get_parent()
	if owner_ == null or not "_fade" in owner_: # nobody who fades: an actor in the opening film, whose blade is lit by hand
		return parts
	var kit: Array = owner_.find_children("*", "MeshInstance3D", true, false)
	person.set_meta("dotted", _dotted(parts))
	if not person.get_meta("dotted"):
		return parts
	for part: Variant in kit:
		var mi := part as MeshInstance3D
		if mi.mesh == null or mi.has_meta("fitted") or mi.get_parent() == owner_:
			continue
		mi.set_meta("fitted", true)
		if mi.material_override:
			_tame(mi)
			var whole := gear(mi.material_override)
			if whole:
				mi.material_override = whole
		else:
			for i in mi.mesh.get_surface_count():
				var own := gear(mi.get_active_material(i))
				if own:
					mi.set_surface_override_material(i, own)
		_open_sight(mi)
	return kit

## Whether the body itself is one that melts. Voss is not: he and all on him go by transparency, together.
static func _dotted(parts: Array) -> bool:
	for part: Variant in parts:
		var mi := part as MeshInstance3D
		if mi.mesh and mi.mesh.get_surface_count() > 0 and _melts(mi.get_active_material(0)) and (mi.get_active_material(0) as ShaderMaterial).shader.resource_path != GEAR:
			return true
	return false

## The same material as one that can melt, or null when it is not a plain solid one.
static func gear(from: Material) -> ShaderMaterial:
	var m := from as StandardMaterial3D
	if m == null or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return null
	if m.has_meta("gear"):
		return m.get_meta("gear")
	var out := ShaderMaterial.new()
	out.resource_name = m.resource_name
	out.shader = load(GEAR)
	out.set_shader_parameter("colour", m.albedo_color)
	if m.albedo_texture:
		out.set_shader_parameter("colour_tex", m.albedo_texture)
	out.set_shader_parameter("painted", 1.0 if m.vertex_color_use_as_albedo else 0.0)
	out.set_shader_parameter("metal", m.metallic)
	out.set_shader_parameter("rough", m.roughness)
	out.set_shader_parameter("shine", m.metallic_specular)
	if m.rim_enabled:
		out.set_shader_parameter("rim", m.rim)
		out.set_shader_parameter("rim_tint", m.rim_tint)
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		out.set_shader_parameter("lamp", 1.0)
	elif m.emission_enabled:
		out.set_shader_parameter("glow", m.emission)
		out.set_shader_parameter("glow_energy", m.emission_energy_multiplier)
	m.set_meta("gear", out)
	return out

## Fading, or not yet back from it. Asked at any distance: one who was knocked out of reach was drawn see-through instead,
## and the first one stopped the game for 14 to 22 ms while the engine built what it needs for that.
static func _going(person: Node3D) -> bool:
	if person.has_meta("melting"):
		return true
	var owner_: Node = person.get_parent()
	var gone: Variant = owner_.get("_fade") if owner_ else null
	return gone is float and gone > 0.0

## A body that has to go goes dot by dot, as a solid figure. The transparency its owner gave it would show a
## heap of its inner surfaces instead.
func _melt(person: Node3D, bodies: Array) -> void:
	var owner_: Node = person.get_parent()
	var gone: Variant = owner_.get("_fade") if owner_ else null
	if not gone is float:
		return
	if not person.get_meta("dotted", true):
		var most := maxf(gone, float(owner_.get_meta("look_near", 0.0)))
		if most > 0.0 or person.has_meta("melting"):
			for m: Variant in bodies:
				if is_instance_valid(m):
					(m as MeshInstance3D).transparency = most
			if most > 0.0:
				person.set_meta("melting", true)
			else:
				person.remove_meta("melting")
		return
	var shown := _whole_or_gone(person, owner_, gone)
	for m: Variant in bodies:
		if not is_instance_valid(m) or (m as MeshInstance3D).mesh == null:
			continue
		var mi := m as MeshInstance3D
		var gone_now: float = shown
		if not owner_.is_ancestor_of(mi): # knocked out of his hand: from now on a thing of its own
			gone_now = 0.0
		if mi.transparency == 0.0 and gone_now == 0.0 and not mi.has_meta("melting"):
			continue
		if not _melts(mi.get_active_material(0)):
			# a flame or a flare has no dots: light added to the picture has to thin out faster to be gone when he is
			if mi.get_parent() != owner_: # the sign over his head is not his
				mi.transparency = 1.0 - pow(1.0 - gone_now, 3.0)
			continue
		mi.transparency = 0.0
		mi.set_instance_shader_parameter("melt", gone_now)
		if gone_now > 0.0:
			mi.set_meta("melting", true)
		else:
			mi.remove_meta("melting")

## A living man near the lens is drawn whole or not at all: whatever his owner asks for in between, he goes over to one
## of the two in DISSOLVE seconds. A beaten man clears away at his own pace, and so does anybody further off.
func _whole_or_gone(person: Node3D, owner_: Node, gone: float) -> float:
	var cam := get_viewport().get_camera_3d()
	if owner_.get("alive") != true or cam == null or cam.global_position.distance_to(person.global_position + Vector3.UP) > NEAR_LENS:
		person.set_meta("melt_shown", gone)
		person.set_meta("melt_out", gone > 0.5)
		return gone
	var out: bool = person.get_meta("melt_out", false)
	out = gone > (0.25 if out else 0.45)
	person.set_meta("melt_out", out)
	var shown := move_toward(float(person.get_meta("melt_shown", gone)), 1.0 if out else 0.0, get_process_delta_time() / maxf(Engine.time_scale, 0.02) / DISSOLVE)
	person.set_meta("melt_shown", shown)
	return shown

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
	if kind != "hero":
		_fit(person as Node3D, person.find_children("*", "MeshInstance3D", true, false))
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
		# only those who left: with the whole list gone nobody's melting was looked after until the next round, and all who
		# were on their way out jumped back to plain see-through
		for id: int in _bodies.keys():
			if not is_instance_id_valid(id):
				_bodies.erase(id)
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
			continue
		var person := p as Node3D
		if not person.is_inside_tree() or not person.is_visible_in_tree():
			continue
		var d := person.global_position.distance_to(eye)
		var is_hero := str(person.get("kind")) == "hero"
		if refresh and not is_hero:
			var bits := PEOPLE | NPC_LAYER if d < (BOSS_RANGE if _is_boss(person) else FILL_RANGE) else PEOPLE
			var parts := person.find_children("*", "MeshInstance3D", true, false)
			_bodies[person.get_instance_id()] = _fit(person, parts)
			for m: Node in parts:
				Look.set_layers(m as MeshInstance3D, bits | ((m as MeshInstance3D).layers & Cinema.LAYER))
		if not is_hero and (d < 14.0 or _going(person)) and _bodies.has(person.get_instance_id()):
			_melt(person, _bodies[person.get_instance_id()])
		if not is_hero and d < 9.0 and _bodies.has(person.get_instance_id()):
			var chest: Vector3 = person.global_transform * (person.call("bone_position", "chest") as Vector3) if person.has_method("bone_position") else person.global_position + Vector3.UP
			# (nor on one whose body is gone for any other reason: ai/actor.gd fades from further off than the region above)
			var clear := not dissolves(eye, rider, chest) and not person.has_meta("melting")
			for m: Variant in _bodies[person.get_instance_id()]:
				if is_instance_valid(m) and (m as MeshInstance3D).mesh and Look.cuts_away((m as MeshInstance3D).get_active_material(0)):
					_outline(m, clear and not (m as Node).has_meta("melting")) # still on his way back: for one picture he stood there as a blob
		if d < 22.0 or (d < BOSS_RANGE and _is_boss(person)):
			if not is_hero:
				near.append(person)
			# each person breathes on their own clock
			var phase := fposmod(Time.get_ticks_msec() * 0.001 + person.get_instance_id() * 0.37, 3.2)
			if d < 12.0 and phase < delta:
				_exhale(person)
	_back_light(near, cam, refresh, delta / maxf(Engine.time_scale, 0.01))
	_shade(near)
	near_people = near
