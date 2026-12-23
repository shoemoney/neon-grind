extends RefCounted
## The clock of the short opening film, the cut "skate". Written by intro/retime.py from the recorded lines; the film, its
## captions and the score (tools/make_intro_score.py --cut skate) all read it. Sections start on these beats; one beat is 2/3 s.
const RUN := 4.0
const THRONE := 13.0
const JAW := 19.0
const GANG := 21.0
const EDGE := 29.0
const DROP := 31.0
const LAP := 41.0
const AWAY := 46.0
const TITLE := 50.0
const FIN := 53.0
## Line -> [start in seconds, length of the recording, when each part of the caption after the first is said].
const SAID := {
	"intro_1": [2.797, 5.44, [4.33]],
	"intro_2": [8.777, 4.46, [2.27, 3.59]],
	"intro_3": [14.120, 4.72, [3.39]],
	"intro_6": [28.666, 2.01, []],
	"intro_7": [30.817, 1.64, []],
}
const SPANS := [[2.80, 8.23], [8.78, 13.24], [14.12, 18.84], [28.67, 30.68], [30.82, 32.45]]
