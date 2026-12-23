extends SceneTree
## The opening cinematic: plays to its end, can be left at any moment, and leaves the game as it found it.
##   godot --headless --fixed-fps 120 --path . --script res://tests/test_intro.gd
## All three cuts are tested, whichever the game plays; the whole list runs on each. CUT=flare tests one alone.

const TOUCHED: PackedStringArray = ["state", "money", "heat", "hp", "max_hp", "special", "best_combo", "total_score", "missions_done", "upgrades", "turf", "collectibles", "settings"]
const CUTS: PackedStringArray = ["res://intro/cut_story.gd", "res://intro/cut_skate.gd", "res://intro/cut_flare.gd"]
const LOOPS: PackedStringArray = ["wind", "siren", "throne_loop", "roll_wood", "grind", "grind_neon", "roll_wet", "roll_asphalt"]

var checks := 0
var bad := 0
var main: Node
var g: Node
var ends := 0
var cut := "" ## the script under test
var tables: Dictionary = {}


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	OS.set_environment("NG_REHEARSE", "0")
	_run.call_deferred()


func ok(what: String, good: bool) -> void:
	checks += 1
	if not good:
		bad += 1
		print("FAIL ", what)


func _run() -> void:
	await process_frame
	seed(2089)
	g = root.get_node("G")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	while not main.get("ready_to_play"):
		await process_frame
	await _wait(0.5)
	main.call("_to_title") # what the title itself makes and changes is not ours to answer for
	await _wait(4.0)
	(main.get("menus") as Node).call("close_all")
	await _wait(0.5)
	var plays := (load("res://intro/intro.gd") as GDScript).get_base_script().resource_path
	ok("the game plays one of the three cuts (%s)" % plays, plays in CUTS)
	await _asked_for()
	for which: String in CUTS:
		if OS.has_environment("CUT") and not which.ends_with("_%s.gd" % OS.get_environment("CUT")):
			continue
		cut = which
		print("-- ", cut)
		var film := (load(cut) as GDScript).new() as Node
		tables = {}
		for key: String in ["SHOTS", "LINES", "SOUNDS", "LENGTH", "SCORE", "T"]:
			tables[key] = film.get(key)
		tables.BEAT = 60.0 / 90.0
		film.free()
		_script_facts()
		# each cut starts from the title, as in the game
		main.call("_to_title")
		await _wait(4.0)
		(main.get("menus") as Node).call("close_all")
		await _wait(0.5)
		await _whole()
		if not cut.ends_with("story.gd"):
			await _staging_skate()
			if cut.ends_with("flare.gd"):
				await _staging_flare()
		else:
			await _staging()
		await _skips()
		await _keys()
		await _paused()
		await _torn()
		await _alone()
	print("test_intro: %d checks, %d failed" % [checks, bad])
	quit(1 if bad else 0)


## Nodes by who owns them. The crowd and the traffic come and go by themselves, and Sfx keeps every loop it has
## ever been asked for.
func _count() -> Dictionary:
	var out := {}
	for n: Node in main.get_children() + root.get_children():
		if n != main and not str(n.name) in ["Crowd", "Traffic", "Sfx"]:
			out[str(n.name)] = n.find_children("*", "", true, false).size() + 1
	return out


func _more(before: Dictionary) -> String:
	var now := _count()
	var out := ""
	for key: String in now:
		if int(now[key]) > int(before.get(key, 0)) + 2:
			out += "%s %d -> %d  " % [key, before.get(key, 0), now[key]]
	return out


## Game seconds, whatever --fixed-fps says: the runner uses 120.
func _wait(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()


func _begin() -> Node:
	(main.get("menus") as Node).call("close_all")
	var intro: Node = (load(cut) as GDScript).new()
	main.add_child(intro)
	ends = 0
	intro.connect("finished", func() -> void:
		ends += 1)
	intro.call("play")
	return intro


func _facts() -> String:
	var out := {}
	for key in TOUCHED:
		out[key] = g.get(key)
	out["seen"] = [(main.get("hud") as CanvasLayer).visible, (main.get("crowd") as Node3D).visible, (main.get("visual") as Node3D).visible]
	out["speed"] = Engine.time_scale
	out["paused"] = paused
	return var_to_str(out)


## Numbers the script, the score and the picture agree on.
func _script_facts() -> void:
	var I: Dictionary = tables
	var length: float = I.LENGTH
	ok("30 to 60 seconds", length >= 30.0 and length <= 60.0)
	var last := -1.0
	for s: Array in I.SHOTS:
		var beats: float = float(s[0]) / float(I.BEAT)
		ok("shot %s is on the half beat" % s[1], absf(beats * 2.0 - roundf(beats * 2.0)) < 0.001)
		ok("shot %s comes after the one before" % s[1], float(s[0]) > last)
		last = s[0]
	var shortest := INF
	for i in (I.SHOTS as Array).size() - 1:
		shortest = minf(shortest, float(I.SHOTS[i + 1][0]) - float(I.SHOTS[i][0]))
	ok("no shot is shorter than half a second (%.2f s)" % shortest, shortest >= 0.5)
	var free := 0.0
	for l: Array in I.LINES:
		ok("line %s waits for the one before" % l[1], float(l[0]) >= free)
		var long: float = l[4]
		var path := "res://assets/vo/%s.mp3" % l[1]
		if ResourceLoader.exists(path):
			var real := (load(path) as AudioStream).get_length()
			ok("recording %s fits (%.2f of %.2f s)" % [l[1], real, long], real <= long + 0.15)
			long = real
		free = float(l[0]) + long
	ok("the last line ends before the film does", free <= length)
	# retime.py moves all of this at once: what must hold for any recordings
	var T: Dictionary = (tables.T as GDScript).get_script_constant_map()
	if not cut.ends_with("story.gd"):
		ok("the ramp and the title keep their length", is_equal_approx(T.LAP - T.DROP, 13.0 if cut.ends_with("flare.gd") else 10.0) and (is_equal_approx(T.FIN - T.AWAY, 7.0) or cut.ends_with("flare.gd") and is_equal_approx(T.FIN - T.AWAY, 6.0)))
	else:
		ok("the fall and the grind keep their length", is_equal_approx(T.LAP - T.DROP, 17.0) and is_equal_approx(T.FIN - T.AWAY, 6.0))
		ok("the drop comes on the heels of the good plan", absf(float(T.SPANS[4][1]) - float(T.DROP) * float(I.BEAT)) < 0.15)
	var when := -1.0
	for row: Array in I.SOUNDS:
		ok("sound %s comes in its turn" % row[1], float(row[0]) >= when)
		when = row[0]
	ok("the cut to the jaw falls on the word", absf(float(I.LINES[1][0]) + float(I.LINES[1][5][-1]) + 0.3 - float(T.JAW) * float(I.BEAT)) < 0.12)
	for l: Array in I.LINES:
		ok("%s: as many times as caption parts" % l[1], (l[3] as String).split("|").size() == (l[5] as Array).size() + 1)
		var before := 0.0
		for t: float in l[5]:
			ok("%s: part at %.2f s comes in order" % [l[1], t], t > before and t < float(l[4]))
			before = t
	if ResourceLoader.exists(I.SCORE):
		var score := (load(I.SCORE) as AudioStream).get_length()
		ok("the score is as long as the film and its tail (%.2f s, %.2f + 3)" % [score, length], absf(score - length - 3.0) < 0.35)


func _whole() -> void:
	var before := _facts()
	var nodes := _count()
	var intro := _begin()
	var seen := {}
	var gone := 0.0
	var looked := false
	var lit := false
	while is_instance_valid(intro) and intro.get("playing") and gone < 70.0:
		lit = lit or bool((intro.get("titles") as Node).call("lit"))
		if int(intro.get("shot")) >= 0:
			seen[intro.get("shot")] = true
		if gone > 10.0 and not looked:
			looked = true
			ok("the HUD is away during the film", not (main.get("hud") as CanvasLayer).visible)
			ok("its own camera has the picture", root.get_viewport().get_camera_3d() == intro.get("cam"))
		await process_frame
		gone += root.get_process_delta_time()
	ok("it ends by itself (%.1f s)" % gone, ends == 1)
	ok("the wordmark is lit before the title screen takes over", lit)
	var length: float = tables.LENGTH
	ok("it takes %.1f seconds" % length, absf(gone - length) < 0.6)
	ok("every shot was shown", seen.size() == (tables.SHOTS as Array).size())
	ok("the game's camera has the picture back", root.get_viewport().get_camera_3d() == g.get("camera"))
	main.call("_to_title")
	await _wait(0.2)
	ok("the title is up", (main.get("menus") as Node).get("page") == "title_press")
	ok("no job markers float in front of him on the title", not (main.get("missions") as Node3D).visible)
	ok("the game is as it was: %s, was %s" % [_facts(), before], _facts() == before)
	await _wait(4.0)
	(main.get("menus") as Node).call("close_all")
	await _wait(0.5)
	ok("the markers are back when the title goes", (main.get("missions") as Node3D).visible)
	ok("no nodes left behind: " + _more(nodes), _more(nodes) == "")


## The first frames, then the start and the middle of every shot, then the last frame.
func _moments() -> Array[float]:
	var I: Dictionary = tables
	var out: Array[float] = [0.0, 0.4]
	for i in (I.SHOTS as Array).size():
		var from: float = I.SHOTS[i][0]
		var to: float = I.SHOTS[i + 1][0] if i + 1 < (I.SHOTS as Array).size() else I.LENGTH
		if i > 0:
			out.append(from + 0.02)
		out.append((from + to) * 0.5)
	out.append(float(I.LENGTH) - 0.08)
	return out


func _start(shot: String) -> float:
	for row: Array in tables.SHOTS:
		if row[1] == shot:
			return row[0]
	return -1.0


## What the picture has to show, whoever moves the cuts.
func _staging() -> void:
	var T: Dictionary = (tables.T as GDScript).get_script_constant_map()
	var beat := 60.0 / 90.0
	ok("the company card lasts 6 beats", is_equal_approx(T.CITY, 6.0) and is_equal_approx(_start("city"), 4.0))
	var intro := _begin()
	# he goes over the edge in one shot, on the beat, and all of it is seen
	var from := _start("dropin")
	var drop := float(T.DROP) * beat
	intro.call("seek", from + 0.05)
	var steepest := 0.0
	var before := 0.0
	var after := 0.0
	while float(intro.get("time")) < _start("drop") - 0.02:
		await process_frame
		var hero := intro.get("hero") as Node3D
		steepest = maxf(steepest, rad_to_deg(asin(clampf(-hero.global_basis.z.y, -1.0, 1.0))))
		if float(intro.get("time")) < drop - 0.45:
			before = hero.global_position.x
		after = hero.global_position.x
	ok("before he drops in, the nose is up (%.0f degrees)" % steepest, steepest > 12.0)
	ok("the drop-in is one shot: from behind the edge to %.1f m down it" % (before - after), before > 146.0 and after < 142.5)
	# the horn: whole, bent, broken, with the root left on the throne
	intro.call("seek", _start("snap") + 0.02)
	await process_frame
	var voss := intro.get("voss") as Node3D
	var piece := (voss.get("halves") as Array)[1] as Node3D
	ok("he comes to it whole", float(voss.get("lost")) == 0.0)
	var low := 0.0
	while float(voss.get("lost")) == 0.0 and float(intro.get("time")) < _start("leave"):
		await process_frame
		low = maxf(low, float(voss.get("bent")))
	ok("it bends under him, then breaks in the close shot", low > 0.5 and intro.get("shot") == _index("snap") and float(voss.get("lost")) > 0.0)
	var gone := piece.global_position
	await _wait(0.9)
	ok("the end is in the air while he is", (piece.global_transform.origin - gone).length() > 0.3 and piece.is_visible_in_tree())
	# nobody marches
	intro.call("seek", float(T.GANG) * beat + 0.05)
	var turned := 0.0
	var at := []
	for g: Node3D in intro.get("gang"):
		at.append(g.global_position.z)
	var began: float = intro.get("time")
	while float(intro.get("time")) < float(T.BRUTE) * beat - 0.05:
		await process_frame
		for n: Object in intro.get("_necks"):
			turned = maxf(turned, absf(float(n.get("yaw"))))
	var paces := []
	for i in at.size():
		paces.append((float(at[i]) - (intro.get("gang")[i] as Node3D).global_position.z) / (float(intro.get("time")) - began))
	paces.sort()
	ok("one of them looks behind him (%.0f degrees)" % turned, turned > 60.0)
	ok("five men, five paces: %.2f to %.2f m/s" % [paces[0], paces[-1]], float(paces[-1]) - float(paces[0]) > 0.25)
	if FileAccess.file_exists("res://assets/mocap/walk_a.res"):
		var walks: Array = []
		for g: Object in intro.get("gang"):
			var his: Variant = (g.get("_base") as Array)[1] if (g.get("_base") as Array).size() == 3 else null
			if not walks.any(func(w: Variant) -> bool: return is_same(w, his)):
				walks.append(his)
		ok("and five ways of walking (%d)" % walks.size(), walks.size() == 5)
	# from the diamond on his back to the one on his chest
	intro.call("seek", _start("title") - 0.06)
	var cam := intro.get("cam") as Camera3D
	var last := cam.global_transform
	var titles := intro.get("titles") as Node
	var light := 0.0
	while intro.get("shot") != _index("title"):
		light = maxf(light, float(titles.get("flare")))
		last = cam.global_transform
		await process_frame
	ok("the light of the diamond covers that cut (%.2f, %.2f)" % [light, float(titles.get("flare"))], light > 0.6 and float(titles.get("flare")) > 0.9)
	await _wait(0.6)
	ok("and is gone again", float(titles.get("flare")) == 0.0)
	intro.call("seek", _start("title") + 0.001)
	var off := cam.global_position - last.origin
	var turn := rad_to_deg(last.basis.get_rotation_quaternion().angle_to(cam.global_basis.get_rotation_quaternion()))
	ok("the cut to the title keeps the picture: %.2f m aside, %.0f degrees" % [Vector2(off.x, off.y).length(), turn], Vector2(off.x, off.y).length() < 0.1 and absf(off.z) < 0.8 and turn < 4.0)
	intro.call("skip")
	await _wait(0.3)
	(main.get("menus") as Node).call("close_all")


func _staging_skate() -> void:
	var intro := _begin()
	ok("it is made ready behind black before the clock starts", intro.get("shot") == -1)
	await _wait(0.6)
	ok("and then he is on his board in the first shot", intro.get("shot") == 0 and (intro.get("hero") as Node3D).visible)
	var on_him := 0.0
	var T: Dictionary = (tables.T as GDScript).get_script_constant_map()
	var beat := 60.0 / 90.0
	var speeds := {}
	while float(intro.get("time")) < float(T.THRONE) * beat - 0.05:
		var hero := intro.get("hero") as Node3D
		var x := hero.global_position
		var shot: int = intro.get("shot")
		var at: float = intro.get("time")
		await process_frame
		if intro.get("shot") == shot and float(intro.get("time")) > at:
			speeds[shot] = maxf(float(speeds.get(shot, 0.0)), Vector2(hero.global_position.x - x.x, hero.global_position.z - x.z).length() / (float(intro.get("time")) - at))
			on_him += float(intro.get("time")) - at if hero.visible else 0.0
	ok("he is in the picture up to Voss (%.1f s)" % on_him, on_him > float(T.THRONE) * beat - 1.2)
	ok("and at real speed in all five shots (%s)" % str(speeds.values().map(func(v: float) -> String: return "%.1f" % v)), speeds.size() == 5 and speeds.values().all(func(v: float) -> bool: return v > 6.0 and v < 14.0))
	# the Razorbacks stand
	intro.call("seek", _start("crew") + 0.1)
	var from := []
	for g: Node3D in intro.get("gang"):
		from.append(g.global_position)
	await _wait(1.0)
	var moved := 0.0
	var turned := 0.0
	for i in from.size():
		moved = maxf(moved, (intro.get("gang")[i] as Node3D).global_position.distance_to(from[i]))
	while intro.get("shot") == _index("crew"):
		for n: Object in intro.get("_necks"):
			turned = maxf(turned, absf(float(n.get("yaw"))))
		await process_frame
	ok("nobody of the gang walks (%.2f m), and one turns his head (%.0f degrees)" % [moved, turned], moved < 0.05 and turned > 40.0)
	ok("one has lit his weapon", ((intro.get("_blade") as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier > 5.0)
	# the rail he rides is there, under his wheels
	var a: Vector3 = (load("res://intro/cut_skate.gd") as GDScript).get_script_constant_map().RAIL[0]
	var near := INF
	for r: Object in g.get("city").get("rails"):
		near = minf(near, (r.call("sample", 0.0) as Vector3).distance_to(a))
		near = minf(near, (r.call("sample", float(r.get("length"))) as Vector3).distance_to(a))
	ok("the rail in the city is still where he rides one (%.2f m)" % near, near < 0.15)
	# he goes over the edge, breaks the horn, and is at the lens when the title is
	intro.call("seek", float(T.EDGE) * beat + 0.4)
	var up := 0.0
	while intro.get("shot") == _index("foot"):
		await process_frame
		up = maxf(up, rad_to_deg(asin(clampf(-(intro.get("hero") as Node3D).global_basis.z.y, -1.0, 1.0))))
	ok("the nose comes up at the edge (%.0f degrees)" % up, up > 12.0)
	intro.call("seek", _start("snap") + 0.02)
	await process_frame
	ok("the horn is whole when the shot begins", float((intro.get("voss") as Node3D).get("lost")) == 0.0)
	await _wait(0.45)
	ok("and gone before it ends", float((intro.get("voss") as Node3D).get("lost")) > 0.0 and intro.get("shot") == _index("snap"))
	intro.call("seek", _start("title") - 0.05)
	var gap := ((intro.get("hero") as Node3D).global_position - (intro.get("cam") as Camera3D).global_position).length()
	ok("he is at the lens on the last beat (%.2f m)" % gap, gap < 1.0)
	# nothing solid stands where he rides
	var space := root.get_viewport().find_world_3d().direct_space_state
	for shot: String in ["wheels", "push", "ollie", "rail", "tre", "through"]:
		var length: float = (tables.SHOTS[_index(shot) + 1][0] if _index(shot) + 1 < (tables.SHOTS as Array).size() else tables.LENGTH) - _start(shot)
		intro.call("seek", _start(shot) + 0.02)
		await process_frame
		var here: Vector3 = (intro.get("hero") as Node3D).global_position
		while intro.get("shot") == _index(shot) and float(intro.get("_t")) < length - 0.05:
			await process_frame
		var there: Vector3 = (intro.get("hero") as Node3D).global_position
		var hit := {}
		for high: float in [0.35, 0.9, 1.5]:
			for aside: float in [-0.22, 0.22]:
				var off := (there - here).normalized().cross(Vector3.UP) * aside
				if hit.is_empty():
					hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(here.x, maxf(here.y, there.y) + high, here.z) + off, Vector3(there.x, maxf(here.y, there.y) + high, there.z) + off, 1))
		ok("nothing stands in his way in the shot %s: %s" % [shot, hit.get("position", "")], hit.is_empty())
	intro.call("skip")
	await _wait(0.3)
	(main.get("menus") as Node).call("close_all")


## NG_INTRO shows another cut than the one the game plays, and gives the game back like any other.
func _asked_for() -> void:
	var own: String = (load("res://intro/intro.gd") as GDScript).get_base_script().resource_path # the game's own cut needs no second film
	for which: String in ["skate", "flare", "story", "nothing"]:
		var wanted := "res://intro/cut_%s.gd" % which
		OS.set_environment("NG_INTRO", which)
		(main.get("menus") as Node).call("close_all")
		var intro: Node = (load("res://intro/intro.gd") as GDScript).new()
		main.add_child(intro)
		ends = 0
		intro.connect("finished", func() -> void:
			ends += 1)
		intro.call("play")
		await _wait(0.6)
		var film := intro.get("_instead") as Node if intro.get("_instead") else intro
		var path: String = (film.get_script() as GDScript).resource_path
		ok("NG_INTRO=%s plays %s" % [which, path], path == ("res://intro/intro.gd" if which == "nothing" or wanted == own else wanted) and film.get("playing"))
		intro.call("skip")
		await _wait(0.5)
		ok("and it can be left", ends == 1 and not is_instance_valid(intro) and not is_instance_valid(film))
	OS.unset_environment("NG_INTRO")


## What only the cut "flare" has.
func _staging_flare() -> void:
	var beat := 60.0 / 90.0
	var settings: Dictionary = g.get("settings")
	var had: Dictionary = settings.duplicate()
	for calm: bool in [false, true]:
		settings["reduce_flash"] = calm
		settings["reduce_motion"] = calm
		var how := " (reduced)" if calm else ""
		var intro := _begin()
		var all: Array = (intro.get("bursts") as Array).duplicate()
		all.sort()
		var most := 0
		for a: float in all:
			most = maxi(most, all.filter(func(b: float) -> bool: return b >= a and b < a + 1.0).size())
		ok("never more than three bursts of light in one second (%d)%s" % [most, how], most <= 3 and all.size() > 4)
		# the card: the three parts of the name, whole and in the right words, long enough to read, then sparks
		var own: Dictionary = (intro.get_script() as GDScript).get_script_constant_map()
		var lands: Array = own.LANDS
		ok("its words come in the order they are read, a second before they go" + how, lands[0] < lands[1] and lands[1] < lands[2] and (float(own.BREAK) - float(lands[2])) * beat >= 0.99)
		intro.call("seek", float(own.BREAK) * beat - 0.1)
		await process_frame
		var words := PackedStringArray()
		var seen := true
		for w: MeshInstance3D in intro.get("_words"):
			words.append((w.mesh as TextMesh).text)
			seen = seen and w.is_visible_in_tree() and (intro.get("cam") as Camera3D).is_position_in_frustum(w.global_position)
		ok("the card says %s%s" % [" ".join(words), how], seen and " ".join(words) == "A ShoeMoney BIG AI Production")
		intro.call("seek", float(own.BREAK) * beat + 0.05)
		await process_frame
		ok("and goes up in sparks" + how, not (intro.get("_name") as Node3D).visible and (intro.get("_dust") as GPUParticles3D).visible)
		# the street: dark before him, lit behind
		intro.call("seek", _start("push") + 0.1)
		var lit := func() -> int: return (intro.get("_frames") as Array).filter(func(f: MeshInstance3D) -> bool: return f.material_override != (intro.get("_tubes") as Array)[-1]).size()
		await process_frame
		var first: int = lit.call()
		while intro.get("shot") <= _index("ollie"):
			await process_frame
		ok("the street lights up as he passes (%d, then %d)%s" % [first, lit.call(), how], int(lit.call()) >= first + 3)
		# one ring, from the board to the Baron
		intro.call("seek", _start("throne") - 0.03)
		await process_frame
		var cam := intro.get("cam") as Camera3D
		var ring := intro.get("_ring") as MultiMeshInstance3D
		var size := func() -> Vector3:
			var c := cam.unproject_position(ring.global_position)
			var r := absf(cam.unproject_position(ring.global_transform * Vector3(0, 1, 0)).distance_to(c))
			return Vector3(c.x, c.y, r) / root.get_visible_rect().size.y
		var a: Vector3 = size.call()
		while intro.get("shot") == _index("tre"):
			a = size.call()
			await process_frame
		var b: Vector3 = size.call()
		ok("the ring stays where it is over the cut: %.2f aside, %.2f and %.2f large%s" % [Vector2(a.x - b.x, a.y - b.y).length(), a.z, b.z, how], Vector2(a.x - b.x, a.y - b.y).length() < 0.06 and absf(a.z - b.z) < 0.08)
		# the bat is in his hand and on the ground
		intro.call("seek", _start("drag") + 0.6)
		await process_frame
		var bat := intro.get("_bat") as Node3D
		var hand: Vector3 = intro.call("_bone", (intro.get("gang") as Array)[2], "hand.R")
		var near := bat.global_transform * Vector3(0, 0, 0.5)
		var far := bat.global_transform * Vector3(0, 0, -0.5)
		ok("he holds the bat (%.2f m) and it drags (%.2f m up)%s" % [near.distance_to(hand), far.y - 0.15, how], near.distance_to(hand) < 0.12 and absf(far.y - 0.185) < 0.05)
		# the held jump: he is up there all the time
		intro.call("seek", _start("sky") + 0.02)
		var low := INF
		while intro.get("shot") == _index("sky"):
			low = minf(low, (intro.get("hero") as Node3D).global_position.y)
			await process_frame
		ok("one held jump, never lower than %.1f m%s" % [low, how], low > 3.0 and _start("above_him") - _start("sky") >= 1.9)
		# with reduced flashes the light is there, and small
		intro.call("seek", _start("snap") + 0.36)
		await process_frame
		var fade: float = ((intro.get("_nova") as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("fade")
		ok("the burst behind him is %.2f strong%s" % [fade, how], (fade < 0.2) if calm else (fade > 0.6))
		intro.call("skip")
		await _wait(0.4)
		(main.get("menus") as Node).call("close_all")
	settings.clear()
	settings.merge(had)


func _index(shot: String) -> int:
	var rows: Array = tables.SHOTS
	for i in rows.size():
		if rows[i][1] == shot:
			return i
	return -1


func _skips() -> void:
	(main.get("hud") as CanvasLayer).visible = true
	(main.get("crowd") as Node3D).visible = true
	await _wait(0.5)
	var before := _facts()
	var nodes := _count()
	for at: float in _moments():
		var intro := _begin()
		if at > 0.0:
			intro.call("seek", at)
		for i in 3:
			await process_frame
		if is_instance_valid(intro) and intro.get("playing"):
			intro.call("skip")
			intro.call("skip")
		ok("skipped at %.1f: finished once" % at, ends == 1)
		ok("skipped at %.1f: camera back" % at, root.get_viewport().get_camera_3d() == g.get("camera"))
		ok("skipped at %.1f: the game is as it was" % at, _facts() == before)
		await _wait(0.6)
		ok("skipped at %.1f: gone" % at, not is_instance_valid(intro) and main.get_node_or_null("IntroLast") == null)
		(main.get("menus") as Node).call("close_all")
	await _wait(3.5)
	ok("no nodes pile up over all these skips: " + _more(nodes), _more(nodes) == "")


func _press(e: InputEvent) -> void:
	e.set("pressed", true)
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame
	var up := e.duplicate() as InputEvent
	up.set("pressed", false)
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await process_frame


func _keys() -> void:
	for row: Array in [["Escape", KEY_ESCAPE, 1], ["Space", KEY_SPACE, 1], ["K", KEY_K, 2]]:
		var intro := _begin()
		await _wait(0.3)
		for n in int(row[2]):
			ok("%s: still playing before press %d" % [row[0], n + 1], is_instance_valid(intro) and intro.get("playing") == true)
			if n == 1:
				ok("the hint is shown after the first press", float(intro.get("_hint_t")) > 0.0)
			var e := InputEventKey.new()
			e.keycode = row[1]
			e.physical_keycode = row[1]
			await _press(e)
		ok("%s ends it" % row[0], ends == 1)
		ok("%s did not reach the menus" % row[0], (main.get("menus") as Node).get("page") == "")
	for row: Array in [["pad A", JOY_BUTTON_A, 1], ["pad X", JOY_BUTTON_X, 2]]:
		_begin()
		await _wait(0.3)
		for n in int(row[2]):
			var e := InputEventJoypadButton.new()
			e.button_index = row[1]
			await _press(e)
		ok("%s ends it" % row[0], ends == 1)
	var film := _begin()
	await _wait(0.3)
	for n in 2:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		await _press(e)
	ok("two clicks end it", ends == 1)
	film = _begin()
	await _wait(0.3)
	var move := InputEventMouseMotion.new()
	move.relative = Vector2(200, 50)
	Input.parse_input_event(move)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 0.9
	Input.parse_input_event(stick)
	await _wait(0.2)
	ok("a nudged mouse or stick does nothing", ends == 0 and float(film.get("_hint_t")) == 0.0)
	var one := InputEventKey.new()
	one.keycode = KEY_K
	await _press(one)
	await _wait(3.2)
	await _press(one.duplicate())
	ok("after the hint is gone one press only asks again", ends == 0)
	film.call("skip")
	await _wait(0.3)


func _paused() -> void:
	var intro := _begin()
	intro.call("seek", 12.0)
	await _wait(0.5)
	paused = true
	await process_frame
	var at: float = intro.get("time")
	await _wait(1.0)
	ok("a pause holds the clock", is_equal_approx(float(intro.get("time")), at))
	paused = false
	await _wait(0.5)
	ok("and it goes on from there", float(intro.get("time")) > at + 0.3 and float(intro.get("time")) < at + 0.8)
	intro.call("skip")
	await _wait(0.3)


## The scene is torn down in the middle.
func _torn() -> void:
	var before := _facts()
	var intro := _begin()
	intro.call("seek", 22.5)
	await _wait(0.2)
	intro.free()
	await process_frame
	ok("freed in the middle: the game is as it was", _facts() == before)
	var look: Node = main.get("look")
	if look.has_method("in_cine"):
		ok("freed in the middle: the light is the game's again", not look.call("in_cine"))
	var sfx := root.get_node("Sfx")
	var on := PackedStringArray()
	for id in LOOPS:
		var l: Dictionary = (sfx.get("_loops") as Dictionary).get(id, {})
		if float(l.get("target", 0.0)) > 0.0:
			on.append(id)
	ok("freed in the middle: no loop goes on (%s)" % ", ".join(on), on.is_empty())


## Without captured clips or a recording it still plays: the public build has neither the licensed clips nor, today, the score.
func _alone() -> void:
	var R: GDScript = load("res://player/rider_visual.gd")
	var was: Variant = R.get("skate_dir")
	R.set("skate_dir", "")
	var intro := _begin()
	for row: Array in (tables.SHOTS as Array).filter(func(r: Array) -> bool: return r[4] == "hero"):
		var shot: String = row[1]
		var at := _start(shot) + 0.2
		intro.call("seek", at)
		await _wait(0.3)
		ok("plays without the skate clips at %.0f" % at, intro.get("playing") == true)
	intro.call("skip")
	R.set("skate_dir", was)
	await _wait(0.3)
