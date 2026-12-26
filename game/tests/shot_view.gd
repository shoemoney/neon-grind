extends "res://tests/play_boss.gd"
## What stands between the lens and him, staged in the real city: the job phone in a brawl, a brute at the lens, a pack
## indoors, and the text on screen mid-change.  tools/shot.sh res://tests/shot_view.gd /abs/out/x.png
## writes <dir of the out>/phone.png, brute.png, indoor.png, hud_list.png, hud_menu.png

var rig: Node3D
var cam: Camera3D
var out := ""


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	out = OS.get_environment("SHOT").get_base_dir()
	rig = main.get("rig")
	cam = rig.get("camera")
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	seed(2089)
	await _phone()
	await _brute()
	await _indoor()
	await _text()
	FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE).store_string("done")
	quit()


func _man(kind: String, at: Vector3, face: Vector3) -> Node3D:
	var a: Node3D = crowd.call("spawn", kind, at, {"tag": "view"})
	a.set_physics_process(false)
	a.global_position = at
	a.look_at(Vector3(face.x, at.y, face.z))
	a.set("mode", 2) # after him
	return a


func _fixed(eye: Vector3, at: Vector3) -> void:
	rig.set_process(false)
	cam.global_transform = Transform3D(Basis.looking_at(at - eye, Vector3.UP), eye)
	cam.fov = 66.0


func _done() -> void:
	crowd.call("clear", "")
	rig.set_process(true)


func _phone() -> void:
	var m: Node = main.get("missions")
	var at: Vector3 = m.call("phone_pos", 1)
	var yard: Vector3 = city.get("marks")["yard"]
	var away := Vector3(yard.x - at.x, 0, yard.z - at.z).normalized()
	var him := at + away * 1.6
	put(him, away)
	await wait(0.3)
	var side := away.cross(Vector3.UP)
	_fixed(him - away * 4.2 + Vector3.UP * 1.9, him + Vector3.UP * 0.9)
	_man("thug", him + away * 1.4 + side * 1.2, him)
	_man("thug", him + away * 1.2 - side * 1.6, him)
	await wait(1.2)
	await save(out + "/phone.png")
	_done()


func _brute() -> void:
	var him := Vector3(114, 0.17, 147)
	put(him, Vector3.BACK)
	await wait(0.3)
	var eye := him + Vector3(0, 1.9, -4.2)
	_fixed(eye, him + Vector3.UP * 0.9)
	# (on him, winding up: the case the actor spares)
	var big := _man("brute", him + Vector3(0.75, 0, -2.2), him)
	big.set("_seen_until", 1.0e12)
	await wait(1.0)
	await save(out + "/brute.png")
	_done()


func _indoor() -> void:
	var him := Vector3(112, 0.17, 148)
	put(him, Vector3.RIGHT)
	await wait(0.2)
	for k: Array in [["thug", Vector3(2.4, 0, 1.2)], ["thug", Vector3(-2.2, 0, 1.6)], ["thug", Vector3(0.6, 0, -2.8)], ["brute", Vector3(2.6, 0, -1.6)]]:
		_man(k[0], him + k[1], him)
	await wait(4.0)
	var head := cam.unproject_position(pos() + Vector3.UP * 1.75)
	var foot := cam.unproject_position(pos())
	print("INDOOR lens %.2f m from him, he is %.0f%% of the height, roll %.1f deg" % [cam.global_position.distance_to(pos() + Vector3.UP),
			absf(head.y - foot.y) / cam.get_viewport().get_visible_rect().size.y * 100.0, rad_to_deg(atan2(cam.global_basis.x.y, cam.global_basis.y.y))])
	await save(out + "/indoor.png")
	_done()


func _text() -> void:
	var hud: Node = main.get("hud")
	g.call("add_money", 426)
	g.emit_signal("toast", "DIAMOND PLAZA 100% YOURS", "good")
	await wait(0.8)
	var combo: Control = hud.get("combo")
	combo.call("set_combo", "Manual + 360 Indy + Manual + 50-50", 2371, 7)
	await wait(0.2)
	hud.set_process(false)
	combo.call("set_combo", "Manual + 360 Indy + Manual + 50-50 + Kickflip", 2971, 8)
	combo.set("_snap", 0.2)
	combo.queue_redraw()
	await process_frame
	await save(out + "/hud_list.png")
	hud.set_process(true)
	var menus: Node = main.get("menus")
	var view: Control = menus.get("view")
	menus.call("_open", "title")
	menus.call("_open", "settings")
	for i in 40:
		await process_frame
	view.set_process(false)
	menus.call("_open", "title")
	for i in 3:
		view.call("_process", 1.0 / 60.0)
	await process_frame
	await save(out + "/hud_menu.png")
	view.set_process(true)
	menus.call("close_all")
