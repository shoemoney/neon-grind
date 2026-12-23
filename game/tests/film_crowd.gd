extends "res://tests/play_boss.gd"
## The game's own crowd, walking and waiting, seen from a slow dolly along the pavement. Nobody is placed:
## the hero stands out of the way and Crowd fills the street round him as it always does.
## Film: SCRIPT=res://tests/film_crowd.gd tools/film.sh out.mp4 row,plaza 10     (stills: OUTDIR=dir)
## Prints who was in the picture, within 25 m, in each place.

const PLACES := {
	# mark the hero waits at, his offset, then the dolly: from, to, and the way it looks (relative to the mark)
	"row": ["neon_row", Vector3(0, 0.2, 9.0)],
	"plaza": ["spawn", Vector3(0, 0.2, 6.0)],
}

var _cam: Camera3D
var _seen: Dictionary = {}


func _run() -> void:
	if not await boot():
		quit(1)
		return
	for layer: Node in root.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false
	_cam = Camera3D.new()
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.fov = 58.0
	root.add_child(_cam)
	var secs := float(OS.get_environment("SECS")) if OS.has_environment("SECS") else 10.0
	var dir := OS.get_environment("OUTDIR")
	var clock := 0.0
	var started := false
	for place: String in (OS.get_environment("SCENES") if OS.has_environment("SCENES") else "row,plaza").split(","):
		var at: Vector3 = (city.get("marks") as Dictionary)[PLACES[place][0]]
		put(at + PLACES[place][1])
		await wait(6.0) # the crowd needs a few seconds to come round
		var way := _pavement(at)
		if way.is_empty():
			print("NO PAVEMENT at ", place)
			continue
		if not started:
			started = true
			print("FILM cut=%.3f" % (Engine.get_process_frames() / 60.0))
		_cam.current = true
		_seen.clear()
		var least := 99.0
		var shots := 0
		var t0 := t
		while t - t0 < secs:
			var k := (t - t0) / secs
			var walk: Rail = way[0]
			var d: float = way[1] + (k - 0.5) * 2.0 * 7.0
			var on := walk.sample(walk.wrap_dist(d))
			var along := walk.tangent(walk.wrap_dist(d))
			var side := Vector3(-along.z, 0, along.x) * float(way[2])
			_cam.look_at_from_position(on + side * 4.5 - along * 4.0 + Vector3.UP * 1.9, on + along * 7.0 + Vector3.UP * 1.0)
			await step()
			_count()
			for a: Node3D in crowd.get("actors"):
				least = minf(least, a.global_position.distance_to(_cam.global_position))
			if dir != "" and (t - t0) > secs * (shots + 0.5) / 5.0:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_jpg("%s/%s_%d.jpg" % [dir, place, shots], 0.92)
				shots += 1
		clock += secs
		var names := _seen.keys()
		names.sort()
		print("FILM scene=%s start=%.2f end=%.2f kinds=%d %s  most on screen %d  nearest %.1f m" % [place, clock - secs, clock, names.size(), " ".join(names), _most, least])
		_most = 0
	print("FILM done")
	if OS.has_environment("SHOT"):
		root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


var _most := 0


func _count() -> void:
	var here := 0
	for a: Node in crowd.get("actors"):
		var body := a as Node3D
		if a.get("walk_dir") != null and _cam.global_position.distance_to(body.global_position) < 25.0 and _cam.is_position_in_frustum(body.global_position + Vector3.UP):
			_seen[a.get("model")] = true
			here += 1
	_most = maxi(_most, here)


## The stretch of pavement with the most people on it near here: [walk, distance along it, side to film from].
func _pavement(at: Vector3) -> Array:
	var best: Array = []
	var top := -1.0
	for walk: Rail in city.get("walks"):
		for i in int(walk.length / 4.0):
			var p := walk.sample(i * 4.0)
			if p.distance_to(at) > 48.0 or p.distance_to(at) < 9.0:
				continue
			var n := 0.0
			for a: Node in crowd.get("actors"):
				if a.get("walk_dir") != null and (a as Node3D).global_position.distance_to(p) < 14.0:
					n += 1.0
			if n > top:
				top = n
				var along := walk.tangent(i * 4.0)
				var side := Vector3(-along.z, 0, along.x)
				# from the side the city is open to
				var space := crowd.get_world_3d().direct_space_state
				var free := []
				for s_: float in [1.0, -1.0]:
					var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.9, p + Vector3.UP * 1.9 + side * s_ * 9.0, 1)
					var hit := space.intersect_ray(q)
					free.append(9.0 if hit.is_empty() else p.distance_to(hit.position))
				best = [walk, i * 4.0, 1.0 if free[0] >= free[1] else -1.0]
	return best
