extends "res://tests/play_boss.gd"
## Nobody's position is ever not a number. A fan with nowhere to run and then his way back to his place, and after that the
## Voss fight with its bodyguards while the arena crowd runs for it: no such error may reach the log.

class Count extends Logger:
	var bad := 0
	var lock := Mutex.new()

	func _log_error(_f: String, _file: String, _line: int, code: String, rationale: String, _n: bool, _t: int, _b: Array) -> void:
		if (code + rationale).contains("is_finite") or (code + rationale).contains("cannot be normalized"):
			lock.lock()
			bad += 1
			lock.unlock()


var failures := 0


func check(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	failures += int(not ok)


func _run() -> void:
	var count := Count.new()
	if not await boot():
		quit(1)
		return
	OS.add_logger(count)
	crowd.set("ambient_gangs", false)
	var aud: Node3D = crowd.get("audience")
	put(Vector3(-8, 0.3, -53), Vector3.LEFT)
	var t0 := t
	while (aud.get("spot") != 0 or (aud.get("fans") as Array).size() < aud.get("wanted")) and t - t0 < 15.0:
		await wait(0.2)
	await wait(2.0)
	# up where there is no ground within a step: no way to run, then home again
	var f: Node3D = (aud.get("fans") as Array)[0]
	f.set_physics_process(false)
	f.set("walk", null)
	f.global_position += Vector3.UP * 30.0
	f.set("_from", f.global_position + Vector3.RIGHT)
	f.set("mode", 4)
	f.set("mode_t", 0.5)
	f.call("step", 0.05)
	f.global_position = (f.get("post") as Vector3) + Vector3(2.0, 0, 0)
	f.set("mode", 0)
	f.set("_feel", 9.0)
	for i in 3:
		f.call("step", 0.05)
	check(f.global_position.is_finite() and f.rotation.is_finite(), "a fan who had nowhere to run walks home (%s)" % f.global_position)
	f.set_physics_process(true)
	# the fight
	var center_: Vector3 = center
	put(center_ + Vector3(0, 0.3, 12), Vector3.FORWARD)
	await wait(6.0)
	spawn_boss()
	for i in 4:
		crowd.call("spawn", "enforcer", center_ + Vector3(4 - i * 3, 0.3, 4), {"tag": "mission"})
	var lost := 0
	t0 = t
	while t - t0 < 45.0:
		for i in 60:
			await step()
		root.get_node("G").set("hp", 100.0)
		for a: Node3D in crowd.get("actors"):
			lost += int(not a.global_position.is_finite())
	check(lost == 0, "everybody in the fight is somewhere (%d times not)" % lost)
	check(count.bad == 0, "and the log has no such error (%d)" % count.bad)
	quit(1 if failures else 0)
