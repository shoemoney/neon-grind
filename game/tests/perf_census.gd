extends "res://tests/play.gd"
## What is drawn at one frozen moment, and by whom: every group is hidden in turn and the draw calls it gave back are
## counted, seen and shadow apart. The same seed and fixed steps give the same moment in an old copy of the game.
## Env: SCENES, AT = seconds into the scene, SHOT = a png of the frozen picture per scene (SHOT.<scene>.png).
##   godot --path . --resolution 1920x1080 --fixed-fps 60 --script res://tests/perf_census.gd


func _watch(name_: String, _seconds: float, _finish: float = 0.0) -> void:
	var at := float(OS.get_environment("AT")) if OS.has_environment("AT") else 4.0
	var now := 0.0
	while now < at:
		await process_frame
		now += 1.0 / 60.0
	paused = true
	driving = false
	for i in 4:
		await process_frame
	if OS.has_environment("SHOT"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s.%s.png" % [OS.get_environment("SHOT"), name_])
	var base := await _tally()
	print("CENSUS %s ALL seen=%d shadow=%d prims=%d objects=%d nodes=%d" % [name_, base[0], base[1], base[2], base[3], get_node_count()])
	var groups := _groups()
	for key: String in groups:
		var shown: Array = []
		for n: Variant in groups[key]:
			if is_instance_valid(n) and bool((n as Object).get("visible")):
				(n as Object).set("visible", false)
				shown.append(n)
		if shown.is_empty():
			continue
		var c := await _tally()
		for n: Object in shown:
			n.set("visible", true)
		if absi(base[0] - c[0]) > 1 or absi(base[1] - c[1]) > 1:
			print("CENSUS %s %-28s n=%d seen=%d shadow=%d prims=%d" % [name_, key, shown.size(), base[0] - c[0], base[1] - c[1], base[2] - c[2]])
	_people(name_)
	paused = false


func _tally() -> Array:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var v := root.get_viewport_rid()
	var out := []
	for info: int in [RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME]:
		out.append(RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, info))
		out.append(RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, info))
	out.append(RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	out.append(RenderingServer.viewport_get_render_info(v, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME))
	return out


func _groups() -> Dictionary:
	var out := {}
	var add := func(k: String, n: Node) -> void:
		if not "visible" in n:
			for c: Node in n.get_children():
				if "visible" in c:
					(out.get_or_add(k, []) as Array).append(c)
			return
		(out.get_or_add(k, []) as Array).append(n)
	for c: Node in main.get_children():
		if c != city and c != crowd:
			add.call("main/" + _label(c), c)
	for c: Node in city.get_children():
		add.call("city/" + _label(c), c)
	for c: Node in crowd.get_children():
		add.call("crowd/" + _label(c), c)
	for c: Node in root.get_children():
		if c != main:
			add.call("root/" + _label(c), c)
	for m: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if str(mi.name).begins_with("Worn_"):
			add.call("all/worn", mi)
		if mi.mesh != null and mi.mesh.get_aabb().get_longest_axis_size() < 0.6:
			add.call("all/small<0.6m", mi)
		var s := mi.get_parent()
		if s is Skeleton3D:
			add.call("all/skinned", mi)
		elif s is BoneAttachment3D:
			add.call("all/on_a_bone", mi)
	for m: Node in root.find_children("*", "MultiMeshInstance3D", true, false):
		add.call("all/multimesh", m)
	for l: Node in root.find_children("*", "Light3D", true, false):
		if not l is DirectionalLight3D:
			add.call("all/omni_spot_lights", l)
	return out


## A node's script or class, so that many of a kind make one row.
func _label(n: Node) -> String:
	var sc: Script = n.get_script()
	var k := sc.resource_path.get_file().get_basename() if sc and sc.resource_path != "" else ""
	if k == "":
		var nm := str(n.name)
		k = n.get_class() if nm.begins_with("@") else nm.rstrip("0123456789")
	return k


## Everybody on the street: how far from the lens, and how much is done for him.
func _people(name_: String) -> void:
	var cam := root.get_camera_3d()
	var rows := {}
	for h: Node in root.find_children("*", "Node3D", true, false):
		if not h is Humanoid:
			continue
		var v := h as Humanoid
		var d := v.global_position.distance_to(cam.global_position)
		var band := "0-8" if d < 8 else ("8-18" if d < 18 else ("18-35" if d < 35 else ("35-65" if d < 65 else "65+")))
		var seen := v.is_visible_in_tree()
		var live := v.can_process()
		var key := "%-6s %s %s manual=%s cheap=%s" % [band, "drawn " if seen else "hidden", "live " if live else "still", v.manual, v.get("cheap")]
		rows[key] = int(rows.get(key, 0)) + 1
	var keys := rows.keys()
	keys.sort()
	for k: String in keys:
		print("PEOPLE %s %s : %d" % [name_, k, rows[k]])
	var mods := root.find_children("*", "SkeletonModifier3D", true, false)
	var on := mods.filter(func(m: Node) -> bool: return (m as SkeletonModifier3D).active and (m.get_parent() as Node3D).is_visible_in_tree())
	var kinds := {}
	for m: Node in on:
		kinds[_label(m)] = int(kinds.get(_label(m), 0)) + 1
	print("PEOPLE %s modifiers active+drawn: %s" % [name_, kinds])
