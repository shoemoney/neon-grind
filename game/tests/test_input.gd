extends SceneTree
## Real InputEvents through Input.parse_input_event into the running game: every action, every
## binding (keys, mouse buttons, pad buttons and sticks). No virtual_input anywhere.
## godot --headless --path . --script res://tests/test_input.gd

const GAME_ACTIONS: PackedStringArray = ["fwd", "back", "left", "right", "ollie", "flip", "grab", "grind", "boost", "overclock", "manual", "attack", "blast", "interact", "respawn", "pause", "map", "cam_left", "cam_right", "cam_up", "cam_down"]
const SPOT := Vector3(0, 0.3, 40)

var g: Node
var main: Node
var sk: CharacterBody3D
var rig: Node3D
var menus: Node
var fails := 0
var checks := 0
var signals_seen: Dictionary = {}


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		print("  FAIL: " + what)


func _run() -> void:
	g = root.get_node("G")
	g.set("save_enabled", false)
	while current_scene == null or not current_scene.get("ready_to_play"):
		await process_frame
	main = current_scene
	sk = main.get("skater")
	rig = main.get("rig")
	menus = main.get("menus")
	g.set("missions_done", {"m1": true})
	await main.call("_on_start", false)
	sk.connect("attacked", func() -> void: signals_seen["attacked"] = true)
	sk.connect("blasted", func() -> void: signals_seen["blasted"] = true)
	sk.connect("teleported", func() -> void: signals_seen["teleported"] = true)
	await frames(20)

	for action in GAME_ACTIONS:
		var events := InputMap.action_get_events(action)
		check(not events.is_empty(), "%s has bindings" % action)
		for binding in events:
			await try_binding(action, binding)
		print("%s: %d bindings" % [action, events.size()])

	await tap_between_ticks()
	await pad_bash()
	await clip_tricks()
	await held_into_balance()
	await mouse_look()
	await films()
	await him_in_menus()
	print("%d checks, %d failed" % [checks, fails])
	print("ALL PASS" if fails == 0 else "FAILED")
	quit(0 if fails == 0 else 1)


func key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


## Rolling on in place: the same few metres of plaza over and over, so nothing but balance can end it.
func manual_for(seconds: float) -> void:
	for i in int(seconds * 2.0):
		await frames(60)
		sk.global_position = SPOT


## W is down because he was pushing, D because he was turning: neither may tip what he starts next.
func held_into_balance() -> void:
	var w := key(KEY_W)
	var d := key(KEY_D)
	var l := key(KEY_L)
	var ctrl := key(KEY_CTRL)
	for i in 3:
		await reset()
		send(w, true)
		await frames(60)
		send(ctrl, true)
		await manual_for(3.0)
		check(int(sk.get("state")) == 3 and String(sk.get("manual_kind")) == "manual", "W held into a manual: still up after 3 s (state %d, balance %.2f)" % [sk.get("state"), sk.get("balance")])
		if i == 0:
			send(w, false)
			await frames(3)
			var was := float(sk.get("balance"))
			send(w, true)
			await frames(24)
			check(float(sk.get("balance")) > was + 0.05, "let go and pressed again, W tips the board forward (%.2f to %.2f)" % [was, sk.get("balance")])
		send(ctrl, false)
		send(w, false)
	await reset()
	sk.set("velocity", Vector3(0, 0, -8))
	send(w, true)
	await frames(6)
	send(ctrl, true)
	await manual_for(2.5)
	check(int(sk.get("state")) == 3 and String(sk.get("manual_kind")) == "nose", "W tapped into a nose manual and kept down: still up (%s, state %d)" % [sk.get("manual_kind"), sk.get("state")])
	send(ctrl, false)
	send(w, false)
	var loop: Object = null
	for r: Object in main.get("city").get("rails"):
		if loop == null or float(r.get("length")) > float(loop.get("length")):
			loop = r
	await reset()
	var along: Vector3 = loop.call("tangent", 20.0)
	sk.call("teleport", (loop.call("sample", 20.0) as Vector3) + Vector3.UP * 0.6, along)
	sk.call("launch", along * 9.0)
	send(d, true)
	send(l, true)
	await frames(360)
	check(int(sk.get("state")) == 2, "D held onto a rail: still grinding after 3 s (state %d, balance %.2f)" % [sk.get("state"), sk.get("balance")])
	send(d, false)
	await frames(3)
	var level := float(sk.get("balance"))
	send(d, true)
	await frames(24)
	check(float(sk.get("balance")) > level + 0.05, "let go and pressed again, D leans him right (%.2f to %.2f)" % [level, sk.get("balance")])
	send(d, false)
	send(l, false)


## Captured in play, free in every page and out of focus, and it turns the view. Needs a window.
func mouse_look() -> void:
	if DisplayServer.get_name() == "headless":
		print("mouse look: skipped, needs a window")
		return
	OS.unset_environment("NG_NOSAVE")
	var captured := func() -> bool: return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	await reset()
	g.call("set_state", "play")
	check(captured.call(), "mouse captured in play")
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(300, 0)
	Input.parse_input_event(move)
	await frames(6)
	check(absf(float(rig.get("_orbit_yaw"))) > 0.5, "moving it turns the view (%.2f)" % float(rig.get("_orbit_yaw")))
	for page: String in ["open_pause", "open_map", "open_shop", "show_down"]:
		menus.call(page)
		await frames(2)
		check(not captured.call(), "%s frees it" % page)
		menus.call("_resume")
		await frames(2)
		check(captured.call(), "and closing it takes it back")
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames(2)
	check(not captured.call() and String(g.get("state")) == "pause", "losing focus pauses and frees it")
	menus.call("_quit_to_title")
	await frames(2)
	check(not captured.call(), "quitting to the title frees it")
	OS.set_environment("NG_NOSAVE", "1")
	print("mouse look: done")


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func send(binding: InputEvent, down: bool) -> void:
	var e := binding.duplicate() as InputEvent
	e.device = 0
	if e is InputEventKey:
		e.pressed = down
	elif e is InputEventMouseButton:
		e.pressed = down
		e.position = Vector2(960, 540)
	elif e is InputEventJoypadButton:
		e.pressed = down
		e.pressure = 1.0 if down else 0.0
	elif e is InputEventJoypadMotion:
		e.axis_value = signf((binding as InputEventJoypadMotion).axis_value) if down else 0.0
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func reset() -> void:
	menus.call("close_all")
	g.call("set_state", "play")
	sk.call("set_input_enabled", true)
	sk.call("teleport", SPOT, Vector3.FORWARD)
	g.set("special", 1.0)
	g.set("hp", 100.0)
	rig.call("follow")
	await frames(60) # outlasts the attack and blast cooldowns
	signals_seen.clear()


func try_binding(action: String, binding: InputEvent) -> void:
	await reset()
	var name := "%s via %s" % [action, binding.as_text()]
	var from := sk.global_position
	var heading: Vector3 = sk.get("heading")
	if action == "back":
		sk.set("velocity", Vector3(0, 0, -7))
	send(binding, true)
	var pressed := Input.is_action_pressed(action)
	check(pressed, "%s: the action presses" % name)
	await frames(2)
	if not action in ["pause", "map"] and not action.begins_with("cam_"):
		check(float(sk.get("_now").get(action, 0.0)) > 0.3, "%s: the skater reads it" % name)
	match action:
		"fwd":
			await frames(60)
			check(sk.global_position.distance_to(from) > 1.0, "%s: skates" % name)
		"back":
			await frames(60)
			check(float(sk.get("speed")) < 4.0, "%s: brakes (%.1f)" % [name, sk.get("speed")])
		"left", "right":
			await frames(40)
			var turned := heading.signed_angle_to(sk.get("heading"), Vector3.UP)
			check(turned > 0.3 if action == "left" else turned < -0.3, "%s: turns (%.2f)" % [name, turned])
		"ollie":
			await frames(20)
			send(binding, false)
			await frames(12)
			check(int(sk.get("state")) == 1, "%s: pops on release" % name)
		"boost":
			await frames(60)
			check(sk.get("boosting") == true or float(g.get("special")) < 1.0, "%s: boosts" % name)
		"overclock":
			check(sk.get("overclock") == true, "%s: overclocks" % name)
		"manual":
			sk.set("velocity", Vector3(0, 0, -7))
			send(binding, false)
			await frames(2)
			send(binding, true)
			await frames(6)
			check(int(sk.get("state")) == 3, "%s: manuals" % name)
		"attack":
			check(signals_seen.has("attacked"), "%s: attacks" % name)
		"blast":
			check(signals_seen.has("blasted"), "%s: fires" % name)
		"flip", "grab":
			send(binding, false)
			sk.call("launch", Vector3(0, 9, -4))
			await frames(16)
			send(binding, true)
			await frames(4)
			check(String(sk.get(action + "_kind")) != "", "%s: does the trick" % name)
		"respawn":
			check(signals_seen.has("teleported"), "%s: respawns" % name)
		"pause", "map":
			await process_frame
			await process_frame
			check(String(g.get("state")) == "pause" and String(menus.get("page")) != "", "%s: opens a menu (%s %s)" % [name, g.get("state"), menus.get("page")])
		"cam_left", "cam_right":
			await frames(40)
			var yaw: float = rig.get("_orbit_yaw")
			check(yaw > 0.1 if action == "cam_left" else yaw < -0.1, "%s: orbits (%.2f)" % [name, yaw])
		"cam_up", "cam_down":
			await frames(40)
			check(absf(float(rig.get("_orbit_pitch"))) > 0.05, "%s: tilts" % name)
	send(binding, false)
	await frames(2)
	check(not Input.is_action_pressed(action), "%s: releases" % name)


## The pad has no attack button: a tap of B (grab) on the ground bashes; holding it does not.
func pad_bash() -> void:
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	await reset()
	send(b, true)
	await frames(8)
	check(not signals_seen.has("attacked"), "pad B: nothing until it is let go")
	send(b, false)
	await frames(4)
	check(signals_seen.has("attacked"), "pad B tap bashes on the ground")
	await reset()
	send(b, true)
	await frames(60)
	send(b, false)
	await frames(4)
	check(not signals_seen.has("attacked"), "pad B held is not a bash")
	await reset()
	sk.call("launch", Vector3(0, 9, -4))
	await frames(12)
	send(b, true)
	await frames(8)
	check(String(sk.get("grab_kind")) != "", "pad B in the air is still a grab")
	send(b, false)
	await frames(4)
	check(not signals_seen.has("attacked"), "and no bash in the air")


## The tricks that need two hands or a rolled stick, with real events: keyboard, then pad.
func clip_tricks() -> void:
	for pad: bool in [false, true]:
		var on := {}
		for action: String in ["ollie", "flip", "back", "left", "right"]:
			for binding in InputMap.action_get_events(action):
				if (binding is InputEventJoypadButton or binding is InputEventJoypadMotion) == pad and not on.has(action):
					on[action] = binding
		var who := "pad" if pad else "keys"
		for want: Array in [["no_comply", ""], ["boneless", "back"]]:
			await reset()
			sk.set("velocity", Vector3(0, 0, -6))
			send(on.ollie, true)
			await frames(8)
			if want[1] != "":
				send(on[want[1]], true)
			await frames(2)
			send(on.flip, true)
			await frames(6)
			send(on.flip, false)
			if want[1] != "":
				send(on[want[1]], false)
			await frames(24)
			check(sk.get("plant_kind") == want[0] and int(sk.get("state")) == 0, "%s: %s waits for the release (%s)" % [who, want[0], sk.get("plant_kind")])
			send(on.ollie, false)
			await frames(14)
			check(int(sk.get("state")) == 1 and sk.get("flip_kind") == want[0], "%s: %s (state %d, %s)" % [who, want[0], sk.get("state"), sk.get("flip_kind")])
		# the stick rolled from left to back, then flip; and back with flip, then the stick to the right
		for want: Array in [["fs_shove", "left", ""], ["bigspin", "", "right"]]:
			await reset()
			sk.call("launch", Vector3(0, 9, -4))
			await frames(8)
			if want[1] != "":
				send(on[want[1]], true)
				await frames(9)
				send(on[want[1]], false)
			send(on.back, true)
			await frames(1)
			send(on.flip, true)
			await frames(3)
			send(on.flip, false)
			send(on.back, false)
			if want[2] != "":
				send(on[want[2]], true)
			await frames(22)
			check(sk.get("flip_kind") == want[0], "%s: %s (%s)" % [who, want[0], sk.get("flip_kind")])
			if want[2] != "":
				send(on[want[2]], false)
			await frames(2)


## The pages of the title show him: his head and the logo on his chest are in the picture, and no row, plate or scrim is
## on them. Where a page fills the screen he is out of it altogether. Every size of screen and of text.
func him_in_menus() -> void:
	var was := root.size
	var view: Control = menus.get("view")
	main.call("_to_title")
	menus.call("show_title")
	menus.call("_open", "title")
	for text: int in [0, 2]:
		menus.call("set_value", "text_size", text)
		for res: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(1920, 1200)]:
			root.size = res
			for page: String in ["title", "confirm_new", "confirm_quit", "setup", "settings", "binds", "howto"]:
				if page != "title":
					menus.call("_push", page)
				for tab in (5 if page == "settings" else (2 if page == "howto" else 1)):
					if page in ["settings", "howto"]:
						menus.call("set_tab", tab)
					await frames(70)
					var tall := [""] # the choices whose plate is the highest as well
					if page == "settings" and tab == 4:
						tall = ["", "subtitle_size", "colour_cues"]
					elif page == "settings" and tab == 3:
						tall = ["", "pad_icons"]
					for id: String in tall:
						for i in (menus.get("items") as Array).size():
							if menus.get("items")[i].id == id:
								menus.set("sel", i)
						await frames(3)
						view.call("_draw_page")
						var name := "%dx%d, text %d, %s %d %s" % [res.x, res.y, text, page, tab, id]
						var cam: Camera3D = g.get("camera")
						var feet: Vector3 = sk.global_position
						var up := cam.unproject_position(feet + Vector3.UP * 1.72)
						var low := cam.unproject_position(feet + Vector3.UP * 1.17)
						var half := absf(cam.unproject_position(feet + Vector3.UP * 1.3 + cam.global_basis.x * 0.2).x - cam.unproject_position(feet + Vector3.UP * 1.3).x)
						var him := Rect2(minf(up.x, low.x) - half - 40.0, up.y, half * 2.0 + absf(up.x - low.x) + 40.0, low.y - up.y)
						var screen := Rect2(Vector2.ZERO, view.size)
						if page == "howto" and not him.intersects(screen):
							continue
						check(screen.encloses(him), "%s: head and chest are in the picture %s" % [name, him])
						var bad := ""
						for r: Rect2 in (view.get("rects") as Array) + [view.get("side_plate")]:
							if r.has_area() and r.intersects(him):
								bad += "%s " % r
						check(bad.is_empty(), "%s: something lies on him %s: %s" % [name, him, bad])
						var shade: Vector4 = view.get("_shade")
						check(shade.y * view.size.x <= him.position.x + 30.0, "%s: the shade ends before him: %.0f, he begins at %.0f" % [name, shade.y * view.size.x, him.position.x])
						var plate: Rect2 = view.get("side_plate")
						check(not plate.has_area() or screen.encloses(plate), "%s: the plate is whole %s" % [name, plate])
				if page != "title":
					menus.call("back")
	menus.call("set_value", "text_size", 0)
	root.size = was


## Both films from the title page: each starts, can be skipped, and the title is back.
func films() -> void:
	for row: Array in [["intro", "res://intro/intro.gd"], ["intro_long", "res://intro/cut_director.gd"]]:
		if not ResourceLoader.exists(row[1]):
			continue
		main.call("_to_title")
		menus.call("show_title")
		menus.call("_open", "title")
		await frames(30)
		for i in (menus.get("items") as Array).size():
			if menus.get("items")[i].id == row[0]:
				menus.set("sel", i)
		check(menus.call("selected_id") == row[0], "%s has its row" % row[0])
		menus.call("activate")
		await frames(60)
		var film: Node = null
		for n: Node in main.get_children():
			if n.get_script() and (n.get_script() as Script).resource_path == row[1]:
				film = n
		check(film != null and menus.get("page") == "", "%s runs, with no menu over it" % row[0])
		if film:
			film.call("skip")
		var far := ""
		for i in 60: # no picture of him from the place main sends the camera to first
			await process_frame
			var cam: Camera3D = g.get("camera")
			var off := Vector2(cam.global_position.x - sk.global_position.x, cam.global_position.z - sk.global_position.z).length()
			if menus.get("page") != "" and off > 2.4:
				far += "%d: %.1f m, rig mode %s; " % [i, off, rig.get("mode")]
		check(far.is_empty(), "%s: the title begins where the film ends: %s" % [row[0], far])
		check(not menus.get("_intro_on") and str(menus.get("page")).begins_with("title"), "%s: skipped, the title is back (%s)" % [row[0], menus.get("page")])


## A press and release that both land between two physics ticks (hit-stop) still counts once.
func tap_between_ticks() -> void:
	for action: String in ["ollie", "attack"]:
		await reset()
		var binding := InputMap.action_get_events(action)[0]
		await physics_frame
		send(binding, true)
		send(binding, false) # no frame in between: polling alone would never see it
		await frames(16)
		if action == "ollie":
			check(int(sk.get("state")) == 1, "a quick tap still ollies")
		else:
			check(signals_seen.has("attacked"), "a quick tap still attacks")
