extends "res://intro/film.gd"
## The cut that tells it in order: Dallas, Voss, the Razorbacks, then the ramp. 44 seconds.


func _init() -> void:
	super()
	T = preload("res://intro/timing.gd")
	SCORE = "res://assets/music/intro.ogg"
	LENGTH = T.FIN * BEAT
	HORNS = (T.DROP + 12.0) * BEAT
	POP_AT = (T.DROP + 6.0) * BEAT + 0.39
	HIT = (T.DROP + 16.0) * BEAT
	## [start, name, film light, options for Look.cine, who stands in it]
	SHOTS = [
		[0.0, "card", "skyline", {"rain": 1.0}, ""],
		[T.CITY * BEAT, "city", "", {}, ""], # the same shot goes on: the light stays
		[T.THRONE * BEAT, "throne", "villain", {"side": 1.0, "rain": 0.45, "key": [Color(1.0, 0.84, 0.6), 3.4], "rim": [Color(1.0, 0.3, 0.16), 3.0]}, "voss"],
		[T.JAW * BEAT, "jaw", "villain", {"side": 1.0, "blur": 0.05, "rain": 0.0}, "voss"],
		[T.GANG * BEAT, "gang", "street", {"side": -1.0, "blur": 0.03, "key": [Color(1.0, 0.86, 0.78), 1.4], "rim": [Color(1.0, 0.25, 0.62), 2.6], "district": 0.45}, "gang"],
		[T.BRUTE * BEAT, "brute", "street", {"side": -1.0, "blur": 0.06, "key": [Color(1.0, 0.88, 0.8), 1.4], "rim": [Color(1.0, 0.3, 0.6), 1.3], "district": 0.35}, "gang"],
		[T.EDGE * BEAT, "edge", "silhouette", {"blur": 0.05, "rain": 0.8}, "hero"],
		[T.ABOVE * BEAT, "above", "hero", {"rain": 0.8, "key": [Color(1.0, 0.95, 0.9), 1.9]}, "hero"],
		[(T.DROP - 1.0) * BEAT, "dropin", "hero", {"side": 1.0, "rain": 0.4, "key": [Color(1.0, 0.95, 0.9), 1.1], "rim": [Color(0.22, 0.72, 1.0), 3.0]}, "hero"],
		[(T.DROP + DROPIN) * BEAT, "drop", "hero", {"rain": 0.6}, "hero"],
		[(T.DROP + 4.0) * BEAT, "stir", "villain", {"side": -1.0, "blur": 0.04}, "voss"],
		[(T.DROP + 6.0) * BEAT, "pop", "hero", {"side": 1.0, "rain": 0.5, "blur": 0.05, "key": [Color(1.0, 0.95, 0.9), 3.4], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
		[(T.DROP + 8.0) * BEAT, "catch", "hero", {"side": 1.0, "rain": 0.0, "blur": 0.07, "key": [Color(1.0, 0.95, 0.9), 1.7], "rim": [Color(0.22, 0.72, 1.0), 3.0]}, "hero"],
		[(T.DROP + 9.0) * BEAT, "over", "villain", {"side": 1.0, "rain": 0.4, "key": [Color(1.0, 0.88, 0.72), 3.4], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
		[(T.DROP + 11.0) * BEAT, "reach", "villain", {"side": 1.0, "rain": 0.2, "blur": 0.05, "key": [Color(1.0, 0.88, 0.72), 3.8], "rim": [Color(0.22, 0.72, 1.0), 6.0]}, "hero"],
		[(T.DROP + 12.0) * BEAT, "grind", "villain", {"side": 1.0, "rain": 0.3, "key": [Color(1.0, 0.88, 0.72), 4.2], "rim": [Color(0.22, 0.72, 1.0), 5.0], "ambient": 0.6}, "hero"],
		[(T.DROP + 14.0) * BEAT, "snap", "villain", {"side": 1.0, "rain": 0.0, "key": [Color(1.0, 0.88, 0.72), 3.2], "rim": [Color(0.22, 0.72, 1.0), 5.0], "ambient": 0.6}, "hero"],
		[(T.DROP + 15.0) * BEAT, "leave", "hero", {"rain": 0.4, "key": [Color(1.0, 0.95, 0.9), 2.0], "rim": [Color(0.22, 0.72, 1.0), 3.2]}, "hero"],
		[T.LAP * BEAT, "lap", "villain", {"side": 1.0, "rain": 0.35, "blur": 0.03, "rim": [Color(1.0, 0.3, 0.2), 1.6], "ambient": 0.6}, "voss"],
		[T.AWAY * BEAT, "away", "hero", {"side": 1.0, "rain": 0.7, "key": [Color(0.7, 0.82, 1.0), 1.4]}, "hero"],
		[T.TITLE * BEAT, "title", "", {}, ""],
	]

	## [start, id, speaker, words, how long the words stay without a recording, when each part after a "|" is said]
	LINES = [
		[T.SAID.intro_1[0], "intro_1", "SHOEMONEY", "Dallas, 2089. It only rains at night now.|It's always night.", T.SAID.intro_1[1], T.SAID.intro_1[2]],
		[T.SAID.intro_2[0], "intro_2", "SHOEMONEY", "Baron Voss bought the streets.|Then the sky.|Then the jaw.", T.SAID.intro_2[1], T.SAID.intro_2[2]],
		[T.SAID.intro_3[0], "intro_3", "SHOEMONEY", "His Razorbacks took my spots, my block,|and my parking space.", T.SAID.intro_3[1], T.SAID.intro_3[2]],
		[T.SAID.intro_4[0], "intro_4", "SHOEMONEY", "That last one was personal.", T.SAID.intro_4[1], T.SAID.intro_4[2]],
		[T.SAID.intro_5[0], "intro_5", "SHOEMONEY", "I had a good plan.|This is the other one.", T.SAID.intro_5[1], T.SAID.intro_5[2]],
		[T.SAID.intro_6[0], "intro_6", "VOSS", "I just had that polished.", T.SAID.intro_6[1], T.SAID.intro_6[2]],
		[T.SAID.intro_7[0], "intro_7", "SHOEMONEY", "That was for the parking space.", T.SAID.intro_7[1], T.SAID.intro_7[2]],
	]

	## [time, sound, dB, pitch]. Everything the picture makes; the score leaves room for it.
	SOUNDS = [
		[0.97, "couple_short", -16.0, 0.6], [T.CITY * BEAT - 0.23, "thunder", 9.0, 0.8], [T.CITY * BEAT - 0.03, "gauntlet_slam", 0.0, 0.5],
		[T.BRUTE * BEAT + 0.45, "joint_click", 2.0, 0.6], [T.BRUTE * BEAT + 0.8, "joint_click", 4.0, 0.5], [T.EDGE * BEAT, "board_clang", -9.0, 1.0], [T.EDGE * BEAT + 1.67, "joint_click", -4.0, 0.9],
		[T.DROP * BEAT - 0.02, "land_wood", 5.0, 0.8], [T.DROP * BEAT, "board_clang", -5.0, 0.8],
		[POP_AT - 0.01, "ollie", 7.0, 0.9], [POP_AT + 0.13, "flip", 4.0, 0.7], [POP_AT + 1.27, "catch", 7.0, 0.8],
		[HORNS - 0.02, "grind_neon_start", 6.0, 0.85], [HORNS + 0.01, "grind_start", 6.0, 0.75], [HORNS + 0.01, "shield_clang", -8.0, 0.8],
		[HIT - 1.02, "break_metal", 4.0, 0.8], [HIT - 1.02, "explosion", -8.0, 0.9], [HIT - 1.0, "shield_clang", -2.0, 0.65], [HIT - 1.0, "ollie", 4.0, 0.8],
		[HIT, "land_hard", 9.0, 0.85], [HIT, "body_container", -6.0, 0.8], [HIT, "gauntlet_slam", -2.0, 0.55], [HIT + 0.01, "land_wood", 8.0, 0.7],
		[T.LAP * BEAT + 0.66, "shield_clang", -3.0, 0.75], [T.LAP * BEAT + 0.66, "body_container", -4.0, 0.7], [T.LAP * BEAT + 0.67, "board_clang", -2.0, 0.6], [T.LAP * BEAT + 0.95, "shield_clang", -14.0, 1.0],
	]
