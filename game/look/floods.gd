extends Node3D
## Hover lamps: warm pools of light over the places people skate, dark ground between them. They hang
## where the city has most rail and ledge, so the light itself points out the next line.

const MAX := 64
const PER_DISTRICT := 15
const CELL := 15.0
const HEIGHT := 8.0
const APART := 15.0
const ARENA_LAMPS := 5
const ARENA_POWER := 20.0 ## the floor is black marble: it takes this much to lift it a shade off the coats that stand on it
const HERO_LAYER := 1 << 10
const COLORS := {
	"Diamond Plaza": Color("ffc083"), "Neon Row": Color("ff9d7a"), "The Cut": Color("b4e4ee"),
	"Razorback Yard": Color("ffb27a"), "Chrome Heights": Color("ffdfae"),
}
const POWER := {"Diamond Plaza": 13.0, "Neon Row": 9.0, "The Cut": 11.0, "Razorback Yard": 8.0, "Chrome Heights": 9.0} ## the yard is orange already

var spots: Array[SpotLight3D] = []
var _rig: Node3D ## under the city, so that whatever turns the city's lights off reaches these too

## A fight: lamps in the colour of a warning go white, so red and gold on the floor are the enemy's.
func hush(k: float) -> void:
	for l in spots:
		if is_instance_valid(l) and l.has_meta("own"):
			l.light_color = (l.get_meta("own") as Color).lerp(Color(0.84, 0.9, 1.0), 0.8 * k)

func warm(_at: Vector3) -> void:
	pass

## Where the lamps go: cells ranked by the length of rail in them, no two closer than APART.
static func plan(rails: Array) -> Array[Vector3]:
	var cells: Dictionary = {}
	for r: Object in rails:
		var length: float = r.get("length")
		if r.get("closed") == true and length > 160.0:
			continue # the monorail loop is its own light
		var d := 0.75
		while d < length:
			var p: Vector3 = r.call("sample", d)
			var key := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			var c: Array = cells.get_or_add(key, [Vector3.ZERO, 0.0])
			c[0] += p
			c[1] += 1.0
			d += 1.5
	var list: Array = cells.values()
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var out: Array[Vector3] = []
	for c: Array in list:
		var at: Vector3 = (c[0] as Vector3) / float(c[1])
		if out.all(func(o: Vector3) -> bool: return Vector2(o.x - at.x, o.z - at.z).length() > APART):
			out.append(at)
	return out

func adopt(city: Node3D) -> void:
	if is_instance_valid(_rig):
		_rig.queue_free()
	spots.clear()
	_rig = Node3D.new()
	_rig.name = "HoverLamps"
	city.add_child(_rig)
	var space := city.get_world_3d().direct_space_state
	var heads: Array[Transform3D] = []
	var count: Dictionary = {}
	var arena: Vector3 = (city.get("marks") as Dictionary).get("boss_arena", Vector3.INF)
	if arena.is_finite(): # cold steel light on the boss floor: red and gold warnings, and the people, stand out on it
		for i in ARENA_LAMPS:
			heads.append(_hang(arena + Vector3(cos(TAU * i / ARENA_LAMPS), 0.0, sin(TAU * i / ARENA_LAMPS)) * 11.5 + Vector3.UP * 11.0, Color("b4ccff"), ARENA_POWER))
			spots[-1].spot_range = 19.0
			spots[-1].spot_angle = 38.0
	for at in plan(city.get("rails")):
		if spots.size() >= MAX:
			break
		if at.distance_to(arena) < 26.0:
			continue # warm light on that floor would read as a warning
		var up := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.UP * (HEIGHT + 2.0), 1)
		var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at + Vector3.DOWN * 5.0, 1)
		var floor_hit := space.intersect_ray(down)
		if not space.intersect_ray(up).is_empty() or floor_hit.is_empty():
			continue # indoors, or a wire high over the street
		var district: String = city.call("district_at", at)
		count[district] = int(count.get(district, 0)) + 1
		if count[district] > PER_DISTRICT + (5 if district == "Diamond Plaza" else 0):
			continue
		heads.append(_hang(at + Vector3.UP * HEIGHT, COLORS.get(district, COLORS["Diamond Plaza"]), POWER.get(district, 10.0)))
	_heads(heads)

func _hang(at: Vector3, color: Color, power: float) -> Transform3D:
	var l := SpotLight3D.new()
	l.position = at
	l.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	l.light_color = color
	if color.r > color.b + 0.2:
		l.set_meta("own", color)
	l.light_energy = power
	l.light_cull_mask = 0xFFFFF & ~HERO_LAYER # he brings his own light: under these his black jacket went pale and back
	l.spot_range = HEIGHT + 6.0
	l.spot_angle = 33.0
	l.spot_angle_attenuation = 0.9
	l.spot_attenuation = 0.5
	l.light_specular = 0.25
	l.light_volumetric_fog_energy = 0.9
	l.distance_fade_enabled = true
	l.distance_fade_begin = 70.0
	l.distance_fade_length = 25.0
	l.add_to_group("look_flood") # best places first: lower tiers hide the tail
	_rig.add_child(l)
	spots.append(l)
	return Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.12)

## The lamp itself: a dark disc with a glowing underside, one draw for all of them.
func _heads(at: Array[Transform3D]) -> void:
	for part: Array in [[0.34, 0.12, 0.0, Look.mat("metal_dark")], [0.26, 0.05, -0.08, Look.neon(Color("ffd9a8"), 2.4)]]:
		var disc := CylinderMesh.new()
		disc.top_radius = float(part[0]) * 0.75
		disc.bottom_radius = part[0]
		disc.height = part[1]
		disc.radial_segments = 16
		disc.rings = 0
		disc.material = part[3]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = disc
		mm.instance_count = at.size()
		for i in at.size():
			mm.set_instance_transform(i, at[i].translated(Vector3.UP * float(part[2])))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_rig.add_child(mi)
