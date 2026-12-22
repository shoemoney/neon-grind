extends Node3D
## The fight's own furniture: two hard-light kickers, two grind rails and a leash ring. All of it
## is built when Voss arrives and taken away when he goes.

const U := preload("ai_util.gd")
const LEASH := 16.5
const KICK_AT := 10.0

var center := Vector3.ZERO
var kickers: PackedVector3Array = []
var rails: Array[Rail] = []
var _wall: Array[MeshInstance3D] = []
var _hot := 0.0


func build(at: Vector3) -> void:
	center = at
	top_level = true
	global_position = Vector3.ZERO
	for deg: float in [0.0, 180.0]:
		_kicker(deg_to_rad(deg))
	for deg: float in [270.0, 90.0]:
		_rail(deg_to_rad(deg))
	for h: float in [0.5, 1.5]:
		var ring := U.ring(self, U.CRIMSON, LEASH + 0.35, 0.06, 1.0)
		ring.scale = Vector3.ONE
		ring.global_position = center + Vector3.UP * h
		_wall.append(ring)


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
	U.mesh_node(st.commit(), U.glow(Color(U.BLUE, 0.3), 1.0, true), self)
	for edge: Array in [[v[0], v[5]], [v[1], v[4]], [v[5], v[4]], [v[0], v[1]]]:
		var line := U.beam(self, U.BLUE, 0.07, 2.0)
		U.aim_beam(line, edge[0], edge[1])
	kickers.append((low + high) * 0.5)


func _rail(a: float) -> void:
	var pts := PackedVector3Array()
	for i in 9:
		var t := a + deg_to_rad(-30.0 + i * 7.5)
		pts.append(center + Vector3(cos(t), 0, sin(t)) * 11.5 + Vector3.UP * 0.65)
	for i in pts.size() - 1:
		var line := U.beam(self, U.BLUE, 0.09, 2.0)
		U.aim_beam(line, pts[i], pts[i + 1])
		if i % 2 == 0:
			U.mesh_node(U.box(Vector3(0.08, 0.65, 0.08)), U.glow(U.BLUE, 0.8), self, pts[i] - Vector3.UP * 0.33)
	var rail := Rail.new(pts, "neon")
	rails.append(rail)
	if G.city and G.city.has_method("add_rail"):
		G.city.call("add_rail", rail)


## Bounce the skater back off the ring instead of letting the fight wander away.
func leash(delta: float) -> void:
	_hot = maxf(0.0, _hot - delta * 3.0)
	for w in _wall:
		w.transparency = 0.9 - 0.9 * _hot
	if not is_instance_valid(G.player):
		return
	var p := U.player_pos()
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
