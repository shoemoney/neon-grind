extends SceneTree
## Every line that is written is recorded, every recording belongs to a line, and the hero has a sound for every blow.

const VO := "res://assets/vo/"
const EFFORTS: PackedStringArray = ["ollie", "pop_big", "land", "hurt", "bail", "punch", "swing", "slam", "breath", "win", "laugh"]

var failures := 0

func _initialize() -> void:
	_run()

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL " + what)

func _run() -> void:
	await process_frame
	var known: Dictionary = {}
	var spoken: Array = JSON.parse_string(FileAccess.get_file_as_string("res://story/lines.json"))
	for l: Dictionary in spoken:
		known[l["id"]] = l["text"]
	var sfx: GDScript = load("res://audio/sfx.gd")
	var tables: Dictionary = sfx.get_script_constant_map()
	for name: String in ["BARKS", "RADIO_TIPS"]:
		var table: Dictionary = tables[name]
		for text: String in table:
			known[table[text]] = text
	for cut: String in ["cut_skate", "cut_story"]: # both openings, whichever one plays
		var film: Node = (load("res://intro/%s.gd" % cut) as GDScript).new()
		var before := -1.0
		check(not (film.get("LINES") as Array).is_empty(), cut + " has no lines")
		for l: Array in film.get("LINES"):
			known[l[1]] = l[3]
			var clip := load(VO + l[1] + ".mp3") as AudioStream if ResourceLoader.exists(VO + l[1] + ".mp3") else null
			if clip:
				check(float(l[0]) >= before, "%s: %s starts before the last one ends (%.2f, %.2f)" % [cut, l[1], l[0], before])
				before = float(l[0]) + clip.get_length()
		film.free()
	for id: String in known:
		var path := VO + id + ".mp3"
		check(ResourceLoader.exists(path), "no recording of " + id)
		if ResourceLoader.exists(path):
			var secs := (load(path) as AudioStream).get_length()
			var words := String(known[id]).split(" ", false).size()
			check(secs > words * 0.13 and secs < words * 0.75 + 1.5, "%s: %.1f s for %d words" % [id, secs, words])
	var clips := 0
	for file: String in DirAccess.get_files_at(VO):
		if file.ends_with(".mp3.import"):
			clips += 1
			check(known.has(file.trim_suffix(".mp3.import")), "nobody says " + file)
	for kind: String in EFFORTS:
		var takes := 0
		while ResourceLoader.exists("%shero_%s_%d.wav" % [VO, kind, takes + 1]):
			takes += 1
			var wav := load("%shero_%s_%d.wav" % [VO, kind, takes]) as AudioStreamWAV
			check(wav.loop_mode == AudioStreamWAV.LOOP_DISABLED and not wav.stereo, "hero_%s_%d loops or is stereo" % [kind, takes])
			check(wav.get_length() > 0.1 and wav.get_length() < (5.0 if kind == "breath" else 3.0), "hero_%s_%d lasts %.2f s" % [kind, takes, wav.get_length()])
		check(takes >= 4, "only %d takes of hero_%s" % [takes, kind])
	# all of them can be heard: the mixer knows each kind by the name the files carry
	var hero: Dictionary = tables.get("HERO", {})
	for kind: String in EFFORTS:
		check(hero.has(kind), "audio/sfx.gd HERO does not know " + kind)
	await _together(sfx_node(), known)
	print("test_voice: %d lines, %d recordings, %d kinds of effort" % [known.size(), clips, EFFORTS.size()])
	print("test_voice: OK" if failures == 0 else "test_voice: %d FAILURES" % failures)
	quit(1 if failures else 0)

func sfx_node() -> Node:
	return root.get_node("Sfx")

## A played stretch, on a clock wound by hand: chatter, orders into it, story behind story, a radio tip sent as bare text.
## Every subtitle has its voice within a tenth of a second, and every voice its subtitle.
func _together(sfx: Node, known: Dictionary) -> void:
	const STEP := 1.0 / 60.0
	var g := root.get_node("G")
	g.set("save_enabled", false)
	g.set("state", "play")
	sfx.set_process(false)
	sfx.set("fixed_step", STEP)
	var missions: Node = (load("res://story/missions.gd") as GDScript).new()
	root.add_child(missions)
	missions.set_process(false)
	missions.set_physics_process(false)
	var util: GDScript = load("res://ai/ai_util.gd")
	var now := [0.0]
	var texts: Array = [] ## [time, line id]
	var voices: Array = [] ## [time, line id]
	var hear := func(_who: String, words: String, _s: float) -> void:
		for id: String in known:
			if known[id] == words:
				texts.append([now[0], id])
				return
	g.connect("subtitle", hear)
	var tip: String = (sfx.get_script() as GDScript).get_script_constant_map()["RADIO_TIPS"].keys()[0]
	var plan: Array = [ ## [time, call]
		[0.0, func() -> void: missions.call("say", "combo_1")],
		[1.0, func() -> void: missions.call("say", "m1_push")],
		[1.5, func() -> void: missions.call("say", "m1_ollie")],
		[2.0, func() -> void: missions.call("say", "combo_2")],
		[9.0, func() -> void: missions.call("say", "bail_1")],
		[14.0, func() -> void: missions.call("say", "m8_intro")],
		[14.5, func() -> void: missions.call("say", "m8_reply")],
		[26.0, func() -> void: missions.call("say", "heat_1")],
		[28.0, func() -> void: g.emit_signal("subtitle", "DELLA", tip, 4.0)],
		[29.0, func() -> void: util.call("voice", "taunt_1", known["taunt_1"], Vector3.INF, 3)],
		[45.0, func() -> void: util.call("voice", "taunt_2", known["taunt_2"], Vector3.INF, 1)],
	]
	var was: AudioStream = null
	var mouth: AudioStreamPlayer = sfx.get("_voice")
	var shout: AudioStreamPlayer3D = sfx.get("_voice_3d")
	while now[0] < 60.0:
		while not plan.is_empty() and now[0] >= float(plan[0][0]):
			(plan.pop_front()[1] as Callable).call()
		sfx.call("_process", STEP)
		now[0] += STEP
		var said: AudioStream = mouth.stream if mouth.playing else (shout.stream if shout.playing else null)
		if said != null and said != was:
			voices.append([now[0], said.resource_path.get_file().get_basename()])
			was = said
		if float(sfx.get("_voice_left")) <= 0.0 and float(sfx.get("_shout_left")) <= 0.0:
			mouth.stop() # the wound clock runs ahead of the player
			shout.stop()
			was = null
	var apart := func(a: Array, b: Array) -> void:
		for row: Array in a:
			check(b.any(func(o: Array) -> bool: return o[1] == row[1] and absf(float(o[0]) - float(row[0])) <= 0.1),
				"%s at %.2f s has no partner within 0.1 s (%s)" % [row[1], row[0], b.filter(func(o: Array) -> bool: return o[1] == row[1])])
	apart.call(texts, voices)
	apart.call(voices, texts)
	var order: Array = texts.map(func(r: Array) -> String: return r[1])
	check(order.has("m1_push") and order.has("m1_ollie") and order.has("boss_1") and texts.size() >= 7, "the stretch was not played: %s" % [order])
	check(texts.any(func(r: Array) -> bool: return r[1] == "m1_push" and float(r[0]) < 1.3), "a tutorial order waits for idle talk")
	g.disconnect("subtitle", hear)
	missions.free()
	print("  %d lines heard and read together: %s" % [texts.size(), ", ".join(order)])
