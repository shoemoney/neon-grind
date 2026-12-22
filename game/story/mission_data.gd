class_name MissionData
extends RefCounted
## Story campaign as data. A step is a list of goals (all must be met) plus optional time limit, lines and spawns.

## Used when the city has no mark of that name.
const MARKS: Dictionary = {
	"spawn": Vector3(0, 0.2, 38), "plaza": Vector3(0, 0.2, 20), "hq": Vector3(0, 0.2, 80), "shop": Vector3(14, 0.2, 80),
	"yard": Vector3(100, 0.2, 100), "heights": Vector3(100, 0.2, -90), "boss_arena": Vector3(125, 6.0, -130),
	"cut": Vector3(-125, -5, 0), "cut_north": Vector3(-125, -5, -150), "cut_south": Vector3(-125, -5, 150),
	"neon_row": Vector3(0, 0.2, -100), "roof_west": Vector3(-28, 6, -115), "roof_east": Vector3(28, 6, -115),
	"loop_a": Vector3(0, 7.5, -60), "loop_b": Vector3(60, 7.5, 0), "loop_c": Vector3(0, 7.5, 60), "loop_d": Vector3(-60, 7.5, 0),
}

static func missions() -> Array[Dictionary]:
	return [
		{"id": "m1", "title": "Fresh Grip", "blurb": "Shake off the rust in Diamond Plaza.", "reward": 500, "mark": "spawn", "safe": true, "steps": [
			{"say": "m1_intro", "goals": [{"type": "push", "text": "Push   [W]  /  (Left Stick Up)"}]},
			{"say": "m1_ollie", "goals": [{"type": "ollie", "text": "Ollie   [Space]  /  (A)"}]},
			{"say": "m1_flip", "goals": [{"type": "flip", "text": "Flip in the air   [J]  /  (X)"}]},
			{"say": "m1_grind", "goals": [{"type": "grind", "metres": 8.0, "text": "Grind the long rail   [L]  /  (Y)"}]},
			{"say": "m1_manual", "goals": [{"type": "manual", "seconds": 0.5, "text": "Manual to link   [Ctrl]  /  (RB)"}]},
			{"say": "m1_bank", "goals": [{"type": "bank", "score": 2000, "text": "Bank a 2,000 combo: flip [J]/(X), grind [L]/(Y), manual [Ctrl]/(RB)"}]},
		], "outro": ["m1_done"]},
		{"id": "m2", "title": "Paint the Town", "blurb": "Cover four Razorback tags.", "reward": 1000, "mark": "hq", "steps": [
			{"say": "m2_intro", "goals": [{"type": "tag", "count": 4, "text": "Tag Razorback walls: hold [C] / (L3)"}]},
		], "outro": ["m2_outro"]},
		{"id": "m3", "title": "Drainage", "blurb": "Race the courier route down The Cut.", "reward": 1500, "mark": "cut_south", "steps": [
			{"say": "m3_intro", "time": 45.0, "goals": [{"type": "race", "gates": 12, "text": "Skate through the gates"}]},
		], "outro": ["m3_outro"]},
		{"id": "m4", "title": "Sky Tax", "blurb": "Collect Voss's stash from The Loop.", "reward": 2000, "mark": "neon_row", "steps": [
			{"say": "m4_intro", "goals": [{"type": "collect", "count": 5, "text": "Grab money bags"}, {"type": "grind", "metres": 150.0, "text": "Grind"}]},
		], "outro": ["m4_outro"]},
		{"id": "m5", "title": "Repo Men", "blurb": "Wreck the Razorback Yard.", "reward": 2500, "mark": "yard", "steps": [
			{"say": "m5_intro", "spawn": {"kind": "thug", "count": 8, "at": "yard"}, "goals": [
				{"type": "destroy", "count": 6, "text": "Smash loot crates [E] / LMB"}, {"type": "defeat", "count": 8, "text": "Down gang members"}]},
		], "outro": ["m5_outro"]},
		{"id": "m6", "title": "Hot Wheels", "blurb": "Skitch a limo and steal its data drive.", "reward": 3000, "mark": "shop", "steps": [
			{"say": "m6_intro", "goals": [{"type": "skitch", "metres": 150.0, "text": "Skitch the limo: hold [C] / (L3) behind it"}]},
			{"say": "m6_drive", "goals": [{"type": "escape", "heat": 3, "text": "Lose Nova: break away and hide"}]},
		], "outro": ["m6_outro"]},
		{"id": "m7", "title": "Special Delivery", "blurb": "Yard to Heights, ninety seconds.", "reward": 3500, "mark": "yard", "steps": [
			{"goals": [{"type": "goto", "at": "yard", "radius": 5.0, "text": "Pick up at the Yard"}]},
			{"say": "m7_intro", "time": 90.0, "bail_penalty": 8.0, "combo_bonus": 1000, "goals": [{"type": "goto", "at": "heights", "radius": 5.0, "text": "Deliver the drive to Chrome Heights"}]},
		], "outro": ["m7_outro"]},
		{"id": "m8", "title": "Hostile Takeover", "blurb": "Take the tower back from Baron Voss.", "reward": 10000, "mark": "heights", "steps": [
			{"goals": [{"type": "goto", "at": "boss_arena", "radius": 12.0, "text": "Reach the top terrace"}]},
			{"say": "m8_intro", "then": "m8_reply", "spawn": {"kind": "enforcer", "count": 3, "at": "boss_arena"}, "goals": [{"type": "survive", "seconds": 20.0, "text": "Survive Voss's bodyguards"}]},
			{"goals": [{"type": "boss", "at": "boss_arena", "hp": 600.0, "text": "Take down Baron Voss"}]},
		], "outro": ["m8_outro", "m8_free"]},
	]
