extends RefCounted
## Single hairs where the paint has beard and brows, so their edge is not a decal's edge: a few thousand slivers, a
## millimetre or two long, lying close to the skin and tied to the same bones. Each takes the colour of the skin it
## grows from and the light of that skin, so nothing changes tone or outline; it only stops being flat.
## Grown once, shared by every copy of him, and not drawn past SEEN metres: in play they cost nothing.

const NAME := "Stubble"
const SEEN := 2.7 ## metres: the title and the shop's close look are inside it, the camera that follows him (3 m) is not
const DARKER := 1.06 ## a hair against its own root: a little lighter, or the beard under them goes black
const SKIN_PARTS: PackedStringArray = ["hero_head", "face_eyes"]

static var _sown: ArrayMesh


## Put them on this body's head. `body` is the skinned mesh that carries the face.
static func grow(body: MeshInstance3D) -> void:
	var holder := body.get_parent()
	if holder.has_node(NAME) or body.mesh == null:
		return
	if _sown == null:
		_sown = _sow(body.mesh)
	if _sown == null:
		return
	var hair := MeshInstance3D.new()
	hair.name = NAME
	hair.mesh = _sown
	hair.skin = body.skin
	hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hair.visibility_range_end = SEEN
	hair.layers = body.layers
	holder.add_child(hair)
	hair.transform = body.transform
	hair.skeleton = body.skeleton
	var own := (_sown.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	hair.set_surface_override_material(0, own) # each man his own, for hero_body.fair()


## How thick (0..1), how long in metres and which way a hair lies at a place on his head, given how dark the paint is.
static func hair_at(p: Vector3, luma: float) -> Array:
	var x := absf(p.x)
	var front := smoothstep(-0.05, -0.072, p.z)
	var lips := exp(-pow((p.y - 1.604) / 0.0085, 2.0)) * smoothstep(0.03, 0.022, x)
	var dark := smoothstep(0.46, 0.3, luma)
	var out := signf(p.x)
	var goatee := smoothstep(1.534, 1.546, p.y) * smoothstep(1.634, 1.624, p.y) * smoothstep(0.052, 0.042, x) * front * (1.0 - lips)
	if goatee * dark > 0.05: # thickest where the paint goes from dark to skin: that is the edge to break
		return [goatee * dark * (0.55 + 0.45 * smoothstep(0.22, 0.34, luma)), 0.0024, Vector3(out * (0.8 if p.y > 1.606 else 0.25), -1.0, -0.1)]
	var brow := smoothstep(1.697, 1.703, p.y) * smoothstep(1.730, 1.721, p.y) * smoothstep(0.062, 0.052, x) * smoothstep(0.008, 0.015, x) * front
	if brow * dark > 0.05:
		return [brow * dark * 0.5, 0.0036, Vector3(out, 0.3 - 1.2 * smoothstep(0.03, 0.055, x), 0.0)]
	# the shaved jaw: short, few, and most of all seen against what is behind him
	var jaw := smoothstep(1.625, 1.6, p.y - 0.12 * clampf(x - 0.03, 0.0, 1.0)) * smoothstep(1.545, 1.562, p.y) * smoothstep(0.0, -0.025, p.z) * (1.0 - lips)
	if jaw > 0.05:
		return [jaw * (0.05 + 0.12 * dark), 0.001, Vector3(0.0, -1.0, 0.0)]
	return [0.0, 0.0, Vector3.DOWN]


static func _sow(mesh: Mesh) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4171
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var per := 4
	for s in mesh.get_surface_count():
		var m := mesh.surface_get_material(s) as BaseMaterial3D
		if m == null or not m.resource_name in SKIN_PARTS or m.albedo_texture == null:
			continue
		var art: Image = m.albedo_texture.get_image()
		if art == null or (art.is_compressed() and art.decompress() != OK):
			return null
		var arrays := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var vb: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var vw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		per = vb.size() / v.size()
		for t in range(0, index.size(), 3):
			var a := index[t]
			var b := index[t + 1]
			var c := index[t + 2]
			var middle := (v[a] + v[b] + v[c]) / 3.0
			if middle.y < 1.53 or middle.y > 1.735 or middle.z > 0.005 or (middle.y > 1.636 and middle.y < 1.694):
				continue # no hair there
			# at most forty to a square centimetre
			var tries := int((v[b] - v[a]).cross(v[c] - v[a]).length() * 0.5 * 400000.0 + rng.randf())
			for n in tries:
				var r := sqrt(rng.randf())
				var q := rng.randf()
				var share := Vector3(1.0 - r, r * (1.0 - q), r * q)
				var p := v[a] * share.x + v[b] * share.y + v[c] * share.z
				var at := uv[a] * share.x + uv[b] * share.y + uv[c] * share.z
				var paint := art.get_pixel(posmod(int(at.x * art.get_width()), art.get_width()), posmod(int(at.y * art.get_height()), art.get_height()))
				var hair := hair_at(p, paint.get_luminance())
				if rng.randf() > float(hair[0]):
					continue
				var up := (nrm[a] * share.x + nrm[b] * share.y + nrm[c] * share.z).normalized()
				var lie: Vector3 = (hair[2] as Vector3).normalized()
				lie = (lie - up * lie.dot(up)).normalized()
				var length: float = hair[1] * rng.randf_range(0.6, 1.3)
				var way := (lie + up * rng.randf_range(0.25, 0.6) + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))).normalized()
				var across := way.cross(up).normalized() * 0.00019
				var tone := rng.randf()
				var colour := Color(paint.r * DARKER, paint.g * DARKER, paint.b * DARKER)
				if tone > 0.94:
					colour = paint.lightened(0.18) # a few grey ones: a man of his years
				var top := a if share.x >= share.y and share.x >= share.z else (b if share.y >= share.z else c)
				for corner: Vector3 in [p - across, p + way * length, p + across]:
					points.append(corner)
					normals.append(up)
					colours.append(colour)
					for k in per:
						bones.append(vb[top * per + k])
						weights.append(vw[top * per + k])
	if points.is_empty():
		return null
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colours
	out[Mesh.ARRAY_BONES] = bones
	out[Mesh.ARRAY_WEIGHTS] = weights
	var grown := ArrayMesh.new()
	grown.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0)
	var own := StandardMaterial3D.new()
	own.resource_name = "mouth_hair" # look/characters.gd leaves "mouth_" alone: no skin sheen on a hair
	own.vertex_color_use_as_albedo = true
	own.vertex_color_is_srgb = true
	own.cull_mode = BaseMaterial3D.CULL_DISABLED
	own.roughness = 0.85 # shinier and slivers this thin sparkle like frost
	own.metallic_specular = 0.3
	grown.surface_set_material(0, own)
	return grown
