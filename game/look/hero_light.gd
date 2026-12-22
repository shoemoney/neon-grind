extends Node3D
## Rim and key lights that orbit the hero to stay opposite and beside the camera.

var _rim: OmniLight3D
var _key: OmniLight3D

func _ready() -> void:
	top_level = true
	_rim = _make(Color("19b5ff"), 2.6, 3.6)
	_key = _make(Color(0.85, 0.88, 1.0), 0.55, 4.0)

func _make(color: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.light_volumetric_fog_energy = 0.0
	l.light_specular = 0.35
	add_child(l)
	return l

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var target := get_parent() as Node3D
	if cam == null or target == null:
		return
	var base := target.get_global_transform_interpolated().origin
	var to_cam := cam.global_position - base
	to_cam.y = 0.0
	to_cam = to_cam.normalized()
	var side := to_cam.cross(Vector3.UP)
	_rim.global_position = base - to_cam * 1.2 + side * 0.7 + Vector3(0.0, 2.1, 0.0)
	_key.global_position = base + to_cam * 1.9 - side * 1.1 + Vector3(0.0, 2.3, 0.0)
