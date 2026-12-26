extends SceneTree
## SCRIPT=res://tests/film_street.gd tools/film.sh out.mp4 row,plaza,yard,heights,cut 5
## A ride through each district at street height: its scenes, its traffic. The skater is put along unseen.

## [from, to, what he glances at on the way (first half, second half)]
const RUNS := {
	"row": [Vector3(-2.0, 2.3, -90), Vector3(-1.0, 2.3, -110), Vector3(-8, 1.2, -99), Vector3(8, 1.2, -115)],
	"plaza": [Vector3(-22, 2.3, 50), Vector3(-36, 2.3, 49), Vector3(-31, 1.2, 43), Vector3(-31, 1.2, 43)],
	"yard": [Vector3(68, 2.3, 32), Vector3(68.5, 2.3, 16), Vector3(73, 1.0, 20), Vector3(73, 1.0, 20)],
	"heights": [Vector3(68, 2.3, -9), Vector3(68.5, 2.3, -24), Vector3(73, 1.4, -20), Vector3(73, 1.4, -20)],
	"cut": [Vector3(-108, 2.3, -42), Vector3(-109, 2.3, -57), Vector3(-115, 1.2, -52), Vector3(-115, 1.2, -52)],
}

func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()

func _run() -> void:
	var t0 := Engine.get_process_frames()
	await process_frame
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	while not main.get("ready_to_play"):
		await process_frame
	main.call("_on_start", true)
	main.get("missions").call("abort")
	main.get("hud").visible = false
	var crowd: Node = main.get("crowd")
	crowd.set("ambient_gangs", false)
	var skater: Node3D = main.get("skater")
	var blocks: Node = main.get("city").get("_blocks")
	var cam := Camera3D.new()
	cam.fov = 72.0
	cam.far = 900.0
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(cam)
	var secs := OS.get_environment("SECS").to_float()
	var cut := false
	for id in OS.get_environment("SCENES").split(","):
		var r: Array = RUNS[id]
		var from: Vector3 = r[0]
		var to: Vector3 = r[1]
		var dir := (to - from).normalized()
		# a second and a half to settle in: the district's light, the traffic, the people
		for i in int(secs * 60.0) + 90:
			var k := maf(float(i - 90) / (secs * 60.0))
			var p := from.lerp(to, k)
			var at: Vector3 = (r[2] as Vector3).lerp(r[3], smoothstep(0.35, 0.65, k))
			var way := (dir * 0.7 + (at - p).normalized()).normalized()
			cam.look_at_from_position(p, p + way)
			cam.make_current()
			skater.call("teleport", Vector3(p.x, 0.3, p.z) - way * 3.0, dir)
			skater.visible = false
			blocks.call("rider_at", p + way * 6.0 - Vector3(0, 1.6, 0), dir * 8.0)
			if i == 89 and not cut:
				cut = true
				print("FILM cut=%.3f" % ((Engine.get_process_frames() - t0) / 60.0))
			if i == 90:
				print("FILM scene=%s start=%.2f" % [id, (Engine.get_process_frames() - t0) / 60.0])
			await process_frame
	print("FILM done")
	quit()

func maf(k: float) -> float:
	return clampf(k, 0.0, 1.0)
