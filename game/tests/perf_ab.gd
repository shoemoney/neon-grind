extends "res://tests/perf_fight.gd"
## What one part of the game costs a frame, measured in the same running fight: it is switched off for a few frames, on
## again, the next one off. Each off stretch is compared with the two on stretches beside it, so a busy box and a fight
## that changes under us cancel out. Frames are drawn as perf_fight draws them (one unshown draw a frame at the 60 cap).
## Env: AB = comma list of the switches below, SCENES, PERF_SECS per scene, SLICE = frames per stretch, PERF_LOG as ever.
##   both card locks: godot --path . --resolution 1920x1080 --script res://tests/perf_ab.gd

var _ab: PackedStringArray
var _slice := 15
var _n := 0 ## frames into this stretch
var _at := 0 ## stretches done: even = all on, odd = one off
var _off := "" ## what is off just now
var _undo: Array = [] ## [object, property, value] to put back
var _half := false ## hook_peds is on
var _ptick := 0


func _initialize() -> void:
	super()
	_ab = OS.get_environment("AB").split(",", false)
	_slice = int(OS.get_environment("SLICE")) if OS.has_environment("SLICE") else 15
	physics_frame.connect(_step_half)


## hook_peds: the walkers well away from him take every other physics step, twice as long.
func _step_half() -> void:
	if not _half:
		return
	_ptick += 1
	var actors: Array = crowd.get("actors")
	for i in actors.size():
		var a: Node3D = actors[i]
		if is_instance_valid(a) and not a.is_physics_processing() and (_ptick + i) % 2 == 0 and bool(a.get("alive")):
			a.call("step", 2.0 / 120.0)


func _frame() -> void:
	var before := _log.size()
	super()
	if _log.size() == before or _ab.is_empty():
		return
	var row: Dictionary = JSON.parse_string(_log[_log.size() - 1])
	row.ab = _off
	row.n = _n
	row.at = _at
	_log[_log.size() - 1] = JSON.stringify(row)
	_n += 1
	if not row.on:
		_restore()
		return
	if _n >= _slice:
		_n = 0
		_at += 1
		_restore()
		if _at % 2 == 1:
			_off = _ab[(_at / 2) % _ab.size()]
			_switch_off(_off)
	elif _off == "people_draw" or _off == "people_move":
		_switch_off(_off) # these put themselves back every time somebody thinks; a list, not a search of the tree


func _restore() -> void:
	if _half:
		_half = false
		for a: Node in crowd.get("actors"):
			if _is(a, "ped"):
				a.set_physics_process(true)
	for i in range(_undo.size() - 1, -1, -1):
		var u: Array = _undo[i]
		if is_instance_valid(u[0]):
			(u[0] as Object).set(u[1], u[2])
	_undo.clear()
	_off = ""


func _put(o: Object, property: String, value: Variant) -> void:
	var was: Variant = o.get(property)
	if was == value:
		return
	_undo.append([o, property, was])
	o.set(property, value)


func _all(type: String, under: Node = null) -> Array[Node]:
	return (under if under else root).find_children("*", type, true, false)


func _switch_off(what: String) -> void:
	match what:
		"nothing":
			pass
		"sun_shadow":
			for l: Node in _all("DirectionalLight3D"):
				_put(l, "shadow_enabled", false)
		"spot_shadows":
			for l: Node in _all("SpotLight3D") + _all("OmniLight3D"):
				_put(l, "shadow_enabled", false)
		"lights":
			for l: Node in _all("SpotLight3D") + _all("OmniLight3D"):
				_put(l, "visible", false)
		"city":
			_put(city, "visible", false)
		"parks":
			for c: Node in city.get_children():
				if _is(c, "skate_parks"):
					_put(c, "visible", false)
		"blocks":
			for c: Node in city.get_children():
				if _is(c, "city_blocks"):
					_put(c, "visible", false)
		"street_life":
			for c: Node in _all("Node3D"):
				if _is(c, "street_life"):
					_put(c, "visible", false)
					_put(c, "process_mode", Node.PROCESS_MODE_DISABLED)
		"missions":
			var m: Node = main.get("missions")
			for c: Node in m.get_children():
				if c is Node3D:
					_put(c, "visible", false)
		"traffic_draw":
			for c: Node in get_nodes_in_group("vehicles"):
				_put(c, "visible", false)
		"traffic_think":
			_put(main.get("traffic"), "process_mode", Node.PROCESS_MODE_DISABLED)
		"wheels":
			for c: Node in get_nodes_in_group("vehicles"):
				var w: Node = c.get("_wheel_node")
				if w:
					_put(w, "visible", false)
				if c.get("driver"):
					_put(c.get("driver"), "visible", false)
		"car_lamps":
			for c: Node in get_nodes_in_group("vehicles"):
				_put(c.get("_lights"), "visible", false)
		"interp":
			_put(self, "physics_interpolation", false)
		"anim":
			for h: Node in _all("Node3D"):
				if h is Humanoid and str(h.get("kind")) != "hero":
					_put(h, "process_mode", Node.PROCESS_MODE_DISABLED)
		"people_far":
			var eye := root.get_camera_3d().global_position
			for h: Node in _all("Node3D"):
				if h is Humanoid and (h as Node3D).global_position.distance_to(eye) > 25.0:
					_put(h, "visible", false)
		"lights_far":
			var at := root.get_camera_3d().global_position
			for l: Node in _all("SpotLight3D") + _all("OmniLight3D"):
				if (l as Node3D).global_position.distance_to(at) > 30.0:
					_put(l, "visible", false)
		"hud_map":
			_put(main.get("hud").get("minimap"), "visible", false)
		"people_all":
			_put(crowd, "visible", false)
			_put(crowd, "process_mode", Node.PROCESS_MODE_DISABLED)
		"fans_all":
			for c: Node in crowd.get_children():
				if _is(c, "audience") or _is(c, "fan"):
					_put(c, "visible", false)
					_put(c, "process_mode", Node.PROCESS_MODE_DISABLED)
		"rider_all":
			_put(main.get("visual"), "process_mode", Node.PROCESS_MODE_DISABLED)
		"hook_far45": # ai/ped.gd lod(): people stop being posed past 45 m, as 1.1.0 had it
			var lens := root.get_camera_3d().global_position
			for a: Node in crowd.get("actors"):
				if _is(a, "ped") or _is(a, "fan"):
					var v: Node3D = a.get("vis")
					if v and v.global_position.distance_to(lens) > 45.0:
						_put(v, "process_mode", Node.PROCESS_MODE_DISABLED)
		"hook_still": # ai/actor.gd: who stands or sits about, well away from him, takes no physics step
			var him: Vector3 = s.global_position
			for a: Node in crowd.get("actors"):
				if (_is(a, "fan") or _is(a, "ped") and a.get("loiter")) and (a as Node3D).global_position.distance_to(him) > 8.0:
					_put(a, "process_mode", Node.PROCESS_MODE_DISABLED)
		"no_doze": # minus what the sleeping fans save
			_put(crowd.get("audience"), "doze", false)
		"hook_peds": # ai/ped.gd: a walker far from him is stepped every other tick
			_half = true
			for a: Node in crowd.get("actors"):
				if _is(a, "ped") and (a as Node3D).global_position.distance_to(s.global_position) > 12.0:
					a.set_physics_process(false)
		"audience_draw":
			for c: Node in crowd.get_children():
				if c is Node3D and (_is(c, "fan") or _is(c, "stand") or _is(c, "crowdstand") or _is(c, "sparks") or c is StaticBody3D):
					_put(c, "visible", false)
		"audience_think":
			for c: Node in crowd.get_children():
				if _is(c, "audience") or _is(c, "fan"):
					_put(c, "process_mode", Node.PROCESS_MODE_DISABLED)
		"people_draw":
			for a: Node in crowd.get("actors"):
				_put(a.get("vis"), "visible", false)
		"people_move":
			for a: Node in crowd.get("actors"):
				var v: Node = a.get("vis")
				if v:
					_put(v, "process_mode", Node.PROCESS_MODE_DISABLED)
		"people_think":
			_put(crowd, "process_mode", Node.PROCESS_MODE_DISABLED)
		"people_shadow":
			for h: Node in _all("MeshInstance3D", crowd):
				_put(h, "cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		"modifiers":
			for m: Node in _all("SkeletonModifier3D"):
				if not _is(m, "physicalbonesimulator3d"):
					_put(m, "active", false)
		"alive":
			for m: Node in _all("SkeletonModifier3D"):
				if _is(m, "alive"):
					_put(m, "active", false)
		"ragdoll_sim":
			for m: Node in _all("PhysicalBoneSimulator3D"):
				_put(m, "active", false)
		"mirror":
			for c: Node in get_nodes_in_group("look_mirror"):
				_put(c, "process_mode", Node.PROCESS_MODE_DISABLED)
		"look":
			_put(main.get("look"), "process_mode", Node.PROCESS_MODE_DISABLED)
		"particles":
			for p: Node in _all("GPUParticles3D") + _all("CPUParticles3D"):
				_put(p, "visible", false)
		"hud":
			_put(main.get("hud"), "visible", false)
		"rider_draw":
			_put(main.get("visual"), "visible", false)
		"small_shadows":
			for m: Node in _all("MeshInstance3D"):
				var mi := m as MeshInstance3D
				if mi.mesh != null and mi.mesh.get_aabb().get_longest_axis_size() < 0.6:
					_put(mi, "cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
		_:
			printerr("AB unknown switch ", what)


func _is(n: Node, script_name: String) -> bool:
	var sc: Script = n.get_script()
	if sc != null and sc.resource_path.get_file().get_basename() == script_name:
		return true
	return n.get_class().to_lower() == script_name or str(n.name).to_lower().begins_with(script_name)
