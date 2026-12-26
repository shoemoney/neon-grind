extends SceneTree
## The terrace Voss fights on, as built: its floor is one layer, and nothing on a cable junction stands in the lens's way.
## A second face hidden a millimetre under a tile is not hidden from the bounced light (SDFGI): a pale one lit the arena
## from below and his black jacket came out speckled grey.
## godot --headless --path . --script res://tests/test_arena_floor.gd

const Arena := preload("res://world/parks/arena.gd")
## The raised blocks of Chrome Heights that carry their own tile (world/parks/heights.gd, _slab): flat extent and top.
const TERRACES: Array = [[Rect2(76, -158, 44, 38), 6.0], [Rect2(76, -120, 44, 12), 3.0], [Rect2(120, -158, 12, 50), 3.0]]
const LOW := 0.2 ## metres above the floor: under the deck of a board, nothing of him is behind it


class StubCity extends Node3D:
	var rails: Array[Rail] = []
	var marks: Dictionary[String, Vector3] = {}
	var tag_spots: Array[Dictionary] = []

	func add_rail(rail: Rail) -> void:
		rails.append(rail)


var fails := 0


func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var city := StubCity.new()
	root.add_child(city)
	var parks: Node3D = (load("res://world/skate_parks.gd") as GDScript).new()
	city.add_child(parks)
	parks.call("build", city)
	await process_frame
	var under := 0.0 ## square metres
	var tiles := 0.0
	var tall := 0.0
	var plates := 0
	for n: Node in parks.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(i)
			var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var index: Variant = a[Mesh.ARRAY_INDEX]
			var count: int = (index as PackedInt32Array).size() if index != null and not (index as PackedInt32Array).is_empty() else verts.size()
			for t in count / 3:
				var p: Array[Vector3] = []
				for k in 3:
					p.append(mi.global_transform * verts[(index as PackedInt32Array)[t * 3 + k] if count != verts.size() else t * 3 + k])
				var mid := (p[0] + p[1] + p[2]) / 3.0
				var lit := normals[(index as PackedInt32Array)[t * 3] if count != verts.size() else t * 3].y > 0.99 # a face up
				var area := (p[1] - p[0]).cross(p[2] - p[0]).length() * 0.5
				for terrace: Array in TERRACES:
					var top: float = terrace[1]
					if lit and (terrace[0] as Rect2).grow(-0.1).has_point(Vector2(mid.x, mid.z)):
						if absf(mid.y - top) < 0.0005:
							under += area
						elif absf(mid.y - top - 0.001) < 0.0004:
							tiles += area
				for feed: Vector3 in Arena.FEEDS:
					var at: Vector3 = Arena.C + feed
					if Vector2(mid.x - at.x, mid.z - at.z).length() < 0.7 and mid.y > at.y + 0.02 and mid.y < at.y + 3.0:
						plates += 1
						tall = maxf(tall, maxf(p[0].y, maxf(p[1].y, p[2].y)) - at.y)
	check(tiles > 1500.0, "the terraces are tiled: %d square metres" % tiles)
	check(under < 20.0, "no block shows a second top under the tiles: %.1f square metres" % under)
	check(plates > 0 and tall <= LOW, "the cable junctions are low: %.2f m over the floor (%d triangles)" % [tall, plates])
	quit(1 if fails > 0 else 0)
