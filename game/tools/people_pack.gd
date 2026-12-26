extends SceneTree
## Second half of tools/people.py: WORK/<kind>.{json,bin,png} -> assets/people_bought/<kind>.scn, ready to instantiate,
## and people.json with everybody's measurements. godot --headless --path . --script res://tools/people_pack.gd -- WORK [kind ...]
## The results are licensed files: git-ignored, never committed.

const OUT := "res://assets/people_bought/"
const FACES: PackedStringArray = ["blink", "smile", "open", "brows"]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("people_pack.gd -- WORK [kind ...]")
		quit(1)
		return
	var work := args[0]
	var kinds := args.slice(1)
	if kinds.is_empty():
		for f in DirAccess.get_files_at(work):
			if f.ends_with(".json"):
				kinds.append(f.get_basename())
	for kind in kinds:
		_one(work, kind)
	var index := {} # what was packed before from another folder stays: the gangs are made apart from the street
	var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(OUT + "people.json")) if FileAccess.file_exists(OUT + "people.json") else null
	if old is Dictionary:
		for kind: String in old:
			if FileAccess.file_exists(OUT + kind + ".scn"):
				index[kind] = old[kind]
	for f in DirAccess.get_files_at(work):
		if f.ends_with(".json"):
			var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work.path_join(f)))
			if FileAccess.file_exists(OUT + str(d.kind) + ".scn"):
				index[d.kind] = d.fit
	var out := FileAccess.open(OUT + "people.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(index, "", true))
	quit()


func _one(work: String, kind: String) -> void:
	var began := Time.get_ticks_msec()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(work.path_join(kind + ".json")))
	var raw := FileAccess.get_file_as_bytes(work.path_join(kind + ".bin"))
	var part := func(name: String) -> PackedByteArray: return raw.slice(int(d.at[name][0]), int(d.at[name][0]) + int(d.at[name][1]))
	var v3 := func(name: String) -> PackedVector3Array:
		var f: PackedFloat32Array = part.call(name).to_float32_array()
		var o := PackedVector3Array()
		for i in f.size() / 3:
			o.append(Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2]))
		return o
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v3.call("pos")
	a[Mesh.ARRAY_NORMAL] = v3.call("nrm")
	var uv := PackedVector2Array()
	var flat: PackedFloat32Array = part.call("uv").to_float32_array()
	for i in flat.size() / 2:
		uv.append(Vector2(flat[i * 2], flat[i * 2 + 1]))
	a[Mesh.ARRAY_TEX_UV] = uv
	var col := PackedColorArray()
	var m: PackedFloat32Array = part.call("marks").to_float32_array()
	for i in m.size() / 4:
		col.append(Color(m[i * 4], m[i * 4 + 1], m[i * 4 + 2], m[i * 4 + 3]))
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_BONES] = part.call("bones").to_int32_array()
	a[Mesh.ARRAY_WEIGHTS] = part.call("weights").to_float32_array()
	a[Mesh.ARRAY_INDEX] = part.call("index").to_int32_array()
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.generate_tangents()
	a = st.commit_to_arrays()
	# the faces, seen from the skin they lie on
	var normal: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var tangent: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
	var stands: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var wet: PackedFloat32Array = part.call("wet").to_float32_array()
	var flags := 0
	for f in FACES.size():
		var move: PackedVector3Array = v3.call(FACES[f])
		var o := PackedByteArray()
		o.resize(normal.size() * 8)
		for i in normal.size():
			var n := normal[i]
			var t := Vector3(tangent[i * 4], tangent[i * 4 + 1], tangent[i * 4 + 2])
			o.encode_half(i * 8, move[i].dot(n))
			o.encode_half(i * 8 + 2, move[i].dot(t))
			o.encode_half(i * 8 + 4, move[i].dot(n.cross(t) * tangent[i * 4 + 3]))
			o.encode_half(i * 8 + 6, wet[i] if f == 0 else stands[i][f - 1]) # and where he stands in his own space, for what is printed on him
		a[Mesh.ARRAY_CUSTOM0 + f] = o
		flags |= Mesh.ARRAY_CUSTOM_RGBA_HALF << (Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT + Mesh.ARRAY_FORMAT_CUSTOM_BITS * f)
	var maker := ImporterMesh.new()
	maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "body", flags)
	maker.generate_lods(25.0, 60.0, [])
	var steps: Array = []
	for i in maker.get_surface_lod_count(0):
		steps.append(maker.get_surface_lod_indices(0, i).size() / 3)
	var mesh := maker.get_mesh()
	mesh.resource_name = kind

	var skin := Skin.new()
	var bones := Skeleton3D.new()
	bones.name = "rig"
	var rest: Array[Transform3D] = []
	for b: Dictionary in d.bones:
		var x: Array = b.basis
		var at := Transform3D(Basis(_v(x[0]), _v(x[1]), _v(x[2])).orthonormalized(), _v(b.at))
		rest.append(at)
		var i := bones.add_bone(b.name)
		if int(b.parent) >= 0:
			bones.set_bone_parent(i, int(b.parent))
			at = rest[int(b.parent)].affine_inverse() * at
		bones.set_bone_rest(i, at)
		skin.add_named_bind(b.name, rest[i].affine_inverse())
	bones.reset_bone_poses()

	var mat := ShaderMaterial.new()
	mat.resource_name = kind
	mat.shader = load("res://player/people.gdshader")
	mat.set_shader_parameter("albedo_tex", _picture(work, kind, "albedo"))
	mat.set_shader_parameter("normal_tex", _picture(work, kind, "normal"))
	mat.set_shader_parameter("orm_tex", _picture(work, kind, "orm"))
	mat.set_shader_parameter("zone_tex", _picture(work, kind, "zones"))
	var fighter := FileAccess.file_exists(work.path_join(kind + "_alt.png"))
	if fighter: # the second look: the same man in another of his five sets of clothes
		mat.set_shader_parameter("alt_tex", _picture(work, kind, "alt"))
	mat.set_shader_parameter("grain_tex", load("res://assets/models/chars/grain.png"))
	var mean: Dictionary = d.fit.mean
	mat.set_shader_parameter("zone_mean", Vector3(mean.top, mean.legs, mean.hair))
	var high: Dictionary = d.fit.torso.high
	mat.set_shader_parameter("print_at", Vector3(float(high.y) - 0.055 * float(d.fit.height), 0.105 * float(d.fit.height), (float(high.front) + float(high.back)) * 0.5))
	mat.set_shader_parameter("boar_tex", load("res://assets/models/chars/boar.png"))
	mesh.surface_set_material(0, mat)

	var top := Node3D.new()
	top.name = kind
	top.add_child(bones)
	bones.owner = top
	var body := MeshInstance3D.new()
	body.name = "body"
	body.mesh = mesh
	body.skin = skin
	bones.add_child(body)
	body.owner = top
	body.skeleton = NodePath("..")
	if not (kind.begins_with("gang") or kind.begins_with("nova")): # nobody lends their masked heads to a coat
		_head(work, kind, d, a, flags, top)
	var pack := PackedScene.new()
	pack.pack(top)
	var bad := ResourceSaver.save(pack, OUT + kind + ".scn", ResourceSaver.FLAG_COMPRESS)
	top.free()
	print("%s %s %.1f MB, triangles %d %s, %d ms" % ["ok  " if bad == OK else "FAIL", kind, FileAccess.get_file_as_bytes(OUT + kind + ".scn").size() / 1e6,
		(a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3, steps, Time.get_ticks_msec() - began])


## His head and neck by themselves, for a coat out of our own wardrobe (player/people.gd COATS): a mesh on chest, neck and head, and
## what player/crew.gd has to know to set it on another body. Both travel as notes on the scene.
static func _head(work: String, kind: String, d: Dictionary, a: Array, flags: int, top: Node3D) -> void:
	var names: Array = (d.bones as Array).map(func(b: Dictionary) -> String: return b.name)
	var joint: Dictionary = {}
	for b: Dictionary in d.bones:
		joint[b.name] = _v(b.at)
	var zones := Image.load_from_file(work.path_join(kind + "_zones.png"))
	var skin := Image.load_from_file(work.path_join(kind + "_albedo.png"))
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var on := PackedFloat32Array() # weight of the head, then of the neck
	var chin := INF
	var tones: Array[Color] = []
	var bare := PackedByteArray()
	for v in pos.size():
		var w := [0.0, 0.0]
		for k in 4:
			if names[bones[v * 4 + k]] in ["head", "neck"]:
				w[0 if names[bones[v * 4 + k]] == "head" else 1] += weights[v * 4 + k]
		on.append(w[0])
		on.append(w[1])
		var q := uv[v].clamp(Vector2.ZERO, Vector2.ONE * 0.999)
		var z := zones.get_pixelv(q * Vector2(zones.get_size()))
		var flesh := z.r > 0.5
		bare.append(int(flesh or (z.g > 0.4 and z.b > 0.4) or w[0] > 0.7))
		if flesh and w[0] > 0.6 and pos[v].z < joint.head.z - 0.03:
			tones.append(skin.get_pixelv(q * Vector2(skin.get_size())).srgb_to_linear())
			if absf(pos[v].x) < 0.012 and pos[v].z < joint.head.z - 0.05:
				chin = minf(chin, pos[v].y)
	var keep := PackedByteArray()
	for v in pos.size():
		var off := Vector2(pos[v].x, pos[v].z - lerpf(joint.neck.z, joint.head.z, clampf(inverse_lerp(joint.neck.y, joint.head.y, pos[v].y), 0.0, 1.0)))
		keep.append(int(bare[v] == 1 and on[v * 2] + on[v * 2 + 1] > 0.05 and (on[v * 2] > 0.55 or off.length() < 0.11)))
	var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var cut := PackedInt32Array()
	for t in index.size() / 3:
		if keep[index[t * 3]] + keep[index[t * 3 + 1]] + keep[index[t * 3 + 2]] == 3:
			cut.append_array(index.slice(t * 3, t * 3 + 3))
	# only the points it needs
	var place := {}
	var order := PackedInt32Array()
	for i in cut.size():
		if not place.has(cut[i]):
			place[cut[i]] = order.size()
			order.append(cut[i])
		cut[i] = place[cut[i]]
	var b: Array = []
	b.resize(Mesh.ARRAY_MAX)
	for part: Array in [[Mesh.ARRAY_VERTEX, 1], [Mesh.ARRAY_NORMAL, 1], [Mesh.ARRAY_TEX_UV, 1], [Mesh.ARRAY_COLOR, 1], [Mesh.ARRAY_TANGENT, 4],
			[Mesh.ARRAY_CUSTOM0, 8], [Mesh.ARRAY_CUSTOM1, 8], [Mesh.ARRAY_CUSTOM2, 8], [Mesh.ARRAY_CUSTOM3, 8]]:
		var from: Variant = a[part[0]]
		var to: Variant = from.slice(0, 0)
		for v in order:
			to.append_array(from.slice(v * int(part[1]), (v + 1) * int(part[1])))
		b[part[0]] = to
	var bb := PackedInt32Array()
	var bw := PackedFloat32Array()
	for v in order:
		bb.append_array(PackedInt32Array([0, 1, 2, 0]))
		bw.append_array(PackedFloat32Array([maxf(0.0, 1.0 - on[v * 2] - on[v * 2 + 1]), on[v * 2 + 1], on[v * 2], 0.0]))
	b[Mesh.ARRAY_BONES] = bb
	b[Mesh.ARRAY_WEIGHTS] = bw
	b[Mesh.ARRAY_INDEX] = cut
	var maker := ImporterMesh.new()
	maker.add_surface(Mesh.PRIMITIVE_TRIANGLES, b, [], {}, null, "head", flags)
	maker.generate_lods(25.0, 60.0, [])
	tones.sort_custom(func(p: Color, q: Color) -> bool: return p.get_luminance() < q.get_luminance())
	var tone := tones[tones.size() / 2]
	top.set_meta("head", maker.get_mesh())
	top.set_meta("facts", {"chin": chin, "depth": joint.head.z, "face": [tone.r, tone.g, tone.b], "arms": []})
	print("  %s head: %d triangles, chin %.3f" % [kind, cut.size() / 3, chin])


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## BC7 for what the eye reads as colour, BC5 for relief, BC1 for the rest.
static func _picture(work: String, kind: String, what: String) -> Texture2D:
	var im := Image.load_from_file(work.path_join("%s_%s.png" % [kind, what]))
	im.convert(Image.FORMAT_RGB8)
	if what == "normal": # nobody sees the difference from a metre on, and it pays for five more people
		im.resize(im.get_width() / 2, im.get_height() / 2, Image.INTERPOLATE_LANCZOS)
	elif what == "albedo" and kind.begins_with("nova"): # eight of them in dark kit: what 2048 adds is not worth 20 MB
		im.resize(1536, 1536, Image.INTERPOLATE_LANCZOS)
	im.generate_mipmaps(what == "normal")
	match what:
		"albedo", "alt":
			im.compress(Image.COMPRESS_BPTC, Image.COMPRESS_SOURCE_SRGB)
		"normal":
			im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_NORMAL)
		_:
			im.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_GENERIC)
	print("  %s %s format %d, %.1f MB" % [kind, what, im.get_format(), im.get_data_size() / 1e6])
	return ImageTexture.create_from_image(im)
