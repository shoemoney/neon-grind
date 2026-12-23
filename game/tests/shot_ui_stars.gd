extends SceneTree
## The wanted stars in the real city, from 3.4 down to none at the game's own rate: a crop every half second.
## Run: RES=1280x720 tools/shot.sh res://tests/shot_ui_stars.gd DIR/last.png OUTDIR=DIR
var G: Node
func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()
func _go() -> void:
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	var main := current_scene
	G = root.get_node("G")
	G.save_enabled = false
	var dir := OS.get_environment("OUTDIR")
	await main.call("_on_start", true)
	await create_timer(1.5, true, false, true).timeout
	var combat := get_first_node_in_group("combat")
	combat.set_process(false)
	combat.set_physics_process(false)
	combat.set("_met", true)
	combat.set("unseen_t", 0.0)
	G.add_heat(3.4)
	await create_timer(2.5, true, false, true).timeout
	var last := Time.get_ticks_msec()
	var next := 0.0
	var t := 0.0
	var n := 0
	while t < 18.5:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_msec()
		var dt := (now - last) / 1000.0
		last = now
		t += dt
		combat.set("unseen_t", t)
		if t > 3.0 and G.heat > 0.0:
			G.add_heat(-0.25 * dt)
		if t >= next:
			next += 0.5
			var img := root.get_texture().get_image()
			img.convert(Image.FORMAT_RGB8)
			if n == 12: img.save_jpg("%s/full.jpg" % dir, 0.9)
			img.get_region(Rect2i(img.get_width() - 340, 0, 340, 120)).save_jpg("%s/s%02d.jpg" % [dir, n], 0.95)
			print("STAR %d t=%.2f heat=%.2f cool=%.2f" % [n, t, G.heat, combat.call("cooling")])
			n += 1
	quit()
