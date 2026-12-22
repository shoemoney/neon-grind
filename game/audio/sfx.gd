extends Node
## Autoload "Sfx": one-shots, loops, music and voice. Missing files are silent, unknown ids warn once.

const SFX_DIR := "res://assets/sfx/"
const MUSIC_DIR := "res://assets/music/"
const VO_DIR := "res://assets/vo/"
const BUS_LAYOUT := "res://audio/buses.tres"

const ONE_SHOTS: PackedStringArray = ["ollie", "land", "land_hard", "flip", "catch", "grind_start", "grind_end", "bail", "bash", "hit", "coin_shot", "coin_hit", "money", "combo_tick", "combo_bank", "combo_big", "special_ready", "overclock_on", "overclock_off", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "siren_blip", "gunshot", "laser", "explosion", "drone_down", "glass", "spray", "pickup", "push", "wallride", "heat_up", "boost", "horn", "joint_click", "whoosh", "punch_light", "punch_heavy", "punch_arm", "body_wall", "body_container", "ko", "shield_clang", "board_clang", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "couple_short", "gauntlet_slam", "crowd_gasp", "crowd_cheer", "crowd_whoa", "crowd_boo", "thunder", "car_pass", "sting_bank", "sting_ko", "sting_win", "land_wood", "land_metal", "grind_ledge_start", "powerslide", "turn_hit", "turn_rise", "comms_open", "comms_close", "grind_neon_start", "grunt", "combo_lost", "lock_on"]
const LOOPS: PackedStringArray = ["roll_asphalt", "grind", "wind", "boost_loop", "rain", "city", "siren", "drone_hum", "spray_loop", "engine", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet", "throne_loop", "beam", "roll_spin", "slide", "grind_ledge", "grind_neon", "comms_bed"]
## Loops with their own bus and speed of change: [up, down] in 1/s.
const ROLLING: PackedStringArray = ["roll_asphalt", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet", "roll_spin", "slide"]
const LOOP_RATE: Dictionary = {"roll_spin": [40.0, 3.0], "slide": [18.0, 9.0], "comms_bed": [40.0, 25.0], "grind": [22.0, 12.0], "grind_ledge": [22.0, 12.0], "grind_neon": [22.0, 12.0], "rain": [2.5, 2.5], "city": [2.5, 2.5]}
## Levels the callers do not know about, set against the music by the mix render.
const LOOP_TRIM_DB: Dictionary = {"roll_asphalt": 2.5, "roll_tile": 2.5, "roll_concrete": 2.5, "roll_wood": 1.0, "roll_metal": 0.0, "roll_wet": -7.0, "roll_spin": -9.0, "rain": 14.0, "city": 2.0, "throne_loop": -6.0, "siren": -1.0, "grind": 8.0, "grind_ledge": 7.0, "grind_neon": 6.0, "wind": -11.0, "drone_hum": 11.0, "engine": 5.0}
const AMBIENT: PackedStringArray = ["rain", "city", "siren"]
## Ids whose pitch must stay exact (musical cues).
const TUNED: PackedStringArray = ["money", "combo_bank", "combo_big", "special_ready", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "heat_up", "horn", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "sting_bank", "sting_ko", "sting_win"]
const POLYPHONY: Dictionary = {"ui_move": 2, "ui_ok": 2, "ui_back": 2, "combo_tick": 2, "money": 3, "coin_shot": 4, "coin_hit": 4, "gunshot": 6, "laser": 4, "explosion": 3, "glass": 3, "mission_start": 1, "mission_win": 1, "mission_fail": 1, "combo_bank": 1, "combo_big": 1, "horn": 2, "siren_blip": 1, "crowd_gasp": 2, "crowd_cheer": 2, "crowd_whoa": 2, "crowd_boo": 1, "thunder": 2, "car_pass": 2, "sting_bank": 1, "sting_ko": 1, "sting_win": 1, "rampage_1": 1, "rampage_2": 1, "rampage_3": 1, "rampage_4": 1}
const DEFAULT_POLYPHONY := 3
const POOL_2D := 24
const POOL_3D := 24
const PITCH_SPREAD := 0.04
const RETRIGGER_MS := 25
## Shortest honest gap for sounds that callers may ask for every few frames.
const GAP_MS: Dictionary = {"joint_click": 8, "push": 560, "car_pass": 3500, "horn": 1800, "thunder": 14000, "grunt": 420, "crowd_whoa": 5000, "crowd_boo": 5000, "crowd_gasp": 2500, "crowd_cheer": 3000, "combo_tick": 120, "land": 80, "bash": 90, "powerslide": 350}
## Voice lines push music, effects and ambience back.
const DUCK_DB := -10.0
const DUCK_SFX_DB := -3.0
const DUCK_CUES_DB := -8.0
const COMBAT_TRIM_DB := 1.0
const DUCK_COMBAT_DB := -5.0 ## on top of DUCK_SFX_DB
## Who talks through what: a radio, or out loud in the street. Anyone else (ShoeMoney) is close to the camera.
const ON_COMMS: PackedStringArray = ["DELLA", "NOVA"]
const IN_WORLD: PackedStringArray = ["RAZORBACK", "VOSS"]
const LINES := "res://story/lines.json"
## Shouts that only had a subtitle: the text the gang puts on screen -> its recording.
const BARKS: Dictionary = {"There he is! Box him in!": "bark_1", "Baldy's in the yard! Cut him off!": "bark_2", "Get that board!": "bark_3", "Left side! Don't let him roll!": "bark_4"}
## The same for advice on the radio, once the game puts Della's name on it.
const RADIO_TIPS: Dictionary = {"Three couplings feed the shield. Grind them. Red lane: get out of it.": "boss_1", "Leave the circle. Jump the shockwave. Turn out of the charge, then hit him.": "boss_2", "Red beam: jump. Gold beam: duck. Overclock and bash to finish.": "boss_3", "Shield's gone. Ramp into the throne and bash it.": "boss_4"}
## The same advice while the game still shows it under the Baron: he reads it out on his loudspeakers, mocking.
const TAUNTS: Dictionary = {"boss_1": "voss_1", "boss_2": "voss_2", "boss_3": "voss_3", "boss_4": "voss_4"}
const EARSHOT := 45.0
const COMMS_LEAD := 0.13 ## the click of the radio comes first
## The music layers add up to about -14 LUFS and the voice sits around -17.
## Heard in play, not on the file meter: skating runs on fewer layers than a chase, so it needs the lift.
const MUSIC_LEVEL_DB: Dictionary = {"menu": 0.0, "cruise": 1.0, "skate": 2.5, "street": 1.0, "chase": -2.0, "boss": 2.0}
const MUFFLE_HZ := 800.0
const OVERCLOCK_HZ := 5000.0
const CHASE_BOARD_DB := 3.0 ## the board stays in front of the loud tracks
const VOICE_TRIM_DB := -1.0
## Hits that side-chain the music for a moment.
const BIG_HITS: Dictionary = {"land_hard": -1.5, "bail": -3.0, "explosion": -2.0, "punch_heavy": -1.0, "punch_arm": -1.0, "body_wall": -1.5, "body_container": -2.0, "ko": -5.0, "gauntlet_slam": -3.0, "rampage_4": -2.0}
const HIT_RECOVERY_DB := 20.0 ## per second
## The board in front, the city behind it. Without this listeners took a skate session for a gunfight:
## thunder, horns and crowds over the pops and landings (see scratch report r1_audio).
const EVENT_TRIM_DB: Dictionary = {"ollie": 3.0, "land": 3.0, "land_wood": 3.0, "land_metal": 3.0, "land_hard": 1.0, "catch": 2.0, "flip": 2.0, "push": 2.0, "powerslide": 2.0, "wallride": 2.0, "explosion": 9.0, "shield_clang": 8.0, "laser": 10.0, "bail": 4.0, "hit": 2.0, "siren_blip": 2.0, "grind_start": 4.0, "grind_ledge_start": 2.0, "grind_neon_start": 2.0, "grind_end": 2.0, "thunder": -12.0, "horn": -6.0, "car_pass": 0.0, "crowd_whoa": -7.0, "crowd_boo": -8.0, "crowd_gasp": -5.0, "crowd_cheer": -4.0, "bash": 3.0, "punch_heavy": 2.0, "punch_arm": 2.0, "punch_light": 1.0, "ko": 2.0, "grunt": 1.0, "combo_bank": 5.0, "combo_big": 4.0, "money": 2.0, "combo_lost": 3.0}
## Blows that knock a sound out of whoever takes them.
const HURTS: Dictionary = {"punch_light": 0.35, "punch_heavy": 0.7, "punch_arm": 0.7, "body_wall": 0.8, "body_container": 0.8, "ko": 1.0}
## Extra pitch and level spread so fights never machine-gun.
const COMBAT: PackedStringArray = ["hit", "bash", "punch_light", "punch_heavy", "punch_arm", "body_wall", "body_container", "ko", "shield_clang", "board_clang", "whoosh"]
## Surface kind -> loop that carries it. set_loop("roll_asphalt") is spread over these.
const SURFACES: Dictionary = {"asphalt": "roll_asphalt", "tile": "roll_tile", "concrete": "roll_concrete", "wood": "roll_wood", "metal": "roll_metal"}
const WETNESS: Dictionary = {"asphalt": 0.55, "tile": 0.45, "concrete": 0.3, "wood": 0.12, "metal": 0.25}
## player.surface_kind -> loop family, where it says more than the position does.
const SKATER_SURFACES: Dictionary = {"asphalt": "asphalt", "grit": "asphalt", "wood": "wood", "metal": "metal"}
const NEON: PackedStringArray = ["neon", "wire"]
const LEDGES: PackedStringArray = ["ledge", "curb"] ## Rail.kind made of stone
## Reward and warning sounds: quiet, never stacked, and out of the way of the music's lead.
const CUES: PackedStringArray = ["money", "combo_bank", "combo_big", "special_ready", "coin_hit", "pickup", "heat_up", "siren_blip", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "sting_bank", "sting_ko", "sting_win", "overclock_off", "combo_lost"]
const WEAPONS: PackedStringArray = ["lock_on", "gunshot", "laser", "explosion", "coin_shot", "glass", "drone_down", "shield_clang", "couple_short", "boost"]
## How much room a sound takes; once several have just played, the next ones step back.
const WEIGHT: Dictionary = {"explosion": 1.0, "gunshot": 0.45, "laser": 0.4, "coin_shot": 0.3, "coin_hit": 0.3, "glass": 0.5, "drone_down": 0.6, "shield_clang": 0.4, "money": 0.4, "combo_bank": 0.5, "combo_big": 0.6, "special_ready": 0.5, "heat_up": 0.5, "siren_blip": 0.4, "pickup": 0.3, "horn": 0.4, "punch_light": 0.25, "punch_heavy": 0.4, "punch_arm": 0.4, "board_clang": 0.35, "bash": 0.35, "hit": 0.25, "couple_short": 0.5, "body_wall": 0.5, "body_container": 0.6, "gauntlet_slam": 0.6, "whoosh": 0.1}
const CROWD_DECAY := 1.6 ## per second
const CROWD_STEP_DB := 4.0
const CROWD_MAX_DB := 10.0
## Tracks whose lead sits at 1 to 3 kHz; weapons and cues are dipped there while they play.
const BOARD: PackedStringArray = ["ollie", "land", "land_wood", "land_metal", "catch", "flip", "push", "wallride", "grind_start", "grind_ledge_start", "grind_neon_start", "grind_end"]
const LEAD_TRACKS: PackedStringArray = ["boss", "chase", "street"]
## Joining one of these from other music is a lift (hit on the downbeat); any other change is a slow release.
const ENERGY: Dictionary = {"menu": 0, "cruise": 1, "skate": 2, "street": 2, "chase": 3, "boss": 4}
const CALM_LIFT_DB := 4.0
const LAYERS: PackedStringArray = ["bed", "bass", "drums"]
const JOINTS: Dictionary = {"tile": 3.0, "concrete": 4.8, "asphalt": 6.5, "wood": 2.4, "metal": 2.0} ## metres between slab joints, cracks and panel seams
const UNEVEN: PackedStringArray = ["asphalt", "concrete"] ## cracks come at any distance
const WHEELBASE := 0.36
## Reverb on the Sfx bus per space: room, damping, wet, predelay ms, high-pass.
const SPACES: Dictionary = {
	"open": [0.2, 0.7, 0.04, 20.0, 0.25],
	"plaza": [0.45, 0.55, 0.09, 75.0, 0.3],
	"alley": [0.42, 0.3, 0.19, 28.0, 0.2],
	"drain": [0.86, 0.22, 0.28, 48.0, 0.1],
	"warehouse": [0.7, 0.35, 0.34, 32.0, 0.15],
}
const BEATS := preload("res://audio/beats.gd")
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
var _track := "" ## what was asked for
var _live := "" ## what is sounding; differs while a change waits for the bar line
var _change_in := -1.0 ## seconds until the waiting change
var _fade_in: PackedFloat32Array = [1.2, 1.2]
var _layer_db: PackedFloat32Array = [0.0, 0.0, 0.0]
var _drums_on := true
var _rise_due := false
var _change_total := 1.0
var _last_bar := -1
var _load := 0.0 ## how crowded the last moments were, see WEIGHT
var _last_cue := -1000
var _spin := 0.0
var _slide_cool := 0.0
var _grind_vol := 0.0
var _grind_pitch := 1.0
var _wander := 0.0
var _voice: AudioStreamPlayer
var _voice_3d: AudioStreamPlayer3D
var _voice_3d_b: AudioStreamPlayer3D
var _speakers: Dictionary = {} ## line id -> speaker
var _comms_in := -1.0
var _on_comms := false
var _voice_left := 0.0
var _shout_left := 0.0
var _duck := 0.0
var _muffle_requested := false
var _overclocked := false
var _last_usec := 0
var _clock := 0.0 ## seconds of sound
var _filming := OS.has_feature("movie")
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
var _board_db := 0.0
var _taunting := false ## long speeches on the loudspeakers leave the track running
var _speed_was := 0.0
var _crash_cool := 0.0
var _grounded_for := 0.0
var _hp_was := 100.0
var _hurt_cool := 0.0
var _travel := 1.0 ## share of its speed the board really covers: 0 when it leans on a shield or a wall
var _last_pos := Vector3.INF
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
	_voice.bus = &"VoiceNear"
	add_child(_voice)
	_voice_3d = AudioStreamPlayer3D.new()
	_voice_3d.bus = &"VoiceWorld"
	_voice_3d.unit_size = 22.0
	_voice_3d.max_distance = 140.0
	_voice_3d.attenuation_filter_cutoff_hz = 7000.0
	add_child(_voice_3d)
	_voice_3d_b = AudioStreamPlayer3D.new()
	_voice_3d_b.bus = &"VoiceWorld"
	_voice_3d_b.unit_size = 22.0
	_voice_3d_b.max_distance = 140.0
	_voice_3d_b.attenuation_filter_cutoff_hz = 7000.0
	add_child(_voice_3d_b)
	if FileAccess.file_exists(LINES):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(LINES))
		if parsed is Array:
			for line: Variant in parsed:
				if line is Dictionary:
					_speakers[str((line as Dictionary).get("id", ""))] = str((line as Dictionary).get("speaker", ""))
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
	G.combo_lost.connect(func() -> void: play("combo_lost"))
	G.subtitle.connect(func(speaker: String, text: String, _seconds: float) -> void:
		if G.state == "title":
			return
		if BARKS.has(text):
			var from := _mouth_of(speaker)
			say(BARKS[text], from if from.is_finite() else _in_front())
		elif speaker == "DELLA" and RADIO_TIPS.has(text):
			say(RADIO_TIPS[text])
		elif RADIO_TIPS.has(text) and speaker.contains("VOSS"):
			say(TAUNTS[RADIO_TIPS[text]]))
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
	_voice_3d.stop()
	_voice_3d_b.stop()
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
	if G.state == "title" and id == "heat_up": # the mission sets its heat behind the loading screen
		return
	id = _on_surface(id)
	var stream := _pick(id)
	if stream == null:
		return
	var p: AudioStreamPlayer = _claim(_pool, id) as AudioStreamPlayer
	p.stream = stream
	p.bus = _bus_for(id)
	p.volume_db = volume_db + _spread_db(id) + float(EVENT_TRIM_DB.get(id, 0.0)) + _make_room(id)
	p.pitch_scale = _jitter(id, pitch)
	p.play()
	if id == "bail": # the body lands, then the board rattles off
		play("body_wall", volume_db + 1.0)
		play("board_clang", volume_db - 2.0, 0.9)

func play_at(id: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if G.state == "title": # the city already lives behind the loading screen
		return
	var stream := _pick(id)
	if stream == null:
		return
	var p: AudioStreamPlayer3D = _claim(_pool_3d, id) as AudioStreamPlayer3D
	p.stream = stream
	var blocked := is_occluded(pos)
	p.bus = &"SfxOccluded" if blocked else _bus_for(id)
	p.volume_db = volume_db + _spread_db(id) + float(EVENT_TRIM_DB.get(id, 0.0)) + _make_room(id) - (4.0 if blocked else 0.0)
	p.pitch_scale = _jitter(id, pitch)
	p.position = pos
	p.play()
	if id == "hit" and volume_db >= 2.5: # a car, not a coin: bodywork and a body
		play_at("body_container", pos, 3.0)
	if HURTS.has(id) and randf() < float(HURTS[id]) and not _on_player(pos):
		play_at("grunt", pos + Vector3.UP, volume_db * 0.5, randf_range(0.9, 1.1))

func _on_player(pos: Vector3) -> bool:
	var player: Node3D = G.player
	return player != null and is_instance_valid(player) and player.is_inside_tree() and player.global_position.distance_to(pos) < 1.0

func set_loop(id: String, volume_linear: float, pitch := 1.0) -> void:
	if id == "roll_asphalt":
		# Callers only know "rolling"; _update_roll picks what the wheels are on.
		_roll_vol = clampf(volume_linear, 0.0, 2.0)
		_roll_pitch = pitch
		return
	if id == "grind":
		_grind_vol = clampf(volume_linear, 0.0, 2.0)
		_grind_pitch = pitch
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
		p.bus = &"Ambient" if AMBIENT.has(id) else _loop_bus(id)
		p.volume_db = -80.0
		add_child(p)
		entry = {"player": p, "vol": 0.0, "pitch": pitch, "target": 0.0, "target_pitch": pitch}
		_loops[id] = entry
	entry["target"] = clampf(volume_linear, 0.0, 2.0)
	entry["target_pitch"] = clampf(pitch, 0.1, 4.0)

## Changes track in time: the new one enters on the next half bar of the old (a whole bar for the boss), at a downbeat of its own.
func music(track: String) -> void:
	if track == _track:
		return
	_track = track
	var known := BEATS.CUES.has(track)
	if not _live.is_empty() and known and _music[_music_cur].playing:
		var beats := _beats_elapsed() - _downbeat(_live)
		var span := 4.0 if track == "boss" else 2.0 # a boss gets a whole bar of warning
		var wait := (span - fposmod(beats, span)) * 60.0 / _tempo(_live)
		_change_in = wait if wait > 0.55 else wait + span * 60.0 / _tempo(_live) # room to breathe in first
		_change_total = _change_in
		_music[_music_cur].bus = &"MusicOut" # the old track opens into a big room
		_rise_due = int(ENERGY.get(track, 0)) > int(ENERGY.get(_live, 0))
	else:
		_change_in = -1.0
		_switch_track(track)

func _switch_track(track: String) -> void:
	var before := _live
	_live = track
	var up: bool = int(ENERGY.get(track, 0)) > int(ENERGY.get(before, 0))
	var from_music := not before.is_empty() and _music[_music_cur].playing
	_music_cur = 1 - _music_cur
	var p := _music[_music_cur]
	p.stop()
	p.stream = _layered(track)
	_music_gain[_music_cur] = 0.0
	_fade_in[_music_cur] = 0.06 if from_music and up else (2.2 if from_music else 0.5)
	_fade_in[1 - _music_cur] = 1.1 if up else 4.0
	_music[_music_cur].bus = &"Music"
	_last_bar = -1
	if p.stream == null:
		_live = ""
		return
	var cue: Vector3 = BEATS.CUES[track]
	p.volume_db = -80.0
	_drums_on = _intensity > 0.45
	_layer_db = [0.0, 0.0, 0.0]
	_set_layers(1.0)
	p.play(cue.z if from_music else maxf(cue.x - 0.05, 0.0))
	if from_music and up:
		play("turn_hit", 0.0)

## Bed, bass and drums as one stream, so they cannot drift.
func _layered(track: String) -> AudioStreamSynchronized:
	if track.is_empty() or not BEATS.CUES.has(track):
		return null
	var out := AudioStreamSynchronized.new()
	out.stream_count = LAYERS.size()
	for i in LAYERS.size():
		var path := "%s%s_%s.ogg" % [MUSIC_DIR, track, LAYERS[i]]
		if not ResourceLoader.exists(path):
			return null
		var ogg := load(path) as AudioStreamOggVorbis
		ogg.loop = true
		ogg.loop_offset = (BEATS.CUES[track] as Vector3).y
		out.set_sync_stream(i, ogg)
	return out

func _tempo(track: String) -> float:
	return (BEATS.TRACKS[track] as Vector2).x

## The first downbeat, in beats after the first beat.
func _downbeat(track: String) -> float:
	return ((BEATS.CUES[track] as Vector3).x - (BEATS.TRACKS[track] as Vector2).y) * _tempo(track) / 60.0

## Plays a voice line and returns its length in seconds, 0 when the file is missing.
## Give pos for someone who is shouting from a place; radio speakers ignore it.
func say(line_id: String, pos := Vector3.INF) -> float:
	var path := VO_DIR + line_id + ".mp3"
	if line_id.is_empty() or not ResourceLoader.exists(path):
		return 0.0
	var stream := load(path) as AudioStream
	if stream == null:
		return 0.0
	var speaker: String = "DELLA" if RADIO_TIPS.values().has(line_id) else str(_speakers.get(line_id, ""))
	var on_speakers := TAUNTS.values().has(line_id)
	if on_speakers:
		speaker = "VOSS"
	var length := stream.get_length()
	if not on_speakers and not pos.is_finite() and IN_WORLD.has(speaker):
		pos = _mouth_of(speaker)
	if pos.is_finite() and not ON_COMMS.has(speaker):
		# A shout from the street does not cut off the radio.
		var mouth := _voice_3d if not _voice_3d.playing else _voice_3d_b # two of them may shout over each other, never cut each other off
		mouth.stream = stream
		mouth.position = pos
		mouth.play()
		_shout_left = length
		return length
	_voice.stop()
	_on_comms = ON_COMMS.has(speaker) or speaker == "VOSS" # out of earshot he is on the loudspeakers
	_comms_in = -1.0
	_voice_left = length
	_taunting = on_speakers
	_voice.stream = stream
	if _on_comms:
		_voice.bus = &"VoiceComms"
		_comms_in = COMMS_LEAD
		_voice_left += COMMS_LEAD
		play("comms_open", 4.0)
	else:
		_voice.bus = &"VoiceWorld" if IN_WORLD.has(speaker) else &"VoiceNear"
		_voice.play()
	return _voice_left

## Where the nearest of a speaker's people stands, INF when nobody is in earshot.
func _mouth_of(speaker: String) -> Vector3:
	var cam: Camera3D = G.camera
	var best := Vector3.INF
	if cam == null or not is_instance_valid(cam) or not cam.is_inside_tree():
		return best
	var near := EARSHOT
	for node: Node in get_tree().get_nodes_in_group(&"npcs"):
		var body := node as Node3D
		if body == null or body.get("alive") == false:
			continue
		var kind := str(body.get("kind"))
		if (kind == "boss") != (speaker == "VOSS") or kind.begins_with("ped") or kind == "enforcer" or kind == "drone":
			continue
		var gap := body.global_position.distance_to(cam.global_position)
		if gap < near:
			near = gap
			best = body.global_position + Vector3.UP * 1.6
	return best

func _in_front() -> Vector3:
	var cam: Camera3D = G.camera
	return cam.global_position - cam.global_basis.z * 8.0 if cam != null and is_instance_valid(cam) and cam.is_inside_tree() else Vector3.INF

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
	if pos.y < 5.0 and ((pos.x > 95.0 and pos.x < 126.0 and pos.z > 136.0 and pos.z < 156.0) or (absf(pos.x) < 20.0 and pos.z > 140.0 and pos.z < 158.0)):
		return "warehouse"
	if pos.y < 5.0 and absf(pos.x) < 10.0 and pos.z < -74.0 and pos.z > -158.0:
		return "alley"
	if absf(pos.x) < 48.0 and absf(pos.z) < 48.0:
		return "plaza"
	return "open"

## Music energy: 0 is the bed alone, bass joins first, drums on a bar line above 0.55 (out below 0.42), 1 is the full mix.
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
	return _tempo(_live) if BEATS.TRACKS.has(_live) else 0.0

## Position inside the current beat, 0 on the beat rising to 1.
func beat_phase() -> float:
	return fposmod(_beats_elapsed(), 1.0)

## Beats since the first one in the track; restarts when the track loops.
func beat_index() -> int:
	return int(floorf(_beats_elapsed()))

func _beats_elapsed() -> float:
	var m := _music[_music_cur]
	if not m.playing or not BEATS.TRACKS.has(_live):
		return 0.0
	var grid: Vector2 = BEATS.TRACKS[_live]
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

func _now_ms() -> int:
	return int(_clock * 1000.0)

func _process(_delta: float) -> void:
	# Real time, so hit-stop and slow motion do not stall fades.
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last_usec) / 1000000.0, 0.1)
	if _filming: # a movie is written slower or faster than it plays, so only game time matches its sound
		dt = 1.0 / 60.0 # tools/film.sh writes 60 frames a second
	_clock += dt
	_last_usec = now
	var halted: bool = G.state == "pause" or G.state == "shop"
	_sense(dt)
	_load = maxf(0.0, _load - dt * CROWD_DECAY * maxf(_load, 0.35))
	_update_roll(dt, halted)
	_update_hurt(dt)
	_update_grind(dt)
	_update_traffic(dt)
	_update_space(dt)
	_update_music(dt)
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
		var rate: Array = LOOP_RATE.get(id, [20.0, 6.5] if ROLLING.has(id) else [14.0, 14.0])
		var vol: float = lerpf(e["vol"], target, 1.0 - exp(-dt * float(rate[0] if target > float(e["vol"]) else rate[1])))
		var pitch: float = lerpf(e["pitch"], e["target_pitch"], 1.0 - exp(-dt * 14.0))
		e["vol"] = vol
		e["pitch"] = pitch
		var p: AudioStreamPlayer = e["player"]
		if vol < SILENCE and target <= 0.0:
			if p.playing:
				p.stop()
			continue
		p.volume_db = linear_to_db(maxf(vol, SILENCE)) + float(LOOP_TRIM_DB.get(id, 0.0))
		p.pitch_scale = pitch * (_doppler if id == "engine" else 1.0)
		if not p.playing and target > 0.0:
			p.play(randf() * p.stream.get_length())
	if _comms_in >= 0.0:
		_comms_in -= dt
		if _comms_in < 0.0:
			_voice.play()
	if _voice_left > 0.0:
		_voice_left -= dt
		if _voice_left <= 0.0:
			_voice_left = 0.0
			if _on_comms:
				play("comms_close", 3.0)
	_drive_loop("comms_bed", 0.9 if _on_comms and _voice_left > 0.0 else 0.0, 1.0)
	_shout_left = maxf(0.0, _shout_left - dt)
	_duck = move_toward(_duck, DUCK_DB * (0.6 if _taunting else 1.0) if _voice_left > 0.0 else (DUCK_DB * 0.6 if _shout_left > 0.0 else 0.0), dt * 45.0)
	_hit_duck = move_toward(_hit_duck, 0.0, dt * HIT_RECOVERY_DB)
	for i in 2:
		var m := _music[i]
		var goal := 1.0 if i == _music_cur else 0.0
		_music_gain[i] = move_toward(_music_gain[i], goal, dt / _fade_in[i])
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
	_set_bus(&"Music", mus, float(MUSIC_LEVEL_DB.get(_live, 0.0)) + _duck + _hit_duck)
	_set_bus(&"Sfx", sfx, DUCK_SFX_DB * under)
	_set_bus(&"Ambient", sfx, 0.6 * DUCK_SFX_DB * under - (6.0 if _space == "warehouse" else 0.0))
	_set_bus(&"Ui", sfx, 0.0)
	_board_db = move_toward(_board_db, CHASE_BOARD_DB if int(ENERGY.get(_live, 0)) >= 3 else 0.0, 0.1)
	_set_bus(&"Roll", 1.0, _board_db)
	_set_bus(&"Cues", 1.0, DUCK_CUES_DB * under)
	_set_bus(&"Combat", 1.0, DUCK_COMBAT_DB * under + COMBAT_TRIM_DB)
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
	var paused: bool = G.state == "pause" or G.state == "shop"
	AudioServer.set_bus_effect_enabled(bus, 0, _muffle_requested or _overclocked or paused)
	# Overclock only takes the shine off: muffled like a pause, the track shrank to a rumble in the best seconds of a fight.
	(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = OVERCLOCK_HZ if _overclocked and not paused else MUFFLE_HZ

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
	var now := _now_ms()
	if now - int(_last_ms.get(id, -1000000)) < int(GAP_MS.get(id, RETRIGGER_MS)):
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
		var felt: Variant = player.get("surface_kind")
		if felt is String and SKATER_SURFACES.has(felt):
			_surface = SKATER_SURFACES[felt]
		_wet = WETNESS[_surface]
		if pos.y < -4.3 and absf(pos.x + 125.0) < 3.0: # water down the middle of The Cut
			_wet = 1.3
		elif _space == "warehouse":
			_wet = 0.0
	if _space_set == "auto":
		_space = space_at(pos)

## Every real loss of health is heard, whoever dealt it: a laser, a bolt and a shockwave used to land in silence.
func _update_hurt(dt: float) -> void:
	_hurt_cool = maxf(0.0, _hurt_cool - dt)
	var lost := _hp_was - G.hp
	_hp_was = G.hp
	if lost >= 8.0 and _hurt_cool <= 0.0 and G.state == "play":
		_hurt_cool = 0.4
		play("punch_heavy", 3.0, 0.75)
		play("body_wall", 0.0)

func _update_roll(dt: float, halted: bool) -> void:
	var player: Node3D = G.player
	if player != null and not is_instance_valid(player):
		player = null
	var speed_now: Variant = player.get("speed") if player else null
	var speed := float(speed_now) if speed_now is float else 8.0 * _roll_vol
	var here := player.global_position if player and player.is_inside_tree() else Vector3.INF
	var covered := 1.0
	if speed > 2.0 and here.is_finite() and _last_pos.is_finite() and dt > 0.0:
		covered = clampf(here.distance_to(_last_pos) / dt / speed * 1.4, 0.15, 1.0)
	_last_pos = here
	# Stopped dead by something solid: deck and trucks take it.
	_crash_cool = maxf(0.0, _crash_cool - dt)
	_grounded_for = _grounded_for + dt if _roll_vol > 0.05 else 0.0
	if _speed_was - speed > 3.5 and _grounded_for > 0.2 and _crash_cool <= 0.0 and not halted:
		_crash_cool = 1.0
		play("board_clang", 4.0)
		play("body_container", 0.0)
	_speed_was = maxf(speed, _speed_was - dt * 60.0) if speed < _speed_was else speed
	_travel = lerpf(_travel, covered, 1.0 - exp(-dt * 7.0))
	speed *= _travel
	# Off the ground the wheels keep spinning on their bearings, so a jump thins the sound out instead of cutting it.
	if _roll_vol > 0.05:
		_spin = minf(_roll_vol, 1.0)
	else:
		_spin = move_toward(_spin, 0.0, dt * 0.55)
	_drive_loop("roll_spin", _spin * 0.42 if _roll_vol <= 0.05 and _spin > 0.02 else 0.0, _roll_pitch * (0.7 + 0.45 * _spin))
	_wander += dt
	var drift := 1.0 + 0.025 * sin(_wander * 0.83) + 0.018 * sin(_wander * 2.17)
	var room := db_to_linear(-4.0 * clampf(_load / 1.5, 0.0, 1.0)) # blows push the wheels back
	for kind: String in SURFACES:
		var id: String = SURFACES[kind]
		var on := kind == _surface
		var now := move_toward(float(_roll_mix.get(kind, 0.0)), 1.0 if on else 0.0, dt * 7.0)
		_roll_mix[kind] = now
		_drive_loop(id, _roll_vol * _travel * room * sqrt(now) if _roll_vol > 0.0 and now > 0.0 else 0.0, _roll_pitch * drift)
	# Water off the wheels grows with speed and with the rain.
	var fast := clampf(speed / 13.0, 0.0, 1.0)
	_drive_loop("roll_wet", _roll_vol * _travel * _wet * (0.35 + 1.25 * fast), 0.85 + 0.3 * fast)
	var bus := AudioServer.get_bus_index(&"Roll")
	if bus >= 0 and AudioServer.get_bus_effect_count(bus) > 0:
		(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = lerpf(2600.0, 15000.0, fast)
	# Board turned across the line of travel: the wheels drag.
	var turned: Variant = player.get("slide_angle") if player else null
	var drag := clampf((absf(float(turned)) - 0.3) * 1.6, 0.0, 1.0) * clampf(speed / 7.0, 0.0, 1.0) if turned is float and _roll_vol > 0.05 else 0.0
	_slide_cool = maxf(0.0, _slide_cool - dt)
	if drag > 0.15 and _slide_cool <= 0.0 and not halted:
		play("powerslide", linear_to_db(maxf(drag, 0.3)))
	if drag > 0.15:
		_slide_cool = 0.5
	_drive_loop("slide", drag * 0.9, 0.85 + 0.3 * fast)
	if halted or _roll_vol < 0.05 or not JOINTS.has(_surface) or player == null:
		_rear_left = -1.0
		return
	if speed < 1.0:
		return
	var moved := speed * dt
	var level := linear_to_db(minf(_roll_vol, 1.0)) - (11.0 + 6.0 * fast)
	_joint_left -= moved
	if _rear_left >= 0.0:
		_rear_left -= moved
		if _rear_left < 0.0:
			play("joint_click", level - 3.0, 0.94)
	if _joint_left <= 0.0:
		play("joint_click", level + (randf_range(-7.0, 0.0) if UNEVEN.has(_surface) else 0.0))
		_rear_left = WHEELBASE
		_joint_left = float(JOINTS[_surface]) * (randf_range(0.3, 1.7) if UNEVEN.has(_surface) else 1.0)

## The skater asks for one "grind": steel, stone or neon by the rail under the trucks, and wheels when it is a wall.
func _update_grind(_dt: float) -> void:
	var player: Node3D = G.player if G.player != null and is_instance_valid(G.player) else null
	var on_wall: bool = player != null and _grind_vol > 0.0 and str(player.get("state")) == "4"
	var speed: Variant = player.get("speed") if player else null
	var fast := clampf(float(speed) / 14.0, 0.0, 1.0) if speed is float else 0.6
	var kind := "" if on_wall else _rail_loop()
	# A slow grind growls and mutters, a fast one opens up; pressure on the trucks never holds still.
	var bite := 0.88 + 0.12 * sin(_wander * 5.3) * sin(_wander * 1.9)
	for id: String in ["grind", "grind_ledge", "grind_neon"]:
		_drive_loop(id, _grind_vol * bite * (0.55 + 0.45 * fast) if id == kind else 0.0, (0.72 + 0.5 * fast) * (1.0 + 0.04 * sin(_wander * 3.1)))
	var bus := AudioServer.get_bus_index(&"Grind")
	if bus >= 0 and AudioServer.get_bus_effect_count(bus) > 0:
		(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = lerpf(1300.0, 6500.0, fast * fast)
	if on_wall:
		_drive_loop("roll_concrete", _grind_vol * 0.8, _grind_pitch)

func _rail_loop() -> String:
	if G.player == null or not is_instance_valid(G.player):
		return "grind"
	var rail: Variant = G.player.get("rail")
	if not rail is Rail:
		return "grind"
	var made := (rail as Rail).kind
	return "grind_ledge" if LEDGES.has(made) else ("grind_neon" if NEON.has(made) else "grind")

## Landings and grinds pick the take that fits what is underfoot.
func _on_surface(id: String) -> String:
	if id == "land" and (_surface == "wood" or _surface == "metal"):
		return "land_" + _surface
	return _rail_loop() + "_start" if id == "grind_start" else id

func _loop_bus(id: String) -> StringName:
	if id.begins_with("grind"):
		return &"Grind"
	if id == "comms_bed":
		return &"Voice"
	return &"Roll" if ROLLING.has(id) else &"Sfx"

func _bus_for(id: String) -> StringName:
	if CUES.has(id):
		return &"Cues"
	if id.begins_with("comms_"):
		return &"Voice"
	if id.begins_with("turn_"):
		return &"Music"
	if WEAPONS.has(id) or COMBAT.has(id) or id == "gauntlet_slam":
		return &"Combat"
	return &"Ui" if id.begins_with("ui_") or id == "combo_tick" else &"Sfx"

## Level cut for a sound that arrives in a busy moment. Skating and UI are never cut.
func _make_room(id: String) -> float:
	if BOARD.has(id):
		return _board_db
	if not WEIGHT.has(id):
		return 0.0
	var cut := minf(_load * CROWD_STEP_DB, CROWD_MAX_DB)
	_load = minf(_load + float(WEIGHT[id]), 3.0)
	if CUES.has(id):
		var now := _now_ms()
		if now - _last_cue < 260:
			cut += 5.0
		_last_cue = now
		if _voice_left > 0.0:
			cut += 2.0
	return -cut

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

## Waiting track changes, and the layers of the live track following the intensity.
func _update_music(dt: float) -> void:
	if _change_in >= 0.0:
		_change_in -= dt
		if _rise_due and _change_in < 1.3 and _change_in > 0.0:
			_rise_due = false
			var p := _claim(_pool, "turn_rise") as AudioStreamPlayer
			p.stream = resolve("turn_rise")
			p.bus = &"Music"
			p.volume_db = -2.0
			p.pitch_scale = 1.0
			p.play(maxf(0.0, p.stream.get_length() - _change_in))
		if _change_in < 0.0:
			_switch_track(_track)
	_intensity_now = move_toward(_intensity_now, _intensity, dt * 0.5)
	if _live.is_empty() or not _music[_music_cur].playing:
		return
	var bar := floori((_beats_elapsed() - _downbeat(_live)) / 4.0)
	if bar != _last_bar:
		_last_bar = bar
		if _intensity > 0.55:
			_drums_on = true
	if _intensity_now < 0.42:
		_drums_on = false
	_set_layers(dt)

func _set_layers(dt: float) -> void:
	var stream := _music[_music_cur].stream as AudioStreamSynchronized
	if stream == null:
		return
	var bass := linear_to_db(maxf(smoothstep(0.1, 0.4, _intensity_now), SILENCE))
	var drums := lerpf(-5.0, 0.0, smoothstep(0.5, 0.9, _intensity_now)) if _drums_on else -60.0
	if _change_in >= 0.0: # breathe out: drums stop, then the bass, and the last chord hangs
		var left := _change_in / maxf(_change_total, 0.1)
		drums = -60.0 if left < 0.75 else drums
		bass = -30.0 if left < 0.35 else bass
	_layer_db[1] = move_toward(_layer_db[1], bass, dt * 60.0)
	# In on the bar at once, out over a second or two.
	_layer_db[2] = drums if drums > _layer_db[2] + 20.0 else move_toward(_layer_db[2], drums, dt * (40.0 if drums > -20.0 else (160.0 if _change_in >= 0.0 else 22.0)))
	_layer_db[0] = move_toward(_layer_db[0], 0.0 if _drums_on else CALM_LIFT_DB, dt * 4.0) # the bed comes forward when it is alone
	for i in LAYERS.size():
		stream.set_sync_stream_volume(i, _layer_db[i])
	var carve := LEAD_TRACKS.has(_live)
	for spec: Array in [[&"Cues", 0], [&"Combat", 1]]:
		var bus := AudioServer.get_bus_index(spec[0])
		if bus >= 0 and AudioServer.is_bus_effect_enabled(bus, spec[1]) != carve:
			AudioServer.set_bus_effect_enabled(bus, spec[1], carve)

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
