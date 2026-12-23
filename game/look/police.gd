extends Node3D
## Red and blue searchlights circling above the action while Nova is on your tail.

var strength := 0.0
var _lights: Array[SpotLight3D] = []
var _t := 0.0
var _warm := false
var strobe := true ## false: a steady beam instead of a pulsing one

func _ready() -> void:
	for color: Color in [Color(1.0, 0.07, 0.08), Color(0.08, 0.25, 1.0)]:
		var l := SpotLight3D.new()
		l.light_color = color
		l.spot_range = 40.0
		l.spot_angle = 16.0
		l.spot_angle_attenuation = 0.6
		l.spot_attenuation = 0.5
		l.light_volumetric_fog_energy = 0.6
		l.visible = false
		add_child(l)
		_lights.append(l)

func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var on := (strength > 0.01 or _warm) and cam != null
	for l in _lights:
		l.visible = on
	if not on:
		return
	_t += delta
	var ahead := -cam.global_basis.z
	ahead.y = 0.0
	var focus := cam.global_position + ahead.normalized() * 11.0
	focus.y = maxf(0.0, cam.global_position.y - 2.5)
	for i in 2:
		var phase := _t * (1.5 if i == 0 else -1.9) + PI * i
		var from := focus + Vector3(cos(phase * 0.5) * 11.0, 12.0, sin(phase * 0.5) * 11.0)
		var to := focus + Vector3(cos(phase) * 8.0, 0.0, sin(phase * 1.3) * 8.0)
		_lights[i].look_at_from_position(from, to, Vector3.UP)
		_lights[i].light_energy = strength * (3.0 + 3.5 * (maxf(0.0, sin(_t * 5.0 + PI * i)) if strobe else 0.3))

## Lit for a moment while loading, so the first chase does not compile anything.
func warm(_at: Vector3) -> void:
	_warm = true

func cool() -> void:
	_warm = false
