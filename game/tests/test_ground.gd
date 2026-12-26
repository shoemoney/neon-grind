extends SceneTree
## Floors, ramp wood and edge lights: the lines skated are dry, a rideable edge says so, and the ramp knows where its lip is.
## godot --headless --path . --script res://tests/test_ground.gd

const DryLines := preload("res://look/dry_lines.gd")
const Mirror := preload("res://look/mirror.gd")
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func dry_at(x: float, z: float) -> Color:
	var from: Vector2 = Mirror.KERB_FROM
	return ((DryLines as GDScript).get("_image") as Image).get_pixel(int((x - from.x) / Mirror.KERB_CELL), int((z - from.y) / Mirror.KERB_CELL))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var holder := Node3D.new()
	root.add_child(holder)
	var kit: RefCounted = (load("res://world/skate_kit.gd") as GDScript).new(holder, null)
	kit.call("begin", "Plaza")
	kit.call("flat_rail", Vector3(10, 0.15, 10), Vector3(16, 0.15, 10), 0.55, "neon_blue")
	kit.call("tube", PackedVector3Array([Vector3(0, 3, 0), Vector3(4, 3, 0)]), 0.011, "neon_blue", false, 4) # trim
	kit.call("quarter_pipe", Vector3(30, 0.15, 30), 0.0, 6.0, 2.0, 1.6, 1.5, "ramp_ply", "neon_blue")
	kit.call("commit")
	kit.call("flush")
	check(dry_at(13, 10.2).r > 0.9 and absf(dry_at(13, 10.2).g - 0.15) < 0.01 and dry_at(13, 14.0).r == 0.0, "the floor under a low rail is skated dry, four metres off it is not")
	check(dry_at(30, 33.0).r > 0.9, "and so is the run-up to a ramp")
	var lines: Array = (holder.find_child("Plaza_neon_v", false, false) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
	var verts: PackedVector3Array = (holder.find_child("Plaza_neon_v", false, false) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var ride := 0
	var trim_marked := 0
	for i in verts.size():
		ride += int(lines[i].y > 0.5)
		trim_marked += int(lines[i].y > 0.5 and verts[i].y > 2.5)
	check(ride > 0 and trim_marked == 0, "the light under a rail and a lip says it can be ridden (%d corners), trim does not (%d)" % [ride, trim_marked])
	var wood: MeshInstance3D = null
	for n: Node in holder.find_children("Plaza_*", "MeshInstance3D", false, false):
		if String(n.name).ends_with("ramp_ply") or String(n.name).ends_with("graphite"):
			wood = n
	var rows := {}
	if wood != null:
		for uv: Vector2 in wood.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] as PackedVector2Array:
			if uv.x > 1000.0:
				rows[int(uv.x / 1000.0)] = true
	check(rows.size() == 1 and rows.has(2), "ramp wood knows its lip is two sheets up, the deck behind not counted: %s" % [rows.keys()])
	holder.free()
	quit(1 if fails > 0 else 0)
