extends SceneTree
## core/shelf.gd: what is read back is what was made, and a changed or damaged file is never used.
var fails := 0

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	fails += 0 if ok else 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await process_frame
	var shelf: GDScript = load("res://core/shelf.gd")
	var outfit: GDScript = load("res://player/outfit.gd")
	var path: String = shelf.get("PATH")
	var mine := FileAccess.get_file_as_bytes(path) # the player's own file comes back at the end
	DirAccess.remove_absolute(path)
	check(not shelf.call("take"), "no file: nothing taken")
	var t := Time.get_ticks_msec()
	outfit.call("warm")
	var made_ms := Time.get_ticks_msec() - t
	var made: Dictionary = (outfit.get("_meshes") as Dictionary).duplicate()
	check(made.size() > 50, "%d pieces made in %d ms" % [made.size(), made_ms])
	shelf.call("put")
	check(FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".new"), "and written, %d kB" % (FileAccess.get_file_as_bytes(path).size() / 1024))
	(outfit.get("_meshes") as Dictionary).clear()
	t = Time.get_ticks_msec()
	check(shelf.call("take"), "the next start takes them")
	outfit.call("warm")
	var read_ms := Time.get_ticks_msec() - t
	check(read_ms * 4 < made_ms, "in %d ms instead of %d" % [read_ms, made_ms])
	var got: Dictionary = outfit.get("_meshes")
	var bad := PackedStringArray()
	for id: String in made:
		if not got.has(id) or not _same(made[id], got[id]):
			bad.append(id)
	check(got.size() == made.size() and bad.is_empty(), "every piece is the same: shape, colours, bones, paint %s" % [bad])
	var good := FileAccess.get_file_as_bytes(path)
	for where: int in [5, 40, good.size() / 2]:
		var hurt := good.duplicate()
		hurt[where] = (hurt[where] + 1) % 256
		_write(path, hurt)
		check(not shelf.call("take"), "a wrong byte at %d: not used" % where)
	_write(path, good.slice(0, good.size() / 3))
	check(not shelf.call("take"), "cut short: not used")
	shelf.call("put")
	check(shelf.call("take"), "and the next start writes a good one again")
	if mine.is_empty():
		DirAccess.remove_absolute(path)
	else:
		_write(path, mine)
	print("test_shelf: %d failure(s)" % fails)
	quit(1 if fails > 0 else 0)

func _write(path: String, bytes: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()

func _same(a: ArrayMesh, b: ArrayMesh) -> bool:
	if a.get_surface_count() != b.get_surface_count():
		return false
	for i in a.get_surface_count():
		if a.surface_get_format(i) != b.surface_get_format(i) or a.surface_get_material(i) != b.surface_get_material(i):
			return false
		var x := a.surface_get_arrays(i)
		var y := b.surface_get_arrays(i)
		for k in Mesh.ARRAY_MAX:
			if k in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TANGENT]:
				# the engine packs these two into 16 bits each time a mesh is made: they may move by the last bit, no more
				var p: PackedFloat32Array = _flat(x[k])
				var q: PackedFloat32Array = _flat(y[k])
				if p.size() != q.size():
					return false
				for n in p.size():
					if absf(p[n] - q[n]) > 0.0002:
						return false
			elif x[k] != y[k]:
				return false
	return true

func _flat(v: Variant) -> PackedFloat32Array:
	return PackedFloat32Array() if v == null else (v if v is PackedFloat32Array else (v as PackedVector3Array).to_byte_array().to_float32_array())
