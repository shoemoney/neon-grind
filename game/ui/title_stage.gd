extends Node3D
## Poster shot behind the title menus: the hero in front of the plaza statue, camera swaying slowly.

const HERO_AT := Vector3(0.0, 0.2, 14.0)
const SWAY := 0.3 ## radians either side of front-on
const DIST := 4.3

var _t := 0.0
var _key := OmniLight3D.new()
var _rim := OmniLight3D.new()
var _active := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for l: OmniLight3D in [_key, _rim]:
		l.omni_range = 9.0
		l.visible = false
		add_child(l)
	_key.light_color = Color(1.0, 0.93, 0.86)
	_key.light_energy = 2.2
	_rim.light_color = Color("19b5ff")
	_rim.light_energy = 6.0


func _rig() -> Node:
	var scene := get_parent().get_parent()
	return scene.get_node_or_null("CameraRig") if scene else null


## Places the hero and takes the camera. Does nothing without a hero and a camera rig.
func start() -> void:
	var rig := _rig()
	if _active or rig == null or not rig.has_method("cinematic") or not is_instance_valid(G.player) or not G.player.has_method("teleport"):
		return
	_active = true
	_t = 0.0
	G.player.call("teleport", HERO_AT, Vector3.BACK)
	_key.visible = true
	_rim.visible = true
	_process(0.0)


func stop() -> void:
	if not _active:
		return
	_active = false
	_key.visible = false
	_rim.visible = false
	if is_instance_valid(G.camera):
		G.camera.h_offset = 0.0


func _process(delta: float) -> void:
	if not _active or not is_instance_valid(G.player):
		return
	var rig := _rig()
	if rig == null:
		return
	_t += delta
	var hero := G.player.global_position
	var yaw := sin(_t * 0.13) * SWAY
	var at := hero + Vector3(sin(yaw) * DIST, 0.55, cos(yaw) * DIST)
	rig.call("cinematic", at, hero + Vector3(0, 1.55, 0), 1.0)
	if is_instance_valid(G.camera):
		# Shift the lens so the hero stands right of the wordmark.
		G.camera.h_offset = -1.35
	_key.global_position = hero + Vector3(-2.2, 2.6, 2.6)
	_rim.global_position = hero + Vector3(1.8, 2.4, -1.6)
