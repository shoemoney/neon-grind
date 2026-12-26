extends SceneTree
## His face where it is big: the real title screen and the shop, at a fixed frame, so two builds can be laid side by side.
##   OUTDIR=/abs/folder godot --path . --fixed-fps 60 --resolution 1920x1080 --script res://tests/shot_face_title.gd
## Writes title.png, title_face.png, shop.png, shop_face.png and face.txt (mean skin colour of cheek and forehead).
## FILM=10 (with --write-movie) holds the title page that many seconds instead. ZOOM=1 adds a near view of the head.

var menus: Node
var dir := ""


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _hero() -> Humanoid:
	var visual := current_scene.get_node_or_null("RiderVisual")
	return visual.get("hero") as Humanoid if visual else null


func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	root.get_node("G").set("save_enabled", false)
	seed(2089)
	menus = current_scene.get("menus")
	await frames(60)
	menus.activate()
	if OS.has_environment("FILM"):
		await frames(90)
		print("FILM cut=%f" % (Engine.get_process_frames() / 60.0))
		await frames(int(float(OS.get_environment("FILM")) * 60.0))
		print("FILM done")
		quit()
		return
	dir = OS.get_environment("OUTDIR")
	DirAccess.make_dir_recursive_absolute(dir)
	await frames(240)
	await _shot("title")
	if OS.has_environment("ZOOM"):
		await _near()
	menus._push("shop")
	menus.set_tab(0)
	await frames(150)
	await _shot("shop")
	quit()


## A still of a living face must not be a still of a blink: wait for open eyes that are on the lens.
func _open_eyes(h: Humanoid) -> void:
	var calm := 0
	for i in 900:
		var f: Face = h.face if h else null
		if f == null:
			return
		var away: Variant = f.get("_away_left") # builds from before he glanced about have no such thing
		var open := float(f.get("_blink_t")) < 0.0 and float(f.get("_lids")) < 0.08 and (away == null or float(away) <= -0.4)
		calm = calm + 1 if open else 0
		if calm > 12:
			print("SHOT waited %d frames for open eyes" % i)
			return
		await process_frame


## The whole picture, and the head out of it, four times the size.
func _shot(name: String) -> void:
	await _open_eyes(menus.get("view").get("hero").get("_hero") if name == "shop" else _hero())
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_png("%s/%s.png" % [dir, name])
	var at := _head_on_screen(name)
	if at.size.x > 0:
		var cut := img.get_region(at)
		cut.resize(cut.get_width() * 640 / cut.get_height(), 640, Image.INTERPOLATE_LANCZOS)
		cut.save_png("%s/%s_face.png" % [dir, name])
	print("SHOT %s head=%s" % [name, at])


func _head_on_screen(name: String) -> Rect2i:
	var h: Humanoid = _hero()
	var cam: Camera3D = root.get_camera_3d()
	var to_screen := root.get_final_transform() # unprojected places are in the stretched page's own units
	if name == "shop":
		var stage: Control = menus.get("view").get("hero")
		h = stage.get("_hero")
		var vp: SubViewport = stage.get("_vp")
		cam = vp.get_camera_3d()
		to_screen = root.get_final_transform() * stage.get_global_transform_with_canvas() * Transform2D(0.0, stage.size / Vector2(vp.size), 0.0, Vector2.ZERO)
	if h == null or cam == null:
		return Rect2i()
	var sk := h.skeleton
	var i := sk.find_bone("head")
	var pose := sk.global_transform * sk.get_bone_global_pose(i)
	var turn := (pose.basis.orthonormalized() * sk.get_bone_global_rest(i).basis.orthonormalized().inverse()).orthonormalized()
	var mid := pose.origin + turn.y * 0.055
	var a := to_screen * cam.unproject_position(mid)
	var b := to_screen * cam.unproject_position(mid + cam.global_basis.y * 0.17)
	var half := a.distance_to(b)
	return Rect2i(Vector2i(a - Vector2(half * 0.82, half)), Vector2i(half * 1.64, half * 2.0)).intersection(Rect2i(Vector2i.ZERO, root.get_texture().get_image().get_size()))


## A near look at the material under the title's own lamps: for the builder, not for comparing builds.
func _near() -> void:
	var rig := current_scene.get_node("CameraRig")
	var stage: Node = menus.get("stage")
	var h := _hero()
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	var sk := h.skeleton
	var i := sk.find_bone("head")
	var at := (sk.global_transform * sk.get_bone_global_pose(i)).origin + Vector3(0, 0.05, 0)
	var cam := Camera3D.new()
	cam.fov = 17.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	var was := root.get_camera_3d()
	var from := (was.get_camera_transform().origin - at).normalized()
	cam.look_at_from_position(at + from * 1.15, at)
	cam.current = true
	var layers := current_scene.find_children("*", "CanvasLayer", true, false)
	for l: Node in layers:
		(l as CanvasLayer).visible = false
	await frames(20)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	var w := img.get_height()
	img.get_region(Rect2i((img.get_width() - w) / 2, 0, w, w)).save_png("%s/near.png" % dir)
	for l: Node in layers:
		(l as CanvasLayer).visible = true
	was.current = true
	cam.queue_free()
	stage.process_mode = Node.PROCESS_MODE_ALWAYS
	await frames(20)
