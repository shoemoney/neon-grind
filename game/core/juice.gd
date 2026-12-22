extends Node
## Autoload "Juice": hit-stop, slow motion, camera trauma, gamepad rumble.

var trauma := 0.0
var fov_kick := 0.0
var _slow_target := 1.0
var _slows: Dictionary = {} ## who asked -> scale; the slowest wins
var _stop_left := 0.0 ## unscaled seconds of hit-stop still to run

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount * float(G.settings.shake))

func kick_fov(amount: float) -> void:
	fov_kick = maxf(fov_kick, amount)

func hitstop(seconds: float) -> void:
	_stop_left = maxf(_stop_left, minf(seconds, 0.15))

## 1.0 ends what `who` asked for; somebody else's slow motion keeps running.
func set_slow(scale: float, who := "") -> void:
	if scale >= 1.0:
		_slows.erase(who)
	else:
		_slows[who] = maxf(scale, 0.05)
	_slow_target = 1.0 if _slows.is_empty() else float(_slows.values().min())

func rumble(weak: float, strong: float, seconds: float) -> void:
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, weak, strong, seconds)

func _process(delta: float) -> void:
	# unscaled frame time: hit-stop and slow motion last the same in a fixed-fps recording as in play
	var real := minf(delta / maxf(Engine.time_scale, 0.001), 0.05)
	_stop_left = maxf(0.0, _stop_left - real)
	trauma = maxf(0.0, trauma - real * 1.6)
	fov_kick = lerpf(fov_kick, 0.0, 1.0 - exp(-6.0 * real))
	if G.state != "play":
		Engine.time_scale = 1.0
	elif _stop_left > 0.0:
		Engine.time_scale = 0.04
	else:
		Engine.time_scale = move_toward(Engine.time_scale, _slow_target, real * 6.0) if Engine.time_scale > 0.1 else _slow_target
