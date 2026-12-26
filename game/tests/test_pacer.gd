extends SceneTree
## FRAME PACING: who gets which default, and how long a frame may last. What it does to a real picture is measured, see jury/live.md.

var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pacer: GDScript = load("res://core/pacer.gd")
	# the plug
	var at := OS.get_temp_dir().path_join("ng_pacer_%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(at)
	check(not pacer.linux_on_battery(at), "a machine without any supply is a desktop")
	_supply(at, "AC", {"type": "Mains"})
	_supply(at, "mouse", {"type": "Battery", "scope": "Device", "status": "Discharging"})
	check(not pacer.linux_on_battery(at), "the battery of a mouse does not count")
	_supply(at, "BAT0", {"type": "Battery", "status": "Charging"})
	check(not pacer.linux_on_battery(at), "a laptop on the plug")
	_supply(at, "BAT0", {"type": "Battery", "status": "Discharging"})
	check(pacer.linux_on_battery(at), "a laptop on its battery")
	_clear(at)
	check(not pacer.says_battery("macOS", "Now drawing from 'AC Power'\n"), "Mac on the plug")
	check(pacer.says_battery("macOS", "Now drawing from 'Battery Power'\n -InternalBattery-0"), "Mac on its battery")
	check(not pacer.says_battery("Windows", "plug:\r\n"), "Windows desktop")
	check(not pacer.says_battery("Windows", "plug:2\r\n"), "Windows laptop on the plug")
	check(pacer.says_battery("Windows", "plug:1\r\n"), "Windows laptop on its battery")
	check(pacer.says_battery("Windows", "") and pacer.says_battery("macOS", ""), "no answer: nothing changes for him")
	# the length of a frame
	check(pacer.period(60, true, 60.0) == 16667.0, "limit 60 on a 60 Hz screen: 16.667 ms, never shorter than the engine's own")
	check(pacer.period(60, true, 144.0) == 16667.0, "limit 60 on a 144 Hz screen")
	check(pacer.period(120, true, 60.0) < 1000000.0 / 60.0 and pacer.period(120, true, 60.0) > 16600.0, "limit 120 on a 60 Hz screen: the screen sets the pace, we stay a hair ahead")
	check(absf(pacer.period(0, true, 120.0) - 8325.0) < 2.0, "no limit: the screen's own pace")
	check(pacer.period(0, false, 60.0) == 0.0 and pacer.period(0, true, -1.0) == 0.0, "no limit and no vsync, or a screen that does not say: no waiting at all")
	check(pacer.limit({}) == 0 and pacer.limit({"frame_limit": 0}) == 60 and pacer.limit({"frame_limit": 1}) == 120 and pacer.limit({"frame_limit": 9.0}) == 0, "the choices of the limit")
	# at 120 ticks, 4 steps still keep game time down to 30 pictures a second; 8 made one slow frame pay for eight rounds of the gang's thinking
	check(int(ProjectSettings.get_setting("physics/common/max_physics_steps_per_frame")) == 4, "a slow frame catches up at most 4 physics steps")
	# he decides, else the plug does
	var g := root.get_node("G")
	var node: Node = pacer.new()
	root.add_child(node)
	check(node.awake == false and not RenderingServer.frame_post_draw.is_connected(node._wait), "without a screen it stays out of the way")
	node._answer(false)
	check(int(g.settings.pacing) == 0 and node.suits() == 0, "on the plug: STEADY")
	node._answer(true)
	check(int(g.settings.pacing) == 1 and node.suits() == 1, "on the battery: SAVE POWER")
	g.settings["pacing_chosen"] = true
	node._answer(false)
	check(int(g.settings.pacing) == 1, "what he chose stays")
	g.settings["pacing"] = 0
	g.state = "title"
	node._look()
	check(not node.awake, "not on the title")
	g.set_state("pause")
	node._look()
	check(not node.awake, "not on the pause page")
	g.set_state("play")
	node._look()
	check(node.awake, "while he rides")
	node.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not node.awake, "not in a window without the focus")
	node.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(node.awake, "and again when he comes back")
	g.settings["pacing"] = 1
	node._look()
	check(not node.awake, "SAVE POWER never waits awake")
	node.free()
	print("test_pacer: ", "OK" if fails == 0 else "%d failure(s)" % fails)
	quit(1 if fails else 0)


func _supply(at: String, name_: String, files: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(at.path_join(name_))
	for f: String in files:
		FileAccess.open(at.path_join(name_).path_join(f), FileAccess.WRITE).store_string(files[f] + "\n")


func _clear(at: String) -> void:
	for d in DirAccess.get_directories_at(at):
		for f in DirAccess.get_files_at(at.path_join(d)):
			DirAccess.remove_absolute(at.path_join(d).path_join(f))
		DirAccess.remove_absolute(at.path_join(d))
	DirAccess.remove_absolute(at)
