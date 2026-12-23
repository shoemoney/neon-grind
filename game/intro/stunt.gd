extends Node3D
## Stands where the Skater would: the hero's own animation (RiderVisual) reads these and never knows it is a film.
## The path is written, not simulated, and it has its own clock, so slow motion slows him and nothing else.

const Performer := preload("res://intro/performer.gd")

signal ollied(power: float)
signal landed(impact: float)

enum { GROUND, AIR, GRIND, MANUAL }

var state := GROUND
var speed := 0.0
var velocity := Vector3.ZERO
var heading := Vector3.LEFT
var up_normal := Vector3.UP
var lean := 0.0
var balance := 0.0
var crouch := 0.0
var push_phase := 0.0
var flip_kind := ""
var flip_t := 0.0
var flip_axis := Vector3(0, 0, 1)
var grab_kind := ""
var grind_kind := ""
var spin_deg := 0.0
var switch_stance := false
var attacking_t := 0.0 ## seconds left of a blow with the chrome arm; it lands 0.145 s after it is set

var visual: Performer


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Call once in the tree.
func dress() -> void:
	visual = Performer.new()
	add_child(visual)
	visual.setup(self)
	visual.process_mode = Node.PROCESS_MODE_DISABLED # the director turns the crank


## A new shot: put him down here, with nothing left over from the last one.
func place(at: Vector3, along: Vector3, up: Vector3 = Vector3.UP, as_state: int = GROUND) -> void:
	state = as_state
	velocity = Vector3.ZERO
	speed = 0.0
	crouch = 0.0
	lean = 0.0
	balance = 0.0
	flip_kind = ""
	flip_t = 0.0
	grind_kind = ""
	grab_kind = ""
	push_phase = 0.0
	visual.take = ""
	visual.soft = 0.0
	visual.extra = {}
	visual.presenting = false
	visual.fold_arms = 0.0
	visual.hold_out = 0.0
	attacking_t = 0.0
	_stand(at, along, up)


## Move him to `at`, `dt` seconds of his own time later.
func go(at: Vector3, along: Vector3, up: Vector3, dt: float) -> void:
	if dt > 0.00001:
		velocity = (at - global_position) / dt
		speed = Vector2(velocity.x, velocity.z).length()
	_stand(at, along, up)


## Have a take in memory, turned to the side he rides in the film.
func warm(take: String) -> void:
	visual._side = -1.0
	visual.has_take(take)


## The take he plays, and where in it he is.
func act(take: String, at: float, soft: float = 0.0, extra: Dictionary = {}) -> void:
	visual.take = take
	visual.take_t = at
	visual.soft = soft
	visual.extra = extra


## His face, as far as this build has one: eyes (degrees to his left and up), lids 0..1, brows and mouth -1..1.
func face(gaze: Vector2, lids: float = 0.0, brows: float = 0.0, mouth: float = 0.0) -> void:
	show_face(visual.hero, gaze, lids, Vector2(brows, brows), mouth)


static func show_face(who: Humanoid, gaze: Vector2, lids: float, brows: Vector2, mouth: float) -> void:
	if who and who.has_method("set_gaze"):
		who.call("set_gaze", gaze.x, gaze.y)
		who.call("set_lids", lids)
		who.call("set_brows", brows.x, brows.y)
		who.call("set_mouth", mouth)


func pose(dt: float) -> void:
	if dt > 0.0:
		visual.step(dt)


## Fade everything over to what he does now, then drop the springs onto it: a cut shows him in the middle of it. Four long
## steps instead of thirty short ones, because all this happens in the frame of the cut.
func settle(seconds: float) -> void:
	for i in 4:
		visual.step(maxf(seconds / 4.0, 0.15))
	visual.hero.snap()
	visual.step(1.0 / 60.0)


func pop(power: float = 1.0) -> void:
	state = AIR
	ollied.emit(power)


func land(impact: float) -> void:
	state = GROUND
	landed.emit(impact)


func _stand(at: Vector3, along: Vector3, up: Vector3) -> void:
	up_normal = up.normalized()
	var way := (along - up_normal * along.dot(up_normal)).normalized()
	heading = way
	global_transform = Transform3D(Basis.looking_at(way, up_normal), at)
