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

## Mesh arrays read once per prop: asking the renderer again for every copy was most of the time this took.
var _arrays: Dictionary[String, Array] = {}
var _tangents: Dictionary[String, PackedFloat32Array] = {} ## prop|turn -> turned tangents, a few turns cover them all

func _source(id: String) -> Array:
	if not _arrays.has(id):
		_arrays[id] = _mesh[id].surface_get_arrays(0)
	return _arrays[id]

## Returns the key of the turned tangents.
func _turned(id: String, b: Basis) -> String:
	var key := "%s|%s|%s" % [id, b.x.normalized().snappedf(0.2), b.y.normalized().snappedf(0.2)]
	if not _tangents.has(key):
		var t: PackedFloat32Array = (_source(id)[Mesh.ARRAY_TANGENT] as PackedFloat32Array).duplicate()
		var r := b.orthonormalized()
		for i in range(0, t.size(), 4):
			var v := r * Vector3(t[i], t[i + 1], t[i + 2])
			t[i] = v.x
			t[i + 1] = v.y
			t[i + 2] = v.z
		_tangents[key] = t
	return key

## The arrays of one cell. Runs on worker threads: reads the caches, writes only its own slot.
func _merge(n: int, keys: Array, out: Array) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tans := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	for item: Array in _cells[keys[n]]:
		var xf: Transform3D = item[1]
		var src: Array = _arrays[item[0]]
		var base := verts.size()
		verts.append_array(xf * (src[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		norms.append_array(Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (src[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		tans.append_array(_tangents[item[2]])
		uvs.append_array(src[Mesh.ARRAY_TEX_UV])
		var from := index.size()
		index.append_array(src[Mesh.ARRAY_INDEX])
		for i in range(from, index.size()):
			index[i] += base
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = tans
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = index
	out[n] = arr

func commit(parent: Node3D, material: Material) -> void:
	var keys: Array = _cells.keys()
	for k: Vector2i in keys:
		for item: Array in _cells[k]:
			_source(item[0])
			item.append(_turned(item[0], (item[1] as Transform3D).basis))
	var out: Array = []
	out.resize(keys.size())
	var job := WorkerThreadPool.add_group_task(_merge.bind(keys, out), keys.size(), -1, true, "street props")
	WorkerThreadPool.wait_for_group_task_completion(job)
	for n in keys.size():
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out[n])
		var mi := MeshInstance3D.new()
		mi.name = "street_%d_%d" % [keys[n].x, keys[n].y]
		mi.mesh = mesh
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = REACH
		parent.add_child(mi)
	_cells.clear()
	_arrays.clear()
	_tangents.clear()
