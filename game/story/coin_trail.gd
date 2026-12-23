extends Node3D
## Coins laid out along a ride that would otherwise be empty, in groups of four. Every group is a link for the combo.
## What he has picked up is kept with the save, so a trail pays once.

const COIN_CASH := 5
const GROUP_CASH := 25
const GROUP_POINTS := 250
const STEP := 4.0 ## metres between coins
const ON := 4 ## coins in a group ...
const OFF := 3 ## ... and places left empty after it
const REACH := 2.1

## Rides by the mission they lead to: from the Plaza along the wide street and down the ramp into the drain.
const ROUTES: Dictionary = {
	"m3": [Vector3(-14, 0.4, 34), Vector3(-26, 0.4, 47), Vector3(-42, 0.4, 59), Vector3(-60, 0.4, 64), Vector3(-84, 0.4, 65), Vector3(-104, 0.4, 68),
		Vector3(-111, 0.4, 80), Vector3(-113, 0.4, 92), Vector3(-119, -1.5, 98), Vector3(-125, -4.0, 106), Vector3(-125, -4.4, 124)],
	"shop": [Vector3(3, 0.4, 118), Vector3(12, 0.4, 131)], # his first money, on the way to spend it
}

var id := ""
var m: Missions
var coins: Array[Node3D] = []
var extra: Array[Node3D] = [] ## the ones that lead him to the first; they pay, but count for nothing
var _taken := 0 ## one bit a coin
var _t := 0.0

func _init(missions: Missions, mission_id: String) -> void:
	m = missions
	id = mission_id
	_taken = int(G.collectibles.get("trail_" + id, 0))

func _ready() -> void:
	var way := Rail.new(PackedVector3Array(ROUTES[id]), "curb", false)
	var n := 0
	while n * STEP < way.length:
		if n % (ON + OFF) < ON:
			var at := way.sample(n * STEP) # winding a little: in a dead straight line his own back would hide them
			at += way.tangent(n * STEP).cross(Vector3.UP).normalized() * sin(n * 0.8) * 1.5
			at.y = m.floor_near(at) + 0.95
			var c := Markers.coin()
			c.position = at
			c.visible = _taken & (1 << coins.size()) == 0
			c.scale = Vector3.ONE * 1.5
			Markers.edge(c) # seen from the other end of the street
			add_child(c)
			coins.append(c)
		n += 1

	if _taken == 0 and G.player:
		_lead_in(G.player.position, way.sample(0.0))

## From where he stands to the first coin of the trail, so that the ride has something in it from its first seconds.
func _lead_in(from: Vector3, to: Vector3) -> void:
	var gone := (to - from) * Vector3(1, 0, 1)
	var n := int(gone.length() / STEP)
	for i in range(2, n):
		if i % (ON + OFF) >= ON:
			continue
		var at := from + gone * i / n + gone.cross(Vector3.UP).normalized() * sin(i * 0.8) * 1.5
		at.y = m.floor_near(at) + 0.95
		var c := Markers.coin()
		c.position = at
		c.scale = Vector3.ONE * 1.5
		Markers.edge(c)
		add_child(c)
		extra.append(c)

func left() -> int:
	return coins.filter(func(c: Node3D) -> bool: return c.visible).size()

func tick(pos: Vector3, delta: float) -> void:
	_t += delta
	var body := pos + Vector3.UP * 0.8
	for c in extra:
		c.rotation.y = _t * 3.0
		if c.visible and c.position.distance_to(body) <= REACH:
			c.visible = false
			G.add_money(COIN_CASH)
			VFX.burst(c.position, "coin")
			m.play_sfx("coin_hit")
	for i in coins.size():
		var c := coins[i]
		if not c.visible:
			continue
		c.rotation.y = _t * 3.0 + i * 0.5
		if c.position.distance_to(body) > REACH:
			continue
		c.visible = false
		_taken |= 1 << i
		G.collectibles["trail_" + id] = _taken
		G.add_money(COIN_CASH)
		VFX.burst(c.position, "coin")
		var group := i - i % ON
		var got := range(group, mini(group + ON, coins.size())).filter(func(k: int) -> bool: return not coins[k].visible).size()
		m.play_sfx("coin_hit" if got < ON else "money")
		if got == ON:
			G.add_money(GROUP_CASH)
			m.trick("Coin Line", GROUP_POINTS)
