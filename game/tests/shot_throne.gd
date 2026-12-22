extends "res://tests/play_boss.gd"
## Voss on his throne and the arena's props from close by, in the fight's own light:
## <out>/throne_1.png ... Swaps throne.glb in by itself while ai/boss.gd still builds the old one.
##   tools/shot.sh res://tests/shot_throne.gd out/t.png


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_basename()
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	await play_for(1.5)
	var throne: Node3D = boss.get("_throne")
	if throne.find_child("crest", true, false) == null:
		for c: Node in throne.get_children():
			if c is GeometryInstance3D:
				(c as Node3D).visible = false
		var model := (load("res://assets/models/throne.glb") as PackedScene).instantiate() as Node3D
		throne.add_child(model)
	var arena: Node3D = boss.get("arena")
	if arena.find_child("coupling_core", true, false) == null:
		var props := (load("res://assets/models/arena_props.glb") as PackedScene).instantiate() as Node3D
		var nodes: Array = arena.get("_nodes")
		for n: Node3D in nodes:
			for c: Node in n.get_children():
				if c is GeometryInstance3D:
					(c as Node3D).visible = false
			n.add_child(props.get_node("coupling").duplicate())
		for i in 3:
			var b := props.get_node("brazier").duplicate() as Node3D
			arena.add_child(b)
			b.global_position = center + Vector3(-3 + i * 3, 0, 6)
		props.free()
	await play_for(1.0)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 40.0
	var views: Array = [[0.0, 2.4, -8.5, 2.2], [5.6, 2.2, -5.6, 2.0], [-6.5, 1.2, -1.5, 1.8], [3.5, 3.4, 7.5, 2.0], [0.9, 2.7, -3.2, 2.1], [2.8, 0.7, -4.4, 0.4]]
	for i in views.size():
		await play_for(0.4)
		var b := boss.global_transform
		var v: Array = views[i]
		cam.look_at_from_position(b.origin + b.basis * Vector3(v[0], v[1] - 1.0, v[2]), b.origin + Vector3.UP * (v[3] - 0.6))
		cam.current = true
		await process_frame
		await save("%s_%d.png" % [out, i + 1])
	var spot: Vector3 = (arena.get("couplings") as PackedVector3Array)[0]
	cam.look_at_from_position(spot + (center - spot).normalized() * 3.4 + Vector3.UP * 1.4, spot + Vector3.UP * 0.6)
	await process_frame
	await save("%s_coupling.png" % out)
	cam.look_at_from_position(center + Vector3(0, 1.5, 9.5), center + Vector3(0, 0.3, 6))
	await process_frame
	await save("%s_brazier.png" % out)
	quit()
