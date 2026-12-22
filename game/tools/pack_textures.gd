@tool
extends EditorScenePostImport
## Release builds only: tools/pack_prep.py puts this on every model in the build copy, with the pictures inside left
## uncompressed. It stores them as Basis like the project does, but with the encoder's best effort and tuned for packing:
## smaller, and closer to the source by measurement. BC1 would halve them again, but its block noise shows on faces.

## Stored at half size, by model and material. Compared on a frozen picture in the fight and in the intro's close-ups: nobody can tell.
## The throne's seat and hull stay as they are, there it shows.
const HALF := {"throne": ["boar", "pod"]}

var _done := {}


func _post_import(root: Node) -> Object:
	var seen := {}
	var rest: Array[Node] = [root]
	while not rest.is_empty():
		var n: Node = rest.pop_back()
		rest.append_array(n.get_children())
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m and not seen.has(m):
				seen[m] = true
				_material(m)
	return root


func _material(m: BaseMaterial3D) -> void:
	for p in m.get_property_list():
		if p.type != TYPE_OBJECT or not String(p.name).ends_with("_texture"):
			continue
		var t := m.get(p.name) as Texture2D
		if t == null or not t.resource_path.get_slice("::", 0) in ["", get_source_file()]:
			continue # a file of its own has its own import settings
		var normal: bool = p.name == "normal_texture"
		if not _done.has(t):
			_done[t] = _store(t.get_image(), normal, m.resource_name in HALF.get(get_source_file().get_file().get_basename(), []))
		m.set(p.name, _done[t])


func _store(img: Image, normal: bool, half: bool) -> Texture2D:
	if img.is_compressed():
		img.decompress()
	if half and img.get_width() > 1024:
		img.clear_mipmaps()
		img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	if not img.has_mipmaps():
		img.generate_mipmaps(normal)
	var t := PortableCompressedTexture2D.new()
	t.keep_compressed_buffer = true # or there is nothing left to save
	t.set_basisu_compressor_params(2, 1.0)
	t.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL, normal)
	return t
