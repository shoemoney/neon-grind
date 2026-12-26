extends Node3D
## Boots the game: builds the world behind a loading screen, then wires title -> play.

const HEAL_AFTER := 4.0 ## seconds without a hit before he starts to recover
const HEAL_RATE := 8.0
const PUSH_GAP := 0.5 ## well under the shortest stroke of Skater._stride
const LoadLog := preload("res://core/load_log.gd")
const Swatches := preload("res://core/swatches.gd")
const Preload := preload("res://core/preload.gd")
const Prime := preload("res://core/prime.gd")
const Rehearsal := preload("res://core/rehearsal.gd")
const Shelf := preload("res://core/shelf.gd")
const Kit := preload("res://ui/ui_kit.gd")
const INTRO := "res://intro/intro.gd"
const INTRO_LIMIT := 90.0 ## seconds; an intro that never ends must not keep anybody from the title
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
signal intro_over

var swatches: Node3D
var ready_to_play := false
var warming := false ## the title is up and what only the street needs is still being made behind it
var _leaving := false
var _last_hp := 100.0
var pushes := 0 ## foot plants heard so far
var _push_wait := 0.0
var _foot_was_down := false
var _shop_hint := false
var _since_hit := 99.0
var _first := false ## a launch with nothing built yet: the bar has its own marks then
var _marks: Array[int] = [] ## tasks laid between the shaders of a first launch
var _breathed := 0 ## ms, the last picture the builder let through
var _city_share := 0.9 ## how much of the loading bar the building takes; the rest is the rehearsal

func _ready() -> void:
	get_tree().auto_accept_quit = false # leave() does it
	if OS.has_environment("NG_SMOKE"): # tools/smoke.sh: plays one visit and quits
		add_child((load("res://core/smoke.gd") as GDScript).new())
	var fresh := Swatches.first_launch() and DisplayServer.get_name() != "headless"
	var rehearse := OS.get_environment("NG_REHEARSE") == "1" # tests/bake_swatches.gd: play everything once, to see what it is made of
	_city_share = 0.45 if rehearse else 0.9
	var vsync := DisplayServer.window_get_vsync_mode()
	var steps := Engine.max_physics_steps_per_frame
	# loading counts in frames, so make them cheap: no waiting for the screen, no catching up on physics for a world
	# that stands still, and few pixels, for nobody sees them
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_physics_steps_per_frame = 1
	_first = fresh and OS.get_environment("NG_SWATCH") != "0"
	if DisplayServer.get_name() != "headless":
		add_child(Prime.new())
	menus = Menus.new()
	menus.name = "Menus"
	add_child(menus)
	menus.loader.quit_asked.connect(leave)
	await _step(0.05, "Wiring the neon", 0.02)
	if _leaving:
		return
	look = Look.new()
	look.name = "Look"
	add_child(look)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = 0.4
	await _step(0.2, "Pouring wet asphalt", 0.04) # draws the sky once, which settles what every material needs
	if _leaving:
		return
	# not a frame earlier: core/prime.gd says what loader threads did to the first picture
	if OS.get_environment("NG_PRELOAD") != "0":
		Preload.request()
	if _first:
		# All at once, so the threads have the whole line to work on. A Mac draws nothing until everything laid is ready,
		# so there they come in small batches.
		if OS.get_name() == "macOS" or OS.has_environment("NG_BATCH"):
			swatches = await Swatches.lay_out(self, func(done: int, all: int) -> void:
				menus.show_loading(lerpf(0.06, 0.14, float(done) / all), "First start only: mixing the paint, %d of %d" % [done, all])
				await get_tree().process_frame)
		else:
			menus.show_loading(0.06, "First start only: building shaders for your graphics card")
			await get_tree().process_frame
			# Four at a time, each with a mark behind it in the line of work. Where the package brings its shaders the laying is quick and the
			# driver has the work, elsewhere it is the other way round: the bar goes by both. Laid all at once it is no quicker.
			_marks.clear()
			swatches = await Swatches.lay_out(self, func(done: int, all: int) -> void:
				_show_shaders(float(done) / all, all / 4)
				await get_tree().process_frame
				_marks.append(WorkerThreadPool.add_task(OS.delay_usec.bind(1), true)), 4)
		if _leaving:
			return
		# Two pictures through the little camera first: they ask for the shaders of the sky's light and the lamps. Without
		# them a quarter is still missing when the line runs empty, and the city waits for it, standing still.
		for i in 2:
			await get_tree().process_frame
		if swatches.has_node(^"eye"):
			swatches.get_node(^"eye").queue_free()
		await _wait_for_compilers()
		if _leaving:
			return
	Preload.start_work()
	city = City.new()
	city.name = "City"
	add_child(city)
	G.city = city
	if DisplayServer.get_name() != "headless" and not rehearse:
		city.set("breathe", _breathe) # pictures between the parts of the city, and somebody to hear the window's cross
	await city.build()
	if _leaving:
		return
	LoadLog.mark("city built")
	var film := _wants_intro()
	# straight to the title: it comes first, and he looks at it while the rest is made
	var behind := not film and not rehearse and DisplayServer.get_name() != "headless" and OS.get_environment("NG_BEHIND") != "0" \
		and (OS.get_environment("NG_BEHIND") == "1" or not OS.has_environment("NG_NOSAVE")) \
		and not OS.has_environment("NG_AUTOSTART") and not OS.has_environment("NG_BENCH")
	if behind: # nobody sees the world yet, and its first picture costs seconds on a small card: paint it once, for the title
		get_viewport().disable_3d = true
	Preload.settle()
	await _step(0.65, "Waxing every ledge in Dallas", 0.74)
	if _leaving:
		return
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
	await _step(0.8, "Paying off the Razorbacks. Just kidding", 0.78)
	if _leaving:
		return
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
		Engine.max_physics_steps_per_frame = steps
		await Rehearsal.new().run(self, func(p: float, tip: String) -> void: menus.show_loading(_city_share + (0.95 - _city_share) * p, tip))
		Engine.max_physics_steps_per_frame = 1
	missions = Missions.new()
	missions.name = "Missions"
	add_child(missions)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	# the warm-up runs unseen: nothing to draw, and no waiting for what the swatches are still compiling
	get_viewport().disable_3d = true
	await _step(0.96 / _city_share, "Lacing up", 0.82)
	if _leaving:
		return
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
	await _warm_up(behind)
	if _leaving:
		return
	await rig.learn_city()
	if _leaving:
		return
	LoadLog.mark("city learned")
	DisplayServer.window_set_vsync_mode(vsync)
	Engine.max_physics_steps_per_frame = steps
	get_viewport().disable_3d = false
	if swatches and not behind: # behind the title it is laid one a picture, see _warm_behind()
		_finish_swatches()
		while Swatches.progress() < 1.0:
			await get_tree().process_frame
		if not film: # with the film, its first five seconds are a flat card: time enough for the compilers
			await _wait_for_swatches()
	look.apply_quality() # full resolution again
	ready_to_play = true
	LoadLog.mark("playable")
	menus.show_loading(1.0, "")
	if OS.has_environment("NG_BENCH"):
		G.missions_done = {"m1": true}
		_on_start(false)
		var bench: Node = load("res://core/bench.gd").new()
		add_child(bench)
	elif OS.has_environment("NG_AUTOSTART"):
		_on_start(OS.get_environment("NG_AUTOSTART") == "new")
	else:
		if film:
			await play_intro()
			if _leaving:
				return
			if Swatches.busy: # he skipped it
				await _wait_for_swatches()
				menus.show_loading(1.0, "")
		_to_title()
		if behind:
			_warm_behind()

## The bodies of the street, made behind the title a few milliseconds a frame. Whoever is quicker than that waits in _on_start().
func _warm_behind() -> void:
	warming = true
	await get_tree().create_timer(0.5, true, false, true).timeout # the page slides in first
	if swatches: # fights and whatever turns see-through, one a picture: each may hold the main thread
		await _finish_swatches(1)
		if _leaving:
			return
		LoadLog.mark("paint dry")
	await _warm_street(skater.global_position + Vector3(0, -60, -7), false)
	warming = false
	LoadLog.mark("all warm")

func _wait_warm() -> void:
	if not warming:
		return
	get_viewport().disable_3d = true # nothing to look at now: the frames it is waiting for come faster
	while warming:
		menus.show_loading(0.9 + 0.09 * (Swatches.progress() if swatches else 1.0), "Lacing up")
		await get_tree().process_frame
	get_viewport().disable_3d = false
	menus.show_loading(1.0, "")

## Without the film to hide behind, the bar stays up for what is left of a first launch: a few seconds now, or freezes
## in the first fight.
func _wait_for_swatches() -> void:
	menus.show_loading(0.96, "Last coat of paint")
	while Swatches.busy:
		await get_tree().process_frame

func _show_shaders(laid: float, all: int) -> void:
	var passed := 0
	for mark in _marks:
		if not WorkerThreadPool.is_task_completed(mark):
			break
		passed += 1
	var part := 0.3 * laid + 0.7 * minf(1.0, float(passed) / maxi(1, all))
	menus.show_loading(lerpf(0.06, 0.55, part * 0.98), "First start only: building shaders for your graphics card, %d %%" % roundi(part * 100.0))
	LoadLog.mark("bar %d" % roundi(part * 100.0))

## Every shader the swatches asked for is built on the other threads. A task of the lowest rank gets its turn when that line is
## empty. Building the city before then would only mean the main thread standing still in it, waiting for one shader after the other.
func _wait_for_compilers() -> void:
	var last := WorkerThreadPool.add_task(OS.delay_usec.bind(1))
	var began := Time.get_ticks_msec()
	var fps := Engine.max_fps
	Engine.max_fps = 20 # as fast as it can, the loading picture takes most of a thread, and on a small PC the compilers need it
	var all := _marks.size()
	while not WorkerThreadPool.is_task_completed(last) and Time.get_ticks_msec() < began + 240000 and not _leaving:
		_show_shaders(1.0, all)
		await get_tree().process_frame
	Engine.max_fps = fps
	if _leaving:
		return
	if WorkerThreadPool.is_task_completed(last):
		WorkerThreadPool.wait_for_task_completion(last)
	for mark in _marks:
		WorkerThreadPool.wait_for_task_completion(mark)
	_marks.clear()
	LoadLog.mark("shaders built: %d" % Swatches.built())

## The city calls this between its parts: a picture, if the last one is a while ago. A closing game builds no further.
func _breathe() -> void:
	if Time.get_ticks_msec() - _breathed < 50:
		return
	await get_tree().process_frame
	if _leaving:
		await intro_over # never comes: the builder rests until the game is gone
	_breathed = Time.get_ticks_msec()

## What only later moments need is compiled while the intro is up. Quit before it is done and the next launch counts
## as a first one again.
func _finish_swatches(each := 4) -> void:
	if await Swatches.lay_rest(swatches, each):
		Swatches.done()

func _wants_intro() -> bool:
	if OS.get_environment("NG_INTRO") == "1": # tests/shot_film.gd
		return ResourceLoader.exists(INTRO)
	if DisplayServer.get_name() == "headless" or not ResourceLoader.exists(INTRO):
		return false
	var script := load(INTRO) as GDScript
	return script != null and script.can_instantiate() and script.call("wanted") == true

## The opening film. Also behind WATCH INTRO on the title page: close the menus, await this, then _to_title().
## Whoever waits goes on in the frame it ends in, so its last picture runs into the title's first.
func play_intro(which: String = INTRO) -> void:
	if not ResourceLoader.exists(which):
		return
	await _wait_warm()
	var intro: Node = (load(which) as GDScript).new()
	skater.set_input_enabled(false)
	hud.visible = false
	G.settings["intro_seen"] = true # before it plays: if it ever fails, it fails once
	G.save_game()
	add_child(intro)
	intro.connect("finished", intro_over.emit, CONNECT_ONE_SHOT)
	var watch := get_tree().create_timer(INTRO_LIMIT, false)
	watch.timeout.connect(intro_over.emit)
	intro.call("play")
	await intro_over
	watch.timeout.disconnect(intro_over.emit)
	if is_instance_valid(intro) and not intro.is_queued_for_deletion():
		intro.queue_free()

## Draws every enemy and effect once behind the loading screen, so shaders and models never hitch in play.
func _warm_up(behind := false) -> void:
	rig.follow()
	for i in 3:
		await get_tree().process_frame
	await _make_outfits()
	if _leaving:
		return
	LoadLog.mark("outfits")
	if behind:
		for mood: String in ["chase", "overclock", "boss", "play"]:
			look.set_mood(mood)
			await get_tree().process_frame
	else:
		await _warm_street(skater.global_position + Vector3(0, 0.2, -7), true)
	LoadLog.mark("moods, props")
	await menus.warm_up()
	LoadLog.mark("menus warm")

## Outfit.warm() with a picture now and then; the second call on a first start finds everything made.
func _make_outfits() -> void:
	Shelf.take()
	var outfits: Script = Outfit
	if DisplayServer.get_name() != "headless":
		outfits.set("breathe", _breathe)
	await outfits.call("warm")
	outfits.set("breathe", Callable())
	if DisplayServer.get_name() != "headless":
		await (load("res://ai/gear.gd") as GDScript).call("warm", _breathe) # what the crew carries, or it costs a frame when a man walks in
	if not _leaving:
		Shelf.put()

func _warm_street(ahead: Vector3, moods: bool) -> void:
	var held: Array = []
	if not moods: # a few milliseconds of files a frame: Crowd.warm_up() and Missions.warm_up() then find them all in memory
		var since := Time.get_ticks_msec()
		for path: String in Preload.for_the_street():
			held.append(load(path))
			if Time.get_ticks_msec() - since > 6:
				await get_tree().process_frame
				since = Time.get_ticks_msec()
		LoadLog.mark("files")
	await visual.warm_clips() # the first use of each would cost up to 12 ms in the middle of a trick
	LoadLog.mark("clips")
	await Moves.warm(self) # the captured moves, when they are there
	LoadLog.mark("moves")
	await Kit.warm_glyphs(self)
	LoadLog.mark("clips, glyphs")
	await Crowd.warm_up(self, ahead) # models, motion clips and a shelf of finished bodies
	for i in (1 if moods else 6): # behind the title one a frame
		crowd.spawn_wave("thug", 6 if moods else 1, ahead + Vector3(0, 0, -3), 4.0, "warm")
		if not moods:
			await get_tree().process_frame
	for kind in VFX.KINDS:
		VFX.burst(ahead + Vector3.UP, kind)
	(load("res://ai/fx.gd") as GDScript).call("warm", ahead + Vector3.UP)
	combat.fire_enemy(ahead + Vector3(-3, 1, 0), ahead + Vector3(3, 1, -20), 0.0, 40.0, Color("ff2e88"))
	LoadLog.mark("crowd warm")
	var props := missions.warm_up(ahead)
	LoadLog.mark("props")
	var sparks := VFX.sparks(self, Color(1.0, 0.7, 0.3))
	sparks.global_position = ahead
	sparks.emitting = true
	for mood: String in ["chase", "overclock", "boss", "play"]:
		if moods:
			look.set_mood(mood)
		for i in 5:
			await get_tree().process_frame
	sparks.queue_free()
	props.queue_free()
	crowd.clear("warm")
	VFX.clear()
	(load("res://ai/fx.gd") as GDScript).call("clear")
	for i in 3:
		await get_tree().process_frame

func _step(p: float, tip: String, first: float) -> void:
	LoadLog.mark("before: " + tip)
	menus.show_loading(first if _first else p * _city_share, tip)
	await get_tree().process_frame
	await get_tree().process_frame
	LoadLog.mark("drawn")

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
	await _wait_warm()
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
		await get_tree().create_timer(0.8, false).timeout # a pause in the first second must not lose him the tutorial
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
	Juice.set_slow(0.25, "slam")
	await get_tree().create_timer(0.7, true, false, true).timeout
	Juice.set_slow(1.0, "slam")
	if G.state == "title":
		return # he quit while going down: no page and no bill there
	if checkpoint:
		if missions.restarting():
			missions.retry() # straight back to the checkpoint: no page, no bill
		return
	if G.hp > 0.0:
		return # the tutorial, or a restart from the pause menu, has him up already
	if missions.lost_down:
		missions.lost_down = false
		_up_for_results()
		return
	G.add_money(-int(G.money * Missions.HOSPITAL))
	skater.set_input_enabled(false)
	menus.show_down()

## Down and the mission lost for good: no page of his own, MISSION FAILED is the one he gets and RETRY is on it. He is
## up where he last rolled before it opens. No change of state here: "play" would read as turning the retry down.
func _up_for_results() -> void:
	missions.hot.lose()
	G.hp = G.max_hp
	G.hp_changed.emit(G.hp, G.max_hp)
	G.last_hit_by = ""
	var ground: Variant = skater.get("_safe_pos")
	skater.teleport(ground if ground is Vector3 else _mark("spawn", Vector3(0, 0.3, 38)), skater.heading)
	skater.set_input_enabled(true)
	missions.disarm_ring()
	var waiting: Dictionary = menus.get("_queued_results")
	if not waiting.is_empty(): # it was ready while he lay there
		menus.set("_queued_results", {})
		menus.show_results(waiting)

func _on_overclock(on: bool) -> void:
	look.set_mood("overclock" if on else ("chase" if G.heat >= 2.0 else "play"))
	Sfx.set_muffled(on)

func _on_heat(level: int) -> void:
	if not skater.overclock and G.state == "play":
		look.set_mood("chase" if level >= 2 else "play")

func _on_hp(hp: float, _max_hp: float) -> void:
	if hp < _last_hp:
		_since_hit = 0.0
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

## One scuff each time the pushing foot meets the ground; a leg cannot come round faster than PUSH_GAP.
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
	Sfx.set_loop("riot_crowd", 0.3 if G.state == "play" and G.heat >= 3.0 else 0.0)
	Sfx.set_loop("boost_loop", 0.5 if G.state == "play" and skater.boosting else 0.0)
	_foot_down(delta)
	var fighting := G.state != "play" or G.heat >= 3.0 or (combat != null and not combat.threats.is_empty())
	Sfx.set_intensity(1.0 if fighting else 0.35 + 0.15 * G.heat + skater.speed / 30.0)
	look.set_speed(clampf((skater.speed - 9.0) / 9.0, 0.0, 1.0) if G.state == "play" else 0.0)

## The one way out: the window's cross and QUIT in the menu both come here. Godot 4.7 can hang for ever when it is closed
## while shaders are still waiting to be compiled, so ask for no more and let the line run empty first.
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	G.save_game()
	if menus and menus.loader.visible:
		menus.loader.closing()
	get_viewport().disable_3d = true # nothing new to compile
	Swatches.drop()
	Preload.drop()
	_hush()
	var last := WorkerThreadPool.add_task(OS.delay_usec.bind(1)) # low priority: its turn comes when the line is empty
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() < began + (150 if WorkerThreadPool.is_task_completed(last) else 5000): # 150: the mixer lets go of the sounds
		await get_tree().process_frame
	if WorkerThreadPool.is_task_completed(last):
		WorkerThreadPool.wait_for_task_completion(last)
		# On some Macs Core Audio takes 30 s to let go of the sound device, with the window still up. All is saved: end there and then.
		if OS.get_name() != "macOS" or OS.has_environment("NG_SMOKE"): # tools/smoke.sh reads the exit code
			get_tree().quit()
			return
	OS.kill(OS.get_process_id()) # saved already; better than a window that never closes

## A sound that is still in the mixer when the engine ends stays behind, and its file with it. Nothing may start another one.
func _hush() -> void:
	set_process(false)
	get_tree().paused = true
	Sfx.process_mode = Node.PROCESS_MODE_DISABLED
	for kind: String in ["AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D"]:
		for player: Node in get_tree().root.find_children("*", kind, true, false):
			player.call("stop")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and ready_to_play and G.state == "play" and not OS.has_environment("NG_NOSAVE"):
		menus.open_pause()
