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
	main.call("_on_start", false)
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
	print("%d checks, %d failed" % [checks, fails])
	print("ALL PASS" if fails == 0 else "FAILED")
	quit(0 if fails == 0 else 1)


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
