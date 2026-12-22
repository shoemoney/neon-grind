extends Node3D
## Boots the game: builds the world behind a loading screen, then wires title -> play.

const PRESENT := preload("res://assets/tex/logo.png")

var look: Look
var city: City
var skater: Skater
var visual: RiderVisual
var rig: CameraRig
var crowd: Crowd
var traffic: Traffic
var combat: Combat
var missions: Missions
var hud: Hud
var menus: Menus
var ready_to_play := false
var _last_hp := 100.0
var _last_push := 0.0
var _shop_hint := false

func _ready() -> void:
	menus = Menus.new()
	menus.name = "Menus"
	add_child(menus)
	await _step(0.05, "Wiring the neon")
	look = Look.new()
	look.name = "Look"
	add_child(look)
	await _step(0.2, "Pouring wet asphalt")
	city = City.new()
	city.name = "City"
	add_child(city)
	G.city = city
	city.build()
	await _step(0.65, "Waxing every ledge in Dallas")
	skater = Skater.new()
	skater.name = "Skater"
	add_child(skater)
	G.player = skater
	visual = RiderVisual.new()
	visual.name = "RiderVisual"
	add_child(visual)
	visual.setup(skater)
	if look.has_method("hero_light"):
		look.hero_light(visual)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	if rig.has_method("setup"):
		rig.call("setup", skater)
	await _step(0.8, "Paying off the Razorbacks. Just kidding")
	traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	crowd = Crowd.new()
	crowd.name = "Crowd"
	add_child(crowd)
	combat = Combat.new()
	combat.name = "Combat"
	add_child(combat)
	missions = Missions.new()
	missions.name = "Missions"
	add_child(missions)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	await _step(0.95, "Lacing up")
	menus.start_game.connect(_on_start)
	menus.resume.connect(func() -> void: G.set_state("play"))
	menus.restart.connect(_respawn)
	menus.quit_title.connect(_to_title)
	G.player_down.connect(_on_player_down)
	G.overclock_changed.connect(_on_overclock)
	G.heat_changed.connect(_on_heat)
	G.hp_changed.connect(_on_hp)
	skater.teleport(_mark("spawn", Vector3(0, 0.3, 38)), Vector3.FORWARD)
	await _warm_up()
	ready_to_play = true
	menus.show_loading(1.0, "")
	if OS.has_environment("NG_BENCH"):
		G.missions_done = {"m1": true}
		_on_start(false)
		var bench: Node = load("res://core/bench.gd").new()
		add_child(bench)
	elif OS.has_environment("NG_AUTOSTART"):
		_on_start(OS.get_environment("NG_AUTOSTART") == "new")
	else:
		_to_title()

## Draws every enemy and effect once behind the loading screen, so shaders and models never hitch in play.
func _warm_up() -> void:
	rig.follow()
	for i in 3:
		await get_tree().process_frame
	var ahead := skater.global_position + Vector3(0, 0.2, -7)
	var kinds: PackedStringArray = ["thug", "enforcer", "drone", "ped", "ped2", "boss"]
	for i in kinds.size():
		crowd.spawn(kinds[i], ahead + Vector3((i - 2.5) * 1.6, 0, 0), {"tag": "warm"})
	for variant: String in ["brawler", "pistol", "rider", "brute"]:
		crowd.spawn("thug", ahead + Vector3(randf_range(-4, 4), 0, -2), {"tag": "warm", "variant": variant})
	for kind: String in ["land", "coin", "explosion", "hit", "bail_dust", "ricochet", "cash", "spray"]:
		VFX.burst(ahead + Vector3.UP, kind)
	var sparks := VFX.sparks(self, Color(1.0, 0.7, 0.3))
	sparks.global_position = ahead
	sparks.emitting = true
	for mood: String in ["chase", "overclock", "boss", "play"]:
		look.set_mood(mood)
		for i in 5:
			await get_tree().process_frame
	sparks.queue_free()
	crowd.clear("warm")
	for i in 3:
		await get_tree().process_frame

func _step(p: float, tip: String) -> void:
	menus.show_loading(p, tip)
	await get_tree().process_frame
	await get_tree().process_frame

func _mark(id: String, fallback: Vector3) -> Vector3:
	return city.marks.get(id, fallback)

func _to_title() -> void:
	G.set_state("title")
	skater.set_input_enabled(false)
	look.set_mood("title")
	Sfx.music("menu")
	hud.visible = false
	crowd.visible = false # fans crowd the hero otherwise
	rig.reveal(skater, 4.2, 1.5, 0.12)
	menus.show_title()

func _on_start(new_game: bool) -> void:
	if new_game:
		G.reset_progress()
	G.hp = G.max_hp
	G.hp_changed.emit(G.hp, G.max_hp)
	G.set_state("play")
	hud.visible = true
	crowd.visible = true
	look.set_mood("play")
	Sfx.music("skate")
	skater.teleport(_mark("spawn", Vector3(0, 0.3, 38)), Vector3.FORWARD)
	rig.follow()
	skater.set_input_enabled(true)
	if G.missions_done.is_empty():
		await get_tree().create_timer(0.8).timeout
		var first: Dictionary = missions.list()[0]
		if G.state == "play" and missions.active == "":
			missions.start(str(first["id"]))

func _respawn() -> void:
	G.hp = G.max_hp
	G.hp_changed.emit(G.hp, G.max_hp)
	G.heat = 0.0
	G.heat_changed.emit(0)
	crowd.clear("")
	G.set_state("play")
	var best := _mark("spawn", Vector3(0, 0.3, 38))
	for id: String in ["hq", "yard", "heights", "cut", "neon_row"]:
		var p := _mark(id, best)
		if p.distance_to(skater.global_position) < best.distance_to(skater.global_position):
			best = p
	skater.teleport(best, Vector3.FORWARD)
	skater.set_input_enabled(true)

func _on_player_down() -> void:
	skater.force_bail("slammed")
	Juice.shake(1.0)
	Juice.set_slow(0.25)
	await get_tree().create_timer(0.7, true, false, true).timeout
	Juice.set_slow(1.0)
	G.add_money(-int(G.money * 0.05))
	skater.set_input_enabled(false)
	menus.show_down()

func _on_overclock(on: bool) -> void:
	look.set_mood("overclock" if on else ("chase" if G.heat >= 2.0 else "play"))
	Sfx.set_muffled(on)

func _on_heat(level: int) -> void:
	if not skater.overclock and G.state == "play":
		look.set_mood("chase" if level >= 2 else "play")

func _on_hp(hp: float, _max_hp: float) -> void:
	if hp < _last_hp and hp > 0.0:
		look.flash_damage()
	_last_hp = hp

func _physics_process(delta: float) -> void:
	if G.state != "play" or skater == null:
		return
	if G.hp > 0.0 and G.hp < G.max_hp and G.heat < 1.0:
		G.heal(delta * 3.0)
	var at_shop := missions.active == "" and skater.global_position.distance_to(_mark("shop", Vector3(0, -99, 0))) < 4.0
	if at_shop and not _shop_hint:
		G.toast.emit("Hold %s: ShoeMoney's shop" % ("L3" if Input.get_connected_joypads().size() > 0 else "C"), "info")
	_shop_hint = at_shop
	if at_shop and Input.is_action_just_pressed("interact"):
		menus.open_shop()

func _process(_delta: float) -> void:
	if not ready_to_play:
		return
	var outside := 1.0 if G.state == "play" else (0.8 if G.state == "title" else 0.35)
	Sfx.set_loop("rain", 0.32 * outside)
	Sfx.set_loop("city", 0.28 * outside)
	Sfx.set_loop("boost_loop", 0.5 if G.state == "play" and skater.boosting else 0.0)
	if G.state == "play" and skater.push_phase > 0.0 and _last_push <= 0.0:
		Sfx.play("push", -8.0)
	elif skater.push_phase < _last_push - 0.5:
		Sfx.play("push", -8.0)
	_last_push = skater.push_phase
	var fighting := G.state != "play" or G.heat >= 3.0 or (combat != null and not combat.threats.is_empty())
	Sfx.set_intensity(1.0 if fighting else 0.35 + 0.15 * G.heat + skater.speed / 30.0)
	look.set_speed(clampf((skater.speed - 9.0) / 9.0, 0.0, 1.0) if G.state == "play" else 0.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		G.save_game()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and ready_to_play and G.state == "play" and not OS.has_environment("NG_NOSAVE"):
		menus.open_pause()
