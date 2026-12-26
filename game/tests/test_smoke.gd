extends SceneTree
## Impact smoke: a jab throws no cloud, a heavy blow lays a ring on the floor, a finisher's dust is thin and short,
## nothing lasts, and every smoke and dust material is told where the skater is so that it opens round him.

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await process_frame


func _run() -> void:
	await process_frame
	root.get_node("Juice").process_mode = Node.PROCESS_MODE_DISABLED
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.0, 6.0), Vector3(0, 1.0, 0))
	cam.current = true
	var fx: GDScript = load("res://ai/fx.gd")
	var vfx: GDScript = load("res://look/vfx.gd")
	await wait(0.2)
	var hit := func() -> Node: return (fx.get("_hits") as Array)[fx.get("_hit_i")]
	var shown := func(n: Variant) -> bool: return n is GeometryInstance3D and (n as GeometryInstance3D).visible
	var clouded := func(h: Node) -> bool: return (h.get("_dust") as GPUParticles3D).visible and (h.get("_dust") as GPUParticles3D).emitting

	fx.call("impact", Vector3(0, 1.2, 0), Vector3.RIGHT, Color.WHITE, 0.5)
	var h: Node = hit.call()
	check(not clouded.call(h) and not shown.call(h.get("_ring")), "a jab: sparks and water, no cloud and no ring")
	check((h.get("_sparks") as GPUParticles3D).emitting, "a jab throws sparks")
	await wait(0.1)
	fx.call("impact", Vector3(0, 1.2, 0), Vector3.RIGHT, Color.WHITE, 1.0)
	h = hit.call()
	check(not clouded.call(h) and shown.call(h.get("_ring")), "a heavy blow: a ring on the floor and no cloud")
	check(shown.call(h.get("_ring")) and (h.get("_ring") as Node3D).global_position.y < 0.1, "the ring lies on the street")
	await wait(0.4)
	check(not shown.call(h.get("_ring")), "and is gone within 0.4 s")

	var man := Node3D.new()
	root.add_child(man)
	fx.call("ko", man, 1.8)
	h = hit.call()
	var dust := h.get("_dust") as GPUParticles3D
	check(clouded.call(h) and dust.lifetime <= 0.35 and dust.global_position.y < 0.3, "a finisher's dust is low and short")
	check(float(((dust.draw_pass_1 as QuadMesh).material as ShaderMaterial).get_shader_parameter("dense")) <= 0.31, "and half as thick as it was")

	vfx.call("burst", Vector3.ZERO, "bail_dust")
	vfx.call("burst", Vector3.ZERO, "scuff")
	var at := Vector4(0, -0.5, -5, 0.95)
	vfx.call("shield", at)
	var told: Array = [vfx.get("_vapour")]
	var blasts: Dictionary = (load("res://ai/blast.gd") as GDScript).get("_mats")
	for m: ShaderMaterial in blasts.values():
		if m.shader.resource_path.ends_with("/smoke.gdshader"):
			told.append(m)
	check(told.size() > 3 and told.all(func(m: Variant) -> bool: return m is ShaderMaterial and m.get_shader_parameter("hero") == at), "all smoke and dust opens round the skater")
	for path: String in ["res://assets/tex/vfx/smoke.gdshader", "res://look/shaders/puff.gdshader"]:
		check((load(path) as Shader).code.contains("uniform vec4 hero"), path + " fades in front of him")
	print("test_smoke: ", "OK" if fails == 0 else "%d failure(s)" % fails)
	quit(1 if fails else 0)
