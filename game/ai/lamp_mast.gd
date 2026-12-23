extends Node3D
## A floodlight mast at the rim of the terrace. Bash it, or ride into it, and it comes down towards Voss.

const U := preload("ai_util.gd")
const Fx := preload("fx.gd")
const Plain := preload("res://look/plain.gd")
const TALL := 5.4
const FALL := 0.55 ## seconds from the blow to the ground
const WIDE := 1.5 ## how close to the mast's line it still hits

signal landed(from: Vector3, to: Vector3)

static var _steel: StandardMaterial3D

var center := Vector3.ZERO
var foe: Node3D
var down := false
var _t := -1.0
var _way := Vector3.FORWARD
var _pole: Node3D
var _glow: MeshInstance3D


func _ready() -> void:
	add_to_group("bashable")
	if _steel == null:
		_steel = StandardMaterial3D.new()
		_steel.albedo_color = Color("5b6372")
		_steel.metallic = 0.5
		_steel.roughness = 0.45
		Plain.tidy(_steel)
	var foot := CylinderMesh.new()
	foot.top_radius = 0.2
	foot.bottom_radius = 0.28
	foot.height = 0.3
	foot.radial_segments = 8
	foot.rings = 0
	U.mesh_node(foot, _steel, self, Vector3(0, 0.15, 0))
	_pole = Node3D.new()
	add_child(_pole)
	var rod := CylinderMesh.new()
	rod.top_radius = 0.055
	rod.bottom_radius = 0.09
	rod.height = TALL
	rod.radial_segments = 8
	rod.rings = 0
	U.mesh_node(rod, _steel, _pole, Vector3(0, TALL * 0.5, 0))
	U.mesh_node(U.box(Vector3(1.1, 0.42, 0.2)), _steel, _pole, Vector3(0, TALL, 0))
	_glow = U.mesh_node(U.box(Vector3(0.98, 0.3, 0.03)), U.glow(Color(0.8, 0.92, 1.0), 1.5), _pole, Vector3(0, TALL - 0.02, -0.12))
	# the band to hit it at
	U.mesh_node(U.box(Vector3(0.24, 0.16, 0.24)), U.glow(U.BLUE, 1.1), _pole, Vector3(0, 1.1, 0))


## The board, or the skater himself, meets it. True when it goes.
func bash(at: Vector3, dir: Vector3) -> bool:
	if _t >= 0.0 or down or not visible:
		return false
	var in_ := center - global_position
	in_.y = 0.0
	_way = in_.normalized()
	if foe and is_instance_valid(foe):
		var to := foe.global_position - global_position
		to.y = 0.0
		if to.length() < TALL + 1.5 and to.length() > 0.2:
			_way = to.normalized()
	elif dir.length() > 0.1:
		_way = Vector3(dir.x, 0, dir.z).normalized()
	_t = 0.0
	Fx.impact(global_position + Vector3.UP * 1.1, _way, U.BLUE, 0.9)
	U.sfx_at("board_clang", at, 2.0, 0.7)
	return true


func _physics_process(delta: float) -> void:
	if down or not visible:
		return
	if _t < 0.0:
		var v := U.player_vel()
		var off := U.player_pos() - global_position
		if absf(off.y) < 1.2 and Vector2(off.x, off.z).length() < 0.55 and Vector2(v.x, v.z).length() > 5.0:
			bash(U.player_pos(), v)
		return
	_t += delta
	var k := clampf(_t / FALL, 0.0, 1.0)
	var axis := Vector3.UP.cross(_way).normalized()
	_pole.basis = Basis(axis, k * k * PI * 0.49)
	if k >= 1.0:
		down = true
		var end := global_position + _way * TALL
		_glow.visible = false
		U.sfx_at("break_glass", end, 2.0)
		U.sfx_at("break_metal", end, 0.0, 0.8)
		U.burst(end, "smash")
		U.burst(end, "land")
		Juice.shake(0.35)
		landed.emit(global_position, end)
		var t := create_tween()
		t.tween_interval(2.5)
		t.tween_property(self, "scale", Vector3(1, 0.02, 1), 0.4)
		t.tween_callback(hide)


## Up again for the next phase.
func reset() -> void:
	down = false
	_t = -1.0
	scale = Vector3.ONE
	_pole.basis = Basis.IDENTITY
	_glow.visible = true
	visible = true
