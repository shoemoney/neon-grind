class_name RiderVisual
extends Node3D
## Draws the hero and board from the Skater's variables. Frames:
##   self    world pose of the skater (interpolated), -Z travel, +Y lagged up_normal, rolled by lean
##   _stance holds the board and the hero
## Matches Skater: origin at the board's contact point, basis is the board (slides and spins are
## already turned into it), velocity is the travel direction the eyes follow.

enum { GROUND, AIR, GRIND, MANUAL, WALLRIDE, SKITCH, BAIL } ## mirrors Skater.State

const BODY_YAW := 50.0 ## degrees the chest is turned off the travel line: open enough to show the back art
const FOOT_Z := 0.215
const TAIL_PIVOT := Vector3(0, 0.02, 0.3)
## Every grab as a whole body, solved in the frame of the deck (origin its middle, +x the toe edge, -z the nose, regular
## stance) under joint limits and with no limb through another: both shoes on the bolts, the named hand round the named
## edge, knees up and out, back bent to it. The "tilt" (degrees) then turns rider and board together, in one piece.
##   hand: +1 front, -1 back. point: where it holds. hips: metres. turn, spine, chest: degrees (pitch, yaw, roll).
##   knee_f, knee_b, elbow, free_elbow: which way that joint points. free: the other wrist, metres from its shoulder.
const GRABS: Dictionary = {
	"indy": {"hand": -1, "point": Vector3(0.1025, 0, 0.03), "tilt": Vector3(10, -24, 14), "hips": Vector3(-0.201, 0.337, -0.038), "turn": Vector3(-17.1, -54, -34), "spine": Vector3(-3.743, 7, -14), "chest": Vector3(-7.088, 13, 12),
		"knee_f": Vector3(0.72, 0.55, -0.43), "knee_b": Vector3(0.73, 0.55, 0.4), "elbow": Vector3(0.31, 0.21, 0.93), "free": Vector3(-0.162, 0.055, -0.416), "free_elbow": Vector3(-0.18, -0.88, 0.44)},
	"indy_tweak": {"hand": -1, "point": Vector3(0.1025, 0, 0.05), "tilt": Vector3(16, -40, 30), "hips": Vector3(-0.223, 0.508, 0.099), "turn": Vector3(-18, -20, -76), "spine": Vector3(-7.109, 14, 10), "chest": Vector3(-21, 6, 14),
		"knee_f": Vector3(0.78, 0.58, -0.23), "knee_b": Vector3(0.68, 0.58, 0.45), "elbow": Vector3(0.92, -0.02, 0.38), "free": Vector3(-0.25, 0.091, -0.363), "free_elbow": Vector3(0.02, -0.86, 0.51)},
	"melon": {"hand": 1, "point": Vector3(-0.1025, 0, -0.03), "tilt": Vector3(8, 14, -12), "hips": Vector3(-0.087, 0.389, 0.264), "turn": Vector3(15.374, -69, 63), "spine": Vector3(4, 14, -14), "chest": Vector3(-19.964, 14, 1),
		"knee_f": Vector3(0.72, 0.6, -0.37), "knee_b": Vector3(0.67, 0.58, 0.47), "elbow": Vector3(-0.34, 0.42, -0.84), "free": Vector3(0.162, 0.055, 0.416), "free_elbow": Vector3(-0.49, -0.87, -0.06)},
	"melon_tweak": {"hand": 1, "point": Vector3(-0.1025, 0, -0.05), "tilt": Vector3(14, 40, -30), "hips": Vector3(-0.122, 0.366, 0.345), "turn": Vector3(14.24, -69, 56), "spine": Vector3(5, 14, -14), "chest": Vector3(-25.227, 14, 0),
		"knee_f": Vector3(0.63, 0.72, -0.31), "knee_b": Vector3(0.67, 0.5, 0.55), "elbow": Vector3(0.36, 0.22, -0.91), "free": Vector3(0.275, 0.092, 0.344), "free_elbow": Vector3(-0.5, -0.87, 0.02)},
	"method": {"hand": 1, "point": Vector3(-0.1025, 0, -0.06), "tilt": Vector3(6, 10, -46), "hips": Vector3(0.189, 0.358, 0.157), "turn": Vector3(-19, -58, 66), "spine": Vector3(24, -14, -14), "chest": Vector3(24, -14, -14),
		"knee_f": Vector3(0.8, 0.52, -0.28), "knee_b": Vector3(0.78, 0.53, 0.34), "elbow": Vector3(-0.34, 0.42, -0.84), "free": Vector3(0.253, 0.138, 0.345), "free_elbow": Vector3(0.25, -0.97, -0.08)},
	"method_tweak": {"hand": 1, "point": Vector3(-0.1025, 0, -0.05), "tilt": Vector3(12, 28, -66), "hips": Vector3(0.193, 0.36, 0.126), "turn": Vector3(-13, -47, 67), "spine": Vector3(18, -14, -14), "chest": Vector3(18, -14, -14),
		"knee_f": Vector3(0.8, 0.52, -0.28), "knee_b": Vector3(0.8, 0.52, 0.28), "elbow": Vector3(-0.34, 0.43, -0.84), "free": Vector3(0.272, 0.141, 0.295), "free_elbow": Vector3(0.23, -0.97, -0.1)},
	"nosegrab": {"hand": 1, "point": Vector3(0, 0, -0.4), "tilt": Vector3(24, 8, 0), "hips": Vector3(-0.061, 0.45, 0.017), "turn": Vector3(-6.9, -64, 67), "spine": Vector3(-22.519, 3, -14), "chest": Vector3(-5, 14, -14),
		"knee_f": Vector3(0.8, 0.59, 0.11), "knee_b": Vector3(0.7, 0.57, 0.43), "elbow": Vector3(0.84, 0.33, 0.44), "free": Vector3(-0.141, 0.056, 0.424), "free_elbow": Vector3(-0.46, -0.89, 0)},
	"nosegrab_tweak": {"hand": 1, "point": Vector3(0, 0, -0.4), "tilt": Vector3(42, 22, -10), "hips": Vector3(0.015, 0.482, -0.088), "turn": Vector3(-38, -39, 61), "spine": Vector3(-30, -14, -14), "chest": Vector3(-11, 10, -14),
		"knee_f": Vector3(0.78, 0.61, 0.12), "knee_b": Vector3(0.73, 0.61, 0.31), "elbow": Vector3(-0.34, 0.42, -0.84), "free": Vector3(-0.234, 0.108, 0.376), "free_elbow": Vector3(-0.76, -0.63, -0.15)},
	"tailgrab": {"hand": -1, "point": Vector3(0, 0, 0.4), "tilt": Vector3(-22, -8, 0), "hips": Vector3(-0.127, 0.463, -0.009), "turn": Vector3(9.6, -74, -73), "spine": Vector3(-8, -14, 14), "chest": Vector3(-3.568, -14, 14),
		"knee_f": Vector3(0.68, 0.57, -0.46), "knee_b": Vector3(0.78, 0.62, -0.08), "elbow": Vector3(0.38, -0.13, 0.92), "free": Vector3(-0.07, 0.056, -0.441), "free_elbow": Vector3(-0.48, -0.87, 0.14)},
	"tailgrab_tweak": {"hand": -1, "point": Vector3(0, 0, 0.4), "tilt": Vector3(-40, -24, 10), "hips": Vector3(-0.131, 0.494, 0.091), "turn": Vector3(27, -94, -87), "spine": Vector3(-30, -2, 14), "chest": Vector3(-9, -14, 14),
		"knee_f": Vector3(0.65, 0.67, -0.36), "knee_b": Vector3(0.78, 0.62, -0.09), "elbow": Vector3(0.84, 0.54, 0.08), "free": Vector3(-0.185, 0.116, -0.393), "free_elbow": Vector3(-0.5, -0.87, 0)},
}
## What each grab presses the deck to while the button is held: degrees more of pitch, yaw, roll.
const GRAB_HOLD: Dictionary = {"indy": Vector3.ZERO, "melon": Vector3(14, -26, -20), "method": Vector3(8, 16, -22),
	"nosegrab": Vector3(6, 24, -8), "tailgrab": Vector3(-16, -26, 8)}
const GRAB_LIFT := 0.3 ## metres the deck comes up to him: knees to the chest, not chest to the knees

## Wheels meeting water, for whoever wants to make the splash.
signal splash(position: Vector3, impact: float)
## The trucks have really met the rail: sparks belong here, not where the skater's state changes.
signal trucks_down(position: Vector3)
var on_rail := false

## Standing for the title screen: beside the board, one foot on the tail, eyes on `lens` (world space).
var presenting := false:
	set(on):
		if on and not presenting:
			_show_t = 0.0
		presenting = on
var lens := Vector3.ZERO

## One air posture per jump: arms (flex, camera-plane yaw, lift) and elbows for the front and back
## arm, chest twist, spine pitch, extra knee tuck, and a board tweak (pitch, yaw, roll degrees).
const STYLES: Array = [
	{"front": Vector3(0, 35, 45), "back": Vector3(0, -35, 55), "bend": Vector2(0, 0), "twist": 0.0, "lean": 0.0, "tuck": 0.0, "board": Vector3.ZERO},
	{"front": Vector3(70, 0, -10), "back": Vector3(-55, -25, 75), "bend": Vector2(50, 0), "twist": -24.0, "lean": -8.0, "tuck": 0.04, "board": Vector3(0, 24, 0)},
	{"front": Vector3(-20, 30, 100), "back": Vector3(55, 0, -5), "bend": Vector2(0, 65), "twist": 24.0, "lean": 4.0, "tuck": -0.03, "board": Vector3(4, -22, 14)},
	{"front": Vector3(45, 10, -18), "back": Vector3(30, -10, -12), "bend": Vector2(75, 75), "twist": 6.0, "lean": -20.0, "tuck": 0.14, "board": Vector3(-12, 0, 0)},
	{"front": Vector3(20, 55, 120), "back": Vector3(-30, -30, -5), "bend": Vector2(10, 35), "twist": -10.0, "lean": 12.0, "tuck": -0.05, "board": Vector3(6, 0, -20)},
	{"front": Vector3(-60, 25, 60), "back": Vector3(-60, -25, 60), "bend": Vector2(0, 0), "twist": 0.0, "lean": -26.0, "tuck": 0.02, "board": Vector3(12, 8, 0)},
]
## Three beats per air style, keyed to the arc itself so they fit any length of jump:
## going up, at the top, coming down. Each: chest twist (+ = toward the back foot when regular),
## spine pitch, side bend, then front and back arm as (flex, camera-plane yaw, lift) and elbow bend.
const BEATS: Array = [
	{"twist": 38.0, "pitch": -6.0, "side": 10.0, "front": Vector3(70, 30, 62), "fb": 10.0, "back": Vector3(-65, -20, 30), "bb": 40.0},
	{"twist": -34.0, "pitch": -30.0, "side": -8.0, "front": Vector3(15, -35, 25), "fb": 75.0, "back": Vector3(40, -30, 95), "bb": 15.0},
	{"twist": 16.0, "pitch": 10.0, "side": 4.0, "front": Vector3(36, 20, 52), "fb": 24.0, "back": Vector3(-24, -20, 92), "bb": 12.0},
]
## One silhouette per flip. Feet are offsets from the bolts at full kick (x + = toe side, y up, z + = tail),
## torso is (pitch + = back, twist + = toward the tail, side + = toward the nose) degrees, arms are the
## (flex, yaw out, lift) they are held at with the elbow bend, tuck pulls the hips down onto the knees.
const FLIP_SHAPES: Dictionary = {
	"kickflip": {"kick": Vector3(-0.40, 0.10, -0.20), "scoop": Vector3(0.05, 0.02, 0.06), "torso": Vector3(-6, 14, 8),
		"front": Vector3(10, 10, 84), "fb": 14.0, "back": Vector3(-14, 0, 58), "bb": 30.0, "tuck": 0.0},
	"heelflip": {"kick": Vector3(0.38, 0.12, -0.18), "scoop": Vector3(-0.05, 0.02, 0.06), "torso": Vector3(16, -16, -6),
		"front": Vector3(46, 0, 34), "fb": 30.0, "back": Vector3(-20, 0, 104), "bb": 12.0, "tuck": -0.04},
	"shove": {"kick": Vector3(0.0, 0.16, -0.08), "scoop": Vector3(-0.36, 0.04, 0.18), "torso": Vector3(-10, -36, 0),
		"front": Vector3(78, 0, 18), "fb": 34.0, "back": Vector3(-64, 0, 40), "bb": 20.0, "tuck": 0.03},
	"treflip": {"kick": Vector3(0.18, 0.30, -0.14), "scoop": Vector3(-0.40, 0.02, 0.22), "torso": Vector3(4, 34, -10),
		"front": Vector3(10, 0, 128), "fb": 10.0, "back": Vector3(-34, 0, 44), "bb": 44.0, "tuck": 0.04},
	"hardflip": {"kick": Vector3(0.10, 0.34, -0.40), "scoop": Vector3(-0.16, 0.20, 0.36), "torso": Vector3(-24, 6, 0),
		"front": Vector3(74, 0, 62), "fb": 20.0, "back": Vector3(-58, 0, 72), "bb": 10.0, "tuck": 0.06},
	"fs_shove": {"kick": Vector3(0.0, 0.18, -0.10), "scoop": Vector3(0.34, 0.06, 0.16), "torso": Vector3(-8, 30, 0),
		"front": Vector3(20, 0, 96), "fb": 14.0, "back": Vector3(-40, 0, 62), "bb": 28.0, "tuck": 0.04},
	"bigspin": {"kick": Vector3(0.0, 0.20, -0.06), "scoop": Vector3(-0.38, 0.06, 0.16), "torso": Vector3(-14, -30, 6),
		"front": Vector3(66, 0, 58), "fb": 24.0, "back": Vector3(-50, 0, 78), "bb": 16.0, "tuck": 0.05},
	"bigflip": {"kick": Vector3(0.12, 0.30, -0.16), "scoop": Vector3(-0.42, 0.06, 0.20), "torso": Vector3(-10, 26, -6),
		"front": Vector3(24, 0, 116), "fb": 16.0, "back": Vector3(-44, 0, 64), "bb": 34.0, "tuck": 0.06},
	"halfcab_flip": {"kick": Vector3(-0.30, 0.16, -0.14), "scoop": Vector3(0.16, 0.10, 0.14), "torso": Vector3(-12, -22, 8),
		"front": Vector3(40, 0, 70), "fb": 28.0, "back": Vector3(-30, 0, 84), "bb": 20.0, "tuck": 0.05},
	"fakie_flip": {"kick": Vector3(-0.36, 0.14, -0.14), "scoop": Vector3(0.08, 0.10, 0.12), "torso": Vector3(-10, 20, 4),
		"front": Vector3(18, 0, 74), "fb": 22.0, "back": Vector3(-20, 0, 76), "bb": 22.0, "tuck": 0.03},
	"fakie_tre": {"kick": Vector3(0.14, 0.28, -0.16), "scoop": Vector3(0.36, 0.06, 0.20), "torso": Vector3(-4, -30, -8),
		"front": Vector3(26, 0, 108), "fb": 16.0, "back": Vector3(-30, 0, 58), "bb": 36.0, "tuck": 0.05},
	"no_comply": {"kick": Vector3.ZERO, "scoop": Vector3.ZERO, "torso": Vector3(-16, 26, -8),
		"front": Vector3(24, 0, 78), "fb": 26.0, "back": Vector3(-30, 0, 66), "bb": 22.0, "tuck": 0.06},
	"boneless": {"kick": Vector3.ZERO, "scoop": Vector3.ZERO, "torso": Vector3(-16, 18, -10),
		"front": Vector3(10, 0, 112), "fb": 18.0, "back": Vector3(10, 0, 10), "bb": 10.0, "tuck": 0.16},
	"diamond_drop": {"kick": Vector3(-0.08, 0.26, -0.40), "scoop": Vector3(0.08, 0.26, 0.40), "torso": Vector3(26, 0, 0),
		"front": Vector3(4, 0, 122), "fb": 0.0, "back": Vector3(-6, 0, 112), "bb": 0.0, "tuck": -0.08},
}
## Same columns for everything balanced on a truck, a deck or a pair of wheels. "sink" deepens the stance.
const BALANCE_SHAPES: Dictionary = {
	"50-50": {"torso": Vector3(-6, 12, 0), "front": Vector3(30, 0, 46), "fb": 24.0, "back": Vector3(-24, 0, 58), "bb": 30.0, "sink": 0.0},
	"nosegrind": {"torso": Vector3(-26, 8, 22), "front": Vector3(52, 0, 6), "fb": 16.0, "back": Vector3(-46, 0, 98), "bb": 6.0, "sink": 0.05},
	"5-0": {"torso": Vector3(14, -10, -28), "front": Vector3(20, 0, 124), "fb": 26.0, "back": Vector3(-50, 0, 10), "bb": 10.0, "sink": -0.05},
	"smith": {"torso": Vector3(-8, 40, 12), "front": Vector3(6, 0, 142), "fb": 14.0, "back": Vector3(-30, 0, 26), "bb": 26.0, "sink": 0.06},
	"feeble": {"torso": Vector3(-4, -38, -8), "front": Vector3(60, 0, 14), "fb": 40.0, "back": Vector3(0, 0, 118), "bb": 16.0, "sink": 0.02},
	"boardslide": {"torso": Vector3(-14, 0, 0), "front": Vector3(8, 0, 84), "fb": 6.0, "back": Vector3(8, 0, 84), "bb": 6.0, "sink": 0.12},
	"payday": {"torso": Vector3(28, 0, -44), "front": Vector3(20, 0, 172), "fb": 0.0, "back": Vector3(50, 0, 20), "bb": 96.0, "sink": 0.3},
	"axle_stall": {"torso": Vector3(-14, 0, 0), "front": Vector3(10, 0, 78), "fb": 10.0, "back": Vector3(10, 0, 62), "bb": 14.0, "sink": 0.14},
	"nose_stall": {"torso": Vector3(-28, 6, 26), "front": Vector3(56, 0, 14), "fb": 20.0, "back": Vector3(-46, 0, 116), "bb": 4.0, "sink": 0.12},
	"tail_stall": {"torso": Vector3(14, -8, -26), "front": Vector3(40, 0, 104), "fb": 6.0, "back": Vector3(-36, 0, 26), "bb": 26.0, "sink": 0.02},
	"rock": {"torso": Vector3(-20, 40, 10), "front": Vector3(76, 0, 40), "fb": 10.0, "back": Vector3(-52, 0, 52), "bb": 30.0, "sink": 0.24},
	"disaster": {"torso": Vector3(-12, -52, -6), "front": Vector3(0, 0, 148), "fb": 8.0, "back": Vector3(30, 0, 34), "bb": 40.0, "sink": 0.18},
	"natas": {"torso": Vector3(-10, 0, 0), "front": Vector3(10, 0, 104), "fb": 8.0, "back": Vector3(-12, 0, 58), "bb": 18.0, "sink": 0.08},
	"manual": {"torso": Vector3(8, -8, -14), "front": Vector3(24, 0, 100), "fb": 12.0, "back": Vector3(-10, 0, 56), "bb": 24.0, "sink": -0.02},
	"nose manual": {"torso": Vector3(-30, 6, 18), "front": Vector3(40, 0, 20), "fb": 20.0, "back": Vector3(-56, 0, 86), "bb": 4.0, "sink": 0.06},
}
## What he does with himself while a grind or a manual lasts: he never holds one pose for longer than a breath.
## sink drops the hips, along moves them toward the tail, torso and arms as in the shapes above, look turns the head.
const HOLDS: Array = [
	{"sink": 0.13, "along": 0.0, "torso": Vector3(-12, 8, 0), "front": Vector3(34, 0, 66), "fb": 32.0, "back": Vector3(-26, 0, 74), "bb": 28.0, "look": 0.0}, # low, wide and loose
	{"sink": -0.07, "along": -0.02, "torso": Vector3(8, -10, -4), "front": Vector3(16, 0, 22), "fb": 34.0, "back": Vector3(-16, 0, 26), "bb": 40.0, "look": -8.0}, # stood up in it, hands down
	{"sink": 0.03, "along": 0.05, "torso": Vector3(2, -32, -9), "front": Vector3(6, 0, 36), "fb": 22.0, "back": Vector3(24, 0, 106), "bb": 42.0, "look": 14.0}, # front shoulder open, back arm swung over
	{"sink": 0.16, "along": -0.05, "torso": Vector3(-28, 24, 7), "front": Vector3(68, 0, 30), "fb": 36.0, "back": Vector3(-56, 0, 40), "bb": 18.0, "look": 0.0}, # folded over the front knee, hand feeling ahead
	{"sink": 0.05, "along": 0.03, "torso": Vector3(8, 16, 14), "front": Vector3(-4, 0, 112), "fb": 38.0, "back": Vector3(-24, 0, 30), "bb": 52.0, "look": -16.0}, # hung off the heel edge, front hand high
]
## The end of the rail is coming: down into the knees with the arms drawn back.
const LEAVING: Dictionary = {"sink": 0.18, "along": 0.03, "torso": Vector3(-20, 10, 0), "front": Vector3(-22, 0, 30), "fb": 40.0, "back": Vector3(-46, 0, 34), "bb": 34.0, "look": 0.0}
## The chrome arm's swings: where the fist is (metres from the chest, x right, y up, z back, seen from
## behind) at the wind-up, the hit and the follow-through, and what the chest (yaw + = left, pitch) does.
## Chained bashes walk through the list, each starting from where the last one ended.
const BASHES: Array = [
	{"path": [Vector3(-0.52, 0.22, 0.34), Vector3(-0.30, 0.20, -0.56), Vector3(0.56, 0.10, -0.30)], "yaw": [34.0, -34.0, -64.0], "pitch": [4.0, -10.0, -14.0]},
	{"path": [Vector3(0.50, 0.14, -0.16), Vector3(-0.10, 0.26, -0.60), Vector3(-0.66, 0.34, 0.06)], "yaw": [-52.0, 6.0, 46.0], "pitch": [-12.0, -2.0, 6.0]},
	{"path": [Vector3(-0.30, 0.66, 0.16), Vector3(-0.16, 0.34, -0.56), Vector3(0.10, -0.40, -0.40)], "yaw": [22.0, -14.0, -40.0], "pitch": [16.0, -10.0, -22.0]},
]
## The same in switch, where the chrome arm trails and comes round the open side.
const BASHES_SWITCH: Array = [
	{"path": [Vector3(0.24, 0.26, 0.52), Vector3(-0.60, 0.20, -0.10), Vector3(0.04, 0.10, -0.62)], "yaw": [30.0, -34.0, -64.0], "pitch": [4.0, -10.0, -14.0]},
	{"path": [Vector3(-0.02, 0.10, -0.56), Vector3(-0.60, 0.28, -0.10), Vector3(-0.10, 0.36, 0.60)], "yaw": [-52.0, 6.0, 40.0], "pitch": [-12.0, -2.0, 6.0]},
	{"path": [Vector3(-0.10, 0.70, 0.24), Vector3(-0.46, 0.34, -0.34), Vector3(-0.20, -0.40, -0.40)], "yaw": [22.0, -14.0, -40.0], "pitch": [16.0, -10.0, -22.0]},
]
## Turning: arms pulled in, one across the chest and one trailing low, or he is a windmill.
const TURNING: Dictionary = {"torso": Vector3.ZERO, "front": Vector3(62, -24, 12), "fb": 72.0, "back": Vector3(-34, 0, 40), "bb": 44.0}
const HEELSIDE: Dictionary = {"torso": Vector3(-10, -14, 6), "front": Vector3(-6, 0, 52), "fb": 12.0, "back": Vector3(26, 0, 78), "bb": 26.0}
const WALL: Dictionary = {"torso": Vector3.ZERO, "front": Vector3(48, 0, 74), "fb": 38.0, "back": Vector3(-26, 0, 66), "bb": 24.0}
## Powerslide: trailing hand low behind him, the other thrown ahead as he hangs back against the skid.
const SLIDE: Dictionary = {"torso": Vector3(-16, 0, 0), "front": Vector3(34, 0, 86), "fb": 14.0, "back": Vector3(-20, 0, 74), "bb": 10.0}
## Towed: sat back against the pull, the free arm low and wide.
const TOWED: Dictionary = {"torso": Vector3(10, -20, 0), "front": Vector3(70, 0, 40), "fb": 6.0, "back": Vector3(-24, 0, 64), "bb": 14.0}
const WALL_TIP := 0.4 ## share of the way from square off the wall to upright
const SLIDE_LEAN := 0.5 ## radians off upright at full skid
const DECK_LEAN := 0.27 ## and of the deck under him
const STUMBLE_TIME := 0.95
const SHOW_LOOP := 16.0 ## seconds of title-screen business before it repeats
const BASH_TIME := 0.6
const FLIP_STRETCH := 1.0 ## how much of the shown flip fits in the skater's own; the catch follows it
const PLANT := Vector3(0.27, 0.0, -0.36) ## where the pushing foot comes down, x toward the toes
const PLANT_AT := 0.25 ## share of the stroke at which it does
const PLANT_END := 0.58 ## how far behind the board's middle it is carried before it has to lift
## Arms through a plain jump: rising, at the top, coming down. One pattern per jump, and in none of
## them do both hands go up together.
const AIR_ARMS: Array = [
	[{"front": Vector3(70, 0, 40), "fb": 14.0, "back": Vector3(-44, 0, 26), "bb": 40.0}, {"front": Vector3(26, 0, 78), "fb": 24.0, "back": Vector3(-24, 0, 40), "bb": 44.0}, {"front": Vector3(40, 0, 30), "fb": 34.0, "back": Vector3(-20, 0, 92), "bb": 12.0}],
	[{"front": Vector3(-20, 0, 96), "fb": 26.0, "back": Vector3(36, 0, 14), "bb": 50.0}, {"front": Vector3(54, 0, 16), "fb": 62.0, "back": Vector3(-50, 0, 58), "bb": 14.0}, {"front": Vector3(16, 0, 98), "fb": 10.0, "back": Vector3(8, 0, 34), "bb": 36.0}],
	[{"front": Vector3(82, 0, 8), "fb": 24.0, "back": Vector3(-60, 0, 22), "bb": 20.0}, {"front": Vector3(88, 0, -4), "fb": 54.0, "back": Vector3(-58, 0, 44), "bb": 10.0}, {"front": Vector3(50, 0, 50), "fb": 16.0, "back": Vector3(-40, 0, 66), "bb": 30.0}],
	[{"front": Vector3(30, 0, 46), "fb": 40.0, "back": Vector3(-10, 0, 100), "bb": 20.0}, {"front": Vector3(4, 0, 30), "fb": 50.0, "back": Vector3(0, 0, 122), "bb": 16.0}, {"front": Vector3(30, 0, 76), "fb": 14.0, "back": Vector3(-34, 0, 30), "bb": 44.0}],
]
## Arm lines in the air: one a jump, laid over whatever the trick does, and never the same one twice running.
const ARM_LINES: Array = [
	{"front": Vector3(10, 0, 96), "fb": 18.0, "back": Vector3(-46, 0, 36), "bb": 32.0}, # front arm out level, back one low behind
	{"front": Vector3(78, 0, 20), "fb": 60.0, "back": Vector3(-22, 0, 94), "bb": 14.0}, # across the chest and out to the back
	{"front": Vector3(-38, 0, 46), "fb": 26.0, "back": Vector3(68, 0, 62), "bb": 36.0}, # swapped over
	{"front": Vector3(46, 0, -4), "fb": 92.0, "back": Vector3(26, 0, 6), "bb": 84.0}, # drawn in tight
	{"front": Vector3(16, 0, 98), "fb": 8.0, "back": Vector3(-14, 0, 98), "bb": 8.0}, # spread like a balance pole
	{"front": Vector3(96, 0, 30), "fb": 14.0, "back": Vector3(-62, 0, 58), "bb": 48.0}, # reaching where he is going
]
const TUCK := 0.14 ## metres the deck and his shoes come up to him at the top of a jump
const POP_TIP := 0.28 ## radians the nose is up as the tail leaves the road: back leg long, front knee high
## What his body does under a flipping board, a third larger than life: it is watched from five metres behind.
## snap / scoop: metres the front / back foot is thrown at the start (x + = toe side, y up, z + = tail). high: extra
## lift of each foot. twist: chest turned against the board, degrees. pitch, roll: of the back. Then the arms.
const FLIP_AIR: Dictionary = {
	"kick": {"snap": Vector3(-0.34, 0.02, -0.14), "scoop": Vector3(0.0, 0.0, 0.05), "high": Vector2(0.0, 0.02), "twist": 30.0, "pitch": -6.0, "roll": 4.0,
		"front": Vector3(55, 0, 74), "fb": 8.0, "back": Vector3(-38, 0, 74), "bb": 12.0},
	# the first trick anybody does: the front foot goes off the heel edge and stays out, knee high, the back foot under him
	"flick": {"snap": Vector3(-0.46, 0.14, -0.12), "scoop": Vector3(0.08, -0.02, 0.0), "high": Vector2(0.1, -0.07), "twist": 56.0, "pitch": -2.0, "roll": 14.0,
		"front": Vector3(46, 0, 74), "fb": 8.0, "back": Vector3(-30, 0, 74), "bb": 12.0},
	"heel": {"snap": Vector3(0.24, 0.04, -0.1), "scoop": Vector3(-0.04, 0.0, 0.04), "high": Vector2(0.02, 0.02), "twist": 26.0, "pitch": 18.0, "roll": -6.0,
		"front": Vector3(-12, 0, 74), "fb": 4.0, "back": Vector3(26, 0, 74), "bb": 6.0},
	"shove": {"snap": Vector3(0.02, 0.0, -0.04), "scoop": Vector3(-0.08, 0.02, 0.36), "high": Vector2(0.07, -0.05), "twist": 52.0, "pitch": -8.0, "roll": 0.0,
		"front": Vector3(36, 0, 78), "fb": 2.0, "back": Vector3(-46, 0, 92), "bb": 0.0},
	"tre": {"snap": Vector3(0.12, 0.04, -0.12), "scoop": Vector3(-0.30, 0.02, 0.24), "high": Vector2(0.09, 0.09), "twist": 40.0, "pitch": -9.0, "roll": -4.0,
		"front": Vector3(6, 0, 62), "fb": 0.0, "back": Vector3(4, 0, 62), "bb": 0.0},
}
const AIR_GAP := Vector2(0.15, 0.2) ## metres his feet go up and the deck stays down in the middle of a turn
const GESTURES: PackedStringArray = ["fist", "brush", "point"]

var skater: Node3D
var hero: Humanoid
var board: Board
## The motion capture library (player/mocap.gd), or null. Everything captured switches on only when
## it has "skate_ride"; without it the procedural poses play as before.
var mocap: Object

var _stance: Node3D
var _poses: Dictionary = {}
var _mirrored: Dictionary = {}
var _up := Vector3.UP
var _fwd := Vector3.FORWARD
var _basis_live := false
var _last_pos := Vector3.ZERO
var _first := true
var _time := 0.0
var _side := 1.0 ## +1 regular (left foot forward), -1 switch; eased
var _lean := 0.0
var _balance := 0.0
var _crouch := 0.0
var _air := 0.0
var _grab := 0.0
var _grind := 0.0
var _manual := 0.0
var _wall := 0.0
var _skitch := 0.0
var _push := 0.0
var _push_p := 0.0
var _travel := 0.0 ## travel direction relative to the board nose, radians, + = left
var _grind_pitch := 0.0
var _manual_dir := 1.0
var _grab_data: Dictionary = GRABS.indy ## the pose in use: a plain grab on its way to its tweak, mirrored in switch
var _grab_name := ""
var _tweak_w := 0.0
var _grab_deck := Transform3D.IDENTITY ## where the pose has the deck, stance axes
var _show_off := Vector2.ZERO ## degrees the lot is turned further to show itself: about the upright, and toward the lens
var _grab_time := 0.0
var _raw_lean := 0.0
var _fast := 0.0 ## 0..1 high speed: lower and more committed
var _tuck := 0.0 ## knees up around the apex
var _reach := 0.0 ## legs stretching for the ground on the way down
var _still := 0.0 ## seconds stopped
var _idle := 0.0
var _land_t := 9.0
var _impact := 0.0
var _flip_arms := 0.0
var _vy := 0.0
var _bob := 0.0
var _bob_vel := 0.0
var _pop_t := 9.0
var _prev_state := GROUND
var _prev_spin := 0.0
var _spin_rate := 0.0
var _bail := 0.0 ## blend toward the tumbled transforms
var _bail_t := 0.0
var _board_fly := Transform3D()
var _board_loose := Transform3D() ## world space
var _board_vel := Vector3.ZERO
var _fall := "" ## which of Fall.PLANS he is in, or was in last
var _fall_side := 1.0
const Fall := preload("res://player/fall.gd")
var _faller := Fall.new()
var _hero_fly := Transform3D()
var _fallen := PackedVector3Array() ## the fallen joints, stance axes
var _fall_long := 0.0 ## seconds this bail lasts in all
var _fall_down := 0.0 ## 0..1 through going down, then
var _fall_high := 0.0 ## metres of air under the skater
var _fall_up := 0.0 ## 0..1 through getting up
var _fall_air := 0.0 ## seconds he has been in the air in this fall
var _stood := PackedVector3Array() ## every joint in the world as last shown, and how fast it moves
var _moves := PackedVector3Array()
var _board_spin := Vector3.ZERO
var _foot_goal: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _game: Node ## the G autoload, when there is one
var _style := 0
var _over := Vector3.ZERO ## eased: knees up, foot snapped out, arms out
var _family_twist := 1.0 ## none when his whole body turns with the trick
var _family := "kick" ## which of FLIP_AIR the flip in hand is
var _family_way := 1.0 ## which way its board turns
var _line := 0 ## which of ARM_LINES this jump has
var _line_flip := false ## this jump had a flip in it
var _line_w := Vector2.ZERO ## its share of the front and back arm
var _tuck_up := 0.0 ## metres the deck is drawn up under him now
var _pop_tip := 0.0 ## radians
var _jitter := Vector3.ZERO
var _takeoff_y := 0.0
var _air_clock := 0.0
var _air_dirty := false ## the landing coming up will be untidy
var _land_amp := 0.0
var _wobble_t := 9.0
var _speed_tuck := 0.0
var _seam_left := 4.0
var _jolt := 0.0
var _lip := 0.0
var _acid := false
var _nose_trick := false
var _late := false
var _was_flipping := false
var _varial := 0.0
var _flow := 0.0
var _cheer_pending := 0.0
var _gesture := ""
var _gesture_t := 0.0
var _lookback_t := 0.0
var _lookback_wait := 3.0
var _scan_t := 0.0
var _aim := Vector3.ZERO
var _aim_on := false
var _aim_w := 0.0
var _query: PhysicsShapeQueryParameters3D

## Mocap's bone order has both arms before both legs; this is the take's index for each of ours.
const FROM_MOCAP: PackedInt32Array = [0, 1, 2, 3, 4, 5, 6, 7, 11, 12, 13, 8, 9, 10, 14, 15, 16]

var _clips: Dictionary = {} ## id -> {clip, fix: Quaternion} or {}
var _capture_side := 1.0 ## +1 when the recorded skater rides regular
var _captured := false
var _raw: Array[Quaternion] = [] ## scratch: a clip's model-space sample
var _base: Array[Quaternion] = [] ## blended parent-relative pose being built
var _layer: Array[Quaternion] = [] ## scratch: the clip being blended in
var _shown: Array[Quaternion] = [] ## last frame's base, for inertial blending
var _offset: Array[Quaternion] = []
var _ride_mean: Array[Quaternion] = []
var _base_hips := Vector3.ZERO
var _ride_hips := Vector3.ZERO ## mean hips offset of the ride cycle
var _iner_t := 9.0
var _ride_t := 0.0
var _idle_clock := 0.0
var _idle_id := "idle_a"
var _start_t := 9.0
var _stop := 0.0
var _stop_t := 0.0
var _duck := 0.0
var _jump := 0.0
var _jump_t := 0.0
var _takeoff_vy := 6.0
var _last_speed := 0.0
var _was_pushing := false
var _remount_t := 9.0
var _last_attack := 0.0
var _bash_t := 9.0 ## seconds since the chrome arm started its swing
var _bash_n := 0
var _bash_hit := false
var _bash_from := Vector3.ZERO
var _bash_hand := Vector3.ZERO ## fist, metres from the chest in stance axes
var _flip_shape: Dictionary = FLIP_SHAPES.kickflip
var _flip_p := 0.0 ## 0..1 over the whole flip as shown, doubles included
var _flip_on := false
var _flip_goal: Dictionary = FLIP_SHAPES.kickflip
var _flip_before: Dictionary = FLIP_SHAPES.kickflip
var _flip_mix := 1.0
var _flip_rate := 2.0
var _flip_axis := Vector3.BACK
var _flip_angle := 0.0 ## turns shown last frame
var _flip_slip := 0.0 ## turns still to be made good after a flip became a double
var _catch_t := 9.0 ## seconds since the feet found the board again
var _shape: Dictionary = BALANCE_SHAPES["50-50"]
var _push_w := 0.0
var _since_push := 9.0
var _pushing := false
var _foot_last := Vector3.ZERO ## where the pushing foot was last put, stance axes: it comes home from there
var _plant_at := Vector3.ZERO ## world point the pushing foot stands on
var _planted := false
var _push_free := Vector3.ZERO ## where it let go
var _push_free_t := 0.2
var _foot_roll := 0.0 ## heel lifting off the ground, radians
var _show_t := 0.0
var _eye := Vector3.BACK ## toward the lens, stance axes
var _across := Vector3.RIGHT ## right across the picture, stance axes
var _save_t := 9.0 ## seconds since the last balance correction
var _save_wait := 0.8
var _save_dir := 1.0
var _save_size := 1.0
var _joint_left := 2.0
var _rail_in_t := -1.0 ## seconds since the skater locked on, -1 off a rail
var _rail_in := Vector3.ZERO ## how far from the rail he was then
var _rail_in_time := 0.1
var _rail_in_hop := 0.0
var _air_vy := 0.0
var _bend := 0.0 ## how hard the rail turns under him, + to the left, about -1..1 at speed
var _work_t := 0.0 ## clock of the balance work: runs faster the faster he goes
var _sway := Vector3.ZERO ## balance work: side to side, knees, twist; each about -1..1
var _hold_from: Dictionary = {} ## the last of HOLDS, blending into
var _hold_to: Dictionary = {} ## the next
var _hold_n := -1
var _hold_leaving := false
var _hold_t := 0.0 ## seconds since the change began
var _hold_wait := 0.0
var _hold_w := 0.0
var _hold_now: Dictionary = HOLDS[0]
var _wall_clock := 0.0
var _hip_live := false
var _hip_at := Vector3.ZERO
var _hip_v := Vector3.ZERO
var _stumble_w := 0.0
var _neck := Vector2.ZERO ## pitch and yaw (degrees) the neck has had to add to keep looking at the lens
var _stumble_t := 9.0
var _stumble_kind := "yaw" ## "yaw": landed crooked, a foot slides off. "flip": deck half caught, front foot hops
var _skid := 0.0
var _stall_turn := 0.0
var _skid_dir := Vector3.FORWARD ## travel, in stance axes, while skidding
var _lag := Vector3.ZERO ## the arms' and coat's sprung delay behind the body, metres-ish in stance axes
var _lag_vel := Vector3.ZERO
var _was_velocity := Vector3.ZERO
var _posed_state := GROUND

# ---- captured skate tricks (assets/mocap_skate, player/skate_clip.gd). A clip carries the whole rider AND the board.
static var skate_dir := "res://assets/mocap_skate/" ## empty or missing: every trick falls back to the poses in this file
## flip_kind -> [clip id, "reversed" to run it off the other end, extra board turns about vertical, how much of
## its own silhouette (FLIP_SHAPES) goes on top]. A hardflip is a kickflip with a frontside shove-it in it; the Diamond
## Drop goes all the way round, under arms thrown up.
const SKATE_FLIPS := {"kickflip": ["kickflip", "", 0.0, 0.0], "treflip": ["tre_flip", "", 0.0, 0.0],
	"heelflip": ["nollie_heel", "reversed", 0.0, 0.0], "shove": ["shove", "", -0.5, 0.0], "hardflip": ["kickflip", "", 0.5, 0.0],
	"diamond_drop": ["kickflip", "", 1.0, 0.8], "fs_shove": ["fs_shove", "", 0.0, 0.0], "bigspin": ["bigspin", "", 0.0, 0.0],
	"bigflip": ["bigflip", "", 0.0, 0.0], "fakie_flip": ["fakie_flip", "", 0.0, 0.0], "fakie_tre": ["fakie_tre", "", 0.0, 0.0],
	"halfcab_flip": ["half_cab_flip", "", 0.0, 0.0], "no_comply": ["no_comply", "", 0.0, 0.0], "boneless": ["boneless", "", 0.0, 0.0]}
## Off the ground with a foot down: [clip seconds at the bottom of the crouch, foot planted, that foot back over the deck]
const SKATE_PLANTS := {"no_comply": [2.38, 2.66, 3.14], "boneless": [2.66, 2.89, 3.47]}
const CAUGHT := 0.9 ## Skater.FLIP_CAUGHT: the moment the catch is heard, and both shoes are down
const SIT_DECK := 0.092 ## metres the board sinks from standing on its wheels to resting on a rail: deck, or trucks
const SIT_TRUCK := 0.027
const SKATE_TIP := 0.1 ## radians added to the captured manual
const FLIP_GAP := 0.05 ## metres kept free between his soles and the highest edge of the board while it turns
const FLIP_ASIDE := 0.07 ## and how far the middle of the deck may drift from between the shoes
## grind_kind -> [the captured body it is ridden with, how much of its own silhouette (BALANCE_SHAPES) goes on top]
const SKATE_GRINDS := {"50-50": ["fs_5050", 0.3], "boardslide": ["fs_boardslide", 0.4], "nosegrind": ["fs_5050", 0.95], "5-0": ["fs_5050", 0.95],
	"smith": ["fs_5050", 0.85], "feeble": ["fs_5050", 0.85], "axle_stall": ["fs_5050", 0.5], "nose_stall": ["fs_5050", 0.6], "tail_stall": ["fs_5050", 0.6],
	"rock": ["fs_boardslide", 0.6], "disaster": ["fs_boardslide", 0.6], "natas": ["fs_5050", 0.6], "payday": ["fs_boardslide", 0.9]}
const DECK_GRINDS: PackedStringArray = ["boardslide", "rock", "disaster", "natas", "payday"] ## these rest on the deck, the others on the trucks
var _sk: SkateClip
var _sk_t := 0.0
var _sk_w := 0.0
var _sk_turn := 0.0 ## extra board yaw, radians
var _sk_whole := Transform3D.IDENTITY ## rider and board together: takes out a captured body turn, tips a manual
var _sk_rise := 0.0 ## metres a mount or dismount is lifted, before it is scaled to our man
var _sk_tilt := Transform3D.IDENTITY ## board and shoes only: one end up on a rail
var _sk_shift := Vector3.ZERO ## hips moved over the truck that carries him
var _sk_cache: Dictionary = {}
var _sk_stick := 0.0 ## 1: the shoes stand on the deck as they will after the trick, wherever the capture has them. step() clears these three
var _sk_reach := 0.0 ## 1: the back hand holds the edge of the board
var _sk_own := 0.0 ## share of the trick's own silhouette laid over the captured body
var _sk_trick := false ## the clip in hand is a flip or a plant: he finishes it before anything else
var _sk_half := false ## he landed backwards and the clip in hand was filmed for the way he faced before
var _sk_turns: Dictionary = {} ## clip -> how far round the board is, frame by frame, radians
var _sk_shoes: Dictionary = {} ## clip -> both shoes on the deck once it is over


## Every captured clip in every shape play asks for, behind the loading screen (Main._warm_up): a first use in the middle
## of a trick cost up to 12 ms. Hands the frame back after each clip.
func warm_clips() -> void:
	var ids: PackedStringArray = ["mount", "dismount", "tic_tac", "bs_flip", "bs_180", "ollie", "manual_loop", "nose_manual_loop", "push_loop", "cruise_loop", "stand_loop"]
	for table: Dictionary in [SKATE_FLIPS, SKATE_GRINDS]:
		for entry: Array in table.values():
			if not ids.has(entry[0]):
				ids.append(entry[0])
	for id in ids:
		for side: float in [1.0, -1.0]:
			for how: String in ["", "reversed"]:
				if how != "" and (id.ends_with("_loop") or id in ["fs_5050", "fs_boardslide"] or id.ends_with("mount")):
					continue
				var was := _side
				_side = side
				var clip := _skate(id, how)
				_side = was
				if clip:
					_body_turn(clip, 0.0)
					if clip.event("land") > 0.0:
						_shoes_on(clip)
		await get_tree().process_frame


## Clip by id for the stance he is in now, or null when the pack is not installed.
func _skate(id: String, how: String = "") -> SkateClip:
	var key := id + how + ("" if _side >= 0.0 else "_m")
	if not _sk_cache.has(key):
		var clip := SkateClip.open(skate_dir, id)
		if clip and how == "reversed":
			clip = clip.reversed()
		_sk_cache[key] = clip.mirrored() if clip and _side < 0.0 else clip
	return _sk_cache[key]


## How far the clip has turned his body from the way he rode in, radians about up. The board tells it best.
func _body_turn(clip: SkateClip, time: float) -> float:
	if float(clip.info.body) == 0.0:
		return 0.0
	if not _sk_turns.has(clip):
		var table := PackedFloat32Array()
		var sum := 0.0
		for f in clip.body.frames:
			var nose := clip.board(f / clip.body.fps).basis.z
			var now := atan2(nose.x, nose.z)
			sum += now if table.is_empty() else wrapf(now - sum, -PI, PI)
			table.append(sum)
		_sk_turns[clip] = table
	var turns: PackedFloat32Array = _sk_turns[clip]
	var x := clampf(time * clip.body.fps, 0.0, turns.size() - 1.001)
	return lerpf(turns[int(x)], turns[int(x) + 1], fposmod(x, 1.0)) * float(clip.info.body) / float(clip.info.shove)


## Both shoes as they stand on the deck once the trick is over: [left, right], measured from the deck, and that deck.
func _shoes_on(clip: SkateClip) -> Array[Transform3D]:
	if not _sk_shoes.has(clip):
		var when := clip.event("land")
		while when < clip.event("land") + 0.2 and minf(clip.contact(when, 0), clip.contact(when, 1)) < 0.9:
			when += 1.0 / clip.body.fps
		var pose: Array[Quaternion] = []
		var hips := clip.body.sample(when, pose)
		var at := PackedVector3Array()
		var turn: Array[Quaternion] = []
		for i in 17:
			var parent: int = Humanoid.PARENTS[i]
			turn.append(pose[FROM_MOCAP[i]] * hero._canon[i])
			at.append(hero.rest_position(i) + hips * hero.height / 1.8 if parent < 0 else at[parent] + turn[parent] * (hero.rest_position(i) - hero.rest_position(parent)))
		var deck := clip.board(when)
		var from := deck.affine_inverse()
		var out: Array[Transform3D] = [from * Transform3D(Basis(turn[10]), at[10]), from * Transform3D(Basis(turn[16]), at[16]), deck]
		_sk_shoes[clip] = out
	return _sk_shoes[clip]


## He comes down facing the way he came from: the skater's node jumps half round to its new travel in one tick and
## the stance changes its name. In the world nothing may move, so everything remembered goes round the other way.
func _turn_node(by: float, swapped: bool) -> void:
	var back := Basis(Vector3.UP, -by)
	if swapped:
		_side = -signf(_side)
		_sk_half = not _sk_half
		_turned_t = 0.0
	var q := back.get_rotation_quaternion()
	hero.transform = Transform3D(back, Vector3.ZERO) * hero.transform
	for n in _sk_spots.size():
		if n == 0:
			var stand := hero.rest_position(0)
			_sk_spots[0] = Transform3D(Basis.IDENTITY, back * (stand + _sk_spots[0].origin) - stand)
		else:
			_sk_spots[n] = Transform3D(back, Vector3.ZERO) * _sk_spots[n]
	if _sk_pose.size() == 17:
		_sk_pose[0] = (q * _sk_pose[0]).normalized()
	for side in 2:
		_sk_knee[side] = back * _sk_knee[side]
		_sk_knee_from[side] = back * _sk_knee_from[side]
	_offset_skate()
	if swapped:
		# his feet are where they were: they are walked over to their new places, and a push under way is given up
		for n in 2:
			_swap_from[n] = hero.transform * _foot_goal[n]
		_swap_hips = hero.transform * (hero.rest_position(0) + hero._hips_off)
		_swap_q.resize(17)
		for i in 17:
			_swap_q[i] = hero._cur[i]
		_swap_q[0] = hero.transform.basis.get_rotation_quaternion() * hero._cur[0]
		_swap_lift = 0.07 if _prev_state != AIR else 0.0
		_swap_t = 0.0
		for n in 2: # the knees go round to their new side at a knee's pace
			_swap_knee[n] = hero.transform.basis * _knee_way[n]
		_push_w = 0.0
		_planted = false
	_travel = wrapf(_travel - by, -PI, PI)
	_lag = back * _lag
	_lag_vel = back * _lag_vel


## After the body has been turned about under him: from how he stood to how the new stance wants him, feet each lifted a
## little on the way. Every layer mirrors itself at once on a change of stance; this is what keeps that from being one frame.
const SWAP_TIME := 0.3
var _swap_t := 9.0
var _swap_lift := 0.0
var _swap_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## feet, stance axes
var _swap_hips := Vector3.ZERO ## stance axes
var _swap_knee: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## stance axes
var _swap_q: Array[Quaternion] = [] ## the joints as shown; the hips' one in stance axes


func _carry_swap(from: Transform3D, delta: float) -> void:
	if _swap_t >= SWAP_TIME or _bail > 0.01:
		return
	var k := smoothstep(0.0, 1.0, _swap_t / SWAP_TIME)
	var inv := from.affine_inverse()
	var up := inv.basis * Vector3.UP
	if _swap_t == 0.0:
		for n in 2:
			_knee_way[n] = inv.basis * _swap_knee[n]
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var at := (inv * _swap_from[limb]).lerp(hero._ik_target[limb], k) + up * (_swap_lift * sin(k * PI))
		hero._ik_target[limb] = at
		_foot_goal[limb] = at
	var stand := hero.rest_position(0)
	hero._hips_tgt = (inv * _swap_hips - stand).lerp(hero._hips_tgt, k)
	_swap_q.resize(17)
	for i in 17:
		var was := from.basis.get_rotation_quaternion().inverse() * _swap_q[0] if i == 0 else _swap_q[i]
		hero._tgt[i] = was.normalized().slerp(hero._tgt[i].normalized(), k)
	_swap_t += delta


## The hero's node has been given another place: his joints stay where they were in the world and are sprung from there.
func _keep_joints(was: Transform3D, now: Transform3D) -> void:
	var over := now.affine_inverse() * was
	var q := over.basis.get_rotation_quaternion()
	hero._cur[0] = (q * hero._cur[0]).normalized()
	hero._vel[0] = q * hero._vel[0]
	var stand := hero.rest_position(0)
	if _hip_live:
		_hip_at = over * (stand + _hip_at) - stand
		_hip_v = over.basis * _hip_v


## Which captured trick this moment is, and where in it we are. Runs once a frame, before the board is placed.
func _drive_skate(state: int, velocity: Vector3, delta: float) -> void:
	var clip: SkateClip = null
	var at := 0.0
	var turn := 0.0
	var want := 1.0
	var whole := Transform3D.IDENTITY
	var tilt := Transform3D.IDENTITY
	var shift := Vector3.ZERO
	var trick := false
	var rise := clampf(velocity.y / _takeoff_vy, -1.0, 1.0)
	var loading := _num("crouch", 0.0) > 0.01
	var spinning := absf(_spin_rate) > (60.0 if _sk_spun else 140.0)
	_find_act(state, delta)
	if _act != "":
		clip = _skate("mount" if _act == "mount" else "dismount")
		if clip:
			at = HELD_AT + 0.05 * sin(_time * 1.3) if _act == "held" else _act_t
			whole.origin = Vector3(0, 0, _act_far * (1.0 - smoothstep(MOUNT_FROM, MOUNT_END, _act_t)) if _act == "mount" else 0.0)
	elif state == GROUND and _tic_w > 0.0 and not loading:
		clip = _skate("tic_tac", "" if (_tic_way > 0.0) == (_side >= 0.0) else "reversed")
		if clip:
			# half a turn on the back wheels with the free foot shoving: it runs as far as he has really turned
			at = lerpf(1.72, 2.15, _tic / PI)
			var nose := clip.board(at).basis.z
			whole = Transform3D(Basis(Vector3.UP, -atan2(nose.x, nose.z)), Vector3.ZERO)
			want = _tic_w
	elif state == GROUND and SKATE_PLANTS.has(_planting()):
		# crouched for it, then one foot off the board and onto the road
		clip = _skate(_planting())
		if clip:
			var marks: Array = SKATE_PLANTS[_planting()]
			var down := _num("plant_t", 0.0)
			if down <= 0.0 or _sk != clip:
				_plant_from = float(marks[0]) - 0.3 * (1.0 - sqrt(_crouch))
			at = lerpf(_plant_from, marks[1], down)
			_sk_reach = smoothstep(0.35, 0.9, _crouch) if _planting() == "boneless" else 0.0
			trick = true
	elif state == AIR and _flip_on and SKATE_FLIPS.has(_str("flip_kind")) and int(_num("_flip_turns", 1.0)) == 1:
		var kind := _str("flip_kind")
		var entry: Array = SKATE_FLIPS[kind]
		_sk_spun = spinning and kind == "kickflip"
		clip = _spun("bs_flip") if _sk_spun else _skate(entry[0], _other_way(kind) if entry[1] == "" else entry[1])
		if clip:
			trick = true
			var done := minf(_flip_p / CAUGHT, 1.0)
			if clip.event("flip_start") > 0.0:
				at = clip.air_time(rise, done)
				var whirl := smoothstep(clip.event("flip_start"), clip.event("catch"), at)
				turn = float(entry[2]) * TAU * _side * whirl
			else:
				at = lerpf(SKATE_PLANTS[kind][1], SKATE_PLANTS[kind][2], done)
				_sk_reach = 1.0 - smoothstep(0.62, 0.8, done) if kind == "boneless" else 0.0
			_sk_own = float(entry[3]) * smoothstep(0.02, 0.2, done)
			# filmed, the second shoe often comes down only as the wheels do. Ours are both there when the catch is heard
			_sk_stick = smoothstep(0.86 if SKATE_PLANTS.has(kind) else 0.6, 0.99, done)
	elif state == AIR and _str("flip_kind") == "" and _str("grab_kind") == "":
		if _sk and _sk_trick and _sk_w > 0.3:
			clip = _sk # still the same trick until he is down
			turn = _sk_turn
			trick = true
			_sk_stick = 1.0
		else:
			_sk_spun = spinning
			clip = _spun("bs_180") if spinning else _skate("ollie")
		if clip:
			at = maxf(clip.air_time(rise), _sk_t - _sk_slip if clip == _sk else 0.0)
			if not trick:
				_sk_stick = smoothstep(0.1, 0.24, _air_clock) # filmed, the board hangs under one shoe for most of a jump. Ours has both on it once it is level
				_sk_plain = true
			# a big air is longer than any capture: once he is clear of the lip his own styles take over
			want = (1.0 - _grab) * (1.0 - smoothstep(7.5, 9.5, _takeoff_vy) * smoothstep(0.15, 0.4, _air_clock) * smoothstep(0.0, 0.25, absf(rise)))
			if skater.get("vert") == true:
				want = 0.0
	elif state == GROUND and _land_t < 0.5 and _crouch < 0.2 and not loading:
		clip = _sk if _sk and _sk.event("land") > 0.0 else _skate("ollie") # ride out of the trick he landed
		if clip:
			at = clip.event("land") + _land_t
			turn = _sk_turn
			trick = clip == _sk and _sk_trick
			_sk_stick = 1.0 - smoothstep(0.08, 0.25, _land_t) if trick else 0.0
			want = 1.0 - smoothstep(0.2, 0.5, _land_t)
	elif state == GROUND and (loading or _crouch > 0.02 and _push < 0.5):
		# loading: the captured rider sinks to the bottom of his crouch and waits there for the pop. The first
		# tenths go fastest, so a quick tap out of a push is a crouch too
		clip = _skate("ollie")
		if clip:
			at = clip.event("pop") - 0.3 - 0.22 * (1.0 - sqrt(_crouch))
			want = 1.0 if loading else smoothstep(0.02, 0.3, _crouch)
	elif state == GRIND and SKATE_GRINDS.has(_str("grind_kind")):
		var kind := _str("grind_kind")
		clip = _skate(SKATE_GRINDS[kind][0])
		if clip:
			# the captured hold is a third of a second: wander about in it, never the same way twice
			at = lerpf(clip.event("lock"), clip.event("release"), 0.5 + 0.5 * _n(70.0, 0.7))
			# he and the board come down until the trucks, or the deck in a slide, really rest on the rail
			var rest := Vector3(0, SIT_DECK if kind in DECK_GRINDS else SIT_TRUCK, 0)
			whole.origin = -(rest + Vector3(0, clip.board(at).origin.y - Board.DECK_Y, 0)) * _grind
			if absf(_grind_pitch) > 0.001:
				# one end of the board up: it turns about the truck that is down and takes the shoes along
				var down := Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z * (1.0 if _grind_pitch > 0.0 or kind == "smith" or kind == "feeble" else -1.0))
				var tip := Basis(Vector3.RIGHT, _grind_pitch)
				tilt = Transform3D(tip, down - tip * down)
			tilt = _rock_deck(SIT_DECK if kind in DECK_GRINDS else SIT_TRUCK) * tilt
			shift = Vector3((0.1 if kind == "smith" else -0.1 if kind == "feeble" else 0.0) * _side, 0.0, clampf(_grind_pitch * 0.75, -0.18, 0.18)) * _grind
	elif state == MANUAL:
		clip = _skate("manual_loop" if _manual_dir > 0.0 else "nose_manual_loop")
		at = _time
		# he holds it lower than a chase camera can see: tip rider and board together, about the wheels that are down
		var on := Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z * _manual_dir)
		var tip := Basis(Vector3.RIGHT, SKATE_TIP * _manual_dir)
		whole = Transform3D(tip, on - tip * on)
	elif state == GROUND and _push > 0.05:
		clip = _skate("push_loop")
		if clip:
			# his foot is down from plant to lift, ours from PLANT_AT to about 0.6 of the stroke
			var down := clip.event("plant_r", clip.event("plant_l", 0.2 * clip.body.length))
			var up := clip.event("lift_r", clip.event("lift_l", 0.6 * clip.body.length))
			if _push_p < PLANT_AT:
				at = down * _push_p / PLANT_AT
			elif _push_p < 0.6:
				at = lerpf(down, up, (_push_p - PLANT_AT) / (0.6 - PLANT_AT))
			else:
				at = lerpf(up, clip.body.length, (_push_p - 0.6) / 0.4)
		want = _push
	else:
		var long := _long_way(state, delta)
		if long > 0.0:
			clip = _skate("cruise_loop" if _num("speed", 0.0) > 1.0 else "stand_loop")
			at = _time
			want = long
	if state != GROUND or _push > 0.05 or _crouch > 0.05:
		_long_t = -1.0
	if state == BAIL or _bail > 0.01 or _bash_t < BASH_TIME or _skitch > 0.05 or _wall > 0.05 or _stumbling() > 0.05 or _skid > 0.05 or _grab > 0.3 or _varial != 0.0 or _num("body_varial_t", 0.0) > 0.0:
		clip = null
	if clip:
		_sk_slip = move_toward(_sk_slip, 0.0, delta * 0.8)
		if clip != _sk:
			if _sk_w > 0.05:
				_offset_skate()
			_sk_slip = 0.0
			_sk_half = false
		elif not clip.body.loop and state != GRIND and _num("plant_t", 0.0) <= 0.0 and _sk_w > 0.05 and absf(at + _sk_slip - _sk_t) > 0.025:
			# the same clip asked to skip ahead (a pop before he was fully down): run through a little, ease the rest
			_sk_slip = clampf(_sk_t - at, -0.06, 0.06)
			if absf(at + _sk_slip - _sk_t) > 0.02:
				_offset_skate()
		_sk = clip
		_sk_t = at + _sk_slip
		_sk_turn = turn
		_sk_trick = trick
		if float(clip.info.body) != 0.0:
			# our skater node does the turning: the board hangs back a little and is straight again when it lands,
			# and hips and shoulders stay as far ahead of it as they were
			var k := (_sk_t - clip.event("pop")) / (clip.event("land") - clip.event("pop"))
			var late := clampf(_spin_rate / 200.0, -1.0, 1.0) * 0.34 * _window(k, 0.0, 0.15, 0.6, 1.0)
			whole = Transform3D(Basis(Vector3.UP, late - _body_turn(clip, _sk_t)), Vector3.ZERO)
		if _sk_half:
			whole = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * whole
		_sk_rise = _act_height(clip, _sk_t) if _act != "" else 0.0
		_sk_whole = whole
		_sk_tilt = tilt
		_sk_shift = shift
	elif state != AIR:
		_sk_spun = false
		_sk_trick = false
	# where the capture stands bolt upright he keeps a bend in the knees: rolling between strokes, and coming down
	var soft := 0.0
	if clip and state == GROUND and _push > 0.05 and _land_t > 0.5 and _crouch < 0.02:
		soft = 0.13 * _push
	elif clip and state == AIR:
		soft = 0.24 * maxf(smoothstep(0.1, -0.6, rise), smoothstep(0.2, 0.8, _sk_stick)) + 0.23 * _window(_flip_p, 0.08, 0.36, 0.5, 0.85) * float(_flip_on and not _flip_plant) # he was filmed coming down on straight legs; ours are ready for it
	elif clip and state == GROUND and _land_t < 0.25:
		soft = 0.2 * (1.0 - smoothstep(0.06, 0.25, _land_t)) # nor may he pop up again as the wheels touch
	elif clip and state == MANUAL:
		soft = 0.06
	elif clip and state == GROUND and _crouch > 0.02:
		soft = 0.13 * sqrt(_crouch) * float(not SKATE_PLANTS.has(_planting()))
	elif clip and clip.body.loop:
		soft = 0.07
	if state == GROUND:
		soft = maxf(soft, 0.1 * _shaken())
	_sk_soft = _ease(_sk_soft, soft, 16.0, delta)
	# taken up quickly, let go of slowly: dropped in a tenth of a second, a pop off a rail threw the knees half a metre
	var goal := want if clip else 0.0
	var quick := 13.0 if _str("grab_kind") != "" else 9.0 if goal >= _sk_w or state == BAIL or _bash_t < BASH_TIME else 4.5
	_sk_w = move_toward(_sk_w, goal, delta * quick)
	_sk_age += delta


var _joints_from := Transform3D.IDENTITY
var _joints_kept := false
var _turned_t := 9.0 ## seconds since he landed backwards
var _dip_size := 0.0
var _sk_soft := 0.0 ## metres the hips hang lower than captured
const MOUNT_FROM := 1.1 ## in the captured mount: running, board in hand
const MOUNT_END := 1.95 ## both feet on it and rolling
const HELD_AT := 3.2 ## in the dismount: stood on both feet, board in hand
var _act := "" ## getting on and off: "mount", "dismount", "held" (off the board, waiting)
var _act_t := 0.0
var _act_rise: Dictionary = {} ## clip id -> metres per frame
var _act_far := 0.0 ## metres behind the spot he runs up from
var _done_left := 0.0 ## a job is done: get off at the next quiet moment within this time
var _tic := 0.0 ## radians turned in this kick-turn
var _tic_way := 1.0 ## + left
var _tic_w := 0.0
var _was_yaw := 0.0


## Metres to raise a mount or dismount so that he runs on the ground. The importer took the board's way into his
## hand for a flight; what it removed is put back, and what is left over is read off his lower shoe.
func _act_height(clip: SkateClip, time: float) -> float:
	var id: String = clip.body.id
	if not _act_rise.has(id):
		var raw := PackedFloat32Array()
		var pose: Array[Quaternion] = []
		for f in clip.body.frames:
			var when := f / clip.body.fps
			var up := clip.lift(when)
			if up > 0.0:
				var hips := clip.body.sample(when, pose)
				var low := 9.0
				for leg: int in [8, 14]:
					var at := hero.rest_position(0).y + hips.y + up
					at += (pose[FROM_MOCAP[0]] * hero._canon[0] * (hero.rest_position(leg) - hero.rest_position(0))).y
					at += (pose[FROM_MOCAP[leg]] * hero._canon[leg] * (hero.rest_position(leg + 1) - hero.rest_position(leg))).y
					at += (pose[FROM_MOCAP[leg + 1]] * hero._canon[leg + 1] * (hero.rest_position(leg + 2) - hero.rest_position(leg + 1))).y
					low = minf(low, at - hero.ankle_height())
				up -= low
			raw.append(up)
		var eased := PackedFloat32Array()
		for f in raw.size():
			var sum := 0.0
			for k in range(-5, 6):
				sum += raw[clampi(f + k, 0, raw.size() - 1)] / 11.0
			eased.append(sum if clip.lift(f / clip.body.fps) > 0.0 else 0.0)
		_act_rise[id] = eased
	var table: PackedFloat32Array = _act_rise[id]
	var x := clampf(time * clip.body.fps, 0.0, table.size() - 1.001)
	return lerpf(table[int(x)], table[int(x) + 1], fposmod(x, 1.0))


func _start_mount(far: float) -> void:
	_act = "mount"
	_act_t = MOUNT_FROM
	_act_far = far


func _on_teleported() -> void:
	_done_left = 0.0
	if int(_num("state", GROUND)) == GROUND:
		_start_mount(0.7)


func _on_mission_started(_id: String, _title: String) -> void:
	# the camera looks at the job first: when it comes back he stands there with the board in his hand
	if int(_num("state", GROUND)) == GROUND and _num("speed", 0.0) < 1.0 and _act != "mount":
		_act = "held"


func _on_mission_finished(_id: String, _title: String, success: bool, _reward: int) -> void:
	_done_left = 9.0 if success else 0.0


## Off the board and on again, and the kick-turn he uses when he hardly rolls. Any real input ends all of it.
func _find_act(state: int, delta: float) -> void:
	var speed := _num("speed", 0.0)
	var phase := _num("push_phase", 0.0)
	var pushing := phase > 0.001 and phase < 0.999
	var yaw := skater.global_rotation.y
	var turned := wrapf(yaw - _was_yaw, -PI, PI)
	_was_yaw = yaw
	var busy := state != GROUND or _num("crouch", 0.0) > 0.01 or _num("attacking_t", 0.0) > 0.0 or _bail > 0.01
	var rate := turned / delta
	if not busy and _act == "" and not pushing and speed < 2.6 and absf(rate) > 0.7 and absf(rate) < 12.0:
		if _tic_w <= 0.0 or signf(rate) != _tic_way:
			_tic = 0.0
			_tic_way = signf(rate)
		_tic = fposmod(_tic + absf(turned), PI)
		_tic_w = move_toward(_tic_w, 1.0, delta * 8.0)
	else:
		_tic_w = 0.0 if busy or pushing else move_toward(_tic_w, 0.0, delta * 6.0)
	if busy:
		_act = ""
		return
	match _act:
		"mount":
			_act_t += delta * clampf(speed / 2.0, 1.15, 1.8)
			if _act_t >= MOUNT_END or speed > 7.0:
				_act = ""
		"dismount":
			_act_t += delta * clampf(speed / 1.4, 0.75, 1.5)
			if pushing or speed > 3.4:
				if _act_t > 1.6:
					_start_mount(0.0)
				else:
					_act = ""
			elif _act_t >= HELD_AT or _act_t > 2.35 and speed < 0.3:
				_act = "held"
		"held":
			if pushing or speed > 0.8:
				_start_mount(0.0)
		_:
			if _done_left > 0.0:
				_done_left -= delta
				if speed < 2.6 and not pushing and _land_t > 0.6 and absf(_raw_lean) < 0.25:
					_act = "dismount"
					_act_t = 1.3
					_done_left = 0.0


var _sk_spun := false ## the spin in hand is worn as one of the captured 180s


var _long_t := -1.0 ## seconds he has rolled, or stood, with nothing asked of him
var _long_roll := true


## Nothing asked of him for a while: now and then he straightens up and just rolls, or stands on the board with both
## feet. It comes and goes slowly over the ride that is there anyway, and any input ends it.
func _long_way(state: int, delta: float) -> float:
	var speed := _num("speed", 0.0)
	var rolling := speed > 3.0 and speed < 10.5
	if state != GROUND or absf(_raw_lean) > 0.2 or _land_t < 1.0 or not (rolling or _idle > 0.95) or _aim_w > 0.3 or _gesture != "" or _up.y < 0.97 or rolling != _long_roll:
		_long_roll = rolling
		_long_t = -1.0
		return 0.0
	_long_t = maxf(_long_t, 0.0) + delta
	var round := fmod(_long_t, 11.0)
	return _window(round, 3.0, 4.4, 8.0, 9.4) * (0.85 if rolling else 1.0)


## The trick he has put a foot down for, or is crouching for.
func _planting() -> String:
	var kind := _str("flip_kind") if _num("plant_t", 0.0) > 0.0 else _str("plant_kind")
	return kind if _num("crouch", 0.0) > 0.01 or _num("plant_t", 0.0) > 0.0 else ""


## The shove-its were filmed one way round each. The skater's own axis says which way this one goes.
func _other_way(kind: String) -> String:
	if kind != "bigspin" and kind != "fs_shove":
		return ""
	var filmed := -1.0 if kind == "bigspin" else 1.0
	return "reversed" if _vec("flip_axis", Vector3.ZERO).y * _side * filmed < -0.01 else ""


## A captured backside 180 for a right turn, run off the other end of the board for a left one.
func _spun(id: String) -> SkateClip:
	return _skate(id, "" if (_spin_rate > 0.0) == (_side >= 0.0) else "reversed")


var _sk_deck_new := false
var _sk_deck_off := Quaternion.IDENTITY
var _sk_age := 9.0 ## seconds since one clip took over from another
var _sk_pose: Array[Quaternion] = [] ## parent-relative, Humanoid order: what was shown last
var _sk_off: Array[Quaternion] = []
var _sk_spots: Array[Transform3D] = [] ## hips, left sole, right sole, deck: what was shown last
var _sk_from: Array[Transform3D] = []
var _sk_knee: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD] ## which way each knee points
var _sk_knee_from: Array[Vector3] = [Vector3.FORWARD, Vector3.FORWARD]
var _sk_slip := 0.0 ## seconds the clip still runs behind (or ahead of) the moment it is asked for


## The knees come up as he nears the top and the legs go out again for the road: the board and both shoes move
## together, the skater's own flight is not touched.
func _find_tuck(state: int, velocity: Vector3, delta: float) -> void:
	var up := 0.0
	if state == AIR and _str("grab_kind") == "" and skater.get("vert") != true and not (_flip_on and _flip_plant):
		var sinking := -velocity.y / maxf(_takeoff_vy, 1.0)
		up = TUCK * smoothstep(0.1, 0.34, _air_clock) * (1.0 - smoothstep(0.25, 0.85, sinking)) * clampf(_takeoff_vy / 6.5, 0.6, 1.0)
	_tuck_up = _ease(_tuck_up, up, 9.0 if up > _tuck_up else 14.0, delta)
	_pop_tip = POP_TIP * _window(_pop_t, 0.0, 0.035, 0.08, 0.2) if state == AIR and not (_flip_on and _flip_plant) else 0.0


## What the tuck and the pop do to the deck and the shoes on it, stance space: tipped about the back foot and lifted.
func _drawn_up() -> Transform3D:
	var tip := Basis(Vector3.RIGHT, _pop_tip)
	var on := Vector3(0, Board.DECK_Y, FOOT_Z)
	return Transform3D(tip, on - tip * on + Vector3.UP * _tuck_up)


## A pop with no time to load it: he drops under the board for a blink as it leaves the ground.
func _dip() -> float:
	return 0.16 * _dip_size * _window(_pop_t, 0.0, 0.03, 0.05, 0.17) if _pop_t < 0.2 else 0.0


## Clip to clip: keep the difference and let it fade, like _apply_base does.
func _offset_skate() -> void:
	_sk_deck_new = true
	_sk_off = _sk_pose.duplicate()
	_sk_from = _sk_spots.duplicate()
	_sk_age = 0.0


## 1 just after a hand-over, 0 once it has faded.
func _carry(over: float = 0.16) -> float:
	return 1.0 - smoothstep(0.0, over, _sk_age) if _sk_off.size() == 17 and _sk_from.size() == 4 else 0.0


## Hips, soles and deck ease from clip to clip as well, in stance space: what was shown, fading into what is asked.
func _ease_spot(n: int, want: Transform3D) -> Transform3D:
	_sk_spots.resize(4)
	var k := _carry()
	if k > 0.001:
		var from := _sk_from[n].orthonormalized()
		want = want.orthonormalized()
		if n == 3:
			# a turning board keeps turning: what it was off by at the hand-over fades, not the way to where it was
			var now := want.basis.get_rotation_quaternion()
			if _sk_age <= 0.0 or _sk_deck_new:
				_sk_deck_new = false
				var a := (from.basis.get_rotation_quaternion() * now.inverse()).normalized()
				var b := ((from.basis * Basis(Vector3.UP, PI)).get_rotation_quaternion() * now.inverse()).normalized()
				_sk_deck_off = a if absf(a.w) > absf(b.w) else b # nose or tail, a board is the same: never spin it for that
			want = Transform3D(Basis(Quaternion.IDENTITY.slerp(_sk_deck_off, k) * now), want.origin.lerp(from.origin, k))
		else:
			want = want.interpolate_with(from, k)
	_sk_spots[n] = want
	return want


## The filmed rider leaves his board half a metre behind at the top of a flip. Ours takes it along: whatever it is further off
## than it needs to turn is taken out, most of it by the board and the rest by the shoes that go after it.
func _pull_flip() -> void:
	_flip_pull = Vector3.ZERO
	_flip_reach = Vector3.ZERO
	if not _sk_trick or _sk == null or _flip_plant and _flip_on or int(_num("state", GROUND)) != AIR or _sk_w < 0.01:
		return
	var soles := _sk.body.sample(_sk_t, _raw) * hero.height / 1.8
	var at := PackedVector3Array()
	for i in 17:
		var parent: int = Humanoid.PARENTS[i]
		at.append(hero.rest_position(i) + soles if parent < 0 else at[parent] + _raw[FROM_MOCAP[parent]] * hero._canon[parent] * (hero.rest_position(i) - hero.rest_position(parent)))
	var between := _sk_whole * ((at[10] + at[16]) * 0.5 - Vector3.UP * hero.ankle_height())
	var low := minf(at[10].y, at[16].y) - hero.ankle_height()
	var deck := _skate_deck()
	var off := between - deck.origin
	var side := Vector3(off.x, 0.0, off.z)
	var clear := low - deck.origin.y - Board.HALF_LENGTH * absf(deck.basis.z.y) - Board.HALF_WIDTH * absf(deck.basis.x.y)
	var far := side.normalized() * maxf(side.length() - FLIP_ASIDE, 0.0) * smoothstep(0.0, 0.08, clear) + Vector3.UP * maxf(clear - FLIP_GAP, -0.13 * _window(_flip_p, 0.04, 0.2, 0.6, 0.86))
	_flip_pull = Vector3(far.x * 0.85, far.y * 0.8, far.z * 0.85) * (1.0 - _sk_stick)
	_flip_reach = -far * 0.2 * (1.0 - _sk_stick)


var _flip_pull := Vector3.ZERO
var _flip_reach := Vector3.ZERO


## Deck centre in stance space as captured.
func _skate_board() -> Transform3D:
	var deck := _ease_spot(3, _skate_deck())
	if deck.basis.z.z < 0.0 and int(_num("state", GROUND)) != AIR:
		deck.basis = deck.basis * Basis(Vector3.UP, PI) # half round is as good as straight once it rolls
	return deck


func _skate_deck() -> Transform3D:
	var b := _sk.board(_sk_t)
	b.origin.y += _sk_rise
	if _sk_plain and b.basis.y.y > 0.2: # and it comes level under him sooner than it was filmed
		var flat := Vector3(b.basis.z.x, 0.0, b.basis.z.z).normalized()
		b.basis = Basis(b.basis.get_rotation_quaternion().slerp(Basis(Vector3.UP.cross(flat), Vector3.UP, flat).get_rotation_quaternion(), 0.65 * _sk_stick))
	return _sk_whole * _sk_tilt * Transform3D(Basis(Vector3.UP, _sk_turn) * b.basis, b.origin)


var _deck_mid := Vector3.ZERO


## In a shove-it the board goes round flat: nothing to get out of the way of, so his shoes wait over it instead of beside it.
func _over_deck(foot: Vector3, mid: Vector3, ankle: float, w: float) -> Vector3:
	if not _flip_on or not _str("flip_kind") in ["shove", "fs_shove", "bigspin"]:
		return foot
	w *= smoothstep(0.0, 0.14, _flip_p)
	var x := foot.x - mid.x
	var held := signf(x) * (minf(absf(x), 0.1) + 0.25 * maxf(absf(x) - 0.1, 0.0))
	foot.x = lerpf(foot.x, mid.x + held, w)
	foot.y = lerpf(foot.y, maxf(foot.y, mid.y + ankle + 0.07), w * _window(_flip_p, 0.06, 0.2, 0.6, 0.85))
	return foot


## Put the captured rider on the hero. Call last, just before hero.transform is set. Returns the new hero_tf.
func _wear_skate(from: Transform3D) -> Transform3D:
	var hips := _sk.body.sample(_sk_t, _raw) + Vector3(0, _sk_rise, 0)
	var size := hero.height / 1.8
	var carry := _carry(0.26 if int(_num("state", GROUND)) == GRIND else 0.16) # onto a rail his arms come round, they do not jump
	var facing := _sk_whole.basis.get_rotation_quaternion()
	_sk_pose.resize(17)
	for i in 17:
		var parent: int = Humanoid.PARENTS[i]
		var q := _raw[FROM_MOCAP[i]]
		if parent >= 0:
			q = _raw[FROM_MOCAP[parent]].inverse() * q
		else:
			q = facing * q # hips are kept as they face in the stance, whatever the clip has been turned by
		if carry > 0.001:
			q = q.slerp(_sk_off[i], carry)
		_sk_pose[i] = q.normalized()
		hero._tgt[i] = hero._tgt[i].slerp(_sk_pose[i], _sk_w).normalized()
	# the turn goes into his hips, not into his node: the joint springs live in the node's space and would trail it
	var to := from.interpolate_with(Transform3D.IDENTITY, _sk_w)
	var stand := hero.rest_position(0)
	var set_down := _ease_spot(0, Transform3D(Basis.IDENTITY, _sk_whole * (stand + hips * size) - stand)).origin
	hero._hips_tgt = hero._hips_tgt.lerp(set_down, _sk_w)
	# soles go exactly where the capture has them on the deck, whatever the blend
	var at := PackedVector3Array()
	var turn: Array[Quaternion] = []
	for i in 17:
		var parent: int = Humanoid.PARENTS[i]
		turn.append(_raw[FROM_MOCAP[i]] * hero._canon[i])
		at.append(hero.rest_position(i) + hips * size if parent < 0 else at[parent] + turn[parent] * (hero.rest_position(i) - hero.rest_position(parent)))
	for i in 17:
		var by := _sk_whole * _sk_tilt if i == 10 or i == 16 else _sk_whole
		at[i] = by * at[i] + (_flip_reach if i == 10 or i == 16 else Vector3.ZERO)
		if _flip_on and not _flip_plant and i == (10 if _side >= 0.0 else 16):
			# the flick, larger than life: off the edge the way the board is sent, then the knee comes up out of its way
			var kick: Vector3 = _flip_shape.kick * Vector3(_side, 1.0, 1.0)
			at[i] += (kick * 0.46 * _window(_flip_p, 0.08, 0.22, 0.26, 0.5) + Vector3.UP * 0.07 * _window(_flip_p, 0.2, 0.42, 0.48, 0.8)) * (1.0 - _sk_stick)
		turn[i] = by.basis.get_rotation_quaternion() * turn[i]
	if _sk_stick > 0.001:
		var deck := _skate_deck()
		deck.basis = deck.basis * Basis(Vector3.UP, -_sk_turn) # however far the board has gone round, each shoe to its own end
		var on := _shoes_on(_sk)
		# he reaches for where the deck will be, not after an edge that is still turning over
		var level := (_sk_whole.basis * on[2].basis).get_rotation_quaternion()
		deck.basis = Basis(level.slerp(deck.basis.get_rotation_quaternion(), 1.0 if _sk_plain else smoothstep(0.6, 0.97, deck.basis.y.y)))
		for n in 2:
			var foot := 10 if n == 0 else 16
			at[foot] = at[foot].lerp(deck * on[n].origin, _sk_stick)
			turn[foot] = turn[foot].slerp((deck.basis * on[n].basis).get_rotation_quaternion(), _sk_stick)
	for n in 2:
		var foot := 10 if n == 0 else 16
		var spot := _ease_spot(1 + n, Transform3D(Basis(turn[foot]), at[foot]))
		var drawn := _drawn_up()
		at[foot] = _over_deck(drawn * spot.origin, _deck_mid, hero.ankle_height(), 1.0 - _sk_stick)
		turn[foot] = drawn.basis.get_rotation_quaternion() * spot.basis.get_rotation_quaternion()
	var inv := to.affine_inverse()
	var pusher := Humanoid.LEG_R if _side >= 0.0 else Humanoid.LEG_L
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var thigh := 8 if limb == Humanoid.LEG_L else 14
		# the pushing foot stands on our road at our speed: that one stays with _push_foot()
		var w := _sk_w * (1.0 - _push_w * float(_act == "")) if limb == pusher else _sk_w
		var goal := (from * hero._ik_target[limb]).lerp(at[thigh + 2], w)
		var side := 0 if limb == Humanoid.LEG_L else 1
		# a leg filmed all but straight points its knee anywhere: then it keeps pointing where it did
		var bow := at[thigh + 1] - (at[thigh] + at[thigh + 2]) * 0.5
		var knee := bow.normalized().lerp(_sk_knee[side], 0.92 * (1.0 - smoothstep(0.03, 0.12, bow.length()))).normalized()
		if _sk_age <= 0.02:
			_sk_knee_from[side] = _sk_knee[side]
		knee = knee.slerp(_sk_knee_from[side], carry) if carry > 0.001 and _sk_knee_from[side].is_normalized() and knee.dot(_sk_knee_from[side]) > -0.98 else knee
		_sk_knee[side] = knee
		if _flip_on and not _flip_plant: # the knees go round after the board
			var way := -signf(_flip_axis.z + _flip_axis.y * 0.5 + 0.01)
			knee = knee.rotated(Vector3.UP, 0.28 * way * sin(clampf(_flip_p, 0.0, 1.0) * PI))
		hero.set_ik(limb, inv * goal, (inv.basis * (from.basis * hero._ik_pole[limb].normalized()).lerp(knee, w)), 1.0)
		var sole := (from.basis.get_rotation_quaternion() * hero._ik_end[limb]).slerp(turn[thigh + 2], w)
		hero.set_ik_end(limb, inv.basis.get_rotation_quaternion() * sole)
		_foot_goal[limb] = inv * goal
	# our push reaches further than his: the hips sink until both legs get there
	# (he was filmed standing taller than our own poses, so there is more room to sink)
	var give := Vector3(0, -1.7 * float(_hold_now.sink) * (1.0 - 0.42 * _manual), float(_hold_now.along)) * _hold_w * maxf(_grind, _manual) - Vector3(0, _sk_soft + _dip(), 0) + _sk_shift
	for n in 8:
		for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
			var thigh := 8 if limb == Humanoid.LEG_L else 14
			var away := hero._ik_target[limb] - inv * (at[thigh] + give)
			give += to.basis * away.normalized() * maxf(away.length() - hero.leg_length() * lerpf(0.9, 0.85, minf(_sk_soft / 0.2, 1.0)), 0.0)
	# the board comes up against his soles: a few frames of knees, and he opens again towards what is coming
	give.y -= (0.19 * _window(_catch_t, 0.0, 0.05, 0.08, 0.22) - 0.1 * _window(_catch_t, 0.14, 0.27, 0.32, 0.55)) * _air
	# the back leg drives him up as the tail snaps
	give.y += 0.12 * _pop_tip * (1.0 - _dip_size)
	# the ground hits our man harder than it hit him: ankles with the wheels, then the knees, then the hips and back
	# (_touch_down), each as deep as the drop was high
	give.y -= (0.165 + 0.04 * _heavy()) * _land_amp * _window(_land_t, 0.01, _sink_time(), _sink_time() + 0.05, 0.5) * float(_air < 0.5) if _land_t < 0.5 else 0.0
	give += (Vector3(_sway.x * 0.045, minf(_bob, 0.0), 0.0) + Vector3.UP * _n(86.0, 9.0) * 0.008 * clampf(_num("speed", 0.0) / 12.0, 0.0, 1.0)) * _grind
	hero._hips_tgt += inv.basis * give * _sk_w
	for limb: int in [Humanoid.ARM_L, Humanoid.ARM_R]:
		hero._ik_weight[limb] *= 1.0 - _sk_w
	hero.quickness = lerpf(hero.quickness, 8.0, _sk_w)
	hero.damping = lerpf(hero.damping, 1.0, _sk_w)
	return to


func _init() -> void:
	name = "RiderVisual"
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_stance = Node3D.new()
	add_child(_stance)
	board = Board.new()
	_stance.add_child(board)
	_rng.randomize()
	_noise.seed = 2089
	_noise.frequency = 1.0
	_query = PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 14.0
	_query.shape = ball
	_query.collision_mask = 4
	_fallen.resize(17)
	for n in 17:
		for list: Array[Quaternion] in [_raw, _base, _layer, _shown, _offset, _ride_mean]:
			list.append(Quaternion())
	if ResourceLoader.exists("res://player/mocap.gd"):
		var library: GDScript = load("res://player/mocap.gd")
		if library and library.can_instantiate():
			mocap = library


## Colour of the jacket piping and the board's underglow.
func set_glow(color: Color) -> void:
	board.set_glow(color)
	if hero:
		hero.set_glow(color)


func setup(skater_node: Node3D) -> void:
	skater = skater_node
	if hero == null:
		hero = Humanoid.create("hero")
		hero.manual = true
		_stance.add_child(hero)
		_loosen_hem()
		dress(hero)
		_slim_straps()
	if skater.has_signal("ollied"):
		skater.connect("ollied", _on_ollied)
	if skater.has_signal("landed"):
		skater.connect("landed", _on_landed)
	if skater.has_signal("trick_started"):
		skater.connect("trick_started", _on_trick)
	if skater.has_signal("stumbled"):
		skater.connect("stumbled", _on_stumbled)
	if skater.has_signal("teleported"):
		skater.connect("teleported", _on_teleported)
	_game = get_node_or_null("/root/G") if is_inside_tree() else null
	if _game and not _game.is_connected("mission_started", _on_mission_started):
		_game.connect("mission_started", _on_mission_started)
		_game.connect("mission_finished", _on_mission_finished)
	if _game and not _game.is_connected("combo_banked", _on_banked):
		_game.connect("combo_banked", _on_banked)
	for pose_name: String in Poses.LIBRARY:
		_poses[pose_name] = Poses.LIBRARY[pose_name]
		_mirrored[pose_name] = _mirror(Poses.LIBRARY[pose_name])
	_first = true
	reload_captures()


## Look at the capture library again (after assigning `mocap`).
func reload_captures() -> void:
	_clips.clear()
	_captured = false
	if _clip("skate_ride").is_empty():
		return
	_captured = true
	var clip: Object = _clip("skate_ride").clip
	var length: float = clip.length
	_capture_side = -1.0 if _mean_yaw(clip) > 0.0 else 1.0
	# the ride cycle's average is the neutral that micro motion is measured from
	_ride_hips = Vector3.ZERO
	for n in 24:
		_ride_hips += _sample("skate_ride", length * n / 24.0, _layer) / 24.0
		for i in 17:
			_ride_mean[i] = _layer[i] if n == 0 else _ride_mean[i].slerp(_layer[i], 1.0 / (n + 1))


# ---------------------------------------------------------------- captured motion

## Average heading of a take's hips (0 faces -Z, the travel line in skate takes).
func _mean_yaw(clip: Object) -> float:
	var sum := Vector2.ZERO
	for n in 24:
		clip.sample(float(clip.length) * n / 24.0, _raw)
		var fwd := _raw[0] * Vector3.FORWARD
		sum += Vector2(fwd.x, fwd.z).normalized()
	return atan2(-sum.x, -sum.y) if sum.length() > 0.5 else 0.0


## {clip, fix} for an id, or {} when the library lacks it.
func _clip(id: String) -> Dictionary:
	if _clips.has(id):
		return _clips[id]
	var entry: Dictionary = {}
	if mocap and mocap.call("has", id):
		var clip: Variant = mocap.call("clip", id)
		if clip is Object and float(clip.length) > 0.0:
			# skate takes were skated at all sorts of angles: square each one up so the stance
			# yaw stays in this script's hands, while the twist within the take survives
			var fix := Quaternion(Vector3.UP, -_mean_yaw(clip)) if id.begins_with("skate_") else Quaternion()
			entry = {"clip": clip, "fix": fix}
	_clips[id] = entry
	return entry


## Sample into parent-relative rotations; returns the hips offset.
func _sample(id: String, time: float, out: Array[Quaternion]) -> Vector3:
	var entry := _clip(id)
	var clip: Object = entry.clip
	var length: float = clip.length
	var hips: Vector3 = clip.sample(fposmod(time, length) if clip.loop else clampf(time, 0.0, length), _raw)
	var fix: Quaternion = entry.fix
	for i in 17:
		var parent: int = Humanoid.PARENTS[i]
		var q: Quaternion = _raw[FROM_MOCAP[i]]
		out[i] = (fix * q).normalized() if parent < 0 else (_raw[FROM_MOCAP[parent]].inverse() * q).normalized()
	return fix * hips


## Cross-fade a clip into the base pose. Missing clips are skipped.
func _mix(id: String, time: float, weight: float) -> void:
	if weight < 0.01 or _clip(id).is_empty():
		return
	var hips := _sample(id, time, _layer)
	for i in 17:
		_base[i] = _base[i].slerp(_layer[i], minf(weight, 1.0))
	_base_hips = _base_hips.lerp(hips, minf(weight, 1.0))


func _length(id: String) -> float:
	var entry := _clip(id)
	return 1.0 if entry.is_empty() else float(entry.clip.length)


func _event(id: String, names: Array, fallback: float) -> float:
	var entry := _clip(id)
	if not entry.is_empty():
		for key: String in names:
			if (entry.clip.events as Dictionary).has(key):
				return float(entry.clip.events[key])
	return fallback * _length(id)


## Humanoid takes rotations as (flex, yaw out, lift) degrees; this is the exact inverse of that.
func _put(bone: int, q: Quaternion) -> void:
	var e := q.get_euler() * (180.0 / PI)
	if bone >= 5:
		var side := -1.0 if bone < 11 else 1.0
		e = Vector3(e.x, -e.y * side, e.z * side)
	hero.add_rotation(bone, e)


## Which clips the moment calls for. Runs once a frame, before posing.
func _drive_captures(state: int, speed: float, velocity: Vector3, delta: float) -> void:
	var grounded := state == GROUND
	_ride_t += delta * (1.0 + _n(30.0, 0.35) * 0.35)
	var pushing := grounded and _push_p > 0.0 and _push > 0.3
	if pushing and not _was_pushing and speed < 3.5:
		_start_t = 0.0
	_was_pushing = pushing
	_start_t += delta
	var braking := grounded and (speed - _last_speed) / maxf(delta, 0.001) < -4.0 and speed > 0.3
	_last_speed = speed
	_stop = _ease(_stop, 1.0 if braking else 0.0, 7.0, delta)
	_stop_t = _stop_t + delta if braking else (0.0 if _stop < 0.05 else _stop_t)

	var steep := 1.0 - smoothstep(0.75, 0.97, _up.y)
	_duck = _ease(_duck, clampf(maxf(_crouch, steep * 0.6 + _speed_tuck), 0.0, 1.0) if grounded or state == MANUAL else 0.0, 9.0, delta)

	# the jump take is laid over load, pop, flight and touchdown
	var off := _event("skate_jump", ["takeoff", "pop", "jump"], 0.34)
	var land := _event("skate_jump", ["land", "touchdown"], 0.74)
	var apex := _event("skate_jump", ["apex", "peak"], (off + land) * 0.5 / _length("skate_jump"))
	var want := 0.0
	var at := _jump_t
	if state == AIR:
		if _air_clock <= delta * 1.5:
			_takeoff_vy = clampf(velocity.y, 3.0, 12.0)
		want = 1.0
		var k := clampf(velocity.y / _takeoff_vy, -1.0, 1.0)
		at = lerpf(off, apex, 1.0 - k) if k > 0.0 else lerpf(apex, land, -k)
	elif grounded and _land_t < 0.45:
		want = 1.0 - smoothstep(0.25, 0.45, _land_t)
		at = lerpf(land, _length("skate_jump"), _land_t / 0.45)
	elif grounded and _crouch > 0.05:
		want = smoothstep(0.05, 0.5, _crouch) * 0.75
		at = off * clampf(_crouch, 0.0, 1.0)
	_jump = _ease(_jump, want, 14.0, delta)
	_jump_t = at

	if _idle < 0.02:
		_idle_clock = 0.0
	elif _idle_clock == 0.0:
		var pool: PackedStringArray = []
		for id: String in ["idle_a", "idle_b", "idle_c", "idle_d"]:
			if not _clip(id).is_empty():
				pool.append(id)
		if not pool.is_empty():
			_idle_id = pool[_rng.randi() % pool.size()]
	if _idle >= 0.02:
		_idle_clock += delta


## Blend the capture layers into `_base` (parent-relative) for this frame.
func _build_base() -> void:
	# mirroring the whole set keeps the lead foot, the push leg and the look over the shoulder right
	var flip := "_m" if _side != _capture_side else ""
	_base_hips = _sample("skate_ride" + flip, _ride_t, _base)
	var lean := _lean * (1.0 - _air)
	# a mirrored "lean left" is a lean to the right
	_mix("skate_lean_" + ("r" if flip != "" else "l") + flip, _ride_t, smoothstep(0.05, 0.8, -lean))
	_mix("skate_lean_" + ("l" if flip != "" else "r") + flip, _ride_t, smoothstep(0.05, 0.8, lean))
	# the straight-line ride take is a third of a second long: drift through the real leans and a
	# little of the duck so no two stretches of road look alike
	_mix("skate_lean_l" + flip, _ride_t * 0.7, maxf(_n(31.0, 0.23), 0.0) * 0.55)
	_mix("skate_lean_r" + flip, _ride_t * 0.6 + 0.4, maxf(_n(32.0, 0.19), 0.0) * 0.55)
	_mix("skate_duck" + flip, 0.2 + _n(33.0, 0.3) * 0.15, maxf(_n(34.0, 0.27), 0.0) * 0.4)
	_mix("skate_duck" + flip, _ride_t, _duck * 0.9)
	# line the take's foot plant up with the moment the IK foot touches down
	_mix("skate_push" + flip, _event("skate_push", ["plant_l", "plant_r", "plant"], 0.2) + (_push_p - PLANT_AT) * _length("skate_push"), _push)
	_mix("skate_start" + flip, _start_t, _window(_start_t, 0.0, 0.15, 0.8, 1.2) * _push)
	_mix("skate_stop" + flip, _stop_t, _stop)
	_mix("skate_jump" + flip, _jump_t, _jump)
	_mix(_idle_id, _idle_clock, _idle)


## Put the captured base on the (cleared) hero, easing across sudden changes of source.
func _apply_base(delta: float, changed: bool) -> void:
	_build_base()
	if changed:
		_iner_t = 0.0
		for i in 17:
			_offset[i] = (_shown[i] * _base[i].inverse()).normalized()
	_iner_t += delta
	var carry := 1.0 - smoothstep(0.0, 0.28, _iner_t)
	for i in 17:
		var q := _base[i]
		if i == 3 or i == 4:
			# aiming the head is the gaze code's job: keep only what the take's head does around it
			q = q.slerp((q * _ride_mean[i].inverse()).normalized(), 1.0 - _idle)
		if carry > 0.001:
			q = (Quaternion().slerp(_offset[i], carry) * q).normalized()
		_shown[i] = q
		_put(i, q)


## Trick poses replace the base; the captured breathing and wobble ride on top of them.
func _apply_micro(weight: float) -> void:
	if weight < 0.01:
		return
	var id := "skate_ride"
	_sample(id, _ride_t, _layer)
	for i in 17:
		if i < 8 or (i >= 11 and i < 14):
			var micro := (_layer[i] * _ride_mean[i].inverse()).normalized()
			_put(i, Quaternion().slerp(micro, minf(weight * 1.3, 1.3)))


## What this frame has asked of a bone so far (base only; used to steer overlays toward a capture).
func hero_target(bone: int) -> Quaternion:
	return _shown[bone]


## Distance between where a foot should be and where IK put it (metres).
func foot_error(side: String) -> float:
	var i := 0 if side == "L" else 1
	return hero.bone_position("foot." + side).distance_to(_foot_goal[i])


static func _mirror(pose: Dictionary) -> Dictionary:
	var out := {}
	for key: String in pose:
		var v: Vector3 = pose[key]
		if key.ends_with(".L"):
			out[key.trim_suffix(".L") + ".R"] = v
		elif key.ends_with(".R"):
			out[key.trim_suffix(".R") + ".L"] = v
		elif key == "_hips":
			out[key] = Vector3(-v.x, v.y, v.z)
		else:
			out[key] = Vector3(v.x, -v.y, -v.z)
	return out


func _on_ollied(_power: float = 1.0) -> void:
	_pop_t = 0.0
	_dip_size = 1.0 - sqrt(clampf(_crouch, 0.0, 1.0))


## A visible squash on touchdown that recovers in about 0.35 s; untidy landings wobble afterwards.
func _on_landed(impact: float) -> void:
	_impact = impact
	_land_t = 0.0
	# a hop is a flick of the knees; a big drop, or coming in fast, puts him right down and keeps him longer
	var fast := clampf((_num("speed", 0.0) - 6.0) / 8.0, 0.0, 1.0)
	_land_amp = clampf(0.22 + impact / 13.0 + 0.16 * fast, 0.3, 1.0)
	_bob_vel -= 0.3 + minf(impact, 15.0) * 0.08
	if _air_dirty or skater.get("sketchy") == true:
		_wobble_t = 0.0
	_air_dirty = false
	_acid = false
	if _is_wet(skater.global_position):
		splash.emit(skater.global_position, impact)


func _on_stumbled(reason: String) -> void:
	_stumble_t = 0.0
	_stumble_kind = "flip" if reason == "flip" else "yaw"
	_wobble_t = 9.0 # this replaces the ordinary untidy landing


func _is_wet(at: Vector3) -> bool:
	var city: Variant = _game.get("city") if _game else null
	if city is Object and is_instance_valid(city) and (city as Object).has_method("is_water"):
		return (city as Object).call("is_water", at)
	# the shallow strip down the middle of The Cut
	return at.y < -4.6 and absf(at.x + 125.0) < 3.0


func _on_trick(trick_name: String) -> void:
	var t := trick_name.to_lower()
	if t.contains("acid"):
		_acid = true
	if t == "revert":
		_revert_t = 0.0
	if t.contains("nose manual"):
		_nose_trick = true
	elif t == "manual":
		_nose_trick = false


func _on_banked(total: int, _line: String) -> void:
	if total >= 3000:
		_cheer_pending = 4.0


func _process(delta: float) -> void:
	step(delta)


func _num(key: String, fallback: float) -> float:
	var v: Variant = skater.get(key)
	return fallback if v == null else float(v)


func _vec(key: String, fallback: Vector3) -> Vector3:
	var v: Variant = skater.get(key)
	return fallback if v == null else v


func _str(key: String) -> String:
	var v: Variant = skater.get(key)
	return "" if v == null else String(v).to_lower()


static func _ease(value: float, to: float, rate: float, delta: float) -> float:
	return lerpf(value, to, 1.0 - exp(-rate * delta))


static func _window(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))


func step(delta: float) -> void:
	if skater == null or not is_instance_valid(skater) or hero == null or hero.skeleton == null or delta <= 0.0:
		return
	_time += delta
	_turned_t += delta
	var state := int(_num("state", GROUND))
	var speed := _num("speed", 0.0)
	var velocity := _vec("velocity", Vector3.ZERO)
	var was_state := _prev_state
	_read_weights(state, velocity, delta)
	var was_basis := global_transform.basis
	var was_pos := _last_pos
	var fresh := _first
	_align(state, velocity, delta)
	if not fresh and was_pos.distance_squared_to(_last_pos) < 4.0:
		var to_z := was_basis.inverse() * global_transform.basis.z
		var by := atan2(to_z.x, to_z.z)
		var swapped: bool = absf(by) > 2.0 and (skater.get("switch_stance") == true) == (_side > 0.0)
		if swapped or was_state == AIR and state != AIR and absf(by) > 0.2:
			_turn_node(by, swapped)
			_joints_from = hero.transform
			_joints_kept = true
	var s := 1.0 if _side >= 0.0 else -1.0
	if presenting:
		_present(delta)
		return

	# --- hips height spring: knees soak up the ground and overshoot on landings
	var dv := clampf(velocity.y - _vy, -9.0, 9.0)
	_vy = velocity.y
	_bob_vel -= dv * (0.14 if skater.has_signal("landed") else 0.42)
	_land_t += delta
	var h := minf(delta, 0.05) / 3.0
	for n in 3:
		_bob_vel += (-170.0 * _bob - 8.0 * _bob_vel) * h
		_bob = clampf(_bob + _bob_vel * h, -0.42, 0.14)
	_events(state, speed, velocity, delta)
	if _captured:
		_drive_captures(state, speed, velocity, delta)

	# --- board
	var flip_kind := _str("flip_kind")
	var flip_t := _num("flip_t", 0.0)
	# on a double, flip_t wraps once per turn; _flip_p (when there is one) runs 0..1 over the whole trick
	var whole := _num("_flip_p", flip_t)
	if flip_kind != "" and state == AIR:
		var p := minf(whole, 1.0) * FLIP_STRETCH
		if not _flip_on or p < _flip_p - 0.35:
			_flip_angle = wrapf(_flip_angle, -0.5, 0.5) if _flip_on else 0.0
			_flip_slip = 0.0
			_flip_rate = 1.6
		elif p > _flip_p:
			_flip_rate = clampf((p - _flip_p) / delta, 1.0, 3.0)
		_flip_on = true
		_flip_p = p
		var shape: Dictionary = FLIP_SHAPES.get(flip_kind, FLIP_SHAPES.kickflip)
		if not _was_flipping or p < 0.12: # a new flip starts as itself
			_flip_mix = 1.0
		elif shape != _flip_goal:
			_flip_before = _flip_shape # one flip has become another: his arms go over to it, they do not jump
			_flip_mix = 0.0
		_flip_goal = shape
		_flip_mix = move_toward(_flip_mix, 1.0, delta / 0.15)
		_flip_shape = shape if _flip_mix >= 1.0 else _between(_flip_before, shape, smoothstep(0.0, 1.0, _flip_mix))
		_flip_plant = SKATE_PLANTS.has(flip_kind)
		var axis := _vec("flip_axis", Vector3.BACK)
		_flip_axis = axis.normalized() if axis.length_squared() > 0.01 else Vector3.BACK
	elif _flip_on:
		# the trick is scored, the deck is still coming up to the shoes
		_flip_p += delta * (_flip_rate if state == AIR else 9.0)
		_flip_on = _flip_p < 1.0 and state != BAIL
	var flipping := _flip_on
	var free := 0.0
	var turns := 0.0
	if flipping:
		free = _window(_flip_p, 0.04, 0.2, 0.74, 0.92) if not _flip_plant else 0.0 # a foot stays on that board
		# the deck hangs a beat while the foot drags, whips round, and slows into the shoes
		var k := clampf((_flip_p - 0.07) / 0.8, 0.0, 1.0)
		turns = lerpf(k, smoothstep(0.0, 1.0, k), 0.6) * maxf(_num("_flip_turns", 1.0), 1.0)
		if turns + _flip_slip < _flip_angle - 0.02 or turns + _flip_slip > _flip_angle + 0.25 + delta * 6.0:
			_flip_slip = _flip_angle - turns
		_flip_slip *= exp(-9.0 * delta)
		turns += _flip_slip
		_flip_angle = turns
		_catch_t = 0.0 if _flip_p < 0.86 else _catch_t + delta
	else:
		_flip_angle = 0.0
		_flip_slip = 0.0
		_spin_kind = ""
		_catch_t += delta
	_pop_t += delta
	var pop := _window(_pop_t, 0.0, 0.08, 0.09, 0.36) if _pop_t < 0.4 else 0.0

	_grab_time = _grab_time + delta if _grab > 0.05 else 0.0
	# the rail line is the top of the tube: trucks sit on it, and a slide rests on the deck itself
	var on := _str("grind_kind")
	var on_deck := on.contains("slide") or on == "payday" or on == "rock" or on == "disaster" or on.contains("natas")
	var sit := _grind * (SIT_DECK if on_deck else SIT_TRUCK)
	var lift := -sit + _air * (0.03 + sin(_air_clock * 7.5) * 0.045) + _tuck * 0.17 - _reach * 0.04
	var pitch := pop * deg_to_rad(36.0) + _manual * _manual_dir * deg_to_rad(21.0) + _grind * _grind_pitch
	var style: Dictionary = STYLES[_style]
	var tweak: Vector3 = (style.board as Vector3) * (_air * (1.0 - _grab) * (0.0 if flipping else 1.0) * (1.0 - clampf(absf(_spin_rate) / 300.0, 0.0, 1.0)))
	tweak *= smoothstep(-0.8, -0.4, velocity.y / _takeoff_vy) if state == AIR else 0.0 # straight again to land on
	tweak *= 1.0 - smoothstep(0.0, 0.8, _num("reach_t", 0.0))
	_tweak_now = tweak if state == AIR or state == BAIL else _tweak_now * exp(-22.0 * delta) # what is left of it goes on the way down, not in one frame
	tweak = _tweak_now
	pitch += deg_to_rad(tweak.x)
	# chatter from the road
	var buzz := clampf(speed / 14.0, 0.0, 1.0) * (1.0 - _air) * (1.0 - _grind * 0.5)
	pitch += _n(11.0, 9.0) * 0.022 * buzz
	# about the truck that is down; in the air about its middle, or a turned board would hop sideways as the tilt changes
	var truck := Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z * clampf(pitch / 0.06, -1.0, 1.0) * (1.0 - _air))
	var pivot := truck.lerp(Vector3(0, 0.02, TAIL_PIVOT.z), smoothstep(0.0, 0.3, pop))
	if on == "smith" or on == "feeble":
		# only the back truck is on the rail: the nose hangs off the side of it
		pivot = pivot.lerp(Vector3(0, Board.WHEEL_RADIUS, Board.TRUCK_Z), _grind)
	# the wheels stay planted while the rig banks over them; only the deck tilts on its trucks
	var bank := _bank_angle()
	var wobble_yaw := sin(_time * 19.0) * 0.14 * _window(_wobble_t, 0.0, 0.08, 0.4, 0.75)
	_stumble_t += delta
	# popping or grinding out of a stumble ends it: this once went on throwing his foot off in mid air
	_stumble_w = move_toward(_stumble_w, 1.0 if state == GROUND or state == MANUAL else 0.0, delta * 12.0)
	_track_skid(state, speed, velocity, delta)
	var off := _stumbling()
	if off > 0.0:
		if _stumble_kind == "yaw":
			# the board fishtails under him
			wobble_yaw += sin(_stumble_t * 15.0) * 0.3 * off
		else:
			# it lands on the tail and slaps down
			pitch += absf(sin(_stumble_t * 11.0)) * 0.34 * off
	# a blow comes up from the board: the nose lifts as he winds up on the back foot, and is stamped down under the hit
	if state == GROUND and _bash_t < BASH_TIME:
		pitch += 0.34 * _coil() - 0.13 * _drive()
	# a spin starts at the head and gets to the board last
	var trail := clampf(_spin_rate / 420.0, -1.0, 1.0) * 0.5 * _air * (1.0 - 0.7 * _grab)
	var tilt := Basis(Vector3.UP, deg_to_rad(tweak.y) * s + wobble_yaw + trail) * Basis(Vector3.RIGHT, pitch) \
		* Basis(Vector3.BACK, bank * 0.85 + deg_to_rad(tweak.z) * s)
	var deck_roll := (-_lean * 0.26 + _n(12.0, 7.0) * 0.02 * buzz) * (1.0 - _air) * (1.0 - _wall)
	if state == GROUND and _land_t < 0.6: # it rocks on its trucks under the weight, and settles
		deck_roll += 0.17 * _land_amp * sin(_land_t * 27.0) * exp(-7.0 * _land_t)
	var center := Vector3(0, Board.DECK_Y, 0)
	var origin := pivot + tilt * (center - pivot)+ Vector3.UP * lift
	var board_tf := Transform3D(tilt, origin) # deck centre in stance space
	if _hung.length() > 0.01:
		# sliding sideways he hangs on the back edge of it: the deck goes over with him, and the shoes with the deck
		var axis := Vector3.UP.cross(-_hung)
		if axis.length_squared() > 0.0001:
			var tip := Basis(axis.normalized(), DECK_LEAN * _hung.length())
			var edge := -_hung.normalized() * minf(_hung.length() * 4.0, 1.0) * Board.HALF_WIDTH * 0.8
			board_tf = Transform3D(tip, edge - tip * edge) * board_tf
	if _grind > 0.01 and _lip < 0.5:
		board_tf = _rock_deck(0.0) * board_tf
	_find_lens()
	if _grab > 0.005:
		board_tf = _grab_board(board_tf, delta)
	var spin := Basis.IDENTITY
	var flown := board_tf
	if flipping:
		spin = _flip_turn(flip_kind, turns, s)
		# The chase camera looks along the board, where a kickflip is only a turning end. Swing it
		# across the view and lift the nose so the whole length of grip, then art, comes round.
		var show_off := free * _air * (1.0 - absf(_flip_axis.y))
		flown.basis = Basis(Vector3.UP, -0.62 * s * show_off) * flown.basis * Basis(Vector3.RIGHT, 0.42 * show_off)
		flown.origin.y -= 0.23 * free * _air
	_sk_stick = 0.0
	_sk_plain = false
	_sk_reach = 0.0
	_sk_own = 0.0
	_drive_skate(state, velocity, delta)
	_pull_flip()
	_find_tuck(state, velocity, delta)
	if _sk_w > 0.001:
		var held := _skate_board()
		held.origin += _flip_pull
		held = _drawn_up() * held
		_deck_mid = held.origin
		board_tf = board_tf.interpolate_with(held, _sk_w)
		flown = flown.interpolate_with(held, _sk_w)
		spin = spin.slerp(Basis.IDENTITY, _sk_w)
	# leaving the ground off one foot, and the hand that brings the board along
	var planted := 0.0
	if state == GROUND:
		planted = smoothstep(0.0, 1.0, _num("plant_t", 0.0))
	elif state == AIR and _flip_on and _flip_plant:
		planted = 1.0 - smoothstep(0.35, 0.86, _flip_p)
	_plant_w = move_toward(_plant_w, planted, delta * 13.0)
	var carried := _sk_reach
	if _sk_w < 0.5:
		carried = smoothstep(0.35, 0.9, _crouch) if state == GROUND and _planting() == "boneless" else 1.0 - smoothstep(0.55, 0.75, _flip_p) if state == AIR and _flip_on and flip_kind == "boneless" else 0.0
	_armed_w = move_toward(_armed_w, float(state == GROUND and _planting() != ""), delta * 8.0)
	_hand_w = move_toward(_hand_w, carried, delta * 14.0)
	board.flare(maxf(free * _air, 0.2 * _grab))
	var shown := Transform3D(flown.basis * spin, flown.origin) * Transform3D(Basis.IDENTITY, -center)

	_update_bail(state, velocity, delta)
	if _bail > 0.001:
		shown = shown.interpolate_with(_board_fly, _bail)
	if _wall > 0.01:
		var off_wall := Vector3.UP * WALL_STAND * _wall
		shown.origin += off_wall
		board_tf.origin += off_wall
	var step_out := _window(_land_t, 0.03, 0.14, 0.24, 0.55) * _weight_of(10.6, 11.6) if state == GROUND and _bail < 0.01 else 0.0
	if step_out > 0.001: # a heavy one: the board kicks out sideways from under him and he drags it back
		var kick := Transform3D(Basis(Vector3.UP, -0.55 * s * step_out), Vector3(0.17 * s * step_out, 0.0, 0.0))
		shown = kick * shown
		board_tf = kick * board_tf
	_revert_t += delta
	board.transform = _revert_turn(s) * shown if _revert_t < REVERT_TIME else shown
	board.set_deck_roll(deck_roll)
	# feet ride the tilted deck, so the ankles roll with every carve
	board_tf.basis = board_tf.basis * Basis(Vector3.BACK, deck_roll)
	board.roll(speed if state != BAIL else 0.0, delta)

	_follow_through(velocity, delta)
	_pose_hero(delta, state, s, board_tf, free, pop, _flip_p if flipping else 0.0)


var _plant_from := 0.0 ## clip seconds he was at when the foot left the board
var _plant_w := 0.0 ## the front foot is off the board: 1 on the ground
var _armed_w := 0.0 ## crouched for one of these
var _hand_w := 0.0 ## the back hand has the edge of the deck
var _flip_plant := false ## this one leaves the ground off a foot
var _spin_kind := ""
var _spin_off := Quaternion.IDENTITY ## a trick that became another one half way: what the board was turned more by then
var _spin_was := Quaternion.IDENTITY
var _spin_from := 0.0


## Turns of the board as seen from the rider. The skater may make a bigspin of a shove-it on the way: then the board goes
## on from where it is and is where it belongs by the catch.
func _flip_turn(kind: String, turns: float, s: float) -> Basis:
	var q := Quaternion(_flip_axis, turns * TAU * _num("flip_board", 1.0))
	if kind == "bigflip":
		q = Quaternion(Vector3.UP, -turns * PI * s) * q
	elif kind == "hardflip":
		# a kickflip in a frontside shove-it: stood on its tail it goes through his shins
		q = Quaternion(Vector3.UP, turns * PI * s) * Quaternion(Vector3.BACK, turns * TAU * signf(_flip_axis.z))
	if kind != "" and kind != _spin_kind:
		var going := _flip_p > 0.05 and _spin_kind != ""
		_spin_off = _spin_was * q.inverse() if going else Quaternion.IDENTITY
		_spin_from = _flip_p
		_spin_kind = kind
	q = Quaternion.IDENTITY.slerp(_spin_off, 1.0 - clampf((_flip_p - _spin_from) / maxf(0.88 - _spin_from, 0.01), 0.0, 1.0)) * q
	_spin_was = q
	return Basis(q)


## Layered noise, roughly -1..1.
func _n(channel: float, rate: float) -> float:
	return clampf(_noise.get_noise_2d(_time * rate, channel * 17.3) * 1.9, -1.0, 1.0)


func _bank_angle() -> float:
	return _lean * (0.3 + 0.16 * _fast + 0.08 * clampf(-_lean * _side, 0.0, 1.0)) * (1.0 - _air)


## Things that happen once: take-offs, bumps, gestures, glances, what the eyes settle on.
func _events(state: int, speed: float, velocity: Vector3, delta: float) -> void:
	var grounded := state == GROUND or state == MANUAL
	var pos := skater.global_position
	var flipping := _str("flip_kind") != "" and state == AIR
	if state == AIR:
		if _air_clock == 0.0:
			# a fresh way of flying every time
			_style = (_style + _rng.randi_range(1, STYLES.size() - 1)) % STYLES.size()
			_line = (_line + _rng.randi_range(1, ARM_LINES.size() - 1)) % ARM_LINES.size()
			_jitter = Vector3(_rng.randf_range(-16.0, 16.0), _rng.randf_range(-16.0, 16.0), _rng.randf_range(-0.05, 0.06))
			_takeoff_y = pos.y
		_air_clock += delta
		var nose := -skater.global_basis.z
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		var off := 0.0
		if flat.length() > 2.0:
			off = rad_to_deg(flat.angle_to(Vector3(nose.x, 0.0, nose.z)))
			off = minf(off, 180.0 - off)
		_air_dirty = _str("grab_kind") != "" or flipping or off > 32.0
		if flipping and not _was_flipping:
			_late = _air_clock > 0.4
	else:
		_air_clock = 0.0
		_late = false
	_was_flipping = flipping

	# seams and kerbs: the knees take a knock
	if grounded and speed > 2.0:
		_seam_left -= speed * delta
		if _seam_left <= 0.0:
			_seam_left = _rng.randf_range(2.5, 6.5)
			_jolt = 1.0
			_bob_vel -= 0.22 * clampf(speed / 10.0, 0.3, 1.2)
	_jolt = maxf(0.0, _jolt - delta * 7.0)
	_wobble_t += delta

	_cheer_pending = maxf(0.0, _cheer_pending - delta)
	var cruising := state == GROUND and speed > 2.5 and _num("crouch", 0.0) < 0.15 and _num("attacking_t", 0.0) == 0.0 and _push < 0.3
	if _gesture != "":
		_gesture_t += delta
		if _gesture_t > 1.35 or state == BAIL or state == AIR:
			_gesture = ""
	elif _cheer_pending > 0.0 and cruising:
		var pick := GESTURES[_rng.randi() % GESTURES.size()]
		play_gesture(pick)
		_cheer_pending = 0.0

	var heat: float = _game.get("heat") if _game else 0.0
	_lookback_t = maxf(0.0, _lookback_t - delta)
	if heat >= 1.0 and cruising and _gesture == "":
		_lookback_wait -= delta
		if _lookback_wait <= 0.0:
			_lookback_t = 1.3
			_lookback_wait = _rng.randf_range(3.5, 6.0)

	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 0.25
		_find_interest(state, speed, velocity)
	_aim_w = _ease(_aim_w, 1.0 if _aim_on else 0.0, 6.0, delta)


## Start one of the celebration gestures: fist, brush or point.
func play_gesture(gesture: String) -> void:
	_gesture = gesture
	_gesture_t = 0.0


## The nearest character ahead, else the rail he is closing on.
func _find_interest(state: int, speed: float, velocity: Vector3) -> void:
	_aim_on = false
	if not is_inside_tree() or state == BAIL or speed < 2.0:
		return
	var pos := skater.global_position
	var ahead := velocity.normalized()
	# the skater already knows the next rail or enemy; anything but its "straight ahead" default counts
	var target := _vec("look_target", Vector3.ZERO)
	var to_target := target - pos
	if target != Vector3.ZERO and to_target.length() > 1.0 and to_target.normalized().dot(ahead) > 0.2 \
			and (state == GRIND or Vector2(to_target.x, to_target.z).normalized().dot(Vector2(ahead.x, ahead.z).normalized()) < 0.999):
		_aim = target
		_aim_on = true
		return
	_query.transform = Transform3D(Basis.IDENTITY, pos)
	var best := 1e9
	for hit: Dictionary in get_world_3d().direct_space_state.intersect_shape(_query, 8):
		var body := hit.collider as Node3D
		if body == null:
			continue
		var to := body.global_position - pos
		var d := to.length()
		if d < best and d > 1.0 and to.dot(ahead) > 0.2 * d:
			best = d
			_aim = body.global_position + Vector3.UP * 1.4
			_aim_on = true
	if _aim_on or state == GRIND:
		return
	var city: Variant = _game.get("city") if _game else null
	if city is Object and is_instance_valid(city) and (city as Object).has_method("find_rail"):
		var found: Dictionary = (city as Object).call("find_rail", pos + velocity * 0.6, velocity, 4.0)
		if not found.is_empty():
			_aim = found.point
			_aim_on = (_aim - pos).dot(ahead) > 1.0


func _read_weights(state: int, velocity: Vector3, delta: float) -> void:
	_raw_lean = clampf(_num("lean", 0.0), -1.0, 1.0)
	_lean = _ease(_lean, _raw_lean, 6.0, delta)
	_balance = _ease(_balance, clampf(_num("balance", 0.0), -1.0, 1.0), 10.0, delta)
	_crouch = _ease(_crouch, clampf(_num("crouch", 0.0), 0.0, 1.0), 14.0, delta)
	_side = move_toward(_side, -1.0 if skater.get("switch_stance") == true else 1.0, delta * 7.0)
	var grab_kind := _str("grab_kind")
	var push_p := _num("push_phase", 0.0)
	var pushing := state == GROUND and push_p > 0.001 and push_p < 0.999
	_since_push = 0.0 if pushing else _since_push + delta
	_track_push(pushing, push_p, delta)
	_air = _ease(_air, 1.0 if state == AIR else 0.0, 9.0, delta)
	_grab = _ease(_grab, 1.0 if grab_kind != "" and state == AIR else 0.0, 12.0, delta)
	_grind = _ease(_grind, 1.0 if state == GRIND else 0.0, 14.0, delta)
	_manual = _ease(_manual, 1.0 if state == MANUAL else 0.0, 11.0, delta)
	_wall = _ease(_wall, 1.0 if state == WALLRIDE else 0.0, 10.0, delta)
	_skitch = _ease(_skitch, 1.0 if state == SKITCH else 0.0, 8.0, delta)
	_push = _ease(_push, 1.0 if pushing else 0.0, 12.0, delta)

	_pick_grab(grab_kind, delta)
	var speed := _num("speed", 0.0)
	var grounded := state == GROUND or state == MANUAL
	_flow = _ease(_flow, _num("flow", 0.0), 3.0, delta)
	_fast = _ease(_fast, smoothstep(5.5, 14.0, speed), 3.0, delta)
	_tuck = _ease(_tuck, _air * (1.0 - smoothstep(2.5, 8.5, absf(velocity.y))), 10.0, delta)
	_reach = _ease(_reach, smoothstep(3.0, 9.0, -velocity.y) if state == AIR and grab_kind == "" else 0.0, 10.0, delta)
	_still = _still + delta if grounded and speed < 0.4 and _num("crouch", 0.0) < 0.1 and not pushing and _shaken() < 0.5 else 0.0
	_idle = _ease(_idle, smoothstep(0.5, 1.4, _still), 9.0 if _still == 0.0 else 4.0, delta)
	_flip_arms = _ease(_flip_arms, 1.0 if _flip_on and state == AIR else 0.0, 14.0, delta)

	var held := _str("grind_kind")
	var stalled := held.contains("lip") or held.contains("stall") or held.contains("natas") or held == "rock" or held == "disaster"
	_lip = _ease(_lip, 1.0 if state == GRIND and stalled else 0.0, 10.0, delta)
	var quiet := 1.0 - smoothstep(0.2, 0.5, absf(_raw_lean))
	_speed_tuck = _ease(_speed_tuck, smoothstep(11.6, 12.8, speed) * quiet if state == GROUND and not pushing and _num("crouch", 0.0) < 0.3 else 0.0, 5.0, delta)
	var pitch := 0.0
	if state == GRIND:
		var kind := _str("grind_kind")
		if kind.contains("nose_stall") or kind.contains("nose stall"):
			pitch = -0.5
		elif kind.contains("tail_stall"):
			pitch = 0.5
		elif kind == "rock":
			pitch = -0.12
		elif kind.contains("nose"):
			pitch = -0.31
		elif kind == "5-0":
			pitch = 0.31
		elif kind == "smith":
			pitch = -0.24
		elif kind == "feeble":
			pitch = -0.13
		for key: String in BALANCE_SHAPES:
			if kind.contains(key):
				_shape = BALANCE_SHAPES[key]
		if kind.contains("slide") and kind != "payday":
			_shape = BALANCE_SHAPES.boardslide
	# on both trucks the board lies along the coping, though the skater's own heading points over it
	var along := PI * 0.5 if state == GRIND and _str("grind_kind") == "axle_stall" else 0.0
	_stall_turn = _ease(_stall_turn, along, 11.0, delta)
	_stance.rotation.y = _stall_turn * _side if _stall_turn > 0.001 else 0.0
	_grind_pitch = _ease(_grind_pitch, pitch, 12.0, delta)
	if state == MANUAL:
		var nose: bool = (_str("manual_kind") + _str("grind_kind")).contains("nose") or skater.get("nose_manual") == true or _nose_trick
		_manual_dir = -1.0 if nose else 1.0
		_shape = BALANCE_SHAPES["nose manual" if nose else "manual"]

	if state == AIR and _prev_state != AIR and velocity.y > 1.5 and _pop_t > 0.4 and not skater.has_signal("ollied"):
		_pop_t = 0.0
	_prev_state = state

	var spin := _num("spin_deg", 0.0)
	var rate := (spin - _prev_spin) / delta if state == AIR else 0.0
	_prev_spin = spin
	_spin_rate = _ease(_spin_rate, clampf(rate, -720.0, 720.0), 9.0, delta)


## Vector3.slerp complains about its own axis when the two are nearly parallel, so rotate by hand.
static func _turn_toward(from: Vector3, to: Vector3, weight: float) -> Vector3:
	var a := from.normalized()
	var b := to.normalized()
	var axis := a.cross(b)
	if axis.length_squared() < 0.000001:
		if a.dot(b) > 0.0:
			return b
		axis = a.cross(Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP)
	return a.rotated(axis.normalized(), a.angle_to(b) * weight).normalized()


## Rides the last of the way onto a rail as it is done: across to it first, still clear of it, then down. The skater himself
## goes straight at it, which showed as a board sliding sideways into place under a spray of sparks.
func _onto_rail(state: int, pos: Vector3, velocity: Vector3, delta: float) -> Vector3:
	if state != GRIND:
		_rail_in_t = -1.0
		on_rail = false
		_air_vy = velocity.y if state == AIR else 0.0
		return pos
	var blend := _num("_rail_blend", 0.0)
	var rail_at := pos - _vec("_rail_offset", Vector3.ZERO) * smoothstep(0.0, 1.0, blend / maxf(_num("_rail_blend_time", 0.07), 0.01))
	if _rail_in_t < 0.0:
		_rail_in_t = 0.0
		_rail_in = pos - rail_at if not _first else Vector3.ZERO
		var flat := Vector2(_rail_in.x, _rail_in.z).length()
		_rail_in_time = clampf(0.05 + 0.16 * _rail_in.length(), 0.03, 0.18)
		_rail_in_hop = 0.03 + 0.16 * minf(flat, 0.8)
	_rail_in_t += delta
	var u := minf(_rail_in_t / _rail_in_time, 1.0)
	if u >= 1.0:
		if not on_rail:
			on_rail = true
			_bob_vel -= clampf(1.9 - 0.32 * _air_vy, 1.9, 4.2) # the trucks bite, and his knees take what he came down with
			trucks_down.emit(rail_at)
		return pos if blend <= 0.0 else rail_at
	var across := 1.0 - smoothstep(0.0, 0.68, u)
	var high := _rail_in.y * (1.0 - smoothstep(0.0, 1.0, u) if _rail_in.y > 0.0 else 1.0 - smoothstep(0.0, 0.5, u))
	return rail_at + Vector3(_rail_in.x * across, high + _rail_in_hop * sin(PI * pow(u, 0.8)), _rail_in.z * across)


func _align(state: int, velocity: Vector3, delta: float) -> void:
	var tf := skater.global_transform
	if skater.is_inside_tree() and skater.is_physics_interpolated_and_enabled():
		tf = skater.get_global_transform_interpolated()
	var pos := tf.origin - tf.basis.y * _num("step_lag", 0.0) # rolled up a ledge: shown where he still seems to be
	pos = _onto_rail(state, pos, velocity, delta)
	var snap := _first or pos.distance_squared_to(_last_pos) > 25.0
	_last_pos = pos
	var up := _vec("up_normal", Vector3.UP).normalized()
	_up = up if snap else _turn_toward(_up, up, 1.0 - exp(-(5.0 if state == AIR else 16.0) * delta))
	# The skater's basis is the body orientation (spins included). Until it has ever turned, use heading.
	if not _basis_live and not tf.basis.get_rotation_quaternion().is_equal_approx(Quaternion()):
		_basis_live = true
	var fwd := -tf.basis.z if _basis_live else _vec("heading", Vector3.FORWARD)
	fwd -= _up * fwd.dot(_up)
	if fwd.length_squared() < 0.01:
		fwd = velocity - _up * velocity.dot(_up)
	if fwd.length_squared() < 0.01:
		fwd = _fwd - _up * _fwd.dot(_up)
	if fwd.length_squared() > 0.000001:
		if not _first and fwd.normalized().dot(_fwd) < -0.5:
			# turned about between two frames: the same carve now leans to his other hand, or the whole rig banks over at once
			_lean = -_lean
			_balance = -_balance
		_fwd = fwd.normalized()
	var basis_now := Basis.looking_at(_fwd, _up)
	# carve: the whole rig banks toward the turn (positive lean = toward +X)
	basis_now = basis_now * Basis(Vector3.BACK, -_bank_angle())
	global_transform = Transform3D(basis_now, pos)
	var local := velocity * Basis.looking_at(_fwd, _up)
	if Vector2(local.x, local.z).length() > 0.8:
		var want := atan2(-local.x, -local.z)
		# riding backwards: look over the leading shoulder instead of flickering between the two
		if absf(want) > 2.6:
			want = 2.6 * _side
		_travel = want if _first else lerp_angle(_travel, want, 1.0 - exp(-9.0 * delta))
	else:
		_travel = lerp_angle(_travel, 0.0, 1.0 - exp(-4.0 * delta))
	_first = false


## Which way he goes down: by what threw him, which way he was moving and how fast. Never the same one twice running
## when there is a choice.
func _pick_fall(velocity: Vector3) -> String:
	if has_meta("force"): # tests and films ask for one
		return get_meta("force")
	var reason := _str("bail_reason")
	var speed := speed_of(velocity)
	var ahead := -global_basis.z
	var blow := _blow_way(velocity)
	var thrown := _air_left(velocity.y, _height()) > 0.42 and Vector2(velocity.x, velocity.z).length() > 4.5
	if thrown and blow != Vector3.ZERO: # a car: up off the road and over
		return "tossed"
	if blow != Vector3.ZERO: # away from the man who hit him, on his back or on his chest
		var nose := hero.global_transform.basis * (hero._delta[0] * hero._canon[0].inverse() * Vector3.FORWARD)
		return "hurled" if Vector2(nose.x, nose.z).normalized().dot(Vector2(blow.x, blow.z)) > 0.25 else "blown"
	var along := velocity.dot(ahead)
	var likely := []
	if along < -1.0 or reason == "wall" and speed < 3.4:
		likely = ["seat"] # moving the way his back is, whatever sent him
	elif thrown:
		likely = ["tossed"]
	elif speed < 3.4:
		likely = ["seat"] if reason == "manual" and _manual_dir > 0.0 else ["knees"]
	elif reason == "manual" and _manual_dir > 0.0:
		likely = ["seat", "hip"]
	elif reason == "balance" or absf(velocity.dot(global_basis.x)) > 0.5 * speed:
		likely = ["hip", "roll"] if speed > 5.0 else ["hip", "dive"]
	elif reason in ["hit", "car", "sweeper"]:
		likely = ["roll", "hip"] # knocked clean over in the direction he was going
	elif speed > 6.5:
		likely = ["roll", "dive"] if reason != "yaw" else ["roll", "dive", "hip"]
	else:
		likely = ["dive", "hip"]
	if likely.size() > 1:
		likely.erase(_fall)
	return String(likely[0])


## Which way a blow sends him, level and one long; nothing if nobody hit him or nobody can tell from where.
func _blow_way(velocity: Vector3) -> Vector3:
	if not _str("bail_reason") in ["hit", "slammed", "car", "sweeper"]:
		return Vector3.ZERO
	var from: Variant = skater.get("hit_from")
	var way := velocity - _was_velocity # the knock itself, whoever gave it
	if from is Vector3 and from != Vector3.ZERO:
		way = skater.global_position - (from as Vector3)
	way.y = 0.0
	return way.normalized() if way.length() > (0.05 if from is Vector3 and from != Vector3.ZERO else 1.2) else Vector3.ZERO


func _begin_fall(velocity: Vector3) -> void:
	_fall = _pick_fall(velocity)
	_fall_side = -_fall_side if _rng.randf() < 0.7 else _fall_side
	_fall_long = maxf(_num("bail_t", 0.88), 0.4)
	_faller.brief = _fall_long < 1.4
	_fall_down = 0.0
	_fall_up = 0.0
	_fall_air = 0.0
	var way := velocity
	way.y = 0.0
	var ahead := -global_basis.z
	if _fall == "seat" and way.dot(ahead) < 0.0:
		way = -way # driven back: he still sits down backwards
	if way.length() < 0.8:
		way = ahead
	if _fall == "blown" or _fall == "hurled":
		var blow := _blow_way(velocity)
		way = blow if blow != Vector3.ZERO else way if _fall == "hurled" else -way
	var frame := hero.global_transform
	if _stood.size() != 17:
		_note_joints(0.0)
	var wearing: Array[Quaternion] = []
	for i in 17:
		var parent: int = Humanoid.PARENTS[i]
		var now := hero._delta[i] * hero._canon[i].inverse()
		wearing.append(Quaternion.IDENTITY if parent < 0 else ((hero._delta[parent] * hero._canon[parent].inverse()).inverse() * now).normalized())
	var hips := (hero._delta[0] * hero._canon[0].inverse()).normalized()
	if _fall == "blown": # round with his back to the way he goes, by the shorter way
		var nose := frame.basis.get_rotation_quaternion() * hips * Vector3.FORWARD
		_fall_side = -1.0 if wrapf(atan2(-nose.x, -nose.z) - atan2(-way.x, -way.z), -PI, PI) > 0.0 else 1.0
	_faller.begin(hero, _fall, _fall_side, atan2(-way.x, -way.z), _stood, _moves, frame.basis.get_rotation_quaternion() * hips, wearing, skater.global_position, velocity)
	_faller.posts = _posts_ahead(velocity)
	var drop := _height() + maxf(velocity.y, 0.0) * maxf(velocity.y, 0.0) / (2.0 * FALLS)
	_faller.runs = drop > 1.5 and Vector2(velocity.x, velocity.z).length() < 4.5 and not _str("bail_reason") in ["hit", "slammed", "car", "sweeper"]
	# the board does what threw him: shot from under him, stopped dead, or kicked aside
	var out := global_basis.x * _fall_side
	_board_loose = board.global_transform
	_board_away = -way.normalized() if _fall == "blown" or _fall == "hurled" else way.normalized().cross(Vector3.UP) * _fall_side if _fall == "tossed" else Vector3.ZERO
	match _fall:
		"tossed": # out to the side, end over end: neither with him nor back into the lens
			var flat := way.normalized()
			_board_vel = Vector3(velocity.x, 0.0, velocity.z) * 0.6 - flat * 1.6 + flat.cross(Vector3.UP) * _rng.randf_range(3.4, 4.4) * _fall_side + Vector3.UP * 2.8
			_board_spin = flat.cross(Vector3.UP) * _rng.randf_range(8.0, 11.0) + Vector3.UP * _rng.randf_range(3.0, 6.0) * _fall_side
		"blown", "hurled": # left behind with the man who hit him, on edge and spinning
			var flat := way.normalized()
			_board_vel = velocity * 0.35 - flat * 3.4 + flat.cross(Vector3.UP) * _rng.randf_range(1.8, 2.6) * _fall_side + Vector3.UP * 2.8
			_board_spin = flat.cross(Vector3.UP) * _rng.randf_range(8.0, 11.0) + Vector3.UP * _rng.randf_range(3.0, 6.0) * _fall_side
		"seat":
			_board_vel = velocity * 0.7 + ahead * 3.4 + out * 0.5 + Vector3.UP * 1.2
			_board_spin = global_basis * Vector3(_rng.randf_range(1.0, 3.0), _rng.randf_range(-7.0, 7.0), _rng.randf_range(-3.0, 3.0))
		"hip":
			_board_vel = velocity * 0.8 - out * _rng.randf_range(3.2, 4.2) + Vector3.UP * 1.8
			_board_spin = global_basis * Vector3(0.0, _rng.randf_range(4.0, 8.0) * _fall_side, 9.0 * _fall_side)
		"knees":
			_board_vel = velocity * 0.4 - ahead * 2.8 + out * 1.6 + Vector3.UP * 0.9
			_board_spin = global_basis * Vector3(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-3.0, 3.0), 0.0)
		_:
			_board_vel = velocity * 0.4 + out * _rng.randf_range(2.0, 2.8) + Vector3.UP * 2.4
			_board_spin = global_basis * Vector3(-_rng.randf_range(7.0, 11.0), _rng.randf_range(-4.0, 4.0), _rng.randf_range(-6.0, 6.0))


const FALLS := 21.0 ## Skater.GRAVITY_FALL

## Seconds until the road stops him, falling as Skater does.
static func _air_left(rising: float, high: float) -> float:
	return (rising + sqrt(maxf(rising * rising + 2.0 * FALLS * high, 0.0))) / FALLS if high > 0.05 else 0.0


## Metres of air under the skater.
func _height() -> float:
	if not skater.has_method("_cast"):
		return 0.0
	var at := skater.global_position
	var hit: Dictionary = skater.call("_cast", at + Vector3.UP * 0.4, at + Vector3.DOWN * 8.0)
	return maxf(at.y - (hit.position as Vector3).y, 0.0) if not hit.is_empty() else 8.0


const WALL_AHEAD := 0.4 ## metres beyond his hand or head that he already minds a wall

## Walls he has a limb or his head in: seen from the spot the skater himself stands on, which is never inside one.
func _walls() -> Array[Vector4]:
	var out: Array[Vector4] = []
	if not skater.has_method("_cast") or _fall_up > 0.3:
		return out
	var from := skater.global_position + _up * 0.45
	for i: int in [4, 7, 13, 9, 15, 10, 16]:
		var to := _faller.joints[i]
		to.y = maxf(to.y, from.y - 0.25) # what lies on the road is not in it
		var way := to - from
		if way.length() < 0.2:
			continue
		to += way.normalized() * (Fall.FLESH[i] + WALL_AHEAD)
		var hit: Dictionary = skater.call("_cast", from, to)
		if absf((hit.get("normal", Vector3.UP) as Vector3).y) > 0.5: # nothing there, or a floor
			continue
		var n := Vector3(hit.normal.x, 0.0, hit.normal.z).normalized()
		out.append(Vector4(n.x, 0.0, n.z, ((hit.position as Vector3) - to).dot(n) - WALL_AHEAD * absf(way.normalized().dot(n)))) # below 0: not in it yet
	return out


## The posts he may meet on his way: the city keeps a list of them, since nothing ever bumps into one.
func _posts_ahead(velocity: Vector3) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var city: Variant = _game.get("city") if _game else null
	var all: Variant = city.get("posts") if city is Object and is_instance_valid(city) else null
	if not all is Array:
		all = skater.get("posts")
	if all is Array:
		var here := skater.global_position
		var reach := 2.0 + Vector2(velocity.x, velocity.z).length() * 1.2
		for post: Vector4 in all:
			if absf(post.x - here.x) < reach and absf(post.z - here.z) < reach and absf(post.y - here.y) < 3.0:
				out.append(post)
	return out


var _board_away := Vector3.ZERO ## where the board goes after a blow: back to the man who gave it


## The board and his legs are never in one another: whatever comes too near pushes the board off.
func _clear_board(velocity: Vector3) -> void:
	var room := 0.27 * smoothstep(0.02, 0.18, _bail_t)
	if room < 0.01:
		return
	for again in 4:
		for bone: Array in [[8, 9], [9, 10], [14, 15], [15, 16], [0, 2], [2, 4], [6, 7], [12, 13]]:
			var along := _board_loose.basis.z.normalized() * (Board.HALF_LENGTH - 0.06)
			var two := Geometry3D.get_closest_points_between_segments(_board_loose.origin - along, _board_loose.origin + along, _faller.joints[bone[0]] + _faller.dodge, _faller.joints[bone[1]] + _faller.dodge)
			var off := two[0] - two[1]
			if off.length() >= room:
				continue
			var way := off if off.length() > 0.02 else _board_loose.origin - _faller.joints[0]
			way.y = maxf(way.y, 0.0) * 0.5 # over the road there is only sideways and up
			if way.length() < 0.02:
				way = global_basis.x * _fall_side
			way = (way.normalized() + _board_away * 1.5).normalized()
			_board_loose.origin += way * (room - off.length())
			way.y = 0.0 # pushed aside, not tossed up
			var into := (_board_vel - velocity).dot(way)
			if into < 2.4:
				_board_vel += way * (2.4 - into)


## How high the road is under each part of him: he may lie half over a ledge, or slide off one.
func _floors(delta: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var was := _faller.floors
	if not skater.has_method("_cast"):
		return out
	out.resize(17)
	var top := skater.global_position.y + 0.45
	var found := {}
	for i: int in [0, 2, 4, 6, 7, 9, 10, 12, 13, 15, 16]:
		var at := _faller.joints[i]
		var hit: Dictionary = skater.call("_cast", Vector3(at.x, top, at.z), Vector3(at.x, top - 4.0, at.z))
		found[i] = (hit.position as Vector3).y if not hit.is_empty() else skater.global_position.y - _fall_high
	for i in 17:
		out[i] = found[i] if found.has(i) else found[2] if i in [3, 5, 11] else found[0]
		# where he stands is what carries him: an edge he has slid off may nudge a leg, not hold up the whole man
		var foot := skater.global_position - Vector3.UP * _fall_high
		var off := _faller.joints[i] - foot
		out[i] = minf(out[i], foot.y - (off.x * _up.x + off.z * _up.z) / maxf(_up.y, 0.3) + 0.12)
		if was.size() == 17:
			out[i] = minf(out[i], was[i] + 5.0 * delta) # an edge he is dragged on to lifts him, it does not throw him
	return out


## Where every joint is and how fast it moves, in the world, for a fall to begin from.
func _note_joints(delta: float) -> void:
	var frame := hero.global_transform
	var fresh := _stood.size() != 17
	_stood.resize(17)
	_moves.resize(17)
	for i in 17:
		var now := frame * hero.solved(i)
		if delta > 0.0 and not fresh:
			_moves[i] = _moves[i].lerp((now - _stood[i]) / delta, 0.5).limit_length(20.0)
		_stood[i] = now


func _update_bail(state: int, velocity: Vector3, delta: float) -> void:
	_remount_t += delta
	if state != BAIL:
		if _bail_t > 0.0:
			_remount_t = 0.0
		_bail = maxf(0.0, _ease(_bail, 0.0, 9.0, delta) - delta * 0.2)
		_bail_t = 0.0
		return
	if _bail_t == 0.0:
		_begin_fall(velocity)
	_bail_t += delta
	_bail = 1.0 # the fall begins from where every joint is: nothing to blend
	var left := _num("bail_t", 0.0)
	# down fast, then the slide or the roll for as long as there is, a breath on the ground, and up
	var flown := maxf(_fall_air - 0.3, 0.0) # what the air took is gone from the slide and from getting up, half and half
	var getting := clampf((_fall_long - flown) * 0.4, 0.34, 0.6)
	var falling := maxf(_fall_long - flown - getting, 0.05)
	var rests := falling - (0.0 if falling < 0.55 and _fall != "roll" else falling * (0.22 if _fall == "hip" and _fall_long > 1.4 or _fall == "seat" and _fall_long > 1.4 else 0.4 if _fall == "seat" else 0.36 if _fall == "dive" or _fall == "hurled" or _fall == "blown" else 0.18 if _fall == "roll" and _fall_long > 1.0 else 0.0 if _fall == "roll" else 0.3)) # going over takes the time a slide leaves
	var lands := minf(0.3 if _fall_long > 1.4 else 0.22, falling * Fall.IMPACT) # the way down is nine pictures long, or it is not seen
	var gone := _fall_long - flown - left
	var down := Fall.IMPACT * gone / lands if gone < lands else lerpf(Fall.IMPACT, 1.0, (gone - lands) / maxf(rests - lands, 0.05))
	_fall_high = _height()
	_faller.wait = _air_left(velocity.y, _fall_high)
	if _fall_high > 0.2 and _fall_up <= 0.0:
		_fall_air += delta
		# he only hits when there is something to hit; until then he turns, as fast as gets him round by then
		if _fall_down >= Fall.IMPACT:
			down = _fall_down
		elif _fall == "tossed":
			down = 0.345 * _fall_air / (_fall_air + _faller.wait)
		else:
			down = minf(down * 2.0, 0.12 if _faller.aloft > 0.4 else lerpf(0.34, 0.24, smoothstep(0.1, 0.5, _faller.wait)))
	# a tapped button cuts it short, a long drop uses it up: then he hurries, he does not skip
	_fall_down = move_toward(_fall_down, clampf(down, 0.0, 1.0), delta * (4.0 if _fall_down >= Fall.IMPACT or _faller.wait > 0.2 else 2.0)) # never on the ground from one picture to the next
	if left < getting and _fall_down > 0.8:
		_fall_up = move_toward(_fall_up, clampf(1.0 - left / getting, 0.0, 1.0), delta * 5.0)
	# the board is loose in the world, not tied to him: it flies, bounces and rolls on
	_board_vel.y -= 14.0 * delta
	_board_loose.origin += _board_vel * delta
	var floor_y := skater.global_position.y - _fall_high + 0.02 + Board.HALF_LENGTH * absf(_board_loose.basis.z.y) + Board.HALF_WIDTH * absf(_board_loose.basis.x.y) \
			+ (Board.DECK_Y if _board_loose.basis.y.y < 0.0 else 0.0) # on its back it lies on the grip
	var away := _board_loose.origin - skater.global_position
	away.y = 0.0
	if away.length() > 1.5 and away.dot(_board_vel - velocity) > 0.0:
		_board_vel = Vector3(velocity.x, _board_vel.y, velocity.z) # never out of his reach
	_clear_board(velocity)
	var landed_it := _board_loose.origin.y < floor_y
	if landed_it:
		_board_loose.origin.y = floor_y
	if landed_it and _board_vel.y <= 0.0:
		var grip := exp(-4.0 * delta)
		_board_vel = Vector3(_board_vel.x * grip, -_board_vel.y * 0.4 if _board_vel.y < -0.8 else 0.0, _board_vel.z * grip)
		_board_spin *= exp(-30.0 * delta)
		var nose := _board_loose.basis.z
		var flat := Basis(Vector3.UP, atan2(nose.x, nose.z)) * Basis(Vector3.BACK, 0.0 if _board_loose.basis.y.y > 0.0 else PI)
		_board_loose.basis = Basis(_board_loose.basis.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), 1.0 - exp(-16.0 * delta)))
	elif _board_spin.length_squared() > 0.01:
		_board_loose.basis = (Basis(_board_spin.normalized(), _board_spin.length() * delta) * _board_loose.basis).orthonormalized()
	_board_fly = (_stance.global_transform.affine_inverse() * _board_loose).orthonormalized()
	if _fall_up > 0.0:
		# he drags it back under his feet as he stands up, over its edge and on to its wheels
		var home := smoothstep(0.1, 0.95, _fall_up)
		_board_fly = _board_fly.interpolate_with(Transform3D.IDENTITY, home)
		_board_fly.origin.y += 0.16 * sin(home * PI)


static func _side_of(limb: int) -> String:
	return "upper_arm.L" if limb == Humanoid.ARM_L else "upper_arm.R"


## Add (flex, yaw, lift) degrees to an arm (bone 5 = left, 11 = right), and bend its elbow.
func _arm(left: bool, flex: float, yaw: float, lift: float, bend: float = 0.0) -> void:
	var i := 5 if left else 11
	hero.add_rotation(i, Vector3(flex, yaw, lift))
	if bend != 0.0:
		hero.add_rotation(i + 1, Vector3(bend, 0, 0))


func _pose_hero(delta: float, state: int, s: float, board_tf: Transform3D, free: float, pop: float, flip_t: float) -> void:
	_dt = delta
	var cap := 1.0 if _captured else 0.0
	var velocity_now := _vec("velocity", Vector3.ZERO)
	var balancing_now := maxf(_grind, _manual)
	_find_balance(state, speed_of(velocity_now), delta)
	_find_hold(state, delta)
	_wall_clock = _wall_clock + delta if state == WALLRIDE else (0.0 if _wall < 0.02 else _wall_clock)
	var off := _stumbling()
	var speed_now := _num("speed", 0.0)
	var poses := _mirrored if s < 0.0 else _poses
	var front_left := s > 0.0
	var front_hand := Humanoid.ARM_L if front_left else Humanoid.ARM_R
	var back_hand := Humanoid.ARM_R if front_left else Humanoid.ARM_L
	var front_leg := Humanoid.LEG_L if front_left else Humanoid.LEG_R

	var squash := clampf(-_bob / 0.22, 0.0, 1.0) * (1.0 - _air)
	var rebound := clampf(_bob / 0.1, 0.0, 1.0) * (1.0 - _air)
	var throw := _window(_pop_t, 0.0, 0.1, 0.22, 0.55) if _pop_t < 0.6 else 0.0
	var wind := smoothstep(0.02, 0.3, _crouch) * (1.0 - _air) * (1.0 - 0.6 * cap)
	var grind_kind := _str("grind_kind") if state == GRIND else ""

	# --- where the body stands
	var open := lerpf(BODY_YAW, 62.0, _crouch)
	if _captured:
		open = lerpf(open, 14.0, _push) # pushing squares the hips to travel
	open = lerpf(open, 30.0, _push)
	open = lerpf(open, 46.0, _skitch)
	open = lerpf(open, 46.0, _idle)
	var yaw := -deg_to_rad(open) * _side
	var hero_tf := Transform3D(Basis(Vector3.UP, yaw), Vector3(0, Board.DECK_Y + _air * 0.03 + pop * 0.06, 0))

	var depth := 0.13 + 0.54 * sqrt(_crouch) + 0.09 * _fast * (1.0 - _idle) * (1.0 - clampf(-_lean * s, 0.0, 1.0)) + 0.05 * _air + 0.12 * _tuck - 0.07 * _reach \
		+ 0.24 * _grind * (1.0 - _lip * 0.5) + 0.22 * _skitch + 0.1 * _wall + 0.09 * _push + 0.03 * _manual \
		+ 0.06 * absf(_lean) - 0.09 * _idle - 0.1 * throw - _bob * (1.0 if _bob < 0.0 else 1.7) \
		+ 0.34 * _window(_push_p, 0.02, PLANT_AT + 0.05, 0.55, 0.92) * _push + 0.09 * _riding_low() + 0.22 * _speed_tuck + 0.16 * _lip
	# landing: down fast, back up inside 0.35 s, a small overshoot after
	var down := _sink_time()
	var press := _land_amp * (smoothstep(0.0, down, _land_t) * (1.0 - smoothstep(down + 0.08, down + 0.42, _land_t)))
	var bounce := _land_amp * _window(_land_t, down + 0.34, down + 0.46, down + 0.5, down + 0.72) # up past where he rides, and back
	depth += 2.6 * _dip() + 0.1 * _shaken() * (1.0 - _air)
	depth += 0.34 * press - 0.1 * bounce
	var caught := _window(_catch_t, 0.0, 0.05, 0.08, 0.26) * _air
	depth += float(_flip_shape.tuck) * _flip_arms - 0.1 * free * _air - 0.16 * caught
	depth += float(_shape.sink) * maxf(_grind, _manual)
	# the air posture chosen for this jump, and what kind of jump it turned into
	var style: Dictionary = STYLES[_style]
	var styled := _air * (1.0 - _grab) * (1.0 - _flip_arms * 0.6) * (1.0 - clampf(absf(_spin_rate) / 300.0, 0.0, 1.0))
	var tall := styled * smoothstep(1.5, 2.6, _num("air_height", 0.0))
	var falling := styled * smoothstep(0.5, 1.5, _takeoff_y - skater.global_position.y)
	var flat_speed := Vector2(velocity_now.x, velocity_now.z).length()
	var gap := styled * smoothstep(11.5, 15.0, flat_speed) * smoothstep(0.4, 0.75, _air_clock) * (1.0 - falling)
	var vert := styled * (1.0 if skater.get("vert") == true else 0.0)
	var acid := _air if _acid or skater.get("acid_drop") == true else 0.0
	depth += sin(_air_clock * 7.5 + _jitter.y) * 0.07 * styled
	depth += (float(style.tuck) + _jitter.z) * styled - 0.1 * tall * (1.0 - _tuck) + 0.1 * vert + 0.14 * acid
	# micro motion: nothing on a moving board is ever quite still
	var life := (0.45 + clampf(speed_now / 11.0, 0.0, 1.0)) * (1.0 - _bail) * (1.0 - _grab * 0.7)
	depth += (_n(1.0, 1.7) * 0.04 + sin(_time * 2.6) * 0.028) * life * (1.0 - _air) * (1.0 - _grind * 0.5) + _jolt * 0.035
	depth += 0.028 * _flow * (1.0 - _idle)
	if _captured:
		# the take supplies the stance height; state extras sit on top of it, scaled down
		# rolling slowly he stands up; the working crouch comes with speed
		var slow := (1.0 - smoothstep(3.0, 8.5, speed_now)) * (1.0 - _air) * (1.0 - _grind) * (1.0 - _crouch) * (1.0 - _skid) * (1.0 - off)
		depth = 0.09 + clampf(-_base_hips.y, 0.0, 0.42) * 0.9 * (1.0 - 0.6 * slow) + (depth - 0.13) * 0.72 * (1.0 - 0.3 * slow) \
				+ (0.07 + 0.05 * clampf(speed_now / 12.0, 0.0, 1.0)) * (1.0 - 0.9 * slow) * (1.0 - _idle) * (1.0 - _push * 0.6) * (1.0 - _air * 0.5)
		depth = maxf(depth, 0.2 * _air * (1.0 - _grab))
	var back_lean := clampf(-_lean * s, 0.0, 1.0) * (1.0 - _air) * (1.0 - _grind)
	# a manual is stood up in, over the back truck, or it looks like sitting down too
	depth *= (1.0 - 0.52 * back_lean) * (1.0 - 0.42 * _manual)
	depth += (0.2 if _stumble_kind == "yaw" else 0.22) * off + 0.14 * _skid * (1.0 - 0.7 * _blow())
	depth += (_sway.y * 0.07 + 0.1 * _saving()) * balancing_now * (1.0 - 0.45 * _manual)
	depth += float(_hold_now.sink) * _hold_w * balancing_now * (1.0 - 0.8 * _manual)
	# along a wall the knees take the hit, give him back a little and fold again for the way off
	depth = lerpf(depth, 0.44 - 0.13 * _window(_wall_clock, 0.1, 0.4, 0.5, 0.95), _wall)
	depth -= (0.16 * _armed_w - 0.14 * _hand_w + 0.08 * _plant_w) * (1.0 - _air) # a foot has to come out from under him
	depth = clampf(depth, 0.02, 0.66) * hero.height / 1.8
	var breathe := sin(_time * 2.3) * 0.006 + sin(_time * 1.7) * 0.01 * _idle
	var balancing := maxf(_grind, _manual)
	# weight over the rail: toward the nose on a nosegrind, back over the tail on a 5-0
	var drive := smoothstep(PLANT_AT, 0.62, _push_p) * (1.0 - smoothstep(0.66, 1.0, _push_p))
	var along := 0.1 * _manual * _manual_dir + (-0.17 + 0.24 * drive) * _push + float(_hold_now.along) * _hold_w * balancing
	var across := 0.0
	if grind_kind.contains("nose"):
		along -= 0.15
	elif grind_kind == "5-0":
		along += 0.16
	elif grind_kind == "smith" or grind_kind == "feeble":
		across = (0.11 if grind_kind == "smith" else -0.11) * s
	# hips sit slightly heel-side so the knees can travel over the toes
	var shift := Vector3(
		s * (-0.015 - 0.11 * depth) + _lean * (0.08 + 0.04 * _fast) * (1.0 - 1.3 * back_lean) * (1.0 - 0.7 * _manual) + (_balance * 0.12 + _sway.x * 0.07 - _save_dir * 0.09 * _saving() - _bend * 0.1) * balancing + across * _grind,
		-depth + breathe,
		along + sin(_time * 0.62) * 0.08 * _idle)
	var climb := Vector3.UP * global_basis # up the wall, stance axes
	climb = Vector3(climb.x, 0.0, climb.z).limit_length(1.0)
	var facing_up := clampf(climb.x * s, -1.0, 1.0) # 1 with his toes up the wall, -1 with his back to the sky
	shift.x -= (0.11 if facing_up < 0.0 else 0.05) * climb.x * _wall
	shift.x += 0.08 * s * _skitch # out of the way of his own arm
	shift += _tow_shift * _skitch
	# hips never lower than a squat: past that he bends at the waist (see _tow_fold)
	shift.y = lerpf(shift.y, maxf(shift.y, 0.33 - hero.rest_position(0).y - Board.DECK_Y), _skitch)
	shift += Vector3(_n(2.0, 0.9) * 0.045, 0.0, _n(3.0, 0.7) * 0.055) * life * (1.0 - cap)

	# --- upper body
	hero.clear_target()
	if _captured:
		_apply_base(delta, state != _posed_state)
	else:
		hero.add_pose(Poses.IDLE, 1.0)
		hero.add_pose(poses.ride, 1.0 - _idle * 0.9)
		hero.add_pose(poses.push, _push)
		hero.add_pose(poses.air, _air)
	_posed_state = state
	hero.add_pose(poses.grind, _grind)
	hero.add_pose(poses.manual, _manual)
	hero.add_pose(poses.wallride, _wall)
	hero.add_pose(poses.skitch, _skitch)
	if _captured:
		_apply_micro(maxf(_grab, maxf(_grind, maxf(_manual, maxf(_wall, _skitch)))))

	# fold: crouch, speed tuck, landing squash; unfold on the pop and the rebound
	var fold := 14.0 * _crouch + 4.0 * _fast * (1.0 - _idle) * (1.0 - _air) + 40.0 * squash - 14.0 * throw - 10.0 * rebound
	hero.add_rotation(1, Vector3(-fold * 0.7, 0, 0))
	hero.add_rotation(2, Vector3(-fold * 0.4, 0, 0))
	hero.add_rotation(4, Vector3(fold * 0.6, 0, 0))

	var sway := (sin(_time * 2.1) * 3.0 + sin(_time * 3.7) * 2.0) * (1.0 - _idle) * (1.0 - cap)
	var wobble := _balance * 46.0 * balancing + sin(_time * 8.5) * 5.0 * _grind
	_arm(true, 0, 0, sway + wobble - _bob * 90.0 * (1.0 - _air))
	_arm(false, 0, 0, -sway - wobble - _bob * 90.0 * (1.0 - _air))
	hero.add_rotation(1, Vector3(0, 0, -wobble * 0.3))
	var g := _grind * (1.0 - _lip)
	if g > 0.01:
		var wave := sin(_time * 4.1) + 0.5 * sin(_time * 7.3 + 1.0)
		var wave2 := sin(_time * 3.2 + 2.0) + 0.5 * sin(_time * 6.1)
		# chest turned against the hips, shoulders tipping against the balance needle
		var coil := (14.0 + wave2 * 6.0) * _side * g
		hero.add_rotation(1, Vector3(-10.0 * g, coil * 0.45, (-_balance * 20.0 + wave * 5.0) * g))
		hero.add_rotation(2, Vector3(-4.0 * g, coil * 0.55, (-_balance * 16.0 + wave2 * 5.0) * g))
		hero.add_rotation(4, Vector3(0, -coil * 0.6, (_balance * 14.0) * g))

	# anticipation: arms draw back and down while loading, then fly up with the pop
	# (yaw +left/-right swings the arms into the plane the chase camera sees)
	_arm(true, -40.0 * wind, 34.0 * wind, 22.0 * wind, 30.0 * wind)
	_arm(false, -55.0 * wind, -20.0 * wind, 24.0 * wind, 26.0 * wind)
	_arm(front_left, 54.0 * throw, 0, 58.0 * throw, -10.0 * throw)
	_arm(not front_left, -34.0 * throw, 0, 16.0 * throw, 24.0 * throw)
	# legs reaching, arms floating out to steady the fall
	_arm(true, 12.0 * _reach, 0, 8.0 * _reach)
	_arm(false, -12.0 * _reach, 0, 8.0 * _reach)
	# touchdown: hands drop toward the deck, then float back up through the bounce
	# the hips first, the back over them a tenth later
	var over := _land_amp * (smoothstep(0.05, _sink_time() + 0.09, _land_t) * (1.0 - smoothstep(_sink_time() + 0.15, _sink_time() + 0.45, _land_t)))
	hero.add_rotation(1, Vector3(-34.0 * over, 0, 0))
	hero.add_rotation(2, Vector3(-16.0 * over, 0, 0))
	hero.add_rotation(4, Vector3(24.0 * over, 0, 0))
	_arm(true, 38.0 * press, 34.0 * s * press, -34.0 * press + 36.0 * bounce, -20.0 * press)
	_arm(false, 30.0 * press, -34.0 * s * press, -34.0 * press + 36.0 * bounce, -20.0 * press)
	# high speed: front arm spearing ahead, back arm trailing low
	var tucked := _fast * (1.0 - _air) * (1.0 - _idle) * (1.0 - _push)
	_arm(front_left, 22.0 * tucked, 24.0 * s * tucked, 6.0 * tucked, 14.0 * tucked)
	_arm(not front_left, -30.0 * tucked, -24.0 * s * tucked, 4.0 * tucked)

	var slam := smoothstep(10.0, 13.0, _impact) * _window(_land_t, 0.0, 0.1, 0.28, 0.6) if state == GROUND else 0.0
	if slam > 0.01:
		hero.add_rotation(1, Vector3(-22.0 * slam, 0, 0))
		hero.add_rotation(2, Vector3(-16.0 * slam, 0, 0))
		_arm(front_left, 0, 40.0 * s * slam, 70.0 * slam)

	# carving: shoulders and eyes open into the turn before the board does, outside arm rises
	var lead := (_raw_lean - _lean) * (1.0 - _air) * (1.0 - wind)
	var turn_in := (lead * 46.0 + _lean * 12.0) * (1.0 - _air)
	hero.add_rotation(1, Vector3(0, -turn_in * 0.4, _lean * 8.0 * _fast))
	hero.add_rotation(2, Vector3(0, -turn_in * 0.6, 0))
	# wind up against the coming spin while loading the pop
	hero.add_rotation(2, Vector3(0, _raw_lean * wind * 34.0, 0))
	var carve := _lean * s * (1.0 - _air) * (1.0 - 0.7 * cap)
	var toeside := maxf(carve, 0.0)
	var heel := maxf(-carve, 0.0)
	hero.add_rotation(1, Vector3(4.0 * toeside - 12.0 * heel, 0, 0))
	hero.add_rotation(2, Vector3(6.0 * toeside - 8.0 * heel, 0, 0))
	_arm(front_left, 46.0 * toeside + 62.0 * heel, 34.0 * toeside - 20.0 * heel, 72.0 * toeside + 30.0 * heel)
	_arm(not front_left, 24.0 * toeside + 48.0 * heel, -46.0 * toeside, 42.0 * toeside + 34.0 * heel)

	back_lean *= 1.0 - _manual
	if back_lean > 0.01:
		# inside hand low toward the ground he is leaning at, the other up as the counterweight
		_hold(HEELSIDE, back_lean * (0.8 if _captured else 0.5), s, front_left)
	if _captured:
		# the take's arms hang close; open them a little and let them float out of step
		var loose := (1.0 - _idle) * (1.0 - _grab) * (1.0 - _grind) * (1.0 - _bail) * (0.4 + 0.6 * (1.0 - _air))
		_arm(true, 8.0 + _n(35.0, 0.6) * 14.0, _n(36.0, 0.4) * 10.0, (17.0 + _n(37.0, 0.5) * 11.0) * loose, 6.0)
		_arm(false, 2.0 + _n(38.0, 0.55) * 14.0, _n(39.0, 0.35) * 10.0, (13.0 + _n(40.0, 0.45) * 11.0) * loose, 4.0)
		hero.add_rotation(1, Vector3(-4.0 + _n(41.0, 0.33) * 5.0, _n(42.0, 0.27) * 7.0, _n(43.0, 0.41) * 4.0) * loose)

	if _push > 0.01 and not _captured:
		# the arm opposite the driving leg swings through, big enough to read from behind
		var swing := sin((_push_p - PLANT_AT) * TAU) * _push
		_arm(front_left, 70.0 * swing, 26.0 * s * swing, 30.0 * absf(swing), 25.0 * maxf(swing, 0.0))
		_arm(not front_left, -68.0 * swing, 26.0 * s * swing, 34.0 * maxf(swing, 0.0), 0.0)
		hero.add_rotation(1, Vector3(-18.0 * sin(clampf(_push_p / 0.7, 0.0, 1.0) * PI) * _push, 0, 0))
		hero.add_rotation(2, Vector3(0, 12.0 * swing * s, 0))

	var held := (1.0 - _air) * (1.0 - _idle) * (1.0 - _push) * (1.0 - _speed_tuck) * (1.0 - _grab) * (1.0 - cap)
	_arm(front_left, 0.0, 24.0 * s * held, 10.0 * held)
	_arm(not front_left, 0.0, -24.0 * s * held, 10.0 * held)
	hero.add_rotation(1, Vector3(-4.0 * _flow * (1.0 - _idle) * (1.0 - _air), 0, 0))
	_arm(true, 0, 10.0 * s * _flow * held, 6.0 * _flow * held)
	_arm(false, 0, -10.0 * s * _flow * held, 6.0 * _flow * held)
	_life(life * (1.7 + 0.2 * _flow) * (1.0 - 0.5 * cap) * (1.0 - 0.6 * _skitch), speed_now)
	_beats(styled * (1.0 - _flip_arms * 0.85) * (1.0 - tall * 0.5) * (1.0 - vert) * (1.0 - acid) * (1.0 - 0.35 * cap), s, front_left)
	_air_styles(style, styled * (1.0 - 0.45 * cap), tall, falling, gap, vert, acid, s, front_left)
	if _captured:
		_float_arms(styled * (1.0 - vert) * (1.0 - acid) * (1.0 - falling * 0.6), s, front_left)
	_tricks_extra(front_left, s, balancing)

	# spins: head first, then shoulders, the trailing arm whipping across the chest
	var rel := clampf(_spin_rate / 420.0, -1.0, 1.0)
	if absf(rel) > 0.02:
		hero.add_rotation(1, Vector3(0, -18.0 * rel, 0))
		hero.add_rotation(2, Vector3(0, -26.0 * rel, 0))
		hero.add_rotation(3, Vector3(0, -18.0 * rel, 0))
		hero.add_rotation(4, Vector3(0, -24.0 * rel, 0))
		var r := maxf(rel, 0.0)
		var l := maxf(-rel, 0.0)
		_arm(true, 68.0 * r - 46.0 * l, -45.0 * r + 10.0 * l, -18.0 * r - 8.0 * l, 30.0 * r)
		_arm(false, 68.0 * l - 46.0 * r, -45.0 * l + 10.0 * r, -18.0 * l - 8.0 * r, 30.0 * l)

	var steady := maxf(maxf(g, _lip * _grind), _manual)
	if steady > 0.01:
		_hold(_shape, steady, s, front_left)
		_play_hold(steady * 0.8, s, front_left)
		_work_balance(steady, s, front_left)
	if _flip_arms > 0.01:
		_hold(_flip_shape, _flip_arms, s, front_left)
		_work_flip(_flip_arms * (1.0 - _sk_w), s, front_left)
	if _hand_w > 0.01:
		hero.add_rotation(1, Vector3(-22.0 * _hand_w, 0, 0))
		hero.add_rotation(2, Vector3(-14.0 * _hand_w, 0, 0))
		hero.add_rotation(4, Vector3(14.0 * _hand_w, 0, 0))
	if absf(rel) > 0.05:
		_hold(TURNING, absf(rel) * _air * (1.0 - _grab) * (0.85 - 0.45 * _flip_arms), s, front_left)
	if caught > 0.01:
		# stomped back onto the bolts: hands drop, then float
		_arm(true, 14.0 * caught, 0, -26.0 * caught, 14.0 * caught)
		_arm(false, 14.0 * caught, 0, -26.0 * caught, 14.0 * caught)
	if _wall > 0.01:
		# the wall is under his feet and the street beside him: folded at the hips over bent knees, shoulders
		# open to where he is going. Upright comes from the whole of him tipping (below), not from a straight back
		var sky := (hero_tf.basis.inverse() * (Vector3.UP * global_basis)).normalized()
		hero.add_rotation(1, Vector3(lerpf(30.0, -20.0, facing_up * 0.5 + 0.5), -14.0 * s, -sky.x * 10.0) * _wall)
		hero.add_rotation(2, Vector3(lerpf(20.0, -14.0, facing_up * 0.5 + 0.5), -20.0 * s, -sky.x * 8.0) * _wall)
		hero.add_rotation(4, Vector3(lerpf(-14.0, 22.0, facing_up * 0.5 + 0.5), 20.0 * s, 0) * _wall)
		_hold(WALL, _wall, s, front_left)
	if _skitch > 0.01:
		_hold(TOWED, _skitch, s, front_left)
		var bend := _tow_fold * _skitch
		hero.add_rotation(1, Vector3(-14.0 * bend, 0, 4.0 * s * bend))
		hero.add_rotation(2, Vector3(-8.0 * bend, 0, 4.0 * s * bend))
		hero.add_rotation(4, Vector3(13.0 * bend, 0, 0))
	if _skid > 0.01:
		_hold(SLIDE, _skid * (1.0 - _blow()), s, front_left)
	if off > 0.01:
		_flail(off, s, front_left)
	_trail_arms(yaw)

	if _idle > 0.01 and not _captured:
		# breathe, shift the weight, have a look around
		var glance := sin(_time * 0.83) * 48.0 + sin(_time * 0.31 + 1.7) * 30.0
		hero.add_rotation(1, Vector3(sin(_time * 1.7) * 2.0 * _idle, glance * 0.08 * _idle, sin(_time * 0.62) * 4.0 * _idle))
		hero.add_rotation(2, Vector3(sin(_time * 1.7) * 3.0 * _idle, glance * 0.14 * _idle, 0))
		hero.add_rotation(4, Vector3(sin(_time * 0.57) * 9.0 * _idle, glance * _idle, 0))
		_arm(true, sin(_time * 1.7) * 6.0 * _idle, 0, (4.0 + sin(_time * 1.7) * 5.0) * _idle)
		# every few seconds: roll the shoulders and stretch
		var stretch := smoothstep(0.82, 0.98, sin(_time * 0.9 - 1.0)) * _idle
		_arm(true, 20.0 * stretch, 20.0 * stretch, 135.0 * stretch, 40.0 * stretch)
		_arm(false, 0, 0, 30.0 * stretch, 60.0 * stretch)
		hero.add_rotation(2, Vector3(14.0 * stretch, 0, 0))
		_arm(false, sin(_time * 1.7 + 0.6) * 4.0 * _idle, 0, sin(_time * 1.7) * 3.0 * _idle)

	# slides and reverts: the hips go with the board while the shoulders stay open to the travel direction
	var travel := rad_to_deg(_travel)
	var counter := clampf(travel, -100.0, 100.0) * 0.25 * (1.0 - absf(rel) * _air)
	hero.add_rotation(1, Vector3(0, counter * 0.5, 0))
	hero.add_rotation(2, Vector3(0, counter * 0.5, 0))

	# shoulders sit open toward where he is going: that also turns the back art to the chase camera
	var opened := 22.0 * (1.0 - _idle) * (1.0 - _grab) * (1.0 - 0.6 * _grind) * (1.0 - _skitch) * (1.0 - _flip_arms * 0.5)
	hero.add_rotation(1, Vector3(0, -opened * 0.45 * _side, 0))
	hero.add_rotation(2, Vector3(0, -opened * 0.55 * _side, 0))
	counter -= opened * _side

	# head: eyes down the line of travel
	var look := wrapf(travel - rad_to_deg(yaw) - counter, -180.0, 180.0)
	look = clampf(look - _lean * 16.0, -100.0, 100.0)
	var nod := 0.0
	if _aim_w > 0.01:
		var to := hero_tf.affine_inverse() * _stance.to_local(_aim) - hero.bone_position("head")
		var yaw_to := rad_to_deg(atan2(-to.x, -to.z))
		if absf(wrapf(yaw_to - counter, -180.0, 180.0)) < 125.0:
			look = lerpf(look, clampf(wrapf(yaw_to - counter, -180.0, 180.0), -100.0, 100.0), 0.9 * _aim_w)
			nod = clampf(rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())), -30.0, 20.0) * _aim_w
	var back_glance := _window(1.3 - _lookback_t, 0.0, 0.25, 0.95, 1.3) if _lookback_t > 0.0 else 0.0
	if back_glance > 0.0:
		var behind := clampf(wrapf(travel + 180.0 - rad_to_deg(yaw) - counter, -180.0, 180.0), -125.0, 125.0)
		look = lerpf(look, behind, back_glance)
		hero.add_rotation(2, Vector3(0, behind * 0.34 * back_glance, 0))
		_arm(front_left, 20.0 * back_glance, 30.0 * s * back_glance, 24.0 * back_glance)
	look = look * (1.0 - _idle) + _n(4.0, 0.8) * 7.0
	hero.add_rotation(4, Vector3(nod + _n(5.0, 1.1) * 4.0, 0, 0))
	hero.add_rotation(2, Vector3(0, look * 0.1, 0))
	hero.add_rotation(3, Vector3(0, look * 0.34, 0))
	hero.add_rotation(4, Vector3(-4.0 * _crouch, look * 0.46, 0))

	var bashing := _swing_body(s, hero_tf, state == GROUND)
	# captured motion carries its own follow-through: springs stay out of its way
	hero.quickness = 3.0 if bashing else (2.4 if _captured else (1.9 if _pop_t < 0.3 or wind > 0.5 else 1.35))
	hero.damping = 0.85 if _captured else 0.55
	if _turned_t < 0.25 and not bashing:
		hero.quickness *= lerpf(0.5, 1.0, _turned_t / 0.25) # the front arm has become the back one: no hurry about it

	# on a wall the board lies flat against it but the body still fights gravity: tip up about the board
	if _wall > 0.01:
		var sky := Vector3.UP * global_basis
		var axis := Vector3.UP.cross(sky)
		if axis.length_squared() > 0.001:
			var tip := Basis(axis.normalized(), Vector3.UP.angle_to(sky) * WALL_TIP * (0.875 - 0.325 * facing_up) * _wall)
			var deck := Vector3(0, Board.DECK_Y, 0)
			hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf

	if _hung.length() > 0.01:
		# hang back off the board, away from where it is sliding, until it has stopped
		var axis := Vector3.UP.cross(-_hung)
		if axis.length_squared() > 0.0001:
			var tip := Basis(axis.normalized(), SLIDE_LEAN * _hung.length()) # to hit somebody he has to come up
			var deck := Vector3(0, Board.DECK_Y, 0)
			hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf
	if _skitch > 0.01:
		var tip := Basis(Vector3.RIGHT, 0.24 * _skitch)
		var deck := Vector3(0, Board.DECK_Y, 0)
		hero_tf = Transform3D(tip, deck - tip * deck) * hero_tf
	if _captured:
		var sway_at := _base_hips - _ride_hips
		shift += hero_tf.basis * Vector3(clampf(sway_at.x, -0.12, 0.12), 0.0, clampf(sway_at.z, -0.12, 0.12)) * (1.0 - _idle) * (1.0 - back_lean)

	var inv := hero_tf.affine_inverse()
	hero.add_hips(inv.basis * shift)

	# --- feet on the bolts
	var tilt := board_tf.basis
	var up := tilt.y
	var sole_tilt := Basis(tilt.get_rotation_quaternion().slerp(Quaternion(), 0.0))
	var spinning := _num("body_varial_t", 0.0)
	if spinning > 0.0:
		_varial = clampf(spinning, 0.0, 1.0) * TAU * (-1.0 if _str("_flip_name").begins_with("backside") else 1.0)
	else:
		_varial = lerp_angle(_varial, 0.0, 1.0 - exp(-16.0 * delta))
		if absf(_varial) < 0.01:
			_varial = 0.0
	var varial := _varial + deg_to_rad(_num("body_spin_deg", 0.0))
	var body_turn := Basis(Vector3.UP, -varial)
	var varial_lift := absf(sin(varial)) * 0.2
	if _joints_kept:
		for limb in 2:
			_knee_way[limb] = inv.basis * _joints_from.basis * _knee_way[limb]
	for front: bool in [true, false]:
		var limb := front_leg if front else 1 - front_leg
		var z := -FOOT_Z if front else FOOT_Z
		var sole := board_tf.origin + tilt * Vector3(0.012 * s, Board.top_y(0.0, z) - Board.DECK_Y, z)
		var foot_yaw := -deg_to_rad(78.0 if front else 92.0) * _side
		var foot_basis := sole_tilt * Basis(Vector3.UP, foot_yaw)
		if front:
			# the front foot drags up the grip as the tail snaps
			sole += up * pop * 0.03
			foot_basis = sole_tilt * Basis(Vector3.UP, lerpf(foot_yaw, -deg_to_rad(40.0) * _side, _push))
		else:
			foot_basis = sole_tilt * Basis(Vector3.UP, lerpf(foot_yaw, -deg_to_rad(12.0) * _side, _push_w))
		if state == GROUND and _bash_t < BASH_TIME:
			if front:
				# off the bolts with the wind-up and stamped down again just before the fist arrives
				sole += Vector3(0.05 * s * _coil(), 0.0, -0.07 * _coil()) + up * 0.075 * _coil()
				foot_basis = foot_basis * Basis(Vector3.UP, 0.45 * s * _drive()) * Basis(Vector3.RIGHT, 0.35 * _coil())
			else:
				# driving off the ball of the back foot, heel up and turned in after the hips
				sole += up * 0.05 * _drive()
				foot_basis = foot_basis * Basis(Vector3.UP, 0.7 * s * _drive()) * Basis(Vector3.RIGHT, -0.62 * _drive())
		if front and _plant_w > 0.0:
			# off his heel side onto the road, and left behind there for a moment as he goes up
			var road := Vector3(-0.31 * s, board_tf.origin.y - Board.DECK_Y - 0.16 * _air, 0.0)
			sole = sole.lerp(road, _plant_w) + Vector3(-0.08 * s, 0.03, 0.0) * sin(_plant_w * PI)
			foot_basis = Basis(foot_basis.get_rotation_quaternion().slerp(Quaternion(Vector3.UP, -deg_to_rad(55.0) * _side), _plant_w))
		if free > 0.0 and not _flip_plant:
			# front foot drags up and off the edge, back foot scoops; the back one lands first
			var clear := _window(flip_t, 0.03, 0.18, 0.76, CAUGHT - 0.01) if front else _window(flip_t, 0.06, 0.22, 0.70, 0.86)
			var long := _flip_shape == FLIP_SHAPES.diamond_drop
			var swing := _window(flip_t, 0.06, 0.22, 0.32, 0.72) if front else _window(flip_t, 0.02, 0.16, 0.24, 0.62)
			if long:
				swing = _window(flip_t, 0.08, 0.3, 0.66, CAUGHT - 0.01)
			var kick: Vector3 = _flip_shape.kick if front else _flip_shape.scoop
			sole += Vector3(0.02 * s, 0.31, -0.03 if front else 0.05) * clear * _air
			sole += Vector3(kick.x * s, kick.y, kick.z) * swing * (1.3 if _late and front else 1.0) * _air
			sole = _over_deck(sole, board_tf.origin, 0.0, _air)
			# the shoe rolls over with the flick: toes point where the board was sent
			foot_basis = foot_basis * Basis(Vector3.RIGHT, -0.7 * swing) * Basis(Vector3.BACK, 0.5 * signf(kick.x) * swing)
		if not front and _idle > 0.01:
			# standing still: the back foot rests on the ground beside the board
			var rest := Vector3(0.21 * s, 0.0, 0.2)
			var step_off := smoothstep(0.25, 1.0, _idle)
			sole = sole.lerp(rest, step_off) + Vector3.UP * sin(step_off * PI) * 0.09
		if not front and _push_w > 0.01:
			sole = sole.lerp(_push_foot(sole, s), smoothstep(0.0, 1.0, _push_w))
			foot_basis = foot_basis * Basis(Vector3.RIGHT, -_foot_roll * _push_w)
		if varial != 0.0:
			# the body turns over the board: feet come off, swing round and set back down
			sole = board_tf.origin + body_turn * (sole - board_tf.origin) + Vector3.UP * varial_lift
			foot_basis = body_turn * foot_basis
		if off > 0.01:
			var step := _stumble_foot(front, s)
			sole += step
			foot_basis = foot_basis * Basis(Vector3.RIGHT, -1.0 * maxf(step.y, 0.0))
		if _remount_t < 0.6 and _bail < 0.6:
			# one foot, then the other, lifted from beside the deck onto the bolts
			var k := smoothstep(0.0 if front else 0.22, 0.3 if front else 0.55, _remount_t)
			var beside := Vector3(0.24 * s, 0.0, z * 1.2)
			sole = beside.lerp(sole, k) + Vector3.UP * sin(k * PI) * 0.14
		var ankle_off := Vector3.UP * hero.ankle_height() + Vector3.FORWARD * -0.055
		var ankle := sole + foot_basis * ankle_off
		var goal := inv * ankle
		var toe := inv.basis * (foot_basis * Vector3.FORWARD)
		var splay := Vector3(-1.0 if limb == Humanoid.LEG_L else 1.0, 0, 0)
		var weight := 1.0
		var knee := toe + splay * 0.3 + Vector3.UP * (0.1)
		if front and _plant_w > 0.0:
			knee = knee.normalized().lerp(inv.basis * Vector3(-0.8 * s, 0.2, -1.0).normalized(), _plant_w) # past the board, not across it
		if _grab < 0.01 and _bail < 0.01:
			# nor is a shoe ever drawn up into his hip
			var hip := hero.rest_position(8 if limb == Humanoid.LEG_L else 14) + inv.basis * shift
			var leg := goal - hip
			var beside := Vector2(leg.x, leg.z).length()
			goal.y = lerpf(goal.y, minf(goal.y, hip.y - lerpf(0.25, 0.03, smoothstep(0.1, 0.6, beside))), free)
		hero.set_ik(limb, goal, knee, weight)
		hero.set_ik_end(limb, (inv.basis * foot_basis).get_rotation_quaternion())
		_foot_goal[limb] = goal

	# --- hands
	_gesture_hands(s)
	if bashing:
		_swing_fist(inv, delta)
	if _skitch > 0.01:
		_hold_car(inv, front_hand, s, delta)

	if varial != 0.0:
		hero_tf = Transform3D(body_turn, Vector3.ZERO) * hero_tf
	if _sk_w > 0.001:
		hero_tf = _wear_skate(hero_tf)
		var took := _window(_catch_t, 0.0, 0.06, 0.09, 0.26) * _air * _sk_w
		if took > 0.01: # back and hands go with the knees, a frame behind them
			hero.add_rotation(1, Vector3(-11.0 * took, 0, 0))
			hero.add_rotation(4, Vector3(9.0 * took, 0, 0))
			_arm(true, 0, 0, -16.0 * took, 10.0 * took)
			_arm(false, 0, 0, -16.0 * took, 10.0 * took)
		if _sk_own > 0.01:
			_hold(_flip_shape, _sk_own * _sk_w, s, front_left)
		if _flip_arms > 0.01:
			_work_flip(_flip_arms * _sk_w, s, front_left)
		if _air > 0.05 and _sk and _sk.event("flip_start") < 0.0 and not _sk.body.loop and not _sk_trick:
			# he throws one arm straight up on a plain ollie; from behind that is a flagpole. Lower and bent
			var ease_arm := _air * _sk_w * 0.5
			for left: bool in [true, false]:
				var front := left == front_left
				hero.add_pose_bone("upper_arm.L" if left else "upper_arm.R", Vector3(38, 0, 58) if front else Vector3(-30, 0, 66), ease_arm)
				hero.add_pose_bone("forearm.L" if left else "forearm.R", Vector3(34 if front else 42, 0, 0), ease_arm)
		var working := maxf(_grind, _manual) * _sk_w * (1.0 - _bail)
		if working > 0.01:
			var own: float = SKATE_GRINDS[grind_kind][1] if SKATE_GRINDS.has(grind_kind) else 0.0
			if own > 0.0:
				_hold(_shape, working * own, s, front_left)
			_play_hold(working * (1.0 - 0.15 * own - 0.4 * smoothstep(0.6, 0.95, own)), s, front_left)
			_work_balance(working * (0.76 + 0.84 * absf(_balance)), s, front_left)
	var shaken := _shaken() * (1.0 - _air) * (1.0 - _bail)
	if shaken > 0.01: # hunched, hands out: he has only just got back on
		hero.add_rotation(1, Vector3(-10.0 * shaken, 0, 0))
		hero.add_rotation(2, Vector3(-7.0 * shaken, 0, 0))
		hero.add_rotation(4, Vector3(12.0 * shaken, 0, 0))
		_arm(true, 14.0 * shaken, 0, 24.0 * shaken, 14.0 * shaken)
		_arm(false, -8.0 * shaken, 0, 20.0 * shaken, 18.0 * shaken)
	_load_up(front_left)
	_arm_line(float(varial == 0.0), front_left)
	_touch_down(hero_tf, state, s, front_left)
	_over_the_board(hero_tf, state, s, front_left)
	_body_work(hero_tf, state, s, front_left)
	_low_hands(_air * (1.0 - _grab) * (1.0 - _bail) * (1.0 - _wall) * float(varial == 0.0), hero_tf.basis.get_rotation_quaternion(), front_left, delta)
	_ride_out(hero_tf, maxf(_grind * (1.0 - _lip), _manual) * (1.0 - _bail))
	# the skater is on his way to a rail: he opens up for it before he is there
	if state == AIR:
		_coming = _num("reach_t", 0.0) * _air
		_coming_kind = _str("reach_kind")
	else:
		_coming = move_toward(_coming, 0.0, delta * 7.0) # and hands it over to the grind once he is on it
	if _coming > 0.01 and BALANCE_SHAPES.has(_coming_kind):
		_hold(BALANCE_SHAPES[_coming_kind], smoothstep(0.0, 1.0, _coming) * 0.6 * (1.0 - _bail), s, front_left)
		var wire := smoothstep(0.1, 1.0, _coming) * (1.0 - _bail) * (1.0 - _grab)
		_arm(front_left, 8.0 * wire, 0, 24.0 * wire, 8.0 * wire) # arms out like a wire walker, and down with his weight when it lands
		_arm(not front_left, -8.0 * wire, 0, 34.0 * wire, 8.0 * wire)
	if _grab > 0.005 and _bail < 0.01:
		hero_tf = _wear_grab(hero_tf, front_left, s)
	_carry_swap(hero_tf, delta)
	_between_tricks(hero_tf, state, s, front_left, delta)
	_stay_up(hero_tf, state, delta)
	_body_talk(hero_tf, state, s, front_left, delta)
	_skater_arms(hero_tf, state, delta)
	_on_the_rail(hero_tf, state, s, front_left, delta)
	_in_the_air(hero_tf, state, delta)
	_over_a_flip(hero_tf, state, front_left, delta)
	if _revert_t < REVERT_TIME:
		hero_tf = _revert_turn(s) * hero_tf
	if _joints_kept:
		_keep_joints(_joints_from, hero_tf)
		_joints_kept = false
	if _hand_w > 0.01:
		_hold_edge(hero_tf.affine_inverse(), board_tf, s, not front_left, _hand_w * (1.0 - _bail))
	_steady_legs(delta)
	if _bail > 0.001:
		hero_tf = _wear_fall(hero_tf, state, delta)
	hero.transform = hero_tf
	_carry_straps(delta)
	_drive_hips(maxf(maxf(maxf(_sk_w, _air_work), 1.0 - smoothstep(0.12, 0.3, _pop_t)), maxf(1.0 - smoothstep(0.2, 0.45, _land_t), maxf(maxf(_crouch, _bail), _talking if state != AIR else 0.0))) * (1.0 - (_man_w if state == AIR else 0.0)) if _grind_w <= 0.0 and (_off_t > 0.3 or state != AIR) else 1.0, delta) # out of a manual the hips have further to come, and are not to do it in one tick
	hero.solve(delta)
	_even_head(state, delta)
	_even_hips(state, delta)
	_note_joints(delta)
	_rein_hem()
	_close_hands(front_left)


## The shoes are put on the board at once, but Humanoid's own hip spring arrives a tenth of a second late. On every
## landing and every quick crouch that stretched his legs to a pair of poles. So the hips are sprung here instead,
## as quick as the moment asks (0 the old, soft way, 1 nearly at once), and handed over at rest.
func _drive_hips(quick: float, delta: float) -> void:
	if not _hip_live:
		_hip_at = hero._hips_off
		_hip_v = hero._hips_vel
		_hip_live = true
	if _land_t < 0.14 and _air < 0.9 and _hip_at.y < hero._hips_tgt.y:
		hero._hips_tgt.y = _hip_at.y # the weight arrives: whatever pose comes next, nobody rises off a landing
	var w := lerpf(18.0, 75.0, clampf(quick, 0.0, 1.0))
	var x := _hip_at - hero._hips_tgt
	var fade := exp(-w * minf(delta, 0.1))
	var step_v := (_hip_v + x * w) * minf(delta, 0.1)
	_hip_v = (_hip_v - step_v * w) * fade
	_hip_at = hero._hips_tgt + (x + step_v) * fade
	hero._hips_off = _hip_at
	hero._hips_tgt = _hip_at
	hero._hips_vel = Vector3.ZERO


## 1 from the moment he is back on his board after a fall, gone three seconds later.
func _shaken() -> float:
	return 1.0 - smoothstep(1.8, 3.0, _remount_t)


## Seconds from the wheels touching to the bottom of it: the harder, the longer the knees go on giving.
func _sink_time() -> float:
	return lerpf(0.11, 0.17, smoothstep(0.35, 1.0, _land_amp))


## 0..1 by how hard the last landing was.
func _heavy() -> float:
	return clampf((_impact - 5.0) / 8.0, 0.0, 1.0)


## The part of a jump that must be read from the camera: knees to the chest over a board turning in clear air, the
## front foot snapped off its edge, arms wide, each flip in its own shape; then the legs go down for the road. Without
## the captured clips the deck and the knees come up here too.
func _over_the_board(from: Transform3D, state: int, s: float, front_left: bool) -> void:
	if _bail > 0.01:
		return
	var inv := from.basis.inverse()
	var kind := _str("flip_kind")
	if state == AIR and kind != "":
		_family = "tre" if kind in ["treflip", "bigflip", "fakie_tre"] else "shove" if kind.contains("shove") or kind == "bigspin" else "heel" if kind == "heelflip" else "flick" if kind == "kickflip" else "kick"
		_family_way = -signf(_flip_axis.z + _flip_axis.y * 0.5 + 0.01)
		_family_twist = 0.0 if kind in ["bigflip", "bigspin", "halfcab_flip"] else 1.0
	var shape: Dictionary = FLIP_AIR[_family]
	var on := float(_flip_on and not _flip_plant and state == AIR) * (1.0 - _grab)
	var p := _flip_p
	# eased, so a flip that is over in a hurry never yanks him
	_over.x = move_toward(_over.x, _window(p, 0.06, 0.3, 0.58, 0.8) * on, _dt * 8.0)
	var flick := _family == "flick"
	_over.y = move_toward(_over.y, (_window(p, 0.02, 0.18, 0.56, 0.78) if flick else _window(p, 0.02, 0.17, 0.2, 0.34)) * on, _dt * 9.0)
	var wide := _window(p, 0.02, 0.3, 0.5, 0.96) * on
	_over.z = move_toward(_over.z, wide, _dt * (2.2 if wide < _over.z else 3.4)) # out faster than back
	var clear := _over.x
	var snap := _over.y
	var tuck := _tuck_up * (1.0 - _sk_w) * float(_stumble_t > STUMBLE_TIME) * smoothstep(0.08, 0.26, _pop_t) # the hand-made build: its knees come up here
	var deck := -(AIR_GAP.y + 0.13 * (1.0 - _sk_w)) * clear + tuck
	board.position.y += deck
	var high: Vector2 = shape.high
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var front := (limb == Humanoid.LEG_L) == front_left
		var away: Vector3 = (shape.snap if front else shape.scoop) * Vector3(s, 1.0, 1.0)
		var up := tuck + (AIR_GAP.x + (high.x if front else high.y)) * clear * _sk_w # the hand-made flip already draws them up
		var to: Vector3 = hero._ik_target[limb] + inv * (away * snap * (lerpf(0.2, 1.0, _sk_w) if flick else 0.6 * _sk_w) + Vector3.UP * up) # the hand-made flip has its own flick
		var tucked := smoothstep(0.0, 0.25, maxf(clear, snap))
		if tucked > 0.0: # never so close to his hip that the knee has nowhere to point, nor straight
			var hip := hero.rest_position(8 if limb == Humanoid.LEG_L else 14) + hero._hips_tgt
			to.y = lerpf(to.y, minf(to.y, hip.y - 0.08), tucked) # a shoe is never drawn up past his seat
			var reach := to - hip
			to = to.lerp(hip + reach.normalized() * clampf(reach.length(), hero.leg_length() * 0.46, hero.leg_length() * (0.775 if flick and _sk_w > 0.5 else 0.93)), tucked)
		hero._ik_target[limb] = to
		_foot_goal[limb] = to
	var sinking := smoothstep(0.3, 0.85, -_vy / maxf(_takeoff_vy, 1.0)) if state == AIR and _str("grab_kind") == "" and _air_clock > 0.2 else 0.0
	hero._hips_tgt.y += lerpf(-0.04, 0.07, _sk_w) * clear + 0.05 * sinking * (1.0 - clear) * (1.0 - _grab)
	var w := _over.z
	if (_family == "shove" or flick) and clear > 0.01: # a shove-it goes round flat, a kickflip only rolls
		var nose := board.basis.z
		var flat := Basis(Vector3.UP, atan2(nose.x, nose.z))
		if flick:
			flat = flat * Basis(Vector3.BACK, _flip_angle * TAU * signf(_flip_axis.z))
		var mid := board.transform * Vector3(0, Board.DECK_Y, 0)
		board.basis = Basis(board.basis.get_rotation_quaternion().slerp(flat.get_rotation_quaternion(), clear))
		board.position = mid - board.basis * Vector3(0, Board.DECK_Y, 0)
	if w < 0.01:
		return
	var twist := float(shape.twist) * (_side if flick else _family_way) * w * _family_twist # a kickflip opens the shoulders
	var pitch := float(shape.pitch) * w * _family_twist
	var roll := float(shape.roll) * s * w * _family_twist
	hero.add_rotation(1, Vector3(pitch * 0.55, twist * 0.45, roll * 0.5))
	hero.add_rotation(2, Vector3(pitch * 0.45, twist * 0.55, roll * 0.5))
	hero.add_rotation(4, Vector3(-pitch * 0.6, -twist * 0.8, -roll)) # eyes stay on the board
	for front: bool in [true, false]:
		var bone := 5 if front == front_left else 11
		var work := Vector3(0, sin(p * 14.0) * 13.0, sin(p * 11.0 + 1.0) * 6.0) * (1.0 if front else -1.0) # never one picture
		hero.add_pose_bone(Humanoid.BONES[bone], (shape.front if front else shape.back) + work, 0.88 * w * ((0.0 if front else 0.45) if _family_twist == 0.0 else 1.0))
		hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(float(shape.fb if front else shape.bb), 0, 0), 0.9 * w)


## Loading a pop the shoulders go first, over the front foot, and the hands drop back behind him.
func _load_up(front_left: bool) -> void:
	var load := smoothstep(0.0, 0.3, _num("crouch", 0.0)) * (1.0 - _air) * (1.0 - _bail) * (1.0 - _grind) * float(_planting() == "")
	if load < 0.01:
		return
	# deeper, and the shoulders wound back against the pop: in every build
	hero._hips_tgt.y -= lerpf(0.02, 0.07, _sk_w) * load # (the hand-made crouch is deep already)
	hero.add_rotation(1, Vector3(-9.0 * load, -13.0 * _side * load, 0))
	hero.add_rotation(2, Vector3(-9.0 * load, -15.0 * _side * load, 0))
	hero.add_rotation(4, Vector3(14.0 * load, 24.0 * _side * load, 0))
	var k := load * _sk_w # the arms: the hand-made poses wind up on their own
	_arm(front_left, -18.0 * k, 0, 10.0 * k, 16.0 * k)
	_arm(not front_left, -30.0 * k, 0, 14.0 * k, 10.0 * k)


## This jump's arm line, over the flip's own if there is one. Each arm's share is eased: it never jumps.
func _arm_line(free: float, front_left: bool) -> void:
	var sinking := -_vy / maxf(_takeoff_vy, 1.0)
	var w := free * smoothstep(0.05, 0.2, _air_clock) * _air * (1.0 - _grab) * (1.0 - _bail) * (1.0 - _wall) \
			* (1.0 - 0.6 * smoothstep(0.4, 1.0, sinking)) * (1.0 - clampf(absf(_spin_rate) / 300.0, 0.0, 1.0)) * float(skater.get("vert") != true)
	if _flip_on:
		_line_flip = true
	elif _air_clock > 0.0 and _air_clock < 0.05:
		_line_flip = false
	var flips := _line_flip
	# through a flip the front arm is the trick's and the back one is half this jump's: never both up as one
	var want := Vector2(0.0, 0.4 * _sk_w) if flips else Vector2(1.0, 1.0)
	_line_w = _line_w.move_toward(want * w * 0.72, _dt * 5.0)
	var line: Dictionary = ARM_LINES[_line]
	if flips:
		line = _between(_flip_shape, line, 0.45)
	for front: bool in [true, false]:
		var share := _line_w.x if front else _line_w.y
		if share < 0.005:
			continue
		var bone := 5 if front == front_left else 11
		hero.add_pose_bone(Humanoid.BONES[bone], line.front if front else line.back, share)
		hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(float(line.fb if front else line.bb), 0, 0), share)


## After the knees have taken it the hips and back go down over them; a big drop puts a hand to the road; then one small
## correction of the arms and shoulders before he rides on.
func _touch_down(from: Transform3D, state: int, s: float, front_left: bool) -> void:
	if _land_t > 1.1 or state != GROUND and state != MANUAL or _bail > 0.01:
		return
	var heavy := _heavy()
	var fold := _window(_land_t, 0.12, _sink_time() + 0.14, _sink_time() + 0.2, 0.7) * _land_amp * (0.35 + 0.65 * heavy) * (0.3 if _flip_plant else 1.0) * (1.0 - _stumbling()) * (1.0 - _skid)
	if fold > 0.01:
		hero.add_rotation(1, Vector3(-34.0 * fold, 0, 0))
		hero.add_rotation(2, Vector3(-22.0 * fold, 0, 0))
		hero.add_rotation(4, Vector3(40.0 * fold, 0, 0))
		_arm(true, 24.0 * fold, 0, 14.0 * fold, -8.0 * fold)
		_arm(false, 24.0 * fold, 0, 14.0 * fold, -8.0 * fold)
	var again := _window(_land_t, 0.4, 0.52, 0.7, 1.05) * sin((_land_t - 0.4) * 11.0) * (0.45 + 0.55 * heavy) * (1.0 if _line % 2 == 0 else -1.0)
	if absf(again) > 0.01:
		hero.add_rotation(1, Vector3(0, 0, 9.0 * again))
		hero.add_rotation(2, Vector3(0, 8.0 * again, 7.0 * again))
		hero.add_rotation(4, Vector3(0, 0, -8.0 * again))
		_arm(front_left, 14.0 * again, 0, 34.0 * again)
		_arm(not front_left, -10.0 * again, 0, -26.0 * again)


## Shoulders roll, hands flutter, elbows never lock.
func _life(life: float, speed: float) -> void:
	var rate := 1.1 + clampf(speed / 8.0, 0.0, 1.4)
	hero.add_rotation(1, Vector3(_n(6.0, rate) * 7.0, _n(7.0, rate * 0.7) * 11.0, _n(8.0, rate) * 8.0) * life)
	hero.add_rotation(2, Vector3(_n(9.0, rate * 1.3) * 6.0, _n(10.0, rate) * 12.0, _n(13.0, rate * 0.9) * 8.0) * life)
	# an easy pumping sway: the arms trade places while the knees give
	var pump := sin(_time * 2.6 + _n(14.0, 0.3) * 2.0)
	for i in 2:
		var c := 20.0 + i * 10.0
		var opposite := 1.0 if i == 0 else -1.0
		_arm(i == 0, (_n(c, rate) * 24.0 + pump * 12.0 * opposite) * life, (_n(c + 1.0, rate * 0.8) * 20.0) * life,
			(_n(c + 2.0, rate * 1.2) * 24.0 + pump * 9.0 * opposite) * life, _n(c + 3.0, rate * 1.5) * 30.0 * life)
		var hand := 7 if i == 0 else 13
		hero.add_rotation(hand, Vector3(_n(c + 4.0, 3.4) * 34.0, _n(c + 5.0, 2.6) * 22.0, _n(c + 6.0, 4.1) * 30.0) * life)
	var breath := sin(_time * 2.8)
	var roll := (1.0 - _air) * (1.0 - _grind) * life
	hero.add_rotation(2, Vector3(breath * 5.0 * roll, cos(_time * 1.4) * 6.0 * roll, sin(_time * 1.4) * 6.0 * roll))
	_arm(true, breath * 9.0 * roll, 0, breath * 7.0 * roll)
	_arm(false, -breath * 9.0 * roll, 0, breath * 7.0 * roll)
	# the tucked speed stance: chest to knees, one hand forward, the other behind the back
	if _speed_tuck > 0.01:
		var w := _speed_tuck
		var lead := _side > 0.0
		hero.add_rotation(1, Vector3(-30.0 * w, 0, 0))
		hero.add_rotation(2, Vector3(-14.0 * w, 0, 0))
		hero.add_rotation(4, Vector3(34.0 * w, 0, 0))
		_arm(lead, 70.0 * w, -18.0 * _side * w, -28.0 * w, 26.0 * w)
		_arm(not lead, -62.0 * w, 20.0 * _side * w, -26.0 * w, 50.0 * w)


func _beats(weight: float, s: float, front_left: bool) -> void:
	if weight < 0.01:
		return
	var up := smoothstep(0.6, 4.5, _vy)
	var down := smoothstep(0.8, 5.5, -_vy)
	var mix := [up, maxf(0.0, 1.0 - up - down), down]
	# every other style mirrors the twist, and no two jumps hit the same numbers
	var hand := s * (1.0 if _style % 2 == 0 else -1.0)
	for k in 3:
		var w: float = weight * float(mix[k])
		if w < 0.01:
			continue
		var beat: Dictionary = BEATS[(k + (_style / 3)) % 3 if k < 2 else 2]
		var twist := (float(beat.twist) + _jitter.x * 0.5) * hand
		hero.add_rotation(1, Vector3(float(beat.pitch) * w, twist * 0.45 * w, float(beat.side) * hand * w))
		hero.add_rotation(2, Vector3(float(beat.pitch) * 0.4 * w, twist * 0.55 * w, float(beat.side) * 0.6 * hand * w))
		var front: Vector3 = beat.front
		var back: Vector3 = beat.back
		_arm(front_left, (front.x + _jitter.y) * w, front.y * s * w, (front.z - 35.0) * w, float(beat.fb) * w)
		_arm(not front_left, (back.x - _jitter.y) * w, back.y * s * w, (back.z - 35.0) * w, float(beat.bb) * w)


func _air_styles(style: Dictionary, styled: float, tall: float, falling: float, gap: float, vert: float, acid: float, s: float, front_left: bool) -> void:
	# the per-jump flavour sits on top of the three beats
	var w := 0.45 * styled * (1.0 - maxf(tall, maxf(falling, maxf(gap, vert))))
	if w > 0.01:
		var front: Vector3 = style.front
		var back: Vector3 = style.back
		var bend: Vector2 = style.bend
		var bloom := smoothstep(0.08, 0.4, _air_clock)
		var work := sin(_air_clock * 8.5 + _jitter.x) * 30.0
		var spread := smoothstep(2.0, 8.0, -_vy)
		w *= lerpf(0.25, 1.0, bloom) * (1.0 - spread * 0.55)
		_arm(front_left, work * w, 20.0 * s * spread * styled, (work * 0.7) * w + (46.0 if _style % 2 == 0 else 6.0) * spread * styled)
		_arm(not front_left, -work * w, -20.0 * s * spread * styled, (-work * 0.7) * w + (6.0 if _style % 2 == 0 else 46.0) * spread * styled)
		hero.add_rotation(1, Vector3(sin(_air_clock * 6.0) * 9.0 * w, work * 0.4 * w, 0))
		hero.add_rotation(2, Vector3(0, work * 0.6 * w, sin(_air_clock * 7.0 + _jitter.y) * 9.0 * w))
		_arm(front_left, (front.x + _jitter.x) * w, front.y * s * w, (front.z - 30.0 + _jitter.y) * w, bend.x * w)
		_arm(not front_left, (back.x - _jitter.y) * w, back.y * s * w, (back.z - 30.0 - _jitter.x) * w, bend.y * w)
		hero.add_rotation(1, Vector3(float(style.lean) * w, float(style.twist) * 0.4 * s * w, 0))
		hero.add_rotation(2, Vector3(float(style.lean) * 0.4 * w, float(style.twist) * 0.6 * s * w, _jitter.x * 0.5 * w))
	if tall > 0.01:
		# big air: stretched out, both arms high and wide
		var pump := sin(_air_clock * 5.0) * 12.0
		_arm(front_left, 30.0 * tall, 30.0 * s * tall, (30.0 + pump) * tall)
		_arm(not front_left, 30.0 * tall, -30.0 * s * tall, (74.0 - pump) * tall)
		hero.add_rotation(2, Vector3(16.0 * tall, 0, 0))
	if falling > 0.01:
		# drops and stair sets: sit back, one arm thrown up behind
		hero.add_rotation(1, Vector3(20.0 * falling, 0, 0))
		_arm(front_left, 62.0 * falling, 18.0 * s * falling, -24.0 * falling, 20.0 * falling)
		_arm(not front_left, -30.0 * falling, -34.0 * s * falling, 98.0 * falling)
	if gap > 0.01:
		# long gaps: chest down, both arms swept back
		hero.add_rotation(1, Vector3(-28.0 * gap, 0, 0))
		hero.add_rotation(4, Vector3(24.0 * gap, 0, 0))
		_arm(true, -68.0 * gap, 36.0 * s * gap, 20.0 * gap)
		_arm(false, -68.0 * gap, -36.0 * s * gap, 20.0 * gap)
	if vert > 0.01:
		# vert: compact, one hand reaching down for the coping, the other high
		hero.add_rotation(1, Vector3(-16.0 * vert, 0, -18.0 * s * vert))
		_arm(front_left, 20.0 * vert, 30.0 * s * vert, 112.0 * vert)
		_arm(not front_left, 62.0 * vert, 0.0, -46.0 * vert, -20.0 * vert)
	if acid > 0.01:
		# acid drop: stepped off the edge, leaning back, arms up and behind
		hero.add_rotation(1, Vector3(22.0 * acid, 0, 0))
		_arm(true, -40.0 * acid, 26.0 * s * acid, 84.0 * acid, 40.0 * acid)
		_arm(false, -20.0 * acid, -26.0 * s * acid, 108.0 * acid, 30.0 * acid)


func _tricks_extra(front_left: bool, s: float, balancing: float) -> void:
	if _lip > 0.01:
		# stalled on the coping: weight back over the deck, arms held out to hover
		hero.add_rotation(1, Vector3(4.0 * _lip, 0, 0))
		_arm(front_left, 20.0 * _lip, 40.0 * s * _lip, 70.0 * _lip)
		_arm(not front_left, -46.0 * _lip, -20.0 * s * _lip, 40.0 * _lip, 40.0 * _lip)
	# near the edge of balance: windmill
	var mill := smoothstep(0.5, 0.85, absf(_balance)) * balancing
	# sketchy landings: catch it with the whole upper body
	var wobble := _window(_wobble_t, 0.0, 0.08, 0.45, 0.8)
	var flail := maxf(mill, wobble)
	if flail > 0.01:
		var p := _time * 13.0
		_arm(true, 62.0 * cos(p) * flail, 30.0 * s * flail, (54.0 + 58.0 * sin(p)) * flail)
		_arm(false, 62.0 * cos(p + 2.4) * flail, -30.0 * s * flail, (54.0 + 58.0 * sin(p + 2.4)) * flail)
		hero.add_rotation(1, Vector3(0, sin(_time * 8.0) * 9.0 * flail, sin(_time * 11.0) * 15.0 * flail))
		hero.add_rotation(2, Vector3(sin(_time * 9.0) * 8.0 * flail, 0, sin(_time * 11.0 - 0.8) * 12.0 * flail))


## Celebrations after banking a big line. The chrome arm is always the left one.
func _gesture_hands(s: float) -> void:
	if _gesture == "":
		return
	var w := _window(_gesture_t, 0.0, 0.22, 1.05, 1.35)
	if _gesture == "fist":
		# out to the camera's side and above the head, pumping, so it is never hidden behind him
		var shoulder := hero.bone_position("upper_arm.L")
		var travel := Basis(Vector3.UP, _travel - hero.transform.basis.get_euler().y)
		var at := shoulder + travel * Vector3(-0.34 * s, 0.34 + 0.14 * sin(_gesture_t * 15.0), -0.05)
		hero.set_ik(Humanoid.ARM_L, at, Vector3(-1.0, -0.5, 0.2), w)
		hero.add_rotation(2, Vector3(10.0 * w, 0, 8.0 * w))
	elif _gesture == "brush":
		var shoulder := hero.bone_position("upper_arm.L")
		var stroke := sin(_gesture_t * 16.0)
		var at := shoulder + Vector3(0.04 + 0.08 * stroke, 0.06 - 0.03 * stroke, -0.12)
		hero.set_ik(Humanoid.ARM_R, at, Vector3(1.0, 0.5, -0.2), w)
		hero.add_rotation(4, Vector3(-6.0 * w, 30.0 * w, 0))
	else:
		var shoulder := hero.bone_position("upper_arm.R")
		var travel := Basis(Vector3.UP, _travel - hero.transform.basis.get_euler().y)
		# up and off to the side: straight ahead would be hidden behind his own back
		var at := shoulder + travel * Vector3(0.36 * s, 0.42 + 0.06 * sin(_gesture_t * 14.0), -0.3)
		hero.set_ik(Humanoid.ARM_R, at, Vector3(1.0, -0.6, 0.3), w)


var _fell_at := Vector3.ZERO ## where he was drawn on the last frame of the fall


## Put the fall on him: trunk where the fall has it, all four limbs by their joints. After the fall it fades into the ride.
func _wear_fall(from: Transform3D, state: int, delta: float) -> Transform3D:
	var world := (_stance.global_transform if _stance.is_inside_tree() else _stance.transform).orthonormalized()
	var stand_at := hero.rest_position(0)
	if state == BAIL:
		var home := world * from * Transform3D(Basis.IDENTITY, stand_at + hero._hips_tgt)
		var ground := skater.global_position
		_faller.floors = _floors(delta)
		_faller.walls = _walls()
		_faller.step(delta, _fall_down, _fall_up, ground, _fall_high, _up, _vec("velocity", Vector3.ZERO), home)
		_fell_at = global_position
	# every frame, not only while he falls: stood up, the frame turns to where he will ride and the fall must not turn with it
	var gone := global_position - _fell_at + _faller.dodge # rolling off, it comes with him; and clear of any pole
	_hero_fly = world.affine_inverse() * Transform3D(Basis(_faller.turn), _faller.at - _faller.turn * stand_at + gone)
	for i in 17:
		_fallen[i] = world.affine_inverse() * (_faller.joints[i] + gone)
	var w := _bail
	var to := from.interpolate_with(_hero_fly, w)
	var inv := to.affine_inverse()
	for i in 17:
		hero._tgt[i] = hero._tgt[i].slerp(_faller.pose[i], w).normalized()
	hero._hips_tgt = hero._hips_tgt.lerp(Vector3.ZERO, w)
	for limb in 4:
		var chain: Array = Humanoid.IK_CHAINS[limb]
		var end := _fallen[chain[2]]
		var bow := _fallen[chain[1]] - (_fallen[chain[0]] + end) * 0.5
		var had := hero._ik_weight[limb]
		var goal := (from * hero._ik_target[limb]).lerp(end, w if had > 0.0 else 1.0)
		var pole := (from.basis * hero._ik_pole[limb].normalized()).lerp(bow.normalized(), w if had > 0.0 else 1.0)
		hero.set_ik(limb, inv * goal, inv.basis * pole, lerpf(had, 1.0, w))
		var rot := _limb_end(chain, limb < 2, world)
		if hero._ik_has_end[limb]:
			rot = (from.basis.get_rotation_quaternion() * hero._ik_end[limb]).slerp(rot, w)
		hero.set_ik_end(limb, inv.basis.get_rotation_quaternion() * rot)
		_foot_goal[limb % 2] = inv * goal if limb < 2 else _foot_goal[limb % 2]
	if state == BAIL:
		for i in 17:
			hero._cur[i] = hero._tgt[i]
			hero._vel[i] = Vector3.ZERO
		_hip_at = Vector3.ZERO
		_hip_v = Vector3.ZERO
		hero._hips_tgt = Vector3.ZERO
	return to


## Shoe or hand at the end of a fallen limb, stance axes: as the pose holds it, flat once it stands on the road.
func _limb_end(chain: Array, leg: bool, world: Transform3D) -> Quaternion:
	var mid: int = chain[1]
	var end: int = chain[2]
	var bent := _faller.turn * _faller.bone_turn(mid) * hero._canon[mid]
	var posed := bent * (hero.rest_position(end) - hero.rest_position(mid)).normalized()
	var really := (_faller.joints[end] - _faller.joints[mid]).normalized()
	var swing := Quaternion(posed, really) if posed.dot(really) > -0.99 else Quaternion.IDENTITY
	var rot := swing * _faller.turn * _faller.bone_turn(end) * hero._canon[end]
	if leg:
		var nose := _faller.turn * Vector3.FORWARD
		var level := Quaternion(Vector3.UP, atan2(-nose.x, -nose.z)) if absf(nose.y) < 0.9 else rot
		var near := 1.0 - smoothstep(0.02, 0.12, (_faller.joints[end] - _faller.base).dot(_up) - hero.ankle_height())
		rot = rot.slerp(level, near * smoothstep(0.45, 0.8, -really.dot(_up)))
	return (world.basis.get_rotation_quaternion().inverse() * rot).normalized()


## Where the pushing foot is in its stride: reaching, planted, or swinging back up. While planted it is
## pinned to a point on the ground, so how long it stays down follows from how fast he rolls.
## Between two pushes he stays down over the board: 1 just after a stroke, gone three seconds later.
func _riding_low() -> float:
	return (1.0 - smoothstep(2.0, 3.2, _since_push)) * (1.0 - _push) * (1.0 - _air) * (1.0 - _idle)


func _track_push(pushing: bool, phase: float, delta: float) -> void:
	# cut off half way (a jump, a brake, a swing) the foot comes home quickly, from where it is
	_push_w = move_toward(_push_w, 1.0 if pushing and _swap_t >= SWAP_TIME else 0.0, delta * (16.0 if pushing else 4.0))
	_pushing = pushing
	if not pushing:
		_planted = false
		return
	if phase < _push_p:
		_planted = false
		_push_free_t = PLANT_AT
		_push_p = 0.0
	var s := 1.0 if _side >= 0.0 else -1.0
	var plant := Vector3(PLANT.x * s, 0.0, PLANT.z)
	if not _planted and _push_p < PLANT_AT and phase >= PLANT_AT:
		_planted = true
		_plant_at = skater.global_transform * plant
		_push_free = plant
	_push_p = phase


func is_push_planted() -> bool:
	return _planted


## Back foot during a push: reach far ahead beside the board, stand still on the road while he rolls past it, trail
## out behind on the toes and swing back up without hurry. Cut off, it comes home from wherever it was.
func _push_foot(deck: Vector3, s: float) -> Vector3:
	if _pushing:
		_foot_last = _stroke_foot(deck, s)
	return _foot_last


## Where the stroke has the foot now.
func _stroke_foot(deck: Vector3, s: float) -> Vector3:
	var t := _push_p
	var plant := Vector3(PLANT.x * s, 0.0, PLANT.z)
	_foot_roll = 0.0
	if t < PLANT_AT:
		# past the mark, then down and already moving back with the road
		var k := smoothstep(0.0, 1.0, t / PLANT_AT)
		var over := sin(k * PI)
		_foot_roll = -0.25 * over
		return deck.lerp(plant, k) + Vector3(0.05 * s, 0.1, -0.14) * over
	if _planted:
		var at := _stance.to_local(_plant_at)
		at = Vector3(at.x, 0.0, at.z)
		# the heel peels off as the leg runs out of length; the ball of the foot stays put
		_foot_roll = 0.8 * smoothstep(0.15, PLANT_END, at.z)
		at.y = 0.075 * sin(_foot_roll)
		_push_free = at
		_push_free_t = t
		if at.z < PLANT_END and t < 0.66:
			return at
		_planted = false
	# toes last: on backward and a little up while the leg straightens out, then the knee brings it through
	var k := clampf((t - _push_free_t) / maxf(1.0 - _push_free_t, 0.05), 0.0, 1.0)
	var trail := sin(minf(k / 0.45, 1.0) * PI * 0.5) * (1.0 - smoothstep(0.3, 0.85, k))
	var home := smoothstep(0.18, 1.0, k)
	_foot_roll = 0.95 * (1.0 - smoothstep(0.25, 0.85, k))
	return _push_free.lerp(deck, home) + Vector3(0.04 * s, 0.1, 0.2) * trail + Vector3(0.03 * s, 0.17, 0.0) * sin(home * PI)


# ---------------------------------------------------------------- held shapes

## Lay a silhouette from FLIP_SHAPES or BALANCE_SHAPES over the pose so far.
func _hold(shape: Dictionary, weight: float, s: float, front_left: bool) -> void:
	var torso: Vector3 = shape.torso
	for i: int in [1, 2]:
		hero.add_rotation(i, Vector3(torso.x, torso.y * s, -torso.z * s) * (0.5 * weight))
	hero.add_rotation(4, Vector3(-torso.x * 0.6 * weight, 0, 0))
	for front: bool in [true, false]:
		var bone := 5 if front == front_left else 11
		hero.add_pose_bone(Humanoid.BONES[bone], shape.front if front else shape.back, weight * 0.88)
		hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(float(shape.fb if front else shape.bb), 0, 0), weight * 0.88)


## The arms of a plain jump, following the arc rather than the clock.
func _float_arms(weight: float, s: float, front_left: bool) -> void:
	if weight < 0.01:
		return
	var up := smoothstep(0.6, 4.5, _vy)
	var down := smoothstep(0.8, 5.5, -_vy)
	var mix := [up, maxf(0.0, 1.0 - up - down), down]
	var keys: Array = AIR_ARMS[_style % AIR_ARMS.size()]
	var arms := {"torso": Vector3.ZERO, "front": _jitter * 0.6, "back": Vector3(-_jitter.y, 0, _jitter.x) * 0.6, "fb": 0.0, "bb": 0.0}
	for k in 3:
		for column: String in ["front", "back", "fb", "bb"]:
			arms[column] += keys[k][column] * float(mix[k])
	_hold(arms, weight, s, front_left)


# ---------------------------------------------------------------- grabs

static func speed_of(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()


## Where the picture is taken from. Without a camera (tests): behind and a little above.
func _find_lens() -> void:
	_eye = Basis(Vector3.UP, _travel) * Vector3(0, 0.25, 1.0)
	_across = Basis(Vector3.UP, _travel) * Vector3.RIGHT
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam and cam.global_position.distance_to(global_position) > 0.5:
		var into := global_basis.inverse()
		_eye = into * (cam.global_position - global_position - global_basis.y * 0.8)
		_across = into * cam.global_basis.x
	_eye = _eye.normalized()
	_across = (_across - _eye * _across.dot(_eye)).normalized()


## The pose for this grab: its own, going over into its tweak, and the other way round in switch.
func _pick_grab(kind: String, delta: float) -> void:
	if kind != "":
		for key: String in GRABS:
			if not key.ends_with("_tweak") and kind.begins_with(key):
				_grab_name = key
	if _grab_name == "" or kind == "" and _grab < 0.005:
		_tweak_w = 0.0
		return
	if _grab < 0.02:
		_tweak_w = 1.0 if kind.ends_with("tweak") else 0.0
	_tweak_w = move_toward(_tweak_w, 1.0 if kind.ends_with("tweak") else (_tweak_w if kind == "" else 0.0), delta * 5.0)
	var pose := _between(GRABS[_grab_name], GRABS[_grab_name + "_tweak"], smoothstep(0.0, 1.0, _tweak_w))
	if _side < 0.0:
		for key: String in pose:
			if pose[key] is Vector3:
				var v: Vector3 = pose[key]
				pose[key] = Vector3(v.x, -v.y, -v.z) if key in ["tilt", "turn", "spine", "chest"] else Vector3(-v.x, v.y, v.z)
	_grab_data = pose


## Where the hand holds, from the middle of the deck.
func _grab_point() -> Vector3:
	var p: Vector3 = _grab_data.point
	p.y = Board.top_y(p.x, p.z) - Board.DECK_Y
	return p


## Deck and rider are one piece now: lifted, tilted as the grab asks, and turned a little further when the lens would see
## the deck end on or edge on. Never more than a rider turns himself, and not while he spins: then every side comes by.
func _grab_board(from: Transform3D, delta: float) -> Transform3D:
	var more: Vector3 = GRAB_HOLD.get(_grab_name, Vector3.ZERO) * Vector3(1.0, _side, _side) * smoothstep(0.12, 0.6, _grab_time) # held on, he presses it further out
	var tilt: Vector3 = (_grab_data.tilt + more) * (PI / 180.0)
	var turned := Basis(Vector3.UP, tilt.y) * Basis(Vector3.RIGHT, tilt.x) * Basis(Vector3.BACK, tilt.z)
	var want := Vector2.ZERO
	var flat := Vector2(turned.z.x, turned.z.z).normalized()
	var toward := Vector2(_eye.x, _eye.z)
	if toward.length() > 0.5:
		toward = toward.normalized()
		var end_on := flat.dot(toward) # 1 or -1: the deck points at the lens
		var way := signf(flat.x * toward.y - flat.y * toward.x)
		if absf(_show_off.x) > 4.0:
			way = signf(_show_off.x) * signf(end_on)
		want.x = SHOW_TURN * smoothstep(0.5, 0.95, absf(end_on)) * (way if way != 0.0 else 1.0) * signf(end_on)
	want.y = SHOW_TIP * (1.0 - smoothstep(0.15, 0.5, absf((Basis(Vector3.UP, deg_to_rad(want.x)) * turned).y.dot(_eye))))
	want *= 1.0 - clampf(absf(_spin_rate) / 160.0, 0.0, 1.0)
	_show_off = want if _grab_time <= delta * 2.0 else _show_off.lerp(want, 1.0 - exp(-7.0 * delta))
	turned = Basis(_across, deg_to_rad(_show_off.y)) * Basis(Vector3.UP, deg_to_rad(_show_off.x)) * turned
	# nobody holds quite still
	turned = turned * Basis.from_euler(Vector3(_n(90.0, 1.1), _n(91.0, 0.9), _n(92.0, 1.3)) * 0.045)
	_grab_deck = Transform3D(turned.orthonormalized(), Vector3(0, Board.DECK_Y + GRAB_LIFT + 0.02 * sin(_grab_time * 6.0), 0))
	return from.orthonormalized().interpolate_with(_grab_deck, _grab)


const SHOW_TURN := 34.0 ## degrees
const SHOW_TIP := 15.0


## Put the grab on him. Hips, back and both arms as the pose has them, shoes by the bolts, fingers round the edge.
func _wear_grab(from: Transform3D, front_left: bool, s: float) -> Transform3D:
	var w := _grab
	var deck := _grab_deck
	var turn: Vector3 = _grab_data.turn * (PI / 180.0)
	var body := deck.basis * Basis(Vector3.UP, turn.y)
	var to := from.interpolate_with(Transform3D(body, deck * (_grab_data.hips as Vector3) - body * hero.rest_position(0)), w)
	var inv := to.affine_inverse()
	hero._tgt[0] = hero._tgt[0].slerp((Basis(Vector3.RIGHT, turn.x) * Basis(Vector3.BACK, turn.z)).get_rotation_quaternion(), w).normalized()
	hero._tgt[1] = hero._tgt[1].slerp(Quaternion.from_euler(_grab_data.spine * (PI / 180.0)), w).normalized()
	var held := smoothstep(0.08, 0.6, _grab_time) # the longer the button, the more he makes of it
	var folds := 0.0 if _grab_name == "method" else -(6.0 + 10.0 * held) # a method arches the other way
	hero._tgt[2] = hero._tgt[2].slerp(Quaternion.from_euler((_grab_data.chest + Vector3(folds, 0, 0)) * (PI / 180.0)), w).normalized()
	hero._hips_tgt = hero._hips_tgt.lerp(Vector3.ZERO, w)
	# eyes on where he is going to land, as far as a neck turns
	var chest := (to.basis * Basis(hero._tgt[0] * hero._tgt[1] * hero._tgt[2])).orthonormalized()
	var gaze := chest.inverse() * (Basis(Vector3.UP, _travel) * Vector3(0, -0.35, -1.0)).normalized()
	var look := Vector2(clampf(asin(clampf(gaze.y, -1.0, 1.0)), -0.6, 0.75), clampf(atan2(-gaze.x, -gaze.z), -1.1, 1.1))
	if gaze.z > 0.6:
		look.y *= 0.4 # behind him: he does not wring his neck for it
	for i: int in [3, 4]:
		var share := 0.4 if i == 3 else 0.6
		hero._tgt[i] = hero._tgt[i].slerp(Quaternion.from_euler(Vector3(look.x, look.y, 0.0) * share), w).normalized()
	# legs: the shoes are on the deck already, the knees go up and out
	var front_leg := Humanoid.LEG_L if front_left else Humanoid.LEG_R
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var at := from * hero._ik_target[limb]
		var way: Vector3 = deck.basis * (_grab_data.knee_f if limb == front_leg else _grab_data.knee_b)
		var pole := (from.basis * hero._ik_pole[limb].normalized()).lerp(way, w)
		var sole := from.basis.get_rotation_quaternion() * hero._ik_end[limb]
		hero.set_ik(limb, inv * at, inv.basis * pole, 1.0)
		hero.set_ik_end(limb, inv.basis.get_rotation_quaternion() * sole)
		_knee_way[limb] = (inv.basis * pole).normalized()
		_foot_goal[limb] = inv * at
	# the hand: fingers round the edge and under it
	var left := (int(_grab_data.hand) > 0) == front_left
	var hand := Humanoid.ARM_L if left else Humanoid.ARM_R
	var point := _grab_point()
	var out := deck.basis * (Vector3(signf(point.x), 0, 0) if absf(point.x) > 0.01 else Vector3(0, 0, signf(point.z)))
	var along := (inv.basis * (-deck.basis.y * 0.9 - out * 0.3)).normalized()
	var palm := inv.basis * (-out * 0.9 + deck.basis.y * 0.3)
	palm = (palm - along * palm.dot(along)).normalized()
	var wrist := inv * (deck * point + out * 0.016) - along * (KNUCKLE - 0.02) - palm * 0.027
	hero.set_ik(hand, wrist, inv.basis * deck.basis * (_grab_data.elbow as Vector3), minf(w * 1.15, 1.0))
	var x := palm if left else -palm
	var rest := hero.skeleton.get_bone_global_rest(hero.skeleton.find_bone("hand.L" if left else "hand.R")).basis.orthonormalized()
	hero.set_ik_end(hand, (Basis(x, along, x.cross(along)) * rest.inverse()).get_rotation_quaternion())
	# the other arm out for balance, giving a little
	var other := Humanoid.ARM_R if left else Humanoid.ARM_L
	var root := hero.bone_position("upper_arm.R" if left else "upper_arm.L")
	var away: Vector3 = _grab_data.free + Vector3(0.03 * _n(93.0, 1.4), 0.045 * _n(94.0, 1.7), 0.03 * _n(95.0, 1.2))
	var high := Vector3(away.x * 0.9, 0.13, away.z * 0.9)
	away = away.lerp(high, 0.55 + 0.45 * held).limit_length(0.5)
	hero.set_ik(other, root + inv.basis * deck.basis * away, inv.basis * deck.basis * (_grab_data.free_elbow as Vector3), w)
	hero._ik_has_end[other] = false
	hero.quickness = lerpf(hero.quickness, 3.2, w)
	hero.damping = lerpf(hero.damping, 1.0, w)
	return to


# ---------------------------------------------------------------- the whole body

## A trick is read from the legs and the back before anything else. The captures and the hand-made poses both held one
## crouch from the pop to the rail to the road, so over whatever they say this sets, moment by moment, how far the knees
## are bent, how far the back is from upright and where the arms are.
##   legs: hip to ankle as a share of the leg (0.95 all but straight, 0.6 knees at a right angle and more)
##   back: degrees off upright. front, back arm: (flex, yaw, lift) as in FLIP_SHAPES
const WALL_STAND := 0.13 ## metres the trucks and all of him stand off the wall he rides
const RAIL_KINDS := {"50-50": "50-50", "nosegrind": "nose", "5-0": "tail", "boardslide": "slide", "rock": "slide", "disaster": "slide",
	"smith": "crook", "feeble": "crook"}
var _air_work := 0.0 ## share of the jump's own body work
var _jumped := false ## he has been properly in the air since he last stood


func _body_work(from: Transform3D, state: int, s: float, front_left: bool) -> void:
	var free := (1.0 - _bail) * (1.0 - smoothstep(0.02, 0.2, _grab)) * (1.0 - _wall) * float(_varial == 0.0)
	if state == AIR and _air_clock > 0.2:
		_jumped = true
	elif state != AIR and state != GROUND or state == GROUND and _land_t > 0.7:
		_jumped = false
	var in_air: bool = state == AIR and skater.get("vert") != true and not (_flip_on and _flip_plant)
	var landing: bool = state == GROUND and _land_t < 0.62 and _jumped
	var weight := 0.0
	if in_air:
		weight = 1.0 - smoothstep(1.3, 1.7, _air_clock) # a big air has styles of its own
		weight *= 1.0 - _dip_size * (1.0 - smoothstep(0.1, 0.24, _pop_t)) # a tap dips under the board first
	elif landing:
		weight = (1.0 - smoothstep(0.42, 0.62, _land_t)) * (1.0 - smoothstep(0.0, 0.2, _num("crouch", 0.0))) * (1.0 - _stumbling())
	_air_work = move_toward(_air_work, weight, _dt * (14.0 if weight > _air_work else 7.0))
	var w := _air_work * free
	if w > 0.005:
		if state == AIR:
			_jump_body(from, w, front_left)
		else:
			# the hand-made landing presses deep by itself, later: once down, less of this is laid over it
			_land_body(from, w * lerpf(1.0, lerpf(0.45, 1.0, _sk_w), smoothstep(0.04, 0.16, _land_t)), front_left)
	if _wall > 0.01:
		_wall_body(from, front_left)


## Up: legs snap straight off the tail. Over the board: knees to the chest, arms wide. The catch: knees give as the deck
## comes back to the shoes. Down: legs open again to meet the road.
func _jump_body(from: Transform3D, w: float, front_left: bool) -> void:
	var pop := (_window(_pop_t, 0.0, 0.09, 0.12, 0.28) if _pop_t < 0.3 else 0.0) * (1.0 - _dip_size)
	var tuck := _window(_flip_p, 0.12, 0.3, 0.68, 0.9) if _flip_on else 0.0
	var caught := _window(_catch_t, 0.0, 0.05, 0.08, 0.22)
	var sink := smoothstep(0.1, 1.0, -_vy / maxf(_takeoff_vy, 1.0))
	var legs := lerpf(lerpf(lerpf(0.74 + 0.07 * sink, 0.62, tuck), 0.66, caught), 0.96, pop)
	var back := lerpf(lerpf(lerpf(26.0 + 6.0 * sin(_air_clock * 8.0), 20.0, tuck), 40.0, caught), 14.0, pop)
	_body_to(from, legs, back + 7.0 * sin(_air_clock * 11.0 + 1.0) * (1.0 - pop) * (1.0 - _sk_w), w)
	# the arms answer the legs: thrown up with the pop, wide over the board (the trick's own shape), down on the catch,
	# then floating up as he waits for the road
	var float_up := (1.0 - tuck) * (1.0 - pop)
	var work := sin(_air_clock * 13.0) * lerpf(1.35, 1.0, _sk_w) # the hand-made build has less going on of its own
	_arm_to(front_left, Vector3(30 + 14.0 * work, 0, 54 + 20.0 * sink - 26.0 * caught), 30.0 - 14.0 * work, w * float_up * 0.55)
	_arm_to(not front_left, Vector3(-28 - 12.0 * work, 0, 62 + 14.0 * sink - 30.0 * caught), 36.0 + 12.0 * work, w * float_up * 0.55)
	_arm_to(front_left, Vector3(54, 0, 60), 22.0, w * pop * 0.45)
	_arm_to(not front_left, Vector3(-28, 0, 66), 28.0, w * pop * 0.45)


## Wheels, ankles, knees, back: deep by 0.13 s, the back a tenth later, held a blink, and up again. Arms out ahead as the counterweight.
func _land_body(from: Transform3D, w: float, front_left: bool) -> void:
	var down := smoothstep(0.0, _sink_time(), _land_t)
	var rise := smoothstep(0.24, 0.58, _land_t)
	var deep := down * (1.0 - rise)
	var legs := lerpf(lerpf(0.8, lerpf(0.6, 0.44, smoothstep(0.35, 1.0, _land_amp)), down), 0.82, rise)
	legs += 0.07 * _window(_land_t, 0.46, 0.58, 0.62, 0.8) # a touch past upright, then he settles
	# the back goes over after the knees have taken it, and comes up after them
	var fold := smoothstep(_sink_time() * 0.7, _sink_time() + 0.15, _land_t) * (1.0 - smoothstep(0.36, 0.64, _land_t))
	var back := lerpf(26.0, lerpf(46.0, 56.0, _heavy()), fold)
	_body_to(from, legs, back, w)
	_arm_to(front_left, Vector3(30, 0, 72).lerp(Vector3(62, 0, 46), deep), 28.0, w * 0.75)
	_arm_to(not front_left, Vector3(-28, 0, 76).lerp(Vector3(4, 0, 60), deep), 42.0, w * 0.75)


## Along a wall the board stands off it and so does he: the front knee out from the concrete and well bent, the back leg
## long, so there is daylight and an outline between him and the wall.
func _wall_body(from: Transform3D, front_left: bool) -> void:
	var w := _wall * (1.0 - _bail)
	var inv := from.basis.inverse()
	var off := inv * Vector3.UP # stance +Y is out of the wall
	var ride := 0.5 + 0.5 * sin(_wall_clock * 8.0)
	hero._hips_tgt += (off * (0.2 + 0.05 * ride) + inv * Vector3(0, 0, 0.11)) * w # out, working, and back over the tail: one knee folds, one leg reaches
	var limb := Humanoid.LEG_L if front_left else Humanoid.LEG_R
	hero._ik_pole[limb] = hero._ik_pole[limb].normalized().lerp((off + inv * Vector3(0, 0, -0.5)).normalized(), 0.8 * w)


## --- Body language for the chase camera ------------------------------------------------------------
## Seen from five metres behind, a few degrees of knee say nothing. So each of these is drawn in the outline:
## how tall he is, which way he leans across the picture, and where both hands are. Stance axes: x across the
## picture (+ right), z back toward the lens.
const REVERT_TIME := 0.55
var drag_hand := Vector3.INF ## world: where the chrome hand is scraping a wall, for the sparks (look/rider_fx.gd)
var _revert_t := 9.0
var _ramp_t := 9.0 ## seconds since the ground last curved under him
var _deep := 0.0 ## pumping: folded on the way in
var _long := 0.0 ## and stretched, arms thrown, on the way out
var _carving := 0.0 ## -1..1, + into a turn to the right of the picture
var _talk_free := 1.0
var _man_w := 0.0
var _talking := 0.0
var _legs_w := 0.0 ## how much of this is on: the hips follow it quickly


func _weight_of(from: float, to: float) -> float:
	return smoothstep(from, to, _impact)


## The whole of him and the board swung sideways and back: a revert.
func _revert_turn(s: float) -> Transform3D:
	var k := smoothstep(0.0, 0.17, _revert_t) * (1.0 - smoothstep(0.22, REVERT_TIME, _revert_t))
	return Transform3D(Basis(Vector3.UP, 1.35 * s * k * (1.0 - _bail)), Vector3.ZERO)


func _body_talk(from: Transform3D, state: int, s: float, front_left: bool, delta: float) -> void:
	_ramp_t += delta
	# a body varial or a grab has the arms to itself, and they are handed back over a fifth of a second, never at once
	_talk_free = move_toward(_talk_free, float(_varial == 0.0), delta * 5.0)
	var free := (1.0 - _bail) * (1.0 - smoothstep(0.02, 0.2, _grab)) * smoothstep(0.0, 1.0, _talk_free) * (1.0 - _skitch)
	var rolling := state == GROUND and _bash_t >= BASH_TIME and _act == ""
	var clear := (1.0 - _push) * (1.0 - _idle) * (1.0 - _skid) * (1.0 - _stumbling())
	var speed := _num("speed", 0.0)
	var up := _vec("up_normal", Vector3.UP).normalized()
	var vy := _vec("velocity", Vector3.ZERO).y
	var slope := 1.0 - up.y
	if _pump > 0.12:
		_ramp_t = 0.0
	var on_ramp := rolling and _ramp_t < 0.45
	var going_in := on_ramp and slope > 0.004 and slope < 0.12 and absf(vy) > 0.3
	var going_out := on_ramp and (absf(vy) > 0.3 and slope >= 0.12 or slope <= 0.004 and _deep > 0.1)
	_deep = move_toward(_deep, float(going_in) * clear, delta * (9.0 if going_in else 6.0))
	_long = move_toward(_long, float(going_out) * clear, delta * (7.0 if going_out else 3.0))
	var into := signf(_raw_lean) * smoothstep(0.12, 0.85, absf(_raw_lean)) * smoothstep(2.0, 5.0, speed) * float(rolling) * clear * (1.0 - _wall)
	_carving = _ease(_carving, into * (1.0 - smoothstep(0.05, 0.3, _crouch)) * float(_land_t > 0.5 and _ramp_t > 0.3), 9.0, delta)

	var landed := float(state == GROUND or state == MANUAL)
	var mid := _weight_of(8.6, 9.6) * (1.0 - _weight_of(10.6, 11.6)) * landed
	var heavy := _weight_of(10.6, 11.6) * landed
	var light := (1.0 - _weight_of(8.6, 9.6)) * _weight_of(2.0, 4.0) * landed
	var t := _land_t
	var revert := _window(_revert_t, 0.0, 0.14, 0.26, REVERT_TIME)
	landed *= 1.0 - revert
	var small_w := light * (1.0 - revert) * _window(t, 0.0, 0.14, 0.18, 0.4)
	var mid_w := mid * (1.0 - revert) * _window(t, 0.0, 0.19, 0.3, 0.66)
	var big_w := heavy * (1.0 - revert) * _window(t, 0.0, 0.2, 0.5, 0.84)
	var shake := heavy * (1.0 - revert) * _window(t, 0.62, 0.74, 0.98, 1.3)
	_man_w = move_toward(_man_w, _manual, delta * 4.5)
	var manual := smoothstep(0.0, 1.0, _man_w) * (1.0 - revert)
	var wall := _wall * smoothstep(0.02, 0.16, _wall_clock)
	drag_hand = global_transform * _stance.transform * (from * hero.bone_position("hand.L")) if wall > 0.6 and _bail < 0.01 else Vector3.INF
	_talking = maxf(maxf(maxf(manual, wall), maxf(absf(_carving), maxf(_deep, _long))), maxf(maxf(small_w, mid_w), maxf(big_w, revert))) * free
	_down_w = 0.0
	if maxf(_talking, shake * free) < 0.005:
		return

	var inv := from.affine_inverse()
	var sky := (Vector3.UP * global_basis).normalized() # up, as the road has it: the rig banks in a turn
	# --- where the hips are, and the back
	var move := Vector3.ZERO
	var nose := _manual_dir < 0.0
	var off := clampf(_balance * 1.3, -1.0, 1.0)
	# corrections grow as it goes, and it is never still: a slow drift under the quick ones
	var work := sin(_time * (6.0 + 3.0 * absf(off))) * (0.12 + 0.22 * absf(off)) + off * 0.55 + sin(_time * 2.3) * 0.26
	if manual > 0.005:
		move += Vector3(off * 0.15 + work * 0.04, (-0.13 if nose else 0.04) - 0.15 * absf(off), -0.2 if nose else 0.15) * manual
		_bend_trunk(from, Vector3.RIGHT, (-0.55 if nose else 0.32) * manual * free)
		_bend_trunk(from, Vector3.BACK, -(off * 0.34 + work * 0.14) * manual * free)
	var c := absf(_carving)
	var side := signf(_carving)
	var hard := smoothstep(0.55, 0.92, c)
	if c > 0.005:
		# on the heels he stays up over his knees, or the hard carve is a man on a chair; on the toes he goes down
		move.y += 0.13 * c if side != s else -0.04 * c - 0.04 * hard
		_bend_trunk(from, Vector3.BACK, -side * 0.17 * c * free)
		_bend_trunk(from, Vector3.UP, -side * 0.55 * c * free) # shoulders first
	move.y += -0.26 * _deep + 0.28 * _long + 0.14 * revert - 0.07 * small_w - 0.17 * mid_w - 0.26 * heavy * (1.0 - revert) * _window(t, 0.0, 0.13, 0.15, 0.8) 
	_bend_trunk(from, Vector3.RIGHT, (-0.55 * _deep + 0.14 * _long + 0.3 * revert) * free)
	# the knees first, the back over them a tenth later
	var after := _window(t, 0.2, 0.48, 0.54, 0.94)
	_bend_trunk(from, Vector3.RIGHT, -after * (0.3 * mid * _window(t, 0.0, 0.19, 0.3, 0.66) + 0.4 * heavy * after) * (1.0 - revert) * free)
	var hips := from * (hero.rest_position(0) + hero._hips_tgt)
	var want := hips + move
	want.y = maxf(want.y, minf(hips.y, Board.DECK_Y + 0.29))
	if wall > 0.005:
		# hung off the wall under his feet: hips out from it and low, so the board rides high beside him
		var hung := Vector3(0, Board.DECK_Y + 0.65, 0.08) + sky * 0.14
		want = want.lerp(hung, wall)
		# chest up off the wall and toward the sky, not lying along it
		var chest := (from.basis * (hero._tgt[0] * (hero.rest_position(3) - hero.rest_position(0)))).normalized()
		var rise := chest.cross((sky + Vector3.UP * 0.15).normalized())
		_bend_trunk(from, rise.normalized(), minf(chest.angle_to((sky + Vector3.UP * 0.15).normalized()), 0.85) * wall * free)
	if wall > 0.005: # knees drawn up toward his chest
		for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
			var knees := (inv.basis * (sky + Vector3.UP * 0.25)).normalized()
			hero._ik_pole[limb] = hero._ik_pole[limb].normalized().slerp(knees, wall * free)
	if c > 0.005: # from the ankles: hips and all go over about the deck, the shoes stay
		var over := -side * 0.2 * c # the rig is banked already: this much more, from the ankles
		var lean := Basis(Vector3.BACK, over)
		var foot := Vector3(0, Board.DECK_Y, 0)
		want = want.lerp(foot + lean * (want - foot), free)
		var turn := from.basis.get_rotation_quaternion()
		hero._tgt[0] = (turn.inverse() * Quaternion(Vector3.BACK, over * free) * turn * hero._tgt[0]).normalized()
	hero._hips_tgt += inv.basis * (want - hips) * free
	# eased: let go of in one tick as he left a manual, the hips jumped a third of a metre
	_legs_w = move_toward(_legs_w, smoothstep(0.0, 0.6, _talking), delta * 5.0)
	_keep_legs(_legs_w if state != AIR else 0.0) # in the air the shoes are on their way up: they pull the hips after them

	# --- the hands. Front arm out toward the nose side of the picture, back arm the other way.
	var front := Humanoid.ARM_L if front_left else Humanoid.ARM_R
	var back := Humanoid.ARM_R if front_left else Humanoid.ARM_L
	var fx := 0.78 * s
	if manual > 0.005:
		var high := 0.4 if nose else 0.08
		var behind := 0.35 if nose else 0.0
		_reach_hand(from, front, Vector3(fx * 1.25, high + work, -0.3 + behind), manual * free)
		_reach_hand(from, back, Vector3(-fx * 1.25, high - work, 0.3 + behind), manual * free)
	if c > 0.005:
		var inner := front if side == s else back
		var outer := back if side == s else front
		var road := Vector3(side * 0.85, 0.0, 0.15)
		road -= sky * (road.dot(sky) - 0.14) # on the road, whatever the rig's bank
		var shoulder := hero.bone_position("upper_arm.L" if inner == Humanoid.ARM_L else "upper_arm.R")
		var low: Vector3 = (from * shoulder + Vector3(side, -0.55, 0.0).normalized() * 0.55).lerp(road, hard)
		_touch(from, inner, low, smoothstep(0.0, 0.8, c) * free)
		_reach_hand(from, outer, Vector3(-side, 0.35 + 0.4 * hard, 0.2), smoothstep(0.0, 0.8, c) * free)
	if _deep > 0.005:
		_reach_hand(from, front, Vector3(fx * 0.8, -0.7, 0.45), _deep * free)
		_reach_hand(from, back, Vector3(-fx * 0.8, -0.7, 0.45), _deep * free)
	if _long > 0.005:
		_reach_hand(from, front, Vector3(fx * 0.75, 0.85, -0.45), _long * free)
		_reach_hand(from, back, Vector3(-fx * 0.75, 0.85, -0.2), _long * free)
	if mid_w > 0.005:
		_reach_hand(from, front, Vector3(fx * 1.25, 0.25, -0.2), mid_w * free)
		_reach_hand(from, back, Vector3(-fx * 1.25, 0.25, 0.2), mid_w * free)
	_down_limb = back if big_w > hard * c else (front if side == s else back)
	_down_w = maxf(big_w, hard * c) * free
	if big_w > 0.005:
		# the back hand slaps down on the road off his toes, the front one is flung high
		var road := Vector3(0.62 * s, 0.0, 0.26)
		road -= sky * (road.dot(sky) - 0.07)
		_touch(from, back, road, big_w * free)
		_reach_hand(from, front, Vector3(-fx * 0.4, 1.0, -0.4), big_w * free)
	if shake > 0.005:
		var jitter := sin(_land_t * 30.0) * 0.45
		_reach_hand(from, front, Vector3(fx, -0.35 + jitter, -0.2), shake * free)
		_reach_hand(from, back, Vector3(-fx, -0.35 - jitter, 0.2), shake * free)
	if revert > 0.005:
		_reach_hand(from, back, Vector3(-fx, -0.25, 0.25), revert * free)
		_reach_hand(from, front, Vector3(fx, 0.45, -0.1), revert * free)
	if wall > 0.005:
		# the chrome hand on the wall, trailing; the other thrown out and up into the open
		var shoulder: Vector3 = from * hero.bone_position("upper_arm.L")
		var touch := Vector3(shoulder.x, 0.02, shoulder.z) + sky * 0.34 + Vector3(0, 0, -0.24 + 0.03 * sin(_time * 23.0))
		_touch(from, Humanoid.ARM_L, touch, wall * (1.0 - _bail))
		_reach_hand(from, Humanoid.ARM_R, Vector3.UP * 0.8 - sky * 0.35 + Vector3(0, 0, 0.7), wall * (1.0 - _bail))


## The shoes stay on the bolts whatever the hips are asked to do: no leg past its length, no knee folded shut.
func _keep_legs(w: float) -> void:
	var long := hero.leg_length()
	for n in 2:
		for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
			var leg := hero.rest_position(8 if limb == Humanoid.LEG_L else 14) + hero._hips_tgt - hero._ik_target[limb]
			var far := leg.length()
			if far > 0.001:
				hero._hips_tgt += leg * (clampf(far, long * 0.47, long * 0.965) / far - 1.0) * w


## An arm out from its shoulder in a direction of the picture. Turned there as a pose and not solved as a reach,
## so the springs take it: a half-weighted reach flipped the hand a metre in one frame.
func _reach_hand(from: Transform3D, limb: int, way: Vector3, w: float) -> void:
	if w < 0.01:
		return
	var bone := 5 if limb == Humanoid.ARM_L else 11
	var chest := from.basis.get_rotation_quaternion() * hero._tgt[0] * hero._tgt[1] * hero._tgt[2]
	var along: Vector3 = hero._canon[bone] * (hero.rest_position(bone + 1) - hero.rest_position(bone))
	# turned from the hanging arm, not from whatever pose is under it: the answer then depends on the direction alone
	var want := chest.inverse() * way.normalized()
	hero._tgt[bone] = hero._tgt[bone].slerp(_arm_turn(bone, along.normalized(), want), minf(w, 1.0))
	hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(18, 0, 0), minf(w, 1.0))


## The turn that points an upper arm that way: out to the side first and from there on. Straight from the hanging
## arm, a hand held high and back was nearly the opposite way, and the arm rolled about itself in a tick.
func _arm_turn(bone: int, along: Vector3, way: Vector3) -> Quaternion:
	var out := Vector3(-1.0 if bone == 5 else 1.0, 0.0, -0.3).normalized()
	if out.dot(way) < -0.95:
		way = (way + Vector3.UP * 0.3).normalized()
	return Quaternion(out, way) * Quaternion(along, out)


## The same, at a spot in the stance: the road, the wall.
func _touch(from: Transform3D, limb: int, at: Vector3, w: float) -> void:
	if w < 0.01:
		return
	var shoulder := from * hero.bone_position("upper_arm.L" if limb == Humanoid.ARM_L else "upper_arm.R")
	_reach_hand(from, limb, at - shoulder, w)


## --- The arms, last word ---------------------------------------------------------------------------
## Every layer above adds to the arms, and added up they came out as two straight poles with flat hands. A skater's
## arms hang close and bent: the bare one back and low, the chrome one forward. So however they were asked to move,
## they keep the way they were going and no further than this: how far off hanging (degrees), how much elbow.
const ARM_CHROME := 68.0
const ARM_BARE := 52.0
const ELBOW_LEAST := 46.0
var _arms_w := 0.0
var _arm_bend: Array[float] = [0.0, 0.0]


func _skater_arms(from: Transform3D, state: int, delta: float) -> void:
	# a grab, a blow, a tow, a fall and anything that is carried have their arms to themselves
	var theirs := _grab > 0.05 or _bash_t < BASH_TIME or state == SKITCH or state == BAIL or _hand_w > 0.01 or _act != "" or _gesture != "" or state == AIR # the flips and grabs shape their own
	_arms_w = move_toward(_arms_w, 0.0 if theirs else 1.0, delta * 5.0)
	var w := _arms_w * (1.0 - _bail)
	if w < 0.01:
		return
	var landing := _window(_land_t, 0.0, 0.18, 0.4, 0.7) * _weight_of(8.6, 9.6)
	# the big moments open them further, bent as ever
	var thrown := maxf(maxf(maxf(_man_w, _window(_revert_t, 0.0, 0.14, 0.3, 0.55)) * 30.0, _long * 36.0), maxf(absf(_carving) * 22.0, landing * 34.0))
	var chest := from.basis.get_rotation_quaternion() * hero._tgt[0] * hero._tgt[1] * hero._tgt[2]
	for left: bool in [true, false]:
		if left and _wall > 0.5: # on the wall
			continue
		var bone := 5 if left else 11
		if _down_w > 0.0 and left == (_down_limb == Humanoid.ARM_L) and state != AIR: # the hand that is going to the road
			w = _arms_w * (1.0 - _bail) * (1.0 - smoothstep(0.1, 0.8, _down_w))
		else:
			w = _arms_w * (1.0 - _bail)
		var along: Vector3 = (hero._canon[bone] * (hero.rest_position(bone + 1) - hero.rest_position(bone))).normalized()
		var way := chest * (hero._tgt[bone] * along)
		var most := deg_to_rad((ARM_CHROME if left else ARM_BARE) + thrown)
		var off := way.angle_to(Vector3.DOWN)
		var soft := most * 0.6 # free below this, then harder and harder to push out
		var to := off if off <= soft else soft + (most - soft) * (1.0 - exp(-(off - soft) / (most - soft)))
		# balancing, one comes up as the other goes down, and they are never still
		var tip := (_balance * 0.6 + sin(_time * 5.5) * 0.27 * (1.0 + absf(_balance))) * maxf(_manual, _grind)
		to = clampf(to + (tip if left else -tip), minf(off, 0.12), most + 0.3)
		var axis := Vector3.DOWN.cross(way)
		if axis.length_squared() > 0.0001:
			way = Vector3.DOWN.rotated(axis.normalized(), to)
		# and never faster than an arm swings, whatever changed underneath
		var side := 0 if left else 1
		var want := (chest.inverse() * way).normalized()
		_arm_way[side] = want if _arm_way[side] == Vector3.ZERO or w < 0.05 else _turn_toward(_arm_way[side], want, minf(1.0, delta * 5.0 / maxf(_arm_way[side].angle_to(want), 0.001)))
		hero._tgt[bone] = hero._tgt[bone].slerp(_arm_turn(bone, along, _arm_way[side]), w)
		var bent := rad_to_deg((hero._tgt[bone + 1] * along).angle_to(along))
		var least := lerpf(ELBOW_LEAST, 28.0, clampf(thrown / 30.0, 0.0, 1.0))
		var elbow := clampf(maxf(bent, least + (8.0 if left else 0.0) + _n(90.0 + bone, 0.7) * 10.0), least, 100.0)
		# the elbow has its own pace too: a change of hold underneath once flung the hand
		_arm_bend[side] = elbow if w < 0.05 or _arm_bend[side] == 0.0 else move_toward(_arm_bend[side], elbow, delta * 160.0)
		hero._tgt[bone + 1] = hero._tgt[bone + 1].slerp(Humanoid.pose_quat(bone + 1, Vector3(_arm_bend[side], 0, 0)), w)
		hero._tgt[bone + 2] = hero._tgt[bone + 2].slerp(Humanoid.pose_quat(bone + 2, Vector3(14.0 + _n(95.0 + bone, 1.3) * 8.0, 0, 0)), w)


var _down_w := 0.0 ## this one hand is reaching for the road, and may straighten to get there
var _down_limb := Humanoid.ARM_R
var _arm_way: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO] ## where each upper arm points, chest axes


## Spine and chest turned by `angle` about a stance axis; the head takes most of it back.
func _bend_trunk(from: Transform3D, axis: Vector3, angle: float) -> void:
	if absf(angle) < 0.005 or not axis.is_normalized():
		return
	var body := from.basis.get_rotation_quaternion() * hero._tgt[0]
	for i: int in [1, 2]:
		hero._tgt[i] = (Quaternion(body.inverse() * axis, angle * 0.5) * hero._tgt[i]).normalized()
		body = body * hero._tgt[i]
	hero._tgt[4] = (Quaternion((body * hero._tgt[3]).inverse() * axis, -angle * 0.65) * hero._tgt[4]).normalized()


## Knees and back to the given measure, the shoes left where they are.
func _body_to(from: Transform3D, legs: float, back: float, w: float) -> void:
	var up := (from.basis.inverse() * Vector3.UP).normalized()
	var long := hero.leg_length()
	var lift := 0.0
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var leg := hero.rest_position(8 if limb == Humanoid.LEG_L else 14) + hero._hips_tgt - hero._ik_target[limb]
		var high := leg.dot(up)
		var aside := (leg - up * high).length()
		lift += 0.5 * (sqrt(maxf(pow(legs * long, 2.0) - aside * aside, pow(0.3 * long, 2.0))) - high)
	hero._hips_tgt += up * lift * w
	var body := from.basis.get_rotation_quaternion() * hero._tgt[0]
	var trunk := _head_from(body, 0.0, Vector3.RIGHT)
	var axis := trunk.cross(Vector3.UP).normalized()
	if not axis.is_normalized():
		return
	var need := clampf(trunk.angle_to(Vector3.UP) - deg_to_rad(back), -0.9, 1.3) * w
	for i: int in [1, 2]:
		hero._tgt[i] = (Quaternion(body.inverse() * axis, need * 0.5) * hero._tgt[i]).normalized()
		body = body * hero._tgt[i]
	hero._tgt[4] = (Quaternion((body * hero._tgt[3]).inverse() * axis, -need * 0.5) * hero._tgt[4]).normalized()


func _arm_to(left: bool, shape: Vector3, elbow: float, w: float) -> void:
	if w < 0.01:
		return
	hero.add_pose_bone("upper_arm.L" if left else "upper_arm.R", shape, minf(w, 1.0))
	hero.add_pose_bone("forearm.L" if left else "forearm.R", Vector3(elbow, 0, 0), minf(w, 1.0))


## Humanoid swings the straps in the world, where at 8 m/s they are left behind flat as planks. So they are carried
## along with him, and only the share of the wind that should show is left in them.
var _strap_at := Vector3.INF
const STRAP_TRAIL := 0.8 ## radians off hanging at full speed


func _carry_straps(delta: float) -> void:
	var at := hero.global_position
	var went := at - _strap_at if _strap_at.is_finite() else Vector3.ZERO
	_strap_at = at
	if went.length_squared() > 4.0:
		return
	var step := clampf(delta, 0.001, 0.033)
	var flat := Vector3(went.x, 0.0, went.z)
	# what gravity gives a link in one step, leaned back by as much as the speed asks
	var wind := -flat.normalized() * 9.8 * step * step * tan(STRAP_TRAIL * clampf(flat.length() / step / 12.0, 0.0, 1.0))
	for strand: Dictionary in hero._strands:
		if (strand.parts as Array).size() > 5:
			continue # the wallet chain is short and heavy enough
		var now: PackedVector3Array = strand.now
		var was: PackedVector3Array = strand.was
		for i in range(1, now.size()):
			now[i] += went + wind * 0.25
			was[i] += went
		strand.now = now
		strand.was = was


func _slim_straps() -> void:
	for strand: Dictionary in hero._strands:
		if (strand.parts as Array).size() > 5:
			continue
		for part: MeshInstance3D in strand.parts:
			(part.mesh as BoxMesh).size.x *= 0.6


# ---------------------------------------------------------------- the rail, the air after it, the flip
# These three have the last word over him: every captured and hand-made layer before them added up to a squat with a
# hand on his shoe for a whole rail, straight arms over a jump, and a board half a metre under hanging feet.

## Per stance on a rail. knees: degrees bent. pitch: degrees his back is over, forward. along: hips toward the tail, metres.
## twist: chest, degrees. front / rear arm: (degrees off hanging, degrees forward of straight out, degrees of elbow).
const ON_RAIL := {
	"50-50": {"knees": 83.0, "pitch": 29.0, "along": 0.0, "twist": 0.0, "front": Vector3(46, 30, 40), "rear": Vector3(72, -28, 50)},
	"tail": {"knees": 84.0, "pitch": 26.0, "along": 0.12, "twist": -30.0, "front": Vector3(94, 30, 34), "rear": Vector3(36, -30, 54)},
	"nose": {"knees": 85.0, "pitch": 35.0, "along": 0.0, "twist": 24.0, "front": Vector3(34, 50, 56), "rear": Vector3(98, -30, 32)},
	"slide": {"knees": 84.0, "pitch": 26.0, "along": 0.0, "twist": 0.0, "front": Vector3(84, 6, 34), "rear": Vector3(64, -10, 56)},
	"crook": {"knees": 87.0, "pitch": 33.0, "along": 0.05, "twist": 38.0, "front": Vector3(38, 60, 58), "rear": Vector3(88, 6, 36)},
}
const RAIL_ROLL := 0.26 ## radians his back goes over to a side at the most
const RAIL_HUNG := 0.34 ## and his hips off the line of the shoes, as a slope (19 degrees)
const RAIL_IN := 0.14 ## seconds from the pose he came in with to the one he rides the rail in
var _grind_w := 0.0
var _off_t := 9.0 ## seconds since he left a rail
var _on: Dictionary = {}
var _face := 0.0 ## the way his arms take his chest to point: a little behind his shoulders
var _air_w := 0.0
var _flip_w := 0.0
var _flip_low := 0.0 ## metres the turning deck hangs lower for having one end up


## His chest's heading, flat, stance axes, followed late: the arms trail the turn of the shoulders.
func _trail_face(from: Transform3D, rate: float, fresh: bool, delta: float) -> Vector3:
	var chest := from.basis.get_rotation_quaternion() * hero._tgt[0] * hero._tgt[1] * hero._tgt[2]
	var ahead := chest * Vector3.FORWARD
	var yaw := atan2(-ahead.x, -ahead.z)
	# (his node turned half round under him is no turn of his shoulders)
	_face = yaw if fresh or _turned_t < 0.1 else lerp_angle(_face, yaw, 1.0 - exp(-rate * delta))
	return Vector3(-sin(_face), 0.0, -cos(_face))


## One arm by where it points: `lift` degrees off hanging, `ahead` degrees from straight out to the side toward the front,
## first of the upper arm and then of the forearm.
func _arm_point(from: Transform3D, left: bool, face: Vector3, at: Vector4, w: float) -> void:
	var bone := 5 if left else 11
	var out := face.cross(Vector3.UP) * (-1.0 if left else 1.0)
	var chest := (from.basis.get_rotation_quaternion() * hero._tgt[0] * hero._tgt[1] * hero._tgt[2]).normalized()
	var way := func(lift: float, ahead: float) -> Vector3:
		var flat := out * cos(deg_to_rad(ahead)) + face * sin(deg_to_rad(ahead))
		return (flat * sin(deg_to_rad(lift)) + Vector3.DOWN * cos(deg_to_rad(lift))).normalized()
	_arm_along(left, chest, way.call(at.x, at.y), way.call(at.z, at.w), w)


## The same by two directions in the stance: where the upper arm goes and where the forearm does.
func _arm_along(left: bool, chest: Quaternion, upper_way: Vector3, fore_way: Vector3, w: float) -> void:
	var bone := 5 if left else 11
	var upper_along: Vector3 = (hero._canon[bone] * (hero.rest_position(bone + 1) - hero.rest_position(bone))).normalized()
	var fore_along: Vector3 = (hero._canon[bone + 1] * (hero.rest_position(bone + 2) - hero.rest_position(bone + 1))).normalized()
	var upper := _arm_turn(bone, upper_along, chest.inverse() * upper_way)
	var shown := hero._tgt[bone].slerp(upper, w).normalized()
	var fore := Quaternion(fore_along, (chest * upper).inverse() * fore_way)
	hero._tgt[bone] = shown
	hero._tgt[bone + 1] = hero._tgt[bone + 1].slerp(fore, w).normalized()
	hero._tgt[bone + 2] = hero._tgt[bone + 2].slerp(Humanoid.pose_quat(bone + 2, Vector3(12.0 + _n(95.0 + bone, 1.3) * 8.0, 0, 0)), w)


## One arm on a rail: out `lift` degrees off hanging and `ahead` of straight out, the elbow bent `elbow` degrees,
## the forearm folding forward and up.
func _arm_bent(from: Transform3D, left: bool, face: Vector3, at: Vector3, w: float) -> void:
	var out := face.cross(Vector3.UP) * (-1.0 if left else 1.0)
	var flat := out * cos(deg_to_rad(at.y)) + face * sin(deg_to_rad(at.y))
	var upper := (flat * sin(deg_to_rad(at.x)) + Vector3.DOWN * cos(deg_to_rad(at.x))).normalized()
	var fold := upper.cross((face * 0.8 + Vector3.UP * 0.6).normalized())
	if fold.length_squared() < 0.0001:
		fold = upper.cross(Vector3.UP)
	var chest := (from.basis.get_rotation_quaternion() * hero._tgt[0] * hero._tgt[1] * hero._tgt[2]).normalized()
	_arm_along(left, chest, upper, upper.rotated(fold.normalized(), deg_to_rad(at.z)), w)


## Turn two bones of a chain, `lower` of the way by the first, so that everything from the first one up is turned by `by` (stance axes).
func _turn_pair(chain: Array[Quaternion], under: Quaternion, first: int, by: Quaternion, lower: float = 0.5) -> void:
	for i: int in [first, first + 1]:
		var part := Quaternion.IDENTITY.slerp(by, lower if i == first else 1.0 - lower)
		var base := under
		for k in range(1, i):
			base = base * chain[k]
		chain[i] = (base.inverse() * part * base * chain[i]).normalized()


## Trunk on a rail, from the hips up: hips level over the board as they face; hips to head aimed `pitch` degrees over,
## forward, toward the front foot and out over the rail, and `roll` radians to a side of the line of travel; the chest
## twisted `twist`; the eyes on down the rail.
func _trunk_to(from: Transform3D, pitch: float, twist: float, roll: float, go: Vector3, w: float) -> void:
	var facing := from.basis.get_rotation_quaternion()
	var hips := (facing * hero._tgt[0]).normalized()
	var tipped := hips * Vector3.UP
	if tipped.dot(Vector3.UP) > -0.9:
		hips = Quaternion.IDENTITY.slerp(Quaternion(tipped, Vector3.UP), 0.8) * hips
	hips = Quaternion(go, roll * 0.7) * hips # to a side from the pelvis up: a back bent sideways alone reads as a stumble
	var mine: Array[Quaternion] = [(facing.inverse() * hips).normalized()]
	for i: int in [1, 2]:
		mine.append(Humanoid.pose_quat(i, Vector3(-pitch * 0.5, twist * 0.5, 0)))
	mine.append(Humanoid.pose_quat(3, Vector3(pitch * 0.3, 0, 0)))
	mine.append(Humanoid.pose_quat(4, Vector3(pitch * 0.3 - 6.0, 0, 0)))
	for n in 2:
		var turn := hips
		var trunk := hips * (hero.rest_position(1) - hero.rest_position(0))
		for i: int in [1, 2, 3]:
			turn = turn * mine[i]
			trunk += turn * (hero.rest_position(i + 1) - hero.rest_position(i))
		var front := (hips * mine[1] * mine[2]) * Vector3.FORWARD
		var ahead := (go + Vector3(front.x, 0.0, front.z).normalized() * 0.4).normalized()
		var want := (Vector3.UP * cos(deg_to_rad(pitch)) + ahead * sin(deg_to_rad(pitch))).rotated(go, roll)
		# however far it is to the side, by the needle, the curve or the way he faces, it is no further than this
		var right := go.cross(Vector3.UP)
		var aside := want.dot(right)
		want += right * (clampf(aside, -tan(RAIL_ROLL) * want.y, tan(RAIL_ROLL) * want.y) - aside)
		_turn_pair(mine, hips, 1, Quaternion(trunk.normalized(), want.normalized()), 0.7)
		# the eyes: down the rail, as far as a neck goes
		var chest := hips * mine[1] * mine[2]
		var eyes := chest * mine[3] * mine[4] * Vector3.FORWARD
		var breast := chest * Vector3.FORWARD
		var off := clampf(wrapf(atan2(-go.x, -go.z) - atan2(-breast.x, -breast.z), -PI, PI), -1.3, 1.3)
		var look := Vector3(breast.x, 0.0, breast.z).normalized().rotated(Vector3.UP, off)
		_turn_pair(mine, hips, 3, Quaternion(eyes.normalized(), (look + Vector3.DOWN * 0.45).normalized()))
	for i in 5:
		hero._tgt[i] = hero._tgt[i].slerp(mine[i], w).normalized()


## Hips up or down until the legs are `legs` of their length, hip to ankle, with the hip joints where the hips really face
## (_body_to takes them square, which on a turned stance left the knees far deeper than asked).
func _squat(from: Transform3D, legs: float, w: float) -> void:
	var up := (from.basis.inverse() * Vector3.UP).normalized()
	var want := legs * hero.leg_length()
	var lift := 0.0
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var thigh := 8 if limb == Humanoid.LEG_L else 14
		var leg := hero.rest_position(0) + hero._hips_tgt + hero._tgt[0] * (hero.rest_position(thigh) - hero.rest_position(0)) - hero._ik_target[limb]
		var high := leg.dot(up)
		lift += 0.5 * (sqrt(maxf(want * want - (leg - up * high).length_squared(), pow(0.3 * hero.leg_length(), 2.0))) - high)
	hero._hips_tgt += up * lift * w


## A rail: stood on bent legs, arms out and free, working the whole time. Speed, the rail's curve and the needle drive it.
func _on_the_rail(from: Transform3D, state: int, s: float, front_left: bool, delta: float) -> void:
	var kind := _str("grind_kind") if state == GRIND else ""
	var on: bool = RAIL_KINDS.has(kind) and _lip < 0.5 and _bail < 0.01 and _grab < 0.05
	_off_t = 0.0 if state == GRIND else _off_t + delta
	var fresh := _grind_w <= 0.0
	_grind_w = move_toward(_grind_w, 1.0 if on else 0.0, delta / RAIL_IN)
	if on:
		var goal: Dictionary = ON_RAIL[RAIL_KINDS[kind]]
		_on = goal.duplicate() if fresh or _on.is_empty() else _between(_on, goal, 1.0 - exp(-12.0 * delta))
	var w := smoothstep(0.0, 1.0, _grind_w)
	if state == AIR:
		w *= 1.0 - smoothstep(0.0, 0.1, _off_t)
	if w < 0.005 or _on.is_empty():
		return
	var speed := smoothstep(4.0, 13.0, speed_of(_vec("velocity", Vector3.ZERO)))
	var save := _saving() * _save_dir
	# the trucks land: down in the knees, up a little past where he rides, and there within a third of a second
	var dip := _window(_touch_t, 0.0, 0.07, 0.09, 0.2) - 0.25 * _window(_touch_t, 0.17, 0.24, 0.26, 0.35)
	var calm := smoothstep(0.3, 0.55, _touch_t) # nothing else works his knees until that is over
	var leaving := maxf(1.0 - smoothstep(0.1, 0.45, _rail_left()), smoothstep(0.0, 0.25, _num("crouch", 0.0)))
	var held := _hold_w if _hold_n >= 0 else 0.0
	var sink := float(_hold_now.sink) * held
	var pump := sin(_work_t * 3.7)
	var trail := sin(_work_t * 3.7 - 1.1)
	var slow := sin(_work_t * 0.9)
	var go := _rail_way()

	var work := 23.0 * pump * (1.0 + 1.2 * absf(_balance)) + 11.0 * slow + 90.0 * (sink - 0.05 * held) + 6.0 * (absf(_rock_late) - 0.6)
	var knees: float = float(_on.knees) + 13.0 * absf(_balance) + 8.0 * absf(_bend) + 10.0 * (speed - 0.7) + work * calm + 10.0 * leaving
	knees = 88.0 + 26.0 * tanh((knees - 88.0) / 26.0) + 22.0 * dip # never pressed flat against a limit, or the pumping stops there
	var pitch: float = float(_on.pitch) + (4.0 * trail + 3.0 * slow - float((_hold_now.torso as Vector3).x) * 0.2 * held) * calm + 6.0 * dip + 4.0 * leaving + 3.0 * absf(_balance)
	pitch = clampf(pitch, float(_on.pitch) - 7.0, float(_on.pitch) + 9.0)
	var twist: float = (float(_on.twist) + 12.0 * (1.0 + 1.5 * absf(_balance)) * _nw(54.0, 0.8) + 10.0 * _sway.z + float((_hold_now.torso as Vector3).y) * 0.35 * held) * _side
	var roll := clampf(-_rock * 0.06 - _bend * 0.27 + _balance * 0.09 + save * 0.07, -RAIL_ROLL, RAIL_ROLL)
	# a blow from the rail: the legs ride on as they were, the back and the chrome arm are the punch's
	var punch := _window(_bash_t, 0.0, 0.08, BASH_TIME - 0.2, BASH_TIME) if _bash_t < BASH_TIME else 0.0
	_trunk_to(from, pitch, twist, roll, go, w)
	if punch > 0.0: # the shoulders still go round with the fist, over a back that stays forward
		for i: int in [1, 2]:
			hero.add_rotation(i, Vector3(_punch.x * 0.2, _punch.y * 0.36, 0) * punch * w)
	var right := from.basis.inverse() * go.cross(Vector3.UP)
	hero._hips_tgt += right * -_bend * 0.07 * w # hung into the curve, from the ankles
	hero._hips_tgt += from.basis.inverse() * Vector3(0.0, 0.0, float(_on.along)) * w
	var legs := cos(deg_to_rad(knees) * 0.5)
	_squat(from, legs, w)
	# from the ankles and the hips, and no further: past that he looks to be going over backwards
	var over := hero.rest_position(0) + hero._hips_tgt - (hero._ik_target[Humanoid.LEG_L] + hero._ik_target[Humanoid.LEG_R]) * 0.5
	var most := RAIL_HUNG * maxf(over.dot(from.basis.inverse() * Vector3.UP), 0.0)
	var aside := over.dot(right)
	if absf(aside) > most:
		hero._hips_tgt -= right * (aside - clampf(aside, -most, most)) * w
		_squat(from, legs, w)

	# one arm up as the other goes down, each a little late and never in step
	var face := _trail_face(from, 9.0, fresh, delta)
	var tip := 26.0 * _balance + 14.0 * _rock_late + 18.0 * save
	var worry := 0.3 + 2.9 * absf(_balance)
	for front: bool in [true, false]:
		var at: Vector3 = _on.front if front else _on.rear
		var side := 1.0 if front else -1.0
		var c := 61.0 if front else 65.0
		var shape: Vector3 = _hold_now.front if front else _hold_now.back
		at.x += side * tip + 9.0 * worry * _nw(c, 1.4) + (shape.z - 62.0) * 0.35 * held - _bend * 14.0 * side - 14.0 * dip
		at.y += 14.0 * worry * _nw(c + 1.0, 1.0) + (shape.x - 10.0) * 0.3 * held + 8.0 * trail * side
		at.z += 10.0 * _nw(c + 2.0, 1.7) - side * tip * 0.3
		at = at.lerp(Vector3(40, -35, 44) if front else Vector3(50, -55, 40), leaving)
		# free and out, never down by his hip, the elbow neither locked nor shut
		at.x = clampf(at.x, 34.0, 104.0)
		at.z = clampf(at.z, 33.0, 57.0)
		_arm_bent(from, front == front_left, face, at, w * (1.0 - punch if front == front_left else 1.0))


## A plain jump, and the air off a rail: a pop and a stretch off the steel, then knees up under him and elbows in.
func _in_the_air(from: Transform3D, state: int, delta: float) -> void:
	var plain: bool = state == AIR and _bail < 0.01 and not _flip_on and _str("flip_kind") == "" and _str("grab_kind") == "" and _varial == 0.0 \
			and skater.get("vert") != true and not _acid and _bash_t >= BASH_TIME and _act == ""
	var since := minf(_off_t, _pop_t)
	var goal := 0.0
	if plain:
		goal = smoothstep(0.1, 0.24, since) * (1.0 - smoothstep(0.9, 1.3, _air_clock)) * (1.0 - _grab)
	_air_w = move_toward(_air_w, goal, delta * (7.0 if goal > _air_w else 9.0))
	var stretch := 1.0 - smoothstep(0.1, 0.24, _off_t) if state == AIR and plain else 0.0
	if stretch > 0.005:
		_body_to(from, 0.93, 14.0, stretch)
		_squat(from, 0.93, stretch)
	var w := smoothstep(0.0, 1.0, _air_w) * (1.0 - _bail)
	if w < 0.005 or state == BAIL:
		return
	var face := _trail_face(from, 8.0, false, delta)
	var knees := w * (1.0 - smoothstep(2.6, 5.2, -_vy)) # the legs go down for the road, the elbows stay in to the end
	_body_to(from, 0.62, 34.0, knees)
	_squat(from, 0.61 + 0.03 * sin(_air_clock * 9.0), knees)
	# never the same two jumps running, and no hand out further than the elbow is bent
	var own := sin(float(_line) * 2.4)
	var other := cos(float(_line) * 1.7)
	var rise := clampf(_vy / 5.0, -1.0, 1.0)
	_arm_point(from, true, face, Vector4(46.0 + 12.0 * own + 8.0 * rise, 30.0 + 18.0 * other, 82.0 + 10.0 * own, 68.0), w)
	_arm_point(from, false, face, Vector4(50.0 - 12.0 * own - 8.0 * rise, -28.0 + 16.0 * own, 74.0 - 8.0 * other, 8.0 + 20.0 * other), w)


## Through a flip: knees up, the board close under them, front foot flicks and catches first and then the back one, and
## arms that trail the shoulders, bent, never both straight out.
func _over_a_flip(from: Transform3D, state: int, front_left: bool, delta: float) -> void:
	var on: bool = state == AIR and _flip_on and not _flip_plant and _flip_shape != FLIP_SHAPES.diamond_drop and _grab < 0.2 and _bail < 0.01 and _varial == 0.0 and skater.get("vert") != true
	var p := _flip_p
	_flip_w = move_toward(_flip_w, _window(p, 0.03, 0.16, 0.93, 1.02) if on else 0.0, delta * (9.0 if state == AIR else 30.0))
	var w := _flip_w
	if w < 0.005:
		return
	var inv := from.affine_inverse()
	var deck := board.transform * Vector3(0, Board.DECK_Y, 0)
	# one end up, it hangs that much lower: nose and tail are never in his shins
	_flip_low = _ease(_flip_low, 0.56 * absf(board.transform.basis.z.y), 10.0, delta)
	var high := Board.DECK_Y + 0.05 + 0.17 * _window(p, 0.04, 0.34, 0.6, 0.94) - _flip_low
	var filmed := w * _sk_w # the deck and the shoes: only where a skater was filmed. The hand-made flip has no knees to spare
	var raise := maxf(high - deck.y, 0.0) * filmed # only ever drawn up to him: pushed down, his legs went out straight
	board.position.y += raise
	deck.y += raise
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var front := (limb == Humanoid.LEG_L) == front_left
		var apart := 0.195 # (daylight under a board that is upside down is this less its own thickness)
		var gap := apart * _window(p, 0.08, 0.26, 0.56, 0.76) if front else (apart + 0.025) * _window(p, 0.1, 0.3, 0.68, 0.9)
		var foot: Vector3 = from * hero._ik_target[limb]
		foot.y += raise # the shoes go wherever the deck is taken
		# over a deck level enough to stand on, each shoe to its own place on it; over one on its side, just above its middle
		var local := board.transform.affine_inverse() * foot
		var caught := smoothstep(0.68, 0.84, p) # and by the catch it is inside the edges
		local.x = lerpf(local.x, clampf(local.x, -0.15, 0.15), caught)
		local.z = lerpf(local.z, clampf(local.z, -0.32, 0.32), caught)
		var on_it := board.transform * Vector3(local.x, Board.DECK_Y + gap + hero.ankle_height(), local.z)
		var under: float = (board.transform * Vector3(0, Board.DECK_Y, clampf(local.z, -0.3, 0.3))).y # an end that is up counts
		var over_it := Vector3(foot.x, maxf(deck.y, under) + gap + hero.ankle_height(), foot.z)
		foot = foot.lerp(over_it.lerp(on_it, caught * smoothstep(0.6, 0.9, board.transform.basis.y.y)), filmed)
		hero._ik_target[limb] = inv * foot
		_foot_goal[limb] = inv * foot
	var knees := filmed * smoothstep(0.2, 0.34, p) * (1.0 - smoothstep(0.66, 0.9, p)) * float(state == AIR)
	_body_to(from, 0.59, 26.0, knees)
	_squat(from, 0.59, knees)
	var face := _trail_face(from, 6.0, false, delta)
	var first := _window(p, 0.02, 0.22, 0.3, 0.62) # thrown with the flick
	var then := _window(p, 0.22, 0.48, 0.56, 0.92) # and the other after it
	var shake := sin(p * 13.0)
	var arms := w * (1.0 - _sk_own)
	_arm_point(from, front_left, face, Vector4(38.0 + 36.0 * first - 8.0 * then + 6.0 * shake, 48.0 - 34.0 * then, 78.0 + 20.0 * first, 74.0 - 16.0 * then), arms)
	_arm_point(from, not front_left, face, Vector4(34.0 + 40.0 * then - 6.0 * shake, -46.0 + 26.0 * first - 8.0 * then, 62.0 + 30.0 * then, -8.0 + 34.0 * first), arms)


# ---------------------------------------------------------------- balance

## 1 at the height of a correction, 0 between them.
func _saving() -> float:
	return _window(_save_t, 0.0, 0.15, 0.19, 0.6) * _save_size if _save_t < 0.6 else 0.0


func _nw(channel: float, rate: float) -> float:
	return clampf(_noise.get_noise_2d(_work_t * rate, channel * 17.3) * 1.9, -1.0, 1.0)


## Sideways pull of the rail's curve just ahead, as a share of his weight.
func _rail_bend(speed: float) -> float:
	var rail := skater.get("rail") as Rail
	if rail == null:
		return 0.0
	var way := 1.0 if _num("grind_dir", 1.0) > 0.0 else -1.0
	var d := _num("_rail_d", 0.0)
	var near := rail.tangent(rail.wrap_dist(d) if rail.closed else clampf(d, 0.0, rail.length)) * way
	var far := rail.tangent(rail.wrap_dist(d + way * 1.2) if rail.closed else clampf(d + way * 1.2, 0.0, rail.length)) * way
	var turned := wrapf(atan2(-far.x, -far.z) - atan2(-near.x, -near.z), -PI, PI)
	return clampf(turned / 1.2 * speed * speed / 9.8, -1.0, 1.0)


## The never-ending small work of staying on. It gets busier and bigger with the balance meter, and every
## joint in the rail asks for a little of it.
func _find_balance(state: int, speed: float, delta: float) -> void:
	_save_t += delta
	var worry := absf(_balance)
	var size := 0.6 + 1.4 * worry
	_work_t += delta * (0.9 + clampf(speed / 10.0, 0.0, 1.3))
	_sway = Vector3(_nw(50.0, 0.8) * 0.7 + _nw(51.0, 2.2) * 0.5, _nw(52.0, 0.9) * 0.8 + _nw(53.0, 2.6) * 0.4, _nw(54.0, 0.6) * 0.8 + _nw(55.0, 1.7) * 0.4) * size
	_bend = _ease(_bend, _rail_bend(speed) if state == GRIND else 0.0, 9.0, delta)
	# over the rail and back, the whole time: quicker with speed, quicker and wider as the balance runs out
	if state == GRIND:
		if _rock_w < 0.02:
			_rock_p = PI if _str("grind_kind") in ["5-0", "smith", "nosegrind", "boardslide"] else 0.0 # each trick tips him its own way first
		_rock_p += delta * TAU * (1.2 + 0.35 * clampf(speed / 12.0, 0.0, 1.0) + 0.9 * worry + 0.2 * _nw(58.0, 0.5))
	_rock_w = _ease(_rock_w, (0.8 + 0.6 * worry) * (1.0 - _lip) if state == GRIND else 0.0, 7.0, delta)
	_rock = sin(_rock_p) * _rock_w
	_rock_late = sin(_rock_p - 0.9) * _rock_w
	if state != GRIND and state != MANUAL:
		_save_wait = 0.35
		_joint_left = 2.0
		return
	_save_wait -= delta * (1.0 + 1.5 * worry)
	if _save_wait <= 0.0 and _save_t >= 0.6: # one correction ends before the next begins, or his hands jump
		_save_wait = _save_rng.randf_range(0.8, 1.7)
		_save_t = 0.0
		_save_dir = signf(_balance) if worry > 0.12 else (-_save_dir if _save_rng.randf() < 0.7 else _save_dir)
		_save_size = clampf(0.6 + worry, 0.6, 1.5)
	if state == GRIND and speed > 1.0:
		_joint_left -= speed * delta
		if _joint_left <= 0.0:
			_joint_left = 3.0
			_jolt = 1.0
			_bob_vel -= 0.45
			if _save_t >= 0.6:
				_save_t = 0.0
				_save_size = 0.45
				_save_dir = -_save_dir


## Which of HOLDS he is in, or on his way to. The trick shows its own shape first, then he starts to work.
func _find_hold(state: int, delta: float) -> void:
	if state != GRIND and state != MANUAL or _lip > 0.5:
		_hold_w = move_toward(_hold_w, 0.0, delta * 5.0)
		_hold_n = -1
		_hold_leaving = false
		_hold_wait = 0.42
		return
	_hold_wait -= delta * (1.0 + 1.5 * absf(_balance)) # the nearer the edge, the shorter he can hold anything
	_hold_t += delta
	var leaving := _rail_left() < 0.5
	if leaving and not _hold_leaving:
		_hold_from = _hold_now if _hold_n >= 0 else LEAVING
		_hold_to = LEAVING
		_hold_t = 0.0
		_hold_n = maxi(_hold_n, 0)
	elif not leaving and _hold_wait <= 0.0:
		_hold_from = _hold_now
		var was := _hold_n
		for attempt in 8: # never two of about the same height in a row
			_hold_n = _rng.randi() % HOLDS.size()
			if was < 0 or absf(float(HOLDS[_hold_n].sink) - float(HOLDS[was].sink)) > 0.055:
				break
		_hold_to = HOLDS[_hold_n]
		_hold_t = 0.0
		_hold_wait = _rng.randf_range(0.7, 1.15) # the change itself takes the first half of it
	_hold_leaving = leaving
	_hold_w = move_toward(_hold_w, 1.0 if _hold_n >= 0 else 0.0, delta * (5.0 if leaving else 2.6))
	if _hold_n >= 0:
		_hold_now = _between(_hold_from, _hold_to, smoothstep(0.0, 0.5, _hold_t))


static func _between(a: Dictionary, b: Dictionary, k: float, only_a: bool = false) -> Dictionary:
	var out := {}
	for key: String in (a if only_a else b):
		out[key] = lerp(a[key], b[key], k)
	return out


## Seconds until the rail runs out.
func _rail_left() -> float:
	var rail: Variant = skater.get("rail")
	if int(_num("state", GROUND)) != GRIND or not rail is Object or not is_instance_valid(rail) or (rail as Object).get("closed") == true:
		return 9.0
	var length: Variant = (rail as Object).get("length")
	if length == null:
		return 9.0
	var d := _num("_rail_d", 0.0)
	return (float(length) - d if _num("grind_dir", 1.0) > 0.0 else d) / maxf(_num("_rail_speed", 8.0), 1.0)


func _play_hold(w: float, s: float, front_left: bool) -> void:
	w *= _hold_w
	if w < 0.01:
		return
	var torso: Vector3 = _hold_now.torso
	for i: int in [1, 2]:
		hero.add_rotation(i, Vector3(torso.x, torso.y * s, -torso.z * s) * (0.5 * w))
	hero.add_rotation(4, Vector3(-torso.x * 0.7, (float(_hold_now.look) - torso.y * 0.6) * s, 0) * w)
	for front: bool in [true, false]:
		var bone := 5 if front == front_left else 11
		hero.add_pose_bone(Humanoid.BONES[bone], _hold_now.front if front else _hold_now.back, w * 0.72)
		hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(float(_hold_now.fb if front else _hold_now.bb), 0, 0), w * 0.72)


## A hard landing, the brakes and a stumble each fold him a little, and all at once they laid him flat on his board: from
## outside that was a fall he got up from in three frames. While he rides his head stays up, whatever comes together.
func _stay_up(from: Transform3D, state: int, delta: float) -> void:
	var need := 0.0
	var riding := (state == GROUND or state == MANUAL) and _bail < 0.01 and _air < 0.6 and _hand_w < 0.01 and _planting() == "" # a hand on the board is meant to be down there
	var hips := from * (hero.rest_position(0) + hero._hips_tgt)
	var body := from.basis.get_rotation_quaternion() * hero._tgt[0]
	var trunk := _head_from(body, 0.0, Vector3.RIGHT)
	var axis := trunk.cross(Vector3.UP).normalized()
	if riding and axis.is_normalized():
		while need < 1.4 and hips.y + _head_from(body, need, axis).y < HEAD_UP - 0.1 * need:
			need += 0.05
	_right = _ease(_right, need, 34.0, delta) if riding else move_toward(_right, 0.0, delta * 6.0)
	if _right < 0.005 or not axis.is_normalized():
		return
	for i: int in [1, 2]:
		hero._tgt[i] = (Quaternion(body.inverse() * axis, _right * 0.5) * hero._tgt[i]).normalized()
		body = body * hero._tgt[i]
	hero._hips_tgt.y += 0.1 * _right


## Whatever comes together, a landing and a blow and the brakes, his head goes down or up as fast as a man can and no faster:
## the knees take what is over, for the few frames it lasts. Measured from the skater's own spot, so a drop or a kicker is
## not counted; a fall has its own weight, and put down somewhere else he is simply there.
func _even_head(state: int, delta: float) -> void:
	# from the spot he is drawn at: the body steps up a kerb at once and the drawing follows, which is not his head moving
	var now := (hero.global_transform * hero.bone_position("head") - global_position).dot(_up)
	var from := _head_was
	_head_was = now
	var stood := global_position
	var moved := stood.distance_to(_stood_at)
	_stood_at = stood
	if state == BAIL or from < -90.0 or _act != "" or moved > 60.0 * delta + 0.1 or absf(now - from) > 1.2:
		return
	var over := absf(now - from) - HEAD_RATE * delta
	if over <= 0.0:
		return
	var by := over * signf(from - now)
	hero._hips_off += hero.global_basis.inverse() * _up * by
	hero._hips_tgt = hero._hips_off
	_hip_at = hero._hips_off
	hero.solve(0.0)
	_head_was = now + by


## Out of a manual his hips have further to come back than out of anything else: not all of it in one tick.
func _even_hips(state: int, delta: float) -> void:
	var now := hero.global_transform * hero.bone_position("hips") - global_position
	var by := now - _hips_was
	var most := HIPS_RATE * delta
	_out_of_manual = 0.3 if state == MANUAL else maxf(_out_of_manual - delta, 0.0)
	if state == AIR and _out_of_manual > 0.0 and by.length() > most and by.length() < 1.0:
		var back := by * (1.0 - most / by.length())
		hero._hips_off -= hero.global_basis.inverse() * back
		hero._hips_tgt = hero._hips_off
		_hip_at = hero._hips_off
		hero.solve(0.0)
		now -= back
	_hips_was = now


var _hips_was := Vector3.ZERO
var _out_of_manual := 0.0
const HIPS_RATE := 11.0 ## metres a second


var _head_was := -99.0
var _stood_at := Vector3.ZERO
const HEAD_RATE := 8.5 ## metres a second

const HEAD_UP := 0.93 ## metres over the road, as posed


## From the hips to the head as he is posed now, with his back straightened by so much. Stance axes.
func _head_from(body: Quaternion, by: float, axis: Vector3) -> Vector3:
	var out := body * (hero.rest_position(1) - hero.rest_position(0))
	for i: int in [1, 2, 3]:
		if by > 0.0 and i < 3:
			body = Quaternion(axis, by * 0.5) * body
		body = body * hero._tgt[i]
		out += body * (hero.rest_position(i + 1) - hero.rest_position(i))
	return out


## All of him over the shoes: hung into the curve, tipped the way the meter goes, and lower the faster, the tighter and the
## shakier it gets. The shoes stay where they are, so the knees have to give.
func _ride_out(from: Transform3D, w: float) -> void:
	_touch_t = _touch_t + _dt if on_rail else 0.0 if _grind < 0.01 or int(_num("state", GROUND)) == GRIND else 9.0
	_low_ride = _ease(_low_ride, 0.055 * smoothstep(4.0, 12.0, speed_of(_vec("velocity", Vector3.ZERO))) + 0.08 * absf(_balance) + 0.07 * absf(_bend), 9.0, _dt)
	# he stretches for a rail before he is on it: the knees have something to give when it comes
	hero._hips_tgt.y += 0.11 * _coming * (1.0 - _grind) * (1.0 - _bail)
	if w < 0.01:
		return
	_rock_him(from, _grind * (1.0 - _lip) * (1.0 - _bail))
	var go := _rail_way()
	var axis := -go * (_bend * 0.3 - _balance * 0.17 * _grind) + go.cross(Vector3.UP) * -_balance * 0.17 * _manual
	axis = from.basis.inverse() * axis
	var angle := axis.length() * w
	var hips := hero.rest_position(0) + hero._hips_tgt
	if angle > 0.001:
		var tip := Quaternion(axis.normalized(), angle)
		hero._tgt[0] = (tip * hero._tgt[0]).normalized()
		hero._hips_tgt += (tip * hips - hips) * 0.6
	hero._hips_tgt.y -= _low_ride * w * lerpf(0.25, 1.0, _sk_w)
	# the rail comes up into his knees, his hands go down past them and float up again
	var bite := _window(_touch_t, 0.0, 0.07, 0.1, 0.36) * _grind * (1.0 - _bail)
	if bite > 0.01:
		hero._hips_tgt.y -= 0.17 * bite * lerpf(0.5, 1.0, _sk_w)
		hero.add_rotation(1, Vector3(-15.0 * bite, 0, 0))
		hero.add_rotation(2, Vector3(-7.0 * bite, 0, 0))
		hero.add_rotation(4, Vector3(15.0 * bite, 0, 0))
		_arm(true, 8.0 * bite, 0, -24.0 * bite, 12.0 * bite)
		_arm(false, 8.0 * bite, 0, -24.0 * bite, 12.0 * bite)


var _save_rng := RandomNumberGenerator.new() ## of its own: how often he has to save it does not decide which hold comes next
var _rock_p := 0.0 ## the balancing on a rail: angle, size, and where hips and arms are in it, + to the right of travel
var _rock_w := 0.0
var _rock := 0.0
var _rock_late := 0.0
const ROCK := 0.125 ## metres the hips go over the rail to either side
const ROCK_BOARD := 0.11 ## radians the deck tips under him


## Board and shoes tipped about the line of travel, over the spot that sits on the rail. Stance axes.
func _rock_deck(height: float) -> Transform3D:
	var go := _rail_way()
	var tip := Basis(go, _rock_late * ROCK_BOARD * _grind)
	var on := Vector3.UP * height
	return Transform3D(tip, on - tip * on)


func _rail_way() -> Vector3:
	var go := _vec("velocity", Vector3.ZERO) * global_basis
	go.y = 0.0
	return go.normalized() if go.length() > 0.5 else Vector3.FORWARD


## Hips out over one side of the rail, shoulders and head back over the other, one arm up as the other goes down, a little
## after the hips, and his eyes stay on where the rail goes.
func _rock_him(from: Transform3D, w: float) -> void:
	if w < 0.01 or _rock_w < 0.005:
		return
	var go := (from.basis.inverse() * _rail_way()).normalized()
	var right := go.cross(Vector3.UP).normalized()
	hero._hips_tgt += right * _rock * ROCK * w + Vector3.DOWN * 0.05 * absf(_rock_late) * w
	var turn := hero._tgt[0]
	for i: int in [1, 2, 3]:
		var by: float = [0.17, 0.12, -0.13][i - 1]
		hero._tgt[i] = (Quaternion(turn.inverse() * go, -_rock * by * w).normalized() * hero._tgt[i]).normalized()
		turn = (turn * hero._tgt[i]).normalized()
	var eyes := turn * hero._tgt[4] * Vector3.FORWARD
	var off := wrapf(atan2(-go.x, -go.z) - atan2(-eyes.x, -eyes.z), -PI, PI)
	hero._tgt[4] = (Quaternion(turn.inverse() * Vector3.UP, clampf(off, -0.9, 0.9) * 0.7 * w).normalized() * hero._tgt[4]).normalized()
	var chest := (hero._tgt[0] * hero._tgt[1] * hero._tgt[2]).normalized()
	var busy := w * (1.0 - 0.6 * minf(_saving(), 1.0)) # a save throws his arms about by itself
	for left: bool in [true, false]:
		var i := 5 if left else 11
		# whichever arm is on the right of the rail comes up as the hips go left
		var side := clampf((chest * (Vector3.LEFT if left else Vector3.RIGHT)).dot(right) * 2.5, -1.0, 1.0)
		var up := -side * _rock_late
		var other := -side * sin(_rock_p - 1.5) * _rock_w
		_arm(left, 8.0 * other * busy, 0, 39.0 * up * busy, (10.0 - 18.0 * other) * busy)


var _right := 0.0 ## radians his back straightens to keep his head up while he rides
var _low_ride := 0.0
var _sk_plain := false ## a jump and nothing else
var _touch_t := 9.0 ## seconds since the trucks came down on a rail
var _coming := 0.0 ## 0..1 opened up for the rail he is on his way to
var _coming_kind := ""
var _tweak_now := Vector3.ZERO ## degrees the air style tips the board
var _dt := 0.0


## A flip is work from end to end: shoulders wound up against the flick, let go past it and brought back for the catch, the
## front arm thrown up with the foot and the back one after it, chest down over the knees while the board turns, open again
## to meet it. Everything keeps moving on the clock of the flip, so there is no moment he hangs there in one pose.
func _work_flip(w: float, s: float, front_left: bool) -> void:
	var p := _flip_p
	if _flip_plant:
		w *= 0.2 # a hand or a foot is still busy with the ground
	var way := -signf(_flip_axis.z + _flip_axis.y * 0.5 + 0.01) # the axis is already mirrored in switch
	var wound := _window(p, 0.0, 0.1, 0.11, 0.4) # let go any faster it takes the hands along with a jerk
	var turned := (smoothstep(0.1, 0.8, p) * (1.0 - 0.45 * smoothstep(0.82, 1.0, p)) * (1.4 - 0.3 * clampf(absf(_spin_rate) / 250.0, 0.0, 1.0)) - wound) * way * w * lerpf(1.42, 1.0, _sk_w) # the hand-made stance turns him some of the way back
	var over := _window(p, 0.1, 0.42, 0.46, 0.84) * w
	var caught := _window(p, 0.7, 0.86, 0.9, 1.0) * w
	hero.add_rotation(1, Vector3(-13.0 * over + 5.0 * caught, 17.0 * turned, 0))
	hero.add_rotation(2, Vector3(-8.0 * over - 6.0 * wound * w + 4.0 * caught, 24.0 * turned, 7.0 * s * (over - caught)))
	hero.add_rotation(4, Vector3(-9.0 * over, -34.0 * turned, 0)) # eyes stay on the board
	var first := _window(p, 0.1, 0.38, 0.42, 0.8) * w
	var second := _window(p, 0.3, 0.6, 0.66, 0.98) * w # the arms come after the shoulders
	_arm(front_left, -20.0 * wound * w + 26.0 * first, 0, -34.0 * wound * w + 30.0 * first - 22.0 * caught, 22.0 * wound * w + 26.0 * second)
	_arm(not front_left, 16.0 * wound * w - 30.0 * second, 0, -16.0 * first + 34.0 * second - 14.0 * caught, 30.0 * first - 12.0 * second)


## In the air his arms balance him from the shoulder down, they are not flagpoles: elbows no higher than the shoulders,
## elbows bent, and shoulder, elbow and wrist each at their highest in their own moment, one arm after the other. What the
## pose under it asks for is kept, only pressed together above a line that itself rises and falls with the jump.
func _low_hands(w: float, facing: Quaternion, front_left: bool, delta: float) -> void:
	var reach := 1.0 if _flip_on and (_flip_plant or _flip_shape == FLIP_SHAPES.diamond_drop) else 0.0 # a hand on the ground, or arms thrown wide
	_hands_own = _ease(_hands_own, reach, 10.0, delta)
	_hands_flip = _ease(_hands_flip, 1.0 if _flip_on else 0.0, 12.0, delta)
	w = smoothstep(0.0, 0.75, w) * (1.0 - _hands_own)
	if w < 0.01:
		return
	var rise := clampf(_vec("velocity", Vector3.ZERO).y / maxf(_takeoff_vy, 1.0), -1.0, 1.0)
	var p := lerpf(0.5 - 0.5 * rise, minf(_flip_p, 1.0), _hands_flip)
	var chest := (facing * hero._tgt[0] * hero._tgt[1] * hero._tgt[2]).normalized()
	var bowed := 1.0 - (chest * Vector3.UP).y # folded over, his head is hardly higher than his shoulders
	for left: bool in [true, false]:
		var i := 5 if left else 11
		var after := 0.0 if left == front_left else 0.14
		var top := _window(p, 0.02 + after, 0.32 + after, 0.36 + after, 0.8 + after * 0.6)
		var elbow := _window(p, 0.12 + after, 0.46 + after, 0.5 + after, 0.95)
		var wrist := _window(p, 0.24 + after, 0.6 + after, 0.64 + after, 1.0)
		var out := _over.z * (1.0 - _hands_own) * (0.3 if _family == "tre" or _family_twist == 0.0 else 1.0) # a tre flip is crouched: lower arms # thrown wide over a flip: up to the shoulder, never above it
		var upper := _pressed(chest * hero._tgt[i], lerpf(lerpf(-0.66, lerpf(-0.5, -0.27, _sk_w), top) - 0.3 * bowed, -0.09 - lerpf(0.55, 0.3, _sk_w) * bowed, out), w)
		# round with the shoulders and further than they go: the back arm opens out behind him, the front one comes across
		upper = Quaternion(Vector3.UP, -_side * w * (0.35 + 0.65 * _hands_flip) * 0.75 * (1.0 - 0.75 * clampf(absf(_spin_rate) / 250.0, 0.0, 1.0)) * _window(p, 0.12 + after, 0.5 + after, 0.54 + after, 0.8 + after) * (1.0 - 0.8 * out)) * upper
		var bent := rad_to_deg((upper * Vector3.DOWN).angle_to(upper * hero._tgt[i + 1] * Vector3.DOWN))
		var fore := hero._tgt[i + 1]
		fore = (hero.pose_quat(i + 1, Vector3(maxf(24.0 + 30.0 * elbow - bent, 0.0) * 0.8 * w * (1.0 - 0.8 * out), 0, 0)) * fore).normalized()
		fore = _pressed(upper * fore, lerpf(lerpf(-0.5, 0.18, elbow) - 1.1 * bowed, -0.1 - lerpf(1.0, 0.6, _sk_w) * bowed, out), w)
		var hand := fore * Vector3.DOWN
		if hand.y < -0.05 and Vector2(hand.x, hand.z).length() > 0.05: # nor does it hang off a raised elbow like a wing
			var level := Vector3(hand.x, 0.0, hand.z).normalized() * 0.99 + Vector3.DOWN * 0.1
			fore = Quaternion.IDENTITY.slerp(Quaternion(hand, level.normalized()), 0.75 * elbow * w) * fore
		hero._tgt[i] = (chest.inverse() * upper).normalized()
		hero._tgt[i + 1] = (upper.inverse() * fore).normalized()
		hero.add_rotation(i + 2, Vector3((34.0 * wrist - 14.0 * top) * w, 0, 0))


## A limb's turn with its reach above `line` (sine of the angle over level) pressed to a fifth.
func _pressed(turn: Quaternion, line: float, w: float) -> Quaternion:
	var way := turn * Vector3.DOWN
	var over := way.y - line
	var flat := Vector3(way.x, 0.0, way.z)
	if over <= -0.12 or flat.length() < 0.02:
		return turn
	var soft := over * 0.2 if over > 0.12 else lerpf(over, over * 0.2, smoothstep(-0.12, 0.12, over))
	var y := clampf(line + soft, -0.99, 0.99)
	var to := flat.normalized() * sqrt(1.0 - y * y) + Vector3.UP * y
	return Quaternion.IDENTITY.slerp(Quaternion(way, to), w) * turn


var _hands_own := 0.0
var _hands_flip := 0.0


## Hips go one way, shoulders the other, the high arm trades with the low one and the head stays level.
func _work_balance(w: float, s: float, front_left: bool) -> void:
	var save := _saving() * _save_dir
	# into the curve like a rider in a bend, outside arm up; and the rail's buzz goes through all of him with speed
	var lean := (_sway.x * 11.0 + _balance * 16.0 - save * 17.0) * w
	var buzz := clampf(speed_of(_vec("velocity", Vector3.ZERO)) / 14.0, 0.0, 1.0) * w * _grind
	hero.add_rotation(1, Vector3(_n(80.0, 11.0) * 2.6 * buzz, _bend * 10.0 * w, 0))
	hero.add_rotation(2, Vector3(0, _bend * 12.0 * w, _n(81.0, 10.0) * 2.4 * buzz))
	_arm(true, _n(82.0, 8.0) * 4.0 * buzz, 0, (_n(83.0, 8.0) * 3.5) * buzz - _bend * 26.0 * w)
	_arm(false, _n(84.0, 8.0) * 4.0 * buzz, 0, (_n(85.0, 8.0) * 3.5) * buzz + _bend * 26.0 * w)
	hero.add_rotation(0, Vector3(0, _sway.z * 7.0 * w, lean * 0.35))
	hero.add_rotation(1, Vector3((_sway.y * 7.0 - 9.0 * absf(save)) * w, _sway.z * 9.0 * w, -lean * 0.8))
	hero.add_rotation(2, Vector3(_sway.y * 4.0 * w, (_sway.z * 13.0 + save * 16.0) * w, -lean * 0.6))
	hero.add_rotation(4, Vector3((-_sway.y * 6.0 - 8.0 * absf(save)) * w, (-_sway.z * 14.0 + _nw(56.0, 0.5) * 16.0) * w, lean * 0.8))
	var trade := (_sway.x * 26.0 + _balance * 30.0) * w
	for front: bool in [true, false]:
		var side := 1.0 if front else -1.0
		var c := 57.0 if front else 60.0
		_arm(front == front_left, (_nw(c, 1.3) * 20.0 + save * side * 26.0) * w, _nw(c + 1.0, 0.9) * 14.0 * w,
			(trade * side * s + save * side * s * 46.0 + _nw(c + 2.0, 1.6) * 14.0) * w, (_nw(c + 0.5, 1.1) * 22.0 + 16.0 * absf(save)) * w)


# ---------------------------------------------------------------- stumbles and skids

## 1 just after a saved bad landing, 0 once he has it back.
func _stumbling() -> float:
	return _window(_stumble_t, 0.0, 0.07, 0.42, STUMBLE_TIME) * (1.0 - _bail) * _stumble_w if _stumble_t < STUMBLE_TIME else 0.0


func _flail(off: float, s: float, front_left: bool) -> void:
	var p := _stumble_t * 13.0
	if _stumble_kind == "yaw":
		# thrown sideways, then the other way: both arms go round like a windmill
		var sway := cos(_stumble_t * 7.5) * 30.0 * off
		hero.add_rotation(1, Vector3(-8.0 * off, 0, sway * s))
		hero.add_rotation(2, Vector3(0, 14.0 * sin(p * 0.6) * off, sway * 0.6 * s))
		hero.add_rotation(4, Vector3(0, 0, -sway * 0.9 * s))
		# thrown forward at the waist, caught, and rocked back past upright: he stays on his feet, a fall looks different
		var low := _window(_stumble_t, 0.02, 0.12, 0.2, 0.42) * off
		var back := _window(_stumble_t, 0.26, 0.46, 0.52, 0.85) * off
		hero.add_rotation(1, Vector3(-16.0 * low + 14.0 * back, 0, 0))
		hero.add_rotation(2, Vector3(-9.0 * low + 10.0 * back, 0, 0))
		for left: bool in [true, false]:
			var turn := p if left else p + PI
			var bone := 5 if left else 11
			hero.add_pose_bone(Humanoid.BONES[bone], Vector3(58.0 * cos(turn), 0, 82.0 + 52.0 * sin(turn)), off * 0.92)
			hero.add_pose_bone(Humanoid.BONES[bone + 1], Vector3(16, 0, 0), off * 0.92)
	else:
		# pitched over the nose, arms out ahead to stop the fall, then rocked back upright
		var rock := cos(_stumble_t * 6.5) * off
		hero.add_rotation(1, Vector3(-46.0 * rock, 0, 12.0 * s * off))
		hero.add_rotation(2, Vector3(-18.0 * rock, 0, 0))
		hero.add_rotation(4, Vector3(-14.0 * maxf(rock, 0.0), 0, 0)) # looking for his feet
		_hold({"torso": Vector3.ZERO, "front": Vector3(96.0 * rock, 0, 50), "fb": 14.0, "back": Vector3(20.0 - 60.0 * rock, 0, 112), "bb": 20.0}, off, s, front_left)


## Crooked: the back foot skates off the heel edge, dabs the ground and is dragged back.
## Half caught: the front foot comes up off the deck twice before it sticks.
func _stumble_foot(front: bool, s: float) -> Vector3:
	var k := _stumble_t
	if _stumble_kind == "yaw":
		if front:
			return Vector3.ZERO
		var out := _window(k, 0.05, 0.2, 0.36, 0.66)
		return Vector3(-0.3 * s * out, -0.1 * _window(k, 0.14, 0.24, 0.34, 0.46) + 0.12 * _window(k, 0.42, 0.52, 0.54, 0.66), 0.1 * out)
	if not front:
		return Vector3.ZERO
	var first := _window(k, 0.02, 0.12, 0.24, 0.38)
	var second := _window(k, 0.4, 0.48, 0.54, 0.68)
	return Vector3(-0.3 * s * first - 0.12 * s * second, 0.36 * first + 0.18 * second, -0.14 * first)


## How hard the board is skidding sideways, and which way. Let go only once he has stopped.
func _track_skid(state: int, speed: float, velocity: Vector3, delta: float) -> void:
	# the board straightens as he slows, but he hangs back until it stops
	var across := smoothstep(0.1, 0.42, absf(_num("slide_angle", 0.0))) if state == GROUND else 0.0
	var local := velocity * global_basis
	local.y = 0.0
	if local.length() > 0.6:
		_skid_dir = local.normalized()
	# crouched for a jump he is done with braking: back and ollie together are the start of a boneless
	var loading := _num("crouch", 0.0) > 0.01 or _num("plant_t", 0.0) > 0.0
	var want := 0.0 if loading else across * smoothstep(0.2, 0.9, speed)
	_skid = _ease(_skid, want, 12.0 if want > _skid else 20.0 if loading else 5.0, delta)
	var blow := smoothstep(0.0, 0.05, _bash_t) * (1.0 - smoothstep(0.32, BASH_TIME, _bash_t))
	_blow_w = move_toward(_blow_w, blow, delta * (20.0 if blow > _blow_w else 4.0))
	# he hangs back in the world, not in the frame of his board: that one goes half round in a single tick, he cannot
	var hang := global_basis * _skid_dir * _skid * (1.0 - 0.8 * _blow_w)
	hang.y = 0.0
	_hang = _hang.lerp(hang, 1.0 - exp(-16.0 * delta))
	_hang = _hang.move_toward(hang, 0.4 * delta)
	_hung = _hang * global_basis
	_hung.y = 0.0


var _hang := Vector3.ZERO ## which way he slides, world, as long as he leans against it: 1 at full skid
var _hung := Vector3.ZERO ## the same in stance axes


# ---------------------------------------------------------------- title screen

## Stood for the camera with the board on its tail under his left hand and the other hand at his pocket,
## all his weight on the right leg. Everything that moves stays small enough that any frame is a portrait:
## he breathes, settles, tips the board and lets it back, rolls his shoulders, glances off and returns.
func _present(delta: float) -> void:
	_hip_live = false
	_act = ""
	_show_t += delta
	_stance.rotation.y = 0.0
	global_transform = Transform3D(Basis.looking_at(Vector3(_fwd.x, 0.0, _fwd.z).normalized(), Vector3.UP), global_position)
	var c := fposmod(_show_t, SHOW_LOOP)
	var tip := _window(c, 5.2, 5.9, 6.3, 7.1)
	var shrug := _window(c, 9.0, 9.6, 9.8, 10.6)
	var away := _window(c, 12.2, 12.8, 13.5, 14.2)
	var sway := sin(_time * 0.5) + 0.35 * sin(_time * 0.87 + 1.0)
	var breath := sin(_time * 1.8)
	var settle := 1.0 - smoothstep(0.0, 0.6, _show_t)

	# art to the lens, nose up, leaning a touch into his palm
	var foot_of_it := Vector3(-0.4, 0.0, -0.1)
	var lean := Basis(Vector3.BACK, -0.09 - 0.012 * sway) * Basis(Vector3.RIGHT, 0.05 + 0.1 * tip) * Basis(Vector3.UP, 0.22 + 0.25 * tip)
	var stood := lean * Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)
	var board_tf := Transform3D(stood, foot_of_it - stood * Vector3(0, Board.top_y(0.0, 0.4), Board.HALF_LENGTH))
	board.transform = board_tf
	board.set_deck_roll(0.0)
	board.flare(-0.38) # his own art, lit by the stage and not from inside: it burnt to white
	board.roll(0.0, delta)

	var hero_tf := Transform3D(Basis(Vector3.UP, -0.30 + 0.04 * sin(_time * 0.27)), Vector3.ZERO)
	hero.clear_target()
	hero.add_pose(Poses.IDLE, 1.0)
	# hip up over the standing leg, shoulders tipped the other way, chest open
	hero.add_rotation(0, Vector3(3, 8, 9.0 + sway * 1.0))
	hero.add_rotation(1, Vector3(4.5 + breath * 1.2, -4, -10.0 - sway * 1.1))
	hero.add_rotation(2, Vector3(-1.0 + breath * 1.8 + 4.0 * shrug, -7, -5.0))
	hero.add_rotation(3, Vector3(0, 0, 2))
	_arm(true, 0, 0, 5.0 + breath * 0.8 + 6.0 * shrug, 8.0)
	_arm(false, 0, 0, 5.0 + breath * 0.8 + 6.0 * shrug, 8.0)

	var inv := hero_tf.affine_inverse()
	hero.add_hips(inv.basis * Vector3(0.1 + 0.014 * sway, -0.045 + breath * 0.002 - 0.02 * settle, 0.02))
	var ankle_off := Vector3.UP * hero.ankle_height() + Vector3(0, 0, 0.055)
	for left: bool in [false, true]:
		var foot := Basis(Vector3.UP, 0.4 if left else -0.22)
		var sole := Vector3(-0.155, 0, -0.17) if left else Vector3(0.115, 0, 0.03)
		var limb := Humanoid.LEG_L if left else Humanoid.LEG_R
		var goal := inv * (sole + foot * ankle_off)
		hero.set_ik(limb, goal, inv.basis * (foot * Vector3.FORWARD), 1.0)
		hero.set_ik_end(limb, (inv.basis * foot).get_rotation_quaternion())
		_foot_goal[limb] = goal

	# palm over the nose of the board; the other hand's fingers in the pocket
	var top := inv * (board_tf * Vector3(0, Board.top_y(0.0, -0.4), -Board.HALF_LENGTH))
	_place_hand(true, top + Vector3(0, 0.035, 0.0), Vector3(-0.25, -0.5, -0.83), Vector3(0.1, -0.86, 0.5), 0.55)
	var hip := hero.bone_position("hips")
	_place_hand(false, hip + Vector3(0.185, -0.03 + 0.03 * shrug, -0.075), Vector3(-0.2, -0.95, -0.22), Vector3(-0.9, 0.1, 0.35), 0.35)

	var head := hero.bone_position("head")
	var at_lens := inv * _stance.to_local(lens) - head
	var down := (inv * board_tf.origin) - head
	var aside := at_lens.rotated(Vector3.UP, 0.6)
	var to := at_lens.normalized().lerp(down.normalized(), 0.45 * settle).lerp(aside.normalized(), away * 0.8).normalized()
	var now := hero._delta[4] * Vector3.FORWARD
	var gain := minf(1.0, delta * 11.0)
	_neck.x = clampf(_neck.x + (rad_to_deg(asin(clampf(to.y, -1.0, 1.0)) - asin(clampf(now.y, -1.0, 1.0))) - 2.0) * gain, -45.0, 30.0)
	_neck.y = clampf(_neck.y + rad_to_deg(wrapf(atan2(-to.x, -to.z) - atan2(-now.x, -now.z), -PI, PI)) * gain, -70.0, 70.0)
	hero.add_rotation(3, Vector3(_neck.x * 0.4, _neck.y * 0.4, 0))
	hero.add_rotation(4, Vector3(_neck.x * 0.6, _neck.y * 0.6, 6.0 + 1.8 * sin(_time * 0.4)))
	hero.quickness = 1.6
	hero.damping = 1.0
	hero.transform = hero_tf
	hero.solve(delta)
	_rein_hem()
	_fingers = Vector2(0.55, 0.35)
	_curl()


## Put a hand somewhere: knuckles at `at`, fingers pointing along `along`, palm facing `palm`.
var _knee_way := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
const KNEE_RATE := 13.0 ## radians a second


## A foot kicked up in front of the hip leaves the knee no side to go to, and it once went from one to the other in a
## single picture. It keeps to the way it was, and swings no faster than a knee can.
func _steady_knee(limb: int, goal: Vector3, want: Vector3, delta: float) -> Vector3:
	var leg := (goal - hero.bone_position("thigh.L" if limb == Humanoid.LEG_L else "thigh.R")).normalized()
	var side := want.normalized() - leg * want.normalized().dot(leg)
	var was := _knee_way[limb] - leg * _knee_way[limb].dot(leg)
	if was.length() < 0.05:
		_knee_way[limb] = side.normalized()
		return side.normalized()
	was = was.normalized()
	side = was.lerp(side.normalized(), smoothstep(0.05, 0.4, side.length())).normalized() if side.length() > 0.02 else was
	var by := was.angle_to(side)
	_knee_way[limb] = _turn_toward(was, side, minf(1.0, KNEE_RATE * delta / maxf(by, 0.001)))
	return _knee_way[limb]


## Last word on the legs, after every layer has moved feet and hips: no shoe is drawn closer to the hip than a knee can
## fold, and the knee keeps its side. With the leg doubled up the knee went from one side to the other in one picture.
const FOLD_MOST := 0.44 ## of the leg's length


func _steady_legs(delta: float) -> void:
	if _bail > 0.01 or _grab > 0.05:
		_knee_way[0] = Vector3.ZERO
		_knee_way[1] = Vector3.ZERO
		return
	var short := hero.leg_length() * FOLD_MOST
	for limb: int in [Humanoid.LEG_L, Humanoid.LEG_R]:
		var hip := hero.rest_position(8 if limb == Humanoid.LEG_L else 14) + hero._hips_tgt
		var leg := hero._ik_target[limb] - hip
		# in the air only, and not once a board is turning under him: on the road the shoes belong to the bolts
		if leg.length() < short and _posed_state == AIR and not _flip_on:
			hero._ik_target[limb] = hip + leg.normalized() * short
		hero._ik_pole[limb] = _steady_knee(limb, hero._ik_target[limb], hero._ik_pole[limb], delta)


## What he does when he is doing no trick: loads his legs through a curve, looks into a carve, throws his arms out coming
## off a rail, and standing about shifts his weight, looks round and puts a foot down.
var _pump := 0.0 ## 0..1 how hard the ground under him is turning him: the foot of a ramp, the wall of a bowl
var _pump_up := Vector3.UP
var _off_rail_t := 9.0
var _was_on_rail := false


func _between_tricks(from: Transform3D, state: int, s: float, front_left: bool, delta: float) -> void:
	var grounded := state == GROUND or state == MANUAL
	var up := _vec("up_normal", Vector3.UP).normalized()
	var turning := up.angle_to(_pump_up) / maxf(delta, 0.001)
	_pump_up = up
	_pump = _ease(_pump, clampf(turning * _num("speed", 0.0) / 22.0, 0.0, 1.0) if grounded and turning < 12.0 else 0.0, 9.0, delta)
	_off_rail_t += delta
	if _was_on_rail and state == AIR:
		_off_rail_t = 0.0
	_was_on_rail = state == GRIND
	if _bail > 0.01 or _grab > 0.05:
		return
	var inv := from.basis.inverse()
	if _pump > 0.01: # the knees take the curve and give it back as it runs out
		hero._hips_tgt += inv * Vector3.DOWN * 0.15 * _pump * (1.0 - _long)
		hero.add_rotation(1, Vector3(-9.0 * _pump, 0, 0))
		hero.add_rotation(4, Vector3(9.0 * _pump, 0, 0))
		_arm(true, 8.0 * _pump, 0, 18.0 * _pump, 6.0 * _pump)
		_arm(false, -8.0 * _pump, 0, 18.0 * _pump, 6.0 * _pump)
	if grounded: # the eyes go first: into the turn before the shoulders
		var into := -clampf(_raw_lean, -1.0, 1.0) * (1.0 - _idle) * (1.0 - _push)
		_eyes_in = _ease(_eyes_in, into, 9.0, delta)
	else:
		_eyes_in = _ease(_eyes_in, 0.0, 9.0, delta)
	if absf(_eyes_in) > 0.01:
		hero.add_rotation(3, Vector3(0, 16.0 * _eyes_in, 0))
		hero.add_rotation(4, Vector3(0, 14.0 * _eyes_in, 0))
	var off := _window(_off_rail_t, 0.0, 0.14, 0.4, 0.75) if state == AIR and _str("flip_kind") == "" else 0.0
	_off_w = move_toward(_off_w, off, delta * 8.0)
	if _off_w > 0.01: # knees up under him, one hand ahead and low, the other out behind, working for it
		var wave := sin(_off_rail_t * 13.0)
		_body_to(from, 0.68, 34.0, _off_w * 0.6)
		_arm_to(front_left, Vector3(46.0 + 18.0 * wave, 0, 58.0 + 14.0 * wave), 30.0, _off_w * 0.7)
		_arm_to(not front_left, Vector3(-40.0 + 16.0 * wave, 0, 66.0 - 18.0 * wave), 44.0, _off_w * 0.7)
	_stand_about(from, s, front_left)


var _eyes_in := 0.0
var _off_w := 0.0
const STAND_ROUND := 9.0 ## seconds: shifts, a look each way, a foot down and back


func _stand_about(from: Transform3D, s: float, front_left: bool) -> void:
	var w := _idle * float(_act == "") * (1.0 - _blow())
	if w < 0.01:
		return
	var t := fmod(_still, STAND_ROUND)
	var inv := from.affine_inverse()
	var down := _window(t, 2.6, 3.2, 6.2, 6.8) * w
	# over one leg and then the other, that knee giving, the shoulders staying level
	var shift := lerpf(sin(_still * 1.5), -0.8, down)
	hero._hips_tgt += inv.basis * Vector3(0.03 * shift * s, -0.035 * absf(shift), 0.085 * shift * s) * w
	hero.add_rotation(1, Vector3(0, 0, 6.0 * shift * w))
	hero.add_rotation(2, Vector3(0, 0, -4.0 * shift * w))
	var look := _window(t, 0.6, 1.1, 2.0, 2.6) - _window(t, 4.0, 4.6, 5.4, 6.0)
	hero.add_rotation(3, Vector3(0, 30.0 * look * w, 0))
	hero.add_rotation(4, Vector3(0, 30.0 * look * w, 0))
	hero.add_rotation(2, Vector3(0, 12.0 * look * w, 0))
	if down > 0.001: # the back foot off the board and on the road, toes out
		var limb := Humanoid.LEG_R if front_left else Humanoid.LEG_L
		var road := inv * Vector3(0.29 * s, hero.ankle_height(), 0.2)
		var at := hero._ik_target[limb].lerp(road, down) + inv.basis * Vector3.UP * (0.1 * sin(down * PI))
		hero._ik_target[limb] = at
		_foot_goal[limb] = at


## Fingers round the toe edge of the deck between his feet, the way a boneless is carried.
func _hold_edge(inv: Transform3D, deck: Transform3D, s: float, left: bool, w: float) -> void:
	var limb := Humanoid.ARM_L if left else Humanoid.ARM_R
	var out := deck.basis.x * s
	var edge := deck * Vector3(Board.half_width(0.0) * s, 0.0, 0.0)
	var held := hero._ik_weight[limb]
	var end := hero._ik_end[limb]
	_place_hand(left, inv * (edge - deck.basis.y * 0.02), inv.basis * (-deck.basis.y * 0.9 - out * 0.3), inv.basis * (-out), 1.0)
	hero._ik_weight[limb] = maxf(held, w)
	if held > w:
		hero._ik_end[limb] = end


func _place_hand(left: bool, at: Vector3, along: Vector3, palm: Vector3, _closed: float) -> void:
	var y := along.normalized()
	var face := (palm - y * palm.dot(y)).normalized()
	var limb := Humanoid.ARM_L if left else Humanoid.ARM_R
	hero.set_ik(limb, at - y * KNUCKLE * 0.8 - face * 0.03, Vector3(-0.6 if left else 0.9, -0.2, 0.9), 1.0)
	var x := face if left else -face
	var rest := hero.skeleton.get_bone_global_rest(hero.skeleton.find_bone("hand.L" if left else "hand.R")).basis.orthonormalized()
	hero.set_ik_end(limb, (Basis(x, y, x.cross(y)) * rest.inverse()).get_rotation_quaternion())


# ---------------------------------------------------------------- bash

## How far into a blow he is, 0..1: all of it, the wind-up on the back foot, and the weight going through the front one.
func _blow() -> float:
	return _blow_w


var _blow_w := 0.0 ## a second swing starts the clock again, not his body: without this he fell flat into his slide between two blows


func _coil() -> float:
	return _window(_bash_t, 0.0, 0.04, 0.055, 0.1)


func _drive() -> float:
	return _window(_bash_t, 0.05, 0.115, 0.22, 0.46)


## Clock and body of the swing: hips first, shoulders after them, the fist last. Runs on past the skater's own attack
## timer so the arm recovers.
func _swing_body(s: float, hero_tf: Transform3D, grounded: bool) -> bool:
	var attack := _num("attacking_t", 0.0)
	if attack > 0.0 and (_last_attack <= 0.0 or attack < _last_attack):
		_bash_n = (_bash_n + 1) % BASHES.size() if _bash_t < 1.1 else 0
		_bash_from = _bash_hand if _bash_t < BASH_TIME else Vector3(-0.3, -0.3, -0.1)
		_bash_t = 0.0
	_last_attack = attack
	if _bash_t >= BASH_TIME or _bail > 0.3:
		return false
	var move: Dictionary = (BASHES if s > 0.0 else BASHES_SWITCH)[_bash_n]
	var yaw := _bash_curve(move.yaw, 0.0)
	var pitch := _bash_curve(move.pitch, 0.0)
	var combat := get_tree().get_first_node_in_group("combat")
	if combat and combat.get("strike") == "heavy":
		yaw *= 1.3
		pitch *= 1.4
	var early := _bash_curve(move.yaw, 0.0, 0.035)
	_punch = Vector2(pitch, yaw)
	hero.add_rotation(0, Vector3(pitch * 0.3, early * 0.5, 0))
	hero.add_rotation(1, Vector3(pitch * 0.5, yaw * 0.3 + (yaw - early) * 0.3, 0))
	hero.add_rotation(2, Vector3(pitch * 0.5, yaw * 0.42 + (yaw - early) * 0.2, 0))
	# eyes stay on the target while the shoulders go round
	hero.add_rotation(4, Vector3(-pitch * 0.8, -yaw * 0.95, 0))
	# the other arm counterweights: back as the fist goes forward
	var w := _window(_bash_t, 0.0, 0.08, 0.28, BASH_TIME)
	hero.add_pose_bone("upper_arm.R", Vector3(-yaw * 0.5 - 10.0, 0, 40.0 + absf(yaw) * 0.4), w * 0.8)
	hero.add_pose_bone("forearm.R", Vector3(66, 0, 0), w * 0.8)
	# his weight goes back over the tail, then through the front foot and past it; the last of three comes from above
	var over := 1.0 if _bash_n == 2 else 0.0
	var weight := Vector3(0.0, -0.11 + 0.17 * over, 0.13) * _coil() + Vector3(0.0, -0.09 - 0.13 * over, -0.22) * _drive()
	hero.add_hips(hero_tf.basis.inverse() * weight)
	if grounded and not _bash_hit and _bash_t > 0.115:
		_bob_vel -= 0.8 + 0.7 * over # the stamp and the blow go into his knees
	_bash_hit = _bash_t > 0.115
	return true


var _punch := Vector2.ZERO ## the chest's pitch and yaw in the swing, degrees


## Value at the current swing time through start, wind-up, hit, follow-through and back to rest.
func _bash_curve(keys: Array, rest: float, ahead: float = 0.0) -> float:
	var t := _bash_t + ahead
	if t < 0.05:
		return lerpf(rest, float(keys[0]), smoothstep(ahead, 0.05, t))
	if t < 0.115: # combat.gd CONTACT: the blow counts, and the picture stands still, with him all the way round
		var k := (t - 0.05) / 0.065
		return lerpf(float(keys[0]), float(keys[1]), k * k)
	if t < 0.2:
		var k := 1.0 - (t - 0.115) / 0.085
		return lerpf(float(keys[2]), float(keys[1]), k * k)
	return lerpf(float(keys[2]), rest, smoothstep(0.3, BASH_TIME, t))


func _swing_fist(inv: Transform3D, delta: float) -> void:
	var move: Dictionary = (BASHES if _side >= 0.0 else BASHES_SWITCH)[_bash_n]
	var path: Array = move.path
	var t := _bash_t
	var at: Vector3
	if t < 0.05:
		at = _bash_from.lerp(path[0], smoothstep(0.0, 0.05, t))
	elif t < 0.18:
		# one arc through all three, fastest at the hit
		var k := (t - 0.05) / 0.13
		k = smoothstep(0.0, 1.0, k)
		var a := (path[0] as Vector3).lerp(path[1], k * 2.0) if k < 0.5 else (path[1] as Vector3).lerp(path[2], k * 2.0 - 1.0)
		var corner: Vector3 = (path[1] as Vector3) * 2.0 - ((path[0] as Vector3) + (path[2] as Vector3)) * 0.5
		at = (path[0] as Vector3).lerp(corner, k).lerp(corner.lerp(path[2], k), k).lerp(a, 0.25)
	else:
		at = (path[2] as Vector3) + Vector3(0.0, -0.04, 0.04) * smoothstep(0.18, 0.36, t)
	_bash_hand = at
	var chest := hero.bone_position("chest")
	var goal := chest + inv.basis * at + Vector3(0, 0.12, 0)
	var weight := smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.3, BASH_TIME, t)) * (1.0 - _bail)
	hero.set_ik(Humanoid.ARM_L, goal, inv.basis * Vector3(-0.5, -0.6, 0.6), weight)
	_bash_t += delta


# ---------------------------------------------------------------- follow-through

## A soft spring dragged along by the rider's own acceleration.
func _follow_through(velocity: Vector3, delta: float) -> void:
	var push := ((velocity - _was_velocity) / delta).limit_length(45.0) * global_basis
	if (velocity - _was_velocity).length() > 14.0:
		push = Vector3.ZERO # teleported
	_was_velocity = velocity
	var h := minf(delta, 0.05) / 2.0
	for n in 2:
		_lag_vel += (-push - _lag * 90.0 - _lag_vel * 8.0) * h
		_lag += _lag_vel * h
	_lag = _lag.limit_length(0.4)


## Hands arrive after the body does: they hang back on a push, fly out of a turn, float in a drop.
func _trail_arms(yaw: float) -> void:
	var loose := (1.0 - _bail) * (1.0 - 0.7 * _grab) * (1.0 - _skitch)
	var d := (_lag * Basis(Vector3.UP, yaw)) * 110.0 * loose
	_arm(true, -d.z, 0, clampf(d.y * 0.7 - d.x, -14.0, 34.0), absf(d.z) * 0.4)
	_arm(false, -d.z, 0, clampf(d.y * 0.7 + d.x, -14.0, 34.0), absf(d.z) * 0.4)
	for i: int in [7, 13]:
		hero.add_rotation(i, Vector3(-d.z * 0.8, 0, d.y * 0.6))


# ---------------------------------------------------------------- holding on to a car

const GRIP_AT := 0.95 ## metres up: where a hand wants to hold on
const GRIP_SIDE := 0.4 ## metres off the car's centre line, clear of his own back
const KNUCKLE := 0.105 ## metres from the wrist along the hand, and the middle joint of the fingers
const FINGER := 0.155
const ARM_REACH := 0.44 ## shoulder to wrist: enough bend left in the elbow to soak up his sway

static var _grips: Dictionary = {} ## mesh -> ledge to hold in the mesh's own space, per side

var _tow_shift := Vector3.ZERO ## how far the hips have moved to let the hand reach
var _tow_fold := 0.0 ## 0..1 bent at the waist for a low bumper
var _grip := Vector3.ZERO ## world point the fingers fold over
const Body := preload("res://player/hero_body.gd")

var _fingers := Vector2(0.3, 0.3)
var _ten_fingers := false ## hero.glb brings its own finger bones
var _curls: Array[PackedInt32Array] = [] ## finger bones of the left hand, then the right


## The nearest thing to a handle on the back of a car: a ledge within reach of its tail, as close to
## GRIP_AT as the bodywork offers. Found once per model by probing its real triangles.
static func _find_grip(car: Node3D, tail: float, side: float) -> Dictionary:
	var shell := car.get("shell") as MeshInstance3D # a traffic car says which it is
	var biggest := 7.5 # cubic metres: past the headlight cones, short of the smallest car
	for found in car.find_children("*", "MeshInstance3D", true, false) if shell == null else []:
		var mi := found as MeshInstance3D
		if mi.mesh is ArrayMesh and mi.get_aabb().get_volume() > biggest:
			biggest = mi.get_aabb().get_volume()
			shell = mi
	if shell == null:
		return {}
	if not _grips.has(shell.mesh):
		_grips[shell.mesh] = {}
	var known: Dictionary = _grips[shell.mesh]
	if not known.has(side):
		var to_mesh := (car.global_transform.affine_inverse() * shell.global_transform).affine_inverse()
		if to_mesh.basis.is_equal_approx(Basis.IDENTITY) or to_mesh.basis.get_rotation_quaternion().get_angle() < 0.12:
			to_mesh = Transform3D(Basis.IDENTITY.scaled(to_mesh.basis.get_scale()), Vector3.ZERO) # as built, not mid-bounce on its springs
		var skin := shell.mesh.generate_triangle_mesh()
		var best := Vector3(side * GRIP_SIDE, GRIP_AT, tail) # a smooth tail: a palm flat on it
		var off := 9.0
		for step in 76:
			var y := 0.4 + step * 0.0125
			var rear := skin.intersect_segment(to_mesh * Vector3(side * GRIP_SIDE, y, tail + 1.0), to_mesh * Vector3(side * GRIP_SIDE, y, tail - 0.28))
			if rear.is_empty():
				continue
			var z := (to_mesh.affine_inverse() * (rear.position as Vector3)).z
			# is there a top to lay fingers on just inside that face?
			var top := skin.intersect_segment(to_mesh * Vector3(side * GRIP_SIDE, y + 0.08, z - 0.035), to_mesh * Vector3(side * GRIP_SIDE, y - 0.02, z - 0.035))
			if top.is_empty() or absf((to_mesh.basis.inverse() * (top.normal as Vector3)).normalized().y) < 0.5:
				continue # nothing there, or a slope the fingers would slide off
			var at := to_mesh.affine_inverse() * (top.position as Vector3)
			if absf(at.y - GRIP_AT) < off:
				off = absf(at.y - GRIP_AT)
				best = Vector3(at.x, at.y, z)
		known[side] = to_mesh * best
	return {"mesh": shell, "point": known[side]}


## The leading hand on the car: wrist below and behind the ledge, palm to the metal, fingers over it.
func _hold_car(inv: Transform3D, hand: int, s: float, delta: float) -> void:
	var target: Variant = skater.get("skitch_target")
	if target is Node3D and is_instance_valid(target) and (target as Node3D).is_inside_tree():
		var car := target as Node3D
		var live := car.get_global_transform_interpolated() if car.is_physics_interpolated_and_enabled() else car.global_transform
		var tail := _num("_skitch_tail", 2.3)
		var found := _find_grip(car, tail, -s)
		if found.is_empty():
			_grip = live * Vector3(-s * GRIP_SIDE, GRIP_AT, tail)
		else:
			var shell := found.mesh as MeshInstance3D
			_grip = live * (car.global_transform.affine_inverse() * shell.global_transform) * (found.point as Vector3)
	elif _skitch < 0.05:
		return
	var low := 1.0 - smoothstep(0.5, 0.85, _grip.y - skater.global_position.y)
	_tow_fold = _ease(_tow_fold, low, 6.0, delta)
	var left := hand == Humanoid.ARM_L
	var edge := inv * _stance.to_local(_grip)
	var up := (inv.basis * (global_basis.inverse() * Vector3.UP)).normalized()
	var ahead := (inv.basis * Vector3.FORWARD).normalized()
	ahead = (ahead - up * ahead.dot(up)).normalized()
	# the hand comes up at the ledge at a slant, so the wrist never has to fold right back
	var along := (up * 0.72 + ahead * 0.7).normalized()
	var palm := (ahead * 0.72 - up * 0.7).normalized()
	var wrist := edge - along * (KNUCKLE + 0.01) - palm * 0.04
	var shoulder := hero.bone_position("upper_arm.L" if left else "upper_arm.R")
	# he shifts his weight toward the car, and sinks for a low one, until the arm can reach
	var short := (wrist - shoulder).length() - ARM_REACH
	var pull := hero.transform.basis * (wrist - shoulder).normalized() * short
	# always easing back to his own stance, or he keeps whatever slump the first grab needed
	_tow_shift = _tow_shift.lerp(Vector3.ZERO, 1.0 - exp(-1.6 * delta)) + pull * minf(1.0, delta * 14.0)
	_tow_shift = _tow_shift.clamp(Vector3(-0.2, -0.36, -0.32), Vector3(0.2, 0.05, 0.12))
	hero.set_ik(hand, wrist, Vector3(-1.0 if left else 1.0, -0.6, 0.2), _skitch)
	var x := palm if left else -palm
	var rest := hero.skeleton.get_bone_global_rest(hero.skeleton.find_bone("hand.L" if left else "hand.R")).basis.orthonormalized()
	hero.set_ik_end(hand, (Basis(x, along, x.cross(along)) * rest.inverse()).get_rotation_quaternion())


## How closed each hand is, 0 spread to 1 a fist, from what he is doing.
func _close_hands(front_left: bool) -> void:
	for n in 2:
		var front := (n == 0) == front_left
		var want := 0.4 + 0.06 * _n(70.0 + n, 0.4) + 0.05 * _fast
		want = lerpf(want, 0.32, maxf(_flip_arms, 0.6 * _air))
		want = lerpf(want, 0.42, maxf(_grind, _manual))
		want = lerpf(want, 0.0, maxf(_saving() * 0.7, maxf(_stumbling(), _bail * 0.8)))
		if _grab > 0.01:
			want = lerpf(want, 0.95 if (int(_grab_data.hand) > 0) == front else 0.1, _grab)
		if front:
			want = lerpf(want, 1.0, _skitch)
		if _bash_t < BASH_TIME:
			want = lerpf(want, 1.0 if n == 0 else 0.7, _window(_bash_t, 0.0, 0.06, 0.32, BASH_TIME))
		if _act != "" and front and (_act != "mount" or _act_t < 1.5) and (_act != "dismount" or _act_t > 2.0):
			want = 0.9 # the nose of the board is in it
		if _gesture == "fist" and n == 0:
			want = 1.0
		_fingers[n] = _ease(_fingers[n], clampf(want, 0.0, 1.0), 16.0, 1.0 / 60.0)
	_curl()


## Show `_fingers`. The model's own ten fingers when it has them, else the two joints made at load.
func _curl() -> void:
	if _ten_fingers:
		var shown := _fingers * (1.0 - 0.3 * _grab) # a deck is in the fingers of a grab: they stop round it, short of a fist
		Body.pose_hands(hero.skeleton, shown.x, shown.y)
		return
	for n in _curls.size():
		for k in 2:
			hero.skeleton.set_bone_pose_rotation(_curls[n][k], Quaternion(Vector3.BACK, (-1.0 if n == 0 else 1.0) * _fingers[n] * (0.8 if k == 0 else 0.6)))


# ---------------------------------------------------------------- the jacket

static var _hem_mesh: ArrayMesh
static var _hem_skin: Skin

const HEM_TOP := 1.22 ## the coat moves with the chest above this
const HEM_LOW := 0.985 ## and ends here
const HEM_SWING := 0.5 ## radians

var _hem_bones: PackedInt32Array = []

## Leather grain, twill and pores, baked from his own maps by tools/hero_detail.py.
static func dress(person: Humanoid) -> void:
	if person.skeleton == null:
		return
	for found in person.skeleton.find_children("*", "MeshInstance3D", true, false):
		var body := found as MeshInstance3D
		for i in body.get_surface_override_material_count():
			var m := body.get_active_material(i) as StandardMaterial3D
			if m == null or not (m.resource_name == "hero" or m.resource_name.begins_with("hero_head")):
				continue
			var part := "head" if m.resource_name.begins_with("hero_head") else "body"
			var normal := "res://assets/models/hero/%s_normal.webp" % part
			var orm := "res://assets/models/hero/%s_orm.webp" % part
			if not ResourceLoader.exists(normal) or not ResourceLoader.exists(orm):
				continue
			m.normal_enabled = true
			m.normal_texture = load(normal)
			m.roughness_texture = load(orm)
			m.metallic_texture = m.roughness_texture
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	Body.dress(person)


## Give the jacket's hem four bones of its own. Humanoid already swings any bone called swing_*, so
## all this does is hand part of the hem's skin weights over to them.
func _loosen_hem() -> void:
	var skeleton := hero.skeleton
	if skeleton == null or skeleton.find_bone("swing_hem_0") >= 0:
		return
	var found := skeleton.find_children("*", "MeshInstance3D", true, false)
	if found.is_empty():
		return
	var body := found[0] as MeshInstance3D
	var source := body.mesh as ArrayMesh
	if source == null or body.skin == null or source.get_surface_count() == 0:
		return
	var k := hero.height / 1.8
	var hips := skeleton.find_bone("hips")
	var rest := skeleton.get_bone_global_rest(hips)
	var first := body.skin.get_bind_count()
	var hang: Array[Vector3] = [Vector3(-0.13, HEM_TOP, 0.13), Vector3(0.13, HEM_TOP, 0.13), Vector3(0.16, HEM_TOP, -0.09), Vector3(-0.16, HEM_TOP, -0.09)]
	var bones: Array[Transform3D] = []
	for n in 4:
		var bone := skeleton.add_bone("swing_hem_%d" % n)
		_hem_bones.append(bone)
		skeleton.set_bone_parent(bone, hips)
		var at := Transform3D(Basis.IDENTITY, hang[n] * k)
		skeleton.set_bone_rest(bone, rest.affine_inverse() * at)
		skeleton.reset_bone_pose(bone)
		var tip := skeleton.add_bone("hem_tip_%d" % n)
		skeleton.set_bone_parent(tip, bone)
		skeleton.set_bone_rest(tip, Transform3D(Basis.IDENTITY, Vector3(0, HEM_LOW - HEM_TOP, 0) * k))
		skeleton.reset_bone_pose(tip)
		bones.append(at)
	_ten_fingers = Body.prepare_hands(skeleton)
	for title: String in ([] if _ten_fingers else ["hand.L", "hand.R"]):
		var hand := skeleton.find_bone(title)
		var chain := PackedInt32Array()
		var at := skeleton.get_bone_global_rest(hand)
		for joint in 2:
			var bone := skeleton.add_bone("curl_%d_%s" % [joint, title.right(1)])
			skeleton.set_bone_parent(bone, hand if joint == 0 else chain[0])
			var rest_here := Transform3D(Basis.IDENTITY, Vector3(0, KNUCKLE if joint == 0 else FINGER - KNUCKLE, 0))
			skeleton.set_bone_rest(bone, rest_here)
			skeleton.reset_bone_pose(bone)
			at = at * rest_here
			bones.append(at)
			chain.append(bone)
		_curls.append(chain)
	if _hem_mesh == null:
		var arms := PackedInt32Array()
		for n in first:
			var bone := body.skin.get_bind_bone(n)
			var title := skeleton.get_bone_name(bone) if bone >= 0 else String(body.skin.get_bind_name(n))
			if title.contains("arm") or title.contains("hand"):
				arms.append(n)
		_hem_mesh = _weigh_hem(source, first, k, arms, [] if _ten_fingers else _hand_binds(body.skin, skeleton))
		_hem_skin = body.skin.duplicate() as Skin
		for n in 4:
			_hem_skin.add_bind(skeleton.find_bone("swing_hem_%d" % n), bones[n].affine_inverse())
		for n in _curls.size() * 2:
			_hem_skin.add_bind(_curls[n / 2][n % 2], bones[4 + n].affine_inverse())
	if _hem_mesh == null:
		return
	var overrides: Array[Material] = []
	for i in source.get_surface_count():
		overrides.append(body.get_surface_override_material(i))
	body.mesh = _hem_mesh
	body.skin = _hem_skin
	for i in overrides.size():
		body.set_surface_override_material(i, overrides[i])
	hero._find_swings()


## Leather is stiff: however hard he is thrown about, the hem never flies past HEM_SWING.
## What flies is the wind's: nothing at a walk, lifted and beating behind him from 9 m/s on.
func _rein_hem() -> void:
	var skeleton := hero.skeleton
	var speed := _num("speed", 0.0)
	var gale := smoothstep(5.0, 9.5, speed) * (1.0 - _bail)
	var hips := (hero.global_transform.basis * skeleton.get_bone_global_pose(skeleton.find_bone("hips")).basis).orthonormalized()
	var behind := (-_fwd * hips).normalized()
	for n in _hem_bones.size():
		var bone := _hem_bones[n]
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var now := skeleton.get_bone_pose_rotation(bone)
		if gale > 0.0:
			var hang := now * Vector3.DOWN
			var axis := hang.cross(behind)
			if axis.length() > 0.1:
				var beat := 0.55 + 0.3 * sin(_time * 31.0 + n * 1.9) + 0.22 * sin(_time * 19.0 + n * 2.7)
				now = Quaternion(axis.normalized(), HEM_SWING * 0.8 * gale * beat) * now
				skeleton.set_bone_pose_rotation(bone, now)
		var angle := rest.angle_to(now)
		if angle > HEM_SWING:
			skeleton.set_bone_pose_rotation(bone, rest.slerp(now, HEM_SWING / angle))


## [bind index, rest transform inverted] for the left and right hand.
static func _hand_binds(skin: Skin, skeleton: Skeleton3D) -> Array:
	var out := []
	for title: String in ["hand.L", "hand.R"]:
		for n in skin.get_bind_count():
			var bone := skin.get_bind_bone(n)
			if (skeleton.get_bone_name(bone) if bone >= 0 else String(skin.get_bind_name(n))) == title:
				out.append([n, skeleton.get_bone_global_rest(skeleton.find_bone(title)).affine_inverse()])
	return out


## Hand the part of each hand past the knuckles to its finger bones. True if this vertex was one.
static func _weigh_fingers(skin: PackedByteArray, v: int, point: Vector3, hands: Array, first: int) -> bool:
	for n in hands.size():
		var at := v * 16
		var held := 0
		for j in 4:
			if skin.decode_u16(at + j * 2) == int(hands[n][0]):
				held += skin.decode_u16(at + 8 + j * 2)
		if held < 58000:
			continue
		var p := (hands[n][1] as Transform3D) * point
		var palmward := p.x if n == 0 else -p.x
		if p.y < KNUCKLE - 0.012 or palmward > 0.07: # the thumb stays with the palm
			return false
		var a := smoothstep(KNUCKLE - 0.012, KNUCKLE + 0.018, p.y)
		var b := smoothstep(FINGER - 0.013, FINGER + 0.013, p.y)
		var binds := [int(hands[n][0]), first + n * 2, first + n * 2 + 1, 0]
		var parts := [1.0 - a, a * (1.0 - b), a * b, 0.0]
		for j in 4:
			skin.encode_u16(at + j * 2, binds[j])
			skin.encode_u16(at + 8 + j * 2, int(float(parts[j]) * 65535.0))
		return true
	return false


## A copy of the mesh whose jacket hem is partly skinned to binds `first`..`first + 3`.
static func _weigh_hem(source: ArrayMesh, first: int, k: float, arms: PackedInt32Array, hands: Array = []) -> ArrayMesh:
	var surfaces: Array = source.get("_surfaces")
	if surfaces.is_empty() or not (surfaces[0] as Dictionary).has("skin_data"):
		return null
	var surface: Dictionary = (surfaces[0] as Dictionary).duplicate()
	var skin: PackedByteArray = surface.skin_data
	var points: PackedVector3Array = source.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	if skin.size() != points.size() * 16:
		return null # not the plain four 16-bit bones and weights this knows how to edit
	for v in points.size():
		if _weigh_fingers(skin, v, points[v], hands, first + 4):
			continue
		var p := points[v] / k
		if p.y > HEM_TOP or p.y < HEM_LOW - 0.02:
			continue
		var at := v * 16
		var arm := 0
		for j in 4:
			if arms.has(skin.decode_u16(at + j * 2)):
				arm += skin.decode_u16(at + 8 + j * 2)
		if arm > 6000:
			continue
		var amount := (1.0 - smoothstep(HEM_LOW + 0.03, HEM_TOP, p.y)) * smoothstep(HEM_LOW - 0.02, HEM_LOW, p.y) * 0.6
		if p.z < -0.05:
			amount *= smoothstep(0.09, 0.115, absf(p.x)) # the tee between the zips stays on the belly
		if amount < 0.01:
			continue
		# two nearest of the four, blended across the back and round each side
		var right := smoothstep(-0.12, 0.12, p.x)
		var back := smoothstep(-0.09, 0.09, p.z)
		var share: Array[float] = [(1.0 - right) * back, right * back, right * (1.0 - back), (1.0 - right) * (1.0 - back)]
		var a := 0
		for n in 4:
			if share[n] > share[a]:
				a = n
		var b := (a + 1) % 4
		for n in 4:
			if n != a and share[n] > share[b]:
				b = n
		# keep the two strongest body bones
		var top := [0, -1]
		var weights: Array[int] = []
		for j in 4:
			weights.append(skin.decode_u16(at + 8 + j * 2))
		for j in range(1, 4):
			if weights[j] > weights[top[0]]:
				top[1] = top[0]
				top[0] = j
			elif top[1] < 0 or weights[j] > weights[top[1]]:
				top[1] = j
		var kept := maxf(float(weights[top[0]] + weights[top[1]]), 1.0)
		var binds := [skin.decode_u16(at + int(top[0]) * 2), skin.decode_u16(at + int(top[1]) * 2), first + a, first + b]
		var split := share[a] / maxf(share[a] + share[b], 0.001)
		var parts := [(1.0 - amount) * weights[top[0]] / kept, (1.0 - amount) * weights[top[1]] / kept, amount * split, amount * (1.0 - split)]
		for j in 4:
			skin.encode_u16(at + j * 2, binds[j])
			skin.encode_u16(at + 8 + j * 2, int(float(parts[j]) * 65535.0))
	surface.skin_data = skin
	# per-bone culling boxes only cover the bones that were there before
	var boxes: Array = (surface.get("bone_aabbs", []) as Array).duplicate()
	if not boxes.is_empty():
		while boxes.size() < first + (8 if not hands.is_empty() else 4):
			boxes.append(AABB(Vector3(-0.25, -0.3, -0.25) * k, Vector3(0.5, 0.35, 0.5) * k))
		surface.bone_aabbs = boxes
	surfaces = surfaces.duplicate()
	surfaces[0] = surface
	var out := ArrayMesh.new()
	out.set("_surfaces", surfaces)
	return out if out.get_surface_count() == source.get_surface_count() else null
