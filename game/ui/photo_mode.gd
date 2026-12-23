extends Node
## Free orbit camera around the hero while the game is paused. Saves PNGs to user://photos.

const Kit := preload("res://ui/ui_kit.gd")
const DIR := "user://photos"

var camera := Camera3D.new()
var yaw := 0.0
var pitch := 0.15
var dist := 4.5
var last_file := ""
var saved_t := 0.0

var _before: Camera3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)


func active() -> bool:
	return _before != null


func enter() -> void:
	_before = get_viewport().get_camera_3d()
	if _before == null:
		return
	camera.global_transform = _before.global_transform
	camera.fov = _before.fov
	camera.far = _before.far
	var rel := camera.global_position - _focus()
	dist = clampf(rel.length(), 2.0, 14.0)
	yaw = atan2(rel.x, rel.z)
	pitch = clampf(asin(rel.y / maxf(0.1, rel.length())), -0.1, 1.3)
	saved_t = 0.0
	_place()
	camera.make_current()


func exit() -> void:
	if is_instance_valid(_before):
		_before.make_current()
	_before = null


func _focus() -> Vector3:
	return (G.player.global_position if is_instance_valid(G.player) else Vector3.ZERO) + Vector3.UP * 1.0


func orbit(dyaw: float, dpitch: float, dzoom: float = 0.0) -> void:
	yaw = wrapf(yaw + dyaw, -PI, PI)
	pitch = clampf(pitch + dpitch, -0.1, 1.3)
	dist = clampf(dist + dzoom, 1.6, 16.0)
	_place()


func _place() -> void:
	var focus := _focus()
	var at := focus + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	at.y = maxf(at.y, focus.y - 0.8)
	camera.look_at_from_position(at, focus, Vector3.UP)


func _process(delta: float) -> void:
	if not active():
		return
	var dt := minf(delta, 0.05)
	saved_t = maxf(0.0, saved_t - dt)
	var turn := Input.get_axis("cam_left", "cam_right") + Input.get_axis("left", "right")
	var tilt := Input.get_axis("cam_down", "cam_up") + Input.get_axis("back", "fwd")
	var zoom := 0.0
	if Input.is_physical_key_pressed(KEY_Q) or Kit.pad_axis(JOY_AXIS_TRIGGER_LEFT) > 0.3:
		zoom += 1.0
	if Input.is_physical_key_pressed(KEY_E) or Kit.pad_axis(JOY_AXIS_TRIGGER_RIGHT) > 0.3:
		zoom -= 1.0
	if turn != 0.0 or tilt != 0.0 or zoom != 0.0:
		orbit(turn * dt * 1.8, tilt * dt * 1.2, zoom * dt * 6.0)


## Writes the current frame; the caller hides its hints first.
func save_frame() -> String:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null:
		return ""
	DirAccess.make_dir_recursive_absolute(DIR)
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")
	last_file = "%s/neon_%s_%03d.png" % [DIR, stamp, Time.get_ticks_msec() % 1000]
	if img.save_png(last_file) != OK:
		return ""
	saved_t = 2.5
	return last_file
