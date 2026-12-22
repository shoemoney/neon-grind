extends Node
## Autoload "Juice": hit-stop, slow motion, camera trauma, gamepad rumble.

var trauma := 0.0
var fov_kick := 0.0
var _slow_target := 1.0
var _stop_until := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func shake(amount: float) -> void:
	trauma = minf(1.0, trauma + amount * float(G.settings.shake))

func kick_fov(amount: float) -> void:
	fov_kick = maxf(fov_kick, amount)

func hitstop(seconds: float) -> void:
	_stop_until = maxi(_stop_until, Time.get_ticks_msec() + int(minf(seconds, 0.15) * 1000.0))

func set_slow(scale: float) -> void:
	_slow_target = clampf(scale, 0.05, 1.0)

func rumble(weak: float, strong: float, seconds: float) -> void:
	for pad in Input.get_connected_joypads():
		Input.start_joy_vibration(pad, weak, strong, seconds)

func _process(_delta: float) -> void:
	var real := 1.0 / maxf(20.0, Engine.get_frames_per_second())
	trauma = maxf(0.0, trauma - real * 1.6)
	fov_kick = lerpf(fov_kick, 0.0, 1.0 - exp(-6.0 * real))
	if G.state != "play":
		Engine.time_scale = 1.0
	elif Time.get_ticks_msec() < _stop_until:
		Engine.time_scale = 0.04
	else:
		Engine.time_scale = move_toward(Engine.time_scale, _slow_target, real * 6.0) if Engine.time_scale > 0.1 else _slow_target
