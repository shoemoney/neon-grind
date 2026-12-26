extends RiderVisual
## The hero as an actor: any captured take, at any speed, with weight and small work laid over it by the director.
## Without the licensed clips it is RiderVisual as in play, reading the state the director keeps up to date anyway.

const BRIGHT := 0.16 ## of the board's own light: at film range it burns out the wood under it

var take := "" ## clip id; "" leaves him to the game's own logic
var take_t := 0.0 ## seconds into it
var soft := 0.0 ## metres the hips hang lower than captured
var fold_arms := 0.0 ## 0..1: an arm thrown straight up comes down to the shoulder: a flagpole from the side
var hold_out := 0.0 ## 0..1: his chrome hand goes to `hand_at`, whatever the take has it do
var hand_at := Vector3.ZERO ## there, in the world
var hand_way := Vector3.FORWARD ## its fingers point that way
var hand_palm := Vector3.UP ## and its palm faces that way
var extra: Dictionary = {} ## bone index -> degrees, on top of everything


func setup(skater_node: Node3D) -> void:
	super(skater_node)
	_rng.seed = 2089 # the same film every time: in play each run rolls its own arms and wobbles
	_save_rng.seed = 2089
	board._light.light_energy *= BRIGHT
	board._glow_materials[2].emission_energy_multiplier *= BRIGHT


func has_take(id: String) -> bool:
	return _skate(id) != null


func _drive_skate(state: int, velocity: Vector3, delta: float) -> void:
	var clip := _skate(take) if take != "" and _grab <= 0.3 else null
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
	# a grab is laid over the take: the hand needs its arm back at once
	_sk_w = move_toward(_sk_w, 1.0 - _grab if _grab > 0.005 else 1.0, delta * (25.0 if _grab > 0.005 else 12.0))
	_sk_age += delta


func _wear_skate(from: Transform3D) -> Transform3D:
	var to := super(from)
	if fold_arms > 0.0:
		_lower(5, fold_arms)
		_lower(11, fold_arms)
	for bone: int in extra:
		hero.add_rotation(bone, extra[bone])
	if hold_out > 0.0:
		var inv := (_stance.global_transform.orthonormalized() * to).affine_inverse()
		hero.set_ik(Humanoid.ARM_L, inv * hand_at, inv.basis * Vector3(0, -1.0, 0) + Vector3(-0.6, 0, 0.3), hold_out)
		var up := (inv.basis * hand_palm).normalized() # at rest it hangs, palm to the thigh
		var down := (inv.basis * -hand_way).normalized()
		var side := up.cross(down).normalized()
		hero.set_ik_end(Humanoid.ARM_L, Basis(up, side.cross(up), side).get_rotation_quaternion())
	return to


## An upper arm pointing higher than a little above the shoulder comes down to there.
func _lower(bone: int, weight: float) -> void:
	var parent := Quaternion.IDENTITY
	var chain: Array[int] = []
	var i: int = Humanoid.PARENTS[bone]
	while i >= 0:
		chain.push_front(i)
		i = Humanoid.PARENTS[i]
	for n in chain:
		parent = parent * hero._tgt[n]
	var now := parent * hero._tgt[bone] * Vector3.DOWN # targets are told from a hanging arm
	var most := 0.35
	if now.y <= most:
		return
	var flat := Vector3(now.x, 0, now.z)
	if flat.length() < 0.05:
		flat = parent * Vector3(signf(hero.rest_position(bone).x), 0, 0)
	var want := (flat.normalized() * sqrt(1.0 - most * most) + Vector3.UP * most).normalized()
	hero._tgt[bone] = (hero._tgt[bone] as Quaternion).slerp(parent.inverse() * Quaternion(now, want) * parent * hero._tgt[bone], weight)


## The film's shots are staged to the centimetre on the poses as they are. The body work of play (knees, back, arms, the
## settling after a trick) takes his fist out of the throne, leaves a foot beside the board and stops a kickflip short, so
## none of it runs here. A new pass of that kind in RiderVisual.step() needs its line here too.
func _body_work(_from: Transform3D, _state: int, _s: float, _front_left: bool) -> void:
	pass


func _load_up(_front_left: bool) -> void:
	pass


func _arm_line(_free: float, _front_left: bool) -> void:
	pass


func _touch_down(_from: Transform3D, _state: int, _s: float, _front_left: bool) -> void:
	pass


func _over_the_board(_from: Transform3D, _state: int, _s: float, _front_left: bool) -> void:
	pass


func _carry_swap(_from: Transform3D, _delta: float) -> void:
	pass


func _between_tricks(_from: Transform3D, _state: int, _s: float, _front_left: bool, _delta: float) -> void:
	pass


func _body_talk(_from: Transform3D, _state: int, _s: float, _front_left: bool, _delta: float) -> void:
	pass


func _skater_arms(_from: Transform3D, _state: int, _delta: float) -> void:
	pass


func _on_the_rail(_from: Transform3D, _state: int, _s: float, _front_left: bool, _delta: float) -> void:
	pass


func _in_the_air(_from: Transform3D, _state: int, _delta: float) -> void:
	pass


func _over_a_flip(_from: Transform3D, _state: int, _front_left: bool, _delta: float) -> void:
	pass


func _steady_legs(_delta: float) -> void:
	pass


func _even_hips(_state: int, _delta: float) -> void:
	pass
