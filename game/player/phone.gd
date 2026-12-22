class_name Phone
extends BoneAttachment3D
## A phone in somebody's right hand: dark glass, a dim lit screen on the side he looks at, lenses on the
## other. It turns its screen to his eyes by itself, whatever the arm is doing.

const Plain := preload("res://look/plain.gd")
const SIZE := Vector3(0.076, 0.158, 0.0095)

static var _mesh: ArrayMesh
static var _app: Array[Texture2D] = []
static var _screens: Array[StandardMaterial3D] = []

var _slab: MeshInstance3D
var _who: Humanoid
var _head := -1


## Put a phone in his hand (once; afterwards show or hide the node this returns).
static func give(who: Humanoid) -> Phone:
	var p := Phone.new()
	p.name = "Phone"
	p.bone_name = "hand.R"
	p._who = who
	who.skeleton.add_child(p)
	p._head = who.skeleton.find_bone("head")
	p._slab = MeshInstance3D.new()
	p._slab.mesh = _build()
	p._slab.set_surface_override_material(1, _screen(who._seed % 3))
	p._slab.visibility_range_end = 45.0
	p.add_child(p._slab)
	p.aim()
	return p


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		aim()


func aim() -> void:
	if _head < 0 or not is_inside_tree():
		return
	var along := global_basis.y.normalized() # wrist to fingers
	var at := global_position + along * 0.105
	var eyes := _who.skeleton.global_transform * (_who.skeleton.get_bone_global_pose(_head).origin + Vector3(0, 0.07, 0))
	var out := (eyes - at).normalized()
	# held upright: its long side follows the fingers as far as the screen lets it
	var up := along - out * along.dot(out)
	up = up.normalized() if up.length() > 0.2 else Vector3.UP
	_slab.global_transform = Transform3D(Basis(up.cross(out), up, out), at + up * 0.03 + out * 0.012)


## What is on it: a feed, a chat or the camera, drawn once.
static func _screen(which: int) -> StandardMaterial3D:
	if _app.is_empty():
		for n in 3:
			var im := Image.create_empty(32, 64, false, Image.FORMAT_RGB8)
			im.fill([Color("0b1420"), Color("101018"), Color("14181c")][n])
			match n:
				0:
					for y in [6, 24, 42]:
						im.fill_rect(Rect2i(3, y, 26, 12), [Color("2a5f86"), Color("7a4a6a"), Color("3d7a5a")][y / 18])
						im.fill_rect(Rect2i(3, y + 13, 16, 2), Color("7a8794"))
				1:
					for y in 6:
						im.fill_rect(Rect2i(3 if y % 2 == 0 else 11, 6 + y * 8, 18, 5), Color("26455f") if y % 2 == 0 else Color("2f7f63"))
				2:
					im.fill_rect(Rect2i(0, 8, 32, 42), Color("2c4668"))
					im.fill_rect(Rect2i(0, 34, 32, 16), Color("23262e"))
					im.fill_rect(Rect2i(13, 54, 6, 6), Color("d0d4d8"))
					im.fill_rect(Rect2i(26, 3, 3, 3), Color("e03030"))
			im.generate_mipmaps()
			_app.append(ImageTexture.create_from_image(im))
	while _screens.size() < 3: # shared: one of its own would be freed before the phone that shows it
		_screens.append(_lit(_app[_screens.size()]))
	return _screens[which]


static func _lit(app: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.02, 0.02, 0.025)
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission_texture = app
	m.emission_energy_multiplier = 1.1
	return Plain.tidy(m, true)


static func _build() -> ArrayMesh:
	if _mesh != null:
		return _mesh
	# a rounded slab: outline once, extruded; the bevel is a second, slightly smaller outline
	var ring := func(inset: float, z: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		var r := 0.012
		for corner in 4:
			var c := Vector2([1, -1, -1, 1][corner], [1, 1, -1, -1][corner]) * Vector2(SIZE.x * 0.5 - r, SIZE.y * 0.5 - r)
			for i in 5:
				var a := (corner + i / 4.0) * PI * 0.5
				out.append(Vector3(c.x + cos(a) * (r - inset), c.y + sin(a) * (r - inset), z))
		return out
	var h := SIZE.z * 0.5
	var rows: Array = [ring.call(0.0015, -h), ring.call(0.0, -h + 0.0018), ring.call(0.0, h - 0.0018), ring.call(0.0015, h)]
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = (rows[0] as PackedVector3Array).size()
	for r in 3:
		for i in n:
			var j := (i + 1) % n
			for v: Vector3 in [rows[r][i], rows[r + 1][j], rows[r][j], rows[r][i], rows[r + 1][i], rows[r + 1][j]]:
				body.add_vertex(v)
	for side: Array in [[rows[3], true], [rows[0], false]]:
		var edge: PackedVector3Array = side[0]
		for i in range(1, n - 1):
			for v: Vector3 in ([edge[0], edge[i + 1], edge[i]] if side[1] else [edge[0], edge[i], edge[i + 1]]):
				body.add_vertex(v)
	# camera bump with two lenses
	for lens: Vector2 in [Vector2(-0.022, 0.058), Vector2(-0.022, 0.036)]:
		for i in 10:
			var a := TAU * i / 10.0
			var b := TAU * (i + 1) / 10.0
			var mid := Vector3(lens.x, lens.y, -h - 0.002)
			var p := mid + Vector3(cos(a), sin(a), 0) * 0.0085
			var q := mid + Vector3(cos(b), sin(b), 0) * 0.0085
			for v: Vector3 in [mid, p, q, p, p + Vector3(0, 0, 0.002), q, q, p + Vector3(0, 0, 0.002), q + Vector3(0, 0, 0.002)]:
				body.add_vertex(v)
	body.generate_normals()
	_mesh = body.commit()
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.022, 0.023, 0.028)
	glass.metallic = 0.5
	glass.roughness = 0.22
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh.surface_set_material(0, Plain.tidy(glass))
	var face := SurfaceTool.new()
	face.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := Vector2(SIZE.x * 0.5 - 0.004, SIZE.y * 0.5 - 0.005)
	for k: int in [0, 2, 1, 0, 3, 2]:
		var c: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][k]
		face.set_normal(Vector3.BACK)
		face.set_uv(Vector2(c.x * 0.5 + 0.5, 0.5 - c.y * 0.5))
		face.add_vertex(Vector3(c.x * w.x, c.y * w.y, h + 0.0004))
	face.commit(_mesh)
	return _mesh
