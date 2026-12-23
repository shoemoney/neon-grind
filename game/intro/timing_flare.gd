extends RefCounted
## The clock of the short opening film, the cut "flare". Written by intro/retime.py from the recorded lines; the film, its
## captions and the score (tools/make_intro_score.py --cut flare) all read it. Sections start on these beats; one beat is 2/3 s.
const RUN := 6.0
const THRONE := 15.0
const JAW := 21.0
const GANG := 23.0
const LIT := 28.0
const EDGE := 30.0
const DROP := 33.0
const LAP := 46.0
const AWAY := 51.0
const TITLE := 54.0
const FIN := 57.0
## Line -> [start in seconds, length of the recording, when each part of the caption after the first is said].
const SAID := {
	"intro_1": [4.130, 5.44, [4.33]],
	"intro_2": [10.110, 4.46, [2.27, 3.59]],
	"intro_3": [15.353, 4.72, [3.39]],
	"intro_4": [20.200, 1.45, []],
	"intro_6": [32.000, 2.01, []],
	"intro_7": [34.150, 1.64, []],
}
const SPANS := [[4.13, 9.57], [10.11, 14.57], [15.35, 20.07], [20.20, 21.65], [32.00, 34.01], [34.15, 35.79]]
