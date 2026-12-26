class_name HeroBody
extends RefCounted
## The hero's surface and his fingers. The motion code decides how tight each hand holds; this turns that
## into ten fingers. His arms from the elbow down are grown anew (assets/models/blaster/arms.gd).
## Order: RiderVisual.dress(), then dress(); prepare_hands() once; pose_hands() every frame.

const FINGERS: PackedStringArray = ["index", "middle", "ring", "pinky", "thumb"]
## Degrees each finger bends at its root and in the middle, open and closed. Open is a hand at rest, not a
## board: the fingers hang a little more curled toward the little one.
const OPEN: Array[Vector2] = [Vector2(19, 30), Vector2(25, 36), Vector2(30, 40), Vector2(34, 42), Vector2(10, 20)]
const CLOSED: Array[Vector2] = [Vector2(66, 88), Vector2(70, 92), Vector2(72, 94), Vector2(74, 92), Vector2(30, 46)]
## Degrees an open finger stands away from its neighbours, toward the thumb. Side by side they are one mitten from three metres off.
const SPLAY: Array[float] = [2.5, 0.5, -1.5, -3.5, 2.0]
const STEEL := Vector3(0.88, 1.0, 0.88) ## the steel fingers are as thick as the gaps between them: slimmer, they are fingers
const THIN := "res://assets/models/hero/head_thin.webp"
const AO_LIGHT := 0.3
## Skin under a lamp (the head and the skin round the eyes must agree, or the seam shows; tools/hero_face_finish.py
## draws the relief and shine that go with it). The engine's scatter blurred his pores into wax, and draws nothing at all
## in the shop's see-through viewport: less of it, and a warm red that spills past the edge of the shadow instead.
const SSS := 0.14
const BLEED := Color(0.19, 0.065, 0.048)
const Arms := preload("res://assets/models/blaster/arms.gd") ## both arms from the elbow down
const Characters := preload("res://look/characters.gd")
const Stubble := preload("res://player/stubble.gd") ## single hairs over the painted beard and brows
const SKIN := "res://assets/models/chars/%s_skin.png"
## The one change to the face the game shipped with: his skin was painted far too tan. A linear gain on its colour,
## the same everywhere on head, neck and hand, so every plane, brow and hair keeps its contrast and takes the light
## of wherever he is. PLAY is how he rides and stands in the shop, about half way from the paint to STAGE, and pink
## under a plain lamp. STAGE is for the title alone, whose warm lamps need more taken out.
const PLAY := Vector3(1.02, 1.27, 1.45)
const STAGE := Vector3(0.97, 1.56, 1.9)
const SHOP := Vector3(1.12, 1.24, 1.34) ## the shop's cool rim greys him: more of the pink comes from the skin there

static var _bones: Dictionary = {} ## skeleton instance id -> 20 bone indices, left hand then right


## Skin, eyes and cloth, on the hero's own copies of his materials.
static func dress(hero: Node3D) -> void:
	for found: Node in hero.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		for i in body.get_surface_override_material_count():
			var m := body.get_active_material(i) as StandardMaterial3D
			if m == null or not (m.resource_name == "hero" or m.resource_name.begins_with("hero_head")):
				continue
			var head := m.resource_name.begins_with("hero_head")
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_skin_mode = true
			m.subsurf_scatter_strength = SSS if head else 0.35 # more washes his colour out
			m.subsurf_scatter_texture = load(SKIN % ("hero_head" if head else "hero"))
			m.normal_scale = 1.0
			m.metallic_specular = 0.45 if head else 0.5
			if head and ResourceLoader.exists(THIN):
				m.ao_enabled = true # the hollows of the face, baked by tools/hero_skin.py beside the shine
				m.ao_texture = m.roughness_texture
				m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
				m.ao_light_affect = AO_LIGHT
				m.backlight_enabled = true # ears and nostrils with a lamp behind them
				m.backlight = BLEED
				m.backlight_texture = load(THIN)
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		Arms.fit(hero, body)
		if _has_face(body):
			Stubble.grow(body)
	fair(hero)


static func _has_face(body: MeshInstance3D) -> bool:
	for i in body.mesh.get_surface_count() if body.mesh else 0:
		var m := body.mesh.surface_get_material(i)
		if m and m.resource_name.begins_with("hero_head"):
			return true
	return false


## `gain` on his head, the skin round his eyes, his hand and any forearm the jacket's picture still shows. Each man
## gets copies of those materials, so the one on the title does not colour the one in the shop.
static func fair(hero: Node3D, gain: Vector3 = PLAY) -> void:
	for found: Node in hero.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		for i in body.get_surface_override_material_count():
			var any := body.get_active_material(i)
			if any is ShaderMaterial and any.resource_name == "face_eyes":
				if not any.has_meta("own"): # shared, the shop showed the title's gain round his eyes: two pale patches
					any = any.duplicate() as ShaderMaterial
					any.set_meta("own", true)
					body.set_surface_override_material(i, any)
				(any as ShaderMaterial).set_shader_parameter("fair_gain", gain)
				(any as ShaderMaterial).set_shader_parameter("tone", Characters.hero_tone()) # as the head has it, street or none
				continue
			var m := any as StandardMaterial3D
			if m and m.resource_name == "mouth_hair": # the gain of the skin it grows from, and that skin's exposure
				var k := Characters.hero_tone()
				m.albedo_color = Color(gain.x * k, gain.y * k, gain.z * k).linear_to_srgb()
				continue
			if m == null or not (m.resource_name == "hero" or m.resource_name == "hero_hand_skin" or m.resource_name.begins_with("hero_head")):
				continue
			if not m.has_meta("own"):
				m = m.duplicate() as StandardMaterial3D
				m.set_meta("own", true)
				m.set_meta("paint", m.albedo_color)
				body.set_surface_override_material(i, m)
			if m.resource_name == "hero":
				var one := Image.create_empty(1, 1, false, Image.FORMAT_RGBAF)
				one.set_pixel(0, 0, Color(gain.x, gain.y, gain.z, 1.0))
				m.detail_enabled = true
				m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
				m.detail_albedo = ImageTexture.create_from_image(one)
				m.detail_mask = load(SKIN % "hero")
			else:
				var c := (m.get_meta("paint") as Color).srgb_to_linear()
				m.albedo_color = Color(c.r * gain.x, c.g * gain.y, c.b * gain.z, c.a).linear_to_srgb()


## Look the finger bones up. They are part of hero.glb, so no mesh is edited here. False when the model
## has none.
static func prepare_hands(skeleton: Skeleton3D) -> bool:
	if skeleton == null:
		return false
	var id := skeleton.get_instance_id()
	if not _bones.has(id):
		var out := PackedInt32Array()
		for side: String in ["L", "R"]:
			for finger in FINGERS:
				for part: String in ["a", "b"]:
					out.append(skeleton.find_bone("hand_%s_%s.%s" % [finger, part, side]))
		if out.has(-1):
			return false
		_bones[id] = out
		skeleton.tree_exited.connect(func() -> void: _bones.erase(id), CONNECT_ONE_SHOT)
	return true


## How tightly each hand holds: 0 open and at rest, 1 a fist. Call it every frame, after the body is posed.
static func pose_hands(skeleton: Skeleton3D, left: float, right: float) -> void:
	if not prepare_hands(skeleton):
		return
	var bones: PackedInt32Array = _bones[skeleton.get_instance_id()]
	for side: String in ["L", "R"]:
		skeleton.set_bone_pose_scale(skeleton.find_bone("hand." + side), Vector3.ONE * Arms.HAND_SIZE)
	for hand in 2:
		var grip := clampf(left if hand == 0 else right, 0.0, 1.0)
		for f in 5:
			# the little finger leads and the index follows, as a real hand closes; the thumb goes last, on top
			var lead: float = [0.1, 0.06, 0.03, 0.0, 0.22][f]
			var k := pow(smoothstep(lead, lead + 0.78, grip), 1.5) if grip < 1.0 else 1.0 # a hand at rest stays long
			var bend: Vector2 = (OPEN[f] as Vector2).lerp(CLOSED[f], k)
			for part in 2:
				var bone := bones[hand * 10 + f * 2 + part]
				var turn := Quaternion(Vector3.RIGHT, deg_to_rad(bend[part]))
				if part == 0:
					turn = Quaternion(Vector3.BACK, deg_to_rad(SPLAY[f] * (1.0 - k)) * (1.0 if hand == 0 else -1.0)) * turn
					if hand == 0:
						skeleton.set_bone_pose_scale(bone, STEEL)
				skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion() * turn)
