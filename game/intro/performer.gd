extends RiderVisual
## The hero as an actor: any captured take, at any speed, with weight and small work laid over it by the director.
## Without the licensed clips it is RiderVisual as in play, reading the state the director keeps up to date anyway.

const BRIGHT := 0.35 ## of the board's own light: at film range it burns out the wood under it

var take := "" ## clip id; "" leaves him to the game's own logic
var take_t := 0.0 ## seconds into it
var soft := 0.0 ## metres the hips hang lower than captured
var extra: Dictionary = {} ## bone index -> degrees, on top of everything


func setup(skater_node: Node3D) -> void:
	super(skater_node)
	board._light.light_energy *= BRIGHT
	board._glow_materials[2].emission_energy_multiplier *= BRIGHT


func has_take(id: String) -> bool:
	return _skate(id) != null


func _drive_skate(state: int, velocity: Vector3, delta: float) -> void:
	var clip := _skate(take) if take != "" else null
	if clip == null:
		super(state, velocity, delta)
		return
	if clip != _sk and _sk_w > 0.05:
		_offset_skate() # one take runs into the next
	_sk = clip
	_sk_t = take_t
	_sk_slip = 0.0
	_sk_turn = 0.0
	_sk_rise = 0.0
	_sk_whole = Transform3D.IDENTITY
	_sk_tilt = Transform3D.IDENTITY
	_sk_shift = Vector3.ZERO
	_sk_soft = soft
	_sk_w = move_toward(_sk_w, 1.0, delta * 12.0)
	_sk_age += delta


func _wear_skate(from: Transform3D) -> Transform3D:
	var to := super(from)
	for bone: int in extra:
		hero.add_rotation(bone, extra[bone])
	return to
