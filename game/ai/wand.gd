extends Node
## What makes a noise maker of a held stick (player/held.gd): sized like the real thing, about 50 cm long and 6 thick, hanging
## from the hand while nothing happens and up before the chest while it is beaten or waved. Runs after Held has placed it.

const SIZE := {"sticks": Vector3(0.62, 0.66, 0.82), "stick": Vector3(6.6, 1.85, 6.6)}

static var _meshes: Dictionary = {}

var held: Held
var who: Humanoid


static func dress(h: Held, by: Humanoid) -> void:
	if h == null or not SIZE.has(h.what):
		return
	var w: Node = (load("res://ai/wand.gd") as GDScript).new()
	w.name = "Wand"
	w.set("held", h)
	w.set("who", by)
	w.process_priority = 1
	h.add_child(w)
	for part: Node in h.get_children():
		if part is MeshInstance3D:
			(part as MeshInstance3D).mesh = _sized(h.what)


static func _sized(what: String) -> Mesh:
	if not _meshes.has(what):
		var from := Held.mesh(what)
		var tool := SurfaceTool.new()
		tool.append_from(from, 0, Transform3D(Basis.from_scale(SIZE[what]), Vector3.ZERO))
		var made := tool.commit()
		made.surface_set_material(0, from.surface_get_material(0))
		_meshes[what] = made
	return _meshes[what]


func _process(_delta: float) -> void:
	if not held.is_visible_in_tree() or not is_instance_valid(who) or who.skeleton == null:
		return
	var right := who.global_basis.x.normalized()
	var ahead := -who.global_basis.z.normalized()
	var k := 0
	for part: Node in held.get_children():
		if not part is MeshInstance3D:
			continue
		var bone := who.skeleton.find_bone("hand.R" if k == 0 else "hand.L")
		var hand := who.skeleton.global_transform * who.skeleton.get_bone_global_pose(bone)
		var at := hand.origin + hand.basis.y.normalized() * Held.PALM
		var side := 1.0 if k == 0 else -1.0
		var high := smoothstep(1.05, 1.35, (hand.origin.y - who.global_position.y) / who.scale.y * 1.8 / who.height)
		var hang := (Vector3.DOWN + ahead * 0.22 + right * side * 0.06).normalized()
		var play := (Vector3.UP + ahead * 0.7 - right * side * 0.45).normalized()
		if who.drum == 2:
			play = (Vector3.UP + ahead * 0.35 + right * 0.55 * sin(Time.get_ticks_msec() * 0.007 + who.height * 40.0)).normalized()
		var up := hang.slerp(play, maxf(who.drum_w, high))
		var x := up.cross(ahead)
		x = x.normalized() if x.length() > 0.1 else right
		(part as MeshInstance3D).global_transform = Transform3D(Basis(x, up, x.cross(up)), at)
		k += 1
