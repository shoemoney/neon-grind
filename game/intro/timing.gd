extends RefCounted
## The clock of the opening film. Written by intro/retime.py from the recorded lines; the film, its captions and the score
## (tools/make_intro_score.py) all read it, so they cannot disagree. Sections start on these beats; one beat is 2/3 s.
const CITY := 6.0
const THRONE := 15.0
const JAW := 22.0
const GANG := 24.0
const BRUTE := 32.0
const EDGE := 34.0
const ABOVE := 38.0
const DROP := 42.0
const LAP := 59.0
const AWAY := 64.0
const TITLE := 67.0
const FIN := 70.0
## Line -> [start in seconds, length of the recording, when each part of the caption after the first is said].
const SAID := {
	"intro_1": [4.470, 5.44, [4.33]],
	"intro_2": [10.777, 4.46, [2.27, 3.59]],
	"intro_3": [16.300, 4.72, [3.39]],
	"intro_4": [22.867, 1.45, []],
	"intro_5": [24.976, 2.95, [1.53]],
	"intro_6": [40.666, 2.01, []],
	"intro_7": [42.817, 1.64, []],
}
const SPANS := [[4.47, 9.91], [10.78, 15.24], [16.30, 21.02], [22.87, 24.32], [24.98, 27.93], [40.67, 42.68], [42.82, 44.45]]
