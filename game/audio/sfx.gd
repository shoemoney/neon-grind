extends Node
## Autoload "Sfx": one-shots, loops, music and voice. Missing files are silent, unknown ids warn once.

const SFX_DIR := "res://assets/sfx/"
## Sounds cut from bought recordings (tools/sfx_bought.py), not in the public repo: an id found here is played instead of its own.
const BOUGHT_DIR := "res://assets/sfx_bought/"
## Sounds that exist only bought: what is heard in their place without them.
const STAND_IN: Dictionary = {"rifle": "gunshot", "fire_bottle": "break_glass", "explosion_far": "explosion", "arrest": "siren_blip",
	"shell_casing": "joint_click", "bullet_hit": "coin_hit", "bat_hit": "hit", "riot_crowd": "crowd_boo"}
const FAR_BLAST := 40.0 ## m from the camera: beyond it a blast is the rumble that arrives
const MUSIC_DIR := "res://assets/music/"
const VO_DIR := "res://assets/vo/"
const BUS_LAYOUT := "res://audio/buses.tres"

const ONE_SHOTS: PackedStringArray = ["ollie", "land", "land_hard", "flip", "catch", "grind_start", "grind_end", "bail", "bash", "hit", "coin_shot", "coin_hit", "money", "combo_tick", "combo_bank", "combo_big", "special_ready", "overclock_on", "overclock_off", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "siren_blip", "gunshot", "laser", "explosion", "drone_down", "glass", "spray", "pickup", "push", "wallride", "heat_up", "boost", "horn", "joint_click", "whoosh", "punch_light", "punch_heavy", "punch_arm", "body_wall", "body_container", "ko", "shield_clang", "board_clang", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "couple_short", "gauntlet_slam", "crowd_gasp", "crowd_cheer", "crowd_whoa", "crowd_boo", "crowd_claps", "crowd_whistle", "thunder", "car_pass", "sting_bank", "sting_ko", "sting_win", "land_wood", "land_metal", "grind_ledge_start", "powerslide", "turn_hit", "turn_rise", "comms_open", "comms_close", "grind_neon_start", "splash", "break_wood", "break_metal", "break_plastic", "break_glass", "grunt", "combo_lost", "lock_on", "land_hard_wood", "land_hard_metal", "grind_ledge_end", "grind_tick", "grind_tick_ledge", "step", "board_wood", "fall_body", "fall_hands", "fall_drag", "fall_knees", "board_drop", "armor_hit", "armor_guard", "force_hit", "iron_body", "coupling_blast", "heavy_fall", "grind_wood_start", "grind_wood_end", "grind_neon_end", "grain_rail", "grain_ledge", "grain_wood", "grain_neon", "grind_spark", "rifle", "shell_casing", "bullet_hit", "bat_hit", "fire_bottle", "explosion_far", "arrest"]
const LOOPS: PackedStringArray = ["roll_asphalt", "grind", "wind", "boost_loop", "rain", "city", "siren", "drone_hum", "spray_loop", "engine", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet", "throne_loop", "beam", "roll_spin", "slide", "grind_ledge", "grind_neon", "grind_wood", "grind_ring", "comms_bed", "rain_drops", "rain_metal", "riot_crowd"]
## Loops with their own bus and speed of change: [up, down] in 1/s.
const ROLLING: PackedStringArray = ["roll_asphalt", "roll_tile", "roll_concrete", "roll_wood", "roll_metal", "roll_wet", "roll_spin", "slide"]
const LOOP_RATE: Dictionary = {"riot_crowd": [2.5, 2.5], "rain_drops": [2.5, 2.5], "rain_metal": [2.0, 2.0], "roll_spin": [40.0, 3.0], "slide": [18.0, 9.0], "comms_bed": [40.0, 25.0], "grind": [22.0, 12.0], "grind_ledge": [22.0, 12.0], "grind_neon": [22.0, 12.0], "grind_wood": [22.0, 12.0], "grind_ring": [12.0, 4.0], "rain": [2.5, 2.5], "city": [2.5, 2.5]}
## Levels the callers do not know about, set against the music by the mix render.
const LOOP_TRIM_DB: Dictionary = {"riot_crowd": -2.0, "grind_ring": -11.0, "roll_asphalt": 1.5, "roll_tile": 1.5, "roll_concrete": 1.5, "roll_wood": 1.0, "roll_metal": 0.0, "roll_wet": -11.0, "roll_spin": -9.0, "rain": 4.0, "rain_drops": 6.0, "rain_metal": 6.0, "comms_bed": -9.0, "city": 1.0, "throne_loop": -10.0, "siren": -4.0, "grind": 7.2, "grind_ledge": 0.7, "grind_neon": -1.0, "grind_wood": 3.0, "wind": -13.0, "drone_hum": 11.0, "engine": 5.0}
const AMBIENT: PackedStringArray = ["riot_crowd", "rain", "rain_drops", "rain_metal", "city", "siren"]
## Ids whose pitch must stay exact (musical cues).
const TUNED: PackedStringArray = ["money", "combo_bank", "combo_big", "special_ready", "ui_move", "ui_ok", "ui_back", "mission_start", "mission_win", "mission_fail", "heat_up", "horn", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "sting_bank", "sting_ko", "sting_win", "arrest"]
const POLYPHONY: Dictionary = {"blow_layer": 8, "blow_tail": 4, "rifle": 4, "shell_casing": 3, "bullet_hit": 4, "fire_bottle": 2, "explosion_far": 2, "arrest": 1, "step": 5, "ui_move": 2, "ui_ok": 2, "ui_back": 2, "combo_tick": 2, "money": 3, "coin_shot": 4, "coin_hit": 4, "coupling_blast": 2, "gauntlet_slam": 2, "gunshot": 6, "laser": 4, "explosion": 3, "glass": 3, "mission_start": 1, "mission_win": 1, "mission_fail": 1, "combo_bank": 1, "combo_big": 1, "horn": 2, "siren_blip": 1, "crowd_gasp": 2, "crowd_cheer": 2, "crowd_whoa": 2, "crowd_boo": 1, "crowd_claps": 2, "crowd_whistle": 1, "thunder": 2, "car_pass": 2, "sting_bank": 1, "sting_ko": 1, "sting_win": 1, "rampage_1": 1, "rampage_2": 1, "rampage_3": 1, "rampage_4": 1}
const DEFAULT_POLYPHONY := 3
const POOL_2D := 24
const POOL_3D := 24
const PITCH_SPREAD := 0.04
const RETRIGGER_MS := 25
## Shortest honest gap for sounds that callers may ask for every few frames.
const GAP_MS: Dictionary = {"shell_casing": 70, "bullet_hit": 40, "arrest": 3000, "explosion_far": 250, "joint_click": 8, "push": 560, "car_pass": 3500, "horn": 1800, "thunder": 14000, "grunt": 1100, "grind_tick": 45, "grind_tick_ledge": 45, "step": 60, "crowd_whoa": 5000, "crowd_boo": 5000, "crowd_gasp": 2500, "crowd_cheer": 3000, "crowd_claps": 2000, "crowd_whistle": 1500, "combo_tick": 120, "land": 80, "bash": 90, "powerslide": 350}
## Voice lines push music, effects and ambience back.
## The step back is light, and most of the room is cut where speech lives (TALK_EQ): pushed down whole, the track simply went away.
const DUCK_DB := -5.0
const DUCK_NEAR_DB := -5.5
const DUCK_THIN := 0.8 ## share of it when only bed and bass play: there is little to push away
## ShoeMoney talks without a radio in front of him, so he needs more air than Della
## Story lines and the Baron's speeches (level 3) push everything back further, and carry over a fight when shouted.
const SPEECH_DUCK := 1.7 ## story, and orders like it: 8 to 9 dB on top of the room cut out in the middle
const SPEECH_LIFT_DB := 8.0
const SHOUT_ROOM := 0.6 ## and mostly walls and wet street
const SHOUT_DB := -14.0 ## the gang is part of the street, not of the story
const SHOUT_MOST_DB := -11.0 ## however close he stands
## Decibels taken out of the music under a voice, by band of the "talk" equaliser on its bus. The Baron is all chest: he needs the bass too.
const TALK_EQ: Array[float] = [0.0, -8.2, -1.0, -2.0, -5.2, 0.0]
const BARON_EQ: Array[float] = [-5.0, -8.5, -7.5, -5.0, -6.0, -1.0]
## The level itself steps back three to four dB and no more, comes and goes softly, and waits between two lines.
const TALK_MUSIC_SHARE := 0.62 ## of the duck the street gets
const TALK_MUSIC_MOST_DB := -3.8
const RADIO_MUSIC_DB := -4.2 ## and no less under a radio or story line, so it is 3 dB or more even with only bed and bass
const TALK_DOWN := 14.0 ## dB/s
const TALK_UP := 4.5
const TALK_HOLD := 0.5 ## s
const EQ_THIN := 0.8 ## and share of these when only bed and bass play
const BARON_TRIM_DB := -3.0 ## over the loudspeakers: as loud as Della, no louder
const BARON_ROOM := 0.2 ## and less of the street around him, or his words run together
const BARON_SFX_DB := -4.0 ## blasts and blows step back further for him
const DUCK_SFX_DB := -5.0
const DUCK_CUES_DB := -8.0
const DUCK_GRIND_DB := -6.0 ## a long scrape is noise in the very band he speaks in
const COMBAT_TRIM_DB := 3.5
const DUCK_COMBAT_DB := -7.0 ## on top of DUCK_SFX_DB
## Who talks through what: a radio, or out loud in the street. Anyone else (ShoeMoney) is close to the camera.
## While he talks out loud the street steps back only this far of the way: it is the room he stands in.
const STREET_DUCK := 0.4
## A short hole before the big moment, so that it is heard without anybody being louder.
const DIP_DB := -8.0
const DIP_HOLD := 0.18 ## s
const DIP_LEAD := 0.12 ## s a big chime waits for its hole
const DIP_REST := 1.5 ## swing after swing at the boss is one dip
const DIPPED: PackedStringArray = ["combo_big", "sting_bank"]
const BOSS_REACH := 5.0
const STRIP_SECS := 8.0 ## after he changes phase: no drums, the bass back, so that the next part starts somewhere
const STRIP_BASS_DB := -4.0
const HINT_GAP := 2.5 ## seconds of quiet after an order over the radio; only another order breaks it
const LATE := 4.0 ## s: a line that would start later than this is dropped, unless it is an order
const CROWD_WARM := 0.34 ## what each shout adds to a crowd nobody measures for us
const CROWD_COOL := 0.12 ## per second
const ON_COMMS: PackedStringArray = ["DELLA", "NOVA"]
const IN_WORLD: PackedStringArray = ["RAZORBACK", "VOSS"]
const LINES := "res://story/lines.json"
## Shouts that only had a subtitle: the text the gang puts on screen -> its recording.
const BARKS: Dictionary = {"There he is! Box him in!": "bark_1", "Baldy's in the yard! Cut him off!": "bark_2", "Get that board!": "bark_3", "Left side! Don't let him roll!": "bark_4"}
## The same for advice on the radio, once the game puts Della's name on it.
const RADIO_TIPS: Dictionary = {"Three couplings feed the shield. Grind them. Red lane: get out of it.": "boss_1", "Leave the circle. Jump the shockwave. Turn out of the charge, then hit him.": "boss_2", "Red beam: jump. Gold beam: duck. Overclock and bash to finish.": "boss_3", "Shield's gone. Ramp into the throne and bash it.": "boss_4"}
const EARSHOT := 45.0
const CUT_FADE := 0.12 ## seconds a line takes to give way
const PATIENCE: Array[float] = [0.0, 1.5, 1.5, INF] ## how long a line of each level waits for its turn
## Levels for lines whose caller gives none: story (missions, side jobs, turf speeches), then warnings.
const RANKS: Dictionary = {"m1": 3, "m2": 3, "m3": 3, "m4": 3, "m5": 3, "m6": 3, "m7": 3, "m8": 3, "m9": 3, "s_m": 3, "voss_turf": 3, "yard_hey": 3, "yard_block": 2, "boss_": 2, "heat_": 2, "hp_low": 2, "fail": 2, "retry": 2, "medal": 1}
const COMMS_LEAD := 0.05 ## the click of the radio comes first; under 0.1 s, or the subtitle runs ahead of her
## The music layers add up to about -14 LUFS and the voice sits around -17.
## Heard in play, not on the file meter: skating runs on fewer layers than a chase, so it needs the lift.
const MUSIC_LEVEL_DB: Dictionary = {"menu": 4.0, "cruise": 1.0, "skate": 4.0, "street": 1.0, "chase": 1.5, "boss": 7.0}
const CALM_DROP_DB := -5.0 ## rolling belongs to the wheels: a fight has to be a step up from it
## The arrangement follows the run, not the speedometer: bed and bass while he cruises, drums from a multiplier of 3,
## everything from 8 or in a fight. The bed alone is for standing still: under wheels and rain it was no music at all.
const COMBO_ENERGY: Array[float] = [0.36, 0.4, 0.47, 0.56, 0.64, 0.72, 0.8, 0.88, 0.95]
const STILL := 1.0 ## m/s
const STILL_ENERGY := 0.24 ## the bed and a little bass under it
const THIN_LIFT_DB := 2.5 ## and the whole of it forward while no drums play, except in the breath after a fight
const CALM_WORLD_DB := -1.0
const FIGHT_WORLD_DB := -7.0
const CALM_ROLL_DB := 1.5
const FIGHT_ROLL_DB := -3.5
const FIGHT_LIFT_DB := 1.5 ## the band leans in once fists fly
## The calm after it: a real fight (blows landed) that is over takes the drums away and sets the band back, so that the ride
## sounds like a breath. A new fight ends it at once; a bank, a grind or a x3 after CALM_HOLD brings the band back early.
const CALM_AFTER := 10.0 ## s
const CALM_HOLD := 6.0 ## s it lasts whatever he does
const CALM_WAIT := 1.2 ## s without a fight before it counts as over
const BRAWL_REACH := 30.0 ## m: blows have landed and one of them still stands this near, so it is still the same fight,
const BRAWL_MEMORY := 8.0 ## s after the last blow. The threats main.gd counts come and go from one step to the next.
const CALM_BLOWS := 3
const CALM_ENERGY := 0.24 ## the bed, and the bass only just
const AFTER_DB := -1.5 ## on top of CALM_DROP_DB
## The first blow of a fight has the air: music, street and any shout step back for it, and it lands a little harder.
const FIRST_AFTER := 4.0 ## s without a blow before the next one is a first
const FIRST_HOLD := 0.45
const FIRST_MUSIC_DB := -6.0
const FIRST_SHOUT_DB := -8.0
const FIRST_BLOW_DB := 2.0
const MUFFLE_SWEEP := 7.0 ## per second: the wall between him and the band closes in 0.15 s, it does not click on
## What a track never falls below while he plays: main.gd reports a fight only with a thug at his elbow, and circling the
## boss is no cruise.
const TRACK_FLOOR: Dictionary = {"boss": 1.0, "chase": 0.8}
## The share of the voice duck (not of the cut middle) on the boss track for Della, who talks all the way through that fight: at full
## measure his own theme was 14 LU under the street fight before it.
const BOSS_UNDER := 0.4
const BOSS_SPEECH := 0.65 ## and for Voss and for ShoeMoney answering him, whose words have to stand clear of his own theme
const BANK_HOLD := 2.5 ## seconds the band plays on after a combo is banked
## Big air: music and city fall away for the hang and are back, whole, on the frame he lands.
const AIR_MUSIC_DB := -4.0
const AIR_WORLD_DB := -6.0
const AIR_WIND_DB := 5.5
const AIR_HZ := 3500.0
const MUFFLE_HZ := 2400.0 ## pause and shop hear the band through the wall, not a rumble
const MENU_WORLD_DB := -9.0 ## and the rain stays outside, on the title as well
const MUFFLE_LIFT_DB := -3.0 ## and lower than in play: a menu is not the event
const OVERCLOCK_HZ := 5000.0
const CHASE_BOARD_DB := 3.0 ## the board stays in front of the loud tracks
const VOICE_TRIM_DB := 3.6
## Hits that side-chain the music for a moment.
const DENT: Dictionary = {"punch_light": -3.0, "punch_heavy": -5.0, "punch_arm": -5.0, "shield_clang": -4.0, "ko": -7.0, "armor_hit": -6.0, "iron_body": -4.0, "force_hit": -6.0, "gauntlet_slam": -9.0, "explosion": -9.0, "coupling_blast": -9.0, "land_hard": -5.0, "land_hard_wood": -5.0, "land_hard_metal": -5.0, "heavy_fall": -4.0} ## what a blow takes out of the music at 320 Hz and 1 kHz, where both have their body and snap; the rest of the band plays on
const BIG_HITS: Dictionary = {"land_hard": -1.5, "land_hard_wood": -1.5, "land_hard_metal": -1.5, "bail": -3.0, "explosion": -8.0, "coupling_blast": -7.0, "heavy_fall": -1.5, "coin_shot": -2.0, "body_wall": -1.5, "body_container": -2.0, "ko": -4.0, "gauntlet_slam": -3.0, "rampage_4": -2.0}
const HIT_RECOVERY_DB := 20.0 ## per second
## The board in front, the city behind it. Without this listeners took a skate session for a gunfight:
## thunder, horns and crowds over the pops and landings.
const EVENT_TRIM_DB: Dictionary = {"rifle": 6.0, "shell_casing": -5.0, "bullet_hit": 3.0, "bat_hit": 5.0, "fire_bottle": 6.0, "explosion_far": 2.0, "arrest": 2.0, "break_wood": 5.0, "break_metal": 8.0, "body_container": 5.0, "break_plastic": 5.0, "break_glass": 4.0, "ollie": 4.0, "land": 3.0, "land_wood": 3.0, "land_metal": 3.0, "land_hard": 1.0, "land_hard_wood": 1.0, "land_hard_metal": 1.0, "step": 2.0, "grind_ledge_end": 2.0, "board_wood": -5.0, "fall_body": 6.0, "fall_hands": 3.0, "fall_drag": 2.0, "fall_knees": 5.0, "board_drop": 2.0, "catch": 1.0, "flip": 2.0, "push": 2.0, "powerslide": 2.0, "wallride": 2.0, "splash": 3.0, "explosion": 9.0, "coupling_blast": 6.0, "armor_hit": 10.0, "iron_body": 5.0, "armor_guard": 6.0, "force_hit": 8.0, "heavy_fall": 3.0, "coin_shot": 8.0, "coin_hit": 5.0, "grind_wood_start": 3.0, "grind_wood_end": 3.0, "grind_neon_end": 3.0, "shield_clang": 10.0, "laser": 10.0, "bail": 4.0, "hit": 2.0, "siren_blip": 2.0, "grind_start": 4.0, "grind_ledge_start": 2.0, "grind_neon_start": 2.0, "grind_end": 2.0, "thunder": -12.0, "horn": -6.0, "car_pass": 0.0, "crowd_whoa": -7.0, "crowd_boo": -8.0, "crowd_gasp": -5.0, "crowd_cheer": -4.0, "crowd_claps": -5.0, "crowd_whistle": -9.0, "bash": 3.0, "punch_heavy": 8.0, "punch_arm": 6.0, "punch_light": 4.0, "ko": 10.0, "grunt": 1.0, "combo_bank": 5.0, "combo_big": 4.0, "money": 2.0, "combo_lost": 3.0}
## The chase camera is near enough that a blow ran into the ceiling of its player and its trim above did nothing: these get more.
const UPFRONT: Dictionary = {"punch_light": 8.0, "punch_heavy": 8.0, "punch_arm": 8.0, "ko": 9.0, "coin_shot": 8.0, "coin_hit": 6.0}
## Blows that knock a sound out of whoever takes them.
const HURTS: Dictionary = {"punch_light": 0.12, "punch_heavy": 0.3, "punch_arm": 0.3, "body_wall": 0.4, "body_container": 0.4, "ko": 0.7}
## The hero's own breath and voice for what happens to his body (he grunts when something hurts, never for effort): assets/vo/hero_<kind>_<n>.wav. Kind -> [chance, least gap in seconds].
## One mouth: never over his own words, one at a time, and only pain (HERO_FIRST) breaks off a softer one.
const HERO: Dictionary = {"ollie": [0.04, 30.0], "pop_big": [0.2, 20.0], "land": [0.25, 15.0], "hurt": [0.75, 3.0], "bail": [1.0, 1.5], "punch": [0.06, 20.0],
	"swing": [0.15, 12.0], "slam": [1.0, 2.5], "breath": [1.0, 13.0], "win": [0.8, 15.0], "laugh": [0.5, 20.0]}
const BREATH_AFTER := 8.0 ## s after a blow in which a man on his last legs is heard to breathe
const HERO_REST := 8.0 ## seconds of quiet after any sound of his before the next one that is not pain
const HERO_FIRST: PackedStringArray = ["bail", "slam", "hurt"]
const HERO_SPACE := 0.35
const HERO_TRIM_DB := -4.0 ## a breath beside a spoken line
## By kind on top of that: hops and jabs sound like a cough when they stand out, the big moments must carry.
const HERO_DB: Dictionary = {"ollie": -5.0, "punch": -5.0, "land": 2.0, "bail": 3.0, "win": 2.0, "breath": 5.0}
const HERO_UNDER_DB := -9.0 ## and his pain, while somebody else has the word
## Sound id -> what comes out of him with it, when it is his own (2D) sound.
const HERO_ON: Dictionary = {"bail": "bail", "sting_win": "win", "rampage_3": "laugh", "rampage_4": "laugh"}
## Extra pitch and level spread so fights never machine-gun.
const COMBAT: PackedStringArray = ["board_wood", "break_wood", "break_metal", "break_plastic", "break_glass", "hit", "bash", "punch_light", "punch_heavy", "punch_arm", "body_wall", "body_container", "ko", "shield_clang", "board_clang", "whoosh", "armor_hit", "armor_guard", "force_hit", "iron_body", "bat_hit"]
## Takes of a blow stay out of the draw until this many others have been heard.
const BLOW_MEMORY := 8
const FEW: PackedStringArray = ["break_wood", "break_metal", "break_plastic", "break_glass", "whoosh"] ## COMBAT ids that need no long memory
## A blow is built from layers: the body (the take of its own id), cloth or metal on it, and for some a tail.
## id -> recipes (found by searching against the meter); a recipe: [pitch of the body, dB on the body, layers]; a layer: [sound, dB against the blow, pitch,
## seconds late, is a tail]. Jab, heavy, shield and KO have four recipes or more each, never one of the last two again: with one
## recipe and a little jitter every blow was the same pile. Each layer goes through its own takes as well.
## A parry is the deck's steel the frame the trick says so (combat.gd). Jab: short, high, cloth. Heavy: tight and dry,
## no tail. Shield: iron that rings. Parry: a bright ting. KO: a crack on top, and the man comes down long and low.
const STACK: Dictionary = {
	"punch_light": [
		[1.56, -4.1, [["bash", -5.5, 1.02, 0.007, false], ["punch_arm", -9.3, 1.07, 0.019, false], ["punch_light", -8.0, 0.85, 0.045, false]]],
		[1.20, -1.5, [["bash", -3.4, 1.56, 0.005, false], ["punch_light", -8.0, 1.40, 0.045, false]]],
		[1.00, -2.6, [["fall_drag", -4.5, 1.22, 0.008, false], ["punch_arm", -12.4, 0.90, 0.018, false]]],
		[1.48, -1.5, [["fall_hands", -13.7, 1.46, 0.004, false]]],
	],
	"punch_heavy": [
		[0.91, -3.8, [["body_container", -5.0, 0.93, 0.008, false], ["fall_drag", -7.5, 1.60, 0.018, false]]],
		[1.14, -6.5, [["fall_hands", -9.0, 1.30, 0.000, false]]],
		[0.94, -3.8, [["body_container", -2.4, 0.65, 0.001, false], ["fall_drag", -7.6, 1.28, 0.016, false]]],
		[1.19, -2.3, [["bat_hit", -0.5, 1.77, 0.003, false]]],
		[0.91, -3.1, [["fall_hands", -10.4, 1.80, 0.004, false]]],
	],
	"shield_clang": [
		[1.04, -0.7, [["armor_guard", -7.6, 1.32, 0.001, false], ["shell_casing", -5.8, 1.55, 0.007, false], ["body_container", -10.0, 0.65, 0.017, false]]],
		[1.86, -6.1, [["armor_hit", -2.9, 1.12, 0.006, false], ["shell_casing", -0.8, 0.67, 0.019, false]]],
		[1.51, -0.8, [["punch_heavy", -6.3, 1.07, 0.006, false]]],
		[0.61, -4.1, [["iron_body", -8.3, 0.78, 0.001, false], ["force_hit", -0.9, 0.66, 0.034, false], ["body_container", -3.5, 0.50, 0.016, false], ["armor_guard", -11.8, 1.19, 0.095, true]]],
		[1.54, -2.5, [["punch_light", -9.0, 1.30, 0.000, false]]],
	],
	"ko": [
		[0.53, -1.4, [["break_wood", 3.2, 0.76, 0.005, false], ["body_container", 1.4, 0.79, 0.083, false], ["heavy_fall", -11.7, 0.57, 0.142, true], ["fall_body", -0.5, 0.77, 0.239, true]]],
		[0.55, -0.5, [["break_metal", -0.7, 1.71, 0.005, false], ["body_wall", -0.7, 0.96, 0.045, false], ["heavy_fall", 1.0, 0.99, 0.115, true], ["fall_knees", -1.7, 0.90, 0.233, true]]],
		[1.49, -13.8, [["bat_hit", -3.9, 1.75, 0.002, false], ["hit", -12.0, 1.17, 0.028, false], ["board_drop", 1.6, 1.04, 0.098, true]]],
		[0.82, -4.0, [["break_metal", -12.5, 1.62, 0.010, false], ["body_container", 0.5, 0.62, 0.051, false], ["fall_body", 1.3, 0.49, 0.218, true], ["fall_body", -8.8, 1.24, 0.211, true]]],
	],
	"punch_arm": [[1.0, 0.0, [["armor_guard", -13.0, 1.25, 0.000, false], ["fall_hands", -13.0, 1.10, 0.010, false]]]],
	"parry": [[1.0, 0.0, [["armor_guard", -5.0, 1.55, 0.000, false], ["coin_hit", -9.0, 1.90, 0.012, false], ["shield_clang", -15.0, 1.70, 0.070, true]]]],
}
const BLOW_PITCH: Dictionary = {"parry": 1.35} ## the others take theirs from the recipe
## dB on the whole of a blow, body and layers: layers and lower pitches had cost the blows their
## weight. The ceiling of the sound bus stays where it is and catches the peaks; two dB less than the meter asked for, so that a blow keeps its snap. Layers keep their own ceiling.
const BLOW_GAIN: Dictionary = {"punch_light": 4.5, "punch_heavy": 4.6, "shield_clang": 4.3, "ko": 3.0, "parry": 3.0}
const DENSE := 3 ## this many blows within DENSE_SPAN: the tails are dropped and the ones ringing are cut back
const DENSE_SPAN := 0.8
const TAIL_CUT_DB := -10.0

## Surface kind -> loop that carries it. set_loop("roll_asphalt") is spread over these.
const SURFACES: Dictionary = {"asphalt": "roll_asphalt", "tile": "roll_tile", "concrete": "roll_concrete", "wood": "roll_wood", "metal": "roll_metal"}
const WETNESS: Dictionary = {"asphalt": 0.55, "tile": 0.45, "concrete": 0.3, "wood": 0.12, "metal": 0.25}
## player.surface_kind -> loop family, where it says more than the position does.
const SKATER_SURFACES: Dictionary = {"asphalt": "asphalt", "grit": "asphalt", "wood": "wood", "metal": "metal"}
const NEON: PackedStringArray = ["neon", "wire"]
const LEDGES: PackedStringArray = ["ledge", "curb"] ## Rail.kind made of stone
## Reward and warning sounds: quiet, never stacked, and out of the way of the music's lead.
const CUES: PackedStringArray = ["money", "combo_bank", "combo_big", "special_ready", "pickup", "heat_up", "siren_blip", "rampage_1", "rampage_2", "rampage_3", "rampage_4", "sting_bank", "sting_ko", "sting_win", "overclock_off", "combo_lost"]
const WEAPONS: PackedStringArray = ["rifle", "bullet_hit", "fire_bottle", "explosion_far", "lock_on", "gunshot", "laser", "explosion", "coupling_blast", "coin_shot", "coin_hit", "glass", "drone_down", "shield_clang", "couple_short", "boost"]
## How much room a sound takes; once several have just played, the next ones step back.
const WEIGHT: Dictionary = {"rifle": 0.5, "bullet_hit": 0.2, "bat_hit": 0.35, "fire_bottle": 0.6, "explosion_far": 0.3, "break_wood": 0.4, "break_metal": 0.4, "break_plastic": 0.3, "break_glass": 0.5, "explosion": 1.0, "coupling_blast": 1.0, "armor_hit": 0.4, "iron_body": 0.35, "armor_guard": 0.3, "force_hit": 0.4, "gunshot": 0.45, "laser": 0.4, "coin_shot": 0.3, "coin_hit": 0.3, "glass": 0.5, "drone_down": 0.6, "shield_clang": 0.4, "money": 0.4, "combo_bank": 0.5, "combo_big": 0.6, "special_ready": 0.5, "heat_up": 0.5, "siren_blip": 0.4, "pickup": 0.3, "horn": 0.4, "punch_light": 0.25, "punch_heavy": 0.4, "punch_arm": 0.4, "board_clang": 0.35, "bash": 0.35, "hit": 0.25, "couple_short": 0.5, "body_wall": 0.5, "body_container": 0.6, "gauntlet_slam": 0.6, "whoosh": 0.1}
const CROWD_DECAY := 1.6 ## per second
const PAYOFFS: PackedStringArray = ["punch_heavy", "punch_arm", "armor_hit", "coupling_blast", "explosion", "shield_clang", "break_metal", "body_container", "ko", "combo_bank"] ## what a busy moment is about: hardly thinned
const FREE: PackedStringArray = ["explosion", "coupling_blast", "shield_clang", "break_metal", "body_container"]
## A blast near the camera has the air to itself: the music stays out for its tail, and nobody speaks over its first half second.
const BLAST_NEAR := 25.0
const BLAST_HUSH := 0.5
const BLAST_RECOVERY_DB := 8.0
const BLAST_REST := 2.0 ## a string of blasts counts as one
const CLANG_REPEAT_DB := -6.0 ## blow after blow on the same shield: the first is the event
const CROWD_STEP_DB := 4.0
const CROWD_MAX_DB := 10.0
## Tracks whose lead sits at 1 to 3 kHz; weapons and cues are dipped there while they play.
const BOARD: PackedStringArray = ["ollie", "land", "land_wood", "land_metal", "land_hard", "land_hard_wood", "land_hard_metal", "grind_ledge_end", "catch", "flip", "push", "wallride", "grind_start", "grind_ledge_start", "grind_neon_start", "grind_wood_start", "grind_end", "grind_neon_end", "grind_wood_end"]
const LEAD_TRACKS: PackedStringArray = ["boss", "chase", "street"]
## Joining one of these from other music is a lift (hit on the downbeat); any other change is a slow release.
const ENERGY: Dictionary = {"menu": 0, "cruise": 1, "skate": 2, "street": 2, "chase": 3, "boss": 4}
const CALM_LIFT_DB := 5.0
const LAYERS: PackedStringArray = ["bed", "bass", "drums"]
const JOINTS: Dictionary = {"tile": 3.0, "concrete": 4.8, "asphalt": 6.5, "wood": 2.4, "metal": 2.0} ## metres between slab joints, cracks and panel seams
const UNEVEN: PackedStringArray = ["asphalt", "concrete"] ## cracks come at any distance
const WHEELBASE := 0.36
## Reverb on the Sfx bus per space: room, damping, wet, predelay ms, high-pass.
## How far wheels and weather step back in a place whose walls throw everything back at him.
const SPACE_ROLL_DB: Dictionary = {"drain": -4.5, "warehouse": -1.5}
const SPACE_RAIN_DB: Dictionary = {"drain": -7.0}
const FILM_WHEELS_DB := 5.0 ## the opening film has a score on top of the board and nothing else to hold it up
## Welds and joints under the trucks: metres apart, by the loop that is sounding.
const TICKS: Dictionary = {"grind": ["grind_tick", 4.0], "grind_neon": ["grind_tick", 7.0], "grind_ledge": ["grind_tick_ledge", 2.6]}
## The scrape itself: short pieces of a real one, laid down as the metres go by, never the same twice running. Under them only a quiet loop.
const GRAINS: Dictionary = {"grind": "grain_rail", "grind_ledge": "grain_ledge", "grind_neon": "grain_neon", "grind_wood": "grain_wood"}
const GRAIN_DB: Dictionary = {"grind": 0.0, "grind_ledge": -1.0, "grind_neon": 2.0, "grind_wood": -5.0}
const SPARK_LEAN := 0.7 ## from here on the trucks bite and spit
const GRIND_HELD_DB := -3.5 ## once the lock-on has been heard, the scrape steps back
const GRIND_HELD := Vector2(0.35, 1.0) ## s into the grind, from and to
const GRAIN_STEP := 0.95 ## metres
const GRAIN_WAIT := Vector2(0.075, 0.2) ## seconds between two, at least and at most
const GRAIN_VOICES := 8
const GRIND_ENDS: Dictionary = {"grind": "grind_end", "grind_ledge": "grind_ledge_end", "grind_neon": "grind_neon_end", "grind_wood": "grind_wood_end"}
## What may be said when he was knocked off his feet by a blow; the other bail lines are about falling off a board.
const FIGHT_DOWN: PackedStringArray = ["bail_3", "bail_5", "bail_6"]
## One-liners: said once, a line is not heard again for this long. Callers choose with pick_line().
const SAY_AGAIN := 600.0
const CHATTER: PackedStringArray = ["combo_", "bail_", "near_", "idle_", "gap", "tag_", "logo_"]
## What he has to know (police, blood, water at his heels) is said again when nothing fresh is left, but not at once.
const NEWS: PackedStringArray = ["heat_", "hp_low", "m3_close"]
const NEWS_AGAIN := 45.0
const SHOUT_AGAIN := 90.0 ## the gang has four shouts for a whole game
## Blows, and how long everything else holds its breath with the picture (combat.gd stops the world for 40 to 80 ms).
## What was about to sound in that gap comes right after it.
const BLOWS: Dictionary = {"punch_light": 0.045, "punch_heavy": 0.075, "ko": 0.085, "shield_clang": 0.06, "body_wall": 0.06, "body_container": 0.06, "punch_arm": 0.06, "armor_hit": 0.075, "armor_guard": 0.045, "force_hit": 0.06, "iron_body": 0.06}
const WITH_BLOW: PackedStringArray = ["board_wood", "board_clang", "sting_ko", "explosion", "coupling_blast", "couple_short", "turn_hit", "combo_lost"]
const GAP_DB := -12.0 ## wheels, rain, city, chimes and grinds in the gap
const GAP_MUSIC_DB := -1.5
## A fall in seconds after he is thrown: [when, sound, dB], by the rider's five kinds. The first blow waits for the body itself
## where the rider tells (player/fall.gd `hit`); the board is heard where it lies.
const FALLS: Dictionary = {
	"roll": [[-0.09, "fall_hands", 0.0], [0.0, "fall_body", -2.0], [0.24, "fall_body", -7.0], [0.3, "fall_drag", -4.0], [0.5, "fall_hands", -7.0]],
	"dive": [[-0.07, "fall_hands", 2.0], [0.0, "fall_body", 1.0], [0.05, "fall_drag", 1.0], [0.3, "fall_knees", -6.0]],
	"hip": [[0.0, "fall_body", 0.0], [0.04, "fall_hands", -4.0], [0.09, "fall_drag", 3.0]],
	"seat": [[0.0, "fall_body", 2.0], [0.13, "fall_hands", -2.0], [0.17, "fall_body", -8.0]],
	"knees": [[0.0, "fall_knees", 2.0], [0.12, "fall_hands", 1.0], [0.3, "fall_body", -8.0], [0.32, "fall_drag", -6.0]],
}
const FALL_LATEST := 0.45 ## s: by then he has hit the ground, told or not
## Orders over the radio: what the player has to do now. The fight steps back for them.
const ORDERS: PackedStringArray = ["boss_", "hp_low_1", "m1_push", "m1_ollie", "m1_flip", "m1_grind", "m1_manual", "m1_bank", "m2_fight", "m2_sign", "m2_chain", "m3_way", "m3_close", "m5_fuse", "m7_emp", "m11_mid"]
const ORDER_MUSIC_DB := -2.0
const ORDER_FIGHT_DB := -7.0
const ORDER_VOICE_DB := 0.5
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
const CLOCK_LOST := 0.15 ## s: further off than this the beat clock is set anew (a loop, a jump, a long stall)

var warned: Dictionary = {}

var _streams: Dictionary = {} ## id -> Array[AudioStream]
var _taken: Dictionary = {} ## id -> takes last heard, newest at the end
var _said: Dictionary = {} ## line id -> clock when it was last spoken
var _speaker := ""
var _talk_eq: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _tick_left := 1.0
var _gap := 0.0 ## seconds of the gap round a blow still to run
var _street := 1.0 ## share of the duck that street and effects get
var _dip := 0.0 ## 0 none, 1 the whole hole before a big moment
var _dip_left := 0.0
var _dip_at := -99.0
var _hint_quiet := 0.0 ## seconds until anything but an order may start
var _line := "" ## id of the line being spoken
var _crowd_heat := 0.0
var _later: Array = [] ## [seconds, function, arguments] held back for the gap, or by the plan of a fall
var _body_at := -99.0 ## when a fist or a deck last met a body
var _ordered := false
var _order := 0.0 ## 1 while somebody tells him what to do
var _fall_t := -1.0 ## since he was thrown; -1 when he is up
var _fall_db := 0.0
var _rider: Node
var _board_fell := 0.0 ## how fast the loose board was dropping
var _board_drops := 0
var _roll_db := 0.0
var _lift_db := 0.0 ## what the song falls short of itself just now
var _rain_db := 0.0
var _film_db := 0.0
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
var _rattle_at := -9.0
var _dice := RandomNumberGenerator.new() ## its own, so that a sound never changes what the crowd rolls
var _drums_on := true
var _combo_mult := 0
var _combo_hold := 0.0
var _combo_over := false
var _air := 0.0 ## 0 on the ground, 1 in the hang of a big air
var _rise_due := false
var _last_bar := -1
var _load := 0.0 ## how crowded the last moments were, see WEIGHT
var _last_cue := -1000
var _spin := 0.0
var _slide_cool := 0.0
var _rail_note := 1.0 ## every rail a little different, the same one the same all the way
var _spark_wait := 0.0
var _rain_vol := 0.0
var _rain_on := 0.0 ## how much of what falls here falls on steel
var _grind_vol := 0.0
var _grind_pitch := 1.0
var _wander := 0.0
var _voice: AudioStreamPlayer
var _voice_3d: AudioStreamPlayer3D
var _effort: AudioStreamPlayer
var _efforts: Dictionary = {} ## kind -> Array[AudioStream]
var _effort_at: Dictionary = {}
var _effort_until := -99.0
var _effort_kind := ""
var _speakers: Dictionary = {} ## line id -> speaker
var _comms_in := -1.0
var _on_comms := false
var _voice_left := 0.0
var _shout_left := 0.0
var _duck := 0.0
var _talk_music := 0.0 ## what speech takes out of the music's level just now
var _talk_hold := 0.0
var _muffle_requested := false
var _overclocked := false
var _last_usec := 0
var _music_at := 0.0 ## place in the live track by the fixed clock
var _clock := 0.0 ## seconds of sound
var fixed_step := 1.0 / 60.0 if OS.has_feature("movie") else 0.0 ## seconds per frame when the clock is not the wall's: movies, and tests that set their own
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
var _parry_at := -99.0
var _recent: Array[float] = [] ## when the last blows fell
var _blow_pitch: Dictionary = {} ## id -> the pitch share of its last one
var _blows := 0 ## landed since the last calm
var _blow_at := -99.0
var _first_at := -99.0 ## the blow that opened this fight
var _first := 0.0 ## 1 while the first blow of a fight has the air
var _calm_left := 0.0 ## seconds of the calm after a fight still to run
var _peace := 0.0 ## seconds since anybody was fighting
var _after := 0.0 ## 0..1, follows the calm
var _brawl := false ## in the middle of one, asked four times a second
var _brawl_ask := 0.0
var _fought := false ## somebody hostile was there for those blows: a car or a post is no fight
var _combo_base := 0 ## the multiplier the calm found: it takes a line of his own on top to end it
var _wall := 0.0 ## 0 open, 1 behind the wall of a menu
var _board_db := 0.0
var _tracks: Dictionary = {} ## every track held from boot, so a change reads no files
var _level := 0 ## of the line being spoken
var _cut_left := -1.0
var _lines_waiting: Array = []
var _speed_was := 0.0
var _crash_cool := 0.0
var _grounded_for := 0.0
var _hp_was := 100.0
var _hurt_cool := 0.0
var _hurt_at := -99.0 ## when he last lost health
var _stumble_was := 0.0
var _puddle_left := 4.0 ## metres to the next puddle, on wet ground
var _grind_time := 0.0
var _dent := 0.0
var _dented := false
var _armor_at := -99.0
var _primed := "" ## the track that waits, started and held, on the idle player
var _calm_for := 0.0
var _short_at := -99.0 ## the last coupling that blew
var _boss: Node3D
var _phase_was := 0
var _strip := 0.0
var _hang := Vector2.ZERO ## the last jump: seconds, metres
var _grains: Array[AudioStreamPlayer] = []
var _grain_next := 0
var _grain_wait := 0.0
var _grind_was := "" ## what was last under the trucks
var _travel := 1.0 ## share of its speed the board really covers: 0 when it leans on a shield or a wall
var _last_pos := Vector3.INF
var _hit_duck := 0.0
var _blast_at := -99.0
var _clang_at := -99.0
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
	_latency = AudioServer.get_output_latency()
	_ask_voices()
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
	_effort = AudioStreamPlayer.new()
	_effort.bus = &"VoiceNear"
	add_child(_effort)
	for kind: String in HERO:
		var takes: Array = []
		for i in range(1, 13):
			var path := "%shero_%s_%d.wav" % [VO_DIR, kind, i]
			if ResourceLoader.exists(path):
				takes.append(load(path))
		_efforts[kind] = takes
	for i in GRAIN_VOICES:
		var grain := AudioStreamPlayer.new()
		grain.bus = &"Grind"
		add_child(grain)
		_grains.append(grain)
	G.air_ended.connect(func(time: float, height: float) -> void: _hang = Vector2(time, height))
	_voice_3d = AudioStreamPlayer3D.new()
	_voice_3d.bus = &"VoiceWorld"
	_voice_3d.unit_size = 22.0
	_voice_3d.max_distance = 140.0
	_voice_3d.max_db = 6.0 # the Baron from his throne is as loud as Della in the ear
	_voice_3d.attenuation_filter_cutoff_hz = 7000.0
	add_child(_voice_3d)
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
		_make_loop(id)
	G.overclock_changed.connect(func(on: bool) -> void:
		_overclocked = on
		_apply_muffle())
	G.game_state_changed.connect(func(state: String) -> void:
		_apply_muffle()
		if state == "title":
			_lines_waiting.clear()
			_later.clear()
			_fall_t = -1.0
			_effort.stop()
			_effort_until = -99.0
			if _talking() and _cut_left < 0.0: # nobody finishes his sentence over the title
				_cut_left = CUT_FADE)
	G.combo_banked.connect(func(total: int, _line: String) -> void:
		if _calm_left < CALM_AFTER - CALM_HOLD: # he has banked a line of his own: the band is back
			_calm_left = 0.0
		_combo_over = true
		_combo_hold = BANK_HOLD
		if total >= 5000:
			sting("bank")
			if _dice.randf() < 0.35:
				effort("win"))
	G.mission_finished.connect(func(_id: String, _title: String, success: bool, _reward: int) -> void:
		if success:
			sting("win"))
	G.trick_landed.connect(func(trick: String, _points: int) -> void:
		if trick == "Parry":
			_parry_at = _clock
		if trick == "Near Miss":
			_maybe("laugh"))
	G.combo_lost.connect(func() -> void:
		play("combo_lost")
		_combo_mult = 0) # the floor drops out
	G.combo_updated.connect(func(_line: String, _points: int, mult: int) -> void:
		_combo_mult = mult
		_combo_over = false)
	G.subtitle.connect(func(speaker: String, text: String, _seconds: float) -> void:
		if G.state == "title":
			return
		if BARKS.has(text):
			if _clock - float(_said.get(BARKS[text], -SHOUT_AGAIN)) < SHOUT_AGAIN:
				return
			var from := _mouth_of(speaker)
			say(BARKS[text], from if from.is_finite() else _in_front(), 0)
		elif speaker == "DELLA" and RADIO_TIPS.has(text) and not (_talking() and _line == RADIO_TIPS[text]):
			_say_now(RADIO_TIPS[text]))
	_ray.collision_mask = 1
	for track: String in BEATS.CUES:
		_layered(track)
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
	_effort.stop()
	for grain in _grains:
		grain.stop()
	for path in _voices_asked: # nobody else will fetch them
		ResourceLoader.load_threaded_get(path)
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
	if _hold_back(id):
		_later.append([_gap, "play", [id, volume_db, pitch]])
		return
	if id == "bail":
		_begin_fall(volume_db)
		return
	if DIPPED.has(id) and G.state == "play":
		_dip_now()
		_later.append([DIP_LEAD, "_sound", [id, volume_db, pitch]])
		return
	_sound(id, volume_db, pitch)

func _sound(id: String, volume_db: float, pitch: float) -> void:
	var stream := _pick(id)
	if stream == null:
		return
	var p: AudioStreamPlayer = _claim(_pool, id) as AudioStreamPlayer
	p.stream = stream
	p.bus = _bus_for(id)
	var force := _landing_force() if id.begins_with("land") else -1.0
	if force >= 0.0: # a curb and a roof are not the same landing
		volume_db += lerpf(-7.0, 2.0, sqrt(force))
		pitch *= lerpf(1.1, 0.9, force)
		_hang = Vector2.ZERO
	p.volume_db = volume_db + _spread_db(id) + float(EVENT_TRIM_DB.get(id, 0.0)) + _make_room(id, volume_db) + (FIRST_BLOW_DB if _opens(id) else 0.0)
	var recipe := _recipe(id)
	p.bus = _strip_for(recipe, p.bus)
	p.pitch_scale = _jitter(id, pitch) * float(recipe[0])
	var gain := float(BLOW_GAIN.get(id, 0.0))
	p.volume_db += float(recipe[1]) + gain
	p.play()
	_stack(recipe, _listener if G.camera == null or not is_instance_valid(G.camera) else G.camera.global_position, p.volume_db - float(recipe[1]), p.bus, gain)
	if id == "ollie" and (_surface == "wood" or _surface == "metal"): # the ramp answers the tail
		play("land_" + _surface, volume_db - 9.0, 1.25)
	if HERO_ON.has(id):
		_maybe(str(HERO_ON[id]))
	_note_blow(id)

func play_at(id: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	if G.state == "title": # the city already lives behind the loading screen
		return
	if _hold_back(id):
		_later.append([_gap, "play_at", [id, pos, volume_db, pitch]])
		return
	if id == "ko": # the last blow is one sound: the punch that brought it steps back behind it
		for other: AudioStreamPlayer3D in _pool_3d:
			if other.playing and _clock - _body_at < 0.05 and other.get_playback_position() < 0.08 and (str(other.get_meta(&"id", "")).begins_with("punch_") or str(other.get_meta(&"id", "")).begins_with("blow_") or other.get_meta(&"id", "") == "board_wood"):
				other.volume_db -= 12.0
	if id == "whoosh" and _clock - _dip_at > DIP_REST and _on_player(pos) and _boss_within(pos, BOSS_REACH):
		_dip_now()
	if id == "couple_short":
		_short_at = _clock
	elif id == "explosion" and _clock - _short_at < 0.03: # the charge in a coupling, not a fuel tank
		id = "coupling_blast"
		volume_db += 4.0
		pitch = 1.0
	elif id == "explosion" and G.camera != null and is_instance_valid(G.camera) and G.camera.global_position.distance_to(pos) > FAR_BLAST:
		id = "explosion_far"
	elif id == "land_hard" and not _on_player(pos): # a man, not a board
		id = "heavy_fall"
		pitch = maxf(pitch, 0.8)
	elif id == "shield_clang" or id == "coin_hit":
		id = _on_boss(id, pos)
	var parry := id == "board_clang" and _clock - _parry_at < 0.05
	if parry:
		volume_db += 2.0
	elif id == "board_clang" and _clock - _body_at < 0.03: # a deck on a body is wood on cloth; its steel rings on steel and in a parry
		id = "board_wood"
	if id == "board_wood" and _clock - _armor_at < 0.03: # on Voss the board is the smaller half of it: his steel or his chest answers
		volume_db -= 9.0
	if id == "board_clang" and volume_db <= -6.0: # loose boards bouncing about: a few, not a hailstorm
		if _clock - _rattle_at < 0.45:
			return
		_rattle_at = _clock
	var stream := _pick(id)
	if stream == null:
		return
	var p: AudioStreamPlayer3D = _claim(_pool_3d, id) as AudioStreamPlayer3D
	p.stream = stream
	var blocked := is_occluded(pos)
	var behind := (FREE.has(id) or id == "gauntlet_slam") and _speaker == "VOSS" and _talking() # a blast under his speech keeps its floor and loses the band he speaks in
	p.bus = &"SfxOccluded" if blocked or behind else _bus_for(id)
	p.volume_db = volume_db + _spread_db(id) + float(EVENT_TRIM_DB.get(id, 0.0)) + _make_room(id, volume_db) - (4.0 if blocked else 0.0) + (BARON_SFX_DB if behind else 0.0)
	if id == "shield_clang":
		p.volume_db += CLANG_REPEAT_DB * clampf(1.0 - (_clock - _clang_at - 0.3) / 0.7, 0.0, 1.0)
		_clang_at = _clock
	elif id == "explosion" and _clock - _blast_at > BLAST_REST and G.camera != null and is_instance_valid(G.camera) and G.camera.global_position.distance_to(pos) < BLAST_NEAR:
		_blast_at = _clock
	var recipe := _recipe("parry" if parry else id)
	p.bus = _strip_for(recipe, p.bus)
	p.pitch_scale = _jitter("parry" if parry else id, pitch) * float(recipe[0])
	p.volume_db += float(recipe[1])
	var gain := float(BLOW_GAIN.get("parry" if parry else id, 0.0))
	p.volume_db += gain
	p.max_db = float(UPFRONT.get(id, 9.0 if FREE.has(id) else 3.0)) + gain # a blast ten metres off must still be a blast
	if _opens(id):
		p.volume_db += FIRST_BLOW_DB
		p.max_db += FIRST_BLOW_DB
	p.position = pos
	p.play()
	_stack(recipe, pos, p.volume_db - float(recipe[1]), p.bus, gain)
	_note_blow(id)
	if id == "gunshot" or id == "rifle": # the case lands by the shooter's feet
		_later.append([_dice.randf_range(0.35, 0.6), "play_at", ["shell_casing", pos + Vector3.DOWN, volume_db, 1.0]])
	if id == "hit" and volume_db >= 2.5: # a car, not a coin: bodywork and a body
		play_at("body_container", pos, 3.0)
	if HURTS.has(id) and _dice.randf() < float(HURTS[id]) and not _on_player(pos):
		play_at("grunt", pos + Vector3.UP, volume_db * 0.5, _dice.randf_range(0.9, 1.1))

## The recipe of this blow; a sound that is none gets the plain one.
func _recipe(id: String) -> Array:
	if not STACK.has(id):
		return [1.0, 0.0, []]
	var all: Array = STACK[id]
	return all[_next_take("stack_" + id, all.size())]

## A blow built from layers has a strip of its own: the compressor that holds the guns down took the weight out of it.
func _strip_for(recipe: Array, bus: StringName) -> StringName:
	return &"Blows" if bus == &"Combat" and not (recipe[2] as Array).is_empty() else bus

## The rest of a blow. Positional like the body, at its level.
func _stack(recipe: Array, pos: Vector3, db: float, bus: StringName, gain := 0.0) -> void:
	if (recipe[2] as Array).is_empty() or G.state == "title":
		return
	_recent.append(_clock)
	while _clock - _recent[0] > DENSE_SPAN:
		_recent.pop_front()
	var dense := _recent.size() >= DENSE
	if dense:
		for other: AudioStreamPlayer3D in _pool_3d:
			if other.playing and other.get_meta(&"id", "") == "blow_tail" and other.get_meta(&"cut", false) == false:
				other.volume_db += TAIL_CUT_DB
				other.set_meta(&"cut", true)
	for row: Array in recipe[2]:
		if dense and row[4]:
			continue
		var args: Array = [row[0], pos, db + float(row[1]), float(row[2]), bus, row[4]]
		if float(row[3]) > 0.0:
			_later.append([float(row[3]), "_layer", args])
		else:
			callv("_layer", args)

func _layer(sound: String, pos: Vector3, db: float, pitch: float, bus: StringName, tail: bool) -> void:
	var takes := _variants(sound)
	if takes.is_empty():
		return
	var p := _claim(_pool_3d, "blow_tail" if tail else "blow_layer") as AudioStreamPlayer3D
	p.set_meta(&"cut", false)
	p.stream = takes[_next_take("layer_" + sound, takes.size())]
	p.pitch_scale = pitch * _dice.randf_range(0.93, 1.07)
	p.volume_db = db + _dice.randf_range(-1.5, 1.0)
	p.max_db = 6.0
	p.bus = bus
	p.position = pos
	p.play()

## Voss is no street thug: his throne has a field round it, his arms are steel, and what gets through lands on plate.
func _on_boss(id: String, pos: Vector3) -> String:
	if not _boss_within(pos, 1.0):
		return id
	if id == "shield_clang":
		return "force_hit" if int(_boss.get("phase")) == 1 else "armor_guard"
	var combat := get_tree().get_first_node_in_group(&"combat")
	var swing: Variant = combat.get("_swing_left") if combat else null
	return "armor_hit" if swing is float and float(swing) > 0.0 else id

func _boss_within(pos: Vector3, reach: float) -> bool:
	if _live != "boss" and _track != "boss":
		return false
	_baron()
	return _boss != null and _boss.global_position.distance_to(pos) <= reach

func _dip_now() -> void:
	_dip_at = _clock
	_dip_left = DIP_HOLD

## Is this one to wait until the blow has been heard?
func _hold_back(id: String) -> bool:
	return _gap > 0.0 and not BLOWS.has(id) and not WITH_BLOW.has(id) and not id.begins_with("ui_") and not id.begins_with("comms_")

## Is this blow the first of its fight?
func _opens(id: String) -> bool:
	return BLOWS.has(id) and G.state == "play" and _clock - _blow_at > FIRST_AFTER

func _note_blow(id: String) -> void:
	if not BLOWS.has(id) or G.state != "play":
		return
	if _opens(id):
		_first_at = _clock
	_blow_at = _clock
	_blows += 1
	if id.begins_with("armor_") or id == "force_hit":
		_armor_at = _clock
	if id.begins_with("punch_") or id == "iron_body" or id.begins_with("armor_") or id == "force_hit" or id == "ko":
		_body_at = _clock
	_gap = maxf(_gap, BLOWS[id])

func _update_later(dt: float) -> void:
	_gap = maxf(0.0, _gap - dt)
	for i in range(_later.size() - 1, -1, -1):
		_later[i][0] = float(_later[i][0]) - dt
	var due := _later.filter(func(l: Array) -> bool: return float(l[0]) <= 0.0)
	_later = _later.filter(func(l: Array) -> bool: return float(l[0]) > 0.0)
	for l: Array in due:
		if G.state == "play":
			callv(l[1], l[2])

func _begin_fall(volume_db: float) -> void:
	_fall_t = 0.0
	_fall_db = volume_db
	_board_fell = 0.0
	_board_drops = 0
	duck(BIG_HITS["bail"])
	if _rider == null or not is_instance_valid(_rider):
		_rider = get_tree().root.find_child("RiderVisual", true, false)
	_maybe("bail")

## The fall as the rider shows it: the body on the frame he hits, hands and cloth round it, and the board wherever it comes down.
func _update_fall(dt: float) -> void:
	if _fall_t < 0.0:
		return
	var before := _fall_t
	_fall_t += dt
	var faller: Variant = _rider.get("_faller") if _rider != null and is_instance_valid(_rider) else null
	var hit: Variant = (faller as Object).get("hit") if faller is Object else null
	if before < FALL_LATEST and (hit is float and float(hit) > 0.5 and _fall_t > 0.08 or _fall_t >= FALL_LATEST):
		var kind := str(_rider.get("_fall")) if _rider != null and is_instance_valid(_rider) else ""
		for row: Array in FALLS.get(kind, FALLS["hip"]):
			_later.append([maxf(0.001, float(row[0]) + 0.02), "play", [row[1], _fall_db + float(row[2])]])
		_fall_t = maxf(_fall_t, FALL_LATEST)
	var loose: Variant = _rider.get("_board_vel") if _rider != null and is_instance_valid(_rider) else null
	if loose is Vector3:
		var fell := -(loose as Vector3).y
		if _board_fell > 0.9 and fell < _board_fell * 0.6 and _board_drops < 4:
			var where: Transform3D = _rider.get("_board_loose")
			play_at("board_drop", where.origin, _fall_db + clampf((_board_fell - 3.5) * 2.0, -9.0, 3.0) - 2.5 * _board_drops)
			_board_drops += 1
		_board_fell = fell
	elif before < 0.3 and _fall_t >= 0.3:
		play("board_drop", _fall_db - 3.0)
	if _fall_t > 1.6:
		_fall_t = -1.0

func _maybe(kind: String) -> void:
	if _dice.randf() < float(HERO[kind][0]):
		effort(kind)

## A short sound out of the hero himself; kinds are the keys of HERO. False when he keeps quiet.
func effort(kind: String) -> bool:
	var takes: Array = _efforts.get(kind, [])
	if takes.is_empty() or G.state == "title" or (_voice_left > 0.0 and _voice.bus == &"VoiceNear"):
		return false
	if _talking() and not HERO_FIRST.has(kind): # somebody else has the word: only pain gets out, and quietly
		return false
	var first := HERO_FIRST.has(kind) and not HERO_FIRST.has(_effort_kind)
	if _clock - float(_effort_at.get(kind, -99.0)) < float(HERO[kind][1]) or (not first and _clock < _effort_until):
		return false
	if not HERO_FIRST.has(kind) and (_clock < _effort_until + HERO_REST or kind == _effort_kind and _clock < _effort_until + 3.0 * HERO_REST):
		return false # rare, and never the same kind of sound twice running
	_effort_at[kind] = _clock
	_effort_kind = kind
	var before := _effort.stream.get_length() if _effort.stream else 0.0
	_effort.stream = takes[_next_take("hero_" + kind, takes.size())]
	if is_equal_approx(_effort.stream.get_length(), before): # one recording may serve two kinds: not the same one twice running
		_effort.stream = takes[_next_take("hero_" + kind, takes.size())]
	_effort_until = _clock + _effort.stream.get_length() + HERO_SPACE
	_effort.volume_db = HERO_TRIM_DB + (minf(float(HERO_DB.get(kind, 0.0)), 0.0) + HERO_UNDER_DB if _talking() else float(HERO_DB.get(kind, 0.0)))
	_effort.pitch_scale = 1.0 # his own voice, at his own pace
	_effort.play()
	return true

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
	if id == "rain":
		_rain_vol = volume_linear

## Copying a long sound to make it go round costs up to 10 ms: _ready() does it for all of them.
func _make_loop(id: String, pitch := 1.0) -> void:
	var stream := resolve(id)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = _looped(stream)
	p.bus = &"Ambient" if AMBIENT.has(id) else _loop_bus(id)
	p.volume_db = -80.0
	add_child(p)
	_loops[id] = {"player": p, "vol": 0.0, "pitch": pitch, "target": 0.0, "target_pitch": pitch}

func _drive_loop(id: String, volume_linear: float, pitch: float) -> void:
	if not _loops.has(id):
		if volume_linear <= 0.0:
			return
		_make_loop(id, pitch)
	var entry: Dictionary = _loops.get(id, {})
	if entry.is_empty():
		return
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
		_music[_music_cur].bus = &"MusicOut" # the old track opens into a big room
		_rise_due = int(ENERGY.get(track, 0)) > int(ENERGY.get(_live, 0))
	else:
		_change_in = -1.0
		_switch_track(track)

## Starting three oggs somewhere in a song costs 4 to 8 ms. The band for a fight is therefore started in a quiet moment, held at its
## first note, and only let go when the fight begins.
func _prime(dt: float) -> void:
	var idle := _music[1 - _music_cur]
	var calm := G.state == "play" and _change_in < 0.0 and _live != "" and not _fighting() and _music_gain[1 - _music_cur] <= 0.0
	_calm_for = _calm_for + dt if calm else 0.0
	var next := "cruise" if _live == "chase" else "chase"
	if _calm_for < 3.0 or _primed == next or _live == "boss":
		return
	idle.stop()
	idle.stream = _layered(next)
	if idle.stream == null:
		return
	idle.volume_db = -80.0
	idle.play((BEATS.CUES[next] as Vector3).z)
	idle.stream_paused = true # after play(), or it runs on
	_primed = next

func _switch_track(track: String) -> void:
	var before := _live
	_live = track
	var up: bool = int(ENERGY.get(track, 0)) > int(ENERGY.get(before, 0))
	var from_music := not before.is_empty() and _music[_music_cur].playing
	_music_cur = 1 - _music_cur
	var p := _music[_music_cur]
	var primed := from_music and track != "" and _primed == track
	_primed = ""
	if not primed:
		p.stop()
		p.stream = _layered(track)
	p.stream_paused = false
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
	_drums_on = _energy_goal() > 0.5
	_layer_db = [0.0, 0.0, 0.0]
	_set_layers(1.0)
	_music_at = cue.z if from_music else maxf(cue.x - 0.05, 0.0)
	if not primed:
		p.play(_music_at)
	_heard = -1.0 # another song, another place
	_song_at = -99.0
	if from_music and up:
		play("turn_hit", 0.0)

## Bed, bass and drums as one stream, so they cannot drift.
func _layered(track: String) -> AudioStreamSynchronized:
	if track.is_empty() or not BEATS.CUES.has(track):
		return null
	if _tracks.has(track):
		return _tracks[track]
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
	_tracks[track] = out
	return out

func _tempo(track: String) -> float:
	return (BEATS.TRACKS[track] as Vector2).x

## The first downbeat, in beats after the first beat.
func _downbeat(track: String) -> float:
	return ((BEATS.CUES[track] as Vector3).x - (BEATS.TRACKS[track] as Vector2).y) * _tempo(track) / 60.0

var _voices: Dictionary = {} ## path -> stream: every line, 14 MB. Read when it was to be said, one cost up to 10 ms of a fight
var _voices_asked: PackedStringArray = []

## Asks for all lines on the loader's own threads. _process() takes them in, a few a frame.
func _ask_voices() -> void:
	if DisplayServer.get_name() == "headless": # its stand-in renderer is not safe beside loader threads
		return
	for file in ResourceLoader.list_directory(VO_DIR):
		if file.ends_with(".mp3") and ResourceLoader.load_threaded_request(VO_DIR + file) == OK:
			_voices_asked.append(VO_DIR + file)

func _take_voices() -> void:
	for i in mini(4, _voices_asked.size()):
		var path := _voices_asked[-1]
		var how := ResourceLoader.load_threaded_get_status(path)
		if how == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		if how == ResourceLoader.THREAD_LOAD_LOADED:
			_voices[path] = ResourceLoader.load_threaded_get(path)
		_voices_asked.remove_at(_voices_asked.size() - 1)

## Plays a voice line and returns its length in seconds plus any wait, 0 when it is missing or dropped.
## Give pos for someone who is shouting from a place; radio speakers ignore it.
## Whoever shows the words passes shown: it is called with the line's length on the frame the line starts, and never for a
## line that is dropped. So text and voice stay together however long a line waits.
## One mouth at a time. priority: 0 gang bark, 1 banter and one-liners, 2 coaching and warnings, 3 story and speeches.
## A higher level fades a lower one out. Behind an equal or higher one a line waits a moment, then is dropped; level 3 waits
## longer, but never more than LATE. Orders are never dropped and never sit out the pause: they fade out idle talk at once.
func say(line_id: String, pos := Vector3.INF, priority := 1, shown := Callable()) -> float:
	var path := VO_DIR + line_id + ".mp3"
	if not recorded(line_id):
		return 0.0
	var stream := (_voices[path] if _voices.has(path) else load(path)) as AudioStream
	if stream == null:
		return 0.0
	var level := clampi(maxi(priority, _rank(line_id)), 0, 3)
	if level <= 1 and is_stale(line_id):
		return 0.0
	var line := {"id": line_id, "stream": stream, "pos": pos, "level": level, "waited": 0.0, "late": 0.0, "shown": shown}
	var order := _is_hint(line_id)
	var pauses := _pauses(line_id, level)
	var held := _hint_quiet if pauses else 0.0
	var first := _lines_waiting.is_empty() or order and not _lines_waiting.any(func(l: Dictionary) -> bool: return _is_hint(l["id"]))
	if not _talking() and first and not _hushed() and held <= 0.0:
		return _start_line(line)
	if _talking() and (level > _level or order and not _ordered and _level < 3):
		if _cut_left < 0.0:
			_cut_left = CUT_FADE
		_lines_waiting = _lines_waiting.filter(func(l: Dictionary) -> bool: return _is_hint(l["id"]) or int(l["level"]) >= level)
		_lines_waiting.append(line)
		return stream.get_length() + CUT_FADE
	var ahead := maxf(_voice_left, _shout_left)
	if _talking() and _ordered and pauses:
		held = HINT_GAP
	for l: Dictionary in _lines_waiting:
		if int(l["level"]) >= level:
			ahead += (l["stream"] as AudioStream).get_length()
	if not order and (ahead > float(PATIENCE[level]) or ahead + held > LATE or level == 0 and _hushed()):
		return 0.0
	if order: # one order waits at a time, the newest: by then the older one is wrong
		drop_orders()
	_lines_waiting.append(line)
	return ahead + held + stream.get_length()

## The pause after an order is the radio's: chatter and warnings of theirs that are no order themselves. The street, the
## hero and the story do not wait for it.
func _pauses(line_id: String, level: int) -> bool:
	return not _is_hint(line_id) and level < 3 and ON_COMMS.has(str(_speakers.get(line_id, "")))

## Orders still waiting their turn are forgotten, words and all.
func drop_orders() -> void:
	_lines_waiting = _lines_waiting.filter(func(l: Dictionary) -> bool: return not _is_hint(l["id"]))

## The step he talked about is over (failed, won, restarted): the running line gives way and none of the waiting ones comes.
func cut_lines() -> void:
	_lines_waiting.clear()
	if _talking() and _cut_left < 0.0:
		_cut_left = CUT_FADE

func recorded(line_id: String) -> bool:
	return not line_id.is_empty() and ResourceLoader.exists(VO_DIR + line_id + ".mp3")

## The words are on the screen already, sent by somebody who does not ask first: she says them now, over whatever runs.
func _say_now(line_id: String) -> void:
	if not recorded(line_id):
		return
	_voice.stop()
	_voice_3d.stop()
	_shout_left = 0.0
	_voice_left = 0.0
	_lines_waiting = _lines_waiting.filter(func(l: Dictionary) -> bool: return l["id"] != line_id)
	var path := VO_DIR + line_id + ".mp3"
	_start_line({"id": line_id, "stream": _voices[path] if _voices.has(path) else load(path), "pos": Vector3.INF, "level": 2})

func _is_hint(line_id: String) -> bool:
	return Array(ORDERS).any(func(start: String) -> bool: return line_id.begins_with(start))

## The line of these to say now: one nobody has heard yet, else the one longest unsaid. "" when all of them were said lately:
## then nobody says anything, which is better than hearing it again.
func pick_line(ids: Array) -> String:
	var why: Variant = G.player.get("bail_reason") if G.player != null and is_instance_valid(G.player) else null
	if why is String and (why == "hit" or _clock - _hurt_at < 1.5) and ids.any(func(id: String) -> bool: return id.begins_with("bail_")):
		ids = ids.filter(func(id: String) -> bool: return FIGHT_DOWN.has(id)) # none of them left: silence
	var fresh: Array = ids.filter(func(id: String) -> bool: return ResourceLoader.exists(VO_DIR + id + ".mp3") and _clock - float(_said.get(id, -SAY_AGAIN)) >= SAY_AGAIN)
	if fresh.is_empty():
		fresh = ids.filter(func(id: String) -> bool: return Array(NEWS).any(func(start: String) -> bool: return id.begins_with(start)) and _clock - float(_said.get(id, -NEWS_AGAIN)) >= NEWS_AGAIN and ResourceLoader.exists(VO_DIR + id + ".mp3"))
	if fresh.is_empty():
		return ""
	var unheard: Array = fresh.filter(func(id: String) -> bool: return not _said.has(id))
	if not unheard.is_empty():
		return unheard[_dice.randi() % unheard.size()]
	fresh.sort_custom(func(a: String, b: String) -> bool: return float(_said[a]) < float(_said[b]))
	return fresh[0]

## A one-liner he has heard within the last ten minutes.
func is_stale(line_id: String) -> bool:
	return _said.has(line_id) and _clock - float(_said[line_id]) < SAY_AGAIN and Array(CHATTER).any(func(start: String) -> bool: return line_id.begins_with(start))

## Would a line of this level be heard right now? True when nobody talks, or only someone it may cut.
func voice_free(priority: int = 0) -> bool:
	if _talking() and _level >= priority:
		return false
	return not _lines_waiting.any(func(l: Dictionary) -> bool: return int(l["level"]) >= priority)

## Right after a blast.
func _hushed() -> bool:
	return _clock - _blast_at < BLAST_HUSH or _dip_left > 0.0

func _talking() -> bool:
	return _voice_left > 0.0 or _shout_left > 0.0

## What a line is worth when the caller does not say.
func _rank(line_id: String) -> int:
	for start: String in RANKS:
		if line_id.begins_with(start):
			return RANKS[start]
	return 0

func _start_line(line: Dictionary) -> float:
	var stream: AudioStream = line["stream"]
	var pos: Vector3 = line["pos"]
	var speaker: String = "DELLA" if RADIO_TIPS.values().has(line["id"]) else ("RAZORBACK" if BARKS.values().has(line["id"]) else str(_speakers.get(line["id"], "")))
	_level = line["level"]
	_speaker = speaker
	_line = line["id"]
	_ordered = _is_hint(line["id"])
	_said[line["id"]] = _clock
	_set_presence(speaker == "VOSS")
	_set_arena(speaker)
	_cut_left = -1.0
	_voice.volume_db = BARON_TRIM_DB if speaker == "VOSS" else 0.0
	_voice_3d.volume_db = SPEECH_LIFT_DB if int(line["level"]) == 3 else (SHOUT_DB if speaker == "RAZORBACK" else 0.0)
	var length := stream.get_length()
	var shown: Callable = line.get("shown", Callable())
	if shown.is_valid(): # the words go up in this frame, the voice within COMMS_LEAD of it
		shown.call(length)
	if not pos.is_finite() and IN_WORLD.has(speaker):
		pos = _mouth_of(speaker)
	if pos.is_finite() and not ON_COMMS.has(speaker):
		_voice_3d.stream = stream
		_voice_3d.position = pos
		_voice_3d.max_db = SHOUT_MOST_DB if speaker == "RAZORBACK" else 6.0
		var world := AudioServer.get_bus_index(&"VoiceWorld")
		if world >= 0 and AudioServer.get_bus_effect_count(world) > 1:
			(AudioServer.get_bus_effect(world, 1) as AudioEffectReverb).wet = SHOUT_ROOM if speaker == "RAZORBACK" else (BARON_ROOM if speaker == "VOSS" else 0.5 + 0.6 * _space_now[2])
		_voice_3d.play()
		_shout_left = length
		return length
	_on_comms = ON_COMMS.has(speaker) or speaker == "VOSS" # out of earshot he is on the loudspeakers
	_comms_in = -1.0
	_voice_left = length
	_voice.stream = stream
	if _on_comms:
		_voice.bus = &"VoiceComms"
		_comms_in = COMMS_LEAD
		_voice_left += COMMS_LEAD
		play("comms_open", 4.0)
	else:
		_voice.bus = &"VoiceWorld" if IN_WORLD.has(speaker) else &"VoiceNear"
		if _voice.bus == &"VoiceNear":
			_effort.stop() # one mouth
			_effort_until = -99.0
		_voice.play()
	return _voice_left

## The Baron's own strip on the voice bus: less chest, more teeth. Off for everybody else.
func _set_presence(on: bool) -> void:
	var bus := AudioServer.get_bus_index(&"Voice")
	if bus >= 0 and AudioServer.get_bus_effect_count(bus) > 2:
		AudioServer.set_bus_effect_enabled(bus, 2, on)
	bus = AudioServer.get_bus_index(&"VoiceWorld")
	if bus >= 0 and AudioServer.get_bus_effect_count(bus) > 1:
		(AudioServer.get_bus_effect(bus, 1) as AudioEffectReverb).wet = BARON_ROOM if on else 0.5 + 0.6 * _space_now[2]

## Voss speaks over a stadium's loudspeakers: slaps off the far stands and a short wet tail, each well under the words.
## ShoeMoney, answering him in there, gets the same place, drier. Everybody else: off. [tap 1 dB, tap 2 dB, reverb wet]
const PA: Dictionary = {"VOSS": [-13.0, -18.0, 0.13], "SHOEMONEY": [-19.0, -25.0, 0.06]}

func _set_arena(speaker: String) -> void:
	var bus := AudioServer.get_bus_index(&"Voice")
	if bus < 0 or AudioServer.get_bus_effect_count(bus) < 5:
		return
	var on := speaker == "VOSS" or speaker == "SHOEMONEY" and (_track == "boss" or _live == "boss")
	AudioServer.set_bus_effect_enabled(bus, 3, on)
	AudioServer.set_bus_effect_enabled(bus, 4, on)
	if on:
		var how: Array = PA[speaker]
		var echo := AudioServer.get_bus_effect(bus, 3) as AudioEffectDelay
		echo.tap1_level_db = how[0]
		echo.tap2_level_db = how[1]
		(AudioServer.get_bus_effect(bus, 4) as AudioEffectReverb).wet = how[2]

## Fades the line that was cut, drops what has waited too long, and gives the word to the next one: highest level, then first come.
func _update_speech(dt: float) -> void:
	_dip_left = maxf(0.0, _dip_left - dt) # here, with the other things that hold a line back
	if _cut_left >= 0.0:
		_cut_left -= dt
		var level_db := linear_to_db(clampf(_cut_left / CUT_FADE, SILENCE, 1.0))
		_voice.volume_db = minf(_voice.volume_db, level_db) # from where it was, never up
		_voice_3d.volume_db = minf(_voice_3d.volume_db, level_db)
		if _cut_left < 0.0:
			_voice.stop()
			_voice_3d.stop()
			if _on_comms and _voice_left > 0.0:
				play("comms_close", 3.0)
			_comms_in = -1.0
			_voice_left = 0.0
			_shout_left = 0.0
	_hint_quiet = HINT_GAP if _ordered and _talking() else maxf(0.0, _hint_quiet - dt)
	if _lines_waiting.is_empty():
		return
	for l: Dictionary in _lines_waiting:
		l["late"] = float(l["late"]) + dt
		if _talking() or _hint_quiet <= 0.0 or not _pauses(l["id"], l["level"]): # sitting out the pause is not the line's own impatience
			l["waited"] = float(l["waited"]) + dt
	_lines_waiting = _lines_waiting.filter(func(l: Dictionary) -> bool: return _is_hint(l["id"]) or float(l["late"]) <= LATE and float(l["waited"]) <= float(PATIENCE[int(l["level"])]) + CUT_FADE)
	if _talking() or _hushed():
		return
	var ready := _lines_waiting.filter(func(l: Dictionary) -> bool: return _hint_quiet <= 0.0 or not _pauses(l["id"], l["level"]))
	if ready.is_empty():
		return
	var next: Dictionary = ready[0]
	for l: Dictionary in ready: # the higher level, and between equals the order
		if int(l["level"]) > int(next["level"]) or int(l["level"]) == int(next["level"]) and _is_hint(l["id"]) and not _is_hint(next["id"]):
			next = l
	_lines_waiting.erase(next)
	_start_line(next)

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

## A crowd: "gasp" | "cheer" | "whoa" | "boo". Positional when pos is given. mood 0 polite .. 1 beside themselves; without
## it the crowd warms up by itself, shout by shout. Voices first, then hands, then whistles.
func react(kind: String, pos := Vector3.INF, mood := -1.0) -> void:
	_crowd_heat = minf(1.0, _crowd_heat + CROWD_WARM)
	var m := clampf(mood if mood >= 0.0 else _crowd_heat, 0.0, 1.0)
	_crowd_part("crowd_" + kind, pos, lerpf(-4.0, 2.0, m), 0.0)
	if kind == "cheer" and m >= 0.25 or kind == "whoa" and m >= 0.6:
		_crowd_part("crowd_claps", pos, lerpf(-6.0, 2.0, m), 0.15)
	if kind == "cheer" and m >= 0.55 or kind == "boo" and m >= 0.3:
		_crowd_part("crowd_whistle", pos, lerpf(-6.0, 0.0, m), 0.3)
	if kind == "cheer" and m >= 0.75:
		_crowd_part("crowd_whoa", pos, 0.0, 0.1)

func _crowd_part(id: String, pos: Vector3, db: float, delay: float) -> void:
	var call_: Array = ["play_at", [id, pos, 2.0 + db]] if pos.is_finite() else ["play", [id, -6.0 + db]]
	if delay > 0.0 and G.state == "play":
		_later.append([delay, call_[0], call_[1]])
	else:
		callv(call_[0], call_[1])

## Call on a lightning flash; the rumble arrives after the delay.
func thunder(delay := -1.0) -> void:
	_thunder_in.append(delay if delay >= 0.0 else _dice.randf_range(0.5, 2.2))

## Tempo of the current track, 0 without one.
func bpm() -> float:
	return _tempo(_live) if BEATS.TRACKS.has(_live) else 0.0

## Position inside the current beat, 0 on the beat rising to 1.
func beat_phase() -> float:
	return fposmod(_beats_elapsed(), 1.0)

## Beats since the first one in the track; restarts when the track loops.
func beat_index() -> int:
	return int(floorf(_beats_elapsed()))

var _heard := -1.0 ## place in the song after the last mix
var _heard_usec := 0
var _song_at := -99.0 ## the same, running evenly
var _song_usec := 0
var _latency := 0.0 ## asked for once: the answer costs a wait for the audio thread

func _beats_elapsed() -> float:
	var m := _music[_music_cur]
	if not m.playing or not BEATS.TRACKS.has(_live):
		return 0.0
	var grid: Vector2 = BEATS.TRACKS[_live]
	var at := _music_at
	if fixed_step <= 0.0:
		# get_time_since_last_mix() and get_output_latency() wait for the audio thread to finish its mix: up to 15 ms of a frame.
		# The place in the song moves on once a mix; between two mixes our own clock runs.
		var heard := m.get_playback_position()
		var now := Time.get_ticks_usec()
		if heard != _heard:
			_heard = heard
			_heard_usec = now
		var reading := heard + minf((now - _heard_usec) / 1000000.0, 0.2)
		# A late mix makes the reading jump to and fro by 30 ms and more. So the song runs on our clock and is only steered by it.
		var ran := (now - _song_usec) / 1000000.0
		_song_usec = now
		var off := reading - _song_at - ran
		_song_at = reading if absf(off) > CLOCK_LOST or ran > 0.5 else _song_at + ran + clampf(off * 0.08, -0.5 * ran, 0.5 * ran)
		at = _song_at - _latency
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

## Godot 4.7.2 frees a player's old volume one to two frames after it was changed, even while the mixer's thread still reads it. A thread
## that is pushed off its processor for that long wakes up to freed memory and the game dies: seen where frames take a millisecond or two.
## Lock and unlock lets the mix at hand finish first. It can cost a frame a few ms, so frames too long for that hiccup go without.
const QUICK_FRAME_USEC := 8000
var mixer_waits := 0

func _let_mixer_finish(frame_usec: int) -> void:
	if frame_usec < QUICK_FRAME_USEC:
		AudioServer.lock()
		AudioServer.unlock() # at once: a Mac plays silence while this is held
		mixer_waits += 1

## Every volume given to a playing player is such a change, the same volume too. Under a tenth of a dB nobody hears it.
func _set_level(p: AudioStreamPlayer, db: float) -> void:
	if absf(p.volume_db - db) >= 0.1:
		p.volume_db = db

func _process(_delta: float) -> void:
	_let_mixer_finish(Time.get_ticks_usec() - _last_usec)
	if not _voices_asked.is_empty():
		_take_voices()
	# Real time, so hit-stop and slow motion do not stall fades.
	var now := Time.get_ticks_usec()
	var dt := minf((now - _last_usec) / 1000000.0, 0.1)
	if fixed_step > 0.0: # a movie is written slower or faster than it plays, so only game time matches its sound
		dt = fixed_step
	_clock += dt
	_music_at += dt
	_last_usec = now
	var halted: bool = G.state == "pause" or G.state == "shop"
	_sense(dt)
	_load = maxf(0.0, _load - dt * CROWD_DECAY * maxf(_load, 0.35))
	_update_roll(dt, halted)
	_update_hurt(dt)
	_update_later(dt)
	_update_fall(dt)
	_order = move_toward(_order, 1.0 if _ordered and _voice_left > 0.0 else 0.0, dt * (12.0 if _voice_left > 0.0 else 3.0))
	_update_grind(dt)
	_update_rain(dt)
	_update_traffic(dt)
	_update_space(dt)
	_update_music(dt)
	_update_wall(dt)
	_prime(dt)
	for i in range(_thunder_in.size() - 1, -1, -1):
		_thunder_in[i] -= dt
		if _thunder_in[i] <= 0.0:
			_thunder_in.remove_at(i)
			play("thunder", _dice.randf_range(-6.0, 0.0))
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
		_set_level(p, linear_to_db(maxf(vol, SILENCE)) + float(LOOP_TRIM_DB.get(id, 0.0)) + (AIR_WIND_DB * _air + 0.8 * _film_db if id == "wind" else 0.0) + (_rain_db if id.begins_with("rain") else 0.0))
		p.pitch_scale = pitch * (_doppler if id == "engine" else 1.0)
		if not p.playing and target > 0.0:
			p.play(_dice.randf() * p.stream.get_length())
	if _comms_in >= 0.0:
		_comms_in -= dt
		if _comms_in < 0.0:
			_voice.play()
	if _voice_left > 0.0:
		_voice_left -= dt
		if _comms_in < 0.0 and not _voice.playing and not _voice.stream_paused and _cut_left < 0.0: # his last word is out, or somebody stopped him: no carrier without a voice
			_voice_left = 0.0
		if _voice_left <= 0.0:
			_voice_left = 0.0
			if _on_comms:
				play("comms_close", 3.0)
	_drive_loop("comms_bed", 0.9 if _on_comms and _voice_left > 0.0 else 0.0, 1.0)
	_shout_left = maxf(0.0, _shout_left - dt)
	_update_speech(dt)
	_first = move_toward(_first, 1.0 if _clock - _first_at < FIRST_HOLD else 0.0, dt * (20.0 if _clock - _first_at < FIRST_HOLD else 3.0))
	if _speaker == "RAZORBACK" and _shout_left > 0.0 and _cut_left < 0.0:
		_voice_3d.volume_db = SHOUT_DB + FIRST_SHOUT_DB * _first
	_duck = move_toward(_duck, ((DUCK_DB if _on_comms else DUCK_NEAR_DB) if _voice_left > 0.0 else (DUCK_DB if _shout_left > 0.0 else 0.0)) * (SPEECH_DUCK if _level == 3 or _ordered else 1.0), dt * (70.0 if _talking() else 8.0))
	var over := TALK_MUSIC_SHARE # on the boss track they talk all the way through: there the share is the boss's own
	if _live == "boss":
		over = BOSS_UNDER if _speaker != "VOSS" and _speaker != "SHOEMONEY" else BOSS_SPEECH
	var share := maxf(_duck * over, TALK_MUSIC_MOST_DB) if _talking() else 0.0
	if _talking() and _live != "boss" and (_level == 3 or _on_comms and _voice_left > 0.0): # on the boss track the share above stands
		share = minf(share, RADIO_MUSIC_DB)
	_talk_hold = TALK_HOLD if _talking() else maxf(0.0, _talk_hold - dt)
	if share < _talk_music or _talk_hold <= 0.0:
		_talk_music = move_toward(_talk_music, share, dt * (TALK_DOWN if share < _talk_music else TALK_UP))
	_update_talk_eq(dt)
	_dip = move_toward(_dip, 1.0 if _dip_left > 0.0 else 0.0, dt * (25.0 if _dip_left > 0.0 else 6.0))
	_crowd_heat = maxf(0.0, _crowd_heat - dt * CROWD_COOL)
	var out_loud := _voice_left > 0.0 and not _on_comms and _voice.bus == &"VoiceNear"
	_street = move_toward(_street, STREET_DUCK if out_loud else 1.0, dt * (8.0 if out_loud else 2.0))
	_hit_duck = move_toward(_hit_duck, 0.0, dt * (BLAST_RECOVERY_DB if _clock - _blast_at < 1.6 else HIT_RECOVERY_DB))
	for i in 2:
		var m := _music[i]
		var goal := 1.0 if i == _music_cur else 0.0
		_music_gain[i] = move_toward(_music_gain[i], goal, dt / _fade_in[i])
		if not m.playing or goal == 0.0 and _primed != "":
			continue
		if goal == 0.0 and _music_gain[i] <= 0.0:
			m.stop()
		else:
			# Equal-power curve keeps the crossfade from dipping.
			_set_level(m, linear_to_db(maxf(sin(_music_gain[i] * PI * 0.5), SILENCE)))
	_apply_volumes()

func _apply_volumes() -> void:
	var sfx: float = G.settings.get("sfx", 0.9)
	var mus: float = G.settings.get("music", 0.7)
	var voice: float = G.settings.get("voice", 1.0)
	var under := minf(_duck / DUCK_DB, 1.9)
	var calm := 1.0 - smoothstep(0.3, 0.95, _intensity_now)
	var thin := lerpf(DUCK_THIN, 1.0, smoothstep(0.4, 0.9, _intensity_now))
	var menu := G.state == "title" and _live != "" or G.state == "pause" or G.state == "shop"
	var fight := G.state == "play" or G.state == "pause" or G.state == "shop" # a menu keeps the level it found
	# No track of ours: the intro plays its own score on this bus, at its own level.
	_set_bus(&"Music", mus, float(MUSIC_LEVEL_DB.get(_live, 0.0)) + (_lift_db if _live != "" else 0.0) + (MUFFLE_LIFT_DB if menu and G.state != "title" else 0.0) + (CALM_DROP_DB * calm + (THIN_LIFT_DB * (1.0 - _after) if not _drums_on else 0.0) if _live != "" and G.state != "title" else 0.0) + AFTER_DB * _after + FIRST_MUSIC_DB * _first + (FIGHT_LIFT_DB * smoothstep(0.95, 1.0, _intensity_now) if fight else 0.0) + minf(minf(_talk_music * thin, AIR_MUSIC_DB * _air * (0.5 if _fighting() else 1.0)), _hit_duck) + 0.35 * maxf(_talk_music * thin, _hit_duck) + ORDER_MUSIC_DB * _order + (GAP_MUSIC_DB if _gap > 0.0 else 0.0) + DIP_DB * _dip)
	var hush := GAP_DB if _gap > 0.0 else 0.0
	_set_bus(&"Sfx", sfx, DUCK_SFX_DB * under * _street + ORDER_FIGHT_DB * _order)
	_set_bus(&"Ambient", sfx, 2.0 * DUCK_SFX_DB * under * _street + 0.5 * DIP_DB * _dip + lerpf(FIGHT_WORLD_DB, CALM_WORLD_DB, calm) + AIR_WORLD_DB * _air + 0.7 * hush - (6.0 if _space == "warehouse" else 0.0) + (MENU_WORLD_DB if menu else 0.0) + FIRST_MUSIC_DB * _first)
	_set_bus(&"Ui", sfx, 0.0)
	_board_db = move_toward(_board_db, CHASE_BOARD_DB if int(ENERGY.get(_live, 0)) >= 3 else 0.0, 0.1)
	_set_bus(&"Grind", 1.0, hush + DUCK_GRIND_DB * under + GRIND_HELD_DB * smoothstep(GRIND_HELD.x, GRIND_HELD.y, _grind_time))
	_set_bus(&"Roll", 1.0, hush + _board_db + lerpf(FIGHT_ROLL_DB, CALM_ROLL_DB, calm) + _roll_db + _film_db)
	_set_bus(&"Cues", 1.0, DUCK_CUES_DB * under + hush)
	_set_bus(&"Combat", 1.0, DUCK_COMBAT_DB * under + COMBAT_TRIM_DB + 0.5 * ORDER_FIGHT_DB * _order)
	_set_bus(&"Blows", 1.0, DUCK_COMBAT_DB * under + COMBAT_TRIM_DB + 0.5 * ORDER_FIGHT_DB * _order)
	_set_bus(&"Voice", voice, VOICE_TRIM_DB + ORDER_VOICE_DB * _order + 0.75 * DIP_DB * _dip)

## Opens the middle of the music for whoever speaks, and the bass as well for the Baron.
func _update_talk_eq(dt: float) -> void:
	var talking := _talking() and G.state != "title"
	var goal: Array[float] = BARON_EQ if _speaker == "VOSS" else TALK_EQ
	var bus := AudioServer.get_bus_index(&"Music")
	if bus < 0 or AudioServer.get_bus_effect_count(bus) < 2:
		return
	var eq := AudioServer.get_bus_effect(bus, 1) as AudioEffectEQ6
	var open := true
	_dent = move_toward(_dent, 0.0, dt * 22.0)
	for i in goal.size():
		var target: float = goal[i] * lerpf(EQ_THIN, 1.0, smoothstep(0.4, 0.9, _intensity_now)) if talking else 0.0
		if _talk_eq[i] != target:
			_talk_eq[i] = move_toward(_talk_eq[i], target, dt * (32.0 if talking else 14.0))
			eq.set_band_gain_db(i, _talk_eq[i])
		if (i == 2 or i == 3) and (_dent < 0.0 or _dented): # and where a blow has its body and its snap
			eq.set_band_gain_db(i, minf(_talk_eq[i], _dent * (1.0 if i == 2 else 0.7)))
			if i == 3:
				_dented = _dent < 0.0
		open = open and _talk_eq[i] == 0.0 and _dent == 0.0
	if AudioServer.is_bus_effect_enabled(bus, 1) == open:
		AudioServer.set_bus_effect_enabled(bus, 1, not open)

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
	var want := _muffle_requested or _overclocked or paused
	var filter := AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter
	if want and not AudioServer.is_bus_effect_enabled(bus, 0):
		filter.cutoff_hz = 16000.0 # it closes from open, _update_wall() sweeps it
		_wall = 0.0
	AudioServer.set_bus_effect_enabled(bus, 0, want)

## Overclock only takes the shine off: muffled like a pause, the track shrank to a rumble in the best seconds of a fight.
func _update_wall(dt: float) -> void:
	var bus := AudioServer.get_bus_index(&"Music")
	var paused: bool = G.state == "pause" or G.state == "shop"
	if bus < 0 or AudioServer.get_bus_effect_count(bus) == 0 or not (_muffle_requested or _overclocked or paused):
		_wall = 0.0
		return
	_wall = move_toward(_wall, 1.0, dt * MUFFLE_SWEEP)
	var to := OVERCLOCK_HZ if _overclocked and not paused else MUFFLE_HZ
	(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = 16000.0 * pow(to / 16000.0, _wall)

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
	var dir := BOUGHT_DIR if ResourceLoader.exists(BOUGHT_DIR + id + ".wav") or ResourceLoader.exists(BOUGHT_DIR + id + "_1.wav") else SFX_DIR
	if dir == SFX_DIR and STAND_IN.has(id):
		_streams[id] = _variants(STAND_IN[id])
		return
	var list: Array = []
	for i in 13:
		var stem := id if i == 0 else "%s_%d" % [id, i]
		var path := dir + stem + ".wav"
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
	var i := _next_take(id, list.size())
	if BIG_HITS.has(id):
		duck(BIG_HITS[id])
	_dent = minf(_dent, float(DENT.get(id, 0.0)))
	return list[i] as AudioStream

## Any take but the ones heard last: half of them wait, so that five takes never sound like two.
func _next_take(id: String, count: int) -> int:
	if count < 2:
		return 0
	var heard: Array = _taken.get(id, [])
	var free: Array = range(count).filter(func(i: int) -> bool: return not heard.has(i))
	var i: int = free[_dice.randi() % free.size()]
	heard.append(i)
	while heard.size() > (mini(count - 1, BLOW_MEMORY) if COMBAT.has(id) and not FEW.has(id) or id.begins_with("coin_") or id == "heavy_fall" else maxi(1, count / 2)):
		heard.pop_front()
	_taken[id] = heard
	return i

func _jitter(id: String, pitch: float) -> float:
	if not TUNED.has(id):
		var spread := PITCH_SPREAD * (1.8 if COMBAT.has(id) or id.begins_with("grind_") and not id.begins_with("grind_tick") else 1.0)
		var share := _dice.randf_range(1.0 - spread, 1.0 + spread)
		if STACK.has(id): # and never at the pitch of the one before
			var last := float(_blow_pitch.get(id, 0.0))
			if absf(share - last) < 0.035:
				share = last + (0.05 if last < 1.0 else -0.05)
			_blow_pitch[id] = share
		pitch *= share * float(BLOW_PITCH.get(id, 1.0))
	return clampf(pitch, 0.1, 4.0)

func _spread_db(id: String) -> float:
	return _dice.randf_range(-1.5, 0.5) if COMBAT.has(id) else 0.0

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
		_hurt_at = _clock
		play("punch_heavy", 3.0, 0.75)
		play("body_wall", 0.0)
		if G.hp > 0.0:
			effort("hurt")
	if G.state == "play" and G.hp > 0.0 and G.hp < G.max_hp * 0.25 and _clock - _hurt_at < BREATH_AFTER and not _talking():
		effort("breath")
	# A bad landing he only just saved: the one thing short of a fall that he feels.
	var stumble: Variant = G.player.get("stumble_t") if G.player != null and is_instance_valid(G.player) else null
	var now := float(stumble) if stumble is float else 0.0
	if now > 0.7 and _stumble_was <= 0.7 and G.state == "play":
		effort("hurt")
	_stumble_was = now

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
	# On a ramp the transition takes the speed off him, and that is riding. Deck and trucks only, and no voice: what hurts
	# him is told by his health, a stumble or a fall.
	var up: Variant = player.get("up_normal") if player else null
	var flat: bool = not up is Vector3 or (up as Vector3).y > 0.95
	if _speed_was - speed > 3.5 and _grounded_for > 0.2 and _crash_cool <= 0.0 and not halted and flat:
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
	_drive_loop("roll_spin", _spin * 0.28 if _roll_vol <= 0.05 and _spin > 0.02 else 0.0, _roll_pitch * (0.7 + 0.45 * _spin))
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
	_puddle_left -= moved * _wet
	if _puddle_left <= 0.0 and _wet < 0.4: # damp, no puddles
		_puddle_left = 3.0
	if _puddle_left <= 0.0:
		_puddle_left = _dice.randf_range(3.5, 11.0)
		play("splash", lerpf(-7.0, 0.0, fast), _dice.randf_range(0.9, 1.15))
	var level := linear_to_db(minf(_roll_vol, 1.0)) - (16.0 + 7.0 * fast)
	_joint_left -= moved
	if _rear_left >= 0.0:
		_rear_left -= moved
		if _rear_left < 0.0:
			play("joint_click", level - 3.0, 0.94)
	if _joint_left <= 0.0:
		play("joint_click", level + (_dice.randf_range(-7.0, 0.0) if UNEVEN.has(_surface) else 0.0))
		_rear_left = WHEELBASE
		_joint_left = float(JOINTS[_surface]) * (_dice.randf_range(0.3, 1.7) if UNEVEN.has(_surface) else 1.0)

## The far rain is always there. The near one comes in gusts, falls on steel where there is steel, and thins out in his ears the faster
## he goes and the higher he flies; the wind has that place then.
func _update_rain(dt: float) -> void:
	var speed: Variant = G.player.get("speed") if G.player != null and is_instance_valid(G.player) else null
	var fast := clampf(float(speed) / 16.0, 0.0, 1.0) if speed is float else 0.0
	_rain_on = move_toward(_rain_on, 1.0 if _surface == "metal" or _space == "warehouse" else 0.25, dt * 0.8)
	var gust := db_to_linear(2.0 * sin(_wander * 0.31) + 1.5 * sin(_wander * 0.83 + 1.0))
	var near := _rain_vol * gust * lerpf(1.0, 0.5, fast) * (1.0 - 0.6 * _air)
	_drive_loop("rain_drops", near * sqrt(1.0 - 0.8 * _rain_on), 1.0)
	_drive_loop("rain_metal", near * sqrt(_rain_on), 1.0)

## The skater asks for one "grind": steel, stone or neon by the rail under the trucks, and wheels when it is a wall.
func _update_grind(dt: float) -> void:
	var player: Node3D = G.player if G.player != null and is_instance_valid(G.player) else null
	var on_wall: bool = player != null and _grind_vol > 0.0 and str(player.get("state")) == "4"
	var known: Variant = player.get("speed") if player else null
	var speed := float(known) if known is float else 10.0
	var fast := clampf(speed / 18.0, 0.0, 1.0)
	var kind := "" if on_wall or _grind_vol <= 0.0 else _rail_loop()
	# How hard the trucks bear down: the balance he fights for, on top of a hand that is never quite still.
	var lean: Variant = player.get("balance") if player else null
	var press := clampf((absf(float(lean)) if lean is float else 0.0) + 0.35 + 0.35 * sin(_wander * 7.1) * sin(_wander * 2.3 + 1.0), 0.0, 1.0)
	if kind != "" and _grind_time <= 0.0:
		_rail_note = _dice.randf_range(0.85, 1.15)
	_grind_time = _grind_time + dt if kind != "" else 0.0
	var on_steel := 1.0 if kind == "grind" else (0.4 if kind == "grind_neon" else 0.0)
	_drive_loop("grind_ring", _grind_vol * on_steel * (0.3 + 0.7 * press) * (0.6 + 0.4 * fast), _rail_note)
	_spark_wait -= dt
	if on_steel > 0.0 and press > SPARK_LEAN and _spark_wait <= 0.0 and speed > 3.0:
		_spark_wait = _dice.randf_range(0.09, 0.32)
		play("grind_spark", lerpf(-8.0, 0.0, (press - SPARK_LEAN) / (1.0 - SPARK_LEAN)) + _dice.randf_range(-4.0, 0.0), _dice.randf_range(0.85, 1.2))
	if kind != "":
		_grind_was = kind
		_tick_left -= speed * dt
		if _tick_left <= 0.0: # the rail goes by: welds on steel, chips and joints on stone, under one truck and then the other
			var tick: Array = TICKS.get("grind_ledge" if _on_stone() else ("grind_neon" if kind == "grind_neon" else "grind"))
			_tick_left = float(tick[1]) * _dice.randf_range(0.5, 1.5)
			var loud := lerpf(-9.0, -2.0, fast) + _dice.randf_range(-3.0, 1.0)
			play(tick[0], loud, lerpf(0.85, 1.15, fast))
			_later.append([WHEELBASE / maxf(speed, 2.0), "play", [tick[0], loud - 3.0, lerpf(0.8, 1.1, fast)]])
			_grain_wait = 0.0
			press = 1.0
		_grain_wait -= dt
		if _grain_wait <= 0.0 and speed > 0.5:
			_grain_wait = clampf(GRAIN_STEP / speed, GRAIN_WAIT.x, GRAIN_WAIT.y) * _dice.randf_range(0.7, 1.35)
			_lay_grain(kind, fast, press)
	# Under the grains a floor: soft, and softer once the first second is over.
	var floor_ := (0.6 + 0.4 * press) * (0.5 + 0.5 * fast) * lerpf(1.0, 0.7, smoothstep(0.5, 1.8, _grind_time))
	for id: String in GRAINS:
		_drive_loop(id, _grind_vol * floor_ if id == kind else 0.0, (0.62 + 0.68 * fast) * (1.0 + 0.03 * press + 0.02 * sin(_wander * 3.1)))
	var bus := AudioServer.get_bus_index(&"Grind")
	if bus >= 0 and AudioServer.get_bus_effect_count(bus) > 0: # and while somebody speaks its edge is his
		(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = lerpf(2000.0, 8000.0, fast) * lerpf(1.0, 0.3, clampf(_duck / DUCK_DB, 0.0, 1.0))
	if on_wall:
		_drive_loop("roll_concrete", _grind_vol * 0.8, _grind_pitch)

func _lay_grain(kind: String, fast: float, press: float) -> void:
	var id: String = GRAINS[kind]
	var takes := _variants(id)
	if takes.is_empty():
		return
	var p := _grains[_grain_next]
	_grain_next = (_grain_next + 1) % GRAIN_VOICES
	p.stream = takes[_next_take(id, takes.size())]
	p.pitch_scale = lerpf(0.72, 1.22, fast) * lerpf(0.94, 1.08, press) * _dice.randf_range(0.88, 1.13)
	p.volume_db = linear_to_db(maxf(_grind_vol, SILENCE)) + float(GRAIN_DB[kind]) + lerpf(-9.0, 0.0, press) + lerpf(-5.0, 0.0, fast) + _dice.randf_range(-7.0, 0.0)
	p.play()

## Which scrape: the deck on a slide, else what the trucks are on.
func _rail_loop() -> String:
	if G.player == null or not is_instance_valid(G.player):
		return "grind"
	if str(G.player.get("grind_kind")).contains("slide"): # on the belly of the deck: maple, whatever is under it
		return "grind_wood"
	var rail: Variant = G.player.get("rail")
	if not rail is Rail:
		return "grind"
	var made := (rail as Rail).kind
	return "grind_ledge" if LEDGES.has(made) else ("grind_neon" if NEON.has(made) else "grind")

func _on_stone() -> bool:
	var rail: Variant = G.player.get("rail") if G.player != null and is_instance_valid(G.player) else null
	return rail is Rail and LEDGES.has((rail as Rail).kind)

## How hard he came down, 0 to 1; -1 when it is not known.
func _landing_force() -> float:
	var hit: Variant = G.player.get("land_impact") if G.player != null and is_instance_valid(G.player) else null
	var force := clampf(float(hit), 0.0, 1.0) if hit is float and float(hit) > 0.0 else -1.0
	return maxf(force, _from_height()) if force >= 0.0 else force

## The same from how long and how high he flew, 0 to 1. A ramp catches him softly, and still he weighs what he weighs.
func _from_height() -> float:
	return clampf(maxf((_hang.y - 1.0) / 5.0, (_hang.x - 0.7) / 1.4), 0.0, 1.0)

## Landings and grinds pick the take that fits what is underfoot.
func _on_surface(id: String) -> String:
	if id == "land" and _from_height() > 0.25:
		id = "land_hard"
	if (id == "land" or id == "land_hard") and (_surface == "wood" or _surface == "metal"):
		return id + "_" + _surface
	if id == "grind_end":
		return GRIND_ENDS.get(_grind_was, id) # no pipe rings after stone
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
		if FREE.has(id):
			return &"Sfx" # past the combat compressor and the dip for the lead: these carry their own weight
		return &"Combat"
	return &"Ui" if id.begins_with("ui_") or id == "combo_tick" else &"Sfx"

## Level cut for a sound that arrives in a busy moment. Skating and UI are never cut.
func _make_room(id: String, volume_db := 0.0) -> float:
	if BOARD.has(id):
		return _board_db
	if not WEIGHT.has(id):
		return 0.0
	var cut := minf(_load * CROWD_STEP_DB, CROWD_MAX_DB)
	if PAYOFFS.has(id):
		cut *= 0.35
	_load = minf(_load + float(WEIGHT[id]) * minf(db_to_linear(volume_db), 1.0), 3.0) # a board rattling in a corner crowds nobody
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
	_roll_db = move_toward(_roll_db, float(SPACE_ROLL_DB.get(_space, 0.0)), dt * 8.0)
	_rain_db = move_toward(_rain_db, float(SPACE_RAIN_DB.get(_space, 0.0)), dt * 8.0)
	_film_db = FILM_WHEELS_DB if _live.is_empty() and G.state != "play" else 0.0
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
		# Everyone who talks out loud stands in the same place, the hero only nearer to the ear.
		for spec: Array in [[&"VoiceNear", 3, 0.3], [&"VoiceWorld", 1, 0.5]]:
			var bus := AudioServer.get_bus_index(spec[0])
			if bus >= 0 and AudioServer.get_bus_effect_count(bus) > int(spec[1]):
				var room := AudioServer.get_bus_effect(bus, spec[1]) as AudioEffectReverb
				room.room_size = 0.35 + 0.45 * _space_now[0]
				room.damping = 0.15 + 0.5 * _space_now[1]
				room.wet = BARON_ROOM if spec[0] == &"VoiceWorld" and _speaker == "VOSS" and _talking() else float(spec[2]) + 0.6 * _space_now[2]
		# The nearest walls answer him first: sooner and louder where they stand close.
		var near := AudioServer.get_bus_index(&"VoiceNear")
		if near >= 0 and AudioServer.get_bus_effect_count(near) > 2:
			var slap := AudioServer.get_bus_effect(near, 2) as AudioEffectDelay
			slap.tap1_delay_ms = 12.0 + 40.0 * _space_now[0]
			slap.tap2_delay_ms = 25.0 + 90.0 * _space_now[0]
			slap.tap1_level_db = -10.5 + 9.0 * _space_now[2]
			slap.tap2_level_db = -13.0 + 12.0 * _space_now[2]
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
	_combo_hold = maxf(0.0, _combo_hold - dt)
	if _combo_hold <= 0.0 and _combo_over:
		_combo_mult = 0
	# A menu holds the band where it was: main.gd calls every menu a fight, and the drums came and went with each page.
	if G.state != "pause" and G.state != "shop":
		_update_calm(dt)
		_update_phase(dt)
		var goal := _energy_goal()
		if _live == "skate" and goal < 0.4 and _is_still():
			goal = STILL_ENERGY
		_intensity_now = move_toward(_intensity_now, goal, dt * (0.9 if goal > _intensity_now else (1.5 if _calm_left > 0.0 else 0.3)))
	_update_air(dt)
	if _live.is_empty() or not _music[_music_cur].playing:
		return
	var bar := floori((_beats_elapsed() - _downbeat(_live)) / 4.0)
	var quiet: Array = BEATS.LIFTS[_live][1 if _drums_on else 0]
	_lift_db = move_toward(_lift_db, quiet[clampi(bar / 4, 0, quiet.size() - 1)], dt * 4.0)
	if bar != _last_bar:
		_last_bar = bar
		if _intensity_now > 0.52:
			_drums_on = true
	if _intensity_now < 0.4:
		_drums_on = false
	_set_layers(dt)

## Voss's three parts: the moment one is over, the band steps down to bed and a thread of bass.
func _update_phase(dt: float) -> void:
	_strip = maxf(0.0, _strip - dt)
	var now: Variant = null
	if _track == "boss" and G.state == "play":
		var boss := _baron()
		now = boss.get("phase") if boss else null
	if now is int:
		if _phase_was > 0 and int(now) > _phase_was:
			_strip = STRIP_SECS
		_phase_was = int(now)
	else:
		_phase_was = 0
		_strip = 0.0

func _baron() -> Node3D:
	if _boss != null and is_instance_valid(_boss) and _boss.is_in_group(&"npcs"):
		return _boss
	_boss = null
	for n: Node in get_tree().get_nodes_in_group(&"npcs"):
		if str(n.get("kind")) == "boss":
			_boss = n as Node3D
	return _boss

func _update_calm(dt: float) -> void:
	_after = move_toward(_after, 1.0 if _calm_left > 0.0 else 0.0, dt * (1.6 if _calm_left > 0.0 else 0.7))
	if G.state != "play":
		_calm_left = 0.0
		_blows = 0
		_brawl = false
		_fought = false
		return
	_brawl_ask -= dt
	if _brawl_ask <= 0.0:
		_brawl_ask = 0.25
		_brawl = _blows > 0 and _clock - _blow_at < BRAWL_MEMORY and _foe_near()
		_fought = _fought or _brawl
	if _track == "boss" or _live == "boss": # nothing is over while Voss stands
		_calm_left = 0.0
		return
	if _fighting():
		_peace = 0.0
		_calm_left = 0.0
		return
	_peace += dt
	if _fought and _blows >= CALM_BLOWS and _peace >= CALM_WAIT and not _foe_near():
		_blows = 0
		_fought = false
		_calm_left = CALM_AFTER
		_combo_base = _combo_mult
	elif _peace > 6.0 and not _foe_near():
		_blows = 0 # a jab or two in passing was no fight
		_fought = false
	if _calm_left > 0.0:
		_calm_left = maxf(0.0, _calm_left - dt)
		_combo_base = mini(_combo_base, _combo_mult)
		if _calm_left < CALM_AFTER - CALM_HOLD and (_combo_mult >= _combo_base + 3 or _grind_vol > 0.0):
			_calm_left = 0.0

## In a fight the callers ask for everything (1.0); anything less leaves it to the combo.
func _fighting() -> bool:
	if _brawl:
		return true
	if _intensity < 0.99:
		return false
	if int(ENERGY.get(_live, 0)) >= 3 or _live == "menu" or G.heat >= 3.0:
		return true
	var player: Node3D = G.player if G.player != null and is_instance_valid(G.player) else null
	var speed: Variant = player.get("speed") if player else null
	return not (speed is float and 0.35 + 0.15 * G.heat + float(speed) / 30.0 >= 0.99) # main.gd reaches 1.0 on sheer speed too

func _foe_near() -> bool:
	var player: Node3D = G.player if G.player != null and is_instance_valid(G.player) else null
	if player == null or not player.is_inside_tree():
		return false
	return get_tree().get_nodes_in_group(&"npcs").any(func(n: Node) -> bool: return n is Node3D and n.get("alive") != false \
		and n.get("hostile") == true and (n as Node3D).global_position.distance_to(player.global_position) < BRAWL_REACH)

func _is_still() -> bool:
	var speed: Variant = G.player.get("speed") if G.player != null and is_instance_valid(G.player) else null
	return speed is float and float(speed) < STILL

func _energy_goal() -> float:
	if G.state == "title": # the last ride does not thin out the menu
		return 1.0
	if _fighting():
		return 1.0
	if _intensity < 0.05:
		return 0.0
	if _calm_left > 0.0:
		return CALM_ENERGY
	return maxf(minf(COMBO_ENERGY[clampi(_combo_mult, 0, COMBO_ENERGY.size() - 1)] + 0.08 * G.heat, 0.95), float(TRACK_FLOOR.get(_live, 0.0)))

func _update_air(dt: float) -> void:
	var player: Node3D = G.player if G.player != null and is_instance_valid(G.player) else null
	var height: Variant = player.get("air_height") if player else null
	var time: Variant = player.get("air_time") if player else null
	var up := player != null and str(player.get("state")) == "1" and height is float and time is float
	var big: bool = up and G.state == "play" and (float(time) > 0.3 and float(height) > 1.8 or float(time) > 0.8)
	_air = move_toward(_air, 1.0 if big else 0.0, dt / (0.6 if big else 0.13))
	var bus := AudioServer.get_bus_index(&"Music")
	if bus < 0 or AudioServer.get_bus_effect_count(bus) == 0 or _muffle_requested or _overclocked or G.state != "play":
		return
	AudioServer.set_bus_effect_enabled(bus, 0, _air > 0.02)
	if _air > 0.02:
		(AudioServer.get_bus_effect(bus, 0) as AudioEffectLowPassFilter).cutoff_hz = 16000.0 * pow(AIR_HZ / 16000.0, _air)

func _set_layers(dt: float) -> void:
	var stream := _music[_music_cur].stream as AudioStreamSynchronized
	if stream == null:
		return
	var bass := linear_to_db(maxf(smoothstep(0.18, 0.34, _intensity_now), SILENCE))
	var drums := lerpf(-6.0, 0.0, smoothstep(0.5, 0.9, _intensity_now)) if _drums_on else -60.0
	if _change_in >= 0.0: # breathe out just before the bar line: drums stop, then the bass, and the last chord hangs
		drums = -60.0 if _change_in < 0.9 else drums
		bass = -30.0 if _change_in < 0.35 else bass
	if _strip > 0.0:
		drums = -60.0
		bass += STRIP_BASS_DB
	_layer_db[1] = move_toward(_layer_db[1], bass, dt * 60.0)
	# They start on the bar, ten decibels back, and walk forward over the next one. In a fight they are simply there.
	if drums > _layer_db[2] + 20.0:
		_layer_db[2] = drums if _fighting() else drums - 10.0
	else:
		_layer_db[2] = move_toward(_layer_db[2], drums, dt * (6.0 if drums > -20.0 else (160.0 if _change_in >= 0.0 else 22.0)))
	_layer_db[0] = move_toward(_layer_db[0], 0.0 if _drums_on else CALM_LIFT_DB, dt * 4.0) # the bed comes forward when it is alone
	for i in LAYERS.size():
		stream.set_sync_stream_volume(i, _layer_db[i])
	var carve := LEAD_TRACKS.has(_live)
	for spec: Array in [[&"Cues", 0], [&"Combat", 1], [&"Blows", 0]]:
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
