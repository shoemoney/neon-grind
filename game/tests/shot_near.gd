extends "res://tests/play.gd"
## The lens held exactly where it has been caught with a surface over the picture: in a stall awning and in the arcade.
## The same view for any build. SCRIPT=res://tests/shot_near.gd m5film.sh <tree> out.mp4 x x   (the log gives the seconds)

## him, the lens
const SPOTS: Array = [
	["awning_1", Vector3(12.0, 0.2, -73.7), Vector3(14.6, 2.75, -72.6)],
	["awning_in", Vector3(12.0, 0.2, -73.7), Vector3(14.0, 2.5, -72.9)],
	["awning_2", Vector3(14.8, 0.2, -73.7), Vector3(17.0, 3.1, -72.1)],
	["arcade_1", Vector3(-47.4, 0.2, -136.5), Vector3(-47.2, 2.6, -133.2)],
	["arcade_2", Vector3(-48.1, 0.2, -142.3), Vector3(-47.8, 1.4, -139.3)],
]


class Hold extends Node:
	var cam: Camera3D
	var at := Transform3D.IDENTITY

	func _process(_delta: float) -> void:
		if cam != null:
			cam.global_transform = at
			cam.fov = 74.0


func _run() -> void:
	OS.unset_environment("SECS")
	if not await boot():
		quit(1)
		return
	current_scene = main
	var hold := Hold.new()
	hold.process_priority = 30 # after the camera, before Look reads it
	root.add_child(hold)
	await _fade(1.0, 1)
	_film_from = Engine.get_process_frames()
	print("FILM cut=%.3f" % (_film_from / 60.0))
	_curtain.color.a = 0.0
	for spot: Array in SPOTS:
		put(spot[1], Vector3((spot[1] as Vector3).x - (spot[2] as Vector3).x, 0, (spot[1] as Vector3).z - (spot[2] as Vector3).z).normalized())
		hold.cam = (main.get("rig") as Node).get("camera")
		hold.at = Transform3D(Basis.looking_at((spot[1] as Vector3) + Vector3.UP * 1.3 - (spot[2] as Vector3), Vector3.UP), spot[2])
		for i in 90:
			await process_frame
		print("BOT AT %s film %.2f" % [spot[0], _film_time() - 0.1])
	quit()
