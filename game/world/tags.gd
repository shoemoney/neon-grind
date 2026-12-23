## Which piece of graffiti goes where. The two atlases (tools/tags.py) hold ten rival pieces and four of ours; every wall
## asks here, and gets the piece whose nearest twin is farthest away, so no view shows the same one twice.

const GRID := {"rival": Vector2i(2, 5), "shoe": Vector2i(2, 2)}
const POSTERS := 6 ## paper: not for floors, ramps and curved banks

static var _used: Dictionary = {} ## crew -> [[where, piece]]
static var _quads: Dictionary = {}


## At the start of every city: the same city always gets the same walls.
static func reset() -> void:
	_used = {}


static func pick(crew: String, at: Vector3, paper: bool = true) -> int:
	var grid: Vector2i = GRID[crew]
	var taken: Array = _used.get_or_add(crew, [])
	var best := 0
	var best_d := -1.0
	for i in grid.x * grid.y:
		if i == POSTERS and not paper:
			continue
		var near := 1000.0 - i * 0.01 # nothing up yet: in the order of the atlas
		for t: Array in taken:
			if int(t[1]) == i:
				near = minf(near, at.distance_to(t[0]))
		if near > best_d:
			best_d = near
			best = i
	taken.append([at, best])
	return best


static func rect(crew: String, piece: int) -> Rect2:
	var grid: Vector2i = GRID[crew]
	var cell := Vector2.ONE / Vector2(grid)
	return Rect2(Vector2(piece % grid.x, piece / grid.x) * cell, cell)


## A wall-sized quad showing one piece. Shared: there are only fourteen.
static func quad(crew: String, piece: int) -> ArrayMesh:
	var key := crew + str(piece)
	if not _quads.has(key):
		var r := rect(crew, piece)
		var h := Vector2(1.6, 0.69)
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-h.x, h.y, 0), Vector3(h.x, h.y, 0), Vector3(h.x, -h.y, 0), Vector3(-h.x, -h.y, 0)])
		arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)])
		arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		_quads[key] = m
	return _quads[key]
