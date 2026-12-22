extends Node
## Autoload "Sfx": one-shots, loops, music and voice. Missing files are silent, unknown ids warn once.

const SFX_DIR := "res://assets/sfx/"
const MUSIC_DIR := "res://assets/music/"
const VO_DIR := "res://assets/vo/"
const BUS_LAYOUT := "res://audio/buses.tres"

const ONE_SHOTS: PackedStringArray = ["ollie", "land", "land_hard", "flip", "catch", "grind_start", "grind_end", "bail", "bash", "hit", "coin_shot", "coin_hit", "money", "combo_tick", "combo_bank", "combo_big", "special_ready", "overclock_on", "overclock_off", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "siren_blip", "gunshot", "laser", "explosion", "drone_down", "glass", "spray", "pickup", "push", "wallride", "heat_up", "boost", "horn"]
const LOOPS: PackedStringArray = ["roll_asphalt", "grind", "wind", "boost_loop", "rain", "city", "siren", "drone_hum", "spray_loop", "engine"]
const AMBIENT: PackedStringArray = ["rain", "city", "siren"]
## Ids whose pitch must stay exact (musical cues).
const TUNED: PackedStringArray = ["money", "combo_bank", "combo_big", "special_ready", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "heat_up", "horn"]
const POLYPHONY: Dictionary = {"ui_move": 2, "ui_ok": 2, "ui_back": 2, "combo_tick": 2, "money": 3, "coin_shot": 4, "coin_hit": 4, "gunshot": 6, "laser": 4, "explosion": 3, "glass": 3, "mission_start": 1, "mission_win": 1, "mission_fail": 1, "combo_bank": 1, "combo_big": 1, "horn": 2, "siren_blip": 1}
const DEFAULT_POLYPHONY := 3
const POOL_2D := 24
const POOL_3D := 24
const PITCH_SPREAD := 0.04
const RETRIGGER_MS := 25
const CROSSFADE := 1.2
const DUCK_DB := -5.0
const SILENCE := 0.001

var warned: Dictionary = {}

var _streams: Dictionary = {} ## id -> Array[AudioStream]
var _next_variant: Dictionary = {}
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
	p.bus = &"Ui" if id.begins_with("ui_") else &"Sfx"
	p.volume_db = volume_db
	p.pitch_scale = _jitter(id, pitch)
	p.play()

func play_at(id: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var stream := _pick(id)
	if stream == null:
		return
	var p: AudioStreamPlayer3D = _claim(_pool_3d, id) as AudioStreamPlayer3D
	p.stream = stream
	p.bus = &"Sfx"
	p.volume_db = volume_db
	p.pitch_scale = _jitter(id, pitch)
	p.position = pos
	p.play()

func set_loop(id: String, volume_linear: float, pitch := 1.0) -> void:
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
		p.pitch_scale = pitch
		if not p.playing and target > 0.0:
			p.play(randf() * p.stream.get_length())
	_voice_left = maxf(0.0, _voice_left - dt)
	_duck = move_toward(_duck, DUCK_DB if _voice_left > 0.0 else 0.0, dt * 22.0)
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
	_set_bus(&"Music", mus, _duck)
	_set_bus(&"Sfx", sfx, 0.0)
	_set_bus(&"Ambient", sfx, 0.0)
	_set_bus(&"Ui", sfx, 0.0)
	_set_bus(&"Voice", voice, 0.0)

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
	if list.is_empty() and not warned.has(id):
		warned[id] = true
		push_warning("Sfx: unknown or missing sound id '%s'" % id)
	return list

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
	if now - int(_last_ms.get(id, -1000)) < RETRIGGER_MS:
		return null
	_last_ms[id] = now
	var i := int(_next_variant.get(id, 0))
	_next_variant[id] = (i + 1) % list.size()
	return list[i % list.size()] as AudioStream

func _jitter(id: String, pitch: float) -> float:
	if not TUNED.has(id):
		pitch *= randf_range(1.0 - PITCH_SPREAD, 1.0 + PITCH_SPREAD)
	return clampf(pitch, 0.1, 4.0)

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
