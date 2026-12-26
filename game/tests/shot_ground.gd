extends "res://tests/play_boss.gd"
## The same cameras before and after for the floors, ramps, edges and the arena.
## tools/shot.sh res://tests/shot_ground.gd /abs/out/g.png [ONLY=yard,boss]
## Fixed views save <dir>/<name>.png; "c_" views use the real game camera behind the rider.

const FIXED := {
	"plaza": [Vector3(-30, 11, 46), Vector3(-6, 0, 2), 70.0],
	"yard": [Vector3(80, 7, 76), Vector3(108, 0, 108), 72.0],
	"yard_floor": [Vector3(113.4, 2.3, 87.4), Vector3(105.6, 0.7, 94.0), 72.0],
	"megatop": [Vector3(154.5, 19.0, -84), Vector3(125, 9, -84), 70.0],
	"megaface": [Vector3(86, 7, -70), Vector3(132, 6, -84), 68.0],
	"megadrop": [Vector3(154, 20.5, -84), Vector3(110, 4, -84), 72.0],
	"heights": [Vector3(78, 7, -76), Vector3(116, 0, -100), 72.0],
	"wood": [Vector3(98.5, 1.3, -76.6), Vector3(97.0, 0.9, -80.5), 62.0],
	"gouge": [Vector3(91.5, 4.0, 113.5), Vector3(97.0, 1.0, 119.0), 66.0],
	"arena": [Vector3(98, 9.5, -122), Vector3(98, 7.0, -142), 74.0],
	"face": [Vector3(95, 3.0, -83), Vector3(80, 2.6, -84.5), 66.0],
	"quarter": [Vector3(88.4, 1.7, -75.6), Vector3(83.4, 2.0, -80.0), 66.0],
}
## [position, facing, speed, seconds]
const CHASE := {
	"c_yard": [Vector3(112, 0.2, 90), Vector3(0, 0, 1), 7.0, 0.9],
	"c_plaza": [Vector3(0, 0.2, 38), Vector3(0, 0, -1), 6.0, 0.8],
	"c_mega": [Vector3(151, 16.2, -84), Vector3(-1, 0, 0), 0.0, 0.8],
	"c_street": [Vector3(104, 0.2, -75.8), Vector3(1, 0, 0), 6.0, 0.6],
	"c_boss": [Vector3(98, 6.2, -127), Vector3(0, 0, -1), 3.0, 1.5],
}


func _run() -> void:
	if not await boot():
		quit(1)
		return
	current_scene = main
	var out := OS.get_environment("SHOT").get_base_dir()
	var only := OS.get_environment("ONLY").split(",", false)
	crowd.set("ambient_gangs", false)
	crowd.call("clear", "")
	seed(2089)
	for name: String in CHASE:
		if not only.is_empty() and not only.has(name):
			continue
		var v: Array = CHASE[name]
		var f := (v[1] as Vector3).normalized()
		if name == "c_boss":
			spawn_boss()
		put(v[0], f)
		s.set("velocity", f * float(v[2]))
		await wait(float(v[3]), {"fwd": 1.0} if float(v[2]) > 0.0 else {})
		await save(out + "/" + name + ".png")
		print(name, " at ", pos().snappedf(0.1))
		crowd.call("clear", "")
	var rig: Node3D = main.get("rig")
	var cam := Camera3D.new()
	cam.far = 900.0
	main.add_child(cam)
	rig.set_process(false)
	cam.make_current()
	put(Vector3(0, 0.2, 38))
	for name: String in FIXED:
		if not only.is_empty() and not only.has(name):
			continue
		var v: Array = FIXED[name]
		cam.fov = v[2]
		cam.look_at_from_position(v[0], v[1], Vector3.UP)
		for i in 90:
			await process_frame
		await save(out + "/" + name + ".png")
		print(name)
	FileAccess.open(OS.get_environment("SHOT"), FileAccess.WRITE).store_string("done")
	quit()
