extends SceneTree
## Headless: the hero's clothes keep what tools/hero_garments.py gave them: leather on his collar, ribs on the neck of his
## shirt, and a shine map that does not sparkle at a distance.

var _fails := 0


func _init() -> void:
	var hero: Node = (load("res://assets/models/hero.glb") as PackedScene).instantiate()
	var seen := {}
	for found: Node in hero.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		for i in body.mesh.get_surface_count():
			var m := body.mesh.surface_get_material(i) as BaseMaterial3D
			if m == null or not m.resource_name.begins_with("collar_"):
				continue
			seen[m.resource_name] = m
	_check(seen.has("collar_leather") and seen["collar_leather"].normal_texture != null and seen["collar_leather"].albedo_texture != null, "no grain or stitching on the collar")
	_check(seen.has("collar_tee") and seen["collar_tee"].normal_texture != null, "no ribs on the neck of the shirt")
	var limit := FileAccess.get_file_as_string("res://assets/models/hero/body_orm.webp.import")
	_check(limit.contains("roughness/mode=3") and limit.contains("body_normal.webp"), "the clothes' shine is not limited by their relief: it sparkles far off")
	hero.free()
	print("test_cloth: %d failed" % _fails)
	quit(1 if _fails else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
		print("FAIL ", what)
