extends SceneTree
## Second half of tools/people_props.py: WORK/<name>.{glb,png} -> assets/people_bought/props/<name>.res, a mesh with its material.
## godot --headless --path . --script res://tools/people_props.gd -- WORK
## The results are licensed files: git-ignored, never committed.

const OUT := "res://assets/people_bought/props/"


func _initialize() -> void:
	var work := OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(OUT)
	for f in DirAccess.get_files_at(work):
		if not f.ends_with(".glb"):
			continue
		var name := f.get_basename()
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_file(work.path_join(f), state)
		var top := doc.generate_scene(state)
		var body := top.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
		var mesh := ArrayMesh.new()
		for s in body.mesh.get_surface_count():
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body.mesh.surface_get_arrays(s))
		var im := Image.load_from_file(work.path_join(name + ".png"))
		im.generate_mipmaps()
		im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(im)
		m.roughness = 0.55
		if name == "stick":
			m.emission_enabled = true
			m.emission = Color("9cff3a")
			m.emission_energy_multiplier = 2.2
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, m)
		mesh.resource_name = name
		var bad := ResourceSaver.save(mesh, OUT + name + ".res", ResourceSaver.FLAG_COMPRESS)
		print("%s %s %d kB, %s" % ["ok  " if bad == OK else "FAIL", name, FileAccess.get_file_as_bytes(OUT + name + ".res").size() / 1000, mesh.get_aabb()])
		top.free()
	quit()
