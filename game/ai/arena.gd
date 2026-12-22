extends Node3D
## The fight's own furniture: two hard-light kickers, two grind rails, three power couplings, the
## charge pillar, the banners of Voss's throne room and a leash ring. All of it is built when Voss
## arrives and taken away when he goes.

const U := preload("ai_util.gd")
const LEASH := 16.5
const KICK_AT := 10.0

var center := Vector3.ZERO
var kickers: PackedVector3Array = []
var rails: Array[Rail] = []
var couplings: PackedVector3Array = [] ## where to grind to cut Voss's shield
var coupling_dir: PackedVector3Array = [] ## the way the grindable runs there
var live: Array[bool] = []
var pillar: Node3D
var _wall: Array[MeshInstance3D] = []
var _nodes: Array[Node3D] = []
var _tethers: Array[MeshInstance3D] = []
var _hot := 0.0
var _spin := 0.0
var _follow: OmniLight3D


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
	# a cool light that stays with the skater, so he keeps an edge whatever is burning behind him
	_follow = OmniLight3D.new()
	_follow.light_color = Color(0.72, 0.86, 1.0)
	_follow.light_energy = 1.6
	_follow.omni_range = 4.5
	_follow.light_specular = 0.2
	add_child(_follow)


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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in [0, 1, 4, 0, 4, 5, 0, 5, 3, 1, 2, 4, 3, 5, 4, 3, 4, 2]:
		st.add_vertex(v[i])
	U.mesh_node(st.commit(), _ramp_mat(), self)
	for edge: Array in [[v[0], v[5]], [v[1], v[4]], [v[5], v[4]], [v[0], v[1]]]:
		var line := U.beam(self, U.BLUE, 0.06, 1.1)
		U.aim_beam(line, edge[0], edge[1])
	kickers.append((low + high) * 0.5)


## Solid and dark, with crisp blue edges: a ramp you can judge, not a lamp.
func _ramp_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("0d2333")
	m.metallic = 0.3
	m.roughness = 0.6
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _rail(a: float) -> void:
	var pts := PackedVector3Array()
	for i in 9:
		var t := a + deg_to_rad(-30.0 + i * 7.5)
		pts.append(center + Vector3(cos(t), 0, sin(t)) * 11.5 + Vector3.UP * 0.65)
	for i in pts.size() - 1:
		var line := U.beam(self, U.BLUE, 0.08, 1.3)
		U.aim_beam(line, pts[i], pts[i + 1])
		if i % 2 == 0:
			U.mesh_node(U.box(Vector3(0.08, 0.65, 0.08)), U.glow(U.BLUE, 0.8), self, pts[i] - Vector3.UP * 0.33)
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
		U.mesh_node(core, U.glow(U.BLUE, 1.0), n, Vector3(0, 1.15, 0)).scale.y = 1.7
		U.mesh_node(U.box(Vector3(0.14, 1.0, 0.14)), U.glow(U.BLUE, 0.7), n, Vector3(0, 0.45, 0))
		for k in 2:
			var ring := U.ring(n, U.BLUE, 0.62 + k * 0.22, 0.04, 0.8)
			ring.top_level = false
			ring.scale = Vector3.ONE
			ring.position.y = 1.15
			ring.name = "ring%d" % k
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
	U.burst(couplings[i] + Vector3.UP * 1.1, "explosion")
	U.sfx_at("couple_short", couplings[i], 3.0)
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
		(_nodes[i].get_node("ring0") as Node3D).rotation = Vector3(_spin * 2.1, 0, _spin)
		(_nodes[i].get_node("ring1") as Node3D).rotation = Vector3(0, _spin, _spin * 1.6)
		U.aim_beam(_tethers[i], couplings[i] + Vector3.UP * 1.15, to)


## Inlaid rings and a circle of low braziers: a throne room, without anything tall enough to hide him.
func _throne_room() -> void:
	for r: Array in [[6.0, Color("5a4418")], [13.4, Color("5a4418")]]:
		var ring := U.ring(self, r[1], r[0], 0.07, 0.6)
		ring.scale = Vector3(1, 0.1, 1)
		ring.global_position = center + Vector3.UP * 0.04
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color("1a1014")
	iron.metallic = 0.8
	iron.roughness = 0.4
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
	fire.albedo_texture = soft_dot()
	fire.albedo_color = Color(1.0, 0.32, 0.06)
	for i in 12:
		var a := TAU * (i + 0.5) / 12.0
		var at := center + Vector3(cos(a), 0, sin(a)) * (LEASH + 1.8)
		U.mesh_node(bowl, iron, self, at + Vector3.UP * 0.28)
		U.mesh_node(flame, fire, self, at + Vector3.UP * 0.85)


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
