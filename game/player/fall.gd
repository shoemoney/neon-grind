extends RefCounted
## A fall: a trunk on springs that follows a rough plan, and eight loose joints (elbows, hands, knees, feet) hanging from
## it that swing, hit the ground, drag on it and give way. The plan says how he goes down; the limbs find out for themselves.
## Everything runs in world space, so the ground really passes under him. RiderVisual starts it, steps it and wears it.

const LIMBS: Array = [[5, 6, 7], [11, 12, 13], [8, 9, 10], [14, 15, 16]] ## joint numbers as in Humanoid.BONES
const FLESH: PackedFloat32Array = [0.13, 0.12, 0.15, 0.1, 0.12, 0.08, 0.055, 0.05, 0.09, 0.075, 0.085, 0.08, 0.055, 0.05, 0.09, 0.075, 0.085] ## metres of him around each joint
const TRUNK: PackedInt32Array = [0, 2, 4, 5, 11, 8, 14]
const GRAVITY := 16.0
const STRIDES := 1.5 ## steps he runs in the air at the most
const TICK := 1.0 / 120.0

## Parent-relative like Poses.LIBRARY: (flex, yaw out, lift) degrees.
const POSES: Dictionary = {
	"reach": {"spine": Vector3(-16, 0, 0), "chest": Vector3(-8, 0, 0), "head": Vector3(26, 0, 0),
		"upper_arm.L": Vector3(116, 0, 26), "forearm.L": Vector3(26, 0, 0), "upper_arm.R": Vector3(92, 0, 44), "forearm.R": Vector3(38, 0, 0),
		"thigh.L": Vector3(30, 0, 8), "shin.L": Vector3(-52, 0, 0), "thigh.R": Vector3(-20, 0, 12), "shin.R": Vector3(-56, 0, 0)},
	"tuck": {"spine": Vector3(-36, 0, 0), "chest": Vector3(-20, 0, 0), "neck": Vector3(-16, 0, 0), "head": Vector3(-20, 0, 0),
		"upper_arm.L": Vector3(74, -16, 12), "forearm.L": Vector3(84, 0, 0), "upper_arm.R": Vector3(56, -10, 22), "forearm.R": Vector3(92, 0, 0),
		"thigh.L": Vector3(112, 0, 12), "shin.L": Vector3(-122, 0, 0), "thigh.R": Vector3(92, 0, 18), "shin.R": Vector3(-102, 0, 0)},
	"prone": {"spine": Vector3(12, 0, 6), "chest": Vector3(14, 0, 0), "neck": Vector3(8, 0, 0), "head": Vector3(24, 24, 0),
		"upper_arm.L": Vector3(128, 0, 44), "forearm.L": Vector3(34, 0, 0), "upper_arm.R": Vector3(70, 0, 62), "forearm.R": Vector3(78, 0, 0),
		"thigh.L": Vector3(-6, 0, 12), "shin.L": Vector3(-46, 0, 0), "thigh.R": Vector3(22, 0, 26), "shin.R": Vector3(-62, 0, 0)},
	# thrown down and still going: over on one hip, that leg long, the other knee drawn up, one hand on the road and one arm left behind
	"spent": {"spine": Vector3(4, 0, 12), "chest": Vector3(8, 6, 6), "neck": Vector3(6, 0, 0), "head": Vector3(20, 18, 0),
		"upper_arm.L": Vector3(96, 0, 20), "forearm.L": Vector3(66, 0, 0), "upper_arm.R": Vector3(-14, 0, 20), "forearm.R": Vector3(38, 0, 0),
		"thigh.L": Vector3(12, 0, 24), "shin.L": Vector3(-82, 0, 0), "thigh.R": Vector3(-4, 0, 3), "shin.R": Vector3(-46, 0, 0)},
	"scorpion": {"spine": Vector3(20, 0, 6), "chest": Vector3(20, 0, 0), "neck": Vector3(12, 0, 0), "head": Vector3(26, 0, 0),
		"upper_arm.L": Vector3(118, 0, 50), "forearm.L": Vector3(52, 0, 0), "upper_arm.R": Vector3(84, 0, 60), "forearm.R": Vector3(66, 0, 0),
		"thigh.L": Vector3(-34, 0, 14), "shin.L": Vector3(-88, 0, 0), "thigh.R": Vector3(-26, 0, 20), "shin.R": Vector3(-64, 0, 0)},
	"hip": {"spine": Vector3(-16, 0, 30), "chest": Vector3(-10, 10, 20), "neck": Vector3(0, 0, 12), "head": Vector3(8, 8, 14),
		"upper_arm.L": Vector3(38, 0, 104), "forearm.L": Vector3(30, 0, 0), "upper_arm.R": Vector3(26, 0, 66), "forearm.R": Vector3(56, 0, 0),
		"thigh.L": Vector3(38, 0, 20), "shin.L": Vector3(-30, 0, 0), "thigh.R": Vector3(66, 0, 4), "shin.R": Vector3(-84, 0, 0)},
	# over sideways: the lower arm out for the road, the other thrown up, legs trailing apart
	"side": {"spine": Vector3(-10, 0, 28), "chest": Vector3(-6, 8, 20), "neck": Vector3(0, 0, 18), "head": Vector3(6, 0, 24),
		"upper_arm.L": Vector3(24, 0, 118), "forearm.L": Vector3(26, 0, 0), "upper_arm.R": Vector3(38, 0, 122), "forearm.R": Vector3(24, 0, 0),
		"thigh.L": Vector3(34, 0, 26), "shin.L": Vector3(-60, 0, 0), "thigh.R": Vector3(-8, 0, 8), "shin.R": Vector3(-56, 0, 0)},
	"flung": {"spine": Vector3(-12, 0, 0), "chest": Vector3(-6, 0, 0), "neck": Vector3(-8, 0, 0), "head": Vector3(-6, 0, 0),
		"upper_arm.L": Vector3(60, 0, 96), "forearm.L": Vector3(52, 0, 0), "upper_arm.R": Vector3(34, 0, 40), "forearm.R": Vector3(78, 0, 0),
		"thigh.L": Vector3(44, 0, 18), "shin.L": Vector3(-104, 0, 0), "thigh.R": Vector3(34, 0, 12), "shin.R": Vector3(-88, 0, 0)},
	# off his feet backwards: open at the hips, legs up in front, both hands behind him
	"thrown": {"spine": Vector3(-14, 0, 0), "chest": Vector3(-10, 0, 0), "neck": Vector3(-14, 0, 0), "head": Vector3(-20, 0, 0),
		"upper_arm.L": Vector3(-58, 0, 46), "forearm.L": Vector3(12, 0, 0), "upper_arm.R": Vector3(-48, 0, 60), "forearm.R": Vector3(16, 0, 0),
		"thigh.L": Vector3(42, 0, 14), "shin.L": Vector3(-28, 0, 0), "thigh.R": Vector3(64, 0, 18), "shin.R": Vector3(-58, 0, 0)},
	# hit in the chest: the middle of him goes first, arms, legs and head are left behind towards the man who did it
	"struck": {"spine": Vector3(-34, 0, 4), "chest": Vector3(-20, 0, 0), "neck": Vector3(-12, 0, 0), "head": Vector3(-14, 0, 0),
		"upper_arm.L": Vector3(74, 0, 22), "forearm.L": Vector3(14, 0, 0), "upper_arm.R": Vector3(46, 0, 48), "forearm.R": Vector3(24, 0, 0),
		"thigh.L": Vector3(66, 0, 10), "shin.L": Vector3(-20, 0, 0), "thigh.R": Vector3(38, 0, 16), "shin.R": Vector3(-46, 0, 0)},
	# and on his back after it, everything where it fell
	"sprawl": {"spine": Vector3(-6, 0, 10), "chest": Vector3(2, 0, 6), "neck": Vector3(-10, 0, 0), "head": Vector3(-6, 14, 0),
		"upper_arm.L": Vector3(34, 0, 112), "forearm.L": Vector3(34, 0, 0), "upper_arm.R": Vector3(8, 0, 52), "forearm.R": Vector3(46, 0, 0),
		"thigh.L": Vector3(52, 0, 12), "shin.L": Vector3(-64, 0, 0), "thigh.R": Vector3(16, 0, 14), "shin.R": Vector3(-34, 0, 0)},
	# hit in the back: chest first, head thrown back, arms and legs trailing
	"whip": {"spine": Vector3(24, 0, -4), "chest": Vector3(18, 0, 0), "neck": Vector3(14, 0, 0), "head": Vector3(20, 0, 0),
		"upper_arm.L": Vector3(-46, 0, 42), "forearm.L": Vector3(16, 0, 0), "upper_arm.R": Vector3(-28, 0, 72), "forearm.R": Vector3(26, 0, 0),
		"thigh.L": Vector3(-24, 0, 10), "shin.L": Vector3(-34, 0, 0), "thigh.R": Vector3(4, 0, 14), "shin.R": Vector3(-66, 0, 0)},
	# down on his chest and sliding, long, arms ahead of him and legs behind
	"slide": {"spine": Vector3(10, 0, 5), "chest": Vector3(14, 0, 0), "neck": Vector3(10, 0, 0), "head": Vector3(26, 14, 0),
		"upper_arm.L": Vector3(142, 0, 26), "forearm.L": Vector3(24, 0, 0), "upper_arm.R": Vector3(104, 0, 40), "forearm.R": Vector3(54, 0, 0),
		"thigh.L": Vector3(-6, 0, 5), "shin.L": Vector3(-22, 0, 0), "thigh.R": Vector3(2, 0, 9), "shin.R": Vector3(-44, 0, 0)},
	# thrown through the air by something heavier than he is: nothing on him is his own, one arm over his head, one behind, legs apart
	"loose": {"spine": Vector3(-16, 0, 14), "chest": Vector3(-8, 12, 8), "neck": Vector3(-10, 0, 8), "head": Vector3(-12, 10, 10),
		"upper_arm.L": Vector3(104, 0, 58), "forearm.L": Vector3(38, 0, 0), "upper_arm.R": Vector3(-26, 0, 66), "forearm.R": Vector3(46, 0, 0),
		"thigh.L": Vector3(58, 0, 16), "shin.L": Vector3(-74, 0, 0), "thigh.R": Vector3(-10, 0, 20), "shin.R": Vector3(-38, 0, 0)},
	# feet first along the road on one hip: that leg folded under, the other long, a hand dragging, chin on his chest
	"skid": {"spine": Vector3(-10, 0, 10), "chest": Vector3(-6, 0, 6), "neck": Vector3(-14, 0, 0), "head": Vector3(-14, 0, 0),
		"upper_arm.L": Vector3(38, 0, 70), "forearm.L": Vector3(44, 0, 0), "upper_arm.R": Vector3(-30, 0, 58), "forearm.R": Vector3(34, 0, 0),
		"thigh.L": Vector3(34, 0, 10), "shin.L": Vector3(-24, 0, 0), "thigh.R": Vector3(62, 0, 14), "shin.R": Vector3(-98, 0, 0)},
	# nothing under him: upright, feet under him and running, arms wide
	"aloft": {"spine": Vector3(-14, 0, 0), "chest": Vector3(-6, 0, 0), "neck": Vector3(-4, 0, 0), "head": Vector3(-12, 0, 0),
		"upper_arm.L": Vector3(34, 0, 100), "forearm.L": Vector3(24, 0, 0), "upper_arm.R": Vector3(-8, 0, 84), "forearm.R": Vector3(30, 0, 0),
		"thigh.L": Vector3(24, 0, 8), "shin.L": Vector3(-24, 0, 0), "thigh.R": Vector3(-2, 0, 12), "shin.R": Vector3(-30, 0, 0)},
	"windmill": {"spine": Vector3(-26, 0, 0), "chest": Vector3(-10, 0, 0), "head": Vector3(-14, 0, 0),
		"upper_arm.L": Vector3(20, 0, 104), "forearm.L": Vector3(20, 0, 0), "upper_arm.R": Vector3(-34, 0, 82), "forearm.R": Vector3(24, 0, 0),
		"thigh.L": Vector3(74, 0, 10), "shin.L": Vector3(-22, 0, 0), "thigh.R": Vector3(48, 0, 14), "shin.R": Vector3(-46, 0, 0)},
	"seat": {"spine": Vector3(-30, 0, 0), "chest": Vector3(-16, 0, 0), "neck": Vector3(-10, 0, 0), "head": Vector3(-16, 0, 0),
		"upper_arm.L": Vector3(-46, 0, 36), "forearm.L": Vector3(14, 0, 0), "upper_arm.R": Vector3(-34, 0, 50), "forearm.R": Vector3(20, 0, 0),
		"thigh.L": Vector3(88, 0, 14), "shin.L": Vector3(-44, 0, 0), "thigh.R": Vector3(100, 0, 20), "shin.R": Vector3(-84, 0, 0)},
	"back": {"spine": Vector3(-20, 0, 0), "chest": Vector3(-10, 0, 0), "neck": Vector3(-24, 0, 0), "head": Vector3(-22, 0, 0),
		"upper_arm.L": Vector3(12, 0, 84), "forearm.L": Vector3(20, 0, 0), "upper_arm.R": Vector3(24, 0, 62), "forearm.R": Vector3(42, 0, 0),
		"thigh.L": Vector3(116, 0, 16), "shin.L": Vector3(-54, 0, 0), "thigh.R": Vector3(94, 0, 24), "shin.R": Vector3(-86, 0, 0)},
	"fours": {"spine": Vector3(-14, 0, 0), "chest": Vector3(-6, 0, 0), "head": Vector3(22, 0, 0),
		"upper_arm.L": Vector3(96, 0, 14), "forearm.L": Vector3(12, 0, 0), "hand.L": Vector3(60, 0, 0), "upper_arm.R": Vector3(78, 0, 18), "forearm.R": Vector3(20, 0, 0), "hand.R": Vector3(60, 0, 0),
		"thigh.L": Vector3(78, 0, 5), "shin.L": Vector3(-96, 0, 0), "thigh.R": Vector3(62, 0, 6), "shin.R": Vector3(-88, 0, 0)},
	# one hand on the ground, that side's knee down, the other foot under him
	"plant": {"spine": Vector3(-22, 0, 16), "chest": Vector3(-9, -14, 10), "neck": Vector3(18, 0, 0), "head": Vector3(26, 0, -10),
		"upper_arm.L": Vector3(44, 0, 26), "forearm.L": Vector3(64, 0, 0), "upper_arm.R": Vector3(46, 0, 34), "forearm.R": Vector3(8, 0, 0), "hand.R": Vector3(66, 0, 0),
		"thigh.L": Vector3(104, 0, 14), "shin.L": Vector3(-104, 0, 0), "thigh.R": Vector3(18, 0, 14), "shin.R": Vector3(-104, 0, 0), "foot.R": Vector3(-30, 0, 0)},
	"rise": {"spine": Vector3(-34, 0, 0), "chest": Vector3(-14, 8, 0), "head": Vector3(26, 0, 0),
		"upper_arm.L": Vector3(-34, 0, 30), "forearm.L": Vector3(44, 0, 0), "upper_arm.R": Vector3(46, 0, 30), "forearm.R": Vector3(46, 0, 0),
		"thigh.L": Vector3(68, 0, 10), "shin.L": Vector3(-84, 0, 0), "thigh.R": Vector3(22, 0, 12), "shin.R": Vector3(-62, 0, 0)},
}

## The plans. Each row: [share of the way down, metres of air under him, metres ahead, pitch (- is on his face), roll, turn (degrees),
## pose, how firmly the limbs hold it (rad/s: 5 is limp, 22 is braced), how firmly the trunk keeps to this row]
const PLANS: Dictionary = {
	# over the front at speed: hands, shoulder, back, and on over his feet until he is on his hands and knees
	"roll": [[0.0, 0.0, 0.0, -14.0, 0.0, 0.0, "reach", 14.0, 9.0], [0.2, 0.14, 0.14, -82.0, 14.0, 0.0, "reach", 20.0, 15.0], [0.36, 0.0, 0.2, -138.0, 34.0, 0.0, "tuck", 9.0, 20.0],
		[0.52, 0.0, 0.24, -226.0, 28.0, 0.0, "tuck", 8.0, 22.0], [0.66, 0.0, 0.2, -318.0, 14.0, 0.0, "tuck", 9.0, 24.0], [0.8, 0.0, 0.14, -434.0, 24.0, 4.0, "spent", 13.0, 22.0], [1.0, 0.0, 0.0, -444.0, 28.0, 30.0, "spent", 12.0, 18.0]],
	# flat on his chest, legs coming over behind and slapping down
	"dive": [[0.0, 0.0, 0.0, -14.0, 0.0, 0.0, "reach", 14.0, 9.0], [0.22, 0.09, 0.18, -70.0, 4.0, 0.0, "reach", 20.0, 15.0], [0.36, 0.0, 0.24, -94.0, 6.0, 0.0, "prone", 6.0, 24.0],
		[0.54, 0.0, 0.2, -108.0, 10.0, 6.0, "scorpion", 9.0, 14.0], [0.76, 0.0, 0.1, -86.0, 14.0, 24.0, "spent", 7.0, 16.0], [1.0, 0.0, 0.0, -82.0, 22.0, 34.0, "spent", 9.0, 16.0]],
	# thrown sideways: hand, shoulder and hip, and then over and over like a log, limbs flying, until he lies on his front
	"hip": [[0.0, 0.0, 0.0, -10.0, 8.0, 0.0, "reach", 13.0, 9.0], [0.2, 0.1, 0.1, -24.0, 53.0, 16.0, "side", 18.0, 15.0], [0.36, 0.03, 0.16, -8.0, 76.0, 56.0, "side", 9.0, 24.0],
		[0.48, 0.1, 0.2, 0.0, 84.0, 170.0, "flung", 9.0, 22.0], [0.62, 0.09, 0.16, 0.0, 84.0, 306.0, "flung", 9.0, 26.0], [0.76, 0.04, 0.05, -6.0, 80.0, 436.0, "scorpion", 16.0, 28.0], [1.0, 0.0, 0.0, -10.0, 82.0, 450.0, "prone", 16.0, 20.0]],
	# knocked over backwards: arms back for the road, shoulders down, legs over his head and on to his front
	"seat": [[0.0, 0.0, 0.0, 12.0, 0.0, 0.0, "thrown", 13.0, 9.0], [0.2, 0.14, -0.1, 58.0, 8.0, 0.0, "thrown", 18.0, 16.0], [0.36, 0.0, -0.16, 96.0, 14.0, 0.0, "back", 7.0, 24.0],
		[0.54, 0.0, -0.22, 158.0, 26.0, 0.0, "tuck", 8.0, 20.0], [0.7, 0.0, -0.12, 236.0, 18.0, 0.0, "tuck", 8.0, 20.0], [0.8, 0.0, 0.0, 294.0, 5.0, 0.0, "fours", 16.0, 24.0], [1.0, 0.0, 0.0, 298.0, 4.0, 0.0, "fours", 17.0, 24.0]],
	# struck from the front: off his feet and on to his back, head away from the blow, a slide, and round on to his front
	"blown": [[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, "struck", 13.0, 9.0], [0.12, 0.14, 0.1, -34.0, 4.0, 110.0, "struck", 13.0, 17.0], [0.24, 0.17, 0.18, -68.0, 8.0, 180.0, "struck", 11.0, 20.0],
		[0.36, 0.0, 0.24, -92.0, 6.0, 180.0, "sprawl", 6.0, 24.0], [0.54, 0.0, 0.2, -84.0, 16.0, 192.0, "sprawl", 6.0, 16.0], [0.76, 0.02, 0.1, -86.0, 18.0, 356.0, "spent", 12.0, 21.0], [1.0, 0.0, 0.0, -82.0, 22.0, 384.0, "spent", 10.0, 17.0]],
	# struck from behind: thrown on to his chest, arms and legs coming after him
	"hurled": [[0.0, 0.0, 0.0, -6.0, 0.0, 0.0, "whip", 13.0, 9.0], [0.12, 0.13, 0.1, -36.0, 4.0, 0.0, "whip", 13.0, 17.0], [0.24, 0.17, 0.18, -70.0, 6.0, 0.0, "whip", 11.0, 20.0],
		[0.36, 0.0, 0.24, -89.0, 6.0, 0.0, "slide", 11.0, 24.0], [0.54, 0.0, 0.2, -93.0, 10.0, 6.0, "slide", 11.0, 14.0], [0.76, 0.0, 0.1, -86.0, 14.0, 24.0, "spent", 7.0, 16.0], [1.0, 0.0, 0.0, -82.0, 22.0, 34.0, "spent", 9.0, 16.0]],
	# thrown high and fast: heels over head with the blow, on to shoulder and hip, and feet first along the road until it lets go of him
	"tossed": [[0.0, 0.0, 0.0, -34.0, 10.0, 0.0, "loose", 9.0, 26.0], [0.1, 0.0, 0.05, -98.0, 28.0, 14.0, "loose", 7.0, 26.0], [0.22, 0.0, 0.1, -170.0, 44.0, 34.0, "loose", 7.0, 26.0],
		[0.36, 0.0, 0.16, -242.0, 42.0, 50.0, "skid", 8.0, 26.0], [0.56, 0.0, 0.16, -262.0, 50.0, 64.0, "skid", 7.0, 20.0], [0.8, 0.0, 0.08, -266.0, 72.0, 80.0, "skid", 8.0, 16.0], [1.0, 0.0, 0.0, -268.0, 84.0, 86.0, "skid", 9.0, 14.0]],
	# too slow to be thrown: down over his hands, and the elbows give
	"knees": [[0.0, 0.0, 0.0, -14.0, 0.0, 0.0, "reach", 14.0, 9.0], [0.24, 0.04, 0.1, -57.5, 6.0, 0.0, "reach", 17.0, 15.0], [0.4, 0.0, 0.16, -80.0, 8.0, 0.0, "prone", 7.0, 24.0],
		[0.64, 0.0, 0.14, -86.0, 16.0, 4.0, "spent", 12.0, 16.0], [1.0, 0.0, 0.04, -72.0, 30.0, 36.0, "spent", 12.0, 15.0]],
}
const IMPACT := 0.36 ## share of the way down at which he hits, in every plan
const UP: Array = [[0.0, 20.0], [0.42, 16.0], [0.74, 16.0], [1.0, 20.0]]

var kind := ""
var side := 1.0 ## +1: down on his right
var at := Vector3.ZERO ## hips, world
var turn := Quaternion.IDENTITY
var pose: Array[Quaternion] = [] ## parent-relative, what the trunk wears
var joints := PackedVector3Array() ## all 17, world
var hit := 0.0 ## 1 as he lands, fading: for whoever wants to flinch, spark or thump

var _man: Humanoid
var _poses: Dictionary = {} ## name -> 17 quaternions, for this side
var _from: Array[Quaternion] = []
var _vel := PackedVector3Array()
var _drift := Vector3.ZERO
var _hips_v := Vector3.ZERO
var _turn_v := Vector3.ZERO
var _yaw := 0.0 ## world heading of the plan
var _face := 0.0 ## how far off it he stood
var _t := 0.0
var _model := PackedVector3Array()
var _bone_q: Array[Quaternion] = []
var base := Vector3.ZERO ## the ground under the skater
var _was_up := false
var _up_from := Vector3.ZERO
var _up_pose: Array[Quaternion] = []
var _bump := 0.0
var _hit_t := 0.0
var _flail := 0.0
var _lying := 0.0
var _spread := PackedFloat32Array([0.5, 0.5]) ## sine of how far each thigh may go out to its side, left and right
var floors := PackedFloat32Array() ## height of the road under each joint, world; empty: the plane he stands on
var posts: Array[Vector4] = [] ## thin things that stand near him and stop nobody: x, foot, z, radius
var walls: Array[Vector4] = [] ## what one of his joints is in: normal (level) and how deep; found by whoever can cast
var aloft := 0.0 ## 1 while he runs on over nothing
var runs := false ## he came off something high, slowly, and nobody hit him: the only one who has time to run. Set by whoever starts it
var wait := 0.0 ## seconds until there is road under him again
var _shove := Vector3.ZERO ## out of the way of all that
var _veer := 0.0 ## radians the whole fall is turned along a wall
var _passing: Dictionary = {} ## post -> the side he passes it on
var _passed_on: Dictionary = {} ## post -> away from it
var brief := false ## a short fall: set by whoever starts it
var _propped := 0.0
var _lift := 0.0 ## radians his neck and back bend to keep his head off the road
var _brace := 0.0 ## 1 while his hands go out for the road
var _carried := 1.0 ## how much further than planned he slides or rolls: the faster, the further


## `standing`: every joint where it is now, `moving`: how fast each one moves, both in the world. `yaw` is the way the fall goes.
func begin(man: Humanoid, how: String, on_side: float, yaw: float, standing: PackedVector3Array, moving: PackedVector3Array, facing: Quaternion, wearing: Array[Quaternion], ground: Vector3, drift: Vector3) -> void:
	_man = man
	kind = how
	side = on_side
	joints = standing.duplicate()
	_vel = moving.duplicate()
	at = joints[0]
	_hips_v = moving[0]
	turn = facing.normalized()
	_turn_v = Vector3.ZERO
	_from = wearing.duplicate()
	pose = wearing.duplicate()
	_yaw = yaw
	var nose := turn * Vector3.FORWARD
	_face = wrapf(atan2(-nose.x, -nose.z) - yaw, -PI, PI)
	_t = 0.0
	base = ground
	_drift = drift
	_was_up = false
	_brace = 0.0
	_propped = 0.0
	_lift = 0.0
	aloft = 0.0
	runs = false
	wait = 0.0
	_flail = 0.0
	posts = []
	walls = []
	_shove = Vector3.ZERO
	_veer = 0.0
	_passing.clear()
	_passed_on.clear()
	_carried = lerpf(0.8, 1.25, clampf(Vector2(drift.x, drift.z).length() / 10.0, 0.0, 1.0))
	_bump = clampf(drift.length() / 9.0 + maxf(-drift.y, 0.0) / 8.0, 0.35, 1.0)
	hit = 0.0
	_hit_t = 0.0
	_model.resize(17)
	_bone_q.resize(17)
	_poses.clear()
	floors.clear()
	for name: String in POSES:
		_poses[name] = _quats(POSES[name])


func _quats(source: Dictionary) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	for i in 17:
		var bone: String = Humanoid.BONES[i]
		var deg := Vector3.ZERO
		if side < 0.0 and (bone.ends_with(".L") or bone.ends_with(".R")):
			bone = bone.left(-1) + ("R" if bone.ends_with("L") else "L")
		if source.has(bone):
			deg = source[bone]
			if side < 0.0 and i < 5:
				deg = Vector3(deg.x, -deg.y, -deg.z)
		out.append(Humanoid.pose_quat(i, deg))
	return out


## Move on. `down` 0..1 is how far he is through the fall, `up` 0..1 how far through getting up. `ground` is the skater's
## own foot point, `high` the air between that and the road, `stand` where he will be stood at the end (hips and heading, world).
func step(delta: float, down: float, up: float, ground: Vector3, high: float, normal: Vector3, drift: Vector3, stand: Transform3D) -> void:
	_t += delta
	if down >= IMPACT:
		_hit_t += delta
	hit = _bump * smoothstep(0.0, 0.06, _hit_t) * (1.0 - smoothstep(0.08, 0.3, _hit_t))
	var row := _row(down)
	if kind == "hip" and brief and float(row[5]) > 56.0:
		row[5] = lerpf(56.0, 90.0, (float(row[5]) - 56.0) / 394.0) # no time to go over and over: on to his front, and up
	var firm: float = row[7]
	var steady: float = row[8]
	var want: Array[Quaternion] = row[6]
	# the first tenth of a second is still the man who was riding
	var gone := smoothstep(0.0, 0.14 if kind != "tossed" else 0.09, _t)
	for i in 17:
		pose[i] = _from[i].slerp(want[i], gone)
	# off something high he runs on over nothing, a step and a half, and then he sees the road and reaches for it
	var running := runs and up <= 0.0 and _flail < STRIDES * PI and wait > 0.3
	aloft = lerpf(aloft, smoothstep(0.25, 0.7, high) if running else 0.0, 1.0 - exp(-11.0 * delta))
	if aloft > 0.01:
		_flail += delta * 12.0
		var open: Array[Quaternion] = _poses["aloft"]
		for i in 17:
			pose[i] = pose[i].slerp(open[i], 0.85 * aloft)
		for n in 2:
			var way := 1.0 if n == 0 else -1.0
			pose[5 + 6 * n] = Quaternion.from_euler(Vector3(1.4 * sin(_flail * 1.25) * way, 0, 0.5 * cos(_flail * 1.25)) * aloft) * pose[5 + 6 * n]
			var stride := sin(_flail) * way * aloft
			pose[8 + 6 * n] = Quaternion(Vector3.RIGHT, 0.75 * stride) * pose[8 + 6 * n]
			pose[9 + 6 * n] = Quaternion(Vector3.RIGHT, -0.3 * maxf(-stride, 0.0)) * pose[9 + 6 * n] # the shin follows the knee through
	elif high > 0.2 and up <= 0.0:
		firm = lerpf(firm, minf(firm, 8.0), smoothstep(0.12, 0.3, wait)) # thrown: his limbs come after him, and find the road late
		steady = maxf(steady, 28.0) if not runs else steady
	# he folds as the ground stops him
	var fold := hit * hit * (0.5 if kind == "dive" or kind == "hurled" else 0.75)
	pose[1] = Quaternion(Vector3.RIGHT, -fold * 0.5) * pose[1]
	pose[2] = Quaternion(Vector3.RIGHT, -fold * 0.35) * pose[2]
	pose[4] = Quaternion(Vector3.RIGHT, -fold * 0.4) * pose[4]
	_make_way(delta, drift)
	firm = lerpf(firm, 24.0, aloft)
	var spin := Quaternion(Vector3.UP, _yaw + _veer) * Quaternion(Vector3.RIGHT, deg_to_rad(row[3])) * Quaternion(Vector3.BACK, deg_to_rad(-float(row[4]) * side)) \
			* Quaternion(Vector3.UP, _face * (1.0 - smoothstep(0.0, 0.3, down)) + deg_to_rad(float(row[5]) * -side))
	if aloft > 0.01: # he keeps his feet under him for as long as there is air under them
		var upright := Quaternion(Vector3.UP, _yaw + _veer) * Quaternion(Vector3.RIGHT, -0.24) * Quaternion(Vector3.UP, _face * (1.0 - smoothstep(0.0, 0.3, down)))
		spin = spin.slerp(upright, 0.85 * aloft)
	var ahead := Quaternion(Vector3.UP, _yaw + _veer) * Vector3(0, 0, -float(row[2]) * _carried)
	_brace = smoothstep(0.0, 0.1, down) * (1.0 - smoothstep(IMPACT, IMPACT + 0.2, down)) * float(high < 0.5) if up <= 0.0 else 0.0
	if kind == "blown" or kind == "hurled":
		_brace *= smoothstep(0.05, 0.2, down) # first he is hit, then he thinks of his hands
	_propped = smoothstep(0.74, 0.84, down) * float(kind == "hip") if up <= 0.0 else 0.0 # come round on to his hands, and there he stays until he gets up
	var feet := 1.0 - smoothstep(0.05, 0.22, down)
	if up > 0.0:
		if not _was_up:
			_was_up = true
			_up_pose = pose.duplicate()
		# hand down, foot under him, off the hand and up: from however he lies to however he will ride
		var rise_at := smoothstep(0.34, 0.72, up)
		var plant: Array[Quaternion] = _poses["plant"]
		var rise: Array[Quaternion] = _poses["rise"]
		var get := smoothstep(0.0, 0.34, up)
		for i in 17:
			pose[i] = _up_pose[i].slerp(plant[i], get).slerp(rise[i], rise_at)
		var home := stand.basis.get_rotation_quaternion()
		var nose := turn * Vector3.FORWARD
		var lying := nose if absf(nose.y) < 0.75 else (turn * Vector3.UP) * -signf(nose.y)
		var flat := Vector3(lying.x, 0.0, lying.z)
		var now := Quaternion(Vector3.UP, atan2(-flat.x, -flat.z)) if flat.length() > 0.05 else home
		var kneel := now.slerp(home, smoothstep(0.1, 0.85, up)) * Quaternion(Vector3.RIGHT, -0.96 * (1.0 - rise_at * 0.75)) * Quaternion(Vector3.BACK, -0.5 * side * (1.0 - rise_at))
		spin = kneel
		steady = lerpf(11.0, 17.0, up)
		firm = 24.0
		feet = smoothstep(0.0, 0.3, up)
		ahead *= 1.0 - get
		_shove *= 1.0 - get
	if turn.dot(spin) < 0.0:
		spin = -spin
	# nobody lets his head hit the road if his neck can help it; rolling over it, it is tucked in
	var head := joints[4]
	var gap := (_under(4, head, ground - Vector3.UP * high) - head).dot(normal) + FLESH[4]
	var held := clampf((gap + 0.11) * 4.0, 0.0, 0.7) if kind != "roll" and kind != "seat" and down > 0.15 else 0.0
	_lift = lerpf(_lift, held, 1.0 - exp(-24.0 * delta))
	var tip := (head - joints[0]).cross(normal)
	if _lift > 0.005 and tip.length() > 0.05:
		for i: int in [1, 2, 3]:
			var frame := turn * _bone_q[Humanoid.PARENTS[i]]
			pose[i] = Quaternion((frame.inverse() * tip).normalized(), _lift * (0.3 if i < 3 else 0.6)) * pose[i]
	_lying = smoothstep(0.26, 0.5, down) if up <= 0.0 else 1.0 - 0.6 * smoothstep(0.3, 0.7, up)
	for n in 2: # the leg he lies on is the long one
		_spread[n] = lerpf(0.55, (0.24 if kind == "seat" else 0.4) if (n == 0) == (side > 0.0) else 0.14, _lying)
	var ticks := clampi(ceili(delta / TICK), 1, 8)
	var h := delta / ticks
	var start := base
	for n in ticks:
		var k := float(n + 1) / ticks
		_tick(h, start.lerp(ground, k), normal, drift, spin, ahead, high, float(row[1]), firm, steady, feet, up, stand)
	_round_posts()
	base = ground
	_drift = drift


## The body is past it or beside it; a shin or a hand that swings into it bends round.
func _round_posts() -> void:
	for post in posts:
		if not _passing.has(post) or not _passed_on.has(post):
			continue
		var out: Vector3 = _passed_on[post]
		for chain: Array in LIMBS:
			for n: int in [1, 2]:
				var a: int = chain[n - 1]
				var b: int = chain[n]
				var foot := Vector2(post.x, post.z)
				var near := Geometry2D.get_closest_point_to_segment(foot, Vector2(joints[a].x, joints[a].z), Vector2(joints[b].x, joints[b].z))
				var room := post.w + FLESH[b] + 0.03
				var side_of := (near - foot).dot(Vector2(out.x, out.z))
				if near.distance_to(foot) < room or side_of < 0.0 and near.distance_to(foot) < 0.25:
					joints[b] += out * minf(room - side_of, 0.35)


## Past a post on one side of it, along a wall and not into it. A post has nothing to bump into, so he is moved over in time.
func _make_way(delta: float, drift: Vector3) -> void:
	var want := Vector3.ZERO
	var go := Vector3(drift.x, 0.0, drift.z)
	go = go.normalized() if go.length() > 0.3 else Quaternion(Vector3.UP, _yaw + _veer) * Vector3.FORWARD
	var across := go.cross(Vector3.UP)
	var early := 0.5 + 0.13 * Vector2(drift.x, drift.z).length() # metres before it he begins to move over
	for post in posts:
		var foot := Vector3(post.x, 0.0, post.z)
		var to := foot - at + _shove
		if not _passing.has(post):
			if Vector2(to.x, to.z).length() > 1.4 + early:
				continue
			_passing[post] = -signf(to.dot(across) + 0.001 * side)
		var out: Vector3 = across * float(_passing[post])
		_passed_on[post] = out
		var need := 0.0
		for i in 17:
			for half in 2: # the joint, and half way to the one before it
				var p := joints[i] if half == 0 or i == 0 else (joints[i] + joints[Humanoid.PARENTS[i]]) * 0.5
				if p.y > post.y + 6.0:
					continue
				var off := p - _shove - foot
				off.y = 0.0
				var near := 1.0 - smoothstep(0.16, early, absf(off.dot(go)))
				need = maxf(need, near * minf(post.w + FLESH[i] + 0.06 - off.dot(out), 0.8))
		want += out * need
	var turned := 0.0
	for wall in walls:
		var out := Vector3(wall.x, wall.y, wall.z)
		want += out * maxf(wall.w + 0.16 + _shove.dot(out) - want.dot(out), 0.0)
		var lies := Quaternion(Vector3.UP, _yaw + _veer) * Vector3.FORWARD
		if wall.w + _shove.dot(out) > -0.1 and lies.dot(out) < -0.1:
			var along := (lies - out * lies.dot(out)).normalized()
			if along.length() < 0.5:
				along = out.cross(Vector3.UP) * side
			turned = lies.signed_angle_to(along, Vector3.UP)
	_veer += clampf(turned, -6.0 * delta, 6.0 * delta)
	var before := _shove
	_shove = _shove.lerp(want.limit_length(0.9), 1.0 - exp(-(26.0 if want.length() > _shove.length() else 3.0) * delta))
	at += _shove - before
	for i in 17:
		joints[i] += _shove - before


## The pose's own turn of a bone, model axes, before the joints were pushed about.
func bone_turn(i: int) -> Quaternion:
	return _bone_q[i]


## Plan row between the two rows around `down`, poses mixed.
func _row(down: float) -> Array:
	var rows: Array = PLANS[kind]
	var n := 0
	while n < rows.size() - 2 and down > float(rows[n + 1][0]):
		n += 1
	var a: Array = rows[n]
	var b: Array = rows[n + 1]
	var x := clampf((down - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	var soft := smoothstep(0.0, 1.0, x)
	var out: Array = []
	for i in 9:
		if i == 6:
			var mixed: Array[Quaternion] = []
			var p: Array[Quaternion] = _poses[a[6]]
			var q: Array[Quaternion] = _poses[b[6]]
			for bone in 17:
				mixed.append(p[bone].slerp(q[bone], soft))
			out.append(mixed)
		else:
			out.append(lerpf(float(a[i]), float(b[i]), soft if i == 1 or i > 6 else x))
	return out


## Joints of the pose with the hips at the origin and unturned.
func _forward() -> void:
	_bone_q[0] = Quaternion.IDENTITY
	_model[0] = Vector3.ZERO
	for i in range(1, 17):
		var p: int = Humanoid.PARENTS[i]
		_bone_q[i] = _bone_q[p] * pose[i]
		_model[i] = _model[p] + (_bone_q[p] * _man._canon[p]) * (_man.rest_position(i) - _man.rest_position(p))


## How far a thigh goes out to its side, or across the other one. The road used to push both knees outward until he lay there like a frog.
func _hip_joint(n: int, from: Vector3, knee: Vector3, long: float, road: Vector3, normal: Vector3) -> Vector3:
	var out := turn * (Vector3.LEFT if n == 2 else Vector3.RIGHT)
	var meant := (turn * (_model[9 if n == 2 else 15] - _model[8 if n == 2 else 14])).normalized()
	# where the road is in the way of that, the thigh lies along it and trails behind him, never up beside his chest
	var least := ((_under(9 if n == 2 else 15, knee, road) - from).dot(normal) + FLESH[9] + 0.02) / long
	if meant.dot(normal) < least and least < 0.95:
		var tail := turn * Vector3.DOWN
		tail = (tail - normal * tail.dot(normal))
		var flat := meant - normal * meant.dot(normal)
		if tail.length() > 0.4:
			flat = flat - tail * (flat.dot(tail) / tail.length_squared()) + tail.normalized() * maxf(flat.dot(tail.normalized()), 0.75)
		if flat.length() > 0.05:
			meant = normal * least + flat.normalized() * sqrt(1.0 - minf(least * least, 1.0))
	var loose := lerpf(0.85, 0.26, _lying)
	for again in 3:
		var way := (knee - from) / long
		var astray := way.angle_to(meant)
		if astray > loose:
			way = meant.slerp(way, loose / astray) if astray < 3.1 else meant
			knee = from + way * long
		var wide := way.dot(out)
		var held := clampf(wide, -0.12, _spread[n - 2])
		if not is_equal_approx(held, wide):
			var rest := way - out * wide
			if rest.length() < 0.02:
				rest = turn * Vector3.DOWN
			knee = from + (out * held + rest.normalized() * sqrt(1.0 - held * held)) * long
		var sunk := (_under(9 if n == 2 else 15, knee, road) - knee).dot(normal) + FLESH[9]
		if sunk <= 0.0:
			break
		knee = from + (knee + normal * sunk - from).normalized() * long
	return knee


## The road under joint i: what was found there, or the plane he stands on.
func _under(i: int, at_joint: Vector3, road: Vector3) -> Vector3:
	return Vector3(at_joint.x, floors[i], at_joint.z) if floors.size() == 17 else road


func _tick(h: float, road: Vector3, normal: Vector3, drift: Vector3, spin: Quaternion, ahead: Vector3, drop: float, air: float, firm: float, steady: float, feet: float, up: float, stand: Transform3D) -> void:
	var roots := PackedVector3Array()
	for chain: Array in LIMBS:
		roots.append(joints[chain[0]])
	_forward()
	# the trunk turns toward the plan on a damped spring
	var err := turn * spin.inverse()
	if err.w < 0.0:
		err = -err
	var v := Vector3(err.x, err.y, err.z)
	var sine := v.length()
	var off := v * (2.0 * atan2(sine, err.w) / sine) if sine > 0.00001 else Vector3.ZERO
	var w := steady
	_turn_v = (_turn_v - off * (w * w * h)) / (1.0 + 2.0 * 0.85 * w * h + w * w * h * h)
	var by := _turn_v.length() * h
	if by > 0.000001:
		turn = (Quaternion(_turn_v.normalized(), by) * turn).normalized()
	# how high he has to be for this pose to touch the ground: on his trunk lying, on his feet standing
	var lie := -9.0
	for i in TRUNK:
		lie = maxf(lie, FLESH[i] - (turn * _model[i]).dot(normal) + (floors[i] - road.y if floors.size() == 17 and drop < 0.2 else 0.0))
	var stood := -9.0
	for i: int in [9, 10, 15, 16]:
		stood = maxf(stood, FLESH[i] - (turn * _model[i]).dot(normal) + (floors[i] - road.y if floors.size() == 17 and drop < 0.2 else 0.0))
	var high := maxf(lie, lerpf(lie, stood, feet)) + air - 0.05 * hit
	if up <= 0.0 and drop > 0.05: # in the air he turns about his middle, not about whatever is lowest
		high = lerpf(high, maxf(high, 0.85), smoothstep(0.04, 0.34, wait))
	var goal := road + ahead + _shove + normal * high
	if up > 0.0:
		goal = goal.lerp(stand.origin, smoothstep(0.55, 1.0, up))
	w = lerpf(steady, 26.0, smoothstep(0.0, 0.25, _t)) if up <= 0.0 else steady
	_hips_v = (_hips_v + (goal - at) * (w * w * h) + drift * (2.0 * w * h)) / (1.0 + 2.0 * w * h + w * w * h * h)
	at += _hips_v * h
	road -= Vector3.UP * drop # from here on it is what he can hit
	var deep := -9.0
	for i in TRUNK:
		var part := at + turn * _model[i]
		deep = maxf(deep, (_under(i, part, road) - part).dot(normal) + FLESH[i])
	deep -= 0.05 * hit
	if up <= 0.0 and drop < 0.05 and feet <= 0.0 and deep < -air - 0.01:
		at -= normal * minf(-deep - air, 4.0 * h) # weight: he is on the road for all of the roll, not over it
	if deep > 0.0:
		at += normal * deep
		_hips_v -= normal * minf(_hips_v.dot(normal), 0.0)
	for i in 17:
		if i < 6 or i == 8 or i == 11 or i == 14:
			joints[i] = at + turn * _model[i]
			_vel[i] = _hips_v
	# limbs: pulled toward the pose, pulled down, and stopped by the road
	for n in 4:
		var chain: Array = LIMBS[n]
		var a := joints[chain[0]]
		var mid: int = chain[1]
		var end: int = chain[2]
		var l1 := _man.rest_position(mid).distance_to(_man.rest_position(chain[0]))
		var l2 := _man.rest_position(end).distance_to(_man.rest_position(mid))
		var old_mid := joints[mid]
		var old_end := joints[end]
		var arm: bool = int(chain[0]) == 5 or int(chain[0]) == 11
		var tone := firm * (1.0 if arm else 1.15)
		for i: int in [mid, end]:
			var to := at + turn * _model[i]
			if arm and up > 0.0 and i == end and (int(chain[0]) == 11) == (side > 0.0):
				# this hand has the road and pushes him off it
				var nose := turn * Vector3.FORWARD
				var flat := (nose - normal * nose.dot(normal)).normalized()
				var under := a + flat * 0.1 + flat.cross(normal) * 0.1 * side
				under -= normal * ((under - road).dot(normal) - FLESH[end])
				to = to.lerp(under, smoothstep(0.0, 0.08, up) * (1.0 - smoothstep(0.42, 0.62, up)))
				tone = lerpf(tone, 40.0, 1.0 - smoothstep(0.35, 0.5, up))
			elif arm and maxf(_brace, _propped) > 0.01 and i == end:
				# to where he is about to land, ahead of him, behind him or at his side, and flat on it before he is
				var falling := turn * Vector3.UP
				falling -= normal * falling.dot(normal)
				var lower: bool = not kind in ["hip", "blown", "tossed"] or (int(chain[0]) == 11) == (side > 0.0)
				var under := a + falling.limit_length(0.8) * 0.34
				under -= normal * ((under - road).dot(normal) - FLESH[end])
				var out := maxf(_brace * (1.0 if lower else 0.25), _propped) * smoothstep(0.05, 0.25, falling.length())
				to = to.lerp(under, out)
				tone = lerpf(tone, maxf(tone, 44.0), out)
			var lead := _hips_v + _turn_v.cross(to - at)
			var u := tone if i == mid else tone * 0.85
			var speed := _vel[i] - Vector3.UP * GRAVITY * h * clampf(1.4 - firm / 16.0, 0.0, 1.0) * float(drop < 0.3)
			_vel[i] = (speed + (to - joints[i]) * (u * u * h) + lead * (2.0 * 0.6 * u * h)) / (1.0 + 2.0 * 0.6 * u * h + u * u * h * h)
			joints[i] += _vel[i] * h
		var bow := turn * (_model[mid] - (_model[chain[0]] + _model[end]) * 0.5)
		if bow.length() < 0.02:
			bow = turn * (Vector3.BACK if arm else Vector3.FORWARD)
		bow = bow.normalized()
		for pass_ in 4:
			for i: int in [mid, end]:
				var under := (_under(i, joints[i], road) - joints[i]).dot(normal) + FLESH[i]
				if under > 0.0:
					joints[i] += normal * under
					# the road holds on to whatever touches it
					var was := old_mid if i == mid else old_end
					var slid := joints[i] - was
					slid -= normal * slid.dot(normal)
					joints[i] -= slid * (0.02 if up <= 0.0 else 0.005)
			joints[mid] = a + (joints[mid] - a).normalized() * l1
			if not arm:
				joints[mid] = a + (joints[mid].lerp(_hip_joint(n, a, joints[mid], l1, road, normal), _lying) - a).normalized() * l1 # his knees may take the fall first
			var gap := joints[end] - joints[mid]
			var fix := gap.normalized() * (gap.length() - l2)
			joints[mid] += fix * 0.35
			joints[end] -= fix * 0.65
			# knees and elbows only fold one way
			var line := (joints[end] - a)
			var span := line.length()
			line = line / maxf(span, 0.001)
			var out := joints[mid] - a
			out -= line * out.dot(line)
			var way := bow - line * bow.dot(line)
			if way.length() > 0.1 and out.dot(way.normalized()) < 0.03:
				joints[mid] += way.normalized() * (0.03 - out.dot(way.normalized())) * 0.3
		# nothing on him moves faster than a limb can, however hard it was pushed about
		joints[mid] = old_mid + _hips_v * h + (joints[mid] - old_mid - _hips_v * h).limit_length(12.0 * h)
		joints[end] = old_end + _hips_v * h + (joints[end] - old_end - _hips_v * h).limit_length(15.0 * h)
		var swung := (joints[mid] - a).normalized()
		var was := (old_mid - roots[n]).normalized()
		var by_now := was.angle_to(swung)
		if by_now > 22.0 * h:
			swung = was.slerp(swung, 22.0 * h / by_now)
		joints[mid] = a + swung * l1
		# nor does a shin or a forearm whip round when it is folded right up and has no way to choose
		var lower := (joints[end] - joints[mid]).normalized()
		var lower_was := (old_end - old_mid).normalized()
		by_now = lower_was.angle_to(lower)
		if by_now > 32.0 * h and by_now < 3.1:
			lower = lower_was.slerp(lower, 32.0 * h / by_now)
		elif by_now >= 3.1:
			lower = lower_was
		if lower.angle_to(-swung) < 0.45:
			# calf on thigh is as far as it folds: a heel inside the hip leaves the knee nowhere to point
			var hinge := (-swung).cross(lower)
			hinge = hinge.normalized() if hinge.length() > 0.05 else swung.cross(bow).normalized()
			if hinge.is_normalized():
				lower = (-swung).rotated(hinge, 0.45)
		joints[end] = joints[mid] + lower * l2
		for i: int in [mid, end]: # whatever that left in the road comes out of it
			var sunk := (_under(i, joints[i], road) - joints[i]).dot(normal) + FLESH[i]
			if sunk > 0.0:
				joints[i] += normal * sunk * 0.95
		_vel[mid] = ((joints[mid] - old_mid) / h).limit_length(16.0)
		_vel[end] = ((joints[end] - old_end) / h).limit_length(18.0)
