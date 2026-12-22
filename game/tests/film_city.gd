extends SceneTree
## SCRIPT=res://tests/film_city.gd tools/film.sh out.mp4 row,rim 4      The city from a board: 11 m/s, 1.7 m up, no hero, no HUD.
## SHOTS=dir also saves four frames in a row from the middle of each run, for checking shimmer pixel by pixel.

const SPEED := 11.0
## [from, to, look offset from the direction of travel (degrees: yaw, pitch), height is in the points]
const RUNS := {
	"plaza": [Vector3(-4, 2.0, 44), Vector3(-4, 2.0, -40), 0.0, 9.0],
	"pavement": [Vector3(-68.8, 1.8, 46), Vector3(-68.8, 1.8, -44), -28.0, 6.0],
	"rim": [Vector3(-107.4, 1.8, 46), Vector3(-107.4, 1.8, -44), 24.0, 2.0],
	"bank": [Vector3(-125.0, -2.0, 46), Vector3(-125.0, -2.0, -44), -58.0, 14.0],
	"row": [Vector3(1.5, 1.8, -64), Vector3(1.5, 1.8, -150), 10.0, 12.0],
	"rowback": [Vector3(-2.0, 1.8, -156), Vector3(-2.0, 1.8, -80), -8.0, 14.0],
	"roof": [Vector3(24, 7.8, -80), Vector3(24, 7.8, -148), 14.0, 8.0],
	"heights": [Vector3(69.4, 1.8, 40), Vector3(69.4, 1.8, -44), 26.0, 8.0],
	"yard": [Vector3(90, 2.4, 82), Vector3(140, 2.4, 140), 0.0, 12.0],
	"boss": [Vector3(120, 8.5, -112), Vector3(80, 8.5, -140), -90.0, 12.0],
	"pan": [Vector3(6, 3.4, 14), Vector3(6, 3.4, 13), 58.0, 14.0],
}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var city: Node3D = (load("res://world/city.gd") as GDScript).new()
	root.add_child(city)
	city.call("build")
	var look: Node = (load("res://look/look.gd") as GDScript).new()
	root.add_child(look)
	look.call("set_mood", "play")
	var cam := Camera3D.new()
	cam.far = 900.0
	cam.fov = 78.0
	root.add_child(cam)
	cam.current = true
	var secs := OS.get_environment("SECS").to_float()
	var shots := OS.get_environment("SHOTS")
	var blocks: Node = city.get_node("CityBlocks")
	for i in 40:
		await process_frame
	var t0 := Engine.get_process_frames()
	for id in OS.get_environment("SCENES").split(","):
		var r: Array = RUNS[id]
		var from: Vector3 = r[0]
		var to: Vector3 = r[1]
		var dir := (to - from).normalized()
		var n := int(secs * 60.0)
		print("FILM scene=%s start=%.2f" % [id, (Engine.get_process_frames() - t0) / 60.0])
		for i in n:
			var p := from + dir * minf(SPEED * i / 60.0, from.distance_to(to))
			var turn := deg_to_rad(float(r[2]))
			if id == "pan":
				turn += i / 60.0 * 0.05
			var way := dir.rotated(Vector3.UP, turn)
			cam.look_at_from_position(p, p + way + Vector3(0, tan(deg_to_rad(float(r[3]))), 0))
			if blocks.has_method("rider_at"):
				blocks.call("rider_at", p - Vector3(0, 1.6, 0) + dir * 4.0, dir * SPEED)
			await process_frame
			if shots != "" and i >= n / 2 and i < n / 2 + 4:
				root.get_texture().get_image().save_png("%s/%s_%d.png" % [shots, id, i - n / 2])
	print("FILM done")
	quit()
