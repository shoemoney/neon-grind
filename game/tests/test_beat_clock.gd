extends SceneTree
## The beat clock on the wall's time, as a player has it (test_audio runs on a fixed clock and never comes here): it may not
## ask the audio thread, and still has to agree with the exact answer that does. About 14 s, because sound runs in real time.
## The exact answer trembles: on a busy machine it runs backwards 60 to 110 times in 13 s, by up to 90 ms. So it is asked for its
## middle over every second, and our own clock has to run evenly from frame to frame, which the exact one does not.

const IN_STEP := 0.025 ## s: how far any second may be off. A beat at 110 BPM is 0.545 s.
const JUMP := 0.02 ## s against the wall clock, between two frames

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
	sfx.set("fixed_step", 0.0)
	var beats: Dictionary = (load("res://audio/beats.gd") as GDScript).get_script_constant_map()
	sfx.call("music", "skate")
	var off: Dictionary = {} ## second of the run -> differences
	var frames := 0
	var jumps := 0
	var asked_usec := 0
	var back := 0
	var was := -INF
	var exact_back := 0
	var exact_was := -INF
	var live := "skate"
	var began := -1.0 ## beat the boss track was first heard on
	var asked := -1.0
	var left := -1.0
	var start := Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 13000:
		OS.delay_msec(7)
		await process_frame
		var at := (Time.get_ticks_msec() - start) / 1000.0
		if at > 7.0 and asked < 0.0:
			asked = at
			sfx.call("music", "boss")
		var usec := Time.get_ticks_usec()
		var passed := (usec - asked_usec) / 1000000.0
		asked_usec = usec
		var before: float = sfx.call("_beats_elapsed")
		var now: String = sfx.get("_live")
		var m: AudioStreamPlayer = (sfx.get("_music") as Array)[sfx.get("_music_cur")]
		if now != live:
			live = now
			left = was
			began = before
			was = -INF
			exact_was = -INF
		if at < 0.6 or not m.playing or began >= 0.0 and before < began + 0.5:
			continue
		var grid: Vector2 = beats["TRACKS"][live]
		var exact := (m.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency() - grid.y) * grid.x / 60.0
		var second := "%s %d" % [live, int(at)]
		if not off.has(second):
			off[second] = []
		(off[second] as Array).append((before - exact) * 60.0 / grid.x)
		frames += 1
		if was != -INF and absf((before - was) * 60.0 / grid.x - passed) > JUMP + 0.5 * passed:
			jumps += 1
		if before < was - 0.001:
			back += 1
		if exact < exact_was - 0.001:
			exact_back += 1
		exact_was = exact
		was = before
	var worst := 0.0
	for second: String in off:
		var row: Array = off[second]
		row.sort()
		if row.size() >= 20:
			worst = maxf(worst, absf(row[row.size() / 2]))
	print("  %d frames in %d seconds: worst second %.1f ms off, %d jumps, ran backwards %d times (the exact one %d)" % [frames, off.size(), worst * 1000.0, jumps, back, exact_back])
	check(frames > 500 and off.size() >= 10, "only %d frames measured" % frames)
	check(worst < IN_STEP, "the beat clock is off by %.0f ms" % (worst * 1000.0))
	check(jumps == 0, "the beat clock jumps %d times" % jumps)
	check(back == 0, "the beat clock runs backwards")
	check(live == "boss" and began >= -0.5, "the boss track never came")
	# it leaves the old track on a bar line of that track
	var cue: Vector3 = beats["CUES"]["skate"]
	var old: Vector2 = beats["TRACKS"]["skate"]
	var bar := fposmod(left - (cue.x - old.y) * old.x / 60.0, 4.0)
	var miss := minf(bar, 4.0 - bar) * 60.0 / old.x
	print("  the boss came in %.0f ms from the bar line" % (miss * 1000.0))
	check(miss < 0.08, "the change of track misses the bar line by %.0f ms" % (miss * 1000.0))
	sfx.call("music", "")
	print("test_beat_clock: %s" % ("OK" if failures == 0 else "%d FAILURES" % failures))
	quit(1 if failures else 0)
