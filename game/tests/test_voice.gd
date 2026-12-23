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
	print("test_voice: %d lines, %d recordings, %d kinds of effort" % [known.size(), clips, EFFORTS.size()])
	print("test_voice: OK" if failures == 0 else "test_voice: %d FAILURES" % failures)
	quit(1 if failures else 0)
