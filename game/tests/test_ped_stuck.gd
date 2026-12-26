extends "res://tests/play_boss.gd"
## Two minutes all over town: nobody stands or walks inside a post, a sign or a shelter, nobody walks on the spot, and
## nobody drops out of the air, no walker stays put for ten seconds. The first two stops are where a player found them (the lamp post, the WANTED sign).

const STOPS: Array = [Vector3(-63, 0.3, -42), Vector3(65, 0.3, 8)]
const SECS := 120.0

var _query: PhysicsShapeQueryParameters3D


func _run() -> void:
	if not await boot():
		quit(1)
		return
	crowd.set("ambient_gangs", false)
	var trunk := CapsuleShape3D.new() # a cylinder misses triangle meshes
	trunk.radius = 0.1
	trunk.height = 0.6
	_query = PhysicsShapeQueryParameters3D.new()
	_query.shape = trunk
	_query.collision_mask = 1
	var stops := STOPS.duplicate()
	var w: Rail = (city.get("walks") as Array)[0]
	for i in 10:
		stops.append(w.sample(w.length * (i + 0.5) / 10.0) + Vector3(6, 0.3, 0))
	var inside := {}
	var once := {} ## seen inside at the last look: a man just put down has had no step to get out yet
	var spot_walk := {}
	var fell := {}
	var stuck := {}
	var long := {} ## id -> [position, since], walkers only
	var was := {} ## id -> [position, since, samples walking]
	var seen := {} ## id -> when he was last looked at
	var peds_seen := 0
	for at: Vector3 in stops:
		put(at)
		s.set_physics_process(false)
		(main.get("rig") as Node).call("follow")
		was.clear()
		long.clear()
		var until := t + (30.0 if at in STOPS else (SECS - 30.0 * STOPS.size()) / (stops.size() - STOPS.size()))
		while t < until:
			for i in 30:
				await step()
			var space := city.get_world_3d().direct_space_state
			for a: Node3D in crowd.get("actors"):
				if not is_instance_valid(a) or a.get("loiter") == null or a.get("far") or a.get("fan") != null or a.global_position.distance_to(at) > 40.0:
					continue
				if a.get("mode") != 0 or a.get("aud") != null:
					was.erase(a.get_instance_id())
					continue
				peds_seen += 1
				var id := a.get_instance_id()
				if t - float(seen.get(id, t)) > 0.5: # he left the circle and came back: where he was meanwhile nobody knows
					was.erase(id)
					long.erase(id)
				seen[id] = t
				if a.get("walk") != null and not a.get("loiter"):
					if not long.has(id):
						long[id] = [a.global_position, t]
					elif a.global_position.distance_to(long[id][0]) >= 0.5:
						long[id] = [a.global_position, t] # he has got somewhere: comparing only two moments caught whoever walked off and back
					elif t - float(long[id][1]) >= 10.0:
						stuck[id] = a.global_position.snappedf(0.1)
						long[id] = [a.global_position, t]
				_query.transform.origin = a.global_position + Vector3.UP * 1.1
				if space.intersect_shape(_query, 1).is_empty():
					once.erase(id)
				elif once.has(id):
					inside[id] = a.global_position.snappedf(0.1)
				else:
					once[id] = true
				var vis: Object = a.get("vis")
				var walking := float(vis.get("_speed")) > 0.3
				if not was.has(id):
					was[id] = [a.global_position, t, 0, 0]
					continue
				var rec: Array = was[id]
				if a.global_position.y < (rec[0] as Vector3).y - 1.5:
					fell[id] = a.global_position.snappedf(0.1)
				rec[2] += int(walking)
				rec[3] += 1
				if t - float(rec[1]) >= 3.0:
					if a.global_position.distance_to(rec[0]) < 0.3 and int(rec[2]) * 4 >= int(rec[3]) * 3:
						spot_walk[id] = a.global_position.snappedf(0.1)
					was[id] = [a.global_position, t, 0, 0]
	print("PEDS looked at %d times" % peds_seen)
	var bad := 0
	for pair: Array in [["inside something solid", inside], ["walking on the spot", spot_walk], ["stuck for ten seconds", stuck], ["dropped out of the air", fell]]:
		var n: int = (pair[1] as Dictionary).size()
		bad += n
		print("%s %d %s %s" % ["ok  " if n == 0 else "FAIL", n, pair[0], str((pair[1] as Dictionary).values().slice(0, 8))])
	quit(1 if bad or peds_seen < 200 else 0)
