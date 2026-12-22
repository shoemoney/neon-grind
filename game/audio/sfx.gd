extends Node
## Autoload "Sfx": one-shots, loops, music and voice. Missing files are silent, unknown ids warn once.

const SFX_DIR := "res://assets/sfx/"
const MUSIC_DIR := "res://assets/music/"
const VO_DIR := "res://assets/vo/"
const BUS_LAYOUT := "res://audio/buses.tres"

const ONE_SHOTS: PackedStringArray = ["ollie", "land", "land_hard", "flip", "catch", "grind_start", "grind_end", "bail", "bash", "hit", "coin_shot", "coin_hit", "money", "combo_tick", "combo_bank", "combo_big", "special_ready", "overclock_on", "overclock_off", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "siren_blip", "gunshot", "laser", "explosion", "drone_down", "glass", "spray", "pickup", "push", "wallride", "heat_up", "boost", "horn", "joint_click", "whoosh", "punch_light", "punch_heavy", "punch_arm", "body_wall", "body_container", "ko", "shield_clang", "board_clang", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "couple_short", "gauntlet_slam", "crowd_gasp", "crowd_cheer", "crowd_whoa", "crowd_boo", "thunder", "car_pass", "sting_bank", "sting_ko", "sting_win"]
const LOOPS: PackedStringArray = ["roll_asphalt", "grind", "wind", "boost_loop", "rain", "city", "siren", "drone_hum", "spray_loop", "engine", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet", "throne_loop"]
const AMBIENT: PackedStringArray = ["rain", "city", "siren"]
## Ids whose pitch must stay exact (musical cues).
const TUNED: PackedStringArray = ["money", "combo_bank", "combo_big", "special_ready", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "heat_up", "horn", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "sting_bank", "sting_ko", "sting_win"]
const POLYPHONY: Dictionary = {"ui_move": 2, "ui_ok": 2, "ui_back": 2, "combo_tick": 2, "money": 3, "coin_shot": 4, "coin_hit": 4, "gunshot": 6, "laser": 4, "explosion": 3, "glass": 3, "mission_start": 1, "mission_win": 1, "mission_fail": 1, "combo_bank": 1, "combo_big": 1, "horn": 2, "siren_blip": 1, "crowd_gasp": 2, "crowd_cheer": 2, "crowd_whoa": 2, "crowd_boo": 1, "thunder": 2, "car_pass": 2, "sting_bank": 1, "sting_ko": 1, "sting_win": 1, "rampage_1": 1, "rampage_2": 1, "rampage_3": 1, "rampage_4": 1}
const DEFAULT_POLYPHONY := 3
const POOL_2D := 24
const POOL_3D := 24
const PITCH_SPREAD := 0.04
const RETRIGGER_MS := 25
const CROSSFADE := 1.2
## Voice lines push music, effects and ambience back.
const DUCK_DB := -6.0
const DUCK_SFX_DB := -2.0
## The music masters are around -12 LUFS and the voice around -17.
const MUSIC_TRIM_DB := -5.0
const VOICE_TRIM_DB := 1.0
## Hits that side-chain the music for a moment.
const BIG_HITS: Dictionary = {"land_hard": -3.0, "bail": -4.0, "explosion": -5.0, "punch_heavy": -3.0, "punch_arm": -3.5, "body_wall": -4.0, "body_container": -5.0, "ko": -6.0, "gauntlet_slam": -6.0, "rampage_1": -3.0, "rampage_2": -3.5, "rampage_3": -4.0, "rampage_4": -5.0}
const HIT_RECOVERY_DB := 14.0 ## per second
## Extra pitch and level spread so fights never machine-gun.
const COMBAT: PackedStringArray = ["hit", "bash", "punch_light", "punch_heavy", "punch_arm", "body_wall", "body_container", "ko", "shield_clang", "board_clang", "whoosh"]
## Surface kind -> loop that carries it. set_loop("roll_asphalt") is spread over these.
const SURFACES: Dictionary = {"asphalt": "roll_asphalt", "tile": "roll_tile", "concrete": "roll_concrete", "wood": "roll_wood", "metal": "roll_metal"}
const WETNESS: Dictionary = {"asphalt": 0.55, "tile": 0.45, "concrete": 0.3, "wood": 0.12, "metal": 0.25}
const JOINTS: Dictionary = {"tile": 1.5, "concrete": 3.2} ## metres between slab joints
const WHEELBASE := 0.36
## Reverb on the Sfx bus per space: room, damping, wet, predelay ms, high-pass.
const SPACES: Dictionary = {
	"open": [0.2, 0.7, 0.04, 20.0, 0.25],
	"plaza": [0.45, 0.55, 0.09, 75.0, 0.3],
	"alley": [0.42, 0.3, 0.19, 28.0, 0.2],
	"drain": [0.86, 0.22, 0.28, 48.0, 0.1],
	"warehouse": [0.66, 0.45, 0.22, 32.0, 0.15],
}
const BEATS := preload("res://audio/beats.gd")
## Gain at full calm for the EQ bands 32, 100, 320, 1k, 3.2k, 10k: the drums live at both ends.
const CALM_EQ: PackedFloat32Array = [-8.0, -6.0, -1.0, 0.0, -4.0, -8.0]
const SPEED_OF_SOUND := 110.0 ## lower than real, so a passing car is clearly heard to bend
const SILENCE := 0.001

var warned: Dictionary = {}

var _streams: Dictionary = {} ## id -> Array[AudioStream]
var _last_variant: Dictionary = {}
var _last_ms: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _loops: Dictionary = {} ## id -> {player, vol, pitch, target, target_pitch}
var _music: Array[AudioStreamPlayer] = []
var _music_gain: PackedFloat32Array = [0.0, 0.0]
var _music_cur := 0
var _track := ""
var _voice: AudioStreamPlayer
var _voice_left := 0.0
var _duck := 0.0
var _muffle_requested := false
var _overclocked := false
var _last_usec := 0
var _serial := 0
var _roll_vol := 0.0
var _roll_pitch := 1.0
var _roll_mix: Dictionary = {}
var _surface_set := "auto"
var _surface := "asphalt"
var _wet := 0.55
var _joint_left := 1.5
var _rear_left := -1.0
var _space_set := "auto"
var _space := "open"
var _space_now: PackedFloat32Array = [0.2, 0.7, 0.04, 20.0, 0.25]
var _sense_left := 0.0
var _intensity := 1.0
var _intensity_now := 1.0
var _hit_duck := 0.0
var _doppler := 1.0
var _traffic_left := 0.0
var _car_id := 0
var _car_dist := INF
var _car_closing := false
var _pass_cool := 0.0
var _listener := Vector3.ZERO
var _listener_velocity := Vector3.ZERO
var _ray := PhysicsRayQueryParameters3D.new()
var _thunder_in: PackedFloat32Array = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists(BUS_LAYOUT):
		AudioServer.set_bus_layout(load(BUS_LAYOUT) as AudioBusLayout)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 9.0
		p3.max_distance = 110.0
		p3.max_db = 3.0
		p3.attenuation_filter_cutoff_hz = 9000.0
		add_child(p3)
		_pool_3d.append(p3)
	for i in 2:
		var m := AudioStreamPlayer.new()
		m.bus = &"Music"
		add_child(m)
		_music.append(m)
	_voice = AudioStreamPlayer.new()
	_voice.bus = &"Voice"
	add_child(_voice)
	for id in ONE_SHOTS:
		_load_variants(id)
	for id in LOOPS:
		_load_variants(id)
	G.overclock_changed.connect(func(on: bool) -> void:
		_overclocked = on
		_apply_muffle())
	G.game_state_changed.connect(func(_s: String) -> void: _apply_muffle())
	G.combo_banked.connect(func(total: int, _line: String) -> void:
		if total >= 5000:
			sting("bank"))
	G.mission_finished.connect(func(_id: String, _title: String, success: bool, _reward: int) -> void:
		if success:
			sting("win"))
	_ray.collision_mask = 1
	_last_usec = Time.get_ticks_usec()
	_apply_volumes()

func _exit_tree() -> void:
	for p in _pool:
		p.stop()
	for p3 in _pool_3d:
		p3.stop()
	for m in _music:
		m.stop()
	_voice.stop()
	for id: String in _loops:
		var player: AudioStreamPlayer = _loops[id]["player"]
		player.stop()

## First stream for an id, or null when the id is unknown.
func resolve(id: String) -> AudioStream:
	var list: Array = _variants(id)
	return null if list.is_empty() else list[0] as AudioStream

func variant_count(id: String) -> int:
	return _variants(id).size()

func play(id: String, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := _pick(id)
	if stream == null:
		return
	var p: AudioStreamPlayer = _claim(_pool, id) as AudioStreamPlayer
	p.stream = stream
	p.bus = &"Ui" if id.begins_with("ui_") or id.begins_with("sting_") else &"Sfx"
	p.volume_db = volume_db + _spread_db(id)
	p.pitch_scale = _jitter(id, pitch)
	p.play()

func play_at(id: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := _pick(id)
	if stream == null:
		return
	var p: AudioStreamPlayer3D = _claim(_pool_3d, id) as AudioStreamPlayer3D
	p.stream = stream
	var blocked := is_occluded(pos)
	p.bus = &"SfxOccluded" if blocked else &"Sfx"
	p.volume_db = volume_db + _spread_db(id) - (4.0 if blocked else 0.0)
	p.pitch_scale = _jitter(id, pitch)
	p.position = pos
	p.play()

func set_loop(id: String, volume_linear: float, pitch := 1.0) -> void:
	if id == "roll_asphalt":
		# Callers only know "rolling"; _update_roll picks what the wheels are on.
		_roll_vol = clampf(volume_linear, 0.0, 2.0)
		_roll_pitch = pitch
		return
	_drive_loop(id, volume_linear, pitch)

func _drive_loop(id: String, volume_linear: float, pitch: float) -> void:
	var entry: Dictionary = _loops.get(id, {})
	if entry.is_empty():
		if volume_linear <= 0.0:
			return
		var stream := resolve(id)
		if stream == null:
			return
		var p := AudioStreamPlayer.new()
		p.stream = _looped(stream)
		p.bus = &"Ambient" if AMBIENT.has(id) else &"Sfx"
		p.volume_db = -80.0
		add_child(p)
		entry = {"player": p, "vol": 0.0, "pitch": pitch, "target": 0.0, "target_pitch": pitch}
		_loops[id] = entry
	entry["target"] = clampf(volume_linear, 0.0, 2.0)
	entry["target_pitch"] = clampf(pitch, 0.1, 4.0)

func music(track: String) -> void:
	if track == _track:
		return
	_track = track
	_music_cur = 1 - _music_cur
	var p := _music[_music_cur]
	p.stop()
	_music_gain[_music_cur] = 0.0
	p.stream = null
	var path := MUSIC_DIR + track + ".mp3"
	if track.is_empty() or not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	p.stream = stream
	p.volume_db = -80.0
	p.play()

## Plays a voice line and returns its length in seconds, 0 when the file is missing.
func say(line_id: String) -> float:
	var path := VO_DIR + line_id + ".mp3"
	if line_id.is_empty() or not ResourceLoader.exists(path):
		return 0.0
	var stream := load(path) as AudioStream
	if stream == null:
		return 0.0
	_voice.stream = stream
	_voice.play()
	_voice_left = stream.get_length()
	return _voice_left

## "asphalt" | "tile" | "concrete" | "wood" | "metal", or "auto" to read the player's position.
func set_surface(kind: String) -> void:
	if kind != "auto" and not SURFACES.has(kind):
		_warn_once("surface " + kind)
		return
	_surface_set = kind
	if kind != "auto":
		_surface = kind
		_wet = WETNESS[kind]

func surface() -> String:
	return _surface

## "open" | "plaza" | "alley" | "drain" | "warehouse", or "auto" to read the player's position.
func set_space(space_name: String) -> void:
	if space_name != "auto" and not SPACES.has(space_name):
		_warn_once("space " + space_name)
		return
	_space_set = space_name
	if space_name != "auto":
		_space = space_name

func space() -> String:
	return _space

## Surface under a point, from the district layout in world/.
func surface_at(pos: Vector3, up := Vector3.UP) -> String:
	var ax := absf(pos.x)
	var az := absf(pos.z)
	var tilted := up.y < 0.97
	if pos.x > -139.0 and pos.x < -111.0 and pos.y < 0.4:
		return "concrete"
	if pos.y < 0.12 and (absf(ax - 60.0) < 7.0 or absf(az - 60.0) < 7.0):
		return "asphalt"
	if ax < 48.0 and az < 48.0:
		return "tile" if pos.y > -0.2 and not tilted else "concrete"
	if pos.x > 121.0 and pos.x < 143.0 and pos.z > 100.0 and pos.z < 124.0: # yard halfpipe
		return "wood"
	if pos.x > 72.0 and pos.z < -72.0: # Chrome Heights
		if pos.y > 15.0 or (pos.x > 154.0 and pos.x < 160.0 and pos.z > -136.0 and pos.z < -88.0 and pos.y > 0.3):
			return "metal"
		if absf(pos.z + 84.0) < 5.0 and pos.x < 146.0 and (tilted or pos.y > 0.35):
			return "wood"
		return "tile" if pos.y > 2.5 else "concrete"
	if ax < 48.0 and pos.z < -72.0 and pos.y > 5.0: # Neon Row roofs
		return "metal" if tilted or pos.y > 6.2 else "concrete"
	if tilted and pos.z > 72.0:
		return "wood"
	return "concrete"

func space_at(pos: Vector3) -> String:
	if pos.x > -139.0 and pos.x < -111.0 and pos.y < -0.5:
		return "drain"
	if pos.y < 5.0 and ((pos.x > 102.0 and pos.x < 126.0 and pos.z > 136.0 and pos.z < 156.0) or (absf(pos.x) < 20.0 and pos.z > 140.0 and pos.z < 158.0)):
		return "warehouse"
	if pos.y < 5.0 and absf(pos.x) < 10.0 and pos.z < -74.0 and pos.z > -158.0:
		return "alley"
	if absf(pos.x) < 48.0 and absf(pos.z) < 48.0:
		return "plaza"
	return "open"

## Music energy: 0 is calm (drums filtered and pulled back), 1 is the full mix.
func set_intensity(value: float) -> void:
	_intensity = clampf(value, 0.0, 1.0)

func intensity() -> float:
	return _intensity

## Side-chain the music by hand, in dB (negative).
func duck(db: float) -> void:
	_hit_duck = minf(_hit_duck, db)

## Musical accent: "bank" | "ko" | "win".
func sting(kind: String) -> void:
	play("sting_" + kind, -3.0)
	duck(-4.0)

## Crowd voices: "gasp" | "cheer" | "whoa" | "boo". Positional when pos is given.
func react(kind: String, pos := Vector3.INF) -> void:
	var id := "crowd_" + kind
	if pos.is_finite():
		play_at(id, pos, 2.0)
	else:
		play(id, -6.0)

## Call on a lightning flash; the rumble arrives after the delay.
func thunder(delay := -1.0) -> void:
	_thunder_in.append(delay if delay >= 0.0 else randf_range(0.5, 2.2))

## Tempo of the current track, 0 without one.
func bpm() -> float:
	return (BEATS.TRACKS[_track] as Vector2).x if BEATS.TRACKS.has(_track) else 0.0

## Position inside the current beat, 0 on the beat rising to 1.
func beat_phase() -> float:
	return fposmod(_beats_elapsed(), 1.0)

## Beats since the first one in the track; restarts when the track loops.
func beat_index() -> int:
	return int(floorf(_beats_elapsed()))

func _beats_elapsed() -> float:
	var m := _music[_music_cur]
	if not m.playing or not BEATS.TRACKS.has(_track):
		return 0.0
	var grid: Vector2 = BEATS.TRACKS[_track]
	var at := m.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
	return (at - grid.y) * grid.x / 60.0

## True when world geometry stands between the camera and pos.
func is_occluded(pos: Vector3) -> bool:
	var cam: Camera3D = G.camera
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return false
	_ray.from = cam.global_position
	_ray.to = pos + Vector3.UP * 0.8 # feet-level sources must not be hidden by their own floor
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(_ray)
	return not hit.is_empty() and (hit["position"] as Vector3).distance_to(pos) > 1.5

## Low-pass on the music bus; pause and overclock also apply it on their own.
func set_muffled(on: bool) -> void:
	_muffle_requested = on
	_apply_muffle()

func is_muffled() -> bool:
	var bus := AudioServer.get_bus_index(&"Music")
	return bus >= 0 and AudioServer.get_bus_effect_count(bus) > 0 and AudioServer.is_bus_effect_enabled(bus, 0)

func _process(_delta: float) -> void:
	# Real time, so hit-stop and slow motion do not stall fades.
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last_usec) / 1000000.0, 0.1)
	_last_usec = now
	var halted: bool = G.state == "pause" or G.state == "shop"
	var k := 1.0 - exp(-dt * 14.0)
	_sense(dt)
	_update_roll(dt, halted)
	_update_traffic(dt)
	_update_space(dt)
	_update_music_tone(dt)
	for i in range(_thunder_in.size() - 1, -1, -1):
		_thunder_in[i] -= dt
		if _thunder_in[i] <= 0.0:
			_thunder_in.remove_at(i)
			play("thunder", randf_range(-6.0, 0.0))
	for id: String in _loops:
		var e: Dictionary = _loops[id]
		var target: float = e["target"]
		if halted and not AMBIENT.has(id):
			target = 0.0
		var vol: float = lerpf(e["vol"], target, k)
		var pitch: float = lerpf(e["pitch"], e["target_pitch"], k)
		e["vol"] = vol
		e["pitch"] = pitch
		var p: AudioStreamPlayer = e["player"]
		if vol < SILENCE and target <= 0.0:
			if p.playing:
				p.stop()
			continue
		p.volume_db = linear_to_db(maxf(vol, SILENCE))
		p.pitch_scale = pitch * (_doppler if id == "engine" else 1.0)
		if not p.playing and target > 0.0:
			p.play(randf() * p.stream.get_length())
	_voice_left = maxf(0.0, _voice_left - dt)
	_duck = move_toward(_duck, DUCK_DB if _voice_left > 0.0 else 0.0, dt * 30.0)
	_hit_duck = move_toward(_hit_duck, 0.0, dt * HIT_RECOVERY_DB)
	for i in 2:
		var m := _music[i]
		var goal := 1.0 if i == _music_cur else 0.0
		_music_gain[i] = move_toward(_music_gain[i], goal, dt / CROSSFADE)
		if not m.playing:
			continue
		if goal == 0.0 and _music_gain[i] <= 0.0:
			m.stop()
		else:
			# Equal-power curve keeps the crossfade from dipping.
			m.volume_db = linear_to_db(maxf(sin(_music_gain[i] * PI * 0.5), SILENCE))
	_apply_volumes()

func _apply_volumes() -> void:
	var sfx: float = G.settings.get("sfx", 0.9)
	var mus: float = G.settings.get("music", 0.7)
	var voice: float = G.settings.get("voice", 1.0)
	var under := _duck / DUCK_DB
	_set_bus(&"Music", mus, MUSIC_TRIM_DB + _duck + _hit_duck - 4.0 * (1.0 - _intensity_now))
	_set_bus(&"Sfx", sfx, DUCK_SFX_DB * under)
	_set_bus(&"Ambient", sfx, DUCK_SFX_DB * under - (6.0 if _space == "warehouse" else 0.0))
	_set_bus(&"Ui", sfx, 0.0)
	_set_bus(&"Voice", voice, VOICE_TRIM_DB)

func _set_bus(bus_name: StringName, linear: float, offset_db: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus < 0:
		return
	AudioServer.set_bus_mute(bus, linear <= SILENCE)
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(linear, SILENCE)) + offset_db)

func _apply_muffle() -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	if bus < 0 or AudioServer.get_bus_effect_count(bus) == 0:
		return
	AudioServer.set_bus_effect_enabled(bus, 0, _muffle_requested or _overclocked or G.state == "pause" or G.state == "shop")

func _variants(id: String) -> Array:
	if not _streams.has(id):
		_load_variants(id)
	var list: Array = _streams[id]
	if list.is_empty():
		_warn_once("sound id '%s'" % id)
	return list

func _warn_once(what: String) -> void:
	if not warned.has(what):
		warned[what] = true
		push_warning("Sfx: unknown or missing " + what)

func _load_variants(id: String) -> void:
	var list: Array = []
	for i in 9:
		var stem := id if i == 0 else "%s_%d" % [id, i]
		var path := SFX_DIR + stem + ".wav"
		if ResourceLoader.exists(path):
			list.append(load(path))
		elif i > 0:
			break
	_streams[id] = list

func _pick(id: String) -> AudioStream:
	var list: Array = _variants(id)
	if list.is_empty():
		return null
	var now := Time.get_ticks_msec()
	if now - int(_last_ms.get(id, -1000)) < (8 if id == "joint_click" else RETRIGGER_MS):
		return null
	_last_ms[id] = now
	var i := 0
	if list.size() > 1:
		var last := int(_last_variant.get(id, -1))
		i = randi() % list.size() if last < 0 else (last + 1 + randi() % (list.size() - 1)) % list.size()
		_last_variant[id] = i
	if BIG_HITS.has(id):
		duck(BIG_HITS[id])
	return list[i] as AudioStream

func _jitter(id: String, pitch: float) -> float:
	if not TUNED.has(id):
		var spread := PITCH_SPREAD * (1.8 if COMBAT.has(id) else 1.0)
		pitch *= randf_range(1.0 - spread, 1.0 + spread)
	return clampf(pitch, 0.1, 4.0)

func _spread_db(id: String) -> float:
	return randf_range(-1.5, 0.5) if COMBAT.has(id) else 0.0

## Follows the player for whatever the game has not set by hand.
func _sense(dt: float) -> void:
	_sense_left -= dt
	if _sense_left > 0.0:
		return
	_sense_left = 0.1
	var player: Node3D = G.player
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		return
	var pos := player.global_position
	if _surface_set == "auto":
		var up: Variant = player.get("up_normal")
		_surface = surface_at(pos, up if up is Vector3 else Vector3.UP)
		_wet = WETNESS[_surface]
		if pos.y < -4.3 and absf(pos.x + 125.0) < 3.0: # water down the middle of The Cut
			_wet = 1.3
		elif space_at(pos) == "warehouse":
			_wet = 0.0
	if _space_set == "auto":
		_space = space_at(pos)

func _update_roll(dt: float, halted: bool) -> void:
	var fade := 1.0 - exp(-dt * 5.0)
	for kind: String in SURFACES:
		var id: String = SURFACES[kind]
		var target := _roll_vol if kind == _surface else 0.0
		var previous: float = _roll_mix.get(kind, 0.0)
		var now := lerpf(previous, target, fade)
		_roll_mix[kind] = now
		_drive_loop(id, now if now > 0.004 else 0.0, _roll_pitch)
	_drive_loop("roll_wet", _roll_vol * _wet * 0.45, _roll_pitch)
	var player: Node3D = G.player
	if halted or _roll_vol < 0.05 or not JOINTS.has(_surface) or player == null or not is_instance_valid(player):
		_rear_left = -1.0
		return
	var speed: Variant = player.get("speed")
	if not speed is float or float(speed) < 1.0:
		return
	var moved := float(speed) * dt
	var level := linear_to_db(minf(_roll_vol, 1.0)) - (3.0 if _surface == "tile" else 8.0)
	_joint_left -= moved
	if _rear_left >= 0.0:
		_rear_left -= moved
		if _rear_left < 0.0:
			play("joint_click", level - 3.0, 0.94)
	if _joint_left <= 0.0:
		play("joint_click", level)
		_rear_left = WHEELBASE
		_joint_left += float(JOINTS[_surface])

## Doppler for the traffic engine loop and a swoosh when a car goes by.
func _update_traffic(dt: float) -> void:
	_pass_cool = maxf(0.0, _pass_cool - dt)
	_traffic_left -= dt
	if _traffic_left > 0.0:
		return
	var step := 0.1 - _traffic_left
	_traffic_left = 0.1
	var cam: Camera3D = G.camera
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		_doppler = 1.0
		return
	var ear := cam.global_position
	var moved := (ear - _listener) / step
	_listener_velocity = moved if moved.length() < 60.0 else Vector3.ZERO
	_listener = ear
	var nearest: Node3D = null
	var best := 45.0
	for node: Node in get_tree().get_nodes_in_group(&"vehicles"):
		var car := node as Node3D
		if car and car.global_position.distance_to(ear) < best:
			best = car.global_position.distance_to(ear)
			nearest = car
	if nearest == null:
		_doppler = 1.0
		_car_id = 0
		return
	var forward: Variant = nearest.get("forward")
	var speed: Variant = nearest.get("speed")
	var velocity: Vector3 = (forward as Vector3) * float(speed) if forward is Vector3 and speed is float else Vector3.ZERO
	var away := (nearest.global_position - ear).normalized()
	var opening := (velocity - _listener_velocity).dot(away) # > 0 means the gap grows
	_doppler = clampf(1.0 - opening / SPEED_OF_SOUND, 0.8, 1.25)
	var same := nearest.get_instance_id() == _car_id
	if same and _car_closing and opening >= 0.0 and _car_dist < 12.0 and (velocity - _listener_velocity).length() > 7.0 and _pass_cool <= 0.0:
		_pass_cool = 0.8
		play_at("car_pass", nearest.global_position, 0.0)
	_car_id = nearest.get_instance_id()
	_car_dist = best
	_car_closing = opening < 0.0

func _update_space(dt: float) -> void:
	var goal: Array = SPACES[_space]
	var moving := false
	for i in 5:
		var target: float = goal[i]
		if not is_equal_approx(_space_now[i], target):
			_space_now[i] = move_toward(_space_now[i], target, maxf(absf(target - _space_now[i]) * dt * 4.0, dt * 0.02))
			moving = true
	if moving:
		var sfx_bus := AudioServer.get_bus_index(&"Sfx")
		if sfx_bus >= 0 and AudioServer.get_bus_effect_count(sfx_bus) > 0:
			var reverb := AudioServer.get_bus_effect(sfx_bus, 0) as AudioEffectReverb
			reverb.room_size = _space_now[0]
			reverb.damping = _space_now[1]
			reverb.wet = _space_now[2]
			reverb.predelay_msec = _space_now[3]
			reverb.hipass = _space_now[4]
	var amb := AudioServer.get_bus_index(&"Ambient")
	if amb >= 0 and AudioServer.get_bus_effect_count(amb) > 0:
		AudioServer.set_bus_effect_enabled(amb, 0, _space == "warehouse")

## Music bus effects: 0 muffle (pause/overclock), 1 drum EQ, 2 intensity low-pass.
func _update_music_tone(dt: float) -> void:
	var next := move_toward(_intensity_now, _intensity, dt * 0.7)
	if next == _intensity_now:
		return
	_intensity_now = next
	var bus := AudioServer.get_bus_index(&"Music")
	if bus < 0 or AudioServer.get_bus_effect_count(bus) < 3:
		return
	var calm := 1.0 - _intensity_now
	var eq := AudioServer.get_bus_effect(bus, 1) as AudioEffectEQ
	for i in CALM_EQ.size():
		eq.set_band_gain_db(i, CALM_EQ[i] * calm)
	(AudioServer.get_bus_effect(bus, 2) as AudioEffectLowPassFilter).cutoff_hz = 20000.0 * pow(0.16, calm)
	AudioServer.set_bus_effect_enabled(bus, 1, calm > 0.02)
	AudioServer.set_bus_effect_enabled(bus, 2, calm > 0.02)

## Picks a pooled player: steals this id's oldest voice at its limit, else a free one, else the oldest.
func _claim(pool: Array, id: String) -> Node:
	var same: Array[Node] = []
	var free_player: Node = null
	var oldest: Node = null
	for node: Node in pool:
		if not bool(node.get("playing")):
			if free_player == null:
				free_player = node
			continue
		if node.get_meta(&"id", "") == id:
			same.append(node)
		if oldest == null or int(node.get_meta(&"serial", 0)) < int(oldest.get_meta(&"serial", 0)):
			oldest = node
	var chosen := free_player if free_player else oldest
	if same.size() >= int(POLYPHONY.get(id, DEFAULT_POLYPHONY)):
		chosen = same[0]
		for node in same:
			if int(node.get_meta(&"serial", 0)) < int(chosen.get_meta(&"serial", 0)):
				chosen = node
	_serial += 1
	chosen.set_meta(&"id", id)
	chosen.set_meta(&"serial", _serial)
	return chosen

func _looped(stream: AudioStream) -> AudioStream:
	var wav := stream as AudioStreamWAV
	if wav == null:
		return stream
	wav = wav.duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	return wav
