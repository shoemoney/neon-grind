extends "res://tests/play_boss.gd"
## People who are not skating, in the real game: a street corner, a crew among themselves, Voss on his throne.
##   SCRIPT=res://tests/film_moves.gd tools/film.sh out.mp4 x 0        ONLY=street,crew,voss   OLD=1: without the bought moves

const SECS := {"street": 15.0, "crew": 13.0, "voss": 16.0}
var _cam: Camera3D


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var moves: GDScript = load("res://player/moves.gd")
	moves.set("off", OS.get_environment("OLD") == "1")
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	for sign: Node in root.find_children("*", "Label3D", true, false): # what the game writes in the air for the skater
		(sign as Label3D).visible = false
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(_cam)
	var only := OS.get_environment("ONLY").split(",", false)
	var first := true
	for scene: String in SECS:
		if not only.is_empty() and not scene in only:
			continue
		await call("_set_" + scene)
		if first:
			print("FILM cut=%.3f" % (Engine.get_frames_drawn() / 60.0))
			first = false
		var from := Engine.get_frames_drawn()
		while Engine.get_frames_drawn() - from < SECS[scene] * 60.0:
			call("_" + scene, (Engine.get_frames_drawn() - from) / 60.0)
			await process_frame
		print("SCN %s" % scene)
	print("FILM done")
	quit()


var _corner := Vector3.ZERO
var _did := {}


func _once(what: String, now: bool) -> bool:
	if now and not _did.has(what):
		_did[what] = true
		return true
	return false


## The knot of people by the plaza, as the game puts them there; he pulls something off, and then he falls.
func _set_street() -> void:
	put((city.get("marks")["plaza"] as Vector3) + Vector3(5.5, 0.2, 14.0))
	crowd.set("auto_populate", true)
	var t0 := 0
	while t0 < 600:
		await process_frame
		t0 += 1
		var knot: Array[Node3D] = []
		for a: Node3D in crowd.get("actors"):
			if a.get("loiter") == true:
				knot.append(a)
		if knot.size() >= 4:
			_corner = Vector3.ZERO
			for a in knot.slice(0, 4):
				_corner += a.global_position * 0.25
			break
	await wait(1.5)
	_cam.fov = 40.0
	_cam.current = true


func _street(t: float) -> void:
	var a := 0.45 + 0.03 * t
	_cam.look_at_from_position(_corner + Vector3(sin(a) * 6.6, 1.75, cos(a) * 6.6), _corner + Vector3(0, 1.0, 0))
	if _once("roar", t > 8.0):
		s.global_position = _corner + Vector3(sin(a) * 9.0, 0.3, cos(a) * 9.0)
		g.emit_signal("combo_banked", 5200, "")
	if _once("ouch", t > 12.0):
		g.emit_signal("bailed")


func _set_crew() -> void:
	crowd.set("auto_populate", false)
	crowd.call("clear", "")
	var yard: Vector3 = (city.get("marks")["plaza"] as Vector3) + Vector3(5.5, 0, 0) # not in their own yard: the crew that lives there would join them
	put(yard + Vector3(0, 0.2, 30.0))
	await wait(0.5)
	for i in 4:
		crowd.call("spawn", "thug", yard + Vector3([-2.6, -0.6, 1.4, 3.4][i], 0.2, [0.0, 0.7, -0.4, 0.2][i]), {"tag": "film", "activity": "talk", "variant": ["", "pistol", "brute", ""][i], "guard": true, "radius": 6.0})
	_corner = yard + Vector3(0.8, 0, 0.1)
	await wait(2.0)
	_cam.current = true


func _crew(t: float) -> void:
	_cam.fov = 40.0
	_cam.look_at_from_position(_corner + Vector3(-2.0 + 0.2 * t, 1.7, 6.8), _corner + Vector3(0, 1.0, 0))


func _set_voss() -> void:
	crowd.call("clear", "")
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	await wait(2.5)
	_cam.current = true


func _voss(_t: float) -> void:
	if not is_instance_valid(boss):
		return
	g.set("hp", 100.0)
	var b := boss.global_transform
	_cam.fov = 38.0
	_cam.look_at_from_position(b.origin + b.basis * Vector3(1.9, 1.9, -7.4), b.origin + Vector3.UP * 1.9)
