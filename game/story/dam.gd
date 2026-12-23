extends Node3D
## Voss blows the sluice behind the skater and rides ahead of him down The Cut, dropping charges in his way: each one
## shows its circle first and leaves room beside it. A near miss is a trick, a hit costs him the lead over the water.

const FUSE := 1.7 ## seconds from the circle to the bang
const EVERY := 2.7
const FIRST := 2.0
const BLAST := 2.6 ## metres
const CLOSE := 6.5 ## no further off than this for it to count as a dodge
const HURT := 8.0
const SLOWED := 0.6
const AHEAD := 19.0
const ROOM := 6.0 ## metres before and behind a gate that stay clear
const Cut := preload("res://world/parks/cut.gd")
const LOW := -0.6 ## he flies in the drain ...
const HIGH := 5.5 ## ... and over its bridges
const OVER: Array[float] = [-60.0, 60.0]
const UNDER := -15.0 ## the sluice gate hangs too low for him to stay up there
const U := preload("res://ai/ai_util.gd")

var m: Missions
var bombs: Array[Dictionary] = [] ## {at, t, arc, shell}
var _next := FIRST
var _t := 0.0
var _off := -1.0 ## seconds since he turned away
var _at := Vector3.INF
var _last := Vector3.ZERO


func _init(missions: Missions) -> void:
	m = missions


func tick(pos: Vector3, vel: Vector3, delta: float) -> void:
	_t += delta
	_last = pos
	_ride(pos, delta)
	for i in range(bombs.size() - 1, -1, -1):
		var b := bombs[i]
		b["t"] = float(b["t"]) + delta
		var k := clampf(float(b["t"]) / FUSE, 0.0, 1.0)
		U.set_arc(b["arc"], b["at"], k)
		(b["shell"] as Node3D).position = (b["from"] as Vector3).lerp(b["at"], k * k)
		(b["shell"] as Node3D).rotate_x(delta * 9.0)
		if k >= 1.0:
			_bang(b, pos)
			bombs.remove_at(i)
	_next -= delta
	if _next <= 0.0:
		_next = EVERY
		_drop(pos, vel)


func _process(delta: float) -> void:
	if _off >= 0.0 and G.state == "play": # the mission is over and nobody calls tick() any more
		_t += delta
		_ride(_last, delta)


func leaving() -> bool:
	return _off >= 0.0


## Where he will be when it goes off, unless he does something about it.
func _drop(pos: Vector3, vel: Vector3) -> void:
	var at := pos + Vector3(vel.x * 0.5, 0.0, minf(vel.z, -6.0)) * FUSE
	at.x = clampf(at.x, Cut.CX - Cut.HX + 1.0, Cut.CX + Cut.HX - 1.0)
	at.y = Cut.FLOOR
	for gate: Vector3 in m.targets():
		if absf(at.z - gate.z) < ROOM: # never in the gate itself
			at.z = gate.z - ROOM
	var arc: MeshInstance3D = U.arc(self, Color("#FF2E88"), BLAST)
	var shell := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.34
	ball.height = 0.68
	ball.radial_segments = 12
	ball.rings = 6
	shell.mesh = ball
	shell.material_override = Markers.holo(Color("#FF2E88"), 3.0)
	add_child(shell)
	var from := _at if _at.is_finite() else at + Vector3(0, 9, 0)
	shell.position = from
	bombs.append({"at": at, "t": 0.0, "arc": arc, "shell": shell, "from": from})
	m.play_sfx("whoosh")


func _bang(b: Dictionary, pos: Vector3) -> void:
	(b["arc"] as Node).queue_free()
	(b["shell"] as Node).queue_free()
	var at: Vector3 = b["at"]
	m.pieces._explode(at + Vector3.UP * 0.5, 0.35)
	var p := G.player
	if p == null:
		return
	var off := Vector2(pos.x - at.x, pos.z - at.z).length()
	if off < BLAST and pos.y - at.y < 1.6: # a good ollie clears it
		if U.hurt(HURT, at, "shot", "Baron Voss"):
			p.set("velocity", (p.get("velocity") as Vector3) * SLOWED)
	elif off < CLOSE:
		m.trick("Bomb Dodge", 300)


## The throne ahead of him, down in the drain where there is room and over the bridges where there is none.
func _ride(pos: Vector3, delta: float) -> void:
	var body: Variant = m._flyby
	var z := pos.z - AHEAD - (minf(_off, 6.0) * 14.0 if _off >= 0.0 else 0.0)
	var over := 0.0
	for bz: float in OVER:
		over = maxf(over, 1.0 - smoothstep(13.0, 24.0, absf(z - bz)))
	var duck := 2.0 * (1.0 - smoothstep(6.0, 16.0, absf(z - UNDER)))
	var want := Vector3(Cut.CX + sin(_t * 0.9) * 4.5, lerpf(LOW, HIGH, over) + sin(_t * 2.3) * 0.25 - duck, z)
	if _off >= 0.0:
		_off += delta
		want.y = HIGH + _off * _off * 4.0
		if _off > 3.5:
			queue_free()
			return
	_at = want if not _at.is_finite() else _at.lerp(want, 1.0 - exp(-5.0 * delta))
	if body != null and is_instance_valid(body):
		(body as Node3D).call("carry", _at, Vector3(cos(_t * 0.9) * 0.35, 0.0, 1.0), -cos(_t * 0.9) * 0.22)


## The last gate: the wave hits the wall behind him and Voss has seen enough.
func leave() -> void:
	_off = 0.0
	for b in bombs:
		(b["arc"] as Node).queue_free()
		(b["shell"] as Node).queue_free()
	bombs.clear()


func _exit_tree() -> void:
	if m._flyby != null and is_instance_valid(m._flyby):
		m._flyby.call("rest")
