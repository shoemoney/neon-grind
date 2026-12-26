extends Node3D
## Poster shot behind the title menus: the hero from the knees up beside the plaza statue, his face the brightest thing on
## him, camera swaying slowly.

const Kit := preload("res://ui/ui_kit.gd")
const HERO_AT := Vector3(0.0, 0.2, 14.0)
const SWAY := 0.05 ## radians either side of TURN: any more and the boot goes behind his head or the statue behind the menu
const TURN := -0.07 ## the walk is round this side, so that boot and statue stand between him and the menu
const FOV := 50.0 ## a longer lens than the game's: a face from this near would be all nose
const DIST := 1.5 ## his head is a sixth of the picture's height, his knees at its edge
const RIM := 1.2 ## a blue line down one side; twice that drew a hard white bar beside his nose
const KEY := 0.72
const EYES := 2.4 ## his face lamp, this much up and hung under his brow: the sockets were two black holes
const EYES_AT := Vector2(0.0, -0.2)
const HIS := 0.4 ## how much of the lamps he carries in play stays: from this near they burn his forehead out
const LENS := -0.66 ## the lens is shifted so he stands right of the wordmark
## Beside a page of settings he stands further off and higher up: head and chest are free above the plate that explains.
const ASIDE_DIST := 2.2
const ASIDE_PX := 634.0 ## to the right of the middle, between the rows and the edge

const GAME_FOV := 62.0

var _t := 0.0
var _key := OmniLight3D.new()
var _rim := OmniLight3D.new()
var _active := false
var _far := 0.0 ## the camera arrives from a little further back
var _chose: Array = [] ## page and row of the menu a moment ago
var _spot := Vector4(LENS, DIST, 1.09, 1.24) ## where the lens is: aside, distance, its height and the height it looks at


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 60 # after the camera rig, which would pull the lens back to the game's
	for l: OmniLight3D in [_key, _rim]:
		l.omni_range = 9.0
		l.visible = false
		add_child(l)
	_key.light_color = Color(1.0, 0.86, 0.74)
	_key.light_energy = KEY
	_key.light_specular = 0.0 # more stands as a lamp on his pupils; the light in his eyes is player/eyes.gdshaderinc's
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
	if _active: # a film ends on this very stage and main has just sent the rig elsewhere: take it back in the same frame
		_process(0.0)
		return
	if rig == null or not rig.has_method("cinematic") or not is_instance_valid(G.player) or not G.player.has_method("teleport"):
		return
	_active = true
	_t = 0.0
	_far = 0.55 * Kit.motion
	_spot = _spot_for("title")
	G.player.call("teleport", _level_spot(), Vector3.BACK)
	_key.visible = true
	_rim.visible = true
	_show_markers(false)
	_dim(HIS, EYES, EYES_AT)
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


func _dim(k: float, eyes: float = 1.0, at: Vector2 = Vector2(0.35, 0.10)) -> void:
	var lamps := G.player.get_node_or_null("HeroLight") if is_instance_valid(G.player) else null
	if lamps == null:
		lamps = get_tree().root.find_child("HeroLight", true, false)
	if lamps:
		lamps.call("set_share", k)
		lamps.call("set_face", eyes, at)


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
	_dim(1.0)
	_pose(false)
	if is_instance_valid(G.camera):
		G.camera.h_offset = 0.0
		G.camera.fov = GAME_FOV


## No page may lie over his face or the logo on his chest. How to play fills the screen: he stands beside it where the
## screen is wide enough, else out of the picture.
func _spot_for(page: String) -> Vector4:
	if not page in ["settings", "setup", "binds", "howto"]:
		return Vector4(LENS, DIST, 1.09, 1.24)
	var view: Control = get_parent().get("view")
	var px := ASIDE_PX
	if page == "howto":
		var free := Vector2(view.page_end("howto"), view.size.x)
		px = (free.x + free.y) * 0.5 - view.size.x * 0.5 + 50.0 if free.y - free.x > 480.0 else view.size.x * 0.5 + 560.0
	return Vector4(-px / maxf(1.0, view.size.y) * 2.0 * tan(deg_to_rad(FOV * 0.5)) * ASIDE_DIST, ASIDE_DIST, 1.0, 0.9)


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
	_spot = _spot.lerp(_spot_for(page), 1.0 - exp(-13.0 * delta) if Kit.motion > 0.0 else 1.0)
	var yaw := TURN + sin(_t * 0.2) * SWAY
	var dist := _spot.y + _far + 0.04 * sin(_t * 0.31)
	var at := hero + Vector3(sin(yaw) * dist, _spot.z + 0.02 * sin(_t * 0.73), cos(yaw) * dist)
	rig.call("cinematic", at, hero + Vector3(0, _spot.w, 0), 1.0)
	if is_instance_valid(G.camera):
		if delta == 0.0: # the rig follows a frame later: until then there would be one picture of him far away
			G.camera.look_at_from_position(at, hero + Vector3(0, _spot.w, 0))
		G.camera.fov = FOV
		G.camera.h_offset = _spot.x
		var visual := get_parent().get_parent().get_node_or_null("RiderVisual")
		if visual and "lens" in visual:
			# h_offset really moves the lens, and global_position does not show it
			visual.set("lens", G.camera.get_camera_transform().origin)
			var face: Face = visual.get("hero").get("face") if visual.get("hero") else null
			if face:
				face.feel("sure")
				face.present(G.camera.get_camera_transform().origin)
				# the player moves down the menu or turns a page: he looks over to see what was picked
				var chose := [page, get_parent().get("sel")]
				if chose != _chose:
					if not _chose.is_empty() and _t > 1.0:
						face.glance("menu", 0.9)
					_chose = chose
	_key.global_position = hero + Vector3(-1.5, 1.8, 1.5) # from the side of the neon, low enough to get in under his brow
	_rim.light_energy = RIM * (1.0 + 0.1 * sin(_t * 1.7) * Kit.flash) # the city behind him flickers a little
	_rim.global_position = hero + Vector3(1.5, 2.3, -2.9)
