class_name StreetProps
extends RefCounted
## Baked real-world props (tools/street_props.py). They share one atlas, so every prop in a cell is one mesh and one draw.

const MODEL := "res://assets/models/street/street_props.glb"
const CELL := 48.0
const REACH := 120.0

var count := 0
var _mesh: Dictionary[String, Mesh] = {}
var _cells: Dictionary[Vector2i, Array] = {} ## cell -> [[name, Transform3D]]

func _init() -> void:
	if not ResourceLoader.exists(MODEL):
		return
	var scene: Node = (load(MODEL) as PackedScene).instantiate()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var id := String(node.name)
		if id.right(4).begins_with("_0") and id.right(3).is_valid_int():
			id = id.left(-4)
		_mesh[id] = (node as MeshInstance3D).mesh
	scene.free()

func has(id: String) -> bool:
	return _mesh.has(id)

func bounds(id: String) -> AABB:
	return _mesh[id].get_aabb() if has(id) else AABB(Vector3(-0.4, 0, -0.4), Vector3(0.8, 0.8, 0.8))

## xf puts the prop's floor centre; its front looks along +z.
func put(id: String, xf: Transform3D) -> void:
	if not has(id):
		return
	var k := Vector2i(floori(xf.origin.x / CELL), floori(xf.origin.z / CELL))
	if not _cells.has(k):
		_cells[k] = []
	_cells[k].append([id, xf])
	count += 1

func commit(parent: Node3D, material: Material) -> void:
	for k in _cells:
		var st := SurfaceTool.new()
		for item: Array in _cells[k]:
			st.append_from(_mesh[item[0]], 0, item[1])
		var mi := MeshInstance3D.new()
		mi.name = "street_%d_%d" % [k.x, k.y]
		mi.mesh = st.commit()
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = REACH
		parent.add_child(mi)
	_cells.clear()
