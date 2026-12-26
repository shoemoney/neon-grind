extends "res://tests/shot_rider.gd"
## A fall, one still every 0.05 s, on the same road at the game's own pace and friction.
##   tools/shot.sh res://tests/shot_fall.gd out.jpg [KINDS=dive:9,roll:9,knees:2] [OLD=/path/fall.gd] [YAW=deg] [LONG=1.5] [LOG=1]
## One row of 10 stills for every half second of every KIND:speed. With OLD the old fall is drawn first under each new one.
## A KIND named twice gets the next captured take. KIP=1 asks every fall on his back for the kip-up.
## COST=1, headless: how long one step of the fall takes, captured and planned, and no pictures.

const DT := 1.0 / 120.0
const EVERY := 6 ## ticks between stills


func _run() -> void:
	if OS.has_environment("COST"):
		_cost()
		return
	_build_studio()
	_label.add_theme_font_size_override("font_size", 56)
	_label.position = Vector2(370, 8)
	var mock := MockSkater.new()
	mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(mock)
	var kinds := OS.get_environment("KINDS") if OS.has_environment("KINDS") else "dive:9"
	var yaw := float(OS.get_environment("YAW")) if OS.has_environment("YAW") else 76.0
	var long := float(OS.get_environment("LONG")) if OS.has_environment("LONG") else 1.5
	var cell := int(OS.get_environment("CELL")) if OS.has_environment("CELL") else 240
	var fall: GDScript = load("res://player/fall.gd")
	var now := fall.source_code
	var versions: Array = [""]
	if OS.has_environment("OLD"):
		versions.push_front(OS.get_environment("OLD"))
	var images: Array[Image] = []
	for row: String in kinds.split(","):
		var kind := row.get_slice(":", 0)
		var speed := float(row.get_slice(":", 1))
		for old: String in versions:
			mock.reset()
			mock.position = Vector3.ZERO
			mock.speed = speed
			mock.velocity = Vector3(0, 0, -speed)
			fall.source_code = now if old == "" else FileAccess.get_file_as_string(old) # the old fall in the same rider
			fall.reload()
			var rider := RiderVisual.new()
			root.add_child(rider)
			rider.setup(mock)
			rider.set_process(false)
			rider._save_rng.seed = 7
			rider._rng.seed = 11
			rider.set_meta("force", kind)
			for n in 100:
				mock.position += mock.velocity * DT
				rider.step(DT)
			mock.state = 6
			var ticks := int(long / DT)
			for i in ticks:
				mock.velocity = mock.velocity.move_toward(Vector3.ZERO, 6.0 * DT)
				mock.position += mock.velocity * DT
				mock.bail_t = long - i * DT
				rider.step(DT)
				if OS.has_environment("KIP") and old == "" and i == 1 and rider._faller.rest in ["back", "sit"]:
					rider._faller.proud = true
				if i % EVERY != 0:
					continue
				var took: Variant = rider._faller.get("take")
				_label.text = "%s %s %.2f" % ["OLD" if old != "" else "new", kind if took == null or took == "" else took, i * DT]
				_look(mock.position + Vector3(0, 0.62, -0.1), yaw, 13.0, 5.4)
				images.append(await _capture(cell))
				if OS.has_environment("LOG"):
					var at := func(bone: String) -> Vector3: return rider.hero.global_transform * rider.hero.bone_position(bone)
					var back: Vector3 = (at.call("chest") - at.call("hips")).normalized()
					print("%s %.2f down %.2f up %.2f trunk %3.0f from upright, hips %.2f head %.2f hands %.2f %.2f knees %.2f %.2f" % [kind, i * DT, rider._fall_down, rider._fall_up,
							rad_to_deg(back.angle_to(Vector3.UP)), at.call("hips").y, at.call("head").y, at.call("hand.L").y, at.call("hand.R").y, at.call("shin.L").y, at.call("shin.R").y])
			rider.free()
			mock.state = 0
	var sheet := _grid(images, 10)
	var out := OS.get_environment("SHOT")
	if out.ends_with(".jpg"):
		sheet.save_jpg(out, 0.88)
	else:
		sheet.save_png(out)
	quit()


## Sixty falls of each sort through the whole rider, timing only what fall.gd does in them.
func _cost() -> void:
	var mock := MockSkater.new()
	mock.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	root.add_child(mock)
	var folder := RiderVisual.skate_dir
	for dir: String in ["res://none/", folder]:
		RiderVisual.skate_dir = dir
		var spent := 0
		var steps := 0
		var taken := 0
		for n in 24:
			mock.reset()
			mock.position = Vector3.ZERO
			mock.velocity = Vector3(0, 0, -9)
			var rider := RiderVisual.new()
			root.add_child(rider)
			rider.setup(mock)
			rider.set_process(false)
			rider.set_meta("force", ["dive", "roll", "hip", "seat"][n % 4])
			for i in 60:
				rider.step(DT)
			mock.state = 6
			mock.bail_t = 1.5
			rider.step(DT)
			var faller: RefCounted = rider._faller
			taken += int(faller.get("take") != "")
			var at := Vector3.ZERO
			for i in 108: # the going down, at two ticks a picture as the game runs it
				var t0 := Time.get_ticks_usec()
				faller.step(DT * 2.0, clampf(i / 60.0, 0.0, 1.0), 0.0, at, 0.0, Vector3.UP, Vector3(0, 0, -5), Transform3D.IDENTITY)
				spent += Time.get_ticks_usec() - t0
				at.z -= 5.0 * DT * 2.0
				steps += 1
			rider.free()
			mock.state = 0
		print("COST %s: %.3f ms a picture of falling (%d of 24 falls captured)" % ["planned" if dir != folder else "captured", spent / 1000.0 / steps, taken])
	RiderVisual.skate_dir = folder
	quit()
