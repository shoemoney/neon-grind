extends "res://tests/test_boss.gd"
## The throne check of test_boss, over many fights: only _picture_and_voices, each with its own seed. It counts what the
## test counts, against the test's limit. measure_throne1..4.gd are lanes of ten seeds each (one.sh takes names only).
## TRACE=1 says where lens, skater and throne stood in every picture it counted.


func _first() -> int:
	return 100


func _run() -> void:
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	if not await boot():
		quit(1)
		return
	if "fixed_step" in root.get_node("Sfx"):
		root.get_node("Sfx").set("fixed_step", 1.0 / 120.0)
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second = int(120 * SPEED)
	Engine.max_physics_steps_per_frame = 4
	if true:
		physics_frame.connect(_trace)
	var fights := int(OS.get_environment("FIGHTS")) if OS.has_environment("FIGHTS") else 10
	var first := int(OS.get_environment("FIRST")) if OS.has_environment("FIRST") else _first()
	for i in fights:
		seed(first + i)
		_from = t
		print("THRONE seed %d" % (first + i))
		await _picture_and_voices()
		await _clear()
	quit(0)


var _from := 0.0


## (the test counts from eight seconds into a fight, for nine)
func _trace() -> void:
	if t - _from < 8.0 or t - _from > 17.0 or not is_instance_valid(boss) or not boss.is_inside_tree():
		return
	var cam: Camera3D = root.get_node("G").get("camera")
	var sight := pos() - cam.global_position
	var throne := boss.global_position - cam.global_position
	var far := throne.dot(sight.normalized())
	if int(boss.get("_ram")) == 2 or far >= sight.length() or far <= 0.0 or (throne - sight.normalized() * far).length() >= 2.0:
		return
	var him := boss.global_position - pos()
	var lens := cam.global_position - pos()
	print("HID t %.2f throne from him %s lens from him %s angle %.0f off line %.1f mode %d ram %d vel %s" % [t, str(him.snappedf(0.1)), str(lens.snappedf(0.1)),
		rad_to_deg(Vector2(him.x, him.z).angle_to(Vector2(lens.x, lens.z))), (throne - sight.normalized() * far).length(), int(boss.get("mode")), int(boss.get("_ram")), str((boss.get("_vel") as Vector3).snappedf(0.1))])
