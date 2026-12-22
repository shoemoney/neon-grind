extends Node3D
## Lamp light where it is seen: a few spot lights that move to the street lamps nearest the rider, and a
## neutral light only tree crowns receive, because green leaves under pink neon come out black.

const LEAF_LAYER := 1 << 12
const REACH := 26.0 ## a lamp further from the rider than this is off, so a light can move unseen

var lamps: Array[OmniLight3D] = []
var spots: Array[SpotLight3D] = []
var _at: Array[OmniLight3D] = [] ## the lamp each spot sits on, or null
var _count := 4
var _wait := 0.0

func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for i in 4:
		var l := SpotLight3D.new()
		l.rotation_degrees.x = -90.0
		l.spot_range = 9.0
		l.spot_angle = 40.0
		l.spot_angle_attenuation = 0.8
		l.spot_attenuation = 0.7
		l.light_specular = 0.35
		l.light_volumetric_fog_energy = 0.8
		l.visible = false
		add_child(l)
		spots.append(l)
		_at.append(null)
	var sky := DirectionalLight3D.new()
	sky.name = "Crowns"
	sky.rotation_degrees = Vector3(-62.0, 24.0, 0.0)
	sky.light_color = Color(0.92, 1.0, 0.86)
	sky.light_energy = 1.5
	sky.light_specular = 0.15
	sky.light_volumetric_fog_energy = 0.0
	sky.light_cull_mask = LEAF_LAYER
	sky.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sky)

## Street lamps are the city's high, wide omni lights; crowns are whatever wears the leaf card.
func adopt(city: Node) -> void:
	lamps.clear()
	for n: Node in city.find_children("*", "OmniLight3D", true, false):
		var l := n as OmniLight3D
		if l.omni_range >= 12.0 and not l.is_in_group("look_spill"):
			lamps.append(l)
	for n: Node in city.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var m := g.material_override as ShaderMaterial
		if m == null and g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
			var mesh := (g as MultiMeshInstance3D).multimesh.mesh
			m = (mesh.surface_get_material(0) if mesh.get_surface_count() > 0 else null) as ShaderMaterial
		if m and m.get_shader_parameter("card") != null:
			Look.set_layers(g, g.layers | LEAF_LAYER)

func apply_quality(q: int) -> void:
	_count = [0, 2, 4][q]
	# one real shadow, under the lamp he is closest to
	for i in spots.size():
		spots[i].shadow_enabled = q == 2 and i == 0

func _process(delta: float) -> void:
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	if not (player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree()):
		return
	var eye := (player as Node3D).global_position
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.2
		_assign(eye)
	for i in spots.size():
		var lamp: Variant = _at[i]
		var near := 0.0
		if is_instance_valid(lamp):
			near = smoothstep(REACH, 14.0, (lamp as Node3D).global_position.distance_to(eye))
		spots[i].visible = near > 0.01
		spots[i].light_energy = 5.0 * near

func _assign(eye: Vector3) -> void:
	var near: Array[OmniLight3D] = []
	for l in lamps:
		if is_instance_valid(l) and l.is_visible_in_tree() and l.global_position.distance_to(eye) < REACH:
			near.append(l)
	near.sort_custom(func(a: OmniLight3D, b: OmniLight3D) -> bool: return a.global_position.distance_squared_to(eye) < b.global_position.distance_squared_to(eye))
	near.resize(mini(near.size(), _count))
	for i in spots.size():
		if is_instance_valid(_at[i]) and near.has(_at[i]):
			near.erase(_at[i]) # already lit: leave it alone
		else:
			_at[i] = null
	for i in spots.size():
		if _at[i] == null and not near.is_empty():
			_at[i] = near.pop_front()
			spots[i].global_position = _at[i].global_position + Vector3(0.0, 0.2, 0.0)
			spots[i].light_color = _at[i].light_color.lerp(Color(1.0, 0.74, 0.46), 0.5) # practicals burn warm
