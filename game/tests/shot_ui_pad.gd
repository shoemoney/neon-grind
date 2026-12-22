extends SceneTree
## Plays the game with a real gamepad: tests/virtual_pad.py makes an Xbox pad in the kernel, so every press goes
## through the driver, SDL and Godot like one from a hand. Title to play, tricks, bash, boost, map, shop, photo mode,
## rebinding, unplug and replug. Prints PAD ok / PAD FAIL per step and saves a picture of each.
## Run on a machine with /dev/uinput writable: RES=1280x720 SDL_JOYSTICK_LINUX_CLASSIC=1 SDL_LINUX_JOYSTICK_CLASSIC=1 tools/shot.sh res://tests/shot_ui_pad.gd DIR/last.png OUTDIR=DIR
## (the two variables make SDL read /dev/input/js*, which needs no group membership)

const AIR := 1

var G: Node
var main: Node
var menus: Node
var hud: Node
var sk: Node3D
var Kit: GDScript
var dir := ""
var pipe: FileAccess
var n := 0
var fails := 0
var heard: Dictionary = {}
var _log: FileAccess


func _initialize() -> void:
	change_scene_to_file("res://main.tscn")
	_go.call_deferred()


func say(line: String) -> void:
	pipe.store_line(line)
	pipe.flush()
	OS.delay_msec(12) # through the kernel and back


func rest(sec: float) -> void:
	var until := Time.get_ticks_msec() + int(sec * 1000.0)
	await process_frame
	while Time.get_ticks_msec() < until:
		await process_frame


func tap(button: String, hold: float = 0.05, after: float = 0.12) -> void:
	say("press " + button)
	await rest(hold)
	say("release " + button)
	await rest(after)


func hat(x: int, y: int) -> void:
	say("axis hx %d" % x if x != 0 else "axis hy %d" % y)
	await rest(0.05)
	say("axis hx 0" if x != 0 else "axis hy 0")
	await rest(0.12)


## Printed, and kept beside the pictures.
func note(line: String) -> void:
	print(line)
	_log.store_line(line)
	_log.flush()


func check(ok: bool, what: String) -> void:
	n += 1
	fails += int(not ok)
	note("PAD %s %02d %s" % ["ok  " if ok else "FAIL", n, what])
	if DisplayServer.get_name() == "headless": # the pad works without a screen: presses and answers only
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	img.save_jpg("%s/%02d_%s.jpg" % [dir, n, what.left(38).to_lower().replace(" ", "_").replace(":", "").replace(",", "").replace("/", "")], 0.9)


## Down the page with the d-pad until `id` is chosen.
func walk(id: String) -> bool:
	for i in menus.items.size() + 1:
		if menus.selected_id() == id:
			return true
		await hat(0, 1)
	return false


func ground() -> void:
	for i in 300:
		if sk.get("state") == 0:
			return
		await physics_frame


func plug() -> void:
	for i in 200:
		if not Input.get_connected_joypads().is_empty():
			break
		await rest(0.05)
	# SDL takes a stick's first report as its resting place; a real stick has trembled by now.
	for axis: String in ["lx", "ly", "rx", "ry"]:
		say("axis %s 0.05" % axis)
		await rest(0.05)
		say("axis %s 0" % axis)
	for axis: String in ["lt", "rt"]:
		say("axis %s 0.05" % axis)
		await rest(0.05)
		say("axis %s 0" % axis)
	await rest(0.1)


func _go() -> void:
	Kit = load("res://ui/ui_kit.gd")
	dir = OS.get_environment("OUTDIR")
	_log = FileAccess.open(dir + "/pad.log", FileAccess.WRITE)
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	G = root.get_node("G")
	G.save_enabled = false
	main = current_scene
	menus = main.get("menus")
	hud = main.get("hud")
	sk = main.get("skater")
	for s: String in ["attacked", "blasted"]:
		sk.connect(s, func() -> void: heard[s] = true)
	G.connect("trick_landed", func(t: String, _p: int) -> void: heard[t] = true)
	await rest(2.0)
	var made := OS.execute_with_pipe("python3", ["-u", ProjectSettings.globalize_path("res://tests/virtual_pad.py")])
	pipe = made.stdio
	await plug()
	await check(Input.get_connected_joypads().size() == 1 and Input.is_joy_known(0), "plugged in: %s" % Input.get_joy_name(0))
	await _menus_to_play()
	await _ride()
	await _pages()
	await _rebind()
	await _pull_it_out()
	note("PAD %d checks, %d failed" % [n, fails])
	say("quit")
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png(OS.get_environment("SHOT"))
	quit()


func _menus_to_play() -> void:
	await tap("a", 0.05, 0.5)
	await check(menus.page == "title" and Kit.using_pad, "A opens the title, prompts are pad buttons")
	await hat(0, 1)
	await hat(0, 1)
	await check(menus.sel == 2, "d-pad moves two rows")
	say("axis ly -1.0")
	await rest(0.05)
	say("axis ly 0")
	await rest(0.1)
	await check(menus.sel == 1, "stick moves one row back up")
	if ResourceLoader.exists(menus.INTRO):
		await walk("intro")
		await tap("a", 0.05, 7.0)
		await check(menus.page == "", "WATCH INTRO plays it, no page in the way")
		await tap("a", 0.05, 1.0)
		await check(menus.page == "title_press", "A skips it, straight to the title")
		await tap("a", 0.05, 0.5)
	await walk("new")
	await tap("a", 0.05, 0.5)
	await check(menus.page == "setup", "NEW GAME asks the setup questions")
	await tap("b", 0.05, 0.4)
	await check(menus.page == "title", "B goes back")
	await tap("a", 0.05, 0.4)
	await tap("a", 0.05, 1.6)
	await check(menus.page == "" and G.state == "play", "START SKATING starts the game")
	await rest(1.6)
	await check(str(main.get("missions").active) == "m1", "first mission, objective drawn with pad buttons")


func _ride() -> void:
	main.get("missions").abort()
	G.missions_done = {"m1": true, "m2": true}
	G.money = 6000
	sk.call("teleport", Vector3(0, 0.3, 38), Vector3.FORWARD)
	say("axis ly -1.0")
	await rest(1.2)
	await check(float(sk.get("speed")) > 4.0, "left stick up pushes: %.1f m/s" % float(sk.get("speed")))
	say("axis lx 0.6")
	await rest(0.4)
	say("axis lx 0")
	await tap("a", 0.35, 0.12)
	await check(sk.get("state") == AIR, "A held and let go ollies")
	await tap("x", 0.05, 0.12)
	await check(str(sk.get("flip_kind")) != "", "X flips the board: %s" % sk.get("flip_kind"))
	await ground()
	await rest(0.4)
	await tap("a", 0.35, 0.08)
	say("press b")
	await rest(0.2)
	await check(str(sk.get("grab_kind")) != "", "B held in the air grabs: %s" % sk.get("grab_kind"))
	say("release b")
	await ground()
	await rest(0.5)
	G.call("add_special", 1.0)
	var before := float(sk.get("speed"))
	say("axis rt 1.0")
	var boosted := 0
	var until := Time.get_ticks_msec() + 700
	while Time.get_ticks_msec() < until: # every frame: he may ride into something before the time is up
		await process_frame
		boosted += int(sk.get("boosting") == true)
	await check(boosted > 5, "right trigger boosts: %.1f to %.1f m/s, %d frames, then state %s bail %.1f" % [before, float(sk.get("speed")), boosted, sk.get("state"), float(sk.get("bail_t"))])
	say("axis rt 0")
	say("axis ly 0")
	await ground()
	heard.erase("attacked")
	await tap("b", 0.05, 0.1)
	await check(heard.has("attacked"), "B tapped on the ground bashes")
	say("axis lt 1.0")
	await rest(0.15)
	say("axis lt 0")
	await check(heard.has("blasted"), "left trigger throws a coin")
	G.call("add_special", 1.0)
	await ground() # he rides blind here and may have crashed: nothing starts while he lies there
	var began := int(sk.get("state"))
	await tap("lb", 0.05, 0.4)
	await check(sk.get("overclock") == true, "LB starts Overclock: state %d, then %s, meter %.2f" % [began, sk.get("state"), G.special])
	await rest(0.5)
	var rig: Node3D = main.get("rig")
	# Out of a quarter pipe the camera has a view of its own; the stick is for rolling.
	note("PAD      half a second after LB: state %s vert %s, vert view %.2f" % [sk.get("state"), sk.get("vert"), float(rig.get("_vert_w"))])
	for i in 600:
		if sk.get("state") == 0 and not sk.get("vert") and float(rig.get("_vert_w")) < 0.01:
			break
		await physics_frame
	var way: Vector3 = -G.camera.global_basis.z
	var orbit := float(rig.get("_orbit_yaw"))
	say("axis rx 1.0")
	await rest(0.5)
	say("axis rx 0")
	await check(rad_to_deg(way.angle_to(-G.camera.global_basis.z)) > 8.0, "right stick turns the camera: %.0f degrees, stick asked for %.0f, state %s vert %s" % [rad_to_deg(way.angle_to(-G.camera.global_basis.z)), rad_to_deg(angle_difference(orbit, float(rig.get("_orbit_yaw")))), sk.get("state"), sk.get("vert")])
	# Keyboard and back, in the middle of play.
	var e := InputEventKey.new()
	e.physical_keycode = KEY_F9
	e.pressed = true
	G.call("add_special", 1.0)
	G.emit_signal("mission_started", "x", "Prompts")
	G.emit_signal("mission_objective", "Tag Razorback walls: hold [C] / (L3) as you roll past", -1.0)
	await tap("r3", 0.03, 0.05)
	hud.call("set_prompt", "interact", "Start: Blackout")
	await rest(0.5)
	await check(Kit.using_pad, "every prompt in play shows the pad")
	Input.parse_input_event(e)
	await process_frame
	await process_frame
	await check(not Kit.using_pad, "one key later they all show the keyboard")
	say("press r3")
	await process_frame
	await process_frame
	await check(Kit.using_pad, "one button later they all show the pad")
	say("release r3")
	hud.call("set_prompt", "", "")
	G.emit_signal("mission_objective", "", -1.0)


func _pages() -> void:
	await tap("back", 0.05, 0.5)
	await check(menus.page == "map" and G.state == "pause", "View opens the map")
	await tap("rb", 0.05, 0.3)
	await check(menus.map_tab == 1, "RB turns to the jobs")
	await tap("lb", 0.05, 0.3)
	say("axis rt 1.0")
	await rest(0.5)
	say("axis rt 0")
	say("axis rx 1.0")
	await rest(0.4)
	say("axis rx 0")
	await check(menus.view.map.zoom > 1.05, "right trigger zooms the map, right stick pans it")
	await tap("back", 0.05, 0.4)
	await check(menus.page == "", "View closes it again")
	await tap("start", 0.05, 0.5)
	await check(menus.page == "pause", "Menu pauses")
	await walk("shop")
	await tap("a", 0.05, 0.6)
	await check(menus.page == "shop", "A opens the shop")
	var cash: int = G.money
	await tap("a", 0.05, 0.4)
	await check(G.money < cash, "A buys the recommended upgrade: $%d to $%d" % [cash, G.money])
	await tap("b", 0.05, 0.4)
	await walk("photo")
	await tap("a", 0.05, 0.4)
	var yaw: float = menus.photo.yaw
	say("axis lx 1.0")
	await rest(0.5)
	say("axis lx 0")
	say("axis rt 1.0")
	await rest(0.3)
	say("axis rt 0")
	await check(menus.page == "photo" and absf(menus.photo.yaw - yaw) > 0.3, "photo mode: stick orbits, trigger zooms")
	await tap("a", 0.05, 0.6)
	await check(menus.photo.last_file != "" and FileAccess.file_exists(menus.photo.last_file), "A saves the photo")
	DirAccess.remove_absolute(menus.photo.last_file)
	await tap("b", 0.05, 0.4)
	await check(menus.page == "pause", "B leaves photo mode")


func _rebind() -> void:
	await walk("settings")
	await tap("a", 0.05, 0.3)
	for i in 3:
		await tap("rb", 0.05, 0.15)
	await walk("rebind")
	await tap("a", 0.05, 0.4)
	await walk("bind:flip")
	await tap("a", 0.05, 0.3)
	await check(menus.listening == "flip" and menus.bind_pad, "FLIP listens for a pad button")
	await tap("lb", 0.05, 0.3)
	await check(menus.listening == "" and menus.bind_note.contains("OVERCLOCK") or menus.bind_note.contains("Overclock"), "LB takes FLIP, Overclock takes X: %s" % menus.bind_note)
	await walk("bind_reset")
	await tap("a", 0.05, 0.3)
	await walk("bind:ollie")
	await tap("a", 0.05, 0.3)
	say("unplug")
	await rest(0.8)
	await check(menus.listening == "" and not Kit.using_pad, "unplugged while it listens: it stops and says why")
	say("plug")
	await plug()
	await check(Kit.using_pad, "plugged in again: pad prompts are back")
	await tap("start", 0.05, 0.5)
	await check(menus.page == "" and G.state == "play", "Menu goes straight back to the street")


func _pull_it_out() -> void:
	sk.call("teleport", Vector3(0, 0.3, 38), Vector3.FORWARD)
	say("axis ly -1.0")
	await rest(0.8)
	say("unplug")
	await rest(0.8)
	await check(menus.page == "pause" and G.state == "pause", "unplugged in a ride: the game pauses and says why")
	await check(Input.get_action_strength("fwd") == 0.0 and menus.sel == 0, "and nothing stays pressed (forward %.1f)" % Input.get_action_strength("fwd"))
	say("plug")
	await plug()
	await tap("a", 0.05, 0.5)
	await check(menus.page == "" and Kit.using_pad, "plug it in, press A, ride on")
