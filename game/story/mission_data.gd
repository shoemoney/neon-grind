class_name MissionData
extends RefCounted
## Story campaign as data. A step is a list of goals (all must be met) plus optional time limit, lines and spawns.

## Used when the city has no mark of that name.
const MARKS: Dictionary = {
	"spawn": Vector3(0, 0.2, 38), "plaza": Vector3(0, 0.2, 20), "hq": Vector3(0, 0.2, 80), "shop": Vector3(14, 0.2, 80),
	"yard": Vector3(100, 0.2, 100), "heights": Vector3(100, 0.2, -90), "boss_arena": Vector3(125, 6.0, -130),
	"cut": Vector3(-125, -5, 0), "cut_north": Vector3(-125, -5, -150), "cut_south": Vector3(-125, -5, 150),
	"neon_row": Vector3(0, 0.2, -100),
	"voss_step": Vector3(98, 6.1, -130), # on the terrace, a few metres short of where he stands
	"mega_foot": Vector3(157, 0.2, -138), # the bottom of the way up the Mega Ramp
	"roof_west": Vector3(-28, 6, -115), "roof_east": Vector3(28, 6, -115),
	"north_gate": Vector3(6, 0.2, -50), # the edge of the Plaza: two pink walls stand open across the road
	"loop_a": Vector3(0, 7.5, -60), "loop_b": Vector3(60, 7.5, 0), "loop_c": Vector3(0, 7.5, 60), "loop_d": Vector3(-60, 7.5, 0),
}

## The 30 diamond logos. Saves remember them by number, so the order never changes: 1.0 had these spots.
const LOGOS: Array[Vector3] = [
	Vector3(150.1, 18.3, -80.15), Vector3(8.99, 9.9, 60.0), Vector3(-35.89, 9.9, 60.0),
	Vector3(60.0, 9.88, 14.54), Vector3(53.63, 9.88, 58.58), Vector3(-60.0, 9.87, 34.07),
	Vector3(60.0, 9.86, -30.34), Vector3(-60.0, 9.83, -10.81), Vector3(39.62, 9.82, -60.0),
	Vector3(-57.6, 9.8, -55.17), Vector3(-5.27, 9.77, -60.0), Vector3(-16.3, 8.88, 139.9),
	Vector3(19.7, 8.88, 139.9), Vector3(-31.0, 8.83, -154.25), Vector3(25.0, 8.83, -154.25),
	Vector3(79.05, 8.63, -127.0), Vector3(113.23, 8.63, -151.79), Vector3(-40.0, 8.36, -123.0),
	Vector3(40.0, 8.36, -123.0), Vector3(-0.01, 8.3, -114.0), Vector3(-20.0, 8.0, -94.0),
	Vector3(36.0, 8.0, -94.0), Vector3(123.43, 7.44, -124.01), Vector3(82.0, 7.43, -158.0),
	Vector3(81.25999, 6.78, -83.0), Vector3(103.6, 6.77, 81.15), Vector3(131.8, 6.77, 81.15),
	Vector3(122.27, 6.53, 131.75), Vector3(99.87, 6.27, 152.65), Vector3(-29.03, 4.52, -44.2),
]

## What to press, for a player who has been stuck on a goal for a while. Only shown then.
const HINTS: Dictionary = {
	"push": "Hold [W]  /  (Left Stick Up). That is all it takes.",
	"ollie": "Hold [Space] or (A) to crouch, let go to pop. Longer hold, higher pop.",
	"flip": "Pop first, then tap [J] or (X) while you are in the air.",
	"grind": "Roll at a rail, pop, and press [L] or (Y) as you come down on it. Steer against the lean.",
	"manual": "Let go of [W], then hold [Ctrl] or (RB) as you roll. Then tap forward and back to stay level.",
	"bank": "Flip onto a rail, flip off it, land in a manual. Let it end and roll clean to bank.",
	"crew": "[E] or a tap of (B) swings the board. A gold ring round him means he is about to hit: swing now.",
	"tag": "Follow the marker to a pink wall and hold [C] or (L3) beside it.",
	"race": "Stay in the middle and keep pushing. Every fall costs you ten metres.",
	"collect": "The blue ramps by the crossings throw you up onto The Loop.",
	"hop": "Get right behind a car and hold [C] or (L3).",
	"chase": "Boost with [Shift] or (RT). Combos refill it.",
	"destroy": "Ride through the crates at full speed.",
	"defeat": "Above walking pace, one swing of the board is enough: [E].",
	"skitch": "Come up behind the long car and hold [C] or (L3).",
	"escape": "Get out of their sight and stay there. Rooftops and The Cut are good for that.",
	"power": "The amber rails. Grind each one for four metres.",
	"stealth": "Wait for the light to swing away, then go.",
	"takedown": "Hit him fast: more speed, harder swing.",
	"defend": "Anyone at the door is a problem. Start there.",
	"line": "Hold a manual on the flat and hop to the next one before you tip.",
	"leave": "Any way out will do. Follow the marker and keep pushing.",
	"goto": "Follow the marker. The map is on [Tab].",
	"flight": "Roll straight off the top and let the ramp throw you. [K] or (B) grabs the board for more.",
	"boss": "Watch the ground: it shows where he hits. Swing when he is stunned.",
	"survive": "Keep moving. They only knock you down when you are slow.",
}

## For somebody Voss has beaten twice in a row, by the part of the fight he is in.
const VOSS_ADVICE: Dictionary = {
	1: "Do not chase him, sugar. Go rail to rail, and get off the red lane the moment it lights.",
	2: "Let him miss first. Stay moving, turn out of his charge, then hit him while he is open.",
	3: "Keep your distance until he is spent. Red beam, jump. Gold beam, duck. Then Overclock.",
}
## What takes the edge off that fight, in this order.
const VOSS_GEAR: Array[String] = ["armor", "blaster", "overclock"]

## Down The Cut along its pipes: ride the line and every gate is on a grind.
static func _gates(spots: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for s: Array in spots:
		out.append(Vector3(s[0], -5.0, s[1]))
	return out

static func missions() -> Array[Dictionary]:
	return [
		{"id": "m1", "title": "Fresh Grip", "blurb": "Shake off the rust in Diamond Plaza.", "reward": 1000, "mark": "spawn", "safe": true, "combo": 4000, "greet": true, "stakes": "s_m1", "steps": [
			{"say": "m1_intro", "goals": [{"type": "push", "text": "Push   [W]  /  (Left Stick Up)"}]},
			{"say": "m1_ollie", "goals": [{"type": "ollie", "text": "Ollie   [Space]  /  (A)"}]},
			{"say": "m1_flip", "goals": [{"type": "flip", "text": "Flip in the air   [J]  /  (X)"}]},
			{"say": "m1_grind", "line_up": true, "goals": [{"type": "grind", "metres": 8.0, "text": "Pop, then hold [L]  /  (Y) over the long rail"}]},
			{"say": "m1_manual", "goals": [{"type": "manual", "seconds": 0.5, "text": "Manual to link: let go of [W], hold [Ctrl]  /  (RB)"}]},
			{"say": "m1_bank", "goals": [{"type": "bank", "score": 2000, "rail": true, "text": "One combo: flip [J]/(X) onto the rail [L]/(Y), flip off, manual [Ctrl]/(RB)"}], "finale": "party"},
		], "outro": ["m1_done"]},
		{"id": "m2", "title": "Paint the Town", "blurb": "Cover four Razorback tags, then skate until the whole Plaza flips.", "reward": 1000, "combo": 6000, "mark": "north_gate", "stakes": "s_m2", "steps": [
			{"say": "m2_intro", "aside": 0.22, "goals": [{"type": "tag", "count": 4, "walls": [11, 10, 8, 9], "text": "Tag Razorback walls: hold [C] / (L3) as you roll past"}]},
			{"say": "m2_sign", "line_up": true, "finale": "walls", "goals": [{"type": "bank", "score": 2500, "rail": true, "text": "Sign it: one big combo turns the Plaza blue"}]},
		], "outro": ["m2_outro"]},
		{"id": "m3", "title": "Drainage", "blurb": "Outrun the flood down the courier route.", "reward": 1200, "fast": 30.0, "opening": true, "mark": "cut_south", "stakes": "s_m3", "steps": [
			{"say": "m3_intro", "time": 35.0, "flood": true, "roll": true, "goals": [{"type": "race", "gates": 6, "points": _gates([[-125, 108], [-129.5, 90], [-122, 74], [-120.5, 56], [-120.5, 36], [-129, 14]]), "text": "Outrun the flood"}]},
			{"time": 32.0, "flood": true, "roll": true, "charges": true, "finale": "dam", "goals": [{"type": "race", "gates": 6, "points": _gates([[-130, -6], [-132.6, -32], [-121, -54], [-121, -76], [-129, -94], [-125, -112]]), "text": "Checkpoint. It is still coming"}]},
		], "outro": ["m3_outro"]},
		{"id": "m4", "title": "Sky Tax", "blurb": "Collect Voss's stash from The Loop.", "reward": 1500, "combo": 8000, "mark": "neon_row", "stakes": "s_m4", "steps": [
			{"say": "m4_intro", "goals": [{"type": "collect", "count": 5, "text": "Bags on The Loop: up a blue ramp, hold [L]/(Y)"}, {"type": "grind", "metres": 150.0, "text": "Metres of grind"}], "finale": "crash"},
		], "outro": ["m4_outro"]},
		{"id": "m9", "title": "Rush Hour", "blurb": "Hop a moving convoy and run down Voss's courier.", "reward": 1800, "fast": 35.0, "mark": "plaza", "steps": [
			{"say": "m9_intro", "goals": [{"type": "hop", "count": 3, "text": "Ride 3 convoy cars: skitch [C]/(L3) or land on the roof"}]},
			{"say": "m9_mid", "time": 45.0, "roll": true, "finale": "crash", "goals": [{"type": "chase", "seconds": 5.0, "text": "Stay on the courier"}]},
		], "outro": ["m9_outro"]},
		{"id": "m5", "title": "Repo Men", "blurb": "Wreck the Razorback Yard.", "reward": 2000, "combo": 9000, "mark": "yard", "stakes": "s_m5", "steps": [
			{"say": "m5_intro", "then": "yard_hey", "spawn": {"kind": "thug", "count": 8, "at": "yard", "last": "brute"}, "goals": [
				{"type": "destroy", "count": 6, "text": "Wreck loot crates: ride through at speed or swing [E]"}, {"type": "defeat", "count": 8, "text": "Down gang members"}], "finale": "boom"},
			{"say": "m5_fuse", "fuse": true, "time": 14.0, "goals": [{"type": "leave", "at": "yard", "metres_out": 48.0, "text": "The crates were full of fuel. Get out of the Yard!"}], "finale": "yard_boom"},
		], "outro": ["m5_outro"]},
		{"id": "m10", "title": "Blackout", "blurb": "Grind the power rails dark, then slip past the drones.", "reward": 2800, "fast": 55.0, "mark": "plaza", "steps": [
			{"say": "m10_intro", "goals": [{"type": "power", "count": 3, "metres": 4.0, "district": "Diamond Plaza", "text": "Grind the power rails"}]},
			{"say": "m10_dark", "blackout": "Diamond Plaza", "goals": [{"type": "stealth", "at": "hq", "radius": 5.0, "text": "Get to HQ unseen: stay out of the drone lights"}]},
		], "outro": ["m10_outro"]},
		{"id": "m6", "title": "Tailgating", "blurb": "Skitch a limo and steal its data drive.", "reward": 2500, "combo": 5000, "mark": "hq", "stakes": "s_m6", "steps": [
			{"say": "m6_intro", "goals": [{"type": "skitch", "metres": 150.0, "text": "Skitch the limo: hold [C] / (L3) behind it"}]},
			{"say": "m6_drive", "goals": [{"type": "escape", "heat": 3, "text": "Lose Nova: break away and hide"}]},
		], "outro": ["m6_outro"]},
		{"id": "m7", "title": "Special Delivery", "blurb": "Yard to Heights the long way round, sixty seconds.", "reward": 3000, "fast": 45.0, "mark": "yard", "stakes": "s_m7", "steps": [
			{"goals": [{"type": "goto", "at": "yard", "radius": 5.0, "text": "Pick up at the Yard"}]},
			{"say": "m7_intro", "time": 60.0, "bail_penalty": 8.0, "trick_time": 3.0, "heat": 2.0, "roll": true, "goals": [{"type": "goto", "pos": Vector3(-60, 0.2, 0), "place": "West Road", "radius": 9.0, "text": "Nova holds the short way. Swing round by the West Road. Combos buy time"}]},
			{"time": 60.0, "least": 30.0, "bail_penalty": 8.0, "trick_time": 3.0, "roll": true, "goals": [{"type": "goto", "at": "neon_row", "radius": 9.0, "text": "Through Neon Row. Do not stop"}]},
			{"time": 60.0, "least": 24.0, "bail_penalty": 8.0, "trick_time": 3.0, "roll": true, "combo_bonus": 1000, "goals": [{"type": "goto", "at": "heights", "radius": 6.0, "text": "Up to Chrome Heights"}]},
			{"say": "m7_emp", "emp": true, "finale": "party", "goals": [{"type": "survive", "seconds": 4.0, "text": "That was no data drive. Watch the sky"}]},
		], "outro": ["m7_outro"]},
		{"id": "m11", "title": "Bad Business", "blurb": "Spring a lieutenant's ambush, then hold the HQ shutter.", "reward": 3500, "combo": 10000, "mark": "hq", "steps": [
			{"say": "m11_intro", "spawn": {"kind": "thug", "count": 4, "at": "yard"}, "goals": [{"type": "takedown", "at": "yard", "kind": "brute", "hp": 240.0, "text": "Take down Lieutenant Gristle"}]},
			{"say": "m11_mid", "goals": [{"type": "defend", "at": "hq", "text": "Hold the HQ shutter. Combos patch it"}], "finale": "party"},
		], "outro": ["m11_outro"]},
		{"id": "m12", "title": "The Long Way Down", "blurb": "Highest roof to The Cut in one unbroken combo.", "reward": 4500, "mark": "heights", "steps": [
			{"goals": [{"type": "goto", "at": "mega_top", "via": "mega_foot", "radius": 6.0, "text": "Climb to the top of the Mega Ramp"}]},
			{"say": "m12_intro", "start": "mega_top", "look": Vector3.LEFT, "goals": [{"type": "line", "pos": Vector3(92, 0.2, -66), "radius": 10.0, "text": "Drop in. Keep the combo alive to the street"}]},
			{"goals": [{"type": "line", "pos": Vector3(20, 0.2, -60), "radius": 10.0, "text": "Manual west. Do not let it bank"}]},
			{"say": "m12_mid", "goals": [{"type": "line", "pos": Vector3(-60, 0.2, -60), "radius": 10.0, "text": "Carry it across town"}]},
			{"goals": [{"type": "line", "pos": Vector3(-117, -3.5, -33), "radius": 12.0, "combo_min": 5000, "text": "Into The Cut with 5,000 on the combo"}], "finale": "party"},
		], "outro": ["m12_outro"]},
		{"id": "m8", "title": "Hostile Takeover", "blurb": "Take the tower back from Baron Voss.", "reward": 8000, "combo": 15000, "replay": 0.05, "mark": "heights", "stakes": "s_m8", "steps": [
			{"goals": [{"type": "goto", "at": "boss_arena", "radius": 12.0, "text": "Reach the top terrace"}]},
			{"say": "m8_intro", "then": "m8_reply", "duel": true, "spawn": {"kind": "enforcer", "count": 3, "at": "boss_arena"}, "goals": [{"type": "survive", "seconds": 20.0, "at": "boss_arena", "radius": 24.0, "text": "Survive Voss's bodyguards"}]},
			{"duel": true, "start": "voss_step", "goals": [{"type": "boss", "at": "boss_arena", "hp": 600.0, "text": "Take down Baron Voss"}], "finale": "party"},
		], "outro": ["m8_outro", "m8_free"]},
	]
