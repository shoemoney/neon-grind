extends SceneTree
## Boots the real game into the Voss fight with a skating bot that only uses virtual_input.
## test_boss.gd builds on this. Run windowed it saves frames of each phase:
##   tools/shot.sh res://tests/play_boss.gd out/boss_p1.png      (also writes boss_p2.png, boss_p3.png and extras)

const GROUND := 0
const AIR := 1
const GRIND := 2
const MANUAL := 3
# boss modes
const M_IDLE := 2
const M_SLAM_WARN := 3
const M_SLAM := 4
const M_DASH_WARN := 5
const M_DASH := 6
const M_STUNNED := 7
const M_LASER := 8
const M_SWIPE := 9

var g: Node
var main: Node
var s: CharacterBody3D
var city: Node3D
var crowd: Node3D
var center := Vector3.ZERO
var boss: Node3D
var t := 0.0
var downs := 0
var _target := -1
var _stage := 0
var _stage_t := 0.0
var _correct := 0.0


func _initialize() -> void:
	OS.set_environment("NG_NOSAVE", "1")
	_run.call_deferred()


func boot() -> bool:
	await process_frame
	seed(2089)
	g = root.get_node("G")
	g.set("save_enabled", false)
	g.call("reset_progress")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	if not main.has_method("_on_start"):
		print("main.gd did not load (parse error above)")
		return false
	while not main.get("ready_to_play"):
		await process_frame
	s = main.get("skater")
	city = main.get("city")
	crowd = main.get("crowd")
	center = city.get("marks")["boss_arena"]
	s.set("use_virtual_input", true)
	g.set("missions_done", {"m1": true})
	await main.call("_on_start", false) # it waits for the street behind the title: nothing is staged under the loading card
	g.connect("player_down", func() -> void: downs += 1)
	return true


func put(at: Vector3, facing: Vector3 = Vector3.FORWARD) -> void:
	s.set("virtual_input", {})
	s.call("teleport", at, facing)


func spawn_boss() -> Node3D:
	boss = crowd.call("spawn", "boss", center, {"tag": "mission", "hp": 600.0, "center": center})
	return boss


## One physics tick with these inputs.
func step(v: Dictionary = {}) -> void:
	s.set("virtual_input", v)
	await physics_frame
	t += 1.0 / 120.0


func wait(seconds: float, v: Dictionary = {}) -> void:
	var end := t + seconds
	while t < end:
		await step(v.duplicate())


func pos() -> Vector3:
	return s.global_position


func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func steer(v: Dictionary, at: Vector3) -> void:
	var f := flat(s.get("velocity"))
	if f.length() < 0.5:
		f = flat(s.get("heading"))
	var to := flat(at - pos())
	var a := f.signed_angle_to(to, Vector3.UP)
	v["fwd"] = 1.0
	if a > 0.04:
		v["left"] = clampf(a * 4.0, 0.35, 1.0)
	elif a < -0.04:
		v["right"] = clampf(-a * 4.0, 0.35, 1.0)
	# too tight to carve: scrub speed and pivot
	if absf(a) > 1.7 and to.length() < 9.0 and f.length() > 5.0:
		v["back"] = 1.0
		v.erase("fwd")


func balance(v: Dictionary) -> void:
	if fmod(t, 0.1) < 1.0 / 120.0:
		var b: float = s.get("balance")
		_correct = -signf(b) if absf(b) > 0.18 else 0.0
	v.erase("left")
	v.erase("right")
	if _correct > 0.0:
		v["right"] = 1.0
	elif _correct < 0.0:
		v["left"] = 1.0


func tap(v: Dictionary, action: String) -> void:
	if fmod(t, 0.3) < 0.15:
		v[action] = 1.0


## The bot: what a player who has read the subtitles would press this tick.
func think() -> Dictionary:
	var v := {}
	if not is_instance_valid(boss) or not boss.get("alive"):
		return v
	var phase: int = boss.get("phase")
	var st: int = s.get("state")
	if st == GRIND or st == MANUAL:
		balance(v)
	if phase == 1:
		if boss.get("shield_down"):
			_ram(v)
		else:
			_grind_couplings(v)
		# thugs in the way get the board
		for a: Node3D in crowd.get("actors"):
			if a != boss and a.get("alive") and a.global_position.distance_to(pos()) < 2.6:
				tap(v, "attack")
	else:
		_duel(v)
	return v


func _grind_couplings(v: Dictionary) -> void:
	var arena: Node3D = boss.get("arena")
	var live: Array = arena.get("live")
	var at: PackedVector3Array = arena.get("couplings")
	var dirs: PackedVector3Array = arena.get("coupling_dir")
	if _target < 0 or not live[_target]:
		_target = -1
		for i in live.size():
			if live[i] and (_target < 0 or at[i].distance_to(pos()) < at[_target].distance_to(pos())):
				_target = i
		_stage = 0
		if s.get("state") == GRIND:
			# hop off the rail the last one was on
			tap(v, "ollie")
			return
	if _target < 0:
		return
	var c := at[_target]
	var tan := flat(dirs[_target]).normalized()
	_stage_t += 1.0 / 120.0
	# ride along the grindable from whichever end is nearer
	if _stage == 0:
		if (pos() - c).dot(tan) > 0.0:
			tan = -tan
		var start := c - tan * 6.5
		start = center + flat(start - center).limit_length(14.0)
		steer(v, start)
		if flat(pos() - start).length() < 2.5 or _stage_t > 6.0:
			_stage = 1 if tan == flat(dirs[_target]).normalized() else 2
			_stage_t = 0.0
		return
	if _stage == 2:
		tan = -tan
	var along := (pos() - c).dot(tan)
	var d := flat(pos() - c).length()
	steer(v, c + tan * clampf(along + 3.0, -2.0, 4.0))
	if d < 5.5 and d > 3.6 and along < 0.0:
		v["ollie"] = 1.0
	if d < 3.8:
		v["grind"] = 1.0
	if s.get("state") == GRIND:
		balance(v)
	elif along > 3.5 or _stage_t > 6.0:
		_stage = 0
		_stage_t = 0.0


## Shield down: go out past a ramp, come back over it, swing in the air.
func _ram(v: Dictionary) -> void:
	var out := flat(boss.global_position - center).normalized()
	var run_up := center + out * 14.8
	var r := flat(pos() - center).length()
	var off := absf(flat(pos() - center).dot(out.cross(Vector3.UP)))
	if _stage != 3 and _stage != 4:
		_stage = 3
		_stage_t = 0.0
	_stage_t += 1.0 / 120.0
	if _stage == 3:
		steer(v, run_up)
		if flat(pos() - run_up).length() < 2.0:
			_stage = 4
			_stage_t = 0.0
		return
	steer(v, center + out * clampf(r - 4.0, 0.0, 9.0))
	# turn on the spot at the far end and set off straight: a carved turn there takes him past the side of the ramp
	var face_ := flat(s.get("heading"))
	if r > 12.2 and absf(face_.signed_angle_to(-out, Vector3.UP)) > 0.3:
		v.erase("fwd")
		if flat(s.get("velocity")).length() > 2.5:
			v["back"] = 1.0
		return
	if r < 11.6 and r > 9.4 and off < 2.2:
		v["ollie"] = 1.0
	if flat(boss.global_position - pos()).length() < 3.3 and s.get("state") == AIR:
		tap(v, "attack")
	# past the side of the ramp there is nothing to win: round again, further out
	if r < 4.0 or _stage_t > 5.0 or off > 3.5 and r > 12.0 or off > 1.9 and r > 10.8 and r < 12.4:
		_stage = 3
		_stage_t = 0.0


func _duel(v: Dictionary) -> void:
	var mode: int = boss.get("mode")
	var mode_t: float = boss.get("mode_t")
	var bp := boss.global_position
	var away := flat(pos() - bp)
	var d := away.length()
	away = away.normalized() if d > 0.1 else Vector3.BACK
	tap(v, "blast")
	# cruise a ring round him: never stand still, never inside punching range
	var spot := center + flat(pos() - center).normalized().rotated(Vector3.UP, 0.7) * 9.0
	if flat(spot - bp).length() < 5.0:
		spot = bp + away * 7.0
	match mode:
		M_STUNNED:
			spot = bp
			if d < 3.2:
				tap(v, "attack")
			if boss.get("phase") == 3 and not s.get("overclock"):
				tap(v, "overclock")
		M_DASH_WARN, M_DASH:
			var dir: Vector3 = boss.get("dash_dir")
			var side := dir.cross(Vector3.UP)
			if side.dot(flat(pos() - bp)) < 0.0:
				side = -side
			spot = pos() + side * 6.0
		M_SWIPE:
			spot = bp + away * 9.0
	spot = center + flat(spot - center).limit_length(13.5)
	if boss.get("limo_p") >= 0.0:
		var from: Vector3 = boss.get("limo_from")
		var dir: Vector3 = boss.get("limo_dir")
		var rel := flat(pos() - from)
		var perp := rel - dir * rel.dot(dir)
		if perp.length() < 3.5:
			spot = pos() + (perp.normalized() if perp.length() > 0.1 else dir.cross(Vector3.UP)) * 6.0
	steer(v, spot)
	if mode == M_SLAM:
		var gap: float = d - float(boss.get("ring_r"))
		if gap > 2.2 and gap < 6.0:
			v["ollie"] = 1.0
	elif mode == M_LASER:
		if boss.get("sweep_high"):
			v["ollie"] = 1.0
		else:
			var mine := atan2(pos().z - bp.z, pos().x - bp.x)
			var diff := fposmod(mine - float(boss.get("sweep")), PI)
			var eta := diff / 1.5 + maxf(0.0, 0.9 - mode_t)
			if eta > 0.22 and eta < 0.6:
				v["ollie"] = 1.0


# --- capture ------------------------------------------------------------------

func save(path: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)


func play_for(seconds: float) -> void:
	var end := t + seconds
	while t < end:
		g.set("hp", g.get("max_hp"))
		await step(think())


## Play on until the boss reaches one of these modes, near enough and clear of the rider on screen.
func play_to(modes: Array, limit: float, into: float = 0.0) -> void:
	var end := t + limit
	while t < end:
		g.set("hp", g.get("max_hp"))
		await step(think())
		var cam := root.get_camera_3d()
		var chest: Vector3 = boss.call("focus_point")
		if not modes.has(boss.get("mode")) or float(boss.get("mode_t")) < into or not cam.is_position_in_frustum(chest):
			continue
		var apart := cam.unproject_position(chest).distance_to(cam.unproject_position(pos() + Vector3.UP))
		# the second half of the wait takes any frame with him in it
		if apart > 220.0 and s.get("state") != 6 and boss.global_position.distance_to(pos()) < 9.0 or t > end - limit * 0.3:
			return


func _run() -> void:
	if not await boot():
		quit(1)
		return
	var out := OS.get_environment("SHOT").get_base_dir()
	put(center + Vector3(0, 0.2, 12))
	spawn_boss()
	await play_to([1, 2], 4.0)
	await play_for(2.5)
	await play_to([1], 8.0, 0.4)
	await save(out + "/boss_p1.png")
	await play_for(1.5)
	await save(out + "/boss_p1b.png")
	boss.call("_apply", 600.0)
	await play_for(0.5)
	await save(out + "/boss_fall.png")
	await play_to([M_SWIPE, M_IDLE], 14.0, 0.5)
	await save(out + "/boss_p2.png")
	await play_to([M_DASH_WARN], 14.0, 0.6)
	await save(out + "/boss_p2b.png")
	await play_to([M_STUNNED], 5.0, 0.3)
	await save(out + "/boss_p2c.png")
	boss.set("hp", 201.0)
	boss.call("_apply", 1.0)
	await play_to([M_LASER, M_IDLE], 12.0, 0.5)
	await save(out + "/boss_p3.png")
	await play_to([M_DASH_WARN, M_SWIPE], 8.0, 0.4)
	await save(out + "/boss_p3b.png")
	boss.set("_warned_finish", true)
	boss.call("take_hit", 9999.0, Vector3.ZERO, "coin")
	boss.set("hp", 1.0)
	boss.call("take_hit", 9999.0, Vector3.ZERO, "coin")
	await create_timer(0.9, true, false, true).timeout
	await save(out + "/boss_end.png")
	quit()
