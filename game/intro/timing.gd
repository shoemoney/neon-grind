extends RefCounted
## The clock of the opening film. Written by intro/retime.py from the recorded lines; the film, its captions and the score
## (tools/make_intro_score.py) all read it, so they cannot disagree. Sections start on these beats; one beat is 2/3 s.
const CITY := 6.0
const THRONE := 14.0
const JAW := 20.0
const GANG := 22.0
const BRUTE := 28.0
const EDGE := 30.0
const ABOVE := 34.0
const DROP := 38.0
const LAP := 55.0
const AWAY := 60.0
const TITLE := 63.0
const FIN := 66.0
## Line -> [start in seconds, length of the recording, when each part of the caption after the first is said].
const SAID := {
	"intro_1": [4.470, 4.06, [3.27]],
	"intro_2": [9.823, 4.43, [1.98, 3.21]],
	"intro_3": [14.967, 3.76, [2.33]],
	"intro_4": [20.200, 1.89, []],
	"intro_5": [22.204, 3.33, [1.59]],
	"intro_6": [38.000, 2.01, []],
	"intro_7": [40.150, 1.89, []],
}
const SPANS := [[4.47, 8.53], [9.82, 14.25], [14.97, 18.73], [20.20, 22.09], [22.20, 25.26], [38.00, 40.01], [40.15, 42.04]]
