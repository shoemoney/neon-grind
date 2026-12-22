extends Node3D
## Boots the game: builds the world behind a loading screen, then wires title -> play.

const HEAL_AFTER := 4.0 ## seconds without a hit before he starts to recover
const HEAL_RATE := 8.0
const PUSH_GAP := 0.45 ## a little under Skater.PUSH_PERIOD
const Rehearsal := preload("res://core/rehearsal.gd")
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
var pushes := 0 ## foot plants heard so far
var _push_wait := 0.0
var _foot_was_down := false
var _shop_hint := false
var _since_hit := 99.0
var _city_share := 0.9 ## how much of the loading bar the building takes; the rest is the rehearsal

func _ready() -> void:
	var fresh := Rehearsal.first_launch()
	var rehearse := DisplayServer.get_name() != "headless" or OS.has_environment("NG_REHEARSE")
	if OS.get_environment("NG_REHEARSE") == "0":
		rehearse = false
	_city_share = 0.45 if rehearse and fresh else (0.75 if rehearse else 0.9)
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
	if rehearse: # before anybody who counts, pays or talks is there to see it
		await Rehearsal.new().run(self, fresh, func(p: float, tip: String) -> void: menus.show_loading(_city_share + (0.95 - _city_share) * p, tip))
	missions = Missions.new()
	missions.name = "Missions"
	add_child(missions)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	await _step(0.96 / _city_share, "Lacing up")
	menus.start_game.connect(_on_start)
	menus.resume.connect(func() -> void: G.set_state("play"))
	menus.restart.connect(_respawn)
	menus.quit_title.connect(_to_title)
	G.game_state_changed.connect(_on_state)
	G.player_down.connect(_on_player_down)
	G.overclock_changed.connect(_on_overclock)
	G.heat_changed.connect(_on_heat)
	G.hp_changed.connect(_on_hp)
	skater.teleport(_mark("spawn", Vector3(0, 0.3, 38)), Vector3.FORWARD)
	await _warm_up()
	if rehearse and DisplayServer.get_name() != "headless":
		Rehearsal.done()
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
	Outfit.warm()
	var ahead := skater.global_position + Vector3(0, 0.2, -7)
	await Crowd.warm_up(self, ahead) # models, motion clips and a shelf of finished bodies
	crowd.spawn_wave("thug", 6, ahead + Vector3(0, 0, -3), 4.0, "warm")
	for kind in VFX.KINDS:
		VFX.burst(ahead + Vector3.UP, kind)
	combat.fire_enemy(ahead + Vector3(-3, 1, 0), ahead + Vector3(3, 1, -20), 0.0, 40.0, Color("ff2e88"))
	var props := missions.warm_up(ahead)
	var sparks := VFX.sparks(self, Color(1.0, 0.7, 0.3))
	sparks.global_position = ahead
	sparks.emitting = true
	for mood: String in ["chase", "overclock", "boss", "play"]:
		look.set_mood(mood)
		for i in 5:
			await get_tree().process_frame
	sparks.queue_free()
	props.queue_free()
	crowd.clear("warm")
	VFX.clear()
	for i in 3:
		await get_tree().process_frame
	await menus.warm_up()

func _step(p: float, tip: String) -> void:
	menus.show_loading(p * _city_share, tip)
	await get_tree().process_frame
	await get_tree().process_frame

func _mark(id: String, fallback: Vector3) -> Vector3:
	return city.marks.get(id, fallback)

func _to_title() -> void:
	G.set_state("title")
	missions.leave() # empties the pot before the heat goes, so it does not pay out
	combat.set("_heat_music", false) # or the end of the chase would start "cruise" over the title
	combat.call("_on_player_down") # calls the police off
	skater.set_input_enabled(false)
	look.set_mood("title")
	Sfx.music("menu")
	hud.visible = false
	crowd.visible = false # fans crowd the hero otherwise
	rig.reveal(skater, 4.2, 1.5, 0.12)
	menus.show_title()

func _on_start(new_game: bool) -> void:
	if new_game:
		missions.leave()
		(load("res://ai/boss.gd") as GDScript).call("reset_checkpoint")
		G.reset_progress()
		crowd.clear("raid")
		G.money_changed.emit(0, 0)
		G.special_changed.emit(0.0)
		G.heat_changed.emit(0)
		G.waypoint_changed.emit(false, Vector3.ZERO)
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
	missions.hot.lose()
	if missions.active != "":
		_recover()
		crowd.clear("police")
		missions.retry() # the last spot of a mission is its checkpoint
		return
	_recover()
	# raiders stay: a slam does not win a raid
	for tag: String in crowd.counts():
		if tag != "" and tag != "raid":
			crowd.clear(tag)
	if missions.score_district != "":
		var district := missions.score_district
		skater.teleport(_mark(Missions.DISTRICT_MARKS[district], Vector3(0, 0.3, 20)) + Vector3(7, 0.1, 0), Vector3.FORWARD)
		missions.score_attack(district) # the run starts over at its ring
	else:
		var ground: Variant = skater.get("_safe_pos") # where he last rolled, the spot R goes to as well
		skater.teleport(ground if ground is Vector3 else _mark("spawn", Vector3(0, 0.3, 38)), skater.heading)
	skater.set_input_enabled(true)
	missions.disarm_ring()

func _recover() -> void:
	G.hp = G.max_hp
	G.hp_changed.emit(G.hp, G.max_hp)
	missions.set("_last_heat", 0) # not a getaway
	G.last_hit_by = ""
	G.heat = 0.0
	G.heat_changed.emit(0)
	G.set_state("play")

## The mouse turns the camera in play and points in the menus. Bots and capture runs leave it alone.
func _on_state(st: String) -> void:
	if skater.use_virtual_input or OS.has_environment("NG_NOSAVE"):
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if st == "play" else Input.MOUSE_MODE_VISIBLE

func _on_player_down() -> void:
	var checkpoint := missions.restarting()
	skater.force_bail("slammed")
	Juice.shake(1.0)
	Juice.set_slow(0.25)
	await get_tree().create_timer(0.7, true, false, true).timeout
	Juice.set_slow(1.0)
	if checkpoint:
		if missions.restarting():
			missions.retry() # straight back to the checkpoint: no page, no bill
		return
	if G.hp > 0.0:
		return # the tutorial, or a restart from the pause menu, has him up already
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
	if hp < _last_hp:
		_since_hit = 0.0
	if hp < _last_hp and hp > 0.0 and not G.settings.get("reduce_flash", false):
		look.flash_damage()
	_last_hp = hp

func _physics_process(delta: float) -> void:
	if G.state != "play" or missions == null:
		return
	_since_hit += delta
	if G.hp > 0.0 and G.hp < G.max_hp and G.heat < 1.0 and _since_hit > HEAL_AFTER and not missions.boss_here():
		G.heal(delta * HEAL_RATE)
	var at_shop := missions.active == "" and skater.global_position.distance_to(_mark("shop", Vector3(0, -99, 0))) < 4.0
	if at_shop and not _shop_hint:
		G.toast.emit("Hold [C] / (L3): ShoeMoney's shop", "info")
	_shop_hint = at_shop
	if at_shop and Input.is_action_just_pressed("interact"):
		menus.open_shop()

## One scuff each time the pushing foot meets the ground. push_phase itself restarts many times a second
## while he hovers at cruising speed, and a leg cannot come round faster than PUSH_GAP.
func _foot_down(delta: float) -> void:
	_push_wait = maxf(0.0, _push_wait - delta)
	var down: bool = G.state == "play" and visual.is_push_planted()
	if down and not _foot_was_down and _push_wait <= 0.0:
		_push_wait = PUSH_GAP
		pushes += 1
		Sfx.play("push", -8.0)
	_foot_was_down = down

func _process(delta: float) -> void:
	if not ready_to_play:
		return
	var outside := 1.0 if G.state == "play" else (0.8 if G.state == "title" else 0.35)
	Sfx.set_loop("rain", 0.32 * outside)
	Sfx.set_loop("city", 0.28 * outside)
	Sfx.set_loop("boost_loop", 0.5 if G.state == "play" and skater.boosting else 0.0)
	_foot_down(delta)
	var fighting := G.state != "play" or G.heat >= 3.0 or (combat != null and not combat.threats.is_empty())
	Sfx.set_intensity(1.0 if fighting else 0.35 + 0.15 * G.heat + skater.speed / 30.0)
	look.set_speed(clampf((skater.speed - 9.0) / 9.0, 0.0, 1.0) if G.state == "play" else 0.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		G.save_game()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and ready_to_play and G.state == "play" and not OS.has_environment("NG_NOSAVE"):
		menus.open_pause()
