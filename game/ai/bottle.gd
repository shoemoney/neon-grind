extends Node3D
## Thrown from the second row: a bottle in a high arc at where the skater is about to be. A small red ring says where it
## comes down and closes as it falls; whoever keeps rolling is never under it.

const U := preload("ai_util.gd")
const Fx := preload("fx.gd")
const FLIGHT := 0.85
const REACH := 0.8
const RISE := 1.5 ## metres the arc stands over the straight line

static var _glass: StandardMaterial3D

var from := Vector3.ZERO
var to := Vector3.ZERO
var by := ""
var t := 0.0
var _ring: MeshInstance3D
var _body: Node3D


static func throw(parent: Node, hand: Vector3, at: Vector3, who: String) -> Node3D:
	var b: Node3D = (load("res://ai/bottle.gd") as GDScript).new()
	b.set("from", hand)
	b.set("to", at)
	b.set("by", who)
	parent.add_child(b)
	return b


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.albedo_color = Color(0.12, 0.42, 0.24)
		_glass.roughness = 0.12
		_glass.metallic_specular = 0.8
		_glass.emission_enabled = true
		_glass.emission = Color(0.1, 0.4, 0.2)
		_glass.emission_energy_multiplier = 0.35
	_body = Node3D.new()
	add_child(_body)
	U.mesh_node(load("res://ai/gear.gd").call("_rod", 0.042, 0.2), _glass, _body)
	U.mesh_node(load("res://ai/gear.gd").call("_rod", 0.03, 0.12, 0.016), _glass, _body, Vector3(0, 0.15, 0))
	_ring = U.arc(self, U.HOSTILE, REACH)
	global_position = from


func _physics_process(delta: float) -> void:
	t += delta
	var k := clampf(t / FLIGHT, 0.0, 1.0)
	_body.global_position = from.lerp(to, k) + Vector3.UP * 4.0 * RISE * k * (1.0 - k)
	_body.rotate_object_local(Vector3.RIGHT, delta * 15.0)
	U.set_arc(_ring, to, k)
	if k >= 1.0:
		_burst()


func _burst() -> void:
	var p := U.player_pos()
	Fx.debris(to + Vector3.UP * 0.1, Vector3.UP, Color.WHITE, 0.5)
	U.sfx_at("break_glass", to, -5.0, 1.15)
	if Vector2(p.x - to.x, p.z - to.z).length() < REACH and absf(p.y - to.y) < 0.9:
		U.hurt(3.0, from, "light", by)
	queue_free()
