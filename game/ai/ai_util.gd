extends RefCounted
## Guarded access to modules that other builders own, plus the telegraph meshes.

const Plain := preload("res://look/plain.gd")
const HUMANOID := "res://player/humanoid.gd"
const AMBER := Color("ffb020")
const MAGENTA := Color("ff2e88")
const CRIMSON := Color("e01838")
const GOLD := Color("ffcc44")
const BLUE := Color("19b5ff")
const HOSTILE := Color("ff2a1c") ## every zone that is about to hurt, and nothing else

static var _mats: Dictionary = {}
## Seconds of play, driven by Crowd: unlike the wall clock it stops with the pause menu and slows
## with hitstop and slow motion, so combat rhythm never depends on the machine.
static var clock := 0.0


static func now_ms() -> int:
	return int(clock * 1000.0)


static func _sfx_node() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Sfx")


static func sfx(id: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _sfx_node()
	if s and s.has_method("play"):
		s.call("play", id, volume_db, pitch)


static func sfx_at(id: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _sfx_node()
	if s and s.has_method("play_at"):
		s.call("play_at", id, pos, volume_db, pitch)


static func sting(kind: String) -> void:
	var s := _sfx_node()
	if s and s.has_method("sting"):
		s.call("sting", kind)


## Crowd voice: gasp | whoa | cheer | boo.
static func react(kind: String, pos: Vector3, mood: float = -1.0) -> void:
	var s := _sfx_node()
	if s and s.has_method("react"):
		s.call("react", kind, pos, mood)


static func loop(id: String, volume: float, pitch: float = 1.0) -> void:
	var s := _sfx_node()
	if s and s.has_method("set_loop"):
		s.call("set_loop", id, volume, pitch)


static func track() -> String:
	var s := _sfx_node()
	var t: Variant = s.get("_track") if s else null
	return t if t is String else ""


## May somebody talk now? 0 a gang bark, 1 banter, 2 advice the player needs. Asks the mixer; while it has no
## opinion of its own, anything already being said comes first.
static func voice_free(priority: int = 0) -> bool:
	var s := _sfx_node()
	if s == null:
		return true
	if s.has_method("voice_free"):
		return s.call("voice_free", priority)
	for left: String in ["_voice_left", "_shout_left"]:
		var v: Variant = s.get(left)
		if v is float and (v as float) > 0.05:
			return false
	return true


## A recorded line with its subtitle; the mixer decides whether it is heard. Returns seconds until it is
## over, 0 when somebody more important was talking (then there is no subtitle either).
static func voice(id: String, text: String, at: Vector3, priority: int) -> float:
	var s := _sfx_node()
	var show := func(secs: float) -> void: G.subtitle.emit("VOSS", text, maxf(secs, 2.0))
	if s and s.has_method("say") and s.call("recorded", id):
		return s.call("say", id, at, priority, show)
	if priority >= 3: # nothing to hear: a phase change is still told
		show.call(2.0)
	return 0.0


static func music(track: String) -> void:
	var s := _sfx_node()
	if s and s.has_method("music"):
		s.call("music", track)


## Unshaded glow; alpha < 1 or add = true makes it blend.
static func glow(color: Color, energy: float = 2.0, add: bool = false) -> StandardMaterial3D:
	var key := "%s_%s_%s" % [color.to_html(), energy, add]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color.r * energy, color.g * energy, color.b * energy, color.a)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if add or color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.disable_fog = true # fog is added as light: far away it would show as a pale shape
	# none of these meshes has colours of its own, so this changes nothing but saves a shader (look/plain.gd)
	m.vertex_color_use_as_albedo = add or color.a >= 1.0
	m.vertex_color_is_srgb = not add and color.a >= 1.0
	_mats[key] = Plain.tidy(m)
	return m


static func mesh_node(mesh: Mesh, mat: Material, parent: Node, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	parent.add_child(mi)
	return mi


static var _shapes: Dictionary = {}


## Shared: never change the mesh you get back.
static func box(size: Vector3) -> BoxMesh:
	if _shapes.has(size):
		return _shapes[size]
	var b := BoxMesh.new()
	b.size = size
	_shapes[size] = b
	return b


static func sphere(radius: float, segments: int = 8) -> SphereMesh:
	var key := Vector2(radius, segments)
	if _shapes.has(key):
		return _shapes[key]
	var s := SphereMesh.new()
	_shapes[key] = s
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segments
	s.rings = maxi(3, segments / 2)
	return s


## A beam that stretches between two world points (laser sights, lanes of attack).
static func beam(parent: Node, color: Color, width: float, energy: float = 1.0) -> MeshInstance3D:
	var mi := mesh_node(box(Vector3(width, width, 1.0)), glow(Color(color, 0.55), energy, true), parent)
	mi.top_level = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.visible = false
	return mi


const BLADE := preload("shaders/blade.gdshader")
static var _blade_mat: ShaderMaterial


## A cutting blade of energy (aim it like a beam): see blade.gdshader. `heat` 0 is the thread that announces it.
static func blade(parent: Node) -> MeshInstance3D:
	if _blade_mat == null:
		_blade_mat = ShaderMaterial.new()
		_blade_mat.shader = BLADE
	var quad := QuadMesh.new()
	quad.custom_aabb = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	var mi := mesh_node(quad, _blade_mat, parent)
	mi.top_level = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.visible = false
	return mi


static func burn(mi: MeshInstance3D, color: Color, heat: float, reach: float) -> void:
	mi.set_instance_shader_parameter("tint", color)
	mi.set_instance_shader_parameter("heat", heat)
	mi.set_instance_shader_parameter("reach", reach)


static func aim_beam(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var d := b - a
	var len_ := d.length()
	if len_ < 0.05:
		mi.visible = false
		return
	var up := Vector3.UP if absf(d.y) / len_ < 0.99 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(d / len_, up).scaled_local(Vector3(1, 1, len_)), a + d * 0.5)
	mi.visible = true


## A shot being lined up: the beam thickens and pulses faster as the charge k goes 0 to 1, then holds
## solid for the last moment. Nothing in the scenery behaves like that.
static func charge_beam(mi: MeshInstance3D, a: Vector3, b: Vector3, k: float, grown: float = 2.4) -> void:
	aim_beam(mi, a, b)
	if not mi.visible:
		return
	var wide := lerpf(minf(0.5, grown * 0.4), grown, k * k)
	mi.global_basis = mi.global_basis.scaled_local(Vector3(wide, wide, 1.0))
	var beat := 0.5 + 0.5 * cos(k * k * 34.0)
	mi.transparency = 0.0 if k > 0.86 else lerpf(0.72, 0.1, beat)


## Flat ring on the ground (danger zone / shockwave).
static func ring(parent: Node, color: Color, radius: float, thickness: float = 0.18, energy: float = 2.2) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = maxf(0.01, radius - thickness)
	t.outer_radius = radius
	t.rings = 48
	t.ring_segments = 3
	var mi := mesh_node(t, glow(Color(color, 0.75), energy, true), parent)
	mi.top_level = true
	mi.scale = Vector3(1, 0.2, 1)
	return mi


static func disc(parent: Node, color: Color, radius: float) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = 0.02
	c.radial_segments = 32
	c.rings = 0
	var mi := mesh_node(c, glow(Color(color, 0.22), 1.6, true), parent)
	mi.top_level = true
	return mi


## Ground strip from a to b (charge lanes).
static func strip(parent: Node, color: Color, a: Vector3, b: Vector3, width: float) -> MeshInstance3D:
	var mi := mesh_node(box(Vector3(width, 0.02, 1.0)), glow(Color(color, 0.28), 1.6, true), parent)
	mi.top_level = true
	var d := b - a
	d.y = 0.0
	var l := maxf(0.1, d.length())
	mi.global_transform = Transform3D(Basis.looking_at(d / l, Vector3.UP).scaled_local(Vector3(1, 1, l)), a + d * 0.5 + Vector3.UP * 0.06)
	mi.reset_physics_interpolation()
	return mi


## The path of a charge on the floor, from a to b: see arc.gdshader. Drive it with set_lane().
static func lane(parent: Node, color: Color, a: Vector3, b: Vector3, width: float, bold: bool = false) -> MeshInstance3D:
	var mi := arc(parent, color, 1.0, bold)
	(mi.mesh as PlaneMesh).size = Vector2.ONE
	var d := b - a
	d.y = 0.0
	set_lane(mi, a, d.normalized() if d.length() > 0.05 else Vector3.FORWARD, maxf(0.5, d.length()), width, 0.0)
	return mi


static func set_lane(mi: MeshInstance3D, from: Vector3, dir: Vector3, length: float, width: float, progress: float) -> void:
	mi.visible = true
	warned[mi.get_instance_id()] = [clock, from + dir * length * 0.6]
	mi.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP).scaled_local(Vector3(width, 1, length)), from + dir * length * 0.5 + Vector3.UP * 0.045)
	mi.set_instance_shader_parameter("lane", Vector2(width, length))
	mi.set_instance_shader_parameter("progress", progress)


const ARC := preload("shaders/arc.gdshader")

static var _arc_mats: Dictionary = {}


## What is painted on the floor just now: id -> [clock, where]. Sparks keep off it (fx.gd).
static var warned: Dictionary = {}


static func warning_near(at: Vector3, reach: float) -> bool:
	for id: int in warned.keys():
		if clock - float(warned[id][0]) > 0.1:
			warned.erase(id)
		elif (warned[id][1] as Vector3).distance_squared_to(at) < reach * reach:
			return true
	return false


static func warnings() -> int:
	warning_near(Vector3.INF, 0.0)
	return warned.size()


static var _sign_mat: ShaderMaterial


## Ring (gold) or cross (red) over somebody's head: see sign.gdshader.
static func sign_(parent: Node, color: Color, up: float) -> MeshInstance3D:
	if _sign_mat == null:
		_sign_mat = ShaderMaterial.new()
		_sign_mat.shader = preload("shaders/sign.gdshader")
		_sign_mat.render_priority = 6
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mi := mesh_node(q, _sign_mat, parent, Vector3(0, up, 0))
	mi.set_instance_shader_parameter("tint", color)
	mi.set_instance_shader_parameter("cross_", 1.0 if color.g < 0.5 else 0.0)
	mi.extra_cull_margin = 1.0
	mi.visible = false
	return mi


## Closing arc on a darkened patch of ground; drive it with set_arc(). Bold for boss-sized zones.
static func arc(parent: Node, color: Color, radius: float, bold: bool = false) -> MeshInstance3D:
	var key := "%s%s" % [color.to_html(), bold]
	if not _arc_mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = ARC
		m.set_shader_parameter("tint", color)
		m.set_shader_parameter("width", 0.045 if bold else 0.018)
		m.set_shader_parameter("shade", 0.5 if bold else 0.24)
		m.set_shader_parameter("teeth", 1.0 if color.g < 0.5 else 0.0)
		_arc_mats[key] = m
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (radius + 0.12) * 2.0
	var mi := mesh_node(plane, _arc_mats[key], parent)
	mi.top_level = true
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.set_instance_shader_parameter("radius", radius)
	mi.visible = false
	return mi


static func set_arc(mi: MeshInstance3D, at: Vector3, progress: float) -> void:
	mi.visible = true
	warned[mi.get_instance_id()] = [clock, at]
	mi.global_position = at + Vector3.UP * 0.05
	mi.set_instance_shader_parameter("progress", progress)


## Hurt the skater through Combat's fairness rules. kind: melee | shot | heavy. False when he is immune.
## `by` names the culprit for the SLAMMED page.
static func hurt(damage: float, from: Vector3, kind: String = "heavy", by: String = "") -> bool:
	var combat := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("combat")
	if combat:
		return combat.call("hurt", damage, from, kind, by)
	G.set("last_hit_by", by)
	G.damage_player(damage, from)
	return true


static func can_hurt() -> bool:
	var combat := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("combat")
	return combat == null or combat.call("can_hurt")


static func player_down_now() -> bool:
	var combat := (Engine.get_main_loop() as SceneTree).get_first_node_in_group("combat")
	return combat != null and combat.call("is_down")


static func has_model(kind: String) -> bool:
	return ResourceLoader.exists("res://assets/models/%s.glb" % kind)


static func place(n: Node3D, pos: Vector3) -> void:
	n.global_position = pos
	n.reset_physics_interpolation()


static func ground_y(world: Node3D, pos: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 1.2, pos + Vector3.DOWN * 40.0, 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var p: Vector3 = hit.position
		return p.y
	if G.city and G.city.has_method("ground_height"):
		var h: float = G.city.call("ground_height", pos.x, pos.z)
		return h
	return 0.0


## Nova works from what it has seen. While somebody has eyes on him that is where he is; once he has slipped
## away they go to the last place he was seen and look around there (Combat.police_update keeps both).
static var nova_lost := false
static var nova_spot := Vector3.ZERO
static var nova_blind := false ## he is on a roof or down in The Cut


static func quarry() -> Vector3:
	return nova_spot if nova_lost else player_pos()


static func player_pos() -> Vector3:
	return G.player.global_position if is_instance_valid(G.player) else Vector3(0, -1000, 0)


static func player_vel() -> Vector3:
	if not is_instance_valid(G.player):
		return Vector3.ZERO
	var v: Variant = G.player.get("velocity")
	return v if v is Vector3 else Vector3.ZERO


static var _body: Node3D
static var _body_of := 0


## The hero's own body, whoever carries it (the game's skater or a stand-in). Null without one.
static func hero_body() -> Node3D:
	if not is_instance_valid(G.player):
		return null
	if _body_of != G.player.get_instance_id() or not is_instance_valid(_body) or not _body.is_inside_tree():
		_body_of = G.player.get_instance_id()
		_body = null
		var rider := G.player.get_parent().get_node_or_null("RiderVisual") if G.player.is_inside_tree() else null
		if rider:
			_body = rider.get("hero")
			return _body
		for n: Node in G.player.find_children("*", "Node3D", true, false):
			if n is Humanoid:
				_body = n
				break
	return _body


## A spot on somebody's skin, `out` from the middle of that bone toward `from`: what a blow lands on, in the frame that is drawn.
static func skin(body: Node3D, bone: String, up: float, out: float, from: Vector3) -> Vector3:
	var sk: Variant = body.get("skeleton") if body and is_instance_valid(body) and body.is_inside_tree() else null
	if not sk is Skeleton3D:
		return Vector3.INF
	var s := sk as Skeleton3D
	var i := s.find_bone(bone)
	if i < 0:
		return Vector3.INF
	var here := s.get_global_transform_interpolated()
	var layer := s.get_node_or_null("Recoil")
	var seen: Variant = layer.call("pose", bone) if layer else null
	var at: Transform3D = seen if seen is Transform3D else s.get_bone_global_pose(i)
	var p := here * at.origin
	var size := here.basis.get_scale().y
	p += (here.basis.orthonormalized() * (at.basis.orthonormalized() * s.get_bone_global_rest(i).basis.orthonormalized().inverse() * Vector3.UP)) * up * size
	var way := from - p
	way.y *= 0.4
	return p + way.normalized() * out * size


## Where a blow from `from` meets the hero: the near side of his ribs.
static func hero_mark(from: Vector3) -> Vector3:
	return skin(hero_body(), "chest", 0.16, 0.15, from)


static func player_facing() -> Vector3:
	if not is_instance_valid(G.player):
		return Vector3.FORWARD
	var h: Variant = G.player.get("heading")
	var v: Vector3 = h if h is Vector3 else -G.player.global_basis.z
	v.y = 0.0
	return v.normalized() if v.length_squared() > 0.001 else Vector3.FORWARD


static func player_state() -> int:
	if not is_instance_valid(G.player):
		return 0
	var v: Variant = G.player.get("state")
	return v if v is int else 0


static func trick(trick_name: String, points: int) -> void:
	if not is_instance_valid(G.player):
		return
	var t := G.player.get_node_or_null("Tricks")
	if t and t.has_method("add"):
		t.call("add", trick_name, points)


## A blow or a fighting flourish: seasons a combo without outscoring the skating (Tricks.strike).
static func strike(trick_name: String, points: int, type: String = "") -> void:
	var t := G.player.get_node_or_null("Tricks") if is_instance_valid(G.player) else null
	if t and t.has_method("strike"):
		t.call("strike", trick_name, points, type)
	else:
		trick(trick_name, points)


static func knockout() -> void:
	var t := G.player.get_node_or_null("Tricks") if is_instance_valid(G.player) else null
	if t and t.has_method("knockout"):
		t.call("knockout")


static func burst(pos: Vector3, kind: String) -> void:
	VFX.burst(pos, kind)


## Bodies made ahead of time, by kind. A sculpt costs several milliseconds to put together, so a wave
## takes finished ones from here and Crowd tops the shelf up, one at a time, between fights.
const STOCK := {"brawler": 4, "gunner": 3, "rider": 3, "brute": 2, "thug": 3, "enforcer": 4, "ped": 2, "ped2": 1, "ped3": 1, "ped4": 1, "ped5": 2, "ped6": 1, "ped7": 2, "ped8": 2, "ped9": 1, "ped10": 1, "ped11": 1, "ped12": 2, "ped13": 1, "boss": 4}
static var _shelf: Dictionary = {}
static var made_live := 0 ## bodies that had to be built on demand since the shelf was filled


## Build one missing body; false when the shelf is full.
static func restock() -> bool:
	for kind: String in STOCK:
		if kind == "boss" and _shelf.has("boss"):
			continue
		var row: Array = _shelf.get(kind, [])
		if row.size() < int(STOCK[kind]):
			row.append(_make_body(kind))
			_shelf[kind] = row
			return true
	return false


static func stocked() -> bool:
	return not _shelf.is_empty()


static func shelf_bodies() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for kind: String in _shelf:
		for b: Node3D in _shelf[kind]:
			out.append(b)
	return out


static func clear_shelf() -> void:
	for kind: String in _shelf:
		for b: Node in _shelf[kind]:
			if is_instance_valid(b):
				b.free()
	_shelf.clear()


static func humanoid(kind: String) -> Node3D:
	var row: Array = _shelf.get(kind, [])
	# one that stands on the warm-up stage already has a parent: an actor cannot adopt it, and it would be
	# left behind as an orphan that outlives the renderer
	for i in range(row.size() - 1, -1, -1):
		if (row[i] as Node).get_parent() == null:
			return row.pop_at(i)
	if stocked() and STOCK.has(kind):
		made_live += 1
	return _make_body(kind)


## The rigged Humanoid if it has landed, else a capsule with a visor so facing still reads.
static func _make_body(kind: String) -> Node3D:
	# Humanoid borrows a stand-in body itself for any kind whose sculpt has not landed
	if ResourceLoader.exists(HUMANOID):
		var script: GDScript = load(HUMANOID)
		if script and script.can_instantiate():
			var h: Node3D = script.call("create", kind)
			if h and h.get("skeleton") != null:
				return h
			if h:
				h.free()
	var col: Color = {"thug": MAGENTA, "enforcer": AMBER, "boss": CRIMSON, "ped": Color("5a6b8c"), "ped2": Color("7a5a8c")}.get(kind, BLUE)
	var root := Node3D.new()
	root.set_meta("stand_in", true)
	var body := StandardMaterial3D.new()
	body.albedo_color = col.darkened(0.45)
	body.emission_enabled = true
	body.emission = col
	body.emission_energy_multiplier = 0.15
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.5
	Plain.tidy(body)
	mesh_node(cap, body, root, Vector3(0, 0.75, 0))
	mesh_node(sphere(0.18), body, root, Vector3(0, 1.66, 0))
	mesh_node(box(Vector3(0.28, 0.07, 0.1)), glow(col, 2.0), root, Vector3(0, 1.68, -0.15))
	return root
