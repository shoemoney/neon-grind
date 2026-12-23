extends Node
## A counter-attack on a district that is ours, in one of four shapes: a crew to beat, walls to paint back,
## rails to grind clean, or a collector to ride down. All of them grow with what he holds.

enum { OPEN, WON, LOST }

const KINDS: Array[String] = ["crew", "paint", "wired", "collector"]
const TIME: Dictionary = {"crew": 120.0, "paint": 150.0, "wired": 150.0, "collector": 110.0}
const CREWS: Array = [
	["thug", "gunner", "rider", "brawler"],
	["thug", "gunner", "rider", "brawler", "brawler", "brute"],
	["thug", "gunner", "rider", "brawler", "brawler", "gunner", "brute", "brute"],
]
const GUARDS: Array[int] = [1, 2, 4] ## who comes along when beating them is not the point
const WALLS: Array[int] = [3, 4, 5]
const SAYS: Dictionary = {"crew": "Razorbacks are back in %s! Run them off", "paint": "Razorbacks are painting over %s! Take the walls back",
	"wired": "They wired our rails in %s! Grind the boxes off", "collector": "Their collector is working %s! Ride him down"}
const ROWS: Dictionary = {"crew": ["Drop them all", "raiders %d/%d"], "paint": ["Paint our walls back: hold [C] / (L3)", "walls %d/%d"],
	"wired": ["Grind the glowing rails", "rails %d/%d"], "collector": ["Ride the collector's bumper", "bumper %d/%d s"]}
const HOLD := 4.0 ## seconds on the collector's bumper
const CLOSE := 7.0
const METRES := 4.0

var m: Missions
var kind := ""
var district := ""
var tier := 0 ## 0: one or two districts, 1: three or four, 2: all five
var time_left := 0.0
var _men: Array = []
var _due: Array = [] ## [kind, place, options] still to be put in the world, one a frame
var _walls: Array = [] ## [index, was ours]
var _rails: Array = [] ## [rail, glow, metres ground]
var _car: MissionTargets.Limo
var _held := 0.0
var _was := Vector3.INF

func begin(kind_: String, where: String, held: int) -> void:
	clear(true)
	kind = kind_
	district = where
	tier = 0 if held < 3 else (1 if held < 5 else 2)
	time_left = TIME[kind]
	_held = 0.0
	_was = Vector3.INF
	var centre := m.mark(Missions.DISTRICT_MARKS[district])
	match kind:
		"paint":
			_flip_walls(centre)
		"wired":
			for r: Rail in _some_rails():
				var glow: Node3D = m.pieces.rail_glow(r) if m.pieces.has_method("rail_glow") else m.pieces._rail_glow(r)
				add_child(glow)
				_rails.append([r, glow, 0.0])
		"collector":
			var lane := m.limo_lane()
			_car = MissionTargets.Limo.new(lane)
			_car.speed = [8.0, 9.0, 10.0][tier]
			_car.dist = lane.closest(centre)["dist"]
			m.add_child(_car)
			var sign_ := Label3D.new()
			sign_.text = "COLLECTOR"
			sign_.font_size = 96
			sign_.pixel_size = 0.006
			sign_.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			sign_.modulate = Missions.MAGENTA
			sign_.position.y = 2.6
			_car.add_child(sign_)
	if kind != "crew" and _need() == 0: # nothing to paint or grind here: they send people instead
		kind = "crew"
	var crew: Array = CREWS[tier] if kind == "crew" else (CREWS[2] as Array).slice(0, 0 if kind == "collector" else GUARDS[tier])
	var ring := m.spawn_ring(centre, maxi(crew.size(), 4))
	for i in crew.size():
		# with all five in his hands their lieutenant comes along
		_due.append([crew[i], ring[i], {"hp": 220.0} if kind == "crew" and tier == 2 and i == crew.size() - 1 else {}])
	_send() # somebody is there from the first frame

func says() -> String:
	return SAYS[kind] % district

func _send() -> void:
	if _due.is_empty():
		return
	var next: Array = _due.pop_front()
	_men.append(m._spawn(next[0], next[1], (next[2] as Dictionary).merged({"tag": "raid"})))

func tick(delta: float) -> int:
	_send()
	time_left -= delta
	var p := G.player
	if p == null:
		return OPEN
	var pos := p.position
	var state: int = p.get("state") if p.get("state") != null else 0
	if kind == "wired" and state == Missions.GRIND and _was != Vector3.INF:
		var moved := pos.distance_to(_was)
		for r: Array in _rails:
			if p.get("rail") == r[0] and (r[1] as Node3D).visible and moved < 60.0 * delta + 1.0:
				r[2] = float(r[2]) + moved
				if float(r[2]) >= METRES:
					(r[1] as Node3D).visible = false
					m.play_sfx("glass")
					VFX.burst(pos, "explosion")
	elif kind == "collector" and is_instance_valid(_car):
		if _car.position.distance_to(pos) < CLOSE:
			_held += delta
		# he waits in traffic when he is far ahead, so losing him once is not the end of it
		_car.speed = 5.5 if _car.position.distance_to(pos) > 45.0 else [8.0, 9.0, 10.0][tier]
	_was = pos
	if _have() >= _need() and _due.is_empty():
		if is_instance_valid(_car):
			VFX.burst(_car.position + Vector3.UP, "explosion")
			VFX.burst(_car.position + Vector3.UP * 1.5, "cash")
			m.play_sfx("explosion")
		return WON
	return LOST if time_left <= 0.0 else OPEN

func _need() -> int:
	match kind:
		"paint": return _walls.size()
		"wired": return _rails.size()
		"collector": return int(HOLD)
	return CREWS[tier].size()

func _have() -> int:
	match kind:
		"paint": return _walls.filter(func(w: Array) -> bool: return m._tags[w[0]]["done"]).size()
		"wired": return _rails.filter(func(r: Array) -> bool: return not (r[1] as Node3D).visible).size()
		"collector": return int(_held + 0.001)
	return _men.filter(func(a: Variant) -> bool: return not Missions.alive(a)).size()

## Written like a Legend Line, because the HUD makes a titled card of those (Hud.parse_objective).
func card() -> String:
	return "Legend Line: Raid: %s  %s  %s" % [district, ROWS[kind][0], ROWS[kind][1] % [_have(), _need()]]

## The nearest thing still to do.
func target() -> Vector3:
	var spots := PackedVector3Array()
	match kind:
		"paint":
			for w: Array in _walls:
				if not m._tags[w[0]]["done"]:
					spots.append(m._tag_front(m._tags[w[0]]))
		"wired":
			for r: Array in _rails:
				if (r[1] as Node3D).visible:
					spots.append((r[0] as Rail).sample((r[0] as Rail).length * 0.5))
		"collector":
			if is_instance_valid(_car):
				spots.append(_car.position)
		_:
			for a: Variant in _men:
				if Missions.alive(a):
					spots.append((a as Node3D).position)
	var from := G.player.position if G.player else Vector3.ZERO
	var best := m.mark(Missions.DISTRICT_MARKS[district]) if spots.is_empty() else spots[0]
	for s in spots:
		if s.distance_squared_to(from) < best.distance_squared_to(from):
			best = s
	return best

## Takes everything of the raid out of the world. `kept` is false when it was lost: the walls stay theirs.
func clear(kept: bool) -> void:
	var saved: Dictionary = G.collectibles.get("tags", {})
	for w: Array in _walls:
		var t: Dictionary = m._tags[w[0]]
		if t["done"]:
			continue
		if kept and w[1]:
			t["done"] = true
			m._show_tag(w[0], true)
		elif not kept:
			saved.erase(str(w[0]))
	_walls.clear()
	for r: Array in _rails:
		(r[1] as Node3D).queue_free()
	_rails.clear()
	if is_instance_valid(_car):
		_car.queue_free()
	_car = null
	_due.clear()
	_men.clear()
	var crowd := m.find_crowd() if kind != "" else null
	kind = ""
	district = ""
	if crowd and crowd.has_method("clear"):
		crowd.call("clear", "raid")

## What a lost district looks like: four of its walls are theirs until he paints them again.
func take_walls(where: String) -> void:
	var saved: Dictionary = G.collectibles.get("tags", {})
	var left := 4
	for i in m._tags.size():
		var t: Dictionary = m._tags[i]
		if t["district"] != where:
			continue
		if t["done"] and left > 0:
			t["done"] = false
			saved.erase(str(i))
		left -= 0 if t["done"] else 1
		m._show_tag(i, t["done"])

## Walls on the ground near the middle of the district.
func _flip_walls(centre: Vector3) -> void:
	var near: Array = []
	for i in m._tags.size():
		var t: Dictionary = m._tags[i]
		if t["district"] == district and not t["mission"] and absf(m._tag_front(t).y - (t["pos"] as Vector3).y) < 3.0:
			near.append(i)
	near.sort_custom(func(a: int, b: int) -> bool: return (m._tags[a]["pos"] as Vector3).distance_squared_to(centre) < (m._tags[b]["pos"] as Vector3).distance_squared_to(centre))
	near.resize(mini(near.size(), WALLS[tier] * 2))
	near.shuffle()
	for i: int in near.slice(0, WALLS[tier]):
		_walls.append([i, m._tags[i]["done"]])
		m._tags[i]["done"] = false
		m._show_tag(i, false)

func _some_rails() -> Array:
	var all := m.pieces.power_rails(district, 7)
	all = all.filter(func(r: Rail) -> bool: return m.district_name(r.sample(r.length * 0.5)) == district)
	all.shuffle()
	return all.slice(0, 3)
