extends SceneTree
## Renders every HUD state and menu page to $UIDIR over a stand-in city. Run: tools/shot.sh res://tests/shot_ui.gd out.png UIDIR=dir RES=WxH

var G: Node
var hud: CanvasLayer
var menus: CanvasLayer
var dir := ""
var suffix := ""
var world := Node3D.new()
var player: FakePlayer
var cam := Camera3D.new()


class FakePlayer extends Node3D:
	var state := 0
	var balance := 0.0
	var heading := Vector3(0, 0, -1)
	var flow := 2


class FakeMissions extends Node:
	var shop: GDScript = load("res://story/missions.gd")
	func list() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var rows := [["Homecoming", 500, Vector3(0, 0, 20)], ["Redecorate", 900, Vector3(20, 0, -100)], ["Drain Race", 1500, Vector3(-125, 0, -40)], ["Sky Tax", 2000, Vector3(60, 0, 0)], ["Repo Time", 2500, Vector3(116, 0, 116)], ["Tailgating", 3000, Vector3(14, 0, 80)], ["Special Delivery", 4000, Vector3(100, 0, -110)], ["The Baron", 10000, Vector3(130, 0, -135)]]
		for i in rows.size():
			out.append({"id": "m%d" % (i + 1), "title": rows[i][0], "blurb": "Their courier route runs down The Cut. Beat the clock and take the drain back.", "reward": rows[i][1], "done": i < 2, "unlocked": i < 3, "pos": rows[i][2]})
		return out
	func list_jobs() -> Array:
		return [{"id": "j1", "title": "Courier Run", "blurb": "Drop a package across The Cut before it cools.", "reward": 250, "pos": Vector3(-125, 0, 40)}, {"id": "j2", "title": "Noise Complaint", "blurb": "Clear the Razorbacks off the night market.", "reward": 400, "pos": Vector3(0, 0, -110)}]
	func legend_lines() -> Array:
		return [{"name": "The Loop", "district": "Diamond Plaza", "blurb": "One unbroken grind around the plaza.", "reward": 2000, "pos": Vector3(60, 7.5, 0)}]
	func reputation() -> Dictionary:
		return {"level": 4, "title": "Street Legend", "xp": 640, "next": 1000}
	func set_tint(_i: int) -> void:
		pass
	func list_tints() -> Array:
		var out: Array = []
		var colors := ["#19B5FF", "#3CFFB4", "#FFFFFF", "#8A6CFF", "#FF5A36", "#B6FF3C", "#FF6FD8", "#00E5D0"]
		for i in colors.size():
			out.append({"color": colors[i], "unlocked": i < 4, "current": i == 0})
		return out
	func shop_items() -> Array:
		return shop.call("shop_items")
	func buy(_id: String) -> bool:
		return false


class FakeCombat extends Node:
	var threats: Array[Dictionary] = []
	var ammo := 8
	var max_ammo := 12
	var aim_target: Node3D


class FakeNpc extends Node3D:
	var kind := "thug"


func _initialize() -> void:
	_run.call_deferred()


func _box(pos: Vector3, size: Vector3, color: Color, glow: float = 0.0) -> Node3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.35
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	world.add_child(m)
	return m


func _build_world() -> void:
	root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.03, 0.045, 0.09)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.42, 0.6)
	env.environment.glow_enabled = true
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	world.add_child(sun)
	_box(Vector3(0, -0.5, -40), Vector3(120, 1, 140), Color(0.07, 0.08, 0.12))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 36:
		var side := -1.0 if i % 2 == 0 else 1.0
		var h := rng.randf_range(5, 22)
		var z := -float(i / 2) * 5.0
		var x := side * rng.randf_range(10, 16)
		_box(Vector3(x, h * 0.5, z), Vector3(5, h, 4), Color(0.1, 0.12, 0.2))
		_box(Vector3(x - side * 2.6, rng.randf_range(2, h), z), Vector3(0.2, 0.5, 2.5), [Color("19b5ff"), Color("ff2e88"), Color("ffb020"), Color("eaf6ff")][rng.randi() % 4], 2.5)
	_box(Vector3(0, 0.5, -3), Vector3(0.15, 0.15, 14), Color("19b5ff"), 2.0)
	_box(Vector3(0, 1.4, 0), Vector3(0.5, 1.3, 0.35), Color(0.02, 0.02, 0.03))
	_box(Vector3(0, 2.2, 0), Vector3(0.3, 0.3, 0.3), Color(0.75, 0.55, 0.45))
	player = FakePlayer.new()
	player.position = Vector3(0, 0.6, 0)
	world.add_child(player)
	cam.position = Vector3(0, 3.2, 6.5)
	cam.fov = 70
	world.add_child(cam)
	cam.look_at(Vector3(0, 1.8, 0))
	cam.current = true
	for p: Vector3 in [Vector3(8, 0, -14), Vector3(-10, 0, -20), Vector3(14, 0, 4)]:
		var n := FakeNpc.new()
		n.position = p
		n.kind = "cop" if p.x > 10 else "thug"
		n.add_to_group("npcs")
		world.add_child(n)


## Wall clock after a few flushed frames: saving a PNG stalls one frame long enough to expire a timer on its own.
func wait(sec: float) -> void:
	for i in 3:
		await process_frame
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s/ui_%s%s.png" % [dir, name, suffix])


func _run() -> void:
	await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	dir = OS.get_environment("UIDIR")
	suffix = OS.get_environment("SUFFIX")
	var only := OS.get_environment("ONLY")
	_build_world()
	var missions := FakeMissions.new()
	missions.add_to_group("missions")
	root.add_child(missions)
	var combat := FakeCombat.new()
	combat.add_to_group("combat")
	root.add_child(combat)
	var target := FakeNpc.new()
	target.position = Vector3(3.2, 0.2, -6)
	world.add_child(target)
	combat.aim_target = target
	G.player = player
	G.camera = cam
	G.money = 2450
	G.best_combo = 48200
	G.total_score = 213900
	G.upgrades.pop = 2
	G.upgrades.speed = 5
	G.upgrades.armor = 1
	G.turf["Diamond Plaza"] = 1.0
	G.turf["The Cut"] = 0.4
	G.turf["Neon Row"] = 0.15
	if OS.has_environment("TEXT"):
		G.settings["text_size"] = int(OS.get_environment("TEXT"))
	menus = load("res://ui/menus.gd").new()
	hud = load("res://ui/hud.gd").new()
	root.add_child(hud)
	root.add_child(menus)
	await wait(0.4)
	preload("res://ui/ui_kit.gd").using_pad = OS.has_environment("PAD")

	G.set_state("play")
	G.hp_changed.emit(72, 100)
	G.special_changed.emit(1.0)
	# combo + waypoint + reticle
	G.waypoint_changed.emit(true, Vector3(-9, 0, -22))
	G.combo_updated.emit("Kickflip + 50-50 Grind + 360 Shove-It + Manual", 2850, 4)
	await wait(0.8)
	G.combo_updated.emit("Kickflip + 50-50 Grind + 360 Shove-It + Manual + Tre Flip", 3550, 5)
	await wait(0.45)
	await shot("hud_combo")
	if only == "quick":
		quit()
		return
	# grind balance, critical, off-screen waypoint, skitch prompt
	player.state = 2
	player.balance = 0.82
	G.waypoint_changed.emit(true, Vector3(90, 0, 30))
	hud.set_prompt("interact", "SKITCH")
	await wait(0.3)
	await shot("hud_grind")
	player.state = 0
	hud.set_prompt("", "")
	# mission
	G.waypoint_changed.emit(true, Vector3(2, 0, -40))
	G.combo_banked.emit(17750, "")
	await wait(0.4)
	await shot("hud_bank")
	await wait(1.0)
	G.mission_started.emit("m3", "Drain Race")
	G.mission_objective.emit("Skate The Cut and hit every Razorback checkpoint", 0.4)
	G.mission_timer.emit(64.3)
	G.add_money(900)
	G.toast.emit("GAP: Alley Oop  +$500", "good")
	await wait(0.6)
	await shot("hud_mission")
	# heat
	G.heat = 4.0
	G.heat_changed.emit(4)
	G.toast.emit("Nova Security is on you", "bad")
	G.overclock_changed.emit(true)
	G.subtitle.emit("NOVA", "Unregistered skateboard detected. Dismount and put your hands where the drone can see them.", 8.0)
	await wait(0.5)
	await shot("hud_heat")
	G.heat = 0.0
	G.overclock_changed.emit(false)
	# boss
	G.boss_hp.emit("Baron Voss", 0.62)
	G.subtitle.emit("VOSS", "You skate like a man with nothing left to lose. Allow me to help.", 8.0)
	G.combo_updated.emit("Indy + Heelflip + 540 Melon + Boardslide + Revert + Manual + Hardflip + Wallride + Skitch + Nosegrind + Method + Tre Flip", 12400, 14)
	await wait(0.6)
	await shot("hud_boss")
	await shot("hud_stack")
	G.combo_updated.emit("Kickflip + Diamond Drop + 50-50 + Kickflip + Payday Slide + 360 Kickflip", 9200, 7)
	G.toast.emit("LOGO 4 / 30", "good")
	await wait(0.35)
	await shot("hud_special")
	G.combo_lost.emit()
	await wait(0.18)
	await shot("hud_shatter")
	combat.threats = [{"pos": Vector3(30, 0, 0), "urgency": 1.0}, {"pos": Vector3(-25, 0, 12), "urgency": 0.2}, {"pos": Vector3(3, 0, 40), "urgency": 0.6}]
	await wait(0.3)
	await shot("hud_threats")
	combat.threats = []
	# quiet free skate: full HP hidden, overclock as a pip, a low balance arc
	hud.reset()
	G.boss_hp.emit("", -1.0)
	G.heat_changed.emit(0)
	G.hp_changed.emit(100, 100)
	G.special_changed.emit(1.0)
	hud._fight_t = 0.0
	player.state = 2
	player.balance = 0.3
	G.waypoint_changed.emit(true, Vector3(6, 0, -30))
	await wait(3.6)
	await shot("hud_free")
	player.state = 0
	# Legend Line card, a tip and the pad glyphs
	hud.reset()
	G.mission_objective.emit("Legend Line: Spawn Statement  grind 23/20 m  points 0/1", -1.0)
	G.mission_timer.emit(10.4)
	G.toast.emit("Legend Line: Spawn Statement  best 0, bronze at 3000", "info")
	G.combo_updated.emit("360 Shove-It + 50-50", 1242, 2)
	hud.hints.show_tip("skitch")
	await wait(0.6)
	await shot("hud_legend")
	G.mission_objective.emit("", -1.0)
	hud.hints.current = ""
	await wait(0.4)
	hud.hints.show_tip("level")
	G.subtitle.emit("DELLA", "They swing, you skate. Bash with [E] or tap it, and hold [C] / (L3) on a car.", 8.0)
	await wait(0.5)
	await shot("hud_level")
	hud.hints.current = ""
	# subtitle with pad glyphs
	hud.reset()
	G.heat_changed.emit(0)
	G.subtitle.emit("DELLA", "Manual keeps your combo breathing. Balance, baby, balance.", 8.0)
	preload("res://ui/ui_kit.gd").using_pad = true
	hud.set_prompt("interact", "SKITCH")
	G.special_changed.emit(1.0)
	await wait(0.5)
	await shot("hud_subtitle")
	preload("res://ui/ui_kit.gd").using_pad = OS.has_environment("PAD")
	hud.set_prompt("", "")

	G.set_state("play")
	menus.close_all()
	G.set_state("title")
	hud.visible = false
	menus.has_save_override = 1
	menus.show_title()
	await wait(0.4)
	await shot("title_press")
	menus.activate()
	await wait(0.4)
	await shot("title")
	menus.move(0, 1)
	menus.activate()
	await wait(0.4)
	await shot("confirm")
	menus.back()
	menus._push("setup")
	await wait(0.4)
	await shot("setup")
	menus.back()
	while menus.selected_id() != "howto":
		menus.move(0, 1)
	menus.activate()
	await wait(0.4)
	await shot("howto")

	menus.close_all()
	G.set_state("play")
	menus.open_pause()
	await wait(0.4)
	await shot("pause")
	for p: String in ["map", "shop", "howto", "settings"]:
		while menus.selected_id() != p:
			menus.move(0, 1)
		menus.activate()
		if p == "settings":
			menus.move(0, 1)
		await wait(0.4)
		await shot("tricks" if p == "howto" else p)
		if p == "settings":
			for tab in [1, 3, 4]:
				menus.set_tab(tab)
				menus.move(0, 1)
				await wait(0.4)
				await shot("settings_%d" % tab)
			menus.set_tab(3)
			menus.activate()
			await wait(0.4)
			await shot("binds")
			menus.back()
			menus.set_tab(0)
		if p == "map":
			menus.activate()
			await wait(0.4)
			await shot("mission")
			menus.back()
			menus.map_pick = menus.mission_rows[5]
			menus._push("mission")
			await wait(0.4)
			await shot("mission_locked")
			menus.back()
			menus.set_tab(1)
			await wait(0.4)
			await shot("map_jobs")
			menus.set_tab(0)
		menus.back()
	while menus.selected_id() != "photo":
		menus.move(0, 1)
	menus.activate()
	menus.photo.orbit(0.6, 0.1)
	await wait(0.4)
	await shot("photo")
	menus.back()
	menus.close_all()
	menus.show_results({"id": "m3", "title": "Drain Race", "success": true, "reward": 1500, "slammed": false, "combo": 8200})
	await wait(1.6)
	await shot("results")
	menus.close_all()
	menus.show_results({"id": "job_run", "title": "Run", "success": false, "reward": 0, "reason": "You bailed with the package"})
	await wait(1.2)
	await shot("job_failed")
	menus.close_all()
	G.set_state("play")
	menus.show_down()
	menus.down_cause = "Nova"
	menus.down_bill = 52
	await wait(1.0)
	await shot("slammed")
	menus.close_all()
	menus.show_loading(0.65, "Waxing every ledge in Dallas")
	await wait(0.3)
	await shot("loading")
	await shot("last")
	root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()
