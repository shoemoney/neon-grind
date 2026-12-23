extends RefCounted
## The clock of the long opening film, the cut "director". Written by intro/retime.py from the recorded lines; the film, its
## captions and the score (tools/make_intro_score.py --cut director) all read it. Sections start on these beats; one beat is 2/3 s.
const COLD := 11.0
const BLOWN := 13.0
const BLACK := 15.5
const RAIN := 17.0
const PALM := 20.0
const EYES := 21.5
const OUT := 23.5
const JAW := 32.0
const STREET := 26.5
const LID := 29.5
const FOG := 34.0
const LAMPS := 38.5
const STILL := 41.5
const CLACK := 44.5
const LOOSE := 47.0
const HUNT := 51.0
const GRIND := 62.0
const PARRY := 66.0
const LEAP := 69.5
const ANSWER := 74.0
const BLAZE := 78.0
const JAM := 80.0
const BOOM := 84.0
const FRONT := 82.0
const TOP := 89.0
const OTHER := 91.5
const PLUNGE := 95.0
const HANG := 98.0
const TURNS := 100.5
const KNOWS := 103.0
const IMPACT := 105.5
const CRUSH := 106.5
const DARK := 109.5
const TITLE := 111.0
const FIN := 116.0
## Line -> [start in seconds, length of the recording, when each part of the caption after the first is said].
const SAID := {
	"intro_1": [11.683, 5.44, [4.33]],
	"intro_2": [17.443, 4.46, [2.27, 3.59]],
	"intro_3": [22.517, 4.72, [3.39]],
	"intro_4": [27.917, 1.45, []],
	"yard_hey": [34.667, 3.0, [0.59]],
	"yard_block": [52.167, 3.12, [1.26]],
	"intro_5": [59.667, 2.95, [1.53]],
	"intro_7": [75.000, 1.64, []],
}
const SPANS := [[11.68, 17.12], [17.44, 21.91], [22.52, 27.23], [27.92, 29.37], [34.67, 37.45], [52.17, 55.16], [59.67, 62.62], [75.00, 76.64]]
