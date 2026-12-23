extends RefCounted
## Hats, bags and collars (Outfit) take seconds to work out and come out the same every time. The first start writes
## them to the player's own folder, later ones read them back: plain numbers, no objects, all on the main thread.
## The key covers version, engine and the files they are made from. When one of those has changed, or the file is
## damaged, everything is made again as if there had never been a file. NG_SHELF=0 leaves it out.

const PATH := "user://shelf.bin"
const LoadLog := preload("res://core/load_log.gd")
const FROM: PackedStringArray = ["res://player/outfit.gd", "res://player/crew.gd", "res://assets/models/chars/fit.json", "res://assets/models/chars/crew.json"]

static var _stale := false ## nothing usable was there: put() writes a new one


static func _key() -> String:
	var out := PackedStringArray([ProjectSettings.get_setting("application/config/version", ""), Engine.get_version_info()["hash"]])
	for path in FROM: # an exported game has the compiled script, one letter longer
		out.append(FileAccess.get_md5(path) if FileAccess.file_exists(path) else FileAccess.get_md5(path + "c"))
	return "|".join(out).md5_text()


## Call it before Outfit.warm(), which makes only what is missing. True when the file was good.
static func take() -> bool:
	_stale = OS.get_environment("NG_SHELF") != "0"
	if not _stale or not FileAccess.file_exists(PATH):
		return false
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null or f.get_length() < 72:
		return false
	var key := f.get_buffer(32).get_string_from_ascii()
	var sum := f.get_buffer(32).get_string_from_ascii()
	var size := f.get_32()
	var packed := f.get_buffer(f.get_length() - f.get_position())
	if key != _key() or size > 200_000_000 or sum != _sum(packed):
		return false
	var all: Variant = bytes_to_var(packed.decompress(size, FileAccess.COMPRESSION_ZSTD))
	if not all is Dictionary:
		return false
	for id: String in all:
		if not Outfit._meshes.has(id):
			Outfit._meshes[id] = _mesh(all[id])
	_stale = false
	LoadLog.mark("shelf read")
	return true


## Written once, at the end of a start that had to make them.
static func put() -> void:
	if not _stale:
		return
	_stale = false
	var all := {}
	for id: String in Outfit._meshes:
		all[id] = _data(Outfit._meshes[id])
	var raw := var_to_bytes(all)
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var f := FileAccess.open(PATH + ".new", FileAccess.WRITE) # a start cut off in the middle leaves the old one alone
	if f == null:
		return
	f.store_buffer(_key().to_ascii_buffer())
	f.store_buffer(_sum(packed).to_ascii_buffer())
	f.store_32(raw.size())
	f.store_buffer(packed)
	f.close()
	DirAccess.rename_absolute(PATH + ".new", PATH)
	LoadLog.mark("shelf written")


static func _sum(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(bytes)
	return h.finish().hex_encode()


## Each surface with the number of its paint: the materials themselves are made anew in every run.
static func _data(mesh: ArrayMesh) -> Array:
	var out: Array = []
	for i in mesh.get_surface_count():
		var which := -1
		for k in 4:
			if Outfit.paint(k) == mesh.surface_get_material(i):
				which = k
		out.append([which, mesh.surface_get_arrays(i)])
	return out


static func _mesh(data: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for part: Array in data:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part[1])
		if int(part[0]) >= 0:
			mesh.surface_set_material(mesh.get_surface_count() - 1, Outfit.paint(part[0]))
	return mesh
