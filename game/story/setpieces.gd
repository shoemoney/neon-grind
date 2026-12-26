class_name SetPieces
extends RefCounted
## Goal types behind the bespoke missions: convoy hopping, courier chase, power rails, blackout,
## drone stealth, shutter defence and one-combo checkpoint lines.

const Plain := preload("res://look/plain.gd")
const ROOF_HEIGHT := 1.0
const RIDE_TIME := 1.0 ## skitch this long for a car to count
const SPOT_RADIUS := 3.5
const BLUE := Color("#19B5FF")
const AMBER := Color("#FFB020")
const WAVES: Array[int] = [3, 4, 5]
const SHUTTER_DPS := 1.5 ## per raider at the door
const SEARCH_PACE := 3.0 ## m/s the drones' beat moves towards him ...
const SEARCH_WIDE := 24.0 ## ... and how far it goes to either side
const SHUTTER_FIX := 0.004 ## shutter health per combo point banked near the door
const GATE_COST := 4.0 ## metres the water gains for a gate he rides past
const FLOOD_START := 24.0
const COURIER := 11.0 ## m/s
const COURIER_STUCK := 6.5
const COURIER_PULL := 1.2 ## m/s more every second when he gets going again
const DARK := preload("res://story/dark.gdshader")
const Dam := preload("res://story/dam.gd")
const PEOPLE := 24 ## as many as the darkness knows
const LOOK_BACK := 2.3 ## seconds, on the wall clock
const ROLL_MOST := 1.3 ## seconds of play

var m: Missions
var flood: Flood
var _flood_gap := FLOOD_START
var dam: Node3D ## Voss ahead of the flood with his charges
var _trail: PackedVector3Array = [] ## where he was, for the blasts that run after him
var _blast_t := 0.0
var _pop: Array = [] ## [seconds, place]: explosions still to come
var _fizz: Array = [] ## [seconds, actor or place]: sparks still to come
var _shot := 0 ## counts look-back shots, so that a new game can call one off
var _look_left := false ## a look-back shot is running
var _roll := Vector3.ZERO ## which way he rolls by himself while the opening shot runs
var _roll_held := true
var _roll_t := 0.0
var _dark_mat: ShaderMaterial
var _dark: Array = [] ## the darkness volume and the lamps we switched off

func _init(missions: Missions) -> void:
	m = missions

func setup(g: Dictionary) -> void:
	match String(g["type"]):
		"hop":
			g["seen"] = []
			g["ride"] = 0.0
			var lane := m.limo_lane()
			var from := G.player.position if G.player else m.mark("neon_row")
			var start: float = lane.closest(from)["dist"]
			for i in int(g["count"]):
				var car := _vehicle(lane, start + 14.0 + 13.0 * i, 6.0, "convoy")
				car.name = "Convoy%d" % i
		"chase":
			var lane := m.limo_lane()
			var from := G.player.position if G.player else m.mark("neon_row")
			var car := _vehicle(lane, lane.closest(from)["dist"] + 30.0, COURIER, "courier")
			var tag := Label3D.new()
			tag.text = str(g.get("tag", "COURIER"))
			tag.font_size = 96
			tag.pixel_size = 0.006
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.modulate = Color("#FF2E88")
			tag.position.y = 2.6
			car.add_child(tag)
			g["car"] = car
		"power":
			var rails := power_rails(String(g["district"]), int(g["count"]))
			var marks: Array[Node3D] = []
			for r in rails:
				var n := _rail_glow(r)
				marks.append(n)
				m.add_step_node(n)
			g["rails"] = rails
			g["marks"] = marks
			g["metres_on"] = [0.0, 0.0, 0.0]
			g["need"] = float(rails.size())
		"stealth":
			var from := G.player.position if G.player else m.mark("plaza")
			var to := m.goal_pos(g)
			var side := (to - from).cross(Vector3.UP).normalized()
			var drones: Array[Node3D] = []
			for i in 3:
				var mid := from.lerp(to, 0.3 + 0.22 * i)
				var d := _drone()
				d.set_meta("a", mid + side * 9.0)
				d.set_meta("b", mid - side * 9.0)
				d.set_meta("phase", i * 0.33)
				d.set_meta("off", 0.0)
				d.position = mid + side * 9.0
				drones.append(d)
				m.add_step_node(d)
			g["drones"] = drones
			g["side"] = side
			g["alert"] = 0.0
			g["time"] = 0.0
		"defend":
			var at := m.mark(g["at"])
			var door := _shutter()
			door.position = at
			m.add_step_node(door)
			g["door"] = door
			g["door_pos"] = at
			g["hp"] = 100.0
			g["wave"] = int(g.get("from_wave", 0)) - 1
			g["raiders"] = []
			g["need"] = float(WAVES.size())

## What a step brings with it besides its goals. On a retry the flood starts back at its first stage.
func enter(step: Dictionary, retrying: bool) -> void:
	if step.has("blackout"):
		blackout(step["blackout"])
	if step.get("duel", false):
		_nova_off(true)
	if step.get("emp", false): # after the lights: restoring them brings Nova back as well
		emp(G.player.position if G.player else m.mark("heights"))
	_trail.clear()
	_blast_t = 0.6
	if step.get("fuse", false) and m._flyby and not retrying:
		var yard := m.mark("yard")
		m._flyby.call("fly", yard, ((m.mark("hq") - yard) * Vector3(1, 0, 1)).normalized())
	if step.has("heat"):
		G.add_heat(maxf(0.0, float(step["heat"]) - G.heat))
	if step.get("flood", false) and G.player:
		flood = Flood.new()
		var fresh: bool = retrying or m.step_index == 0
		flood.ease = maxf(0.7, 1.0 - 0.15 * m._fails) # it takes a good third of the first tries, not the second
		if step.get("charges", false): # steering round them costs him about this much
			flood.ease *= 0.9
		flood.grace = 1.5 if fresh else 0.0
		m.add_step_node(flood)
		flood.place(G.player.position.z + (FLOOD_START if fresh else _flood_gap))
	if step.get("charges", false) and G.player:
		dam = Dam.new(m)
		m.add_child(dam) # not a step node: he flies on after the last gate

func tick_step(pos: Vector3, delta: float) -> void:
	if m._step.get("fuse", false):
		_tick_fuse(pos, delta)
	if flood == null:
		return
	if is_instance_valid(dam):
		dam.call("tick", pos, m._pget(G.player, &"velocity", Vector3.ZERO), delta)
		if m._step_age > 1.0 and m._step_age - delta <= 1.0 and m._clock >= m._voice_until:
			m.say("taunt_1")
	var caught := flood.tick(pos, delta, int(m._pget(G.player, &"state", 0)) == Missions.BAIL)
	_flood_gap = flood.gap(pos)
	if _flood_gap < Flood.CLOSE and flood.grace < -1.0:
		m.bark(["m3_close"] as Array[String], "flood", 14.0)
	G.boss_hp.emit("FLOOD  %d m" % maxi(0, int(_flood_gap)), clampf(1.0 - _flood_gap / Flood.LEASH, 0.02, 1.0))
	if caught:
		m.fail("The flood took you.")

## Beside a gate instead of through it, with the water behind him: that costs him some of his lead.
func passed_by(gate: Vector3, pos: Vector3) -> bool:
	if flood == null or pos.z > gate.z - 5.0:
		return false
	flood.place(maxf(flood.front - GATE_COST, pos.z + 2.5)) # it never takes him there and then
	G.toast.emit("Gate missed: the water gains", "bad")
	return true

## The Yard goes up behind him, one blast after the other, always where he has just been.
func _tick_fuse(pos: Vector3, delta: float) -> void:
	if _trail.is_empty() or _trail[-1].distance_to(pos) > 1.0:
		_trail.append(pos)
	_blast_t -= delta
	if _blast_t > 0.0:
		return
	_blast_t = 0.42
	var i := _trail.size() - 1
	while i > 0 and _trail[i].distance_to(pos) < 7.0:
		i -= 1
	var at := _trail[i] if _trail[i].distance_to(pos) >= 6.0 else m.mark("yard")
	_explode(at + Vector3(randf_range(-2.5, 2.5), 0.8, randf_range(-2.5, 2.5)), 0.35)

func _explode(at: Vector3, shake: float) -> void:
	VFX.burst(at, "explosion")
	Juice.shake(shake)
	var sfx := m.get_node_or_null(^"/root/Sfx")
	if sfx:
		sfx.call("play_at", "explosion", at)

## Blasts with a delay, so a finale is a run of them and never one frame full.
func tick_pops(delta: float) -> void:
	_tick_dark()
	for i in range(_fizz.size() - 1, -1, -1):
		_fizz[i][0] -= delta
		if _fizz[i][0] <= 0.0:
			var who: Variant = _fizz[i][1]
			_fizz.remove_at(i)
			if who is Vector3 or is_instance_valid(who):
				VFX.burst((who if who is Vector3 else (who as Node3D).global_position + Vector3.UP * randf_range(0.3, 1.3)) as Vector3, "ricochet")
	for i in range(_pop.size() - 1, -1, -1):
		_pop[i][0] -= delta
		if _pop[i][0] <= 0.0:
			_explode(_pop[i][1], 0.5)
			_pop.remove_at(i)

## The darkness over nothing, so that its shader is there before the first blackout.
func warm_dark() -> Node3D:
	var n := MeshInstance3D.new()
	n.mesh = BoxMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = DARK
	n.material_override = mat
	return n

func filming() -> bool:
	return _look_left

## Quitting, or something else begins: nothing of this may go off in the next one.
func drop_waiting() -> void:
	_pop.clear()
	_fizz.clear()
	_trail.clear()
	_drop_dam()
	stop_roll()
	_shot += 1

## The package was never data: every light in the Heights goes out and Nova falls out of the sky.
func emp(at: Vector3) -> void:
	blackout(m.district_name(at))
	_nova_off(false)
	Juice.shake(0.6)
	m.play_sfx("glass")
	var n := 0
	var crowd := m.find_crowd()
	for a: Variant in ((crowd.get("actors") as Array).duplicate() if crowd else []):
		if Missions.alive(a) and (a as Node).get("kind") in ["drone", "enforcer"] and a.has_method("take_hit"):
			_pop.append([0.3 + 0.35 * n, (a as Node3D).position + Vector3.UP * 0.5])
			for k in 6: # they lie there and spark
				_fizz.append([0.2 + 0.35 * n + 0.45 * k, a])
			a.call("take_hit", 9999.0, Vector3(0, 3, 0), "emp")
			n += 1
	var traffic := m.get_tree().get_first_node_in_group("traffic") if m.is_inside_tree() else null
	for car: Node3D in (traffic.call("cops") if traffic else []):
		_pop.append([0.3 + 0.35 * n, car.position + Vector3.UP * 0.6])
		n += 1
	for i in range(n, 4): # nobody left to fall: the lobby cameras go instead
		_pop.append([0.3 + 0.35 * i, at + Vector3(randf_range(-9, 9), randf_range(4, 8), randf_range(-9, 9))])
	if traffic:
		traffic.call("dismiss_cops")
	G.add_heat(-5.0) # he got away with it: the hot money is his

## No police from here to the end of the step; `clear` also sends home the ones who are there.
func _nova_off(clear: bool) -> void:
	G.heat_locked = true
	if not m.is_inside_tree():
		return
	var combat := m.get_tree().get_first_node_in_group("combat")
	if combat and "police_enabled" in combat:
		combat.set("police_enabled", false)
	if not clear:
		return
	var crowd := m.find_crowd()
	if crowd and crowd.has_method("clear"):
		crowd.call("clear", "police")
	var traffic := m.get_tree().get_first_node_in_group("traffic")
	if traffic and traffic.has_method("dismiss_cops"):
		traffic.call("dismiss_cops")
	G.add_heat(-5.0)

func _nova_on() -> void:
	if not G.heat_locked:
		return
	G.heat_locked = false
	var combat := m.get_tree().get_first_node_in_group("combat") if m.is_inside_tree() else null
	if combat and "police_enabled" in combat:
		combat.set("police_enabled", true)

func _drop_dam() -> void:
	if is_instance_valid(dam):
		dam.queue_free()
	dam = null

## Mission 3 opens on this: he rolls, the sluice behind him goes up, and Voss comes out of the fire over his head.
func opening(at: Vector3, ahead: Vector3) -> void:
	var back := ((at - ahead) * Vector3(1, 0, 1)).normalized()
	if m._flyby:
		m._flyby.call("pass_over", at + back * 13.0, -back)
	_roll = -back
	_roll_held = true
	_roll_t = 0.0
	if G.player.has_method("set_input_enabled"):
		G.player.call("set_input_enabled", false)
	await _look_back(at, at + back * 20.0, false)
	stop_roll()

func stop_roll() -> void:
	if _roll == Vector3.ZERO:
		return
	_roll = Vector3.ZERO
	_shot += 1 # ends the shot
	if G.state != "play" or not is_instance_valid(G.player):
		return
	if G.player.has_method("set_input_enabled"):
		G.player.call("set_input_enabled", true)
	if m._rig():
		m._rig().call("chase")

## The lens looks back at him, and "forward" would turn him round: so he rolls on by himself and neither the clock nor
## the water runs. The ollie button ends it. False when no such shot is running.
func roll_in(p: Node3D, delta: float) -> bool:
	if _roll == Vector3.ZERO:
		return false
	_roll_t += delta
	if _roll_t > ROLL_MOST: # the shot goes by the wall clock; a machine that stutters must not carry him past the gates
		stop_roll()
		return false
	var combat := m.get_tree().get_first_node_in_group("combat")
	if combat:
		combat.set("_immune", 0.5)
	if int(m._pget(p, &"state", 0)) == Missions.GROUND:
		p.set("velocity", _roll * 7.0)
	var held := Input.is_action_pressed("ollie") or Input.is_action_pressed("interact")
	if m._pget(p, &"use_virtual_input", false):
		held = float((p.get("virtual_input") as Dictionary).get("ollie", 0.0)) > 0.5
	if held and not _roll_held:
		stop_roll()
	_roll_held = held
	return true

func rolling_in() -> bool:
	return _roll != Vector3.ZERO

## The picture a mission leaves you with.
func finale(kind: String, at: Vector3) -> void:
	match kind:
		"walls":
			m.paint_district(m.district_name(at))
			m.turf.party(at, 5.0)
			Juice.shake(0.4)
		"crash":
			for i in 3:
				VFX.burst(at + Vector3(randf_range(-2, 2), 0.8 + i * 0.5, randf_range(-2, 2)), "explosion" if i == 0 else "cash")
			m.turf.party(at, 4.0)
			Juice.shake(0.8)
			Juice.hitstop(0.12)
			m.play_sfx("explosion")
		"boom":
			for n in m.step_nodes():
				if n is MissionTargets.Crate:
					VFX.burst((n as Node3D).position + Vector3.UP * 0.6, "explosion")
			m.turf.party(at, 5.0)
			Juice.shake(1.0)
			m.play_sfx("explosion")
		"yard_boom":
			_look_back(at, m.mark("yard"))
		"party":
			m.turf.party(at, 8.0)
		"dam": # the wave has run into the end of the drain
			if is_instance_valid(dam):
				dam.call("leave")
			for i in 4:
				_pop.append([0.15 + 0.3 * i, at + Vector3(-7.0 + 4.6 * i, 1.0 + (i % 2) * 2.0, 9.0 + 3.0 * (i % 2))])
			Juice.shake(0.8)
			m.turf.party(at, 8.0)

## He is out and the Yard goes up behind him. The lens rides backwards in front of him, low, in slow motion; the light is
## there at once, the bang and the blow come after it. The HUD waits until the results page is up.
func _look_back(at: Vector3, fire: Vector3, ends := true) -> void: ## `ends`: the results page is waiting behind it
	if not m.flyovers or not m.is_inside_tree() or m._rig() == null:
		for i in 4:
			_pop.append([0.1 * i, fire.lerp(at, 0.2 * i) + Vector3.UP * 1.5])
		return
	var tree := m.get_tree()
	var out := ((at - fire) * Vector3(1, 0, 1)).normalized()
	var side := out.cross(Vector3.UP)
	var home := m.get_parent()
	var menus := home.get_node_or_null(^"Menus") if home else null
	var hud := home.get_node_or_null(^"Hud") if home else null
	if menus and ends:
		menus.set_deferred("_pending_t", LOOK_BACK + 0.1) # else the results page would lie over it
	if hud:
		hud.set("visible", false)
	Juice.set_slow(0.35, "yard")
	_look_left = true
	_shot += 1
	var mine := _shot
	# [wall clock, metres behind him, to the side, size]
	var blasts: Array = [[0.1, 15.0, 1.5, 1.0], [0.5, 11.0, -5.0, 0.9], [0.85, 12.0, 6.0, 1.1], [1.3, 10.0, -8.0, 0.9]]
	var bangs: Array[float] = []
	var began := Time.get_ticks_msec()
	while is_instance_valid(G.player) and _shot == mine:
		var t := (Time.get_ticks_msec() - began) / 1000.0
		if t >= LOOK_BACK:
			break
		if ends: # he cannot see where he is going: he pulls up instead of riding into a wall as the page arrives
			var v: Variant = G.player.get("velocity")
			if v is Vector3:
				var flat := (v as Vector3) * Vector3(1, 0, 1)
				G.player.set("velocity", flat.move_toward(Vector3.ZERO, 22.0 * tree.root.get_process_delta_time()) + Vector3(0, (v as Vector3).y, 0))
		var here := G.player.global_position
		var u := t / LOOK_BACK
		m._rig().call("cinematic", here + out * lerpf(4.4, 2.9, u) + side * lerpf(1.3, 0.5, u) + Vector3.UP * lerpf(0.5, 0.75, u), here + Vector3.UP * lerpf(1.5, 1.25, u), 0.2)
		while not blasts.is_empty() and t >= float(blasts[0][0]):
			var b: Array = blasts.pop_front()
			_big_blast(here - out * float(b[1]) + side * float(b[2]) + Vector3.UP * 1.6, b[3])
			bangs.append(t + float(b[1]) * 0.014)
		while not bangs.is_empty() and t >= bangs[0]:
			bangs.pop_front()
			Juice.shake(1.1)
			m.play_sfx("explosion")
		await tree.process_frame
	_look_left = false
	Juice.set_slow(1.0, "yard")
	if not is_instance_valid(hud):
		return
	var wait := 0.0
	while ends and _shot == mine and is_instance_valid(menus) and str(menus.get("page")) == "" and wait < 1.5:
		await tree.process_frame
		wait += tree.root.get_process_delta_time()
	if is_instance_valid(hud) and G.state != "title":
		hud.set("visible", true)

## A fuel fire, three times a crate's: a ball, smoke that rolls over the street, and light that reaches him.
func _big_blast(at: Vector3, size: float) -> void:
	var n := Node3D.new()
	n.name = "FxYard"
	n.add_to_group("look_fx")
	m.add_child(n)
	n.global_position = at
	VFX._fire(n, 22, 1.0, 9.0 * size, 5.5 * size, 1.0, Color(0.05, 0.035, 0.04, 1.0), 2.2 * size, 4.0)
	VFX._fire(n, 20, 2.4, 9.0 * size, 5.0 * size, 0.0, Color(0.2, 0.2, 0.25, 0.9), 3.0 * size, 2.0)
	VFX._streaks(n, 130, 1.4, Color(1.0, 0.65, 0.2, 1.0), 22.0, 180.0, 0.06, 0.9, 5.0)
	VFX._quads(n, 30, 1.8, 0.26, 15.0, 80.0, VFX._debris_mesh())
	VFX._ring(n, Color(1.0, 0.7, 0.4, 1.0), 26.0 * size, 0.5)
	VFX._flash(n, Color(1.0, 0.55, 0.2), 11.0, 34.0, 1.1)
	Look.impact(1.0)
	m.get_tree().create_timer(3.0, false).timeout.connect(n.queue_free)

func tick(g: Dictionary, p: Node3D, pos: Vector3, state: int, moved: float, delta: float) -> void:
	match String(g["type"]):
		"hop":
			var on: Node = _riding(p, pos, state)
			var seen: Array = g["seen"]
			if on == null or seen.has(on.get_instance_id()):
				g["ride"] = 0.0
				# hanging on a car that has counted: say so once, or he waits for a number that will not move
				if on != null and seen.has(on.get_instance_id()) and on.get_instance_id() != int(g.get("told_on", 0)):
					if float(g.get("counted_t", 0.0)) <= 0.0:
						g["told_on"] = on.get_instance_id()
						G.toast.emit("That one already counts. Let go and grab the next", "info")
				g["counted_t"] = maxf(0.0, float(g.get("counted_t", 0.0)) - delta)
				return
			g["ride"] = float(g["ride"]) + delta
			var roof := state != Missions.SKITCH
			if roof or float(g["ride"]) >= RIDE_TIME:
				seen.append(on.get_instance_id())
				g["ride"] = 0.0
				g["counted_t"] = 2.5 # the pickup sound and the number say it first
				m.play_sfx("pickup")
				m.advance(g, 1.0)
		"chase":
			var car: MissionTargets.Limo = g["car"]
			var ahead := car.position.distance_to(pos)
			if ahead < 7.0:
				m.advance(g, delta)
			# out of reach he gets stuck in traffic until the skater is back on his bumper, and then he has to pull
			# away from a standstill: that is the moment to stay on him
			g["behind"] = float(g.get("behind", 0.0)) + delta if ahead > 7.0 else 0.0
			if (ahead > 32.0 or float(g["behind"]) > 12.0) and not g.get("stuck", false):
				g["stuck"] = true
				if not g.get("told", false):
					g["told"] = true
					G.toast.emit("He is stuck at a light. Catch up", "info")
			elif ahead < 6.0:
				g["stuck"] = false
			var stuck: bool = g.get("stuck", false)
			car.speed = move_toward(car.speed, COURIER_STUCK if stuck else COURIER, (6.0 if stuck else COURIER_PULL) * delta)
		"power":
			var rails: Array = g["rails"]
			var on_rail: Variant = p.get("rail")
			if state != Missions.GRIND:
				return
			for i in rails.size():
				var marks: Array[Node3D] = g["marks"]
				if on_rail == rails[i] and marks[i].visible:
					g["metres_on"][i] += moved
					if g["metres_on"][i] >= float(g["metres"]):
						marks[i].visible = false
						m.play_sfx("glass")
						VFX.burst(pos, "explosion")
						m.advance(g, 1.0)
		"stealth":
			_tick_stealth(g, pos, delta)
			if m.active != "" and m.near(pos, m.goal_pos(g), float(g["radius"])):
				G.boss_hp.emit("", -1.0)
				m.advance(g, 1.0)
		"defend":
			_tick_defend(g, delta)
		"line":
			_tick_line(g, p, pos, moved)

func targets(g: Dictionary, out: PackedVector3Array) -> void:
	match String(g["type"]):
		"hop":
			for n in m.step_nodes():
				if n is MissionTargets.Limo and not (g["seen"] as Array).has(n.get_instance_id()):
					out.append((n as Node3D).position)
		"chase":
			out.append((g["car"] as Node3D).position)
		"power":
			var rails: Array = g["rails"]
			for i in rails.size():
				if (g["marks"][i] as Node3D).visible:
					var r: Rail = rails[i]
					out.append(r.sample(r.length * 0.5))
		"stealth", "line":
			out.append(m.goal_pos(g))
		"defend":
			for a: Variant in g["raiders"]:
				if Missions.alive(a):
					out.append((a as Node3D).position)
			if out.is_empty():
				out.append(g["door_pos"])

## He is on a mission vehicle, skitching it or standing on it: whatever he is told now must not say to get on one.
func riding() -> bool:
	var p := G.player
	return p != null and _riding(p, p.position, int(m._pget(p, &"state", 0))) != null

## The car the player is skitching, or standing on top of.
func _riding(p: Node3D, pos: Vector3, state: int) -> Node:
	if state == Missions.SKITCH:
		var t: Variant = p.get("skitch_target")
		return t as Node if is_instance_valid(t) else null
	if state == Missions.AIR or state == Missions.BAIL:
		return null
	for v: Node3D in m.get_tree().get_nodes_in_group(&"vehicles"):
		var rel := v.global_transform.affine_inverse() * pos
		if rel.y > ROOF_HEIGHT and rel.y < 3.5 and absf(rel.x) < 1.3 and absf(rel.z) < 3.8:
			return v
	return null

func _vehicle(lane: Rail, dist: float, speed: float, look: String) -> MissionTargets.Limo:
	var car := MissionTargets.Limo.new(lane, look)
	car.dist = lane.wrap_dist(dist)
	car.speed = speed
	m.add_child(car)
	m.add_step_node(car)
	return car

## Longest spaced rails of the district, low ones first; topped up from anywhere.
func power_rails(district: String, count: int) -> Array:
	var all: Array = []
	if G.city:
		all = (G.city.get("rails") as Array).filter(func(r: Rail) -> bool:
			return r.kind != "curb" and not r.closed and r.length >= 8.0 and r.points[0].y < 3.0 and r.points[0].y > -1.0)
	# free-standing rails read better than plaza-edge ledges
	all.sort_custom(func(a: Rail, b: Rail) -> bool:
		return a.length > b.length if (a.kind == "rail") == (b.kind == "rail") else a.kind == "rail")
	var out: Array = []
	for wanted: String in [district, ""]:
		for r: Rail in all:
			if out.size() >= count:
				return out
			var mid := r.sample(r.length * 0.5)
			if mid.y > 3.5:
				continue
			# the Plaza's district runs on to HQ: keep to the square itself
			if wanted != "" and mid.distance_to(m.mark(Missions.DISTRICT_MARKS.get(wanted, "plaza"))) > 60.0:
				continue
			if wanted != "" and m.district_name(mid) != wanted:
				continue
			if out.all(func(o: Rail) -> bool: return o != r and o.sample(o.length * 0.5).distance_to(mid) > 8.0):
				out.append(r)
	return out

func _rail_glow(r: Rail) -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := 0.0
	while d < r.length:
		var a := r.sample(d) + Vector3.UP * 0.12
		var b := r.sample(minf(r.length, d + 0.7)) + Vector3.UP * 0.12
		var side := (b - a).cross(Vector3.UP).normalized() * 0.06
		st.set_normal(Vector3.UP)
		for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
			st.add_vertex(v)
		d += 1.1
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = Markers.holo(AMBER, 1.5)
	root.add_child(mi)
	var beam := Markers.beam(AMBER)
	beam.position = r.sample(r.length * 0.5)
	root.add_child(beam)
	return root

func warm_drone() -> Node3D:
	return _drone()

func warm_door() -> Node3D:
	return _shutter()

func _drone() -> Node3D:
	var n := Node3D.new()
	var body := (load("res://assets/models/cars/drone.glb") as PackedScene).instantiate() as Node3D
	body.position.y = 5.0
	body.scale = Vector3.ONE * 0.9
	n.add_child(body)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1
	cm.bottom_radius = SPOT_RADIUS
	cm.height = 5.0
	cm.cap_top = false
	cm.cap_bottom = false
	cone.mesh = cm
	cone.position.y = 2.5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(AMBER.r, AMBER.g, AMBER.b, 0.09)
	cone.material_override = Plain.tidy(mat)
	n.add_child(cone)
	var ring := Markers.side_ring()
	ring.scale = Vector3(SPOT_RADIUS, 1.0, SPOT_RADIUS)
	(ring.get_node(^"logo") as Node3D).visible = false
	n.add_child(ring)
	return n

## Drones sweep across the way out. A glowing board at speed gets noticed faster.
func _tick_stealth(g: Dictionary, pos: Vector3, delta: float) -> void:
	g["time"] = float(g["time"]) + delta
	var seen := false
	var ease_ := maxf(0.35, 1.0 - 0.5 * m._fails) # the next try is an easier one
	for d: Node3D in g["drones"]:
		var t := pingpong(float(g["time"]) * 0.16 + float(d.get_meta("phase")), 1.0)
		# the whole beat shifts to where he is: riding round the line they hang on is no way past them
		var beat := (d.get_meta("a") as Vector3).lerp(d.get_meta("b"), 0.5)
		var there := clampf((pos - beat).dot(g["side"]), -SEARCH_WIDE, SEARCH_WIDE)
		var off := move_toward(float(d.get_meta("off")), there, SEARCH_PACE * ease_ * delta)
		d.set_meta("off", off)
		d.position = (d.get_meta("a") as Vector3).lerp(d.get_meta("b"), t) + (g["side"] as Vector3) * off
		if Vector2(pos.x - d.position.x, pos.z - d.position.z).length() < SPOT_RADIUS and absf(pos.y - d.position.y) < 4.0:
			seen = true
	var fast: bool = G.player != null and float(G.player.get("speed")) > 7.0
	var alert := clampf(float(g["alert"]) + delta * ((1.6 if fast else 0.96) * ease_ if seen else -0.6), 0.0, 1.0)
	if alert != float(g["alert"]):
		g["alert"] = alert
		G.boss_hp.emit("DETECTED", alert if alert > 0.0 else -1.0)
	if alert >= 1.0:
		G.boss_hp.emit("", -1.0)
		m.fail("The drones spotted you.")

## The HQ's roller shutter: slats that catch the light, guides at both sides, a housing over it, a hazard foot with a
## lock and handles, and the light from inside showing under its edge.
func _shutter() -> Node3D:
	var n := Node3D.new()
	var slat := CylinderMesh.new()
	slat.top_radius = 0.11
	slat.bottom_radius = 0.11
	slat.height = 5.0
	slat.radial_segments = 8
	slat.rings = 0
	var ribs := SurfaceTool.new()
	for i in 13: # flattened front to back, so each is a rounded rib
		ribs.append_from(slat, 0, Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 0.7)) * Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.36 + 0.2 * i, 0)))
	var steel := StandardMaterial3D.new() # its own: the park's steels all come out black at night
	steel.albedo_color = Color(0.42, 0.48, 0.56)
	steel.metallic = 0.4
	steel.roughness = 0.32
	steel.emission_enabled = true
	steel.emission = Color(0.035, 0.05, 0.075)
	Plain.tidy(steel)
	_piece(n, ribs.commit(), steel, Vector3.ZERO)
	_piece(n, _bar_of(Vector3(5.5, 0.34, 0.42)), Look.mat("metal_dark"), Vector3(0, 3.02, 0)) # the drum's housing
	for x: float in [-2.6, 2.6]:
		_piece(n, _bar_of(Vector3(0.2, 3.0, 0.3)), steel, Vector3(x, 1.5, 0))
		_piece(n, _bar_of(Vector3(0.05, 2.9, 0.32)), Markers.holo(BLUE, 1.4), Vector3(x, 1.45, 0))
	_piece(n, _bar_of(Vector3(5.0, 0.2, 0.2)), Look.mat("hazard"), Vector3(0, 0.2, 0))
	var light := Markers.holo(Color("#FFD9A0"), 2.6)
	_piece(n, _bar_of(Vector3(4.9, 0.05, 0.12)), light, Vector3(0, 0.06, 0))
	var chrome := Look.mat("chrome")
	for face: float in [-1.0, 1.0]:
		_piece(n, _bar_of(Vector3(0.34, 0.26, 0.08)), chrome, Vector3(0, 0.55, face * 0.11)) # lock plate
		_piece(n, _bar_of(Vector3(0.05, 0.11, 0.02)), Markers.holo(AMBER, 2.0), Vector3(0, 0.55, face * 0.16))
		for x: float in [-1.5, 1.5]:
			_piece(n, _bar_of(Vector3(0.5, 0.07, 0.07)), chrome, Vector3(x, 0.4, face * 0.13))
	return n

static func _bar_of(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func _piece(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)

## Skating in front of the door patches it up.
func on_banked(g: Dictionary, total: int) -> void:
	if g["type"] != "defend" or g["done"] or G.player == null:
		return
	if (g["door_pos"] as Vector3).distance_to(G.player.position) < 45.0 and float(g["hp"]) < 100.0:
		g["hp"] = minf(100.0, float(g["hp"]) + total * SHUTTER_FIX)
		G.boss_hp.emit("HQ SHUTTER", float(g["hp"]) / 100.0)
		G.toast.emit("Combo patched the shutter: %d%%" % int(g["hp"]), "good")

func _tick_defend(g: Dictionary, delta: float) -> void:
	var raiders: Array = g["raiders"]
	var door: Vector3 = g["door_pos"]
	var left := 0
	var prying := 0
	for a: Variant in raiders:
		if Missions.alive(a):
			left += 1
			prying += 1 if (a as Node3D).position.distance_to(door) < 10.0 else 0
	if left == 0:
		g["wave"] = int(g["wave"]) + 1
		g["have"] = float(g["wave"])
		if int(g["wave"]) >= WAVES.size():
			g["done"] = true
			G.boss_hp.emit("", -1.0)
			return
		var crew: Array = m.spawn_group("thug", door, WAVES[int(g["wave"])] - (1 if int(g["wave"]) == WAVES.size() - 1 else 0), "mission", {"guard": true, "radius": 16.0})
		if int(g["wave"]) == WAVES.size() - 1: # the last crew brings somebody who takes doors off by hand
			crew.append_array(m.spawn_group("brute", door, 1, "mission", {"guard": true, "radius": 16.0}))
		g["raiders"] = crew
		G.toast.emit("Wave %d of %d" % [int(g["wave"]) + 1, WAVES.size()], "bad")
		G.boss_hp.emit("HQ SHUTTER", float(g["hp"]) / 100.0)
		return
	if prying > 0:
		g["hp"] = float(g["hp"]) - SHUTTER_DPS * maxf(0.5, 1.0 - 0.25 * m._fails) * prying * delta
		G.boss_hp.emit("HQ SHUTTER", maxf(0.0, float(g["hp"])) / 100.0)
		if float(g["hp"]) <= 0.0:
			G.boss_hp.emit("", -1.0)
			m.fail("The shutter buckled.")

## Reach the checkpoint with the combo still alive. Once it has started, dropping or banking it fails.
func _tick_line(g: Dictionary, p: Node3D, pos: Vector3, moved: float) -> void:
	var tricks: Variant = p.get("tricks")
	var alive: bool = tricks != null and tricks.call("active")
	# a teleport (retry, respawn) resets the attempt instead of failing it
	if moved == 0.0 and pos.distance_to(g.get("last", pos)) > 3.0:
		g["armed"] = false
	g["last"] = pos
	if alive:
		g["armed"] = true
	elif g.get("armed", false):
		m.fail("Combo broken.")
		return
	if alive and m.near(pos, g["pos"], float(g["radius"])) and int(tricks.call("total")) >= int(g.get("combo_min", 0)):
		m.play_sfx("combo_tick")
		VFX.burst(pos, "coin")
		m.advance(g, 1.0)

# ---------------------------------------------------------------- blackout

## Screen-space darkness: everything inside the district box is multiplied down, lamps go out.
func blackout(district: String) -> void:
	restore()
	var rect := _district_rect(district)
	var volume := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(rect.size.x, 24.0, rect.size.y)
	volume.mesh = box
	var mat := ShaderMaterial.new()
	mat.shader = DARK
	mat.set_shader_parameter("lo", Vector3(rect.position.x, -6.0, rect.position.y))
	mat.set_shader_parameter("hi", Vector3(rect.end.x, 18.0, rect.end.y))
	mat.render_priority = -100 # before the drone cones and holograms, so they stay bright
	volume.material_override = mat
	volume.position = Vector3(rect.get_center().x, 6.0, rect.get_center().y)
	m.add_child(volume)
	_dark.append(volume)
	_dark_mat = mat
	_tick_dark()
	if G.city == null or not G.city.has_method("district_at"):
		return
	for n: Node in G.city.find_children("*", "Light3D", true, false):
		var light := n as Light3D
		if light.visible and G.city.call("district_at", light.global_position) == district:
			light.visible = false
			_dark.append(light)

## Tells the darkness where everybody stands. The skater first, so he is never the one left out.
func _tick_dark() -> void:
	if _dark_mat == null or not is_instance_valid(G.player):
		return
	var heads: Array[Vector4] = []
	var tints: Array[Vector4] = []
	var fronts: Array[Vector4] = []
	var here := G.player.global_position
	var people: Array = [G.player]
	var crowd := m.find_crowd()
	for a: Variant in (crowd.get("actors") if crowd else []):
		if is_instance_valid(a) and (a as Node3D).is_visible_in_tree() and (a as Node3D).global_position.distance_to(here) < 45.0:
			people.append(a)
	for n: Node3D in people:
		if heads.size() >= PEOPLE:
			break
		var kind := str(n.get("kind")) if n != G.player else "hero"
		var at := n.global_position
		var top := at + Vector3.UP * 1.6
		var vis: Variant = n.get("vis") if n != G.player else (m.get_parent().get_node_or_null(^"RiderVisual") if m.get_parent() else null)
		var bones: Variant = vis.get("skeleton") if vis is Node3D and is_instance_valid(vis) else null
		if bones is Skeleton3D:
			var bone := (bones as Skeleton3D).find_bone("head")
			if bone >= 0:
				top = (bones as Skeleton3D).global_transform * (bones as Skeleton3D).get_bone_global_pose(bone).origin
		var front := (vis as Node3D).global_basis.z if vis is Node3D and is_instance_valid(vis) else Vector3.BACK
		var side: Color = BLUE if kind == "hero" else (AMBER if kind in ["enforcer", "drone"] else (Color("#8FA6C8") * 0.35 if kind.begins_with("ped") else Color("#FF2E88")))
		heads.append(Vector4(top.x, top.y, top.z, maxf(0.5, top.y - at.y)))
		tints.append(Vector4(side.r, side.g, side.b, 0.0 if kind == "hero" or kind.begins_with("ped") else 1.0))
		fronts.append(Vector4(front.x, 0.0, front.z, 0.0))
	_dark_mat.set_shader_parameter("count", heads.size())
	heads.resize(PEOPLE)
	tints.resize(PEOPLE)
	fronts.resize(PEOPLE)
	_dark_mat.set_shader_parameter("head", heads)
	_dark_mat.set_shader_parameter("tint", tints)
	_dark_mat.set_shader_parameter("facing", fronts)

func _district_rect(district: String) -> Rect2:
	if G.city:
		var areas: Array = (G.city.get_script() as Script).get_script_constant_map().get("AREAS", [])
		for area: Array in areas:
			if area[0] == district:
				return area[1]
	return Rect2(-53, -53, 106, 106)

func restore() -> void:
	if is_instance_valid(dam) and not dam.call("leaving"):
		_drop_dam()
	_nova_on()
	_dark_mat = null
	if flood != null:
		flood = null
		G.boss_hp.emit("", -1.0)
	for n: Variant in _dark:
		if not is_instance_valid(n):
			continue
		if n is Light3D:
			(n as Light3D).visible = true
		else:
			(n as Node).queue_free()
	_dark.clear()

func dark_count() -> int:
	return _dark.size()
