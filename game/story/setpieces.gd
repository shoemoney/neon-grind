class_name SetPieces
extends RefCounted
## Goal types behind the bespoke missions: convoy hopping, courier chase, power rails, blackout,
## drone stealth, shutter defence and one-combo checkpoint lines.

const ROOF_HEIGHT := 1.0
const RIDE_TIME := 1.0 ## skitch this long for a car to count
const SPOT_RADIUS := 3.5
const BLUE := Color("#19B5FF")
const AMBER := Color("#FFB020")
const WAVES: Array[int] = [3, 4, 5]
const SHUTTER_DPS := 0.6 ## per raider at the door
const SHUTTER_FIX := 0.004 ## shutter health per combo point banked near the door
const FLOOD_START := 24.0

var m: Missions
var flood: Flood
var _flood_gap := FLOOD_START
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
				var car := _vehicle(lane, start + 14.0 + 13.0 * i, 6.0)
				car.name = "Convoy%d" % i
		"chase":
			var lane := m.limo_lane()
			var from := G.player.position if G.player else m.mark("neon_row")
			var car := _vehicle(lane, lane.closest(from)["dist"] + 30.0, 11.0)
			var tag := Label3D.new()
			tag.text = "COURIER"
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
				d.position = mid + side * 9.0
				drones.append(d)
				m.add_step_node(d)
			g["drones"] = drones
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

## What a step brings with it besides its goals. `carry` keeps the flood where it was between two steps.
func enter(step: Dictionary, retrying: bool) -> void:
	if step.has("blackout"):
		blackout(step["blackout"])
	if step.has("heat"):
		G.add_heat(maxf(0.0, float(step["heat"]) - G.heat))
	if step.get("flood", false) and G.player:
		flood = Flood.new()
		var fresh: bool = retrying or m.step_index == 0
		flood.grace = 1.5 if fresh else 0.0
		m.add_step_node(flood)
		flood.place(G.player.position.z + (FLOOD_START if fresh else _flood_gap))

func tick_step(pos: Vector3, delta: float) -> void:
	if flood == null:
		return
	var caught := flood.tick(pos, delta)
	_flood_gap = flood.gap(pos)
	G.boss_hp.emit("FLOOD  %d m" % maxi(0, int(_flood_gap)), clampf(1.0 - _flood_gap / Flood.LEASH, 0.02, 1.0))
	if caught:
		m.fail("The flood took you.")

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
		"party":
			m.turf.party(at, 8.0)

func tick(g: Dictionary, p: Node3D, pos: Vector3, state: int, moved: float, delta: float) -> void:
	match String(g["type"]):
		"hop":
			var on: Node = _riding(p, pos, state)
			var seen: Array = g["seen"]
			if on == null or seen.has(on.get_instance_id()):
				g["ride"] = 0.0
				return
			g["ride"] = float(g["ride"]) + delta
			var roof := state != Missions.SKITCH
			if roof or float(g["ride"]) >= RIDE_TIME:
				seen.append(on.get_instance_id())
				g["ride"] = 0.0
				m.play_sfx("pickup")
				m.advance(g, 1.0)
		"chase":
			var car: Node3D = g["car"]
			if car.position.distance_to(pos) < 7.0:
				m.advance(g, delta)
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

func _vehicle(lane: Rail, dist: float, speed: float) -> MissionTargets.Limo:
	var car := MissionTargets.Limo.new(lane)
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
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.8, 0.22, 0.8)
	body.mesh = box
	body.position.y = 5.0
	body.material_override = Look.mat("metal_dark")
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
	cone.material_override = mat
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
	for d: Node3D in g["drones"]:
		var t := pingpong(float(g["time"]) * 0.16 + float(d.get_meta("phase")), 1.0)
		d.position = (d.get_meta("a") as Vector3).lerp(d.get_meta("b"), t)
		if Vector2(pos.x - d.position.x, pos.z - d.position.z).length() < SPOT_RADIUS and absf(pos.y - d.position.y) < 4.0:
			seen = true
	var fast: bool = G.player != null and float(G.player.get("speed")) > 7.0
	var alert := clampf(float(g["alert"]) + delta * ((1.5 if fast else 0.9) if seen else -0.6), 0.0, 1.0)
	if alert != float(g["alert"]):
		g["alert"] = alert
		G.boss_hp.emit("DETECTED", alert if alert > 0.0 else -1.0)
	if alert >= 1.0:
		G.boss_hp.emit("", -1.0)
		m.fail("The drones spotted you.")

func _shutter() -> Node3D:
	var n := Node3D.new()
	var door := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5.0, 3.0, 0.15)
	door.mesh = bm
	door.position.y = 1.5
	door.material_override = Look.mat("metal_dark")
	n.add_child(door)
	for i in 4:
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(5.0, 0.04, 0.18)
		strip.mesh = sm
		strip.position.y = 0.5 + 0.7 * i
		strip.material_override = Markers.holo(BLUE, 1.0)
		n.add_child(strip)
	return n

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
		g["raiders"] = m.spawn_group("thug", door, WAVES[int(g["wave"])], "mission", {"guard": true, "radius": 16.0})
		G.toast.emit("Wave %d of %d" % [int(g["wave"]) + 1, WAVES.size()], "bad")
		G.boss_hp.emit("HQ SHUTTER", float(g["hp"]) / 100.0)
		return
	if prying > 0:
		g["hp"] = float(g["hp"]) - SHUTTER_DPS * prying * delta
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
	if alive and m.near(pos, g["pos"], float(g["radius"])):
		m.play_sfx("combo_tick")
		VFX.burst(pos, "coin")
		m.advance(g, 1.0)

# ---------------------------------------------------------------- blackout

## Screen-space darkness: everything inside the district box is multiplied down, lamps go out.
const DARK_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mul, cull_front, depth_test_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 lo;
uniform vec3 hi;
void fragment() {
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	vec3 world = (INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	vec3 inside = step(lo, world) * step(world, hi);
	ALBEDO = mix(vec3(1.0), vec3(0.2, 0.24, 0.4), inside.x * inside.y * inside.z);
}
"""

func blackout(district: String) -> void:
	restore()
	var rect := _district_rect(district)
	var volume := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(rect.size.x, 24.0, rect.size.y)
	volume.mesh = box
	var shader := Shader.new()
	shader.code = DARK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("lo", Vector3(rect.position.x, -6.0, rect.position.y))
	mat.set_shader_parameter("hi", Vector3(rect.end.x, 18.0, rect.end.y))
	mat.render_priority = -100 # before the drone cones and holograms, so they stay bright
	volume.material_override = mat
	volume.position = Vector3(rect.get_center().x, 6.0, rect.get_center().y)
	m.add_child(volume)
	_dark.append(volume)
	if G.city == null or not G.city.has_method("district_at"):
		return
	for n: Node in G.city.find_children("*", "Light3D", true, false):
		var light := n as Light3D
		if light.visible and G.city.call("district_at", light.global_position) == district:
			light.visible = false
			_dark.append(light)

func _district_rect(district: String) -> Rect2:
	if G.city:
		var areas: Array = (G.city.get_script() as Script).get_script_constant_map().get("AREAS", [])
		for area: Array in areas:
			if area[0] == district:
				return area[1]
	return Rect2(-53, -53, 106, 106)

func restore() -> void:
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
