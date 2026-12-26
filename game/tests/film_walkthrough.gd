extends "res://tests/play.gd"
## Films the walkthrough: one take per shot of tools/walkthrough/script.json, each as long as the voice needs.
## It is the same bot that plays for reviewers, with a few rides and staged moments of its own, and it draws
## the keys and pad buttons he is really pressing. Run through tools/walkthrough/walkthrough.sh.
## Env: CHAPTER = comma list of chapter ids (default all), ONLY = comma list of shots, TIMING = "shot:seconds,...",
##      TAKES = tries per shot (default 3), KEYS = 0 hides the key caps, VIEWS = 0 keeps the game's camera, SAID = 1 prints everything that happens.
## Prints "TAKE shot=.. n=.. ok=1 start=.. end=.." in seconds of the movie. The assembler cuts there.

const Kit := preload("res://ui/ui_kit.gd")
const SCRIPT := "res://tools/walkthrough/script.json"
const PRE := 0.7 ## seconds every take runs before the part that is used: by then light, crowd and camera have settled
const PHONE_SIDE := Vector3(0, 0, -1.3) ## where he stops for a job: beside the phone, not before it
const ARENA := Vector3(98, 6.1, -140)

## Where each shot starts and what makes it a good take. Fields:
##  mark/at/face/crew/near/goals/line/kicker/drop_in/mission/heat   as in play.gd
##  keys   actions shown bottom right          ride   method(t) that holds the pad (default: the bot)
##  do     coroutine that works menus or cameras  run  seconds of head start before the shot opens
##  anchor an event the shot is built around    lead  how far into the shot it falls, 0..1
##  story  the missions run (markers, jobs, secrets); everywhere else they are switched off
##  view   camera angles, [[name, when, delay]]: see _views(). Without it the game's own camera films
##  intro  [shot, seconds into it, cut] of the opening film (cut: director, story; without it the one the game plays)
##  studio seconds into the company's own opening                           cash  money he has    till  rent waiting
##  wait   seconds he stands still first
##  roll   speed he comes in with      bare   no HUD                               fall  a bail belongs in it
const SHOTS := {
	"studio": {"mark": "spawn", "studio": 1.7},
	"i_city": {"mark": "spawn", "bare": true, "do": "_do_fly", "fly": [Vector3(-34, 30, 78), Vector3(-22, 27, 60), Vector3(30, 12, -60), Vector3(52, 18, -84)]},
	"i_throne": {"mark": "spawn", "intro": ["throne", 2.6]},
	"i_drop": {"mark": "spawn", "intro": ["fall", 0.0]},
	"i_pop": {"mark": "spawn", "intro": ["sky", 0.35]},
	"i_grind": {"mark": "spawn", "intro": ["horns", 0.0]},
	"h_skate": {"mark": "mega_top", "face": Vector3(-1, 0, 0), "drop_in": true, "goals": ["heights", "loop_b"], "anchor": "ollie", "lead": 0.25, "bare": true, "view": [["side"]]},
	"h_fight": {"mark": "yard", "face": Vector3(0, 0, 1), "crew": 6, "near": 14.0, "anchor": "ko", "lead": 0.45, "limit": 12.0, "bare": true, "view": [[""]]},
	"h_run": {"mark": "hq", "at": Vector3(104, 0.2, 60), "face": Vector3(-1, 0, 0), "roll": 6.0, "heat": 5.0, "foes": [["enforcer", "", -4.0], ["enforcer", "shield", -5.5], ["drone", "", -5.0], ["drone", "heavy", -10.0]], "ride": "_ride_dash", "run": 0.7, "bare": true, "view": [["front"]]},
	"h_paint": {"story": true, "mark": "neon_row", "ride": "_ride_tag", "tag": "Neon Row", "own": 0.93, "anchor": "toast:Neon Row is yours", "lead": 0.45, "limit": 14.0, "bare": true, "view": [["", 0.0], ["quarter", "toast:Neon Row is yours", -0.4]]},
	"steer": {"roll": 5.5, "mark": "hq", "at": Vector3(0, 0.2, 118), "face": Vector3(0, 0, -1), "home": Vector3(0, 0.2, 110), "ride": "_ride_weave", "run": 0.8, "keys": ["move", "look"], "view": [["front"], ["low", 1.5]]},
	"ollie": {"roll": 5.5, "mark": "hq", "at": Vector3(94, 0.2, 60), "face": Vector3(-1, 0, 0), "home": Vector3(-100, 0.2, 60), "ride": "_ride_ollies", "run": 0.9, "keys": ["ollie"], "view": [["front", 0.0], ["side", "ollie", -0.4]]},
	"flip": {"roll": 5.5, "mark": "hq", "at": Vector3(100, 0.2, 60), "face": Vector3(-1, 0, 0), "home": Vector3(92, 0.2, 60), "ride": "_ride_flip", "anchor": "trick:Kickflip", "lead": 0.5, "keys": ["flip"], "view": [["front"]]},
	"grab": {"roll": 6.0, "mark": "hq", "at": Vector3(0, 0.2, 118), "face": Vector3(0, 0, -1), "home": Vector3(0, 0.2, 110), "ride": "_ride_grab", "anchor": "grab", "lead": 0.3, "keys": ["grab"], "view": [["front"]]},
	"grind": {"roll": 9.0, "mark": "plaza", "at": Vector3(-7, 0.2, 19), "ride": "_ride_crown", "anchor": "state:2", "lead": 0.3, "keys": ["grind"], "view": [["front"]]},
	"manual": {"roll": 5.5, "mark": "hq", "at": Vector3(0, 0.2, 118), "face": Vector3(0, 0, -1), "home": Vector3(0, 0.2, 110), "ride": "_ride_manual", "anchor": "state:3", "lead": 0.15, "keys": ["manual"], "view": [["low"], ["side", "state:3", 1.6]]},
	"rebind": {"story": true, "mark": "spawn", "do": "_do_rebind", "run": 0.0, "ride": "_still", "keys": ["pause", "nav", "tabs", "accept"]},
	"kickflip": {"roll": 5.5, "mark": "spawn", "at": Vector3(0, 0.2, 34), "face": Vector3(0, 0, -1), "home": Vector3(0, 0.2, 26), "ride": "_ride_flip", "anchor": "trick:Kickflip", "lead": 0.42, "keys": ["ollie", "flip"], "view": [["front", 0.0], ["side", "state:1", -0.1]]},
	"treflip": {"roll": 5.5, "mark": "spawn", "at": Vector3(0, 0.2, 34), "face": Vector3(0, 0, -1), "home": Vector3(0, 0.2, 26), "ride": "_ride_tre", "anchor": "trick:Tre Flip", "lead": 0.45, "keys": ["fwd", "flip"], "view": [["front"], ["side", "state:1", 0.0]]},
	"longrail": {"roll": 9.0, "mark": "spawn", "at": Vector3(-7, 0.2, 21), "ride": "_ride_crown", "anchor": "state:2", "lead": 0.18, "keys": ["grind", "steer"], "view": [["", 0.0], ["front", "state:2", 1.3], ["side", "state:2", 3.4]]},
	"bail": {"roll": 9.0, "mark": "plaza", "at": Vector3(-7, 0.2, 19), "ride": "_ride_wobble", "anchor": "bail", "lead": 0.62, "fall": true, "keys": ["grind", "steer"], "view": [["side"]]},
	"line": {"mark": "plaza", "at": Vector3(0, 0.2, -9), "face": Vector3(0, 0, -1), "roll": 7.0, "goals": ["plaza", "loop_a"], "run": 1.0, "keys": ["ollie", "flip", "grind"], "view": [["quarter"], ["", 1.8]]},
	"link": {"mark": "cut", "at": Vector3(-109.5, 0.2, 16.0), "face": Vector3(-1, 0, 0), "goals": ["cut_north"], "line": [["wall", -1, 8.0], ["wall", 1, -16.0], ["rail", -120.0, -41.0], ["rail", -121.0, -71.0], ["wall", -1, -98.0]], "anchor": "link", "lead": 0.68, "limit": 20.0, "keys": ["ollie", "grind", "manual"], "view": [["", 0.0]]},
	"flow": {"mark": "spawn", "goals": ["plaza", "loop_a"], "run": 4.8, "keys": ["ollie", "flip", "grind"], "view": [["", 0.0], ["side", 2.2], ["", 4.4], ["quarter", 6.0]]},
	"bank": {"roll": 9.0, "mark": "spawn", "at": Vector3(-7, 0.2, 19), "ride": "_ride_crown_home", "anchor": "bank", "lead": 0.75, "keys": ["grind", "ollie"], "limit": 16.0, "view": [["front"], ["", "bank", 0.5]]},
	"plaza": {"roll": 7.0, "mark": "plaza", "at": Vector3(0, 0.2, -9), "face": Vector3(0, 0, -1), "goals": ["plaza"], "run": 0.4, "view": [["high"]]},
	"crown": {"roll": 9.0, "mark": "plaza", "at": Vector3(-7, 0.2, 19), "ride": "_ride_crown", "anchor": "state:2", "lead": 0.15, "view": [["quarter"], ["front", "state:2", 1.6], ["", "state:2", 3.4]]},
	"cut": {"mark": "cut", "at": Vector3(-109.5, 0.2, 16.0), "face": Vector3(-1, 0, 0), "goals": ["cut_north"], "line": [["wall", -1, 8.0], ["wall", 1, -16.0], ["rail", -120.0, -41.0], ["rail", -121.0, -71.0], ["wall", -1, -98.0]], "run": 0.8, "keys": ["ollie"], "view": [["", 0.0], ["side", 2.2], ["", 4.2]]},
	"market": {"mark": "neon_row", "at": Vector3(-1.5, 0.2, -150), "face": Vector3(0, 0, 1), "ride": "_ride_push", "run": 0.8, "view": [["front"], ["", 1.7]]},
	"roof": {"mark": "roof_west", "at": Vector3(-25, 6.2, -106), "face": Vector3(0, 0, -1), "ride": "_ride_roof", "anchor": "alley", "lead": 0.5, "view": [["low"], ["side", "alley", -0.2]]},
	"mega": {"mark": "mega_top", "face": Vector3(-1, 0, 0), "drop_in": true, "goals": ["heights", "loop_b"], "wait": 3.0, "run": 0.2, "view": [["front"], ["quarter", 1.4], ["", 3.8], ["side", "ollie", 0.05], ["", "ollie", 1.9]]},
	"hog": {"mark": "yard", "bare": true, "do": "_do_fly", "fly": [Vector3(131.0, 2.4, 127.4), Vector3(138.6, 2.0, 125.4), Vector3(144.4, 3.4, 129.5), Vector3(144.4, 3.9, 129.5)]},
	"yard": {"mark": "yard", "at": Vector3(82, 0.2, 100), "face": Vector3(1, 0, 0), "goals": ["yard"], "run": 0.8, "view": [["low"]]},
	"loop": {"mark": "loop_b", "kicker": true, "ride": "_ride_loop", "anchor": "state:2", "lead": 0.12, "keys": ["grind", "steer"], "view": [["", 0.0], ["high", "state:2", 1.4], ["front", "state:2", 3.0]]},
	"i_gang": {"mark": "spawn", "intro": ["crew", 0.2]},
	"bash": {"mark": "yard", "face": Vector3(0, 0, 1), "crew": 6, "near": 14.0, "anchor": "ko", "lead": 0.4, "keys": ["attack"], "limit": 12.0, "view": [["", 0.0], ["fight", "ko", -0.9], ["", "ko", 1.6]]},
	"parry": {"mark": "hq", "at": Vector3(100, 0.2, 60), "face": Vector3(-1, 0, 0), "home": Vector3(92, 0.2, 60), "ride": "_ride_parry", "foes": [["thug", "", -6.0, 11.0]], "anchor": "trick:Parry", "lead": 0.72, "keys": ["attack"], "limit": 14.0, "view": [["front"]]},
	"dodge": {"mark": "hq", "at": Vector3(100, 0.2, 60), "face": Vector3(-1, 0, 0), "home": Vector3(92, 0.2, 60), "ride": "_ride_dodge", "foes": [["thug", "brute", 7.5]], "anchor": "trick:Matador", "lead": 0.3, "keys": ["ollie"], "limit": 16.0, "view": [["front"]]},
	"blaster": {"mark": "hq", "at": Vector3(100, 0.2, 60), "face": Vector3(-1, 0, 0), "home": Vector3(92, 0.2, 60), "ride": "_ride_blast", "foes": [["thug", "", 15.0], ["thug", "pistol", 17.0], ["thug", "", 19.0]], "run": 0.5, "keys": ["blast"], "view": [["front"]]},
	"refill": {"roll": 9.0, "mark": "plaza", "at": Vector3(-7, 0.2, 19), "ride": "_ride_crown", "anchor": "state:2", "lead": 0.12, "ammo": 1, "foes": [["thug", "", 34.0]], "keys": ["grind"], "view": [["side"]]},
	"lightsout": {"mark": "yard", "face": Vector3(0, 0, 1), "crew": 4, "near": 13.0, "anchor": "trick:Lights Out", "lead": 0.6, "keys": ["attack"], "limit": 22.0, "view": [["", 0.0]]},
	"heat1": {"mark": "spawn", "roll": 6.0, "heat": 1.0, "foes": [["enforcer", "", 12.0], ["enforcer", "", 14.0]], "ride": "_ride_round", "run": 0.4, "fall": true, "view": [["quarter"]]},
	"heat5": {"mark": "hq", "at": Vector3(-40, 0.2, 50.5), "face": Vector3(1, 0, 0), "heat": 5.0, "foes": [["enforcer", "shield", 14.0], ["enforcer", "shield", 17.0], ["drone", "", 20.0], ["drone", "heavy", 24.0]], "ride": "_ride_round", "run": 1.2, "view": [["", 0.0]]},
	"hotmoney": {"roll": 9.0, "mark": "spawn", "heat": 3.0, "ride": "_ride_crown_home", "at": Vector3(-7, 0.2, 19), "anchor": "toast:Hot money", "lead": 0.5, "limit": 16.0, "fall": true, "view": [["front"], ["", "toast:Hot money", 0.2]]},
	"dash": {"mark": "hq", "at": Vector3(100, 0.2, 60), "face": Vector3(-1, 0, 0), "roll": 6.0, "heat": 4.0, "foes": [["enforcer", "", -4.0], ["enforcer", "shield", -5.5], ["drone", "", -5.0], ["drone", "heavy", -10.0]], "ride": "_ride_dash", "run": 0.8, "keys": ["boost"], "view": [["front"], ["", 1.5], ["side", 3.2]]},
	"getaway": {"mark": "cut", "at": Vector3(-125, -4.9, 40), "ride": "_ride_drain", "heat": 1.0, "pot": 640, "anchor": "toast:Clean getaway", "lead": 0.72, "limit": 26.0, "view": [["side"], ["", 2.6], ["front", 4.8]]},
	"map": {"story": true, "before": "m3", "mark": "hq", "do": "_do_map", "ride": "_still", "run": 0.0, "keys": ["map", "nav"]},
	"flood": {"story": true, "mark": "cut_south", "face": Vector3(0, 0, -1), "mission": "m3", "ride": "_ride_flood", "run": 3.0, "view": [["", 0.0], ["front", 1.8]]},
	"phone": {"story": true, "mark": "hq", "ride": "_ride_phone", "phone": 0, "anchor": "mission:job", "lead": 0.6, "keys": ["interact"], "limit": 14.0, "view": [["phone"]]},
	"streak": {"story": true, "roll": 7.0, "mark": "plaza", "at": Vector3(0, 0.2, -9), "face": Vector3(0, 0, -1), "goals": ["plaza"], "run": 0.6, "do": "_do_streak", "view": [["quarter"], ["", 2.0]]},
	"paint": {"story": true, "mark": "neon_row", "ride": "_ride_tag", "tag": "Neon Row", "own": 0.93, "anchor": "toast:Neon Row is yours", "lead": 0.35, "keys": ["interact"], "limit": 14.0, "view": [["", 0.0], ["quarter", "toast:Neon Row is yours", -0.6]]},
	"rent": {"story": true, "mark": "hq", "at": Vector3(-14, 0.2, 136.5), "face": Vector3(1, 0, 0), "wait": 0.7, "till": 1000, "ride": "_ride_rent", "anchor": "toast:Rent collected", "lead": 0.6, "limit": 10.0, "view": [["heap"], ["quarter", "toast:Rent collected", 0.5]]},
	"raid": {"story": true, "roll": 5.0, "mark": "spawn", "at": Vector3(0, 0.2, 40), "face": Vector3(0, 0, -1), "raid": "Diamond Plaza", "do": "_do_raid", "anchor": "ko", "lead": 0.5, "limit": 20.0, "keys": ["attack"], "view": [["", 0.0], ["fight", "ko", 0.0]]},
	"shop": {"story": true, "mark": "shop", "do": "_do_shop", "ride": "_still", "run": 0.0, "new_shop": true, "keys": ["nav", "accept"]},
	"style": {"story": true, "mark": "shop", "do": "_do_style", "ride": "_still", "run": 0.0, "cash": 64000, "keys": ["tabs", "accept"]},
	"gold": {"story": true, "roll": 5.5, "mark": "hq", "at": Vector3(0, 0.2, 118), "face": Vector3(0, 0, -1), "home": Vector3(0, 0.2, 110), "wear": "gold", "ride": "_ride_flip", "anchor": "trick:Kickflip", "lead": 0.4, "view": [["under"], ["side", "trick:Kickflip", 0.5]]},
	"star": {"mark": "plaza", "bare": true, "do": "_do_star", "at": Vector3(-14, 0.2, -4)},
	"crosstown": {"story": true, "roll": 9.0, "mark": "roof_east", "at": Vector3(36, 6.1, -86.2), "face": Vector3(1, 0, 0), "ride": "_ride_wire", "anchor": "toast:Secret", "lead": 0.72, "limit": 12.0, "keys": ["grind"], "view": [["", 0.0], ["side", "state:2", 1.0], ["", "state:2", 3.0]]},
	"diamond": {"mark": "loop_b", "kicker": true, "story": true, "ride": "_ride_loop", "anchor": "got:logo", "lead": 0.35, "limit": 14.0, "view": [["quarter"]]},
	"i_voss": {"mark": "spawn", "intro": ["lap", 0.3]},
	"voss": {"mark": "boss_arena", "boss": true, "bare": true, "do": "_do_voss", "ride": "_still", "run": 1.4, "fall": true},
	"coupling": {"mark": "boss_arena", "boss": true, "anchor": "toast:COUPLING CUT", "lead": 0.6, "keys": ["grind"], "limit": 24.0, "view": [["", 0.0]]},
	"throne": {"mark": "boss_arena", "boss": true, "open": true, "anchor": "toast:THRONE DOWN", "lead": 0.55, "keys": ["ollie", "attack"], "limit": 40.0},
	"duel": {"mark": "boss_arena", "boss": true, "phase": 2, "run": 4.0, "keys": ["ollie", "attack"], "fall": true},
	"overclock": {"mark": "boss_arena", "boss": true, "phase": 3, "ride": "_ride_clock", "anchor": "overclock", "lead": 0.2, "keys": ["overclock", "attack"], "limit": 40.0, "view": [["", 0.0], ["fight", "overclock", 0.15], ["", "overclock", 2.0]]},
	"ending": {"story": true, "mark": "boss_arena", "do": "_do_ending", "ride": "_still", "run": 0.7, "bare": true},
	"card_download": {"at": Vector3(-1.5, 0.2, -150), "face": Vector3(0, 0, 1), "mark": "neon_row", "card": "download", "bare": true, "roll": 6.0, "ride": "_ride_push", "run": 0.3, "view": [["front"]]},
	"card_windows": {"mark": "spawn", "card": "windows", "bare": true, "roll": 6.0, "ride": "_ride_push", "run": 0.3, "view": [["front"]]},
	"card_mac": {"mark": "hq", "at": Vector3(0, 0.2, 86), "face": Vector3(0, 0, -1), "card": "mac", "bare": true, "roll": 6.0, "ride": "_ride_push", "run": 0.3, "view": [["front"]]},
	"new_game": {"mark": "spawn", "do": "_do_hello", "ride": "_ride_first", "keys": ["move"], "fresh": true, "voices": true, "story": true, "anchor": "says:DELLA", "lead": 0.27, "view": [["quarter"], ["", 1.4]]},
	"last_ride": {"mark": "loop_b", "kicker": true, "ride": "_ride_loop", "run": 4.5, "bare": true, "view": [["front"]]},
	"endcard": {"mark": "spawn", "card": "end", "bare": true, "do": "_do_fly", "fly": [Vector3(0, 7, 30), Vector3(0, 9, 36), Vector3(0, 5.5, 0), Vector3(0, 6, 0)]},
	# not in the film any more, but the docs use pictures of them (tools/walkthrough/pictures.json)
	"title": {"mark": "spawn", "do": "_do_title", "run": 1.2, "ride": "_still"},
	"skyline": {"mark": "spawn", "bare": true, "do": "_do_fly", "fly": [Vector3(-34, 30, 78), Vector3(-8, 24, 40), Vector3(30, 12, -60), Vector3(78, 26, -110)]},
	"portrait": {"mark": "spawn", "at": Vector3(0, 0.2, 17), "face": Vector3(0, 0, 1), "bare": true, "do": "_do_portrait", "ride": "_still", "run": 0.8},
	"plaza_still": {"roll": 9.0, "mark": "plaza", "at": Vector3(-7, 0.2, 24), "ride": "_ride_crown", "run": 0.3},
	"dailies": {"story": true, "mark": "hq", "do": "_do_dailies", "ride": "_still", "run": 0.0, "keys": ["map", "tabs", "nav"]},
	"pause_photo": {"story": true, "roll": 9.0, "mark": "spawn", "at": Vector3(-7, 0.2, 19), "ride": "_ride_crown", "do": "_do_photo", "run": 1.2, "keys": ["pause", "nav", "accept"]},
	"photo": {"after": "pause_photo", "do": "_do_shutter", "keys": ["orbit", "accept"]},
	# only for the pictures in the docs (tools/walkthrough/pictures.json)
	"crown_still": {"roll": 9.0, "mark": "plaza", "at": Vector3(-7, 0.2, 19), "ride": "_ride_crown", "bare": true, "do": "_do_crown", "anchor": "state:2", "lead": 0.02},
	"halo": {"story": true, "mark": "mega_top", "face": Vector3(-1, 0, 0), "drop_in": true, "goals": ["heights", "loop_b"], "anchor": "trick:Through the Halo", "lead": 0.5},
	"shoe": {"mark": "hq", "bare": true, "do": "_do_fly", "fly": [Vector3(-14, 5.5, 90), Vector3(-11, 4.4, 93), Vector3(0, 2.6, 104), Vector3(0, 2.8, 104)]},
	"prop_aframe": {"mark": "spawn", "bare": true, "do": "_do_fly", "fly": [Vector3(-5.6, 2.3, 37.6), Vector3(-5.8, 2.2, 37.2), Vector3(-10.4, 0.5, 31.6), Vector3(-10.4, 0.5, 31.6)]},
	"prop_funbox": {"mark": "spawn", "bare": true, "do": "_do_fly", "fly": [Vector3(3.4, 2.6, 41.4), Vector3(3.6, 2.5, 41.0), Vector3(8.4, 0.5, 36.0), Vector3(8.4, 0.5, 36.0)]},
	"prop_pyramid": {"mark": "plaza", "bare": true, "do": "_do_fly", "fly": [Vector3(-27.6, 2.8, 19.6), Vector3(-27.9, 2.7, 19.2), Vector3(-33.4, 0.5, 14.3), Vector3(-33.4, 0.5, 14.3)]},
	"prop_quarter": {"mark": "spawn", "bare": true, "do": "_do_fly", "fly": [Vector3(36.6, 2.2, 40.4), Vector3(37.0, 2.1, 40.7), Vector3(43.6, 0.9, 44.6), Vector3(43.6, 0.9, 44.6)]},
}

var secs_of: Dictionary = {}
var shot_id := ""
var shot: Dictionary = {}
var shot_secs := 3.0
var opened := false ## the shot itself is running, not its head start
var tapped: Dictionary = {} ## menu key -> film time of the last press
var _events: Array = [] ## [film time, what]
var _took := 0
var _ride_t := 0.0
var _ride_n := 0 ## a counter for the ride in hand
var _was := -1
var _cam: Camera3D
var _over: Overlay
var _camera_job := 0
var _go_at := 0.0 ## film time at which he may start
var _open_at := 0.0 ## film time from which the views count
var _view_now := ""
var _intro: Node
var _studio: CanvasLayer
var _takes := 0
var _looked := Vector3.ZERO
var _heard_last: Dictionary = {} ## shot and event -> seconds after its start, so the next try can cut just before
var _alley := false
var _done: Dictionary = {}
var _front_parry := false
var _rolled := -99.0 ## when he last went up on two wheels


func _run() -> void:
	await process_frame
	_full_frame()
	process_frame.connect(_full_frame) # macOS may shrink it again, later than any one look
	if OS.has_feature("movie"): # a covered window repeats frames without this
		root.add_child((load("res://tests/always_draw.gd") as GDScript).new())
		process_frame.connect(_count_unseen)
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path(SCRIPT)))
	for pair in OS.get_environment("TIMING").split(",", false):
		secs_of[pair.get_slice(":", 0)] = float(pair.get_slice(":", 1))
	if not await boot():
		quit(1)
		return
	current_scene = main
	_film_from = 0 # times are read off the raw movie
	_wire()
	_survey()
	var layer := CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	_over = Overlay.new()
	_over.bot = self
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(_over)
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cam = Camera3D.new()
	_cam.process_mode = Node.PROCESS_MODE_ALWAYS
	_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_cam.far = 900.0
	root.add_child(_cam)
	var beat := main.get("beat") as Node if main.get("beat") is Node else null
	if beat:
		beat.queue_free()
	physics_frame.connect(_drive)
	var want := OS.get_environment("ONLY").split(",", false)
	var missed := PackedStringArray()
	for c: Dictionary in data.chapters:
		if OS.get_environment("CHAPTER") != "" and not OS.get_environment("CHAPTER").split(",").has(c.id):
			continue
		var list := PackedStringArray()
		for l: Dictionary in c.lines:
			for id: String in l.shots:
				list.append(id)
		for id in list:
			if not want.is_empty() and not want.has(id):
				continue
			var spec: Dictionary = {}
			if SHOTS.has(id):
				spec = SHOTS[id]
			else:
				print("NO SHOT ", id)
				missed.append(id)
				continue
			_done[id] = true
			if not await _film(id, spec):
				missed.append(id)
	for id in want: # the ones the film does not use
		if SHOTS.has(id) and not _done.has(id) and not await _film(id, SHOTS[id]):
			missed.append(id)
	print("WALK done, missed: %s" % (", ".join(missed) if not missed.is_empty() else "none"))
	quit()


## A screen no larger than the film (a Mac Studio's 1080p) opens the window shorter than asked, 1920x940 (as tests/film_intro.gd).
func _full_frame() -> void:
	var size := root.size
	if DisplayServer.get_name() == "headless" or absi(size.x * 9 - size.y * 16) <= 16:
		return
	print("FILM window was %s at picture %d" % [size, Engine.get_process_frames()])
	root.borderless = true
	root.position = Vector2i.ZERO
	root.size = Vector2i(size.x, size.x * 9 / 16)


## The studio logo stays black until it has counted two pictures of its own, and the engine counts none for a covered window.
func _count_unseen() -> void:
	if DisplayServer.window_can_draw():
		return
	var logos: Array = []
	if is_instance_valid(_studio):
		logos.append_array(_studio.get_children())
	if is_instance_valid(_intro) and "_studio" in _intro:
		logos.append(_intro.get("_studio"))
	for logo: Variant in logos:
		if is_instance_valid(logo) and "_since" in logo:
			logo.set("_since", int(logo.get("_since")) - 1)


func _wire() -> void:
	g.connect("bailed", func() -> void: _note("bail"))
	g.connect("trick_landed", func(n: String, _p: int) -> void:
		stats.tricks[n] = true
		_note("trick:" + n))
	g.connect("combo_banked", func(n: int, _l: String) -> void: _note("bank %d" % n))
	g.connect("combo_lost", func() -> void: _note("lost"))
	g.connect("toast", func(what: String, _k: String) -> void: _note("toast:" + what))
	g.connect("subtitle", func(who: String, _what: String, _d: float) -> void: _note("says:" + who))
	g.connect("enemy_downed", func(_k: String, _p: Vector3) -> void: _note("ko"))
	g.connect("overclock_changed", func(on: bool) -> void:
		if on:
			_note("overclock"))
	g.connect("collected", func(kind: String, _n: int, _of: int) -> void: _note("got:" + kind))
	g.connect("mission_started", func(id: String, _t: String) -> void: _note("mission:" + id))
	s.connect("state_changed", func(n: int) -> void:
		_note("state:%d" % n)
		if n == MANUAL:
			_rolled = _film_time()
		elif n == GRIND and _film_time() - _rolled < 4.0 and (s.get("tricks") as Node).call("active"):
			_note("link") # a manual carried the combo from the last thing to this rail
			_rolled = -99.0)
	s.connect("ollied", func(_p: float) -> void: _note("ollie"))


func _note(what: String) -> void:
	_events.append([_film_time(), what])
	if OS.has_environment("SAID"):
		print("  %6.2f  %s" % [_film_time(), what])


func _heard(what: String, since: float) -> float:
	for e: Array in _events:
		if e[0] >= since and (e[1] as String).begins_with(what):
			return e[0]
	return -1.0


# --- one shot -------------------------------------------------------------------

func _film(id: String, c: Dictionary) -> bool:
	shot_secs = secs_of.get(id, 4.0)
	var tries := int(OS.get_environment("TAKES")) if OS.has_environment("TAKES") else 3
	var good := false
	var any := false
	# a cut just before an event needs to know when it comes: once to learn it, then again the same way
	var learn: bool = _views(c).any(func(v: Array) -> bool: return v.size() > 2 and float(v[2]) < 0.0)
	_took = -1
	for n in tries + (1 if learn else 0):
		if n != 1 or not learn or not good:
			_took += 1
		shot_id = id
		shot = c
		opened = false
		var began := _film_time()
		if not c.has("after"):
			_events.clear()
			await _set_up(c)
			began = _film_time()
			_open_at = began + maxf(PRE, float(c.get("run", 0.0))) if not c.has("anchor") else began
			_view(_views(c))
			if c.has("do"):
				call(c.do)
		else:
			opened = true
			call(c.do)
		var a := began if c.has("after") else began + maxf(PRE, float(c.get("run", 0.0)))
		var b := a + shot_secs
		var hit := true
		if c.has("anchor"):
			var limit := began + float(c.get("limit", 10.0))
			var early := float(c.get("lead", 0.5)) * shot_secs
			var at := -1.0
			while at < 0.0 and _film_time() < limit:
				await process_frame
				at = _heard(c.anchor, began + 0.1)
			hit = at >= 0.0
			opened = true
			a = maxf(began + PRE, at - early)
			b = a + shot_secs
			if not hit:
				a = began
				b = limit
		while _film_time() < b + 0.08:
			opened = _film_time() >= a
			await process_frame
		if id == "map":
			hit = main.get("menus").call("selected_id") == "mission:m3"
		if id == "flood":
			hit = _heard("toast:The flood took you", began) < 0.0 and pos().z < 108.0
		var fell := _heard("bail", a - 1.6) # nor does it open on him getting up
		var clean: bool = c.get("fall", false) or fell < 0.0 or fell > b
		good = hit and clean
		var said := PackedStringArray()
		for e: Array in _events:
			if e[0] >= a - 0.05 and e[0] <= b and not (e[1] as String).begins_with("state"):
				said.append("%.1f %s" % [e[0] - a, e[1]])
		print("TAKE shot=%s n=%d ok=%d start=%.3f end=%.3f at=%s | %s" % [id, n, 1 if good else 0, a, b, str(pos().snappedf(0.1)), "; ".join(said)])
		any = any or good
		if (any and not (learn and n == 0)) or c.has("after"): # when the second go fails, the first is there
			break
	return any


func _set_up(c: Dictionary) -> void:
	seed(2089 + _took * 17)
	_dice.seed = 2089 + _took * 17
	driving = false
	_takes += 1
	_camera_job += 1
	_cam.current = false
	main.get("look").call("cine_end")
	_view_now = ""
	_over.card = {"kind": c.card} if c.has("card") else {}
	if is_instance_valid(_intro):
		_intro.call("skip")
		_intro.queue_free()
		_intro = null
	if is_instance_valid(_studio):
		_studio.queue_free()
		_studio = null
	_over.keys = c.get("keys", []) if OS.get_environment("KEYS") != "0" else []
	tapped.clear()
	var missions: Node = main.get("missions")
	var menus: Node = main.get("menus")
	var hud: Node = main.get("hud")
	menus.call("close_all")
	if g.get("camera") is Camera3D:
		(g.get("camera") as Camera3D).make_current()
	g.call("set_state", "play")
	s.call("set_input_enabled", true)
	(s.get("tricks") as Node).call("lose")
	missions.call("abort")
	missions.call("_drop_ending")
	(missions.get("turf") as Node).call("end_raid")
	missions.set("flyovers", false)
	missions.process_mode = Node.PROCESS_MODE_INHERIT if c.get("story", false) else Node.PROCESS_MODE_DISABLED
	missions.call("_show_prompt", "")
	g.emit_signal("waypoint_changed", false, Vector3.ZERO)
	for tag: String in ["bot", "mission", "boss_wave", "raid", "police"]:
		crowd.call("clear", tag)
	boss = null
	g.emit_signal("boss_hp", "", -1.0)
	(load("res://ai/boss.gd") as GDScript).set("checkpoint", int(c.get("phase", 1)))
	_load_story("m1" if c.get("fresh", false) else c.get("before", ""))
	if c.get("new_shop", false): # nothing bought yet: the shop recommends what the voice does
		g.set("upgrades", {"pop": 0, "speed": 0, "balance": 0, "armor": 0, "blaster": 0, "overclock": 0})
	g.get("settings")["voice"] = 1.0 if c.get("voices", false) else 0.0 # one voice at a time
	g.get("settings")["subtitles"] = c.get("voices", false) or c.get("said", false)
	g.get("settings")["music"] = 0.0 # the cut lays one track under all of it
	AudioServer.set_bus_mute(maxi(0, AudioServer.get_bus_index("Music")), AudioServer.get_bus_index("Music") > 0)
	if c.get("do", "") == "_do_rebind": # its first page shows these
		g.get("settings").merge({"music": 0.7, "voice": 1.0}, true)
	if c.has("cash"):
		g.set("money", int(c.cash))
	var held: Dictionary = g.get("collectibles")
	if c.has("wear"):
		held["goods"] = {c.wear: true}
		held["worn"] = {"board": c.wear}
	if c.has("till"): # a week of rent from the districts he holds
		for d: String in ["Diamond Plaza", "Neon Row", "The Cut", "Razorback Yard", "Chrome Heights"]:
			held["owned_" + d] = true
			g.get("turf")[d] = 1.0
		held["till"] = float(c.till)
	if c.has("raid"):
		held["owned_" + str(c.raid)] = true
		g.get("turf")[c.raid] = 1.0
	g.call("add_heat", -5.0)
	g.set("hp", g.get("max_hp"))
	g.call("add_special", -1.0)
	(missions.get("hot") as Node).set("pot", int(c.get("pot", 0)))
	var combat: Node = main.get("combat")
	_front_parry = combat.has_method("_parries") # Older builds checked the bash first.
	combat.set("ammo", int(c.get("ammo", 12)))
	combat.set("_immune", 0.0)
	combat.set("unseen_t", 0.0)
	Engine.time_scale = 1.0
	stats = {"bails": 0, "tricks": {}, "banked": 0, "best": 0, "lost": 0, "kills": 0, "worst_ms": 0.0, "worst_at": 0.0}
	var marks: Dictionary = city.get("marks")
	center = c.get("home", marks["boss_arena"])
	var at: Vector3 = c.get("at", marks[c.mark])
	var face: Vector3 = (c.get("face", Vector3.FORWARD) as Vector3).normalized()
	if c.get("kicker", false):
		face = Basis(Vector3.UP, -deg_to_rad(20.0)) * Vector3.FORWARD
		at -= face * 2.0
	goals_at.clear()
	for q: String in c.get("goals", []):
		goals_at.append(marks[q])
	fight = c.has("crew") or c.has("raid")
	bossing = c.get("boss", false)
	if c.has("phone"): # roll up to a ringing phone from the open side
		var phone: Vector3 = missions.call("phone_pos", c.phone)
		goals_at.assign([phone + PHONE_SIDE])
		face = Vector3(-1, 0, 0)
		at = phone + PHONE_SIDE - face * 5.0
	if c.has("tag"):
		var spot := _tag_spot(c.tag)
		var wall: Vector3 = spot.normal
		face = wall.cross(Vector3.UP).normalized()
		goals_at.assign([(spot.pos as Vector3) + wall * 1.7])
		at = Vector3(goals_at[0].x, 0.2, goals_at[0].z) - face * 17.0 + wall * 0.8
		g.get("turf")[c.tag] = c.own
		(g.get("collectibles") as Dictionary).erase("owned_" + str(c.tag))
	if bossing:
		face = Vector3(-0.77, 0, -0.64).normalized()
		at -= face * 12.5
	put(at + Vector3.UP * 0.15, face)
	if c.has("crew"):
		crowd.call("spawn_wave", "thug", c.crew, at + face * float(c.near), 5.0, "bot")
	var side := face.cross(Vector3.UP)
	var k := 0
	var foes: Array = c.get("foes", [])
	if shot_id == "parry" and _front_parry:
		foes = [["thug", "", 9.0]]
	for f: Array in foes:
		var up := 6.0 if f[0] == "drone" else 0.1
		var opts := {"tag": "police" if f[0] in ["enforcer", "drone"] else "bot"}
		if f[1] == "shield":
			opts["shield"] = true
		elif f[1] == "heavy":
			opts["heavy"] = true
		elif f[0] == "thug":
			opts["variant"] = f[1]
		crowd.call("spawn", f[0], at + face * float(f[2]) + side * (float(f[3]) if f.size() > 3 else (2.2 * (1.0 if k % 2 else -1.0) if foes.size() > 1 else 0.0)) + Vector3.UP * up, opts)
		k += 1
	if bossing:
		spawn_boss()
		_target = -1
		_stage = 0
		if c.get("open", false):
			for i in 3:
				(boss.get("arena") as Node).call("break_coupling", i)
			boss.call("_drop_shield")
	if c.has("mission"):
		missions.call("start", c.mission)
	if c.has("heat"):
		g.call("add_heat", float(c.heat) + (0.9 if c.heat > 1.0 else 0.0))
	if bossing and int(c.get("phase", 1)) == 3 or c.get("ride", "") == "_ride_dash":
		g.call("add_special", 1.0)
	plan = {}
	_strict = -0.2
	_errand = false
	_homeward = false
	_straight = c.get("kicker", false) or c.get("drop_in", false)
	_recent.clear()
	line = (c.get("line", []) as Array).duplicate()
	_bank_at = BANK_AT * 4
	_carve_wall = 0.0
	_length = 12.0
	_oc_done = true
	_big = -99.0
	_flip = "none"
	_hold = 0.0
	_trick_n = _took
	_flat_t = 0.0
	_lean = 0.0
	_ride_t = 0.0
	_ride_n = 0
	_was = -1
	_alley = false
	clock = 0.0
	hud.visible = not c.get("bare", false)
	hud.call("reset")
	hud.set("money_shown", float(g.get("money")))
	hud.set("_money_delta_t", 0.0)
	((root.get_node("Sfx") as Node).get("_voice") as AudioStreamPlayer).stop()
	(main.get("rig") as Node).call("follow")
	if c.has("intro"):
		await _play_intro(c.intro[0], c.intro[1], c.intro[2] if c.intro.size() > 2 else "")
		return
	if c.has("studio"):
		_play_studio(maxf(0.0, float(c.studio) - PRE))
		return
	if not _views(c).is_empty():
		_view_now = _views(c)[0][0]
		_follow()
	for i in 20: # the camera finds him, the crowd lands
		await process_frame
		if i == 4:
			main.get("look").call("_cut") # the light of the place at once, not the way it eases while riding in
	if c.has("roll"): # he comes in rolling
		s.set("velocity", face * float(c.roll))
	_go_at = _film_time() + float(c.get("wait", 0.0))
	driving = true


func _tag_spot(district: String) -> Dictionary:
	var best: Dictionary = {}
	for spot: Dictionary in city.get("tag_spots"):
		if spot.district == district and (spot.pos as Vector3).y < 4.0 and _open_side(spot):
			best = spot
			break
	return best


func _open_side(spot: Dictionary) -> bool:
	var wall: Vector3 = spot.normal
	var along := wall.cross(Vector3.UP).normalized()
	var from := Vector3(spot.pos.x, 1.0, spot.pos.z) + wall * 1.9
	return cast(from - along * 17.5, from + along * 5.0).is_empty()


# --- hands ----------------------------------------------------------------------

func _drive() -> void:
	if not driving or paused:
		return
	if _film_time() < _go_at:
		s.set("virtual_input", {})
		return
	if st() in [AIR, GRIND] and pos().y > 5.9 and pos().z < -76.0 and absf(pos().x) < 1.5 and not _alley:
		_alley = true
		_note("alley")
	var kind: String = s.get("grab_kind")
	if kind != "" and _was != 99:
		_was = 99
		_note("grab")
	if shot.has("ride"):
		_ride_t += TICK
		clock += TICK
		t += TICK
		var now := st()
		if now != _state:
			_enter(now)
		_state_t += TICK
		s.set("virtual_input", call(shot.ride, _ride_t))
	else:
		super._drive()


func _go(at: Vector3) -> Dictionary:
	var v := {}
	_steer_to(v, at)
	v["fwd"] = 1.0
	return v


func _still(_t: float) -> Dictionary:
	return {}


func _ride_push(_t: float) -> Dictionary:
	return {"fwd": 1.0}


## Left, right, left, with the odd look round.
func _ride_weave(t_: float) -> Dictionary:
	var v := {"fwd": 1.0}
	var turn := sin(t_ * 1.9)
	# he stays on the terrace whatever the rhythm says
	var out := flat(pos() - center)
	if out.length() > 9.0:
		var f := flat(vel()).normalized()
		turn = signf(f.signed_angle_to(-out.normalized(), Vector3.UP))
	if turn > 0.25:
		v["left"] = 1.0
	elif turn < -0.25:
		v["right"] = 1.0
	if opened and _ride_t > shot_secs * 0.72:
		(main.get("rig") as Node).set("_mouse", Vector2(9.0 * cos((_ride_t - shot_secs * 0.72) * 2.4), 0.0))
		_over.lit["look"] = _film_time()
	return v


## A small one and a big one.
func _ride_ollies(t_: float) -> Dictionary:
	var v := _go(center + flat(pos() - center).normalized().rotated(Vector3.UP, 0.8) * 8.0)
	if st() == AIR:
		return {} # turning up there would spin him
	var from: float = shot.run
	for hop: Array in [[from + shot_secs * 0.07, from + shot_secs * 0.2], [from + shot_secs * 0.48, from + shot_secs * 0.68]]:
		if t_ > hop[0] and t_ < hop[1]:
			v["ollie"] = 1.0
	return v


func _pop_flip(t_: float, dir: String) -> Dictionary:
	var v := {"fwd": 1.0}
	var from := clampf(shot_secs * 0.42 - 0.9, 0.9, 1.2)
	var hold := 0.8 if dir != "" else 0.65
	if t_ > from and t_ < from + hold:
		v["ollie"] = 1.0
	elif t_ > from + hold: # rolls it out
		v["fwd"] = 0.0
	if st() == AIR:
		v["fwd"] = 0.0
		if float(s.get("air_time")) > 0.05 and _ride_n < 6: # one tap, in the first air only
			_ride_n += 1
			v["flip"] = 1.0
			if dir != "":
				v[dir] = 1.0
	elif st() == GROUND and _ride_n > 0: # and stays on the terrace
		v = _go(center + flat(pos() - center).normalized().rotated(Vector3.UP, 0.8) * 8.0)
		if flat(vel()).length() > 5.0:
			v["fwd"] = 0.0
			v["back"] = 1.0
	return v


func _ride_flip(t_: float) -> Dictionary:
	return _pop_flip(t_, "")


func _ride_tre(t_: float) -> Dictionary:
	return _pop_flip(t_, "fwd")


## A full ollie, and the board in his hand while he is up there.
func _ride_grab(t_: float) -> Dictionary:
	if st() == AIR:
		var up := float(s.get("air_time"))
		return {"grab": 1.0} if up > 0.05 and up < 0.45 else {}
	var v := {"fwd": 1.0}
	if t_ > 1.0 and t_ < 1.75:
		v["ollie"] = 1.0
	return v


## Up the kicker onto The Loop, and round it.
func _ride_loop(_t: float) -> Dictionary:
	var v := {"fwd": 1.0}
	if st() == GRIND:
		balance(v)
	elif st() == AIR and float(s.get("air_time")) > 0.1:
		return {"grind": 1.0}
	return v


## Up the ribbon round the logo. On the rail he steers against the lean.
func _ride_crown(t_: float) -> Dictionary:
	var v := {"fwd": 1.0}
	if st() == GRIND:
		balance(v)
		_ride_n = 1
		return v
	if _ride_n > 0: # off the end: into the bowl, and on
		if st() == AIR:
			return {}
		v = {}
		_skate(v)
		return v
	var gap := pos().z - 13.0
	if gap < 5.2 and gap > 2.6:
		v["ollie"] = 1.0
	elif gap <= 2.6:
		v["grind"] = 1.0
	return v


## The same, but off early and rolled away clean.
func _ride_crown_home(t_: float) -> Dictionary:
	if st() != GRIND and _ride_n == 0:
		return _ride_crown(t_)
	_ride_n = 1
	var v := {}
	if st() == GRIND and _state_t < (5.0 if shot_id == "hotmoney" else 2.6):
		balance(v)
		return v
	_finish_up(v)
	return v


## Nobody steers. The rail wins.
func _ride_wobble(t_: float) -> Dictionary:
	if st() == GRIND or _ride_n > 0:
		_ride_n = 1
		if st() == GRIND and _state_t < 0.7:
			var v := {"fwd": 1.0}
			balance(v)
			return v
		return {"right" if float(s.get("balance")) >= 0.0 else "left": 0.6} if st() == GRIND else {}
	return _ride_crown(t_)


func _ride_manual(t_: float) -> Dictionary:
	var v := {"fwd": 1.0} if t_ < 1.3 else {}
	if t_ >= 1.3:
		v["manual"] = 1.0
		var b: float = s.get("balance")
		v["fwd"] = clampf(-b * 3.0, 0.0, 1.0)
		v["back"] = clampf(b * 3.0, 0.0, 1.0)
	return v


## Down the street with everything they have behind him.
func _ride_dash(t_: float) -> Dictionary:
	var face: Vector3 = shot.face
	var from: Vector3 = shot.at
	var v := _go(from + face * ((pos() - from).dot(face) + 14.0) + face.cross(Vector3.UP) * 1.6 * sin(t_ * 1.7))
	v["boost"] = 1.0
	return v


## Straight at whoever is nearest. The bot has other ideas when they are a street away.
func _ride_raid(_t: float) -> Dictionary:
	var foe: Node3D = null
	for a: Node3D in crowd.get("actors"): # those on foot: a man on a bike leads him out of the picture
		if is_instance_valid(a) and a.get("alive") and a.get("hostile") and not a.get("mounted") and (foe == null or a.global_position.distance_to(pos()) < foe.global_position.distance_to(pos())):
			foe = a
	if foe == null:
		return _ride_push(_t)
	if flat(foe.global_position - pos()).length() > 7.0:
		return _go(foe.global_position)
	var v := {}
	_brawl(v, foe)
	return v


## Up to the heap by the door, and off to the side of it.
func _ride_rent(_t: float) -> Dictionary:
	if _heard("toast:Rent collected", 0.0) > 0.0:
		return _go(Vector3(24, 0, 135.5))
	return _go(Vector3(5.6, 0, 138.2))


func _ride_flood(_t: float) -> Dictionary:
	var gates: PackedVector3Array = main.get("missions").call("targets")
	return _go(gates[0]) if st() == GROUND and not gates.is_empty() else {"fwd": 1.0}


func _ride_drain(_t: float) -> Dictionary:
	return _go(Vector3(-125.0 + 2.5 * sin(_ride_t * 0.9), 0, pos().z - 12.0))


## The line over the alley from tests/test_lines.gd: round the west roof, then the gap.
func _ride_roof(_t: float) -> Dictionary:
	var way: Array[Vector3] = [Vector3(-25, 0, -112), Vector3(-19, 0, -114.2), Vector3(-6, 0, -114), Vector3(24, 0, -114)]
	if st() == GRIND:
		var b := {"fwd": 1.0}
		balance(b)
		return b
	if _ride_n < way.size() - 1 and flat(pos() - way[_ride_n]).length() < 2.6:
		_ride_n += 1
	var v := _go(way[_ride_n])
	if st() == GROUND and _ride_n >= 2 and pos().x > -18.5 and pos().x < -14.5:
		v["ollie"] = 1.0
	if st() == AIR:
		v["grind"] = 1.0
	return v


func _ride_wire(t_: float) -> Dictionary:
	var v := {"fwd": 1.0}
	if t_ >= 0.1 and t_ < 0.45:
		v["ollie"] = 1.0
	elif t_ >= 0.45:
		v["grind"] = 1.0
	if st() == GRIND:
		balance(v)
	return v


func _nearest_foe() -> Node3D:
	var best: Node3D = null
	for a: Node3D in crowd.get("actors"):
		if is_instance_valid(a) and a.get("alive") and a.get("hostile") and (best == null or a.global_position.distance_to(pos()) < best.global_position.distance_to(pos())):
			best = a
	return best


## Seconds until his swing lands, or 9 when none is coming.
func _due(foe: Node3D) -> float:
	return float(foe.get("strike_at")) - float(foe.get("mode_t")) if foe != null and foe.get("strike_at") is float and int(foe.get("mode")) == 3 else 9.0


## Rolls slowly round him and waits for the ring.
func _circle(foe: Node3D, far: float) -> Dictionary:
	var away := flat(pos() - foe.global_position)
	var v := _go(foe.global_position + away.normalized().rotated(Vector3.UP, 0.9) * far)
	if flat(vel()).length() > 4.0:
		v.erase("fwd")
	return v


## Up to him, then waits for the ring. The camera stays behind, so the warning is in full view.
func _face(foe: Node3D) -> Dictionary:
	var gap := flat(foe.global_position - pos()).length()
	var v := _go(foe.global_position)
	if gap < 6.5 or flat(vel()).length() > 3.0:
		v.erase("fwd")
	if gap < 6.5 and flat(vel()).length() > 1.0:
		v["back"] = 1.0
	return v


func _ride_parry(_t: float) -> Dictionary:
	var foe := _nearest_foe()
	if foe == null:
		return {}
	var v := _face(foe) if _front_parry else {}
	if _due(foe) < 0.2:
		v["attack"] = 1.0
	return v


## Wide round the nearest of them, so the whole patrol stays in the picture.
func _ride_round(_t: float) -> Dictionary:
	var foe := _nearest_foe()
	if foe == null or flat(foe.global_position - pos()).length() > 14.0:
		return _ride_push(_t)
	var away := flat(pos() - foe.global_position)
	var v := _go(foe.global_position + away.normalized().rotated(Vector3.UP, 0.7) * 7.0)
	if _due(foe) < 0.5:
		v["ollie"] = 1.0
	return v


func _ride_dodge(_t: float) -> Dictionary:
	var foe := _nearest_foe()
	if foe == null:
		return {}
	var v := _face(foe)
	var due := _due(foe)
	if due < 0.6 and due > 0.2:
		v["ollie"] = 1.0
	return v


func _ride_blast(_t: float) -> Dictionary:
	var foe := _nearest_foe()
	if foe == null:
		return _ride_push(_t)
	var gap := flat(foe.global_position - pos()).length()
	var v := _go(foe.global_position)
	if gap < 9.0:
		v = _circle(foe, 9.0)
	if fmod(_t, 1.6) < 1.1:
		v["blast"] = 1.0
	return v


func _errand_to(at: Vector3) -> Dictionary:
	var v := _go(at)
	var gap := flat(at - pos()).length()
	if flat(vel()).length() > maxf(1.6, gap * 0.9):
		v["fwd"] = 0.0
		v["back"] = 1.0
	if gap < 2.4:
		v["interact"] = 1.0
	return v


func _ride_phone(_t: float) -> Dictionary:
	return _errand_to(goals_at[0]) if main.get("missions").get("active") == "" else {}


func _ride_tag(_t: float) -> Dictionary:
	var v := _go(goals_at[0] + flat(s.get("heading")) * 2.0)
	if flat(goals_at[0] - pos()).length() < 3.4:
		v["interact"] = 1.0
	if flat(vel()).length() > 5.0:
		v["fwd"] = 0.0
	return v


## The duel bot, saving Overclock for the moment the shot is about.
func _ride_clock(t_: float) -> Dictionary:
	if not is_instance_valid(boss):
		return {}
	if s.get("overclock"):
		return think()
	# until then he keeps his distance, so that nothing throws him just before
	var v := _circle(boss, 10.0)
	# and he waits until nothing is on its way to him
	if t_ > 3.5 and _heard("bail", _film_time() - 2.0 - shot_secs * 0.2) < 0.0 and st() == GROUND and int(boss.get("mode")) in [M_IDLE, M_STUNNED] and float(boss.get("limo_p")) < 0.0:
		v["overclock"] = 1.0 if fmod(t_, 0.2) < 0.1 else 0.0
	return v


# --- menus ----------------------------------------------------------------------

const TOKENS := {KEY_ENTER: "accept", KEY_ESCAPE: "pause", KEY_TAB: "map", KEY_S: "nav", KEY_W: "nav", KEY_E: "tabs", KEY_A: "orbit", KEY_D: "adjust"}

func _tap_key(code: Key, held: float = 0.05) -> void:
	_over.lit[TOKENS.get(code, "")] = _film_time() + held
	await super._tap_key(code, held)


func _pause_for(seconds: float) -> void:
	await create_timer(maxf(0.02, seconds), true, false, true).timeout


## Steps down the page to a row. `pace` is how long each row gets.
func _walk_to(id: String, pace: float, key: Key = KEY_S) -> void:
	var menus: Node = main.get("menus")
	for i in 24:
		if menus.call("selected_id") == id:
			return
		await _tap_key(key)
		await _pause_for(pace)


func _do_title() -> void:
	main.get("menus").set("has_save_override", 0)
	driving = false
	s.set("virtual_input", {})
	main.call("_to_title")
	await _pause_for(float(shot.run) + shot_secs * 0.45)
	await _tap_key(KEY_ENTER) # any key, and New Game is the first row


## The first words of the game, once the narrator is out of the way.
func _do_hello() -> void:
	await _pause_for(2.4)
	main.get("missions").call("start", "m1")


## He listens to her first, then pushes off.
func _ride_first(_t: float) -> Dictionary:
	return {"fwd": 1.0} if _heard("says:DELLA", 0.0) > 0.0 and _film_time() - _heard("says:DELLA", 0.0) > 0.6 else {}


func _do_rebind() -> void:
	var menus: Node = main.get("menus")
	var k := clampf(shot_secs / 5.0, 0.6, 1.4)
	await _pause_for(PRE - 0.45) # it is open when the shot starts
	await _tap_key(KEY_ESCAPE)
	await _pause_for(0.35 * k)
	await _walk_to("settings", 0.12 * k)
	await _tap_key(KEY_ENTER)
	await _pause_for(0.4 * k)
	for i in 4:
		if menus.call("tab_names")[menus.call("tab_index")] == "CONTROLS":
			break
		await _tap_key(KEY_E)
		await _pause_for(0.22 * k)
	await _walk_to("rebind", 0.15 * k)
	await _tap_key(KEY_ENTER)
	await _pause_for(0.6 * k)
	for i in 6:
		await _tap_key(KEY_S)
		await _pause_for(0.3 * k)


func _do_map() -> void:
	await _pause_for(PRE - 0.45) # it is open when the shot starts
	await _tap_key(KEY_TAB)
	# Look back at the last job, then return to the unlocked chase in the next shot.
	for key: Key in [KEY_W, KEY_S]:
		await _pause_for(0.36 * shot_secs)
		await _tap_key(key)
	_note("map:" + str(main.get("menus").call("selected_id")))


func _do_dailies() -> void:
	await _pause_for(PRE - 0.45) # it is open when the shot starts
	await _tap_key(KEY_TAB)
	await _pause_for(0.7)
	await _tap_key(KEY_E)
	await _pause_for(0.6)
	await _walk_to("mission:daily_2", 0.08, KEY_W)
	for i in 2:
		await _pause_for(0.8)
		await _tap_key(KEY_W)


func _do_shop() -> void:
	await _pause_for(PRE - 0.1)
	await _pause_for(0.1)
	main.get("menus").call("open_shop")
	await _pause_for(0.35)
	await _walk_to("buy:balance", 0.3, KEY_D)
	await _pause_for(maxf(0.3, shot_secs * 0.3))
	await _tap_key(KEY_ENTER)
	await _pause_for(shot_secs * 0.25)
	for k: Key in [KEY_S, KEY_A, KEY_A]: # what the money of the longer grinds is for
		await _tap_key(k)
		await _pause_for(0.35)


## The second page of the shop: the most expensive board there is.
func _do_style() -> void:
	var menus: Node = main.get("menus")
	menus.call("open_shop")
	await _pause_for(PRE - 0.1)
	await _tap_key(KEY_E)
	await _pause_for(0.35)
	await _walk_to("good:gold", 0.1, KEY_D)
	await _pause_for(0.45)
	await _tap_key(KEY_ENTER)


## The save has to settle first, or the game calls the raid off again.
func _do_raid() -> void:
	await _pause_for(0.2)
	((main.get("missions") as Node).get("turf") as Node).call("start_raid", shot.raid, "crew")
	await _pause_for(0.3) # they come one a frame; those on foot wait for him down the street
	var ahead := flat(s.get("heading")).normalized()
	var k := 0
	for a: Node3D in crowd.get("actors"):
		if is_instance_valid(a) and a.get("tag") == "raid" and not a.get("mounted"):
			a.global_position = pos() + ahead * (12.0 + 3.0 * k) + ahead.cross(Vector3.UP) * (1.4 if k % 2 else -1.4) + Vector3.UP * 0.1
			a.reset_physics_interpolation()
			k += 1


## Four jobs in a row behind him, and the fifth just done.
func _do_streak() -> void:
	var run: GDScript = load("res://story/hustle_run.gd")
	var now: Dictionary = run.call("state")
	now["n"] = 4
	now["last"] = "job_run"
	await _pause_for(PRE + 1.1)
	run.call("done", "raid", load("res://story/jobs.gd").get("TYPES"))


## The curtain call after the last fight, with the whole city his.
func _do_ending() -> void:
	var held: Dictionary = g.get("collectibles")
	for d: String in g.get("turf"):
		held["owned_" + d] = true
		g.get("turf")[d] = 1.0
	var missions: Node = main.get("missions")
	missions.set("flyovers", true)
	missions.call("_begin_ending")
	missions.set("flyovers", false)
	(missions.get("ending") as Node).set("t", 3.6 - 0.3) # the second district is the first we see


func _do_photo() -> void:
	var wait_for := maxf(PRE, float(shot.run)) + shot_secs * 0.3
	await _pause_for(wait_for)
	await _tap_key(KEY_ESCAPE)
	await _pause_for(0.35)
	await _walk_to("photo", 0.16)
	await _pause_for(0.15)
	await _tap_key(KEY_ENTER)


func _do_shutter() -> void:
	_over.keys = shot.keys if OS.get_environment("KEYS") != "0" else []
	await _tap_key(KEY_A, shot_secs * 0.13)
	await _pause_for(0.1)
	await _tap_key(KEY_ENTER)
	var photo: Node = main.get("menus").get("photo")
	var until := _film_time() + shot_secs + 1.0
	while _film_time() < until: # "Saved to" spells out the home folder of whoever films
		photo.set("saved_t", 0.0)
		await process_frame


# --- cameras --------------------------------------------------------------------

## Own camera from a to b, eased, eyes moving from c to d, for as long as the shot runs.
func _glide(a: Vector3, b: Vector3, c: Vector3, d: Vector3, seconds: float, fov: float = 62.0) -> void:
	_camera_job += 1
	var job := _camera_job
	_cam.fov = fov
	_cam.make_current()
	var from := _film_time()
	while job == _camera_job:
		var k := clampf((_film_time() - from) / seconds, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k) * 0.5 + k * 0.5
		_cam.look_at_from_position(a.lerp(b, e), c.lerp(d, e))
		await process_frame


func _do_fly() -> void:
	(main.get("visual") as Node3D).visible = true
	var f: Array = shot.fly
	_glide(f[0], f[1], f[2], f[3], shot_secs + PRE + 0.1)


func _do_portrait() -> void:
	var h := pos()
	var f := flat(s.get("heading")).normalized()
	var left := -f.cross(Vector3.UP)
	_glide(h + f * 2.3 + left * 1.5 + Vector3.UP * 1.25, h + f * 1.7 - left * 0.3 + Vector3.UP * 1.5, h + Vector3.UP * 1.0, h + Vector3.UP * 1.45, shot_secs + shot.run, 46.0)


func _do_crown() -> void:
	_glide(Vector3(-15.5, 3.4, 11.5), Vector3(-14.5, 3.6, 10.0), Vector3(-2.5, 2.8, 0), Vector3(-2.5, 3.0, -0.5), 12.0, 58.0)


func _do_star() -> void:
	var at := Vector3(-25.0, 4.3, -20.6)
	for e: Dictionary in load("res://world/parks/secrets.gd").get("LIST"):
		if e.id == "tightrope":
			at = e.pos
	_glide(at + Vector3(7.0, -2.0, 9.0), at + Vector3(1.6, -0.9, 2.2), at + Vector3.DOWN * 0.4, at + Vector3.DOWN * 0.45, shot_secs + 0.2, 52.0)


func _do_voss() -> void:
	bossing = false
	main.get("look").call("cine", "villain", 0.0, {"subject": boss, "side": 1.0, "blur": 0.0, "key": [Color(1.0, 0.84, 0.6), 3.4], "key_at": Vector2(48, 30), "ambient": 0.8}) # the light of his own film
	var lamps: Node = main.get("look").get("_cinema")
	lamps.set("_follow", false) # his feet are up on the throne: they follow his chest
	_camera_job += 1
	var job := _camera_job
	_cam.fov = 48.0
	var from := _film_time()
	while job == _camera_job and is_instance_valid(boss):
		var k := (_film_time() - from) / (shot_secs + 0.6)
		var chest: Vector3 = boss.call("focus_point")
		var front := flat(pos() - chest).normalized() # he faces the skater
		lamps.set("_spot", chest)
		_cam.look_at_from_position(chest + front.rotated(Vector3.UP, 0.55 - k * 0.4) * lerpf(9.0, 5.6, clampf(k, 0.0, 1.0)) + Vector3.UP * 0.4, chest + Vector3.UP * 0.2)
		_cam.make_current()
		await process_frame


## A moment of an opening film, without its voices and its score: the cut lays its own under it.
func _play_intro(name_: String, into: float, cut: String) -> void:
	_intro = (load("res://intro/intro.gd" if cut == "" else "res://intro/cut_%s.gd" % cut) as GDScript).new()
	main.add_child(_intro)
	_intro.call("play")
	for row: Array in _intro.get("SHOTS"):
		if row[1] == name_: # its own first half second is part of the shot, so the run-up comes out of the one before
			_intro.call("seek", maxf(0.0, float(row[0]) + into - PRE))
	_intro.set("_line", 99)
	(_intro.get("_score") as AudioStreamPlayer).stop()
	(_intro.get("titles") as Node).call("clear")


## The company's logo, with its own sound.
func _play_studio(from: float) -> void:
	_studio = CanvasLayer.new()
	_studio.layer = 50
	root.add_child(_studio)
	var logo: Control = (load("res://intro/studio.tscn") as PackedScene).instantiate()
	_studio.add_child(logo)
	logo.call("play")
	logo.set("t", from)
	(logo.get("_sound") as AudioStreamPlayer).seek(from)


## VIEWS=0 films everything with the game's camera: the pictures in the docs show what a player sees.
func _views(c: Dictionary) -> Array:
	return c.get("view", []) if OS.get_environment("VIEWS") != "0" else []


## The angles of a shot, one after the other: [name, when, delay]. `when` is seconds since the shot opened, or
## an event ("state:2", "ko") and the delay after it; a negative delay cannot see ahead and waits for the next try.
func _view(list: Array) -> void:
	var take := _takes
	var since := _film_time()
	for v: Array in list:
		if v.size() > 1:
			if v[1] is String:
				var ahead: float = v[2] if v.size() > 2 else 0.0
				var known := float(_heard_last.get(shot_id + str(v[1]), -1.0))
				while take == _takes:
					var at := _heard(v[1], since)
					if ahead < 0.0 and known >= 0.0 and _film_time() >= since + known + ahead or at >= 0.0 and _film_time() >= at + ahead:
						break
					if at >= 0.0:
						_heard_last[shot_id + str(v[1])] = at - since
					await process_frame
			else:
				while take == _takes and _film_time() < _open_at + float(v[1]):
					await process_frame
		if take != _takes:
			return
		if v[0] != _view_now or v.size() == 1:
			_view_now = v[0]
			_follow()


func _aim_foe() -> Vector3:
	var foe := boss if is_instance_valid(boss) else _nearest_foe()
	return foe.global_position if foe != null and foe.global_position.distance_to(pos()) < 11.0 else pos() + flat(s.get("heading")) * 2.0


## Films him from somewhere else than behind. "" is the game's camera. It never goes through a wall.
func _follow() -> void:
	_camera_job += 1
	var job := _camera_job
	var name_ := _view_now
	if name_ == "":
		_cam.current = false
		if g.get("camera") is Camera3D:
			(g.get("camera") as Camera3D).make_current()
		return
	var fwd := flat(vel()).normalized() if flat(vel()).length() > 1.5 else flat(s.get("heading")).normalized()
	var hand := 1.0
	var at := pos()
	var tripod := Vector3.INF
	var turned := -9.0
	var first := true
	while job == _camera_job:
		var p := pos()
		var go := flat(vel()).normalized() if flat(vel()).length() > 1.5 else flat(s.get("heading")).normalized()
		fwd = fwd.slerp(go, 0.045).normalized() if fwd.dot(go) > -0.95 else go
		var right := fwd.cross(Vector3.UP)
		at = p if first else at.lerp(p, 0.35)
		var eye := Vector3.ZERO
		var look := at + Vector3.UP * 0.95
		var fov := 58.0
		match name_:
			"front":
				eye = at + fwd * 4.4 + right * hand * 1.5 + Vector3.UP * 1.0
			"side":
				eye = at + right * hand * 4.0 + fwd * 1.1 + Vector3.UP * 1.0
				look += fwd * 0.35
			"low":
				eye = at + fwd * 2.1 + right * hand * 2.3 + Vector3.UP * 0.32
				fov = 66.0
			"under": # the board is what it is about
				eye = at + right * hand * 2.0 + fwd * 1.0 + Vector3.UP * 0.35
				look = at + Vector3.UP * 0.5
				fov = 54.0
			"quarter":
				eye = at - fwd * 2.6 + right * hand * 2.6 + Vector3.UP * 1.25
				look += fwd * 1.2
			"high":
				eye = at - fwd * 2.8 + right * hand * 2.6 + Vector3.UP * 3.0
				look += fwd * 1.6
			"fight": # both of them, from the side
				var foe := _aim_foe()
				var mid := (at + foe) * 0.5
				var line_ := flat(foe - at)
				var off := line_.normalized().cross(Vector3.UP) if line_.length() > 0.6 else right
				if first:
					hand = 1.0 if off.dot(right) >= 0.0 else -1.0
				off = right * hand if off.dot(right) * hand < 0.2 else off * signf(off.dot(right)) * hand
				eye = mid + off * clampf(line_.length() * 0.8 + 2.9, 3.8, 7.5) + Vector3.UP * 1.25
				look = mid + Vector3.UP * 1.0
			"tripod": # stands where he is about to pass
				if tripod == Vector3.INF:
					tripod = at + flat(vel()) * 0.9 + right * 2.8 + Vector3.UP * 0.75
				eye = tripod
				fov = 52.0
			"phone": # the ringing phone large in front, and he rides up to it
				var booth := goals_at[0] - PHONE_SIDE
				booth.y = 0.2 # phone_pos() probes down and lands on the top of the post itself
				eye = booth + Vector3(3.3, 1.5, 0.1)
				look = booth + PHONE_SIDE * 0.5 + Vector3.UP * 1.3
				fov = 46.0
			"heap": # the rent, and he rides up to it
				eye = Vector3(10.5, 1.8, 135.2)
				look = at.lerp(Vector3(5.6, 0.0, 138.7), 0.6) + Vector3.UP * 0.6
				fov = 62.0
		var chest := at + Vector3.UP * 1.0
		var ray := (eye - chest).normalized()
		var hit := cast(chest + ray * 0.7, eye + ray * 0.3) # what touches him does not count
		if first and not hit.is_empty() and name_ not in ["tripod", "heap", "phone"] and (hit.position as Vector3).distance_to(chest) < 2.4:
			hand = -hand # a wall on this side: from the other one
			first = false
			continue
		if not hit.is_empty() and name_ not in ["heap", "phone"]:
			eye = chest.lerp(hit.position, 0.88)
			if eye.distance_to(chest) < 2.2 and name_ != "tripod":
				# no room here. From the other side, or, when that is no better, over his shoulder; cut, do not glide through him
				if _film_time() - turned > 1.2:
					turned = _film_time()
					hand = -hand
					first = true
					continue
				eye = at - fwd * 3.0 + right * hand * 0.9 + Vector3.UP * 2.1
		_cam.fov = fov
		var place := eye if first or tripod != Vector3.INF else _cam.global_position.lerp(eye, 0.22)
		if place.distance_to(look) > 0.2:
			_cam.look_at_from_position(place, look if first else _looked.lerp(look, 0.4))
		_looked = look if first else _looked.lerp(look, 0.4)
		if first:
			_cam.make_current()
		first = false
		await process_frame


# --- what is drawn on top ---------------------------------------------------------

## The keys he is holding, on both devices, and the cards. Drawn with the game's own kit.
class Overlay extends Control:
	const LABELS := {"fwd": "FORWARD", "ollie": "OLLIE", "flip": "FLIP", "grab": "GRAB", "grind": "GRIND", "manual": "MANUAL", "boost": "BOOST", "overclock": "OVERCLOCK",
		"attack": "BASH", "blast": "COIN BLASTER", "interact": "HOLD TO USE", "steer": "BALANCE", "move": "PUSH AND STEER", "look": "LOOK", "pause": "PAUSE", "map": "MAP",
		"nav": "MOVE", "accept": "SELECT", "tabs": "NEXT TAB", "orbit": "TURN CAMERA", "adjust": "CHANGE"}
	const PAIRS := {"steer": ["left", "right"], "move": ["fwd", "left", "back", "right"]}
	const LOGO := preload("res://assets/tex/logo.png")

	var bot: Object
	var keys: Array = []
	var card: Dictionary = {}
	var lit: Dictionary = {} ## token -> film time until which it glows
	var _glow: Dictionary = {}
	var _age := 0.0
	var _seen: Dictionary = {}

	func _process(_dt: float) -> void:
		if card != _seen:
			_seen = card
			_age = 0.0
		_age += 1.0 / 60.0
		queue_redraw()

	func _pressed(action: String) -> bool:
		if float(lit.get(action, -1.0)) + 0.16 > float(bot.call("_film_time")):
			return true
		var now: Dictionary = bot.s.get("_now")
		if bot.paused:
			return false
		for a: String in PAIRS.get(action, [action]):
			if float(now.get(a, 0.0)) > 0.3:
				return true
		return false

	func _on_keys(action: String) -> String:
		match action:
			"move": return "W A S D"
			"look": return "MOUSE"
			"orbit": return "A D"
			"attack": return "E MOUSE1"
			"blast": return "F MOUSE2"
		# by the key itself: some keyboards without a layout give Ctrl another name
		for e in InputMap.action_get_events(action) if InputMap.has_action(action) else []:
			if e is InputEventKey and (e as InputEventKey).physical_keycode & KEY_SPECIAL:
				var said := OS.get_keycode_string((e as InputEventKey).physical_keycode)
				return Kit.KEY_NAMES.get(said, said.to_upper())
		return bot.Kit.key_label(action)

	func _on_pad(action: String) -> String:
		match action:
			"move": return "LS"
			"look": return "RS"
			"orbit": return "LS"
		return bot.Kit.key_label(action)

	func _draw() -> void:
		if not card.is_empty():
			_draw_card()
			return
		if keys.is_empty():
			return
		var h := 46.0
		var step := 60.0
		var kw := 0.0
		var pw := 0.0
		var tw := 0.0
		for a: String in keys:
			kw = maxf(kw, Kit.token_width(_on_keys(a), h))
			Kit.using_pad = true
			pw = maxf(pw, Kit.token_width(_on_pad(a), h))
			Kit.using_pad = false
			tw = maxf(tw, Kit.text_size(LABELS[a], 28, Kit.NUM).x)
		var w := kw + pw + tw + 104.0
		# riding: between the small map and the skater, the combo owns the right. In menus: over there, the hints own the left.
		var menu: bool = bot.main.get("menus").get("page") != ""
		var r := Rect2(size.x - 36.0 - w if menu else 330.0, size.y - 36.0 - step * keys.size() - 12.0, w, step * keys.size() + 12.0)
		Kit.panel(self, r, Color(Kit.GLASS, 0.86), Kit.BLUE, 14)
		var y := r.position.y + 6.0 + step * 0.5
		for a: String in keys:
			var on := move_toward(float(_glow.get(a, 0.0)), 1.0 if _pressed(a) else 0.0, 0.34)
			_glow[a] = on
			if on > 0.0:
				draw_colored_polygon(Kit.bar_points(Rect2(r.position.x + 8, y - step * 0.5 + 3, w - 16, step - 6)), Color(Kit.BLUE, on * 0.9))
			var x := r.position.x + 24.0
			Kit.token(self, Vector2(x, y), _on_keys(a), h)
			x += kw + 18.0
			Kit.using_pad = true
			Kit.token(self, Vector2(x, y), _on_pad(a), h)
			Kit.using_pad = false
			x += pw + 20.0
			Kit.text(self, Vector2(x, y + 10), LABELS[a], 28, Kit.WHITE.lerp(Kit.INK, on), Kit.NUM, 0, 0.0 if on > 0.5 else 0.7)
			y += step

	func _draw_card() -> void:
		var a := Kit.ease_out(_age / 0.22)
		var slide := (1.0 - a) * 160.0
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.004, 0.01, 0.028, 0.45))
		match card.kind:
			"download": _download(a, slide)
			"windows": _steps(a, slide, "WINDOWS", "Windows protected your PC", ["Click More info", "Click Run anyway"], "NeonGrind-windows.zip")
			"mac": _steps(a, slide, "MAC", "Apple could not verify the app", ["Open it once and close the warning", "System Settings, Privacy & Security", "Click Open Anyway"], "NeonGrind-macos.zip")
			"end": _end(a)

	func _download(a: float, slide: float) -> void:
		var x := 330.0 - slide
		Kit.text(self, Vector2(x, 480), "github.com/shoemoney/neon-grind/releases", 44, Color(Kit.SKY, a), Kit.BOLD)
		var rows := [["WINDOWS", "NeonGrind-windows.zip"], ["LINUX", "NeonGrind-linux.tar.xz"], ["MAC", "macOS 14 or later, Apple Silicon"]]
		for i in 3:
			var k := Kit.ease_out((_age - 0.25 - i * 0.12) / 0.25)
			var hot := int(_age * 0.8) % 4 == i + 1
			var r := Rect2(x + (1.0 - k) * 120.0, 520 + i * 128, 1260, 108)
			Kit.panel(self, r, Color(Kit.BLUE_DEEP if hot else Kit.GLASS, 0.92 * k), Color(Kit.BLUE, k), 20)
			Kit.text(self, Vector2(r.position.x + 44, r.get_center().y + 20), rows[i][0], 56, Color(Kit.WHITE, k), Kit.NUM)
			Kit.text(self, Vector2(r.end.x - 48, r.get_center().y + 14), rows[i][1], 40, Color(Kit.WHITE if hot else Kit.SKY, k), Kit.BOLD, 2)

	func _steps(a: float, slide: float, head: String, warning: String, steps: Array, file: String) -> void:
		var x := 330.0 - slide
		Kit.text(self, Vector2(x, 350), head, 84, Color(Kit.WHITE, a), Kit.WORDMARK)
		Kit.text(self, Vector2(x + 1260, 346), file, 40, Color(Kit.SKY, a), Kit.BOLD, 2)
		Kit.panel(self, Rect2(x, 384, 1260, 92), Color(Kit.GLASS, 0.92 * a), Color(Kit.AMBER, a), 18)
		Kit.text(self, Vector2(x + 44, 443), "It says: \"%s\"" % warning, 36, Color(Kit.AMBER, a), Kit.BODY)
		for i in steps.size():
			var k := Kit.ease_out((_age - 0.7 - i * (0.5 + 0.35 * steps.size())) / 0.25)
			var r := Rect2(x + (1.0 - k) * 120.0, 500 + i * 118, 1260, 100)
			Kit.panel(self, r, Color(Kit.GLASS, 0.92 * k), Color(Kit.BLUE, k), 20)
			Kit.text(self, Vector2(r.position.x + 60, r.get_center().y + 17), str(i + 1), 50, Color(Kit.BLUE, k), Kit.NUM, 1)
			Kit.text(self, Vector2(r.position.x + 110, r.get_center().y + 15), steps[i], 42, Color(Kit.WHITE, k), Kit.BOLD)

	func _end(a: float) -> void:
		var k := Kit.ease_out(_age / 0.5)
		var s_ := 330.0
		draw_texture_rect(LOGO, Rect2(size.x * 0.5 - s_ * 0.5, 190 - (1.0 - k) * 40.0, s_, s_), false, Color(1, 1, 1, k))
		Kit.text(self, Vector2(size.x * 0.5, 660), "NEON GRIND", 150, Color(Kit.WHITE, a), Kit.WORDMARK, 1)
		draw_colored_polygon(Kit.bar_points(Rect2(size.x * 0.5 - 420, 690, 840 * Kit.ease_out((_age - 0.3) / 0.5), 9)), Color(Kit.BLUE, a))
		Kit.text(self, Vector2(size.x * 0.5, 770), "github.com/shoemoney/neon-grind", 50, Color(Kit.SKY, Kit.ease_out((_age - 0.5) / 0.4)), Kit.BOLD, 1)
