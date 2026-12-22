extends Node3D
## Overclock's time slices: every tenth of a second the rider's pose is left hanging in the air as an
## outline and fades. The slices share his meshes and copy his bones, so the GPU does the skinning.

const COUNT := 3
const EVERY := 0.11 ## real seconds between slices
const LIFE := 0.38
const DRIFT := 0.95 ## metres a slice slides aside while it fades: straight ahead they would hide behind him
const HERO_LAYER := 1 << 10
const RIGID := 12 ## board, wheels and worn parts drawn per slice

var _slices: Array[Dictionary] = []
var _next := 0
var _wait := 0.0
var _built_for: Skeleton3D
var _bones := 0
var _last := Vector3.INF
var _warm := false

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func warm(_at: Vector3) -> void:
	_warm = true

func cool() -> void:
	_warm = false
	for s in _slices:
		s.life = 0.0
		(s.root as Node3D).visible = false

## The rider's own skeleton, found through the light that already follows him.
func _source() -> Node3D:
	var scene := get_tree().current_scene
	var v: Variant = scene.get("visual") if scene else null
	return v as Node3D if v is Node3D and is_instance_valid(v) else null

func build(skeleton: Skeleton3D) -> void:
	for s in _slices:
		(s.root as Node).queue_free()
	_slices.clear()
	_built_for = skeleton
	_bones = skeleton.get_bone_count()
	for i in COUNT:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://look/shaders/ghost.gdshader")
		var root := Node3D.new()
		root.visible = false
		add_child(root)
		var bones := Skeleton3D.new()
		root.add_child(bones)
		for b in _bones:
			bones.add_bone(skeleton.get_bone_name(b))
		for b in _bones:
			bones.set_bone_parent(b, skeleton.get_bone_parent(b))
			bones.set_bone_rest(b, skeleton.get_bone_rest(b))
		for c in skeleton.get_children():
			var mi := c as MeshInstance3D
			if mi and mi.skin:
				var copy := _mesh(mat)
				copy.mesh = mi.mesh
				copy.skin = mi.skin
				copy.transform = mi.transform
				bones.add_child(copy)
				copy.skeleton = NodePath("..")
		var rigid: Array[MeshInstance3D] = []
		for k in RIGID:
			var part := _mesh(mat)
			root.add_child(part)
			rigid.append(part)
		_slices.append({"root": root, "bones": bones, "rigid": rigid, "mat": mat, "life": 0.0, "aside": Vector3.ZERO})

func _mesh(mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.layers = HERO_LAYER
	return mi

## Freeze the rider as he stands.
func snap(source: Node3D, skeleton: Skeleton3D) -> void:
	if skeleton != _built_for or skeleton.get_bone_count() != _bones:
		build(skeleton)
	var s := _slices[_next]
	_next = (_next + 1) % COUNT
	(s.root as Node3D).position = Vector3.ZERO
	var bones: Skeleton3D = s.bones
	bones.global_transform = skeleton.global_transform
	for b in _bones:
		bones.set_bone_pose(b, skeleton.get_bone_pose(b))
	var i := 0
	var rigid: Array[MeshInstance3D] = s.rigid
	for n: Node in source.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if i >= RIGID or mi.skin or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		rigid[i].mesh = mi.mesh
		rigid[i].global_transform = mi.global_transform
		rigid[i].visible = true
		i += 1
	while i < RIGID:
		rigid[i].visible = false
		i += 1
	var cam := get_viewport().get_camera_3d()
	var out := cam.global_basis.x if cam else Vector3.RIGHT
	s.aside = Vector3(out.x, 0.0, out.z).normalized() * (1.0 if _next % 2 == 0 else -1.0)
	s.life = 1.0
	(s.root as Node3D).visible = true

func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	var hero := Vector4.ZERO
	var cam := get_viewport().get_camera_3d()
	if player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree() and cam:
		var body := player as Node3D
		var at := cam.global_transform.affine_inverse() * (body.get_global_transform_interpolated().origin + Vector3(0.0, 0.95, 0.0))
		if at.z < -0.5:
			hero = Vector4(at.x, at.y, at.z, 0.8)
		_wait -= real
		if (_warm or body.get("overclock") == true) and _wait <= 0.0 and not get_tree().paused:
			var source := _source()
			var human: Variant = source.get("hero") if source else null
			var skeleton: Variant = human.get("skeleton") if human is Object and is_instance_valid(human) else null
			var here := body.global_position
			# standing still would pile slices on one spot
			if skeleton is Skeleton3D and is_instance_valid(skeleton) and (_warm or here.distance_to(_last) > 0.18):
				_wait = lerpf(EVERY, LIFE / 2.0 + 0.02, Look.fight) # spaced so that a fight never shows more than two
				_last = here
				snap(source, skeleton)
	for s in _slices:
		if float(s.life) <= 0.0:
			continue
		if not get_tree().paused:
			s.life = maxf(0.0, float(s.life) - real / LIFE)
		var root := s.root as Node3D
		root.position = (s.aside as Vector3) * DRIFT * sqrt(1.0 - float(s.life))
		# whole or not at all: near the lens a slice would be a tangle of lines across the frame
		var near := 1.0
		if cam:
			near = smoothstep(1.9, 2.7, (s.bones as Node3D).global_position.distance_to(cam.global_position))
		root.visible = float(s.life) * near > 0.01
		var mat: ShaderMaterial = s.mat
		mat.set_shader_parameter("life", float(s.life) * near * lerpf(1.0, 0.5, Look.fight))
		mat.set_shader_parameter("hero", hero)
