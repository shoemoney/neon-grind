extends RefCounted
## Our chrome left arm from the elbow down and the coin blaster folded into it (build.py makes them). The blaster
## comes out when he fires and goes back in a second later. fit() puts them on a hero: one
## skinned mesh on his own bones, so the fingers close and the grip points stay where they were. The hand he came
## with is hidden, not cut: nothing of the model is edited.

const MODEL := "res://assets/models/blaster/blaster.glb"
const WEAR := "res://assets/models/blaster/wear.png" ## scratches on the dull parts
const CHROME := "res://assets/models/blaster/chrome.gdshader"
const MOUTH := Vector3(-0.0604, 0.246, 0.0) ## the muzzle of the blaster when it is out, in the forearm bone's frame
const FOLDED := 0.034 ## metres it sits deeper in the arm when it is away
const HELD := 1.1 ## seconds it stays out after a shot
const GONE: PackedStringArray = ["chrome", "chrome_joint"] ## the materials of the old hand

static var _mesh: ArrayMesh
static var _gun: ArrayMesh
static var _skin: Skin
static var _none: StandardMaterial3D


static func fit(hero: Node3D) -> void:
	var skeletons := hero.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	var sk: Skeleton3D = skeletons[0]
	if sk.has_node("Blaster") or sk.find_bone("hand_thumb_b.L") < 0:
		return
	if _mesh == null:
		_build(sk)
	if _none == null:
		_none = StandardMaterial3D.new()
		_none.resource_name = "blaster_gone"
		_none.albedo_color = Color(0, 0, 0, 0)
		_none.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	for found: Node in hero.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		for i in body.mesh.get_surface_count() if body.mesh else 0:
			var m := body.mesh.surface_get_material(i)
			if m and m.resource_name in GONE:
				body.set_surface_override_material(i, _none)
	var mi := MeshInstance3D.new()
	mi.name = "Blaster"
	mi.mesh = _mesh
	mi.skin = _skin
	sk.add_child(mi)
	mi.skeleton = NodePath("..")
	for found: Node in hero.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		if body != mi and body.skin != null: # as he is lit and seen, so is his arm
			mi.layers = body.layers
			mi.gi_mode = body.gi_mode
			break
	var mount := BoneAttachment3D.new()
	mount.name = "BlasterMount"
	mount.bone_name = "forearm.L"
	sk.add_child(mount)
	var gun := Gun.new()
	gun.name = "BlasterGun"
	gun.mesh = _gun
	gun.layers = mi.layers
	gun.gi_mode = mi.gi_mode
	mount.add_child(gun)
	mi.add_to_group("blaster")


## Where the next shot leaves from: the muzzle of the blaster nearest `near`, or `near` if nobody there wears one.
static func muzzle(near: Vector3) -> Vector3:
	var best := near
	var gap := 1.6
	for n: Node in (Engine.get_main_loop() as SceneTree).get_nodes_in_group("blaster"):
		var mi := n as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		var sk := mi.get_parent() as Skeleton3D
		var at := sk.global_transform * (sk.get_bone_global_pose(sk.find_bone("forearm.L")) * MOUTH)
		if at.distance_to(near) < gap:
			gap = at.distance_to(near)
			best = at
	return best


## The blaster itself: away inside the arm until the skater fires, then out for a moment.
class Gun extends MeshInstance3D:
	var out := 0.0 ## 0 folded, 1 out
	var _hold := 0.0
	var _skater: Object

	func _ready() -> void:
		_place()

	func fire() -> void:
		_hold = HELD
		out = maxf(out, 0.7) # the shot leaves now: it is nearly out already
		_place()

	func _process(delta: float) -> void:
		if not is_instance_valid(_skater):
			var game := get_node_or_null("/root/G")
			var who: Variant = game.get("player") if game else null
			if who is Object and is_instance_valid(who) and (who as Object).has_signal("blasted"):
				_skater = who
				_skater.connect("blasted", fire)
		_hold = maxf(0.0, _hold - delta)
		var want := 1.0 if _hold > 0.0 else 0.0
		if out != want:
			out = move_toward(out, want, delta * (9.0 if want > out else 3.5))
			_place()

	func _place() -> void:
		visible = out > 0.02
		position = Vector3(FOLDED * (1.0 - out), 0.0, 0.0)


static func _build(sk: Skeleton3D) -> void:
	var made: Node3D = (load(MODEL) as PackedScene).instantiate()
	_skin = Skin.new()
	var by_mat := {} ## material name -> arrays being filled
	for n: Node in made.find_children("*", "MeshInstance3D", true, false):
		var part := n as MeshInstance3D
		if part.name == "b__gun": # rigid on the forearm, and it moves: not part of the skin
			_gun = ArrayMesh.new()
			for s in part.mesh.get_surface_count():
				var at := part.transform
				var arrays := part.mesh.surface_get_arrays(s)
				var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var nn: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
				for i in v.size():
					v[i] = at * v[i]
					nn[i] = at.basis.orthonormalized() * nn[i]
				arrays[Mesh.ARRAY_VERTEX] = v
				arrays[Mesh.ARRAY_NORMAL] = nn
				arrays[Mesh.ARRAY_TANGENT] = _along(at.basis.orthonormalized(), v.size())
				_gun.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				_gun.surface_set_material(s, _material(part.mesh.surface_get_material(s).resource_name))
			continue
		var bone := String(part.name).trim_prefix("b__")
		bone = bone.left(bone.length() - 2) + ".L"
		var rest := sk.get_bone_global_rest(sk.find_bone(bone))
		var bind := _skin.get_bind_count()
		_skin.add_named_bind(bone, rest.affine_inverse())
		var at := rest * part.transform
		var turn := at.basis.orthonormalized()
		for s in part.mesh.get_surface_count():
			var src := part.mesh.surface_get_arrays(s)
			var key: String = part.mesh.surface_get_material(s).resource_name
			if not by_mat.has(key):
				by_mat[key] = {"t": PackedFloat32Array(), "v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array()}
			var d: Dictionary = by_mat[key]
			var first: int = d.v.size()
			var points: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
			d.t.append_array(_along(turn, points.size()))
			var colors: PackedColorArray = src[Mesh.ARRAY_COLOR] if src[Mesh.ARRAY_COLOR] != null else PackedColorArray()
			for i in points.size():
				d.v.append(at * points[i])
				d.n.append(turn * (src[Mesh.ARRAY_NORMAL] as PackedVector3Array)[i])
				d.c.append(colors[i] if i < colors.size() else Color.WHITE)
				d.b.append_array(PackedInt32Array([bind, 0, 0, 0]))
				d.w.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
			for i: int in src[Mesh.ARRAY_INDEX]:
				d.i.append(first + i)
	made.free()
	_mesh = ArrayMesh.new()
	for key: String in by_mat:
		var d: Dictionary = by_mat[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = d.v
		arrays[Mesh.ARRAY_NORMAL] = d.n
		arrays[Mesh.ARRAY_TANGENT] = d.t
		arrays[Mesh.ARRAY_COLOR] = d.c
		arrays[Mesh.ARRAY_BONES] = d.b
		arrays[Mesh.ARRAY_WEIGHTS] = d.w
		arrays[Mesh.ARRAY_INDEX] = d.i
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_mesh.surface_set_material(_mesh.get_surface_count() - 1, _material(key))


## The way the bone runs, for every point of a part, where a tangent goes: chrome.gdshader lays its bands along it,
## and the skinning turns it with the arm.
static func _along(turn: Basis, count: int) -> PackedFloat32Array:
	var way := turn * Vector3.UP
	var out := PackedFloat32Array()
	out.resize(count * 4)
	for i in count:
		out[i * 4] = way.x
		out[i * 4 + 1] = way.y
		out[i * 4 + 2] = way.z
		out[i * 4 + 3] = 1.0
	return out


static func _material(key: String) -> Material:
	if key == "steel":
		var chrome := ShaderMaterial.new()
		chrome.resource_name = "blaster_steel"
		chrome.shader = load(CHROME)
		return chrome
	var m := StandardMaterial3D.new()
	m.resource_name = "blaster_" + key
	m.vertex_color_use_as_albedo = true
	if key == "glow":
		m.emission_enabled = true
		m.emission = Color(0.06, 0.6, 1.0)
		m.emission_energy_multiplier = 0.9 # brighter, the lens on the back of the hand is a white hole
		return m
	# metallic, roughness, the scratched map's share
	var how: Array = {"gunmetal": [0.7, 0.62], "rubber": [0.0, 1.0], "gold": [0.8, 0.5]}.get(key, [0.8, 0.6])
	m.metallic = how[0]
	m.roughness = how[1]
	m.roughness_texture = load(WEAR)
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.albedo_texture = load(WEAR) # grime sits where the scratches are
	m.albedo_color = {"rubber": Color.WHITE, "gunmetal": Color(0.5, 0.52, 0.58)}.get(key, Color(1.12, 1.12, 1.12)) # the joints are dark
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 8.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.rim_enabled = true # his outline at night: the neon catches the edges
	m.rim = 0.08
	m.rim_tint = 0.3
	return m
