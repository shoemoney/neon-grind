class_name Face
extends RefCounted
## What a face does: lids, eyes, brows, corners of the mouth and jaw, for heads that tools/faces.py has prepared.
## Anybody may drive a channel through Humanoid (set_lids, set_gaze ...); a channel nobody has driven for a quarter
## of a second goes back to living by itself: uneven blinks, eyes that jump a little, a mood that passes.

enum { GAZE, LIDS, BROWS, MOUTH, JAW }
const HOLD := 0.25 ## seconds a driven channel stays the driver's after his last call
const JAW_OPEN := deg_to_rad(13.0)
const GAZE_MAX := Vector2(35.0, 25.0)
const SHOW := 16.0 ## metres from the camera beyond which nobody sees any of this

## Moods: brows, lids, corners, jaw. They come fast and leave slowly.
const MOODS := {
	"grimace": {"brows": -0.9, "lids": 0.5, "mouth": -0.75, "jaw": 0.32, "low": 0.8},
	"grin": {"brows": 0.35, "lids": 0.12, "mouth": 1.0, "jaw": 0.16, "low": 0.75},
	"smile": {"brows": 0.15, "lids": 0.05, "mouth": 0.6, "jaw": 0.0, "low": 0.4},
	"sure": {"brows": 0.15, "lids": 0.07, "mouth": 0.5, "jaw": 0.0, "low": 0.3}, # on the title: he knows how this ends
	"scorn": {"brows": -0.55, "lids": 0.3, "mouth": -0.45, "jaw": 0.0, "low": 0.3},
}

static var _books: Dictionary = {} ## chars/faces.json
static var star := Vector3.INF ## where the hero's head is: everybody with eyes looks at him
static var _skins: Dictionary = {}

var who: Node3D ## the Humanoid
var kind := ""
var skeleton: Skeleton3D
var mesh: MeshInstance3D
var _bones := {} ## name -> index
var _held := PackedFloat32Array([0, 0, 0, 0, 0])
var _gaze := Vector2.ZERO ## degrees: to his left, up
var _lids := 0.0
var _low := 0.0
var _brows := Vector2.ZERO
var _mouth := 0.0
var _jaw := 0.0
var _rng := RandomNumberGenerator.new()
var _blink_in := 1.0
var _blink_t := -1.0
var _again := false
var _dart := Vector2.ZERO
var _dart_in := 0.5
var _aim := Vector3.INF ## a world point asked for
var _aim_left := 0.0
var _at := Transform3D.IDENTITY ## the head after everything that moves it
var _was := Vector3.INF
var _going := Vector3.ZERO
var _mood: Dictionary = {}
var _mood_t := 0.0
var _mood_for := 0.0
var _mood_w := 0.0
var _loud := 0.0
var _line_left := 0.0 ## seconds of his own line still to come
var _near := true
# the hero left alone: he looks about, the head goes a part of the way, and something crosses his face
const IDLE_SPEED := 1.6 ## metres a second above which he watches the ground instead
const HEAD_PART := 0.42
var nod := Quaternion.IDENTITY ## what the head adds to his pose, in his own directions; Humanoid writes it
var _head := Vector2.ZERO ## degrees, to his left and up
var _head_v := Vector2.ZERO
var _look := Vector2.ZERO ## where he looks from his own shoulders
var _lens := false
var _target := Vector2.ZERO ## the same, with the lens worked out
var _look_in := 1.2
var _idle_w := 0.0
var _quirk := Vector4.ZERO ## brow left, brow right, corners, lids
var _quirk_now := Vector4.ZERO
var _quirk_left := 0.0
var _quirk_in := 2.0
var _stage_left := 0.0 ## he stands for the lens: see present()
var _titled := false ## his skin has the title's gain
# standing for the lens (the title and the shop): see _stage_life()
var _title := false ## it is the title that stages him, not the shop
var _lens_at := Vector3.INF ## where the lens is, in his world
var _away := Vector2.ZERO ## the glance that takes his eyes off the lens: degrees to his left and up
var _away_left := 0.0
var _away_in := 2.4
var _rested := 0.0 ## seconds before something of the player's can catch his eye again
var _saccade := Vector2.ZERO
var _saccade_in := 0.3
var _skew := 0.0 ## one corner of the mouth more than the other
var _wired := false
var _grin_in := -1.0
var _hp := 0.0
var _boss_hp := 0.0


## A face for this body, or null when its head has none.
static func of(body: Node3D, kind_: String, skeleton_: Skeleton3D, mesh_: MeshInstance3D, person: int) -> Face:
	if skeleton_ == null or mesh_ == null or skeleton_.find_bone("brow.L") < 0:
		return null
	var f := Face.new()
	f.who = body
	f.kind = kind_
	f.skeleton = skeleton_
	f.mesh = mesh_
	for bone: String in ["head", "jaw", "brow.L", "brow.R", "mouth.L", "mouth.R"]:
		f._bones[bone] = skeleton_.find_bone(bone)
	f._rng.seed = 77 + person * 31
	f._blink_in = f._rng.randf_range(0.6, 3.5)
	f._dress()
	if kind_ == "hero":
		var life := Life.new()
		life.name = "Life"
		life.face = weakref(f)
		life.rng.seed = 5150 + person
		skeleton_.add_child(life)
	skeleton_.skeleton_updated.connect(f._settled)
	return f


static func book(kind_: String) -> Dictionary:
	if _books.is_empty():
		var file := FileAccess.open("res://assets/models/chars/faces.json", FileAccess.READ)
		if file:
			_books = JSON.parse_string(file.get_as_text())
	return _books.get(kind_, {})


static func feed(m: ShaderMaterial, kind_: String) -> void:
	var b := book(kind_)
	if b.is_empty():
		return
	var at := PackedVector4Array()
	var up := PackedVector3Array()
	var low := PackedVector3Array()
	var iris := PackedVector3Array()
	for e: Dictionary in b.eyes:
		at.append(Vector4(e.middle[0], e.middle[1], e.half, e.tilt))
		up.append(Vector3(e.up[0], e.up[1], e.up[2]))
		low.append(Vector3(e.low[0], e.low[1], e.low[2]))
		iris.append(Vector3(e.iris[0], e.iris[1], e.iris[2]))
	m.set_shader_parameter("eyes_tex", load("res://assets/models/chars/%s_eyes.png" % kind_))
	m.set_shader_parameter("eyes_patch", Vector4(b.patch[0], b.patch[1], b.patch[2], b.patch[3]))
	m.set_shader_parameter("eyes_frame", Vector2(b.frame, b.middle))
	m.set_shader_parameter("eye_at", at)
	m.set_shader_parameter("eye_up", up)
	m.set_shader_parameter("eye_low", low)
	m.set_shader_parameter("eye_iris", iris)
	m.set_shader_parameter("iris_colour", Color(b.colour[0], b.colour[1], b.colour[2]))
	m.set_shader_parameter("eye_white", Color(b.white[0], b.white[1], b.white[2]))


## The surface with the eyes on it gets the shader that can move them.
func _dress() -> void:
	for i in mesh.mesh.get_surface_count():
		var m := mesh.mesh.surface_get_material(i)
		if m is BaseMaterial3D and m.resource_name == "face_eyes":
			if not _skins.has(kind):
				var source := m as BaseMaterial3D
				var own := ShaderMaterial.new()
				own.resource_name = "face_eyes"
				own.shader = load("res://player/face_eyes.gdshader")
				own.set_shader_parameter("albedo_tex", source.albedo_texture)
				own.set_shader_parameter("normal_tex", source.normal_texture)
				own.set_shader_parameter("orm_tex", source.roughness_texture)
				own.set_shader_parameter("skin_tex", load("res://assets/models/chars/%s_skin.png" % ("hero_head" if kind == "hero" else kind)))
				if kind == "hero" and ResourceLoader.exists(HeroBody.THIN): # the maps of the head beside it, or the seam shows
					own.set_shader_parameter("normal_tex", load("res://assets/models/hero/head_normal.webp"))
					own.set_shader_parameter("orm_tex", load("res://assets/models/hero/head_orm.webp"))
					own.set_shader_parameter("hollows", HeroBody.AO_LIGHT)
				if kind == "hero":
					own.set_shader_parameter("sss", HeroBody.SSS)
					own.set_shader_parameter("bleed", HeroBody.BLEED)
					own.set_shader_parameter("catch_light", 1.5)
					own.set_shader_parameter("own_glow", 0.12)
					own.set_shader_parameter("wet_specular", 0.3)
					own.set_shader_parameter("lid_shade", 0.004)
					own.set_shader_parameter("lid_dark", 0.36)
				if kind != "hero": # as look/characters.gd does it for the rest of him
					own.set_shader_parameter("rim", 0.16)
					own.set_shader_parameter("rim_tint", 0.45)
				feed(own, kind)
				_skins[kind] = own
			mesh.set_surface_override_material(i, _skins[kind])


# ---------------------------------------------------------------- driving

func gaze(yaw: float, pitch: float) -> void:
	_held[GAZE] = HOLD
	_gaze = Vector2(clampf(yaw, -GAZE_MAX.x, GAZE_MAX.x), clampf(pitch, -GAZE_MAX.y, GAZE_MAX.y))
	_show_eyes()


func lids(closed: float) -> void:
	_held[LIDS] = HOLD
	_lids = clampf(closed, -0.4, 1.0)
	_low = 0.0
	_show_eyes()


func brows(left: float, right: float) -> void:
	_held[BROWS] = HOLD
	_brows = Vector2(clampf(left, -1.0, 1.0), clampf(right, -1.0, 1.0))
	_show_brows()


func mouth(corners: float) -> void:
	_held[MOUTH] = HOLD
	_mouth = clampf(corners, -1.0, 1.0)
	_show_mouth()


func jaw(open: float) -> void:
	_held[JAW] = HOLD
	_jaw = clampf(open, 0.0, 1.0)
	_show_jaw()


## Eyes on a point of the world for `seconds`, wherever the head turns.
func aim(at: Vector3, seconds: float = HOLD) -> void:
	_aim = at
	_aim_left = seconds


func blink() -> void:
	if _blink_t < 0.0:
		_blink_t = 0.0


## He stands for the lens (ui/title_stage.gd and ui/hero_stage.gd, every frame): see _stage_life() and Life. `lens` is
## where that lens is; `title` puts the title's gain on his skin and shifts his weight, the shop does neither.
func present(lens: Vector3 = Vector3.INF, title: bool = true) -> void:
	_stage_left = HOLD
	_lens_at = lens
	_title = title


func staged() -> bool:
	return _stage_left > 0.0


## Where a glance goes, degrees to his left and up. The menu's rows are on the screen's left, his right.
const GLANCES := {"menu": Vector2(-19.0, -4.0), "board": Vector2(17.0, -13.0), "city": Vector2(16.0, 4.0), "chest": Vector2(-3.0, -13.0)}


## Something of the player's choosing catches his eye while he stands for the lens; not again within a few seconds,
## or running down a menu would make his eyes rattle.
func glance(at: String, seconds: float = 1.1) -> void:
	if GLANCES.has(at) and _rested <= 0.0:
		_away = GLANCES[at]
		_away_left = seconds
		_rested = seconds + 2.0


## A passing mood: see MOODS.
func feel(mood: String, seconds: float = 1.2) -> void:
	if MOODS.has(mood):
		_mood = MOODS[mood]
		_mood_t = 0.0
		_mood_for = seconds


## His own line is being spoken for so many seconds: the jaw follows the loudness of his voice.
func says(seconds: float) -> void:
	_line_left = seconds


# ---------------------------------------------------------------- life

## What happens in the game shows on the two of them.
func _wire() -> void:
	_wired = true
	var g := who.get_node_or_null("/root/G")
	if g == null:
		return
	g.connect("subtitle", func(speaker: String, _text: String, seconds: float) -> void:
		if speaker == ("SHOEMONEY" if kind == "hero" else "VOSS"):
			says(seconds)
		elif kind == "hero":
			_line_left = 0.0)
	if kind == "hero":
		_hp = float(g.get("hp"))
		g.connect("bailed", func() -> void:
			_grin_in = -1.0
			feel("grimace", 1.3))
		g.connect("air_ended", func(seconds: float, height: float) -> void:
			if seconds > 1.0 or height > 2.6:
				_grin_in = 0.3)
		g.connect("combo_banked", func(total: int, _line: String) -> void:
			if total >= 4000:
				_grin_in = 0.2)
		g.connect("hp_changed", func(hp: float, _most: float) -> void:
			if hp < _hp - 1.0:
				feel("grimace", 0.35)
			_hp = hp)
	else:
		g.connect("bailed", func() -> void: feel("grin", 1.8)) # he enjoys that
		g.connect("boss_hp", func(_title: String, part: float) -> void:
			if part >= 0.0 and part < _boss_hp - 0.002:
				feel("grimace", 0.45)
			_boss_hp = part)


func step(dt: float) -> void:
	_stage_left = maxf(0.0, _stage_left - dt)
	if kind == "hero" and (staged() and _title) != _titled:
		_titled = staged() and _title
		HeroBody.fair(who, HeroBody.STAGE if _titled else HeroBody.PLAY)
	if not _wired and who.is_inside_tree():
		_wire()
	if _grin_in > 0.0:
		_grin_in -= dt
		if _grin_in <= 0.0:
			feel("grin", 1.7)
	for i in _held.size():
		_held[i] = maxf(0.0, _held[i] - dt)
	_aim_left = maxf(0.0, _aim_left - dt)
	var cam := who.get_viewport().get_camera_3d() if who.is_inside_tree() else null
	_near = cam == null or cam.global_position.distance_squared_to(_at.origin) < SHOW * SHOW
	# mood
	_mood_t += dt
	var on := not _mood.is_empty() and _mood_t < _mood_for
	_mood_w = move_toward(_mood_w, 1.0 if on else 0.0, dt * (9.0 if on else 1.9))
	var feels := smoothstep(0.0, 1.0, _mood_w)
	# speech
	var level := 0.0
	if _line_left > 0.0:
		_line_left -= dt
		level = _voice()
	_loud = lerpf(_loud, level, 1.0 - exp(-dt * (38.0 if level > _loud else 20.0)))
	if _held[JAW] <= 0.0:
		_jaw = maxf(0.75 * _loud, feels * float(_mood.get("jaw", 0.0)))
	var talk := maxf(_loud, _jaw * 0.8 if _held[JAW] > 0.0 else 0.0)
	if kind == "hero":
		if staged():
			_stage_life(dt)
		else:
			_idle(dt)
	# eyes
	_dart_in -= dt
	if _dart_in <= 0.0:
		_dart_in = _rng.randf_range(0.35, 2.3)
		var far := 1.0 if _rng.randf() < 0.75 else 2.6
		_dart = Vector2(_rng.randf_range(-2.6, 2.6), _rng.randf_range(-1.3, 1.3)) * far
	if _held[GAZE] <= 0.0:
		var want := _wanted() + (_saccade if staged() else _dart)
		if (want - _gaze).length() > (9.0 if staged() else 14.0) and _blink_t < 0.0 and _rng.randf() < (0.6 if staged() else 0.35):
			blink() # a big jump of the eyes takes the lids along
		_gaze = _gaze.move_toward(want, dt * 420.0)
	# lids
	_blink_in -= dt
	if _blink_in <= 0.0:
		blink()
		_blink_in = 0.32 if _rng.randf() < (0.22 if staged() else 0.14) else _rng.randf_range(1.5, 4.8 if staged() else 5.6)
	var closing := 0.0
	if _blink_t >= 0.0:
		_blink_t += dt
		closing = smoothstep(0.0, 0.075, _blink_t) * (1.0 - smoothstep(0.105, 0.27, _blink_t))
		if _blink_t > 0.27:
			_blink_t = -1.0
	if _held[LIDS] <= 0.0:
		_low = feels * float(_mood.get("low", 0.0))
		_lids = lerpf(feels * float(_mood.get("lids", 0.0)) - 0.1 * talk + _quirk_now.w, 1.0, closing)
	if _held[BROWS] <= 0.0:
		# whoever speaks lifts a brow on the loud words, one a little more than the other
		var up := feels * float(_mood.get("brows", 0.0)) + 0.42 * talk
		_brows = _brows.lerp(Vector2(up * 0.8 + _quirk_now.x, up + _quirk_now.y), 1.0 - exp(-dt * 14.0))
	if _held[MOUTH] <= 0.0:
		_mouth = lerpf(_mouth, feels * float(_mood.get("mouth", 0.0)) + _quirk_now.z, 1.0 - exp(-dt * 18.0))
	if not _near:
		return
	_show_jaw()
	_show_brows()
	_show_mouth()
	_show_eyes()


## Standing or rolling slowly with nobody driving him: a new thing to look at every few seconds, now and then the lens if
## it is close and in front of him; a brow, a corner of the mouth, eyes a little narrower. Small, and never on a clock.
func _idle(dt: float) -> void:
	var free := _held[GAZE] <= 0.0 and _aim_left <= 0.0 and _going.length() < IDLE_SPEED
	_idle_w = move_toward(_idle_w, 1.0 if free else 0.0, dt * (0.8 if free else 4.0))
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in = _rng.randf_range(1.6, 5.2)
		_lens = _rng.randf() < 0.4
		_look = Vector2(_rng.randf_range(12.0, 34.0) * (1.0 if _look.x < 0.0 else -1.0), _rng.randf_range(-9.0, 9.0)) if _rng.randf() < 0.7 else Vector2(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-14.0, 2.0))
	var target := _look
	if _lens:
		var cam := who.get_viewport().get_camera_3d() if who.is_inside_tree() else null
		if cam and cam.global_position.distance_to(_at.origin) < 7.0:
			var to := (_at.basis * Basis(nod).inverse()).inverse() * (cam.global_position - _at.origin)
			var at := Vector2(rad_to_deg(atan2(-to.x, -to.z)), rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())))
			if absf(at.x) < 48.0 and absf(at.y) < 20.0:
				target = at
	_target = target
	_turn_head(target * HEAD_PART * _idle_w, dt)
	_quirk_in -= dt
	_quirk_left -= dt
	if _quirk_in <= 0.0:
		_quirk_in = _rng.randf_range(2.2, 6.5)
		_quirk_left = _rng.randf_range(0.5, 1.7)
		_quirk = [Vector4(0.12, 0.62, 0.0, -0.05), Vector4(0.4, 0.46, 0.0, -0.08), Vector4(-0.3, -0.34, -0.12, 0.2), Vector4(0.06, 0.1, 0.42, 0.08), Vector4(-0.1, 0.22, 0.24, 0.14), Vector4(0.0, 0.0, -0.3, 0.05)][_rng.randi() % 6]
	_quirk_now = _quirk_now.lerp(_quirk * _idle_w if _quirk_left > 0.0 else Vector4.ZERO, 1.0 - exp(-dt * 7.0))


## The head is heavy: it sets off after the eyes and arrives without overshoot.
func _turn_head(aim: Vector2, dt: float) -> void:
	_head_v += ((aim - _head) * 30.0 - _head_v * 11.0) * minf(dt, 0.05)
	_head += _head_v * minf(dt, 0.05)
	nod = Quaternion(Vector3.UP, deg_to_rad(_head.x)) * Quaternion(Vector3.RIGHT, deg_to_rad(_head.y)) * Quaternion(Vector3.BACK, deg_to_rad(_head.x * -0.12))


## Small things a face does while it waits to be picked: brows, corners, lids, and how lopsided.
const STAGE_QUIRKS: Array[Array] = [
	[Vector4(0.1, 0.7, 0.3, -0.02), -0.35], [Vector4(0.0, 0.05, 0.45, 0.02), 0.4], [Vector4(-0.45, -0.4, -0.08, 0.08), 0.0],
	[Vector4(0.55, 0.45, 0.1, -0.09), 0.0], [Vector4(0.05, 0.1, -0.3, 0.0), 0.15], [Vector4(0.45, 0.05, 0.2, -0.04), -0.2]]


## He waits for the player and is no portrait of himself: on the lens most of the time, the eyes never quite still, now
## and then away to his city, his board or the menu, the head following part of the way, and something small about brow
## and mouth every few seconds. Never on a clock.
func _stage_life(dt: float) -> void:
	_idle_w = 0.0
	_rested -= dt
	_saccade_in -= dt
	if _saccade_in <= 0.0:
		_saccade_in = _rng.randf_range(0.25, 1.3)
		var far := 1.0 if _rng.randf() < 0.82 else 2.8
		_saccade = Vector2(_rng.randf_range(-1.3, 1.3), _rng.randf_range(-0.8, 0.8)) * far
	_away_left -= dt
	_away_in -= dt
	if _away_in <= 0.0:
		_away_in = _rng.randf_range(3.4, 6.2)
		glance(["city", "board", "menu"][_rng.randi() % 3], _rng.randf_range(0.9, 1.7))
	_turn_head(_away * HEAD_PART if _away_left > 0.0 else Vector2.ZERO, dt)
	_quirk_in -= dt
	_quirk_left -= dt
	if _quirk_in <= 0.0:
		_quirk_in = _rng.randf_range(1.8, 4.2)
		_quirk_left = _rng.randf_range(0.7, 1.9)
		var next: Array = STAGE_QUIRKS[_rng.randi() % STAGE_QUIRKS.size()]
		_quirk = next[0]
		_skew = next[1]
	_quirk_now = _quirk_now.lerp(_quirk if _quirk_left > 0.0 else Vector4.ZERO, 1.0 - exp(-dt * 6.0))


## Where his eyes go while he stands for the lens, relative to the head.
func _stage_eyes() -> Vector2:
	if _away_left > 0.0:
		return _away
	if not _lens_at.is_finite():
		return Vector2.ZERO
	var to := _at.basis.inverse() * (_lens_at - _at.origin)
	var yaw := rad_to_deg(atan2(-to.x, -to.z))
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	return Vector2.ZERO if absf(yaw) > 60.0 else Vector2(clampf(yaw, -20.0, 20.0), clampf(pitch, -12.0, 10.0))


func _voice() -> float:
	var out := 0.0
	for bus: StringName in ([&"VoiceNear"] if kind == "hero" else [&"VoiceWorld", &"VoiceComms"]):
		var i := AudioServer.get_bus_index(bus)
		if i >= 0:
			out = maxf(out, db_to_linear(AudioServer.get_bus_peak_volume_left_db(i, 0)))
	return clampf(out * 2.2, 0.0, 1.0)


## Where the eyes belong when nobody says so, relative to the head.
func _wanted() -> Vector2:
	var at := Vector3.INF
	if _aim_left > 0.0:
		at = _aim
	elif kind == "hero" and staged():
		return _stage_eyes()
	elif kind == "hero":
		if _going.length() > 1.2:
			at = _at.origin + _going.normalized() * 9.0 + Vector3.DOWN * 0.9 # the ground he is about to reach
		if _idle_w > 0.5 or not at.is_finite():
			var eye := _target - _head
			return Vector2(clampf(eye.x, -26.0, 26.0), clampf(eye.y, -14.0, 14.0)) * _idle_w
	elif star.is_finite() and star.distance_squared_to(_at.origin) < 3600.0:
		at = star
	if not at.is_finite():
		return Vector2.ZERO
	var to := _at.basis.inverse() * (at - _at.origin)
	var yaw := rad_to_deg(atan2(-to.x, -to.z))
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	if absf(yaw) > 75.0: # behind him: the eyes do not strain after it
		return Vector2.ZERO
	return Vector2(clampf(yaw, -28.0, 28.0), clampf(pitch, -16.0, 14.0))


## The skeleton has its final pose, whoever had a hand in it: now it is known which way the head points.
func _settled() -> void:
	if not is_instance_valid(skeleton) or not skeleton.is_inside_tree():
		return
	var i: int = _bones["head"]
	var pose := skeleton.global_transform * skeleton.get_bone_global_pose(i)
	var turn := (pose.basis.orthonormalized() * skeleton.get_bone_global_rest(i).basis.orthonormalized().inverse()).orthonormalized()
	_at = Transform3D(turn, pose.origin + turn.y * 0.05)
	if kind == "hero":
		if who.is_visible_in_tree() and who.get_viewport() == who.get_tree().root:
			star = _at.origin
		var dt := maxf(who.get_process_delta_time(), 0.001)
		if _was.is_finite():
			var v := (_at.origin - _was) / dt
			_going = _going.lerp(v, 1.0 - exp(-dt * 6.0)) if v.length() < 60.0 else Vector3.ZERO
		_was = _at.origin
	if _near:
		var q := turn.get_rotation_quaternion()
		mesh.set_instance_shader_parameter("head_turn", Vector4(q.x, q.y, q.z, q.w))


func _show_eyes() -> void:
	mesh.set_instance_shader_parameter("eyes", Vector4(deg_to_rad(_gaze.x), deg_to_rad(_gaze.y), _lids, maxf(_low, maxf(_mouth, 0.0) * 0.6)))


## Moves a bone by `by` metres and turns it by `turn` radians round the line of sight, in the head's own directions.
func _shift(bone: String, by: Vector3, turn: float = 0.0) -> void:
	var i: int = _bones[bone]
	var rest := skeleton.get_bone_rest(i)
	var up := skeleton.get_bone_global_rest(skeleton.get_bone_parent(i)).basis.orthonormalized().inverse()
	skeleton.set_bone_pose_position(i, rest.origin + up * by)
	skeleton.set_bone_pose_rotation(i, (up * Basis(Vector3.BACK, turn) * up.inverse()).get_rotation_quaternion() * rest.basis.get_rotation_quaternion())


func _show_brows() -> void:
	for side: Array in [["brow.L", -1.0, _brows.x], ["brow.R", 1.0, _brows.y]]:
		var out: float = side[1]
		var k: float = side[2]
		if k >= 0.0:
			_shift(side[0], Vector3(0.0, 0.0062 * k, 0.001 * k), 0.07 * k * out)
		else: # anger: down, together, the inner end lowest
			_shift(side[0], Vector3(0.003 * k * out, 0.0042 * k, 0.0015 * k), -0.17 * k * out)


func _show_mouth() -> void:
	var k := _mouth
	for side: Array in [["mouth.L", -1.0], ["mouth.R", 1.0]]:
		var out: float = side[1]
		if k >= 0.0:
			var one := k * (1.0 + (_skew * out if staged() else 0.0))
			_shift(side[0], Vector3(0.0058 * one * out, 0.0062 * one, 0.0028 * one))
		else: # drawn down and wide
			_shift(side[0], Vector3(-0.0022 * k * out, 0.0058 * k, -0.0010 * k))


func _show_jaw() -> void:
	var i: int = _bones["jaw"]
	if i < 0:
		return
	var rest := skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
	var whole := skeleton.get_bone_global_rest(i).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(i, rest * whole.inverse() * Quaternion(Vector3.RIGHT, -JAW_OPEN * _jaw) * whole)


## Standing for the lens he is not a statue: he breathes, and on the title his weight goes from one leg to the other,
## never on a beat. Laid over whatever pose the motion code gave him, on the bones, and only while he is presented.
class Life extends SkeletonModifier3D:
	const SHIFT := 0.034 ## metres the hips go to one side
	const BREATH := 1.7 ## radians a second: a breath in under four seconds
	const RISE := 0.0045 ## metres the shoulders come up with it
	var face: WeakRef
	var rng := RandomNumberGenerator.new()
	var weight := 0.0 ## 0 in play .. 1 standing for the lens
	var _side := 0.0
	var _side_v := 0.0
	var _side_to := 1.0
	var _side_in := 2.5
	var breath := 0.0 ## 0 in play .. 1 standing for a lens
	var _lungs := 0.0

	func _process_modification_with_delta(delta: float) -> void:
		var f: Face = face.get_ref() if face else null
		var sk := get_skeleton()
		if f == null or sk == null:
			return
		var dt := minf(delta, 0.05)
		weight = move_toward(weight, 1.0 if f.staged() and f._title else 0.0, dt * 2.5)
		breath = move_toward(breath, 1.0 if f.staged() else 0.0, dt * 2.5)
		if breath <= 0.0:
			return
		_side_in -= dt
		if _side_in <= 0.0:
			_side_in = rng.randf_range(2.8, 6.0)
			_side_to = rng.randf_range(0.45, 1.0) * (-1.0 if _side_to > 0.0 else 1.0)
		_side_v += ((_side_to - _side) * 5.0 - _side_v * 4.2) * dt
		_side += _side_v * dt
		var lean := _side * weight
		_lungs += dt * BREATH
		var full := (0.5 - 0.5 * cos(_lungs)) * breath

		var hand := sk.find_bone("hand.L") # it rests on the nose of his board, and stays there
		var rested := sk.get_bone_global_pose(hand).origin

		# hips to one side, shoulders the other way, and both soles stay where they were
		var hips := sk.find_bone("hips")
		var was := sk.get_bone_global_pose(hips).origin.y - sk.get_bone_global_pose(sk.find_bone("foot.L")).origin.y
		var over := sk.get_bone_global_pose(sk.get_bone_parent(hips)).basis.orthonormalized().inverse() if sk.get_bone_parent(hips) >= 0 else Basis.IDENTITY
		var by := SHIFT * lean
		sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips) + over * Vector3(by, -absf(by) * 0.18, 0.0))
		var swing := atan2(by, maxf(was, 0.3))
		for side: String in ["L", "R"]:
			_turn(sk, "thigh." + side, Vector3.BACK, -swing)
			_turn(sk, "foot." + side, Vector3.BACK, swing)
		_turn(sk, "hips", Vector3.BACK, 0.022 * lean)
		_turn(sk, "thigh.L", Vector3.BACK, -0.022 * lean)
		_turn(sk, "thigh.R", Vector3.BACK, -0.022 * lean)
		_turn(sk, "spine", Vector3.BACK, -0.034 * lean)
		_turn(sk, "chest", Vector3.BACK, -0.016 * lean)
		_turn(sk, "neck", Vector3.BACK, 0.022 * lean)
		# the chest fills and opens, the shoulders come up with it, and the head stays where it was looking
		_turn(sk, "chest", Vector3.RIGHT, 0.017 * full)
		_turn(sk, "neck", Vector3.RIGHT, -0.012 * full)
		for side: String in ["L", "R"]:
			_move(sk, "upper_arm." + side, Vector3(0.0, RISE * full, 0.0))

		if weight > 0.0:
			_hold(sk, "upper_arm.L", hand, rested)

	## Swings the arm at `root` so that its hand is back at `to`, whatever the body under it has done.
	func _hold(sk: Skeleton3D, root: String, hand: int, to: Vector3) -> void:
		var from := sk.get_bone_global_pose(sk.find_bone(root)).origin
		var now := sk.get_bone_global_pose(hand).origin - from
		var want := to - from
		var axis := now.cross(want)
		if axis.length() > 0.00001:
			_turn(sk, root, axis.normalized(), now.angle_to(want))
		_move(sk, "forearm.L", to - sk.get_bone_global_pose(hand).origin) # what a turn cannot reach: millimetres, at the elbow so the shoulder keeps its breath

	## Turns a bone by `angle` round an axis of the skeleton's own space, on top of its pose.
	func _turn(sk: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
		var i := sk.find_bone(bone)
		if i < 0 or is_zero_approx(angle):
			return
		var parent := sk.get_bone_parent(i)
		var over := sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
		sk.set_bone_pose_rotation(i, over.inverse() * Quaternion(axis, angle) * over * sk.get_bone_pose_rotation(i))

	func _move(sk: Skeleton3D, bone: String, by: Vector3) -> void:
		var i := sk.find_bone(bone)
		if i < 0:
			return
		var parent := sk.get_bone_parent(i)
		var over := sk.get_bone_global_pose(parent).basis.orthonormalized().inverse() if parent >= 0 else Basis.IDENTITY
		sk.set_bone_pose_position(i, sk.get_bone_pose_position(i) + over * by)
