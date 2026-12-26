extends SceneTree
## Are the roles told apart by their black cut-outs alone? Every man is armed as ai/gangster.gd arms him, posed, and his
## triangles are drawn from the front into a grid of 4 cm cells, without colour or name. Each cut-out is then handed to a
## reader that knows only the average outline of each role (his own left out of it) and has to say which role it is.

const ROLES: PackedStringArray = ["brawler", "gunner", "brute", "enforcer", "rider"]
const MEN := 6
const CELL := 0.04
const W := 70 ## cells across: 2.8 m
const H := 70 ## and up
## measured: 29 of 30 read right, closest pair 0.62; without the role kits 18 of 30 and 0.77
const READ_RIGHT := 29
const PAIR_MOST := 0.70
const TWIN := 0.95

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		printerr("FAIL: " + what)


func _initialize() -> void:
	_run.call_deferred()


func _man(kind: String, i: int) -> Node3D:
	var gear: GDScript = load("res://ai/gear.gd")
	var actor := Node3D.new()
	root.add_child(actor)
	var h := Humanoid.create(kind, i)
	h.name = "Man"
	actor.add_child(h)
	h.set_process(false)
	match kind: # the weapons and sizes of ai/gangster.gd
		"brawler":
			h.scale = Vector3.ONE * 1.06
			gear.call("pipe", actor, h, Color.RED)
		"gunner":
			h.scale = Vector3.ONE * 1.02
			gear.call("pistol", actor, h, Color.RED)
		"rider":
			h.scale = Vector3.ONE * 1.03
			gear.call("pipe", actor, h, Color.RED)
			gear.call("hoverboard", actor, Color.RED) # he is never seen off it
			h.position.y = 0.23
		"brute":
			h.scale = Vector3.ONE * 1.2
			gear.call("brute", actor, Color.RED)
		"enforcer":
			if gear.new().has_method("riot"):
				gear.call("riot", actor, i, h)
	if gear.new().has_method("kit"):
		gear.call("kit", h)
	for n in 40:
		h.locomotion(0.0, 1.0 / 60.0)
		h.advance(1.0 / 60.0)
	h.skeleton.force_update_all_bone_transforms()
	return actor


func _cutout(actor: Node3D) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(W * H)
	for mi: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or mi.mesh == null or mi.name == "Guard":
			continue
		var bones: Array[Transform3D] = []
		var skeleton: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D if mi.skin != null else null
		if skeleton:
			for b in mi.skin.get_bind_count():
				var title := mi.skin.get_bind_name(b)
				var bone := skeleton.find_bone(title) if title != &"" else mi.skin.get_bind_bone(b)
				bones.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b))
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var flat := PackedVector2Array()
			flat.resize(points.size())
			var joints: Variant = arrays[Mesh.ARRAY_BONES]
			var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
			var per := 0 if joints == null or bones.is_empty() else (joints as PackedInt32Array).size() / points.size()
			for v in points.size():
				var p := Vector3.ZERO
				if per == 0:
					p = mi.global_transform * points[v]
				else:
					for k in per:
						var w: float = weights[v * per + k]
						if w > 0.0:
							p += (bones[joints[v * per + k]] * points[v]) * w
				flat[v] = Vector2(p.x / CELL + W * 0.5, p.y / CELL)
			var index: Variant = arrays[Mesh.ARRAY_INDEX]
			var count: int = (index as PackedInt32Array).size() if index != null else points.size()
			for t in range(0, count, 3):
				var a := flat[index[t] if index != null else t]
				var b := flat[index[t + 1] if index != null else t + 1]
				var c := flat[index[t + 2] if index != null else t + 2]
				for p: Vector2 in [a, b, c]:
					_mark(mask, int(p.x), int(p.y))
				var lo := a.min(b).min(c)
				var hi := a.max(b).max(c)
				if hi.x - lo.x < 1.0 and hi.y - lo.y < 1.0:
					continue
				for y in range(int(lo.y), int(hi.y) + 1):
					for x in range(int(lo.x), int(hi.x) + 1):
						if Geometry2D.point_is_inside_triangle(Vector2(x + 0.5, y + 0.5), a, b, c):
							_mark(mask, x, y)
	return mask


func _mark(mask: PackedByteArray, x: int, y: int) -> void:
	if x >= 0 and x < W and y >= 0 and y < H:
		mask[y * W + x] = 1


## Overlap over union of two outlines, or of an outline and an average (shares of 0 .. 1).
func _alike(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var both := 0.0
	var any := 0.0
	for i in a.size():
		both += minf(a[i], b[i])
		any += maxf(a[i], b[i])
	return both / maxf(any, 1.0)


func _mean(masks: Array, leave: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(W * H)
	var n := masks.size() - (1 if leave >= 0 else 0)
	for k in masks.size():
		if k != leave:
			for i in W * H:
				out[i] += float(masks[k][i]) / n
	return out


func _run() -> void:
	var gear: GDScript = load("res://ai/gear.gd")
	gear.call("warm")
	var warmed := (gear.get("_kits") as Dictionary).size()
	check(warmed >= 30, "warm() built only %d kits" % warmed)
	var masks: Array = [] # per role
	var kits := {}
	for kind in ROLES:
		var list: Array = []
		for i in MEN:
			var actor := _man(kind, i)
			var kit := actor.find_child("Worn_kit", true, false) as MeshInstance3D
			check(kit != null, "%s %d: no kit of his role" % [kind, i])
			if kit:
				kits[kit.mesh] = true
				var triangles := 0
				for s in kit.mesh.get_surface_count():
					triangles += (kit.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
				check(kit.mesh.get_surface_count() <= 3 and triangles <= 9000, "%s %d: the kit costs %d surfaces, %d triangles" % [kind, i, kit.mesh.get_surface_count(), triangles])
			list.append(PackedFloat32Array(Array(_cutout(actor))))
			actor.free()
		masks.append(list)
	check((gear.get("_kits") as Dictionary).size() == warmed, "a man of the line-up got a kit that warm() had not built")
	check(kits.size() >= ROLES.size() * MEN - MEN, "only %d different kits among %d men" % [kits.size(), ROLES.size() * MEN])
	var right := 0
	for r in ROLES.size():
		var said := {}
		for k in MEN:
			var best := -1
			var most := -1.0
			for other in ROLES.size():
				var score := _alike(masks[r][k], _mean(masks[other], k if other == r else -1))
				if score > most:
					most = score
					best = other
			right += int(best == r)
			if best != r:
				print("    %s %d read as %s: own %.2f, that %.2f" % [ROLES[r], k, ROLES[best], _alike(masks[r][k], _mean(masks[r], k)), most])
			said[ROLES[best]] = int(said.get(ROLES[best], 0)) + 1
		print("  %-8s read as %s" % [ROLES[r], said])
	var closest := 0.0
	var pair := ""
	for r in ROLES.size():
		for o in range(r + 1, ROLES.size()):
			var score := _alike(_mean(masks[r], -1), _mean(masks[o], -1))
			print("  outlines %-8s %-8s overlap %.2f" % [ROLES[r], ROLES[o], score])
			if score > closest:
				closest = score
				pair = ROLES[r] + " and " + ROLES[o]
	print("  read right: %d of %d; closest pair %s %.2f" % [right, ROLES.size() * MEN, pair, closest])
	check(right >= READ_RIGHT, "only %d of %d cut-outs are read as their role" % [right, ROLES.size() * MEN])
	check(closest <= PAIR_MOST, "%s overlap %.2f" % [pair, closest])
	for r in ROLES.size():
		for k in MEN:
			for other in range(k + 1, MEN):
				var twin := _alike(masks[r][k], masks[r][other])
				check(twin < TWIN, "%s %d and %d have one outline (%.2f)" % [ROLES[r], k, other, twin])
	print("fails: %d" % fails)
	quit(1 if fails > 0 else 0)
