extends Node3D
## Voss on his throne, once, long before the fight: he comes low over the Yard to look at his crates just as they go
## up, takes one in the undercarriage and wobbles off. The same body and throne as in the opening film. Built while
## loading, asleep until fly().

const VOSS := "res://intro/voss.gd"
const FAR := 78.0
const PACE := 21.0 ## m/s
const HIT_AT := 0.52 ## of the way

var missions: Missions
var _who: Node3D
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _t := -1.0
var _hit := false
var _struck := true ## the Yard blows up under him; otherwise he just has a look
var _dip := 7.0 ## how far down he comes for a look
var _pace := PACE / (FAR * 2.0) ## share of the way per second


static func ready_made(m: Missions) -> Node3D:
	if not ResourceLoader.exists(VOSS) or DisplayServer.get_name() == "headless":
		return null
	var script := load(VOSS) as GDScript
	if script == null or not script.can_instantiate():
		return null
	var n: Node3D = (load("res://story/flyby.gd") as GDScript).new()
	n.set("missions", m)
	n.call("_dress", script.new())
	return n


func _dress(who: Node3D) -> void:
	_who = who
	add_child(who)
	who.call("build")
	var horns: Variant = who.get("horns")
	if horns is Node3D:
		(horns as Node3D).visible = false # he lost those in the film
	rest()


func rest() -> void:
	visible = false
	_t = -1.0
	process_mode = Node.PROCESS_MODE_DISABLED


## Over `at`, from the side the player is running to, so that he sees him come.
func fly(at: Vector3, out: Vector3, struck := true) -> void:
	_from = at + out * FAR + Vector3.UP * 15.0
	_to = at - out * FAR + Vector3.UP * 24.0
	_t = 0.0
	_hit = not struck
	_struck = struck
	_dip = 7.0
	_pace = PACE / (FAR * 2.0)
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	global_position = _from
	look_at(_from - out, Vector3.UP)
	reset_physics_interpolation()


## Out of the smoke behind the skater, low over his head and away: the opening of mission 3, which runs in slow motion.
func pass_over(at: Vector3, along: Vector3) -> void:
	fly(at + along * 26.0, along)
	_from = at + Vector3.UP * 4.5
	_to = at + along * 60.0 + Vector3.UP * 16.0
	_hit = true # nothing hits him this time
	_dip = 0.0
	_pace = 0.5
	look_at(global_position + along, Vector3.UP)


## Somebody else flies him (dam.gd): here he is, this way he looks.
func carry(at: Vector3, facing: Vector3, tilt: float) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	_t = -1.0
	global_position = at
	look_at(at + facing, Vector3.UP)
	rotation.z += tilt


func _process(delta: float) -> void:
	if _t < 0.0 or G.state != "play":
		return
	_t += delta * _pace
	if _t >= 1.0:
		rest()
		return
	var p := _from.lerp(_to, _t)
	p.y -= sin(_t * PI) * _dip # down for a look, up again
	var tilt := 0.0
	if _t > HIT_AT and _struck:
		if not _hit:
			_hit = true
			VFX.burst(global_position + Vector3.DOWN * 0.8, "explosion")
			Juice.shake(0.5)
			missions.say("voss_yard")
		var since := (_t - HIT_AT) * FAR * 2.0 / PACE
		tilt = sin(since * 7.0) * 0.6 * exp(-since * 0.8)
		p += Vector3.UP * sin(since * 5.0) * 1.4 * exp(-since)
	global_position = p
	rotation.z = tilt
