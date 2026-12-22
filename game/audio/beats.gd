## Built by tools/make_sfx.py --music: track -> (bpm, first beat in seconds).
const TRACKS: Dictionary = {
	"menu": Vector2(90.0, 0.058),
	"cruise": Vector2(114.67, 0.244),
	"skate": Vector2(109.99, 0.058),
	"chase": Vector2(85.0, 0.372),
	"boss": Vector2(97.33, 0.476),
	"street": Vector2(86.0, 0.569),
}
## Track -> (first downbeat, loop start, place to join from other music), in seconds.
const CUES: Dictionary = {
	"menu": Vector3(0.0580, 10.7247, 0.0580),
	"cruise": Vector3(0.7672, 25.8828, 25.8828),
	"skate": Vector3(0.0580, 4.4220, 4.4220),
	"chase": Vector3(0.3720, 11.6661, 45.5485),
	"boss": Vector3(1.7089, 11.5723, 1.7089),
	"street": Vector3(1.2667, 12.4295, 12.4295),
}
