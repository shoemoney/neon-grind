extends "res://tests/film_audience.gd"
## People at a distance and up close: the crowd's stands from far to near, the seated at the mega ramp, the Cut, the pavement.
## SCRIPT=res://tests/film_peds.gd tools/film.sh out.mp4 all 30   (SCENES=crew,mega for some)

## [name, spot, skater, lens from, lens to, looked at, seconds, fov]
const SHOTS: Array = [
	["crew", 0, Vector3(-6, 0.3, -52), Vector3(10.0, 3.0, -52.0), Vector3(-14.0, 3.0, -55.0), Vector3(-23.6, 4.3, -56.4), 7.0, 45.0],
	["mega", 2, Vector3(92, 0.3, -82), Vector3(112.0, 2.5, -74.0), Vector3(104.0, 1.8, -86.0), Vector3(99.8, 1.2, -92.0), 6.0, 45.0],
	["rail", 0, Vector3(-8, 0.3, -53), Vector3(-17.5, 4.6, -52.0), Vector3(-18.0, 4.6, -56.5), Vector3(-23.3, 4.4, -56.8), 6.0, 50.0],
	["near", 2, Vector3(80, 0.3, -76), Vector3(74.6, 1.7, -67.6), Vector3(75.0, 1.7, -72.5), Vector3(70.5, 1.1, -71.6), 6.0, 45.0],
	["cut", 1, Vector3(-126, -4.6, 6), Vector3(-122.0, 0.0, -4.0), Vector3(-134.0, 1.0, 5.0), Vector3(-142.8, 1.6, 10.0), 5.0, 45.0],
]


func _run() -> void:
	if not await boot():
		quit(1)
		return
	AudienceT = load("res://ai/audience.gd")
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.far = 900.0
	root.add_child(_cam)
	_aud = crowd.get("audience")
	crowd.set("ambient_gangs", false)
	for bus: String in ["VoiceNear", "VoiceWorld"]:
		AudioServer.set_bus_mute(AudioServer.get_bus_index(bus), true)
	print("FILM cut=%.3f" % _now())
	var only := OS.get_environment("SCENES")
	for shot: Array in SHOTS:
		if only != "" and only != "all" and not shot[0] in only.split(","):
			continue
		_aud.set("_look_t", 0.0)
		await _arrive(shot[1], shot[2], (shot[5] as Vector3) - (shot[2] as Vector3))
		if _aud.get("spot") != shot[1]: # he happens to face another lot: fetch these
			_aud.call("_leave")
			await wait(0.3)
			_aud.set("_cut", true)
			_aud.call("_gather", shot[1])
			await wait(3.0)
		_aud.set("_look_t", 999.0) # they stay for the shot, whichever way he happens to face
		_begin(shot[0])
		_dolly(shot[3], shot[4], shot[5], shot[6], shot[7])
		await _roll(float(shot[6]) - 2.0)
		g.emit_signal("combo_banked", 9000, "x")
		await _roll(2.0)
		_end()
		print("FILM SEG %s %.2f %.2f" % [shot[0], _seg_at, _now()])
	if only == "" or only == "all" or "walk" in only.split(","):
		await _walk_shot()
	print("FILM done")
	quit()


## Alongside somebody on his way down the pavement, at a man's height.
func _walk_shot() -> void:
	_view = Callable()
	var at: Vector3 = (city.get("marks") as Dictionary)["plaza"]
	put(at + Vector3(9.0, 0.3, 0.0), Vector3.LEFT)
	(main.get("rig") as Node).call("follow")
	await wait(6.0)
	var who: Node3D = null
	var from := Vector3.ZERO
	var space := crowd.get_world_3d().direct_space_state
	for a: Node3D in crowd.get("actors"):
		if a.get("walk") == null or a.get("loiter") or a.get("mode") != 0 or a.global_position.distance_to(at) > 50.0:
			continue
		var there := a.global_position - a.global_basis.z * 6.0 - a.global_basis.x * 1.8 + Vector3.UP * 1.7
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(there, a.global_position + Vector3.UP, 1)).is_empty() and (who == null or a.global_position.distance_squared_to(at) < who.global_position.distance_squared_to(at)):
			who = a
			from = there
	_begin("walk")
	_cut(func() -> Array: return [from, who.global_position + Vector3.UP, 40.0])
	await _roll(7.0)
	_end()
	print("FILM SEG walk %.2f %.2f" % [_seg_at, _now()])
