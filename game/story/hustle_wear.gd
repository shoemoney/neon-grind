extends Node
## Puts what he bought on him: the board's art, grip, wheels and trucks, and the print on his back.
## The two static functions also dress the hero in the shop page.

const Plain := preload("res://look/plain.gd")
const Goods := preload("res://story/hustle_goods.gd")

static var _grip: ImageTexture ## light noise, so a coloured grip still looks like sandpaper

var _shown: Array = [null, "", ""] ## [RiderVisual, board, jacket] as last put on
var _wait := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # changed behind the shop page

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	refresh()

func refresh() -> void:
	var visual := _visual()
	if visual == null or visual.get("hero") == null:
		return
	var want := [visual, Goods.worn("board"), Goods.worn("jacket")]
	if want == _shown:
		return
	_shown = want
	var board: Variant = visual.get("board")
	if board is Node3D:
		dress_board(board, want[1])
	var hero: Variant = visual.get("hero")
	if hero is Node3D:
		dress_back(hero, want[2])

func _visual() -> Node:
	var missions := get_parent().get_parent() if get_parent() else null
	var scene := missions.get_parent() if missions else null
	return scene.get_node_or_null(^"RiderVisual") if scene else null

## "" gives him the board he came with.
static func dress_board(board: Node3D, id: String) -> void:
	var deck: Variant = board.get("_deck")
	var art: Variant = board.get("_art")
	var wheels: Variant = board.get("_wheels")
	if not deck is Node3D or not art is StandardMaterial3D or not wheels is Array:
		return
	var skin := art as StandardMaterial3D
	if not board.has_meta("first_art"):
		board.set_meta("first_art", skin.albedo_texture)
	var d := Goods.find(id)
	var tex: Texture2D = Goods.texture(id) if not d.is_empty() else board.get_meta("first_art")
	skin.albedo_texture = tex
	skin.emission_texture = tex
	# the deck shows v 0.16 to 0.84 of its picture; ours has no margin
	skin.uv1_scale = Vector3(1, 1.0 / 0.68, 1) if not d.is_empty() else Vector3.ONE
	skin.uv1_offset = Vector3(0, -0.16 / 0.68, 0) if not d.is_empty() else Vector3.ZERO
	var top: MeshInstance3D = null
	for c in (deck as Node3D).get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh.get_surface_count() == 3:
			top = c
	if top:
		top.set_surface_override_material(0, _cover(Color(str(d["grip"])), 0.9, 0.0, true) if not d.is_empty() else null)
	for w: Variant in wheels:
		if w is MeshInstance3D:
			(w as MeshInstance3D).set_surface_override_material(0, _cover(Color(str(d["wheel"])), 0.35, 0.0) if not d.is_empty() else null)
	for c in board.get_children():
		if c is MeshInstance3D and not (wheels as Array).has(c):
			(c as MeshInstance3D).set_surface_override_material(0, _cover(Color(str(d["truck"])), 0.25, 0.95) if not d.is_empty() else null)

static func _cover(c: Color, roughness: float, metallic: float, grip := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = roughness
	m.metallic = metallic
	if grip:
		if _grip == null:
			var noise := Image.create(128, 128, false, Image.FORMAT_RGB8)
			var rng := RandomNumberGenerator.new()
			rng.seed = 7
			for y in 128:
				for x in 128:
					var v := 0.3 + rng.randf() * rng.randf() * 0.6
					noise.set_pixel(x, y, Color(v, v, v))
			noise.generate_mipmaps()
			_grip = ImageTexture.create_from_image(noise)
		m.albedo_texture = _grip
	return Plain.tidy(m)

## The print lies on whatever shape the jacket has: it is projected from behind.
static func dress_back(hero: Node3D, id: String) -> void:
	var skeleton: Variant = hero.get("skeleton")
	if not skeleton is Skeleton3D:
		return
	var bones := skeleton as Skeleton3D
	var chest := bones.find_bone("chest")
	if chest < 0:
		return
	var hold := bones.get_node_or_null(^"BackPrint") as BoneAttachment3D
	_logo_light(hero, id == "")
	if id == "":
		if hold:
			hold.visible = false
		return
	if hold == null:
		hold = BoneAttachment3D.new()
		hold.name = "BackPrint"
		hold.bone_name = "chest"
		bones.add_child(hold)
		var decal := Decal.new()
		decal.name = "print"
		decal.size = Vector3(0.36, 0.2, 0.36)
		decal.upper_fade = 0.02
		decal.lower_fade = 0.02
		decal.normal_fade = 0.25
		decal.emission_energy = 0.0 # the lamp that follows him is bright enough: more burns it white
		decal.modulate = Color(0.6, 0.6, 0.6)
		var k: float = float(hero.get("height")) / 1.8 if hero.get("height") else 1.0
		# local up points out of his back, local z down his spine
		var at := Transform3D(Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN), Vector3(0, 1.265, 0.13) * k)
		decal.transform = bones.get_bone_global_rest(chest).affine_inverse() * at
		hold.add_child(decal)
	hold.visible = true
	var tex := Goods.texture(id)
	var decal_ := hold.get_node(^"print") as Decal
	decal_.texture_albedo = tex
	decal_.texture_emission = tex

## The logo he came with glows through anything laid over it, so its light goes out while a print covers it.
static func _logo_light(hero: Node3D, on: bool) -> void:
	var glows: Variant = hero.get("_glows")
	var mesh: Variant = hero.get("_mesh")
	if not glows is Array or not mesh is MeshInstance3D:
		return
	var body := mesh as MeshInstance3D
	for g_: Variant in glows:
		var m := g_ as StandardMaterial3D
		if m == null or m.emission_texture == null:
			continue
		if on:
			if m.has_meta("logo_lit"):
				m.emission_texture = m.get_meta("logo_lit")
			continue
		if not m.has_meta("logo_dark"):
			for surface in body.mesh.get_surface_count():
				if body.get_surface_override_material(surface) == m:
					m.set_meta("logo_lit", m.emission_texture)
					m.set_meta("logo_dark", _without_logo(body.mesh.surface_get_arrays(surface), m.emission_texture, float(hero.get("height")) / 1.8))
		if m.has_meta("logo_dark"):
			m.emission_texture = m.get_meta("logo_dark")

## The glow map with everything between the shoulder blades painted black.
static func _without_logo(arrays: Array, glow: Texture2D, k: float) -> Texture2D:
	var img := glow.get_image()
	if img == null or arrays[Mesh.ARRAY_TEX_UV] == null:
		return glow
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_L8)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var box := AABB(Vector3(-0.135, 1.07, 0.03) * k, Vector3(0.27, 0.43, 0.4) * k)
	var inside := PackedByteArray()
	inside.resize(points.size())
	for i in points.size():
		inside[i] = 1 if box.has_point(points[i]) else 0
	var size := Vector2(img.get_size())
	for i in range(0, index.size(), 3):
		if inside[index[i]] == 0 or inside[index[i + 1]] == 0 or inside[index[i + 2]] == 0:
			continue
		var a := uvs[index[i]] * size
		var r := Rect2(a, Vector2.ZERO).expand(uvs[index[i + 1]] * size).expand(uvs[index[i + 2]] * size).grow(2.0)
		if r.size.x < size.x * 0.06 and r.size.y < size.y * 0.06: # one that spans a seam would black out half the coat
			img.fill_rect(Rect2i(r), Color.BLACK)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
