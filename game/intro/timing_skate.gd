extends RefCounted
## The clock of the short opening film, the cut "skate". Written by intro/retime.py from the recorded lines; the film, its
## captions and the score (tools/make_intro_score.py --cut skate) all read it. Sections start on these beats; one beat is 2/3 s.
const RUN := 4.0
const THRONE := 12.0
const JAW := 16.0
const GANG := 18.0
const EDGE := 24.0
const DROP := 26.0
const LAP := 36.0
const AWAY := 41.0
const TITLE := 45.0
const FIN := 48.0
## Line -> [start in seconds, length of the recording, when each part of the caption after the first is said].
const SAID := {
	"intro_1": [2.797, 4.06, [3.27]],
	"intro_2": [7.157, 4.43, [1.98, 3.21]],
	"intro_3": [12.120, 3.76, [2.33]],
	"intro_6": [25.333, 2.01, []],
	"intro_7": [27.483, 1.89, []],
}
const SPANS := [[2.80, 6.86], [7.16, 11.59], [12.12, 15.88], [25.33, 27.34], [27.48, 29.37]]
