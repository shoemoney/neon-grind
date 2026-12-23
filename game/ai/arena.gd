extends Node3D
## The fight's own furniture: two hard-light kickers, two grind rails, three power couplings, the
## charge pillar, the banners of Voss's throne room and a leash ring. All of it is built when Voss
## arrives and taken away when he goes.

const Plain := preload("res://look/plain.gd")
const U := preload("ai_util.gd")
const LEASH := 16.5
const KICK_AT := 10.0
const Mast := preload("lamp_mast.gd")
const Fx := preload("fx.gd")

var center := Vector3.ZERO
var kickers: PackedVector3Array = []
var rails: Array[Rail] = []
var couplings: PackedVector3Array = [] ## where to grind to cut Voss's shield
var coupling_dir: PackedVector3Array = [] ## the way the grindable runs there
var live: Array[bool] = []
var pillar: Node3D
var masts: Array[Mast] = []
var _wall: Array[MeshInstance3D] = []
var _nodes: Array[Node3D] = []
var _tethers: Array[MeshInstance3D] = []
var _rings: Array = [] ## per coupling, the two rings that turn about its core
var _hot := 0.0
var _spin := 0.0
var _follow: OmniLight3D
var _decks: Array[MeshInstance3D] = []
var _shade: MeshInstance3D
var _shade_a := 0.0

const PROPS := "res://assets/models/arena_props.glb"
const SHADE := 0.74
static var plain := false ## tests/shot_phases.gd: build everything from boxes, to weigh the models against


## One of the modelled props, or null while the file is not there (then the boxes below stand in).
static func prop(prop_name: String) -> Node3D:
	var file := load(PROPS) as PackedScene if not plain and ResourceLoader.exists(PROPS) else null
	if file == null:
		return null
	var all := file.instantiate()
	var one := all.find_child(prop_name, true, false) as Node3D
	if one:
		one.get_parent().remove_child(one)
		one.owner = null
		one.transform = Transform3D(Basis.from_scale(one.scale), Vector3.ZERO)
	all.free()
	return one


func build(at: Vector3) -> void:
	center = at
	top_level = true
	global_position = Vector3.ZERO
	for deg: float in [0.0, 180.0]:
		_kicker(deg_to_rad(deg))
	for deg: float in [270.0, 90.0]:
		_rail(deg_to_rad(deg))
	for h: float in [0.5, 1.5]:
		var ring := U.ring(self, U.BLUE, LEASH + 0.35, 0.06, 0.8)
		ring.scale = Vector3.ONE
		ring.global_position = center + Vector3.UP * h
		_wall.append(ring)
	_throne_room()
	_couplings()
	for deg: float in [40.0, 140.0, 220.0, 320.0]: # between ramp and rail: four things to bring down on him
		var mast := Mast.new()
		add_child(mast)
		mast.center = center
		mast.global_position = center + Vector3(cos(deg_to_rad(deg)), 0, sin(deg_to_rad(deg))) * 12.6
		mast.rotation.y = atan2(cos(deg_to_rad(deg)), sin(deg_to_rad(deg)))
		mast.visible = false # nothing to win with them while he flies: they come up when he is on his feet
		masts.append(mast)
	_dim_floor()
	# a cool light that stays with the skater, so he keeps an edge whatever is burning behind him
	_follow = OmniLight3D.new()
	_follow.light_color = Color(0.72, 0.86, 1.0)
	_follow.light_energy = 1.6
	_follow.omni_range = 4.5
	_follow.light_specular = 0.2
	add_child(_follow)


## The terrace is painted in the same orange as his attacks. For the length of the fight its floor goes
## dark, so that anything lit on it is a warning.
func _dim_floor() -> void:
	if _shade_mat == null:
		var sh := Shader.new()
		sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
instance uniform float amount = 0.0;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.026, 0.026, 0.046);
	ALPHA = amount * (1.0 - smoothstep(0.86, 1.0, r));
}
"""
		_shade_mat = ShaderMaterial.new()
		_shade_mat.shader = sh
		_shade_mat.render_priority = -8 # under every telegraph
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (LEASH + 5.0) * 2.0
	_shade = U.mesh_node(plane, _shade_mat, self)
	_shade.global_position = center + Vector3.UP * 0.025
	_shade.set_instance_shader_parameter("amount", 0.0)


static var _shade_mat: ShaderMaterial


## A ramp that rises toward the middle, so riding in from the rim throws you at him.
func _kicker(a: float) -> void:
	var out := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-out.z, 0, out.x) * 1.6
	var low := center + out * (KICK_AT + 1.7)
	var high := center + out * (KICK_AT - 1.5)
	var up := Vector3.UP * 0.95
	var v := PackedVector3Array([low - side, low + side, high + side, high - side, high + side + up, high - side + up])
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var hull := ConvexPolygonShape3D.new()
	hull.points = v
	shape.shape = hull
	body.add_child(shape)
	add_child(body)
	var ramp := Node3D.new()
	add_child(ramp)
	ramp.global_transform = Transform3D(Basis(-side.normalized(), Vector3.UP, out), center + out * KICK_AT)
	_decks.append(_ramp_body(ramp))
	kickers.append((low + high) * 0.5)


static var _deck_mesh: ArrayMesh
static var _frame_mesh: ArrayMesh
static var _deck_mat: ShaderMaterial
static var _frame_mat: StandardMaterial3D
static var _lip_mat: StandardMaterial3D
const TOE := Vector2(1.7, 0.0) ## the foot of the slope: distance out, height
const TOP := Vector2(-1.5, 0.95)


## A steel launch ramp: tread-plate deck on a braced frame, a pipe for a lip, a light under each edge.
## Local axes: +Z is out toward the rim, where you come from. Returns the deck.
func _ramp_body(root: Node3D) -> MeshInstance3D:
	if _deck_mesh == null:
		_build_ramp()
	var deck := U.mesh_node(_deck_mesh, _deck_mat, root)
	U.mesh_node(_frame_mesh, null, root)
	return deck


func _build_ramp() -> void:
	_deck_mat = ShaderMaterial.new()
	_deck_mat.shader = preload("shaders/ramp.gdshader")
	_frame_mat = StandardMaterial3D.new()
	_frame_mat.albedo_color = Color("7b8494")
	_frame_mat.metallic = 0.25
	_frame_mat.roughness = 0.5
	Plain.tidy(_frame_mat)
	_lip_mat = StandardMaterial3D.new()
	_lip_mat.albedo_color = Color("b9c2cf")
	_lip_mat.metallic = 0.7
	_lip_mat.roughness = 0.3
	Plain.tidy(_lip_mat)
	var toe := Vector3(0, TOE.y, TOE.x)
	var top := Vector3(0, TOP.y, TOP.x)
	var along := (top - toe).normalized()
	var long := toe.distance_to(top)
	var face := Vector3.RIGHT.cross(along).normalized() * -1.0
	if face.y < 0.0:
		face = -face
	# the deck: one sheet, its UV in metres, three centimetres proud of the collision hull's face
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(face)
	st.set_tangent(Plane(Vector3.RIGHT, 1.0))
	var lift := face * 0.012
	var corner := [toe - Vector3.RIGHT * 1.6, toe + Vector3.RIGHT * 1.6, top + Vector3.RIGHT * 1.6, top - Vector3.RIGHT * 1.6]
	var uv := [Vector2(-1.6, 0), Vector2(1.6, 0), Vector2(1.6, long), Vector2(-1.6, long)]
	for i: int in [0, 2, 1, 0, 3, 2]:
		st.set_uv(uv[i])
		st.add_vertex(corner[i] + lift)
	_deck_mesh = st.commit()
	# the frame, merged by material: steel, bright steel, blue light
	var steel := SurfaceTool.new()
	var bright := SurfaceTool.new()
	var light := SurfaceTool.new()
	var bar := func(to: SurfaceTool, a: Vector3, b: Vector3, thick: float, tall: float) -> void:
		var d := b - a
		var up := Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.BACK
		to.append_from(U.box(Vector3(thick, tall, d.length())), 0, Transform3D(Basis.looking_at(d.normalized(), up), (a + b) * 0.5))
	for x: float in [-1.56, 1.56]:
		var w := Vector3.RIGHT * x
		bar.call(steel, toe + w - face * 0.07 + along * 0.05, top + w - face * 0.07, 0.09, 0.13) # stringer
		bar.call(steel, Vector3(x, 0.05, TOE.x - 0.3), Vector3(x, 0.05, TOP.x), 0.09, 0.09) # sole
		for k: float in [0.4, 0.7, 1.0]:
			var at := toe.lerp(top, k)
			bar.call(steel, Vector3(x, 0.05, at.z), Vector3(x, at.y - 0.1, at.z), 0.07, 0.07)
		bar.call(steel, Vector3(x, 0.08, toe.lerp(top, 0.4).z), Vector3(x, toe.lerp(top, 0.7).y - 0.12, toe.lerp(top, 0.7).z), 0.045, 0.045)
		bar.call(steel, Vector3(x, 0.08, toe.lerp(top, 0.7).z), Vector3(x, top.y - 0.12, top.z), 0.045, 0.045)
		var outer := Vector3.RIGHT * signf(x) * 0.055
		bar.call(light, toe + w + outer - face * 0.03 + along * 0.15, top + w + outer - face * 0.03, 0.02, 0.025)
	for y: float in [0.06, 0.48, 0.86]:
		bar.call(steel, Vector3(-1.56, y, TOP.x), Vector3(1.56, y, TOP.x), 0.06, 0.08)
	bar.call(steel, Vector3(-1.5, 0.1, TOP.x), Vector3(0, 0.84, TOP.x), 0.045, 0.045)
	bar.call(steel, Vector3(1.5, 0.1, TOP.x), Vector3(0, 0.84, TOP.x), 0.045, 0.045)
	# a sheet behind the bracing, set in from the frame, so nobody looks through a solid ramp
	for x: float in [-1.5, 1.5]:
		var foot := Vector3(x, 0.0, TOE.x - 0.2)
		var pts := [foot, Vector3(x, 0.0, TOP.x), Vector3(x, TOP.y - 0.05, TOP.x)]
		var order := [0, 1, 2] if x < 0.0 else [0, 2, 1]
		var sheet := SurfaceTool.new()
		sheet.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i: int in order:
			sheet.set_normal(Vector3.RIGHT * signf(x))
			sheet.set_uv(Vector2.ZERO)
			sheet.add_vertex(pts[i])
		steel.append_from(sheet.commit(), 0, Transform3D.IDENTITY)
	# from the middle of the terrace you see its back: a light under the lip says where it is
	bar.call(light, Vector3(-1.5, TOP.y - 0.1, TOP.x - 0.045), Vector3(1.5, TOP.y - 0.1, TOP.x - 0.045), 0.02, 0.03)
	steel.append_from(U.box(Vector3(3.0, 0.86, 0.02)), 0, Transform3D(Basis.IDENTITY, Vector3(0, 0.45, TOP.x + 0.06)))
	var pipe := CylinderMesh.new()
	pipe.top_radius = 0.045
	pipe.bottom_radius = 0.045
	pipe.height = 3.26
	pipe.radial_segments = 10
	pipe.rings = 0
	bright.append_from(pipe, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), top - face * 0.02))
	bar.call(bright, toe + Vector3(-1.6, 0.012, -0.12), toe + Vector3(1.6, 0.012, -0.12), 0.24, 0.012) # toe plate
	_frame_mesh = ArrayMesh.new()
	for part: Array in [[steel, _frame_mat], [bright, _lip_mat], [light, U.glow(U.BLUE, 1.1)]]:
		(part[0] as SurfaceTool).commit(_frame_mesh)
		_frame_mesh.surface_set_material(_frame_mesh.get_surface_count() - 1, part[1])


## Shield down: the ramps are the way in. Their chevrons run until he is off his throne.
func call_ramps(on: bool) -> void:
	for d in _decks:
		d.set_instance_shader_parameter("live", 1.0 if on else 0.0)


static var _steel_mat: StandardMaterial3D


static func _steel() -> StandardMaterial3D:
	if _steel_mat == null:
		_steel_mat = StandardMaterial3D.new()
		_steel_mat.albedo_color = Color(0.36, 0.42, 0.5)
		_steel_mat.metallic = 0.7
		_steel_mat.roughness = 0.35
	return _steel_mat


func _rail(a: float) -> void:
	var pts := PackedVector3Array()
	for i in 9:
		var t := a + deg_to_rad(-30.0 + i * 7.5)
		pts.append(center + Vector3(cos(t), 0, sin(t)) * 11.5 + Vector3.UP * 0.65)
	for i in pts.size() - 1:
		# a steel tube with the live line under it: all of it glowing, it was a flat white ribbon in the picture
		var tube := U.mesh_node(U.box(Vector3(0.09, 0.07, 1.02)), _steel(), self)
		tube.top_level = true
		U.aim_beam(tube, pts[i], pts[i + 1])
		var line := U.beam(self, U.BLUE, 0.035, 1.2)
		U.aim_beam(line, pts[i] + Vector3.DOWN * 0.06, pts[i + 1] + Vector3.DOWN * 0.06)
		if i % 2 == 0:
			U.mesh_node(U.box(Vector3(0.08, 0.65, 0.08)), _steel(), self, pts[i] - Vector3.UP * 0.33)
	var rail := Rail.new(pts, "neon")
	rails.append(rail)
	if G.city and G.city.has_method("add_rail"):
		G.city.call("add_rail", rail)


## One on each of the fight's rails, the third on the terrace's curved ledge when the city has it.
func _couplings() -> void:
	for r in rails:
		couplings.append(r.sample(r.length * 0.5))
		coupling_dir.append(r.tangent(r.length * 0.5))
	var found: Dictionary = {}
	if G.city and G.city.has_method("find_rail"):
		for side: float in [1.0, -1.0]:
			found = G.city.call("find_rail", center + Vector3(14.6 * side, 0.45, 0), Vector3.ZERO, 1.6)
			if not found.is_empty():
				break
	if found.is_empty():
		couplings.append(rails[0].sample(1.0))
		coupling_dir.append(rails[0].tangent(1.0))
	else:
		var r: Rail = found.rail
		var d: float = found.dist
		couplings.append(found.point)
		coupling_dir.append(r.tangent(d))
	var core := U.sphere(0.34, 4)
	for i in couplings.size():
		var n := Node3D.new()
		add_child(n)
		n.global_position = couplings[i]
		var post := prop("coupling")
		if post:
			n.add_child(post)
			_rings.append([post.find_child("coupling_ring0", true, false), post.find_child("coupling_ring1", true, false)])
		else:
			U.mesh_node(core, U.glow(U.BLUE, 1.0), n, Vector3(0, 1.15, 0)).scale.y = 1.7
			U.mesh_node(U.box(Vector3(0.14, 1.0, 0.14)), U.glow(U.BLUE, 0.7), n, Vector3(0, 0.45, 0))
			var pair: Array = []
			for k in 2:
				var ring := U.ring(n, U.BLUE, 0.62 + k * 0.22, 0.04, 0.8)
				ring.top_level = false
				ring.scale = Vector3.ONE
				ring.position.y = 1.15
				pair.append(ring)
			_rings.append(pair)
		# a column into the rain: findable from anywhere on the terrace
		U.mesh_node(U.box(Vector3(0.22, 9.0, 0.22)), U.glow(Color(U.BLUE, 0.1), 0.8, true), n, Vector3(0, 5.6, 0))
		var lamp := OmniLight3D.new()
		lamp.light_color = U.BLUE
		lamp.light_energy = 0.8
		lamp.omni_range = 3.0
		lamp.position.y = 1.3
		n.add_child(lamp)
		# up against the lens it would be a white-out: fade it as the camera arrives
		for g: Node in n.find_children("*", "GeometryInstance3D", true, false):
			var mesh := g as GeometryInstance3D
			mesh.visibility_range_begin = 5.0
			mesh.visibility_range_begin_margin = 1.5
			mesh.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		_nodes.append(n)
		_tethers.append(U.beam(self, U.BLUE, 0.03, 0.5))
		live.append(true)


func left() -> int:
	return live.count(true)


func break_coupling(i: int) -> void:
	if not live[i]:
		return
	live[i] = false
	_nodes[i].visible = false
	_tethers[i].visible = false
	# sparks and a blue burst: a fireball washed the floor orange, and the red lane with it
	U.burst(couplings[i] + Vector3.UP * 1.1, "smash")
	Fx.impact(couplings[i] + Vector3.UP * 1.1, Vector3.UP, U.BLUE, 1.6)
	U.sfx_at("couple_short", couplings[i], 3.0)
	U.sfx_at("break_glass", couplings[i])
	U.sfx_at("explosion", couplings[i], -4.0, 1.4)


func drop_couplings() -> void:
	for i in live.size():
		live[i] = false
		_nodes[i].visible = false
		_tethers[i].visible = false


## Spin the live couplings and run their power lines to Voss.
func feed(to: Vector3, delta: float) -> void:
	_spin += delta
	for i in live.size():
		if not live[i]:
			continue
		for k in 2:
			var ring := _rings[i][k] as Node3D
			if ring:
				ring.rotation = Vector3(_spin * 2.1, 0, _spin) if k == 0 else Vector3(0, _spin, _spin * 1.6)
		U.aim_beam(_tethers[i], couplings[i] + Vector3.UP * 1.15, to)


## Inlaid rings and a circle of low braziers: a throne room, without anything tall enough to hide him.
func _throne_room() -> void:
	for r: Array in [[6.0, Color("34384c")], [13.4, Color("34384c")]]: # steel, not gold: on this floor gold is a fist on its way
		var ring := U.ring(self, r[1], r[0], 0.07, 0.6)
		ring.scale = Vector3(1, 0.1, 1)
		ring.global_position = center + Vector3.UP * 0.04
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("1a1014")
	iron.metallic = 0.8
	iron.roughness = 0.4
	Plain.tidy(iron)
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.3
	bowl.bottom_radius = 0.14
	bowl.height = 0.55
	bowl.radial_segments = 8
	bowl.rings = 0
	var flame := QuadMesh.new()
	flame.size = Vector2(0.45, 0.85)
	var fire := StandardMaterial3D.new()
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	fire.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire.disable_fog = true
	fire.albedo_texture = soft_dot()
	fire.albedo_color = Color(1.0, 0.32, 0.06)
	Plain.tidy(fire, true)
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		var at := center + Vector3(cos(a), 0, sin(a)) * (LEASH + 1.8)
		var stand := prop("brazier")
		if stand:
			add_child(stand)
			stand.global_position = at
		else:
			U.mesh_node(bowl, iron, self, at + Vector3.UP * 0.28)
		var tongue := U.mesh_node(flame, fire, self, at + Vector3.UP * 0.85)
		# against the lens a flame is only a red blot
		tongue.visibility_range_begin = 5.0
		tongue.visibility_range_begin_margin = 1.5
		tongue.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static var _dot: GradientTexture2D


## A round soft falloff, so flames are not squares.
static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot


## The thing he charges into: rises out of the floor at the end of the lane.
func raise_pillar(at: Vector3) -> void:
	sink_pillar()
	pillar = Node3D.new()
	add_child(pillar)
	pillar.global_position = at + Vector3.DOWN * 3.6
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color("2c2c38")
	stone.metallic = 0.5
	stone.roughness = 0.35
	Plain.tidy(stone)
	var made := prop("pillar")
	if made:
		pillar.add_child(made)
	else:
		U.mesh_node(U.box(Vector3(1.1, 3.4, 1.1)), stone, pillar, Vector3(0, 1.7, 0))
		for y: float in [0.3, 3.45]:
			U.mesh_node(U.box(Vector3(1.3, 0.14, 1.3)), U.glow(U.GOLD, 0.9), pillar, Vector3(0, y, 0))
	pillar.create_tween().tween_property(pillar, "global_position", at, 0.35).set_trans(Tween.TRANS_BACK)
	U.sfx_at("heat_up", at, 0.0, 0.7)


func sink_pillar(wait: float = 0.0) -> void:
	if pillar == null or not is_instance_valid(pillar):
		return
	var t := pillar.create_tween()
	t.tween_interval(wait)
	t.tween_property(pillar, "global_position", pillar.global_position + Vector3.DOWN * 3.8, 0.45)
	t.tween_callback(pillar.queue_free)
	pillar = null


## Bounce the skater back off the ring instead of letting the fight wander away.
func leash(delta: float) -> void:
	_hot = maxf(0.0, _hot - delta * 3.0)
	for w in _wall:
		w.transparency = 0.93 - 0.45 * _hot
	if _shade_a < SHADE:
		_shade_a = minf(SHADE, _shade_a + delta * 0.8)
		_shade.set_instance_shader_parameter("amount", _shade_a)
	if not is_instance_valid(G.player):
		return
	var p := U.player_pos()
	var cam := get_viewport().get_camera_3d()
	if cam:
		_follow.global_position = p + Vector3.UP * 2.4 + (cam.global_position - p).normalized() * 1.2
	var off := Vector3(p.x - center.x, 0, p.z - center.z)
	var r := off.length()
	# someone teleported or respawned far away is not dragged back
	if r <= LEASH or r > LEASH + 5.0 or absf(p.y - center.y) > 6.0:
		return
	var out := off / r
	var v := U.player_vel()
	var along := v.dot(out)
	if along > 0.0:
		v -= out * along * 2.0
		G.player.set("velocity", v)
		var h: Variant = G.player.get("heading")
		if h is Vector3:
			var hv: Vector3 = h
			G.player.set("heading", (hv - out * hv.dot(out) * 2.0).normalized())
		if _hot <= 0.0:
			U.sfx_at("wallride", p)
		_hot = 1.0
	var back := center + out * LEASH
	G.player.global_position = Vector3(back.x, p.y, back.z)


func near_kicker(p: Vector3) -> bool:
	for k in kickers:
		if Vector2(p.x - k.x, p.z - k.z).length() < 2.6 and p.y - center.y < 2.5:
			return true
	return false


func _exit_tree() -> void:
	var city: Node = G.city
	if city == null or not is_instance_valid(city) or not "rails" in city or rails.is_empty():
		return
	var list: Array = city.get("rails")
	for r in rails:
		list.erase(r)
	rails.clear()
	# the city indexes rails by position in its list: make it start over
	if "_grid" in city:
		(city.get("_grid") as Dictionary).clear()
		city.set("_indexed", 0)
