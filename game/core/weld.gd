extends RefCounted
## Many small meshes that never move against each other are one mesh: one node for the engine to place, cull and draw,
## with one surface for each material. The picture is the same.


## parts: [[mesh, where it sits, its material], ...]. The result carries the materials on its surfaces.
static func weld(parts: Array) -> ArrayMesh:
	var tools := {} ## material -> SurfaceTool, in the order they came
	for p: Array in parts:
		var mat: Material = p[2]
		if not tools.has(mat):
			tools[mat] = SurfaceTool.new()
		var mesh: Mesh = p[0]
		for s in mesh.get_surface_count():
			(tools[mat] as SurfaceTool).append_from(mesh, s, p[1])
	var out: ArrayMesh = null
	# (look/characters.gd caps the glow of what it finds on a node; welded meshes carry it on their surfaces)
	for mat: Material in tools:
		out = (tools[mat] as SurfaceTool).commit(out)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	out.set_meta("welded", true)
	return out


## The unnamed little meshes under `node`, and under the unnamed or named holders below it, welded where they stand.
## Only for things whose parts nothing moves, hides or looks up one by one: a mesh with a name, a script or children
## of its own stays as it is.
static func weld_children(node: Node3D) -> void:
	var groups := {} ## [shadow, range] -> [MeshInstance3D, ...]
	for c: Node in node.get_children():
		var mi := c as MeshInstance3D
		if mi == null:
			if c is Node3D:
				weld_children(c as Node3D)
			continue
		if not str(mi.name).begins_with("@") or mi.get_child_count() > 0 or mi.get_script() != null or not mi.visible \
				or mi.mesh == null or mi.material_override == null:
			continue
		(groups.get_or_add([mi.cast_shadow, mi.visibility_range_end], []) as Array).append(mi)
	for key: Array in groups:
		var list: Array = groups[key]
		if list.size() < 2:
			continue
		var out := MeshInstance3D.new()
		out.mesh = weld(list.map(func(mi: MeshInstance3D) -> Array: return [mi.mesh, mi.transform, mi.material_override]))
		out.cast_shadow = key[0]
		out.visibility_range_end = key[1]
		for mi: MeshInstance3D in list:
			node.remove_child(mi)
			mi.free()
		node.add_child(out)
