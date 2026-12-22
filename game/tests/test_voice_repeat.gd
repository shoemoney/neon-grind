extends SceneTree
## Half an hour of play for the ear, in a few seconds: the real missions.bark() and the real mixer on a clock that is wound
## forward, with things happening as often as in a lively run. No one-liner twice within ten minutes, and he is not a grunting machine.

const HALF_HOUR := 1800.0
const STEP := 0.05
const POOLS: Dictionary = { ## event -> [lines, its cooldown in missions.gd, seconds between two of them on average]
	"combo": [["combo_1", "combo_2", "combo_3", "combo_4", "combo_5", "combo_6", "combo_7", "combo_8"], 30.0, 14.0],
	"bail": [["bail_1", "bail_2", "bail_4", "bail_5"], 25.0, 25.0],
	"near": [["near_1", "near_2", "near_3", "near_4"], 40.0, 20.0],
	"gap": [["gap", "gap_2", "gap_3"], 40.0, 30.0],
	"heat": [["heat_1", "heat_1b"], 8.0, 90.0],
}
const BODY: Dictionary = {"ollie": 2.0, "land_hard": 6.0, "swing": 4.0, "punch": 3.0, "pop_big": 5.0} ## seconds between them

var failures := 0

func _initialize() -> void:
	_run()

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL " + what)

func _run() -> void:
	await process_frame
	var sfx := root.get_node("Sfx")
	var g := root.get_node("G")
	g.set("save_enabled", false)
	g.set("state", "play")
	sfx.set_process(false) # the clock is wound by hand
	sfx.set("fixed_step", STEP)
	var missions: Node = (load("res://story/missions.gd") as GDScript).new()
	missions.set_process(false)
	missions.set_physics_process(false)
	root.add_child(missions) # only bark() is used
	missions.set_process(false)
	missions.set_physics_process(false)
	for seed_ in [1, 2, 3]:
		_half_hour(sfx, missions, seed_)
	# told what he must know even when nothing fresh is left; one-liners are not
	sfx.set("_said", {})
	var now := float(sfx.get("_clock"))
	for id: String in ["heat_1", "heat_1b", "gap", "gap_2", "gap_3"]:
		(sfx.get("_said") as Dictionary)[id] = now - 100.0
	(sfx.get("_said") as Dictionary)["heat_1"] = now - 200.0
	check(sfx.call("pick_line", ["heat_1", "heat_1b"]) == "heat_1", "no word about the police when both lines are used up")
	check(sfx.call("pick_line", ["gap", "gap_2", "gap_3"]) == "", "a joke is told again after 100 s")
	check(float(sfx.call("say", "gap")) == 0.0, "the mixer lets a stale joke through")
	missions.free()
	print("test_voice_repeat: %s" % ("OK" if failures == 0 else "%d FAILURES" % failures))
	quit(1 if failures else 0)

func _half_hour(sfx: Node, missions: Node, seed_: int) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = seed_
	(sfx.get("_dice") as RandomNumberGenerator).seed = seed_
	sfx.set("_said", {})
	missions.set("_bark_ready", {})
	missions.set("_voice_until", 0.0)
	missions.set("_clock", 0.0)
	var due: Dictionary = {}
	for key: String in POOLS.keys() + BODY.keys():
		due[key] = dice.randf() * 10.0
	var log_: Array = [] ## [time, line]
	var grunts: Array = [] ## [time, take]
	var said_was: Dictionary = {}
	var t := 0.0
	while t < HALF_HOUR:
		t += STEP
		missions.set("_clock", t)
		sfx.call("_process", STEP)
		for key: String in POOLS:
			if t >= float(due[key]):
				due[key] = t + dice.randf_range(0.2, 1.8) * float(POOLS[key][2])
				var ids: Array[String] = []
				ids.assign(POOLS[key][0])
				missions.call("bark", ids, key, POOLS[key][1])
		for key: String in BODY:
			if t >= float(due[key]):
				due[key] = t + dice.randf_range(0.3, 1.7) * float(BODY[key])
				var until := float(sfx.get("_effort_until"))
				sfx.call("_maybe", "land" if key == "land_hard" else key)
				if float(sfx.get("_effort_until")) != until and float(sfx.get("_effort_until")) > 0.0:
					grunts.append([t, (sfx.get("_effort") as AudioStreamPlayer).stream.resource_path.get_file()])
		var said: Dictionary = sfx.get("_said")
		for id: String in said:
			if said[id] != said_was.get(id):
				said_was[id] = said[id]
				log_.append([t, id])
	var last: Dictionary = {}
	var closest := INF
	for row: Array in log_:
		var id: String = row[1]
		if last.has(id) and not id.begins_with("heat"):
			closest = minf(closest, float(row[0]) - float(last[id]))
		last[id] = row[0]
		# while another line for the same event had been silent for ten minutes, this one must not have been the choice
		for key: String in POOLS:
			if (POOLS[key][0] as Array).has(id):
				var before := log_.filter(func(r: Array) -> bool: return r[0] < row[0] and r[0] > float(row[0]) - 600.0)
				if before.any(func(r: Array) -> bool: return r[1] == id):
					for other: String in POOLS[key][0]:
						check(other == id or before.any(func(r: Array) -> bool: return r[1] == other), "%s again at %.0f s while %s was left" % [id, row[0], other])
	check(log_.size() >= 25, "only %d lines in half an hour" % log_.size())
	check(closest >= 600.0, "a one-liner came back after %.0f s" % closest)
	var alike := 0
	for i in range(1, grunts.size()):
		if grunts[i][1] == grunts[i - 1][1]:
			alike += 1
	check(alike == 0, "%d grunts like the one before" % alike)
	var per_minute := grunts.size() / 30.0
	check(per_minute < 4.0 and per_minute > 0.5, "%.1f grunts a minute" % per_minute)
	print("  seed %d: %d lines, %d different, closest repeat of a one-liner %s; %.1f effort sounds a minute" % [seed_, log_.size(), last.size(), "none" if closest == INF else "%.0f s" % closest, per_minute])
