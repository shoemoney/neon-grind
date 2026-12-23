extends Node3D
## Light for film scenes. Look.cine() picks one of these, Look.cine_end() hands the picture back to the game.
## The lamps stand around one subject and turn with the camera, so a cut never leaves somebody unlit.

const LAYER := 1 << 13 ## carried by the subject's meshes while it is lit

## air: anything from Look.MOODS, laid over "title". The rest is the lamps:
## key/rim/fill: [colour, energy]; key_at: degrees off the camera's side and up; people: how much of the
## everyday character light stays; district: how far the place under the camera tints it; rain 0..1.
const MOODS: Dictionary = {
	"skyline": { # wide and cold: the city is the picture
		"air": {"exposure": 1.2, "ambient": 0.6, "amb_c": Color(0.34, 0.4, 0.56), "glow": 0.75, "contrast": 1.12, "moon": Color(0.6, 0.72, 1.0), "moon_e": 0.9, "rim_e": 0.3, "fog_d": 0.0066, "haze": 0.02, "vignette": 0.5},
		"key": [Color(0.7, 0.82, 1.0), 1.2], "key_at": Vector2(60, 35), "rim": [Color(0.4, 0.75, 1.0), 2.4], "fill": [Color(0.5, 0.55, 0.8), 0.15], "people": 0.5, "district": 0.5, "rain": 1.0},
	"street": { # neon on wet ground, faces lit by signs
		"air": {"exposure": 1.18, "ambient": 0.7, "amb_c": Color(0.42, 0.34, 0.5), "glow": 0.7, "contrast": 1.1, "moon_e": 0.4, "haze": 0.024, "vignette": 0.55},
		"key": [Color(1.0, 0.62, 0.72), 2.0], "key_at": Vector2(55, 30), "rim": [Color(0.25, 0.75, 1.0), 3.2], "fill": [Color(0.4, 0.5, 1.0), 0.3], "people": 0.45, "district": 1.0, "rain": 0.7},
	"villain": { # Voss: gold from the side and above, crimson from behind, the rest of him in the dark
		"air": {"bloom_at": 1.6, "exposure": 1.12, "ambient": 0.42, "amb_c": Color(0.44, 0.3, 0.36), "glow": 0.45, "saturation": 1.05, "contrast": 1.14, "moon": Color(1.0, 0.45, 0.4), "moon_e": 0.35, "rim": Color(1.0, 0.5, 0.25), "rim_e": 0.3,
			"zenith": Color(0.02, 0.008, 0.022), "horizon": Color(0.09, 0.04, 0.08), "glow_a": Color(0.75, 0.05, 0.1), "glow_b": Color(0.6, 0.38, 0.06), "fog": Color(0.12, 0.05, 0.08), "haze": 0.02, "haze_c": Color(0.7, 0.5, 0.5), "haze_e": Color(0.05, 0.012, 0.016), "vignette": 0.75},
		"key": [Color(1.0, 0.8, 0.52), 2.9], "key_at": Vector2(72, 42), "rim": [Color(1.0, 0.16, 0.12), 4.0], "fill": [Color(0.5, 0.3, 0.5), 0.12], "people": 0.12, "district": 0.0, "rain": 0.3},
	"hideout": { # tungsten indoors, blue night outside the door
		"air": {"exposure": 1.15, "ambient": 0.55, "amb_c": Color(0.5, 0.42, 0.36), "glow": 0.5, "saturation": 1.06, "contrast": 1.08, "moon_e": 0.3, "haze": 0.012, "vignette": 0.6},
		"key": [Color(1.0, 0.74, 0.46), 2.4], "key_at": Vector2(48, 38), "rim": [Color(0.4, 0.68, 1.0), 2.2], "fill": [Color(0.9, 0.6, 0.45), 0.3], "people": 0.35, "district": 0.2, "rain": 0.5},
	"silhouette": { # a shape in the mist: light only from behind
		"air": {"bloom_at": 1.2, "exposure": 1.05, "ambient": 0.3, "amb_c": Color(0.3, 0.36, 0.5), "glow": 0.9, "contrast": 1.14, "moon_e": 0.25, "fog_d": 0.0085, "haze": 0.05, "haze_c": Color(0.6, 0.7, 0.9), "haze_e": Color(0.03, 0.05, 0.08), "vignette": 0.7},
		"key": [Color(0.7, 0.8, 1.0), 0.0], "key_at": Vector2(80, 30), "rim": [Color(0.55, 0.82, 1.0), 6.0], "fill": [Color(0.5, 0.6, 1.0), 0.05], "people": 0.0, "district": 0.3, "rain": 1.0},
	"hero": { # him against the city, clean key, hard blue edge
		"air": {"exposure": 1.16, "ambient": 0.55, "amb_c": Color(0.36, 0.38, 0.5), "glow": 0.65, "contrast": 1.12, "moon_e": 0.5, "haze": 0.018, "vignette": 0.6},
		"key": [Color(1.0, 0.95, 0.9), 2.7], "key_at": Vector2(46, 34), "rim": [Color(0.22, 0.72, 1.0), 4.5], "fill": [Color(0.55, 0.55, 0.9), 0.22], "people": 0.15, "district": 0.5, "rain": 0.7},
}

var _key: SpotLight3D
var _rim: SpotLight3D
var _fill: OmniLight3D
var _subject: Node3D
var _follow := false
var _spot: Variant ## a point in the world instead of a node
var _lit: Array[WeakRef] = []
var _want: Array[float] = [0.0, 0.0, 0.0]
var _side := -1.0
var _at := Vector2(50, 35)
var _rate := 0.0 ## share of the way per second; 0 = at once

func _ready() -> void:
	process_priority = 100 # after whoever moves the camera
	_key = _spot_lamp(26.0, true)
	_rim = _spot_lamp(34.0, false)
	_fill = OmniLight3D.new()
	_fill.omni_range = 6.0
	_fill.light_cull_mask = LAYER
	_fill.light_specular = 0.05
	_fill.light_volumetric_fog_energy = 0.0
	add_child(_fill)
	dark()

func _spot_lamp(angle: float, shadow: bool) -> SpotLight3D:
	var l := SpotLight3D.new()
	l.spot_range = 9.0
	l.spot_angle = angle
	l.spot_angle_attenuation = 0.5
	l.spot_attenuation = 0.4
	l.light_size = 0.18
	l.light_specular = 0.4
	l.light_cull_mask = LAYER
	l.light_volumetric_fog_energy = 0.0
	l.shadow_enabled = shadow
	l.shadow_caster_mask = LAYER
	l.shadow_bias = 0.03
	l.shadow_normal_bias = 0.6
	l.shadow_blur = 1.6
	add_child(l)
	return l

## `who`: a Node3D, a Vector3 (chest height) or null for no lamps at all.
func light(rig: Dictionary, who: Variant, side: float, seconds: float) -> void:
	_subject = who as Node3D if who is Node3D else null
	_spot = who if who is Vector3 else null
	_unmark()
	_follow = _subject != null
	if _follow:
		_mark(_subject)
	_side = signf(side) if side != 0.0 else -1.0
	_at = rig.key_at
	_key.light_color = rig.key[0]
	_rim.light_color = rig.rim[0]
	_fill.light_color = rig.fill[0]
	var on := 1.0 if who != null else 0.0
	_want = [float(rig.key[1]) * on, float(rig.rim[1]) * on, float(rig.fill[1]) * on]
	_rate = 1.0 / seconds if seconds > 0.01 else 0.0
	set_process(true)
	_process(0.0)

func dark() -> void:
	_unmark()
	_subject = null
	_follow = false
	_spot = null
	for l: Light3D in [_key, _rim, _fill]:
		l.light_energy = 0.0
		l.visible = false
	set_process(false)

func _mark(node: Node) -> void:
	var mesh := node as GeometryInstance3D
	if mesh and mesh.layers & LAYER == 0:
		Look.set_layers(mesh, mesh.layers | LAYER)
		_lit.append(weakref(mesh))
	for c in node.get_children():
		_mark(c)

func _unmark() -> void:
	for w in _lit:
		var mesh := w.get_ref() as GeometryInstance3D
		if mesh:
			Look.set_layers(mesh, mesh.layers & ~LAYER)
	_lit.clear()

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if _follow and not is_instance_valid(_subject): # gone in the middle of the shot
		_follow = false
		_subject = null
		_want = [0.0, 0.0, 0.0]
	if cam == null:
		return
	if _follow and _subject.is_inside_tree():
		var body: Transform3D = _subject.get_global_transform_interpolated()
		_spot = body.origin + Vector3.UP * 1.15 * body.basis.get_scale().y
	var lamps: Array[Light3D] = [_key, _rim, _fill]
	for i in 3:
		lamps[i].light_energy = _want[i] if _rate <= 0.0 else move_toward(lamps[i].light_energy, _want[i], delta / maxf(Engine.time_scale, 0.01) * _rate * 5.0)
		lamps[i].visible = lamps[i].light_energy > 0.001
	if not (_spot is Vector3):
		return
	var at: Vector3 = _spot
	var back := cam.global_position - at
	back.y = 0.0
	back = back.normalized() if back.length() > 0.05 else cam.global_basis.z
	var key_dir := back.rotated(Vector3.UP, deg_to_rad(_at.x) * _side)
	_key.look_at_from_position(at + key_dir * 3.4 * cos(deg_to_rad(_at.y)) + Vector3.UP * 3.4 * sin(deg_to_rad(_at.y)), at, Vector3.UP)
	var rim_dir := back.rotated(Vector3.UP, deg_to_rad(150.0) * -_side)
	_rim.look_at_from_position(at + rim_dir * 2.8 + Vector3.UP * 1.9, at, Vector3.UP)
	_fill.global_position = at + back.rotated(Vector3.UP, deg_to_rad(40.0) * -_side) * 2.4 + Vector3.DOWN * 0.3
