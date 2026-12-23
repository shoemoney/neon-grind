extends Node3D
## Poster shot behind the title menus: the hero in front of the plaza statue, camera swaying slowly.

const Kit := preload("res://ui/ui_kit.gd")
const HERO_AT := Vector3(0.0, 0.2, 14.0)
const SWAY := 0.3 ## radians either side of front-on
const DIST := 2.85
const RIM := 1.2 ## a blue line down one side; twice that drew a hard white bar beside his nose
const LENS := -0.85 ## the lens is shifted so he stands right of the wordmark
const LENS_ASIDE := -1.3 ## further out while a page of settings covers the middle

var _t := 0.0
var _key := OmniLight3D.new()
var _rim := OmniLight3D.new()
var _active := false
var _far := 0.0 ## the camera arrives from a little further back
var _aside := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for l: OmniLight3D in [_key, _rim]:
		l.omni_range = 9.0
		l.visible = false
		add_child(l)
	_key.light_color = Color(1.0, 0.94, 0.88)
	_key.light_energy = 1.05
	_key.light_specular = 0.25
	_key.light_size = 0.5
	_rim.light_color = Color("19b5ff")
	_rim.light_energy = RIM
	_rim.light_specular = 0.12 # any more burns a white star into a bald head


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
	_far = 0.55 * Kit.motion
	_aside = 0.0
	G.player.call("teleport", _level_spot(), Vector3.BACK)
	_key.visible = true
	_rim.visible = true
	_show_markers(false)
	_pose(true)
	_process(0.0)


## The nearest level ground to HERO_AT with room for him and the board. The plaza gets rebuilt now and
## then, and on a slope he would stand crooked and roll off.
func _level_spot() -> Vector3:
	var space := get_world_3d().direct_space_state
	for ring in 12:
		for turn in (1 if ring == 0 else 8):
			var at := HERO_AT + Vector3(0, 0, float(ring)).rotated(Vector3.UP, TAU * turn / 8.0)
			var heights: Array[float] = []
			for off: Vector3 in [Vector3.ZERO, Vector3(0.8, 0, 0), Vector3(-0.8, 0, 0), Vector3(0, 0, 0.8), Vector3(0, 0, -0.8), Vector3(0, 0, 2.6)]:
				var from := at + off + Vector3.UP * 4.0
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 6.0, 1))
				if hit.is_empty() or (hit.normal as Vector3).y < 0.995:
					break
				heights.append((hit.position as Vector3).y)
			if heights.size() == 6 and heights.max() - heights.min() < 0.03:
				return Vector3(at.x, heights[0] + 0.05, at.z)
	return HERO_AT


## The hero stands for the camera instead of idling side on to it.
func _pose(on: bool) -> void:
	var scene := get_parent().get_parent()
	var visual := scene.get_node_or_null("RiderVisual") if scene else null
	if visual and "presenting" in visual:
		visual.set("presenting", on)


## Pickups and job tokens float right in front of this camera.
func _show_markers(on: bool) -> void:
	var m := get_tree().get_first_node_in_group("missions") as Node3D
	if m:
		m.visible = on


func stop() -> void:
	if not _active:
		return
	_active = false
	_key.visible = false
	_rim.visible = false
	_show_markers(true)
	_pose(false)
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
	# A hand on the camera: a slow walk round him, a breath up and down, and a step in when the page opens.
	_far *= exp(-1.6 * delta)
	var page := str(get_parent().get("page"))
	_aside = lerpf(_aside, 0.0 if page in ["title", "title_press", ""] else 1.0, 1.0 - exp(-13.0 * delta)) if Kit.motion > 0.0 else 0.0
	var yaw := sin(_t * 0.2) * SWAY
	var dist := DIST + _far + 0.06 * sin(_t * 0.31) + 0.3 * _aside
	var at := hero + Vector3(sin(yaw) * dist, 0.95 + 0.025 * sin(_t * 0.73), cos(yaw) * dist)
	rig.call("cinematic", at, hero + Vector3(0, 1.12, 0), 1.0)
	if is_instance_valid(G.camera):
		G.camera.h_offset = lerpf(LENS, LENS_ASIDE, _aside)
		var visual := get_parent().get_parent().get_node_or_null("RiderVisual")
		if visual and "lens" in visual:
			# h_offset really moves the lens, and global_position does not show it
			visual.set("lens", G.camera.get_camera_transform().origin)
	_key.global_position = hero + Vector3(-1.2, 1.85, 3.0) # low enough to get in under his brow
	_rim.light_energy = RIM * (1.0 + 0.1 * sin(_t * 1.7) * Kit.flash) # the city behind him flickers a little
	_rim.global_position = hero + Vector3(1.5, 2.3, -2.9)
