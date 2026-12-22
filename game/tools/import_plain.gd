@tool
extends EditorScenePostImport
## Imported cars and the plaza logo leave with the same material switches as everything built in code, so they share
## one shader text (look/plain.gd). Set as import_script/path of those models.

func _post_import(scene: Node) -> Object:
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i) as StandardMaterial3D
			if m != null:
				m.remove_meta("_gltf_primary_texture_coord") # the importer's note; the swatch book would list it twice
				(load("res://look/plain.gd") as GDScript).call("tidy", m)
	return scene
