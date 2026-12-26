extends RefCounted
## A fall: a trunk on springs that follows a rough plan, and eight loose joints (elbows, hands, knees, feet) hanging from
## it that swing, hit the ground, drag on it and give way. The plan says how he goes down; the limbs find out for themselves.
## Everything runs in world space, so the ground really passes under him. RiderVisual starts it, steps it and wears it.
## Where the bought takes are installed (tools/fall_import.py), a fall on the ground is a captured one instead, turned the
## way he goes and carried by the skater's own speed. In the air, and in the public build, it is all the plans above.

const LIMBS: Array = [[5, 6, 7], [11, 12, 13], [8, 9, 10], [14, 15, 16]] ## joint numbers as in Humanoid.BONES
const FLESH: PackedFloat32Array = [0.13, 0.12, 0.15, 0.1, 0.12, 0.08, 0.055, 0.05, 0.09, 0.075, 0.085, 0.08, 0.055, 0.05, 0.09, 0.075, 0.085] ## metres of him around each joint
const TRUNK: PackedInt32Array = [0, 2, 4, 5, 11, 8, 14]
const GRAVITY := 16.0
const STRIDES := 1.5 ## steps he runs in the air at the most
const TICK := 1.0 / 120.0
const HOLD := 0.05 ## seconds the first contact stands still: three pictures at sixty
const CATCH_UP := 0.2 ## and the seconds in which a take wins them back
const LATE: PackedInt32Array = [3, 4, 6, 7, 9, 10, 12, 13, 15, 16] ## neck, head, forearms, hands, shins, feet: what follows the rest of him
const FOLLOW := 16.0 ## 1/s
const TUMBLE := 0.55 ## seconds of going over in which they do; lying still it would only keep him creeping
const LIFT := 0.45 ## radians
const SETTLED := 0.74 ## seconds into a fall before which he is never just lying there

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
		"thigh.L": Vector3(78, 0, -3), "shin.L": Vector3(-96, 0, 0), "thigh.R": Vector3(62, 0, -2), "shin.R": Vector3(-88, 0, 0)},
	# one hand on the ground, that side's knee down, the other foot under him
	"plant": {"spine": Vector3(-22, 0, 16), "chest": Vector3(-9, -14, 10), "neck": Vector3(18, 0, 0), "head": Vector3(26, 0, -10),
		"upper_arm.L": Vector3(44, 0, 26), "forearm.L": Vector3(64, 0, 0), "upper_arm.R": Vector3(46, 0, 34), "forearm.R": Vector3(8, 0, 0), "hand.R": Vector3(66, 0, 0),
		"thigh.L": Vector3(104, 0, 14), "shin.L": Vector3(-104, 0, 0), "thigh.R": Vector3(18, 0, 14), "shin.R": Vector3(-104, 0, 0), "foot.R": Vector3(-30, 0, 0)},
	"rise": {"spine": Vector3(-34, 0, 0), "chest": Vector3(-14, 8, 0), "head": Vector3(26, 0, 0),
		"upper_arm.L": Vector3(-34, 0, 30), "forearm.L": Vector3(44, 0, 0), "upper_arm.R": Vector3(46, 0, 30), "forearm.R": Vector3(46, 0, 0),
		"thigh.L": Vector3(68, 0, 10), "shin.L": Vector3(-84, 0, 0), "thigh.R": Vector3(22, 0, 12), "shin.R": Vector3(-62, 0, 0)},
	# over the front with nothing on the road yet: hands out past his head, legs left behind so no knee gets there first
	"dive_in": {"spine": Vector3(-8, 0, 0), "chest": Vector3(-4, 0, 0), "head": Vector3(30, 0, 0),
		"upper_arm.L": Vector3(134, 0, 22), "forearm.L": Vector3(28, 0, 0), "upper_arm.R": Vector3(114, 0, 34), "forearm.R": Vector3(42, 0, 0),
		"thigh.L": Vector3(14, 0, 8), "shin.L": Vector3(-38, 0, 0), "thigh.R": Vector3(-10, 0, 12), "shin.R": Vector3(-56, 0, 0)},
	# the elbows fold under the first hit, and the forearms take him
	"forearms": {"spine": Vector3(8, 0, 4), "chest": Vector3(10, 0, 0), "neck": Vector3(22, 0, 0), "head": Vector3(40, 0, 0),
		"upper_arm.L": Vector3(108, 0, 28), "forearm.L": Vector3(94, 0, 0), "upper_arm.R": Vector3(90, 0, 40), "forearm.R": Vector3(104, 0, 0),
		"thigh.L": Vector3(-14, 0, 8), "shin.L": Vector3(-54, 0, 0), "thigh.R": Vector3(2, 0, 16), "shin.R": Vector3(-92, 0, 0)},
	# over on one shoulder and still sliding: the top arm flung across, one leg drawn up, the other trailing
	"side_slide": {"spine": Vector3(-6, 0, 14), "chest": Vector3(-4, 12, 10), "neck": Vector3(4, 0, -12), "head": Vector3(16, 0, -16),
		"upper_arm.L": Vector3(128, 0, 24), "forearm.L": Vector3(34, 0, 0), "upper_arm.R": Vector3(56, 0, 76), "forearm.R": Vector3(46, 0, 0),
		"thigh.L": Vector3(28, 0, 7), "shin.L": Vector3(-70, 0, 0), "thigh.R": Vector3(0, 0, 8), "shin.R": Vector3(-28, 0, 0)},
	# hands under his shoulders, shoving the road away, one knee coming up under him
	"push": {"spine": Vector3(2, 0, 6), "chest": Vector3(2, 0, 0), "neck": Vector3(8, 0, 0), "head": Vector3(22, 8, 0),
		"upper_arm.L": Vector3(68, 0, 28), "forearm.L": Vector3(46, 0, 0), "hand.L": Vector3(52, 0, 0), "upper_arm.R": Vector3(52, 0, 34), "forearm.R": Vector3(66, 0, 0), "hand.R": Vector3(52, 0, 0),
		"thigh.L": Vector3(46, 0, 8), "shin.L": Vector3(-92, 0, 0), "thigh.R": Vector3(8, 0, 8), "shin.R": Vector3(-28, 0, 0)},
	# out of the roll low, one foot forward and a hand down, still going
	"lunge": {"spine": Vector3(-26, 0, 10), "chest": Vector3(-10, -12, 8), "neck": Vector3(12, 0, 0), "head": Vector3(22, 0, 0),
		"upper_arm.L": Vector3(50, 0, 24), "forearm.L": Vector3(22, 0, 0), "hand.L": Vector3(58, 0, 0), "upper_arm.R": Vector3(16, 0, 36), "forearm.R": Vector3(50, 0, 0),
		"thigh.L": Vector3(84, 0, 8), "shin.L": Vector3(-122, 0, 0), "thigh.R": Vector3(72, 0, 10), "shin.R": Vector3(-100, 0, 0)},
	# the rests: how he lies or sits when it is over, and the way up begins from whichever it was
	"prone_rest": {"spine": Vector3(10, 0, 6), "chest": Vector3(12, 0, 0), "neck": Vector3(10, 0, 0), "head": Vector3(22, 32, 0),
		"upper_arm.L": Vector3(150, 0, 34), "forearm.L": Vector3(46, 0, 0), "upper_arm.R": Vector3(34, 0, 46), "forearm.R": Vector3(94, 0, 0),
		"thigh.L": Vector3(0, 0, 6), "shin.L": Vector3(-24, 0, 0), "thigh.R": Vector3(22, 0, 14), "shin.R": Vector3(-78, 0, 0)},
	"curl": {"spine": Vector3(-20, 0, 0), "chest": Vector3(-12, 0, 0), "neck": Vector3(-6, 0, 10), "head": Vector3(-8, 0, 16),
		"upper_arm.L": Vector3(54, 0, -20), "forearm.L": Vector3(34, 0, 0), "upper_arm.R": Vector3(108, 0, 14), "forearm.R": Vector3(94, 0, 0),
		"thigh.L": Vector3(50, 0, 6), "shin.L": Vector3(-76, 0, 0), "thigh.R": Vector3(78, 0, 4), "shin.R": Vector3(-104, 0, 0)},
	"sit": {"spine": Vector3(-14, 0, 4), "chest": Vector3(-8, 0, 0), "neck": Vector3(-8, 0, 0), "head": Vector3(-14, 14, 0),
		"upper_arm.L": Vector3(-42, 0, 30), "forearm.L": Vector3(14, 0, 0), "hand.L": Vector3(-50, 0, 0), "upper_arm.R": Vector3(52, 0, 18), "forearm.R": Vector3(38, 0, 0),
		"thigh.L": Vector3(84, 0, 14), "shin.L": Vector3(-36, 0, 0), "thigh.R": Vector3(108, 0, 8), "shin.R": Vector3(-112, 0, 0)},
	# down on his backside off a fall backwards, leaning on both hands, knees up side by side
	"sat": {"spine": Vector3(-14, 0, 4), "chest": Vector3(-8, 0, 0), "neck": Vector3(-8, 0, 0), "head": Vector3(-14, 14, 0),
		"upper_arm.L": Vector3(-42, 0, 30), "forearm.L": Vector3(14, 0, 0), "hand.L": Vector3(-50, 0, 0), "upper_arm.R": Vector3(-30, 0, 34), "forearm.R": Vector3(22, 0, 0), "hand.R": Vector3(-50, 0, 0),
		"thigh.L": Vector3(86, 0, 7), "shin.L": Vector3(-22, 0, 0), "thigh.R": Vector3(98, 0, 7), "shin.R": Vector3(-66, 0, 0)},
	"supine": {"spine": Vector3(0, 0, 6), "chest": Vector3(4, 0, 0), "neck": Vector3(-4, 0, 0), "head": Vector3(-8, 26, 0),
		"upper_arm.L": Vector3(20, 0, 66), "forearm.L": Vector3(56, 0, 0), "upper_arm.R": Vector3(58, 0, 14), "forearm.R": Vector3(100, 0, 0),
		"thigh.L": Vector3(34, 0, 9), "shin.L": Vector3(-72, 0, 0), "thigh.R": Vector3(12, 0, 12), "shin.R": Vector3(-24, 0, 0)},
	"prop": {"spine": Vector3(-14, 0, 22), "chest": Vector3(-8, 8, 10), "neck": Vector3(4, 0, -8), "head": Vector3(10, 0, -12),
		"upper_arm.L": Vector3(24, 0, 44), "forearm.L": Vector3(18, 0, 0), "hand.L": Vector3(50, 0, 0), "upper_arm.R": Vector3(56, 0, 22), "forearm.R": Vector3(48, 0, 0),
		"thigh.L": Vector3(58, 0, 16), "shin.L": Vector3(-96, 0, 0), "thigh.R": Vector3(80, 0, 8), "shin.R": Vector3(-108, 0, 0)},
	"situp": {"spine": Vector3(-30, 0, 0), "chest": Vector3(-16, 0, 0), "neck": Vector3(12, 0, 0), "head": Vector3(16, 0, 0),
		"upper_arm.L": Vector3(58, 0, 14), "forearm.L": Vector3(30, 0, 0), "upper_arm.R": Vector3(32, 0, 26), "forearm.R": Vector3(16, 0, 0),
		"thigh.L": Vector3(108, 0, 12), "shin.L": Vector3(-112, 0, 0), "thigh.R": Vector3(82, 0, 10), "shin.R": Vector3(-96, 0, 0)},
}

## The plans. Each row: [share of the way down, metres of air under him, metres ahead, pitch (- is on his face), roll, turn (degrees),
## pose, how firmly the limbs hold it (rad/s: 5 is limp, 22 is braced), how firmly the trunk keeps to this row]
const PLANS: Dictionary = {
	# over the front at speed: hands, one shoulder, back, and out of it low on a foot and a hand
	"roll": [[0.0, 0.0, 0.0, -14.0, 0.0, 0.0, "reach", 14.0, 9.0], [0.2, 0.11, 0.05, -73.0, 22.0, 0.0, "dive_in", 22.0, 15.0], [0.36, 0.0, 0.18, -136.0, 34.0, 0.0, "tuck", 9.0, 20.0],
		[0.52, 0.0, 0.2, -226.0, 28.0, 0.0, "tuck", 8.0, 22.0], [0.66, 0.0, 0.17, -318.0, 40.0, 4.0, "tuck", 9.0, 24.0], [0.82, 0.0, 0.14, -398.0, 30.0, 20.0, "lunge", 14.0, 20.0], [1.0, 0.0, 0.04, -400.0, 22.0, 34.0, "lunge", 15.0, 16.0]],
	# hands, forearms, chest; the legs come over behind, and he goes on round on to one shoulder and slides before he shoves himself up
	"dive": [[0.0, 0.0, 0.0, -14.0, 0.0, 0.0, "reach", 14.0, 9.0], [0.2, 0.04, 0.12, -72.0, 8.0, 0.0, "dive_in", 22.0, 16.0], [0.36, 0.0, 0.26, -76.0, 10.0, 4.0, "forearms", 12.0, 24.0],
		[0.5, 0.0, 0.22, -84.0, 20.0, 26.0, "scorpion", 7.0, 18.0], [0.66, 0.0, 0.18, -78.0, 52.0, 56.0, "side_slide", 9.0, 17.0], [0.84, 0.0, 0.0, -64.0, 14.0, 60.0, "push", 18.0, 18.0], [1.0, 0.0, 0.0, -64.0, 14.0, 60.0, "push", 18.0, 18.0]],
	# thrown sideways: hand, shoulder and hip, and then over like a log, limbs flying, until he lies curled on his side
	"hip": [[0.0, 0.0, 0.0, -10.0, 8.0, 0.0, "reach", 13.0, 9.0], [0.2, 0.1, 0.1, -24.0, 53.0, 16.0, "side", 18.0, 15.0], [0.36, 0.03, 0.16, -8.0, 76.0, 56.0, "side", 9.0, 24.0],
		[0.48, 0.1, 0.2, 0.0, 84.0, 170.0, "flung", 9.0, 22.0], [0.62, 0.09, 0.16, 0.0, 84.0, 306.0, "flung", 9.0, 26.0], [0.76, 0.04, 0.05, -6.0, 82.0, 372.0, "curl", 14.0, 28.0], [1.0, 0.0, 0.0, -6.0, 86.0, 362.0, "curl", 14.0, 20.0]],
	# knocked over backwards: arms back for the road, shoulders down, and up again to sit where it left him, propped on one hand
	"seat": [[0.0, 0.0, 0.0, 12.0, 0.0, 0.0, "thrown", 13.0, 9.0], [0.2, 0.14, -0.1, 58.0, 8.0, 0.0, "thrown", 18.0, 16.0], [0.36, 0.0, -0.16, 88.0, 12.0, 0.0, "back", 7.0, 24.0],
		[0.54, 0.0, -0.22, 64.0, 14.0, 0.0, "back", 9.0, 18.0], [0.72, 0.0, -0.14, 30.0, 8.0, 8.0, "sit", 13.0, 20.0], [1.0, 0.0, 0.0, 22.0, 6.0, 12.0, "sit", 14.0, 20.0]],
	# struck from the front: off his feet and on to his back, head away from the blow, a slide, and there he lies looking up
	"blown": [[0.0, 0.0, 0.0, 0.0, 0.0, 0.0, "struck", 13.0, 9.0], [0.12, 0.14, 0.1, -34.0, 4.0, 110.0, "struck", 13.0, 17.0], [0.24, 0.17, 0.18, -68.0, 8.0, 180.0, "struck", 11.0, 20.0],
		[0.36, 0.0, 0.24, -92.0, 6.0, 180.0, "sprawl", 6.0, 24.0], [0.54, 0.0, 0.2, -87.0, 8.0, 184.0, "sprawl", 6.0, 16.0], [0.76, 0.0, 0.1, -90.0, 5.0, 190.0, "supine", 9.0, 18.0], [1.0, 0.0, 0.0, -90.0, 3.0, 194.0, "supine", 10.0, 17.0]],
	# struck from behind: thrown on to his hands and chest, arms and legs coming after him, and the slide turns him on to his side
	"hurled": [[0.0, 0.0, 0.0, -6.0, 0.0, 0.0, "whip", 13.0, 9.0], [0.12, 0.13, 0.1, -36.0, 4.0, 0.0, "whip", 13.0, 17.0], [0.24, 0.17, 0.18, -70.0, 6.0, 0.0, "whip", 12.0, 20.0],
		[0.36, 0.0, 0.24, -76.0, 12.0, 0.0, "forearms", 11.0, 24.0], [0.52, 0.0, 0.2, -84.0, 24.0, 18.0, "slide", 8.0, 16.0], [0.68, 0.0, 0.14, -78.0, 56.0, 52.0, "side_slide", 9.0, 17.0], [0.84, 0.0, 0.0, -64.0, 16.0, 56.0, "push", 18.0, 18.0], [1.0, 0.0, 0.0, -64.0, 16.0, 56.0, "push", 18.0, 18.0]],
	# thrown high and fast: heels over head with the blow, on to shoulder and hip, feet first along the road, and the slide sits him up
	"tossed": [[0.0, 0.0, 0.0, -34.0, 10.0, 0.0, "loose", 9.0, 26.0], [0.1, 0.0, 0.05, -98.0, 28.0, 14.0, "loose", 7.0, 26.0], [0.22, 0.0, 0.1, -170.0, 44.0, 34.0, "loose", 7.0, 26.0],
		[0.36, 0.0, 0.16, -242.0, 42.0, 50.0, "skid", 8.0, 26.0], [0.56, 0.0, 0.16, -262.0, 40.0, 64.0, "skid", 7.0, 20.0], [0.8, 0.0, 0.08, -316.0, 12.0, 80.0, "sit", 10.0, 16.0], [1.0, 0.0, 0.0, -334.0, 8.0, 84.0, "sit", 11.0, 14.0]],
	# too slow to be thrown: a hand out to the side, down on to that hip and forearm, and a short slide sitting on it
	"knees": [[0.0, 0.0, 0.0, -14.0, 0.0, 0.0, "reach", 14.0, 9.0], [0.22, 0.1, 0.08, -46.0, 22.0, 12.0, "reach", 17.0, 15.0], [0.36, 0.0, 0.14, -12.0, 52.0, 24.0, "skid", 11.0, 20.0],
		[0.52, 0.0, 0.14, 34.0, 48.0, 36.0, "skid", 9.0, 18.0], [0.74, 0.0, 0.1, 36.0, 44.0, 48.0, "sit", 11.0, 16.0], [1.0, 0.0, 0.03, 24.0, 40.0, 60.0, "prop", 16.0, 14.0]],
}
const IMPACT := 0.36 ## share of the way down at which he hits, in every plan
## Where each plan leaves him.
const RESTS: Dictionary = {"roll": "kneel", "dive": "prone", "hurled": "prone", "hip": "side", "seat": "sit", "tossed": "sit", "blown": "back", "knees": "prop"}
## And the way up from there: [share of the getting up at which he is in it, pose, trunk pitch in radians (- forward)]
const WAYS: Dictionary = {
	"kneel": [[0.14, "plant", -0.85], [0.56, "rise", -0.24]],
	"crouch": [[0.24, "plant", -1.25], [0.62, "rise", -0.24]],
	"prop": [[0.22, "prop", -0.3], [0.46, "plant", -0.96], [0.76, "rise", -0.24]],
	"prone": [[0.18, "push", -1.1], [0.44, "plant", -0.96], [0.76, "rise", -0.24]],
	"side": [[0.26, "prop", -0.35], [0.48, "plant", -0.96], [0.76, "rise", -0.24]],
	"sit": [[0.28, "situp", -0.3], [0.5, "plant", -0.96], [0.78, "rise", -0.24]],
	"back": [[0.22, "situp", -0.5], [0.44, "plant", -1.1], [0.76, "rise", -0.24]],
}
## Metres his hips stay off the road where he rests upright on a knee or his backside.
const REST_HIPS: Dictionary = {"kneel": 0.34, "sit": 0.17}
const SLIDE := 0.47 ## seconds from the hit to the end of the plan, when there is time: he is never done moving while he still slides

## Bone, its parent, and how far the middle of it stays from a pole's steel: hips to head, hips to toes and out to the shoulders
const SOLID: Array = [[0, 1, 0.13], [1, 2, 0.13], [2, 3, 0.11], [3, 4, 0.11], [0, 8, 0.12], [8, 9, 0.11], [9, 10, 0.09], [0, 14, 0.12], [14, 15, 0.11], [15, 16, 0.09], [2, 5, 0.13], [2, 11, 0.13]]
const DODGE_RATE := 9.0 ## m/s at the most that he is moved off a pole
const HIPS_STEP := 0.097 ## metres his hips may move in one picture, the fall's own motion and the move off a pole together
const LOOK_AHEAD := 0.12 ## seconds before he gets to it that he begins to move over

## Captured takes: falls.res beside the skate clips. 17 quaternions and where the hips are, 60 a second.
const STRIDE := 71
const SWAP: PackedInt32Array = [0, 1, 2, 3, 4, 11, 12, 13, 14, 15, 16, 5, 6, 7, 8, 9, 10] ## left for right
const HIPS_UP := 0.866 ## tools/mocap.py REST[0].y: the body the takes were measured on
const PROUD_WINDOW := 0.22 ## seconds either side of the landing in which the jump button buys the kip-up
const SWING := 0.3 ## radians a second of turning on the road for every metre a second he still slides
const UP_OFF: Dictionary = {"prone": "push", "back": "situp", "side": "prop"} ## what he begins to do about it
static var _lib: Dictionary = {} ## folder -> takes
static var _turns: Dictionary = {} ## plan -> how often one has been taken for it: never the same one twice running
var take := "" ## which take he is in; "" means the plans
var _touch := -1.0 ## when a hand or his hips first met the road in this take
var proud := false ## he asked for the kip-up in time
var _cap: Dictionary = {}
var _mirror := false
var _rate := 1.0
var _at0 := Vector3.ZERO ## hips over the ground as the fall began
var _turn0 := Quaternion.IDENTITY
var _pressed_at := -9.0
var _kip_yaw := NAN
var _worn: Array[Quaternion] = [] ## what the take put on him last: whatever follows starts from that
var _off: Array[Quaternion] = [] ## from the take's first picture to how he stood, fading out
var _bracing := -1 ## which arm goes out for the road
var _swung := 0.0 ## how far the slide has turned him

var kind := ""
var rest := "" ## which of WAYS he gets up by
var _rest_hips := 0.0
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
var _scuffed := 0 ## bits: hips, left hand, right hand have thrown their dust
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
var _hips_were := Vector3.INF ## where the fall had his hips a picture ago, from the ground point
var dodge := Vector3.ZERO ## how far the drawn body stands off where the fall has it, so that no pole is in him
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
	rest = RESTS[how]
	_rest_hips = 0.0
	_scuffed = 0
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
	dodge = Vector3.ZERO
	_hips_were = Vector3.INF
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
	_choose(how, facing, ground, drift)


static func _takes() -> Dictionary:
	var folder: String = RiderVisual.skate_dir
	if not _lib.has(folder):
		var path := folder.path_join("falls.res")
		_lib[folder] = load(path).get_meta("clips") if ResourceLoader.exists(path) else {}
	return _lib[folder]


## The next take that fits this plan, mirrored if that puts him down on the side asked for.
func _choose(how: String, facing: Quaternion, ground: Vector3, drift: Vector3) -> void:
	take = ""
	_cap = {}
	proud = false
	_pressed_at = -9.0
	_touch = -1.0
	_kip_yaw = NAN
	_worn = []
	_off = []
	_bracing = -1
	_swung = 0.0
	if absf(drift.y) > 4.0: # off a jump: nothing was captured that he could be in the middle of
		return
	var fits: Array[String] = []
	var all := _takes()
	for name: String in all:
		if how in String(all[name].kinds).split(" "):
			fits.append(name)
	if fits.is_empty():
		return
	take = fits[int(_turns.get(how, 0)) % fits.size()]
	_turns[how] = int(_turns.get(how, 0)) + 1
	_cap = all[take]
	_mirror = float(_cap.side) != side
	rest = "sit" if how == "seat" else "crouch" if _cap.rest == "kneel" else _cap.rest # out of a roll: low, a hand down first
	_at0 = at - ground
	_turn0 = facing.normalized()


## One picture of a take: bones from their parents into `out`, hips offset and height over the floor returned.
func _sample(clip: Dictionary, time: float, mirror: bool, out: Array[Quaternion]) -> Vector3:
	var data: PackedFloat32Array = clip.data
	var last := data.size() / STRIDE - 1
	var f := clampf(time * 60.0, 0.0, float(last))
	var i := int(f)
	var a := i * STRIDE
	var b := mini(i + 1, last) * STRIDE
	var w := f - i
	for k in 17:
		var from := (SWAP[k] if mirror else k) * 4
		var q := Quaternion(data[a + from], data[a + from + 1], data[a + from + 2], data[a + from + 3]).normalized().slerp(
				Quaternion(data[b + from], data[b + from + 1], data[b + from + 2], data[b + from + 3]).normalized(), w)
		out[k] = Quaternion(q.x, -q.y, -q.z, q.w) if mirror else q
	var hips := Vector3(data[a + 68], data[a + 69], data[a + 70]).lerp(Vector3(data[b + 68], data[b + 69], data[b + 70]), w)
	if mirror:
		hips.x = -hips.x
	return hips


## Half over a ledge: a take was made on a flat floor, and the plans know better.
func _on_an_edge(road: Vector3) -> bool:
	for y in floors:
		if absf(y - road.y) > 0.3:
			return true
	return false


## Put him in the picture: the trunk turned `spin`, the hips `off` from `over`, so low that whatever is lowest touches the road.
func _pose_at(spin: Quaternion, off: Vector3, over: Vector3, road: Vector3, normal: Vector3) -> Vector3:
	_forward()
	turn = spin
	var scale := _man.rest_position(0).y / HIPS_UP
	var need := -9.0
	for i in 17:
		var step_up := clampf(floors[i] - road.y, -0.3, 0.3) if floors.size() == 17 else 0.0
		need = maxf(need, FLESH[i] - (turn * _model[i]).dot(normal) + step_up)
	return over + Vector3(off.x, 0.0, off.z) * scale + normal * (need + off.y * scale)


func _carry(delta: float, to: Vector3, road: Vector3, normal: Vector3) -> void:
	var before := joints.duplicate()
	_hips_v = (to - at) / maxf(delta, 0.001)
	var went := to - at
	at = to
	for i in 17:
		joints[i] = at + turn * _model[i]
	_vel.resize(17)
	for chain: Array in LIMBS: # a limb dead straight has no elbow to point, and the next picture would pick the other side
		var a: int = chain[0]
		var line := (joints[chain[2]] - joints[a]).normalized()
		var way := turn * (Vector3.BACK if a == 5 or a == 11 else Vector3.FORWARD) + normal
		way -= line * way.dot(line)
		var out := joints[chain[1]] - joints[a]
		out -= line * out.dot(line)
		if out.length() < 0.045:
			joints[chain[1]] += (out + way.normalized() * 0.05).normalized() * 0.045 - out
	if not _cap.is_empty() and not proud:
		_brace_hands(road, normal)
	_settle(before, went, delta, road, normal)


## Nothing on a limb crosses the picture faster than a limb can, and none of it is in the road.
func _settle(before: PackedVector3Array, went: Vector3, delta: float, road: Vector3, normal: Vector3) -> void:
	for chain: Array in LIMBS:
		for i: int in [chain[1], chain[2]]:
			joints[i] = before[i] + went + (joints[i] - before[i] - went).limit_length(15.0 * delta)
			joints[i] += normal * maxf((_under(i, joints[i], road) - joints[i]).dot(normal) + FLESH[i] * 0.8, 0.0)
		# and its bones keep their length, or the elbow that is drawn is another one than this
		var a: int = chain[0]
		for i: int in [chain[1], chain[2]]:
			var from := joints[a if i == chain[1] else chain[1]]
			var long := _man.rest_position(i).distance_to(_man.rest_position(a if i == chain[1] else chain[1]))
			joints[i] = from + (joints[i] - from).normalized() * long
		for i: int in [chain[1], chain[2]]: # and a flailing arm that had to be put back together is still no quicker than an arm
			joints[i] = before[i] + went + (joints[i] - before[i] - went).limit_length(18.0 * delta)
	for i in 17:
		_vel[i] = ((joints[i] - before[i]) / maxf(delta, 0.001)).limit_length(16.0)
	_turn_v = Vector3.ZERO


## A step of a captured fall. Time runs as it did for the actor, only sped or slowed to be down when the plans would be.
func _play(delta: float, ground: Vector3, normal: Vector3, drift: Vector3) -> void:
	var raw: Array[Quaternion] = []
	raw.resize(17)
	# at the first touch of the road the take stands still, so that it is seen, and then makes the time up
	var held := _touch >= 0.0 and _t < _touch + HOLD
	var seen := _t if _touch < 0.0 else _touch if held else _t - HOLD * (1.0 - smoothstep(_touch + HOLD, _touch + HOLD + CATCH_UP, _t))
	var off := _sample(_cap, seen * _rate, _mirror, raw)
	var gone := smoothstep(0.0, 0.26, _t) # the first of it is still the man who was riding
	var stood := _shove
	_make_way(delta, drift)
	var over := _shove - stood - (_shove - stood).limit_length(8.0 * delta) # a captured body has no springs to take a shove
	_shove -= over
	at -= over
	for i in 17:
		joints[i] -= over
	var yaw := Quaternion(Vector3.UP, _yaw + _veer + (PI if kind == "seat" else 0.0)) # who sits down goes backwards, whatever he faced
	if _off.is_empty(): # held as a difference, so that no bone ever changes its mind about which way round to go
		_off.append((_turn0 * (yaw * raw[0]).inverse()).normalized())
		for i in range(1, 17):
			_off.append((_from[i] * raw[i].inverse()).normalized())
	for i in range(1, 17):
		pose[i] = _off[i].slerp(Quaternion.IDENTITY, gone) * raw[i]
	pose[0] = Quaternion.IDENTITY
	var spin := (_off[0].slerp(Quaternion.IDENTITY, gone) * yaw * raw[0]).normalized()
	if kind == "seat": # the actors go flat; a skater sitting down backwards comes up on to his seat as he slides
		var up_on := smoothstep(0.08, 0.42, _t - float(_cap.hit) / _rate)
		var sat: Array[Quaternion] = _poses["sat"]
		for i in range(1, 17):
			pose[i] = pose[i].slerp(sat[i], up_on)
		spin = spin.slerp(yaw * Quaternion(Vector3.UP, PI) * Quaternion(Vector3.RIGHT, deg_to_rad(24.0)), up_on)
	# The take was made standing still on a mat. He is not: what speed he has left swings him round as he slides, and before
	# it is gone he is already getting something under him.
	var lands := float(_cap.hit) / _rate
	_swung += side * minf(Vector2(drift.x, drift.z).length(), 9.0) * SWING * (0.5 if brief else 1.0) * delta * smoothstep(lands - 0.05, lands + 0.15, _t)
	spin = Quaternion(Vector3.UP, _swung) * spin
	if UP_OFF.has(rest) and kind != "seat" and kind != "hip": # who rolled on to his side stays down
		var up_on := smoothstep(lands + 0.12, lands + 0.62, _t)
		var shove: Array[Quaternion] = _poses[UP_OFF[rest]]
		for i: int in [1, 2, 3, 4, 5, 6, 7, 11, 12, 13]: # the arms and the back; his legs stay where they landed
			pose[i] = pose[i].slerp(shove[i], up_on * 0.7)
		var head := spin * Vector3.UP
		var axis := head.cross(Vector3.UP)
		if axis.length() > 0.2:
			spin = Quaternion(axis.normalized(), 0.42 * up_on) * spin
	if kind == "seat": # back on his hands, then forward off them: nobody who is all right stays leaning there
		var rise := smoothstep(lands + 0.24, lands + 0.84, _t)
		var forward: Array[Quaternion] = _poses["situp"]
		for i in range(1, 17):
			pose[i] = pose[i].slerp(forward[i], rise * 0.45)
		spin = spin.slerp(yaw * Quaternion(Vector3.UP, PI) * Quaternion(Vector3.RIGHT, deg_to_rad(8.0)), rise)
	elif rest != "crouch": # one leg works while he slides: the knee comes up if he is on his back, the heel if he is on his front
		var draws := smoothstep(lands + 0.06, lands + 0.5, _t)
		var thigh := 8 if side > 0.0 else 14
		if rest == "back":
			pose[thigh] = Quaternion(Vector3.RIGHT, 0.55 * draws) * pose[thigh]
		pose[thigh + 1] = Quaternion(Vector3.RIGHT, -1.1 * draws) * pose[thigh + 1]
	var done := _t - lands - 0.2 # and all the while he is winded: two sways a quarter turn apart never stop at once
	if done > 0.0:
		var sway := 0.095 * smoothstep(0.0, 0.15, done)
		spin = Quaternion(yaw * Vector3.FORWARD, sin(done * 10.0) * sway) * Quaternion(Vector3.UP, (cos(done * 10.0) - 1.0) * sway) * spin
		var heave := sin(done * 9.0) * 0.16 * smoothstep(0.0, 0.1, done)
		pose[2] = Quaternion(Vector3.RIGHT, heave) * pose[2]
		pose[4] = Quaternion(Vector3.RIGHT, -heave * 1.6) * pose[4]
	# winded is not frozen: he shakes his head, and the arm that is over him drags in under him to push with
	var settled := maxf(lands + 0.3, SETTLED) # (the roll's take calls its own start the hit)
	var winded := 0.0 if brief or rest == "prone" or rest == "back" or kind == "seat" else smoothstep(settled, settled + 0.16, _t) # a short fall has no time to lie
	if winded > 0.0:
		var since := _t - settled
		pose[3] = Quaternion(Vector3.UP, sin(since * 13.0) * 0.35 * winded) * pose[3]
		pose[4] = Quaternion(Vector3.RIGHT, 0.45 * sin(since * 7.0) * winded) * pose[4]
		var drag := smoothstep(settled + 0.02, settled + 0.4, _t) * float(not brief and rest != "prone" and rest != "back" and kind != "seat") # (those already work their way up)
		if rest != "side" and kind != "hip": # on his side that arm is the top one, and would hang in the air
			var arm := 5 if side < 0.0 else 11
			for i in 3:
				pose[arm + i] = pose[arm + i].slerp(_poses["push"][arm + i], drag * 0.85)
		# what is seen from any side: the upper knee comes up under him, and his shoulders begin to leave the road
		if rest != "prone": # (on his front a knee out to the side is a frog)
			var knee := 8 if side > 0.0 else 14
			pose[knee + 1] = Quaternion(Vector3.RIGHT, -0.9 * drag) * pose[knee + 1]
		var lift := (spin * Vector3.UP).cross(Vector3.UP)
		if lift.length() > 0.2 and kind != "hip": # on his side that would raise the top arm
			spin = Quaternion(lift.normalized(), 0.25 * drag) * spin
	if kind == "hip" and not brief: # down on his side: the upper heel comes up to him and the hips roll with it
		var draws := smoothstep(SETTLED - 0.08, SETTLED + 0.24, _t)
		var shin := 9 if side > 0.0 else 15
		pose[shin] = Quaternion(Vector3.RIGHT, -1.1 * draws) * pose[shin]
		pose[4] = Quaternion(Vector3.RIGHT, 0.5 * sin(PI * draws)) * pose[4]
		spin = Quaternion(yaw * Vector3.FORWARD, 0.3 * side * draws) * spin
	if _worn.size() == 17 and not held and _t < TUMBLE:
		var late := 1.0 - exp(-FOLLOW * delta)
		for i in LATE:
			pose[i] = _worn[i].slerp(pose[i], late)
	var turns := turn.angle_to(spin) # an actor's somersault at our pace would take his head off between two pictures
	var most := (13.0 if kind == "roll" else 9.5) * delta
	if turns > most:
		spin = turn.slerp(spin, most / turns)
	var want := _pose_at(spin, yaw * off, ground + _shove, ground, normal)
	var to := (ground + _at0 + _shove).lerp(want, gone) # over the road he eases in; down to it he goes as fast as his pose does
	to += normal * (want - to).dot(normal) * smoothstep(0.0, 0.1, _t)
	var drop := (at - to).dot(normal) - 4.5 * delta # nor does he come down faster than a man falls
	if drop > 0.0 and _t < 0.45 and kind != "roll":
		to += normal * drop
	_carry(delta, to, ground, normal)
	_worn = pose.duplicate()
	if _touch < 0.0 and _t > 0.08 and kind != "seat": # sitting down, the hand braced behind him is the picture
		for i: int in [0, 7, 13]:
			if (joints[i] - _under(i, joints[i], ground)).dot(normal) < FLESH[i] + 0.06:
				_touch = _t
	_lying = 0.0
	_round_posts()
	_hold_off(delta, ground)
	base = ground
	_drift = drift


## A hand takes the road before his trunk does: the actors did not always bother.
func _brace_hands(road: Vector3, normal: Vector3) -> void:
	var lands := float(_cap.hit) / _rate
	var weight := smoothstep(lands - 0.24, lands - 0.12, _t) * (1.0 - smoothstep(lands + 0.12, lands + 0.3, _t))
	if weight <= 0.0:
		return
	var falling := turn * Vector3.UP
	falling -= normal * falling.dot(normal)
	if _bracing < 0: # one arm, and he stays with it
		_bracing = 0 if (joints[5] - joints[11]).dot(normal) < 0.0 else 1
	var arm := _bracing
	var chain: Array = LIMBS[arm]
	var shoulder := joints[chain[0]]
	var under := shoulder + falling.limit_length(0.8) * 0.3 + (turn * Vector3.RIGHT).slide(normal) * (-0.12 if arm == 0 else 0.12)
	under -= normal * ((under - road).dot(normal) - FLESH[chain[2]])
	var elbow := joints[chain[1]]
	_reach(chain, joints[chain[2]].lerp(under, weight), normal)
	joints[chain[1]] = elbow.lerp(joints[chain[1]], weight) # the other elbow comes in with the hand, not ahead of it


## Put a hand somewhere with the arm it has: the elbow goes where both bones keep their length, up and behind.
func _reach(chain: Array, to: Vector3, normal: Vector3) -> void:
	var from := joints[chain[0]]
	var l1 := _man.rest_position(chain[1]).distance_to(_man.rest_position(chain[0]))
	var l2 := _man.rest_position(chain[2]).distance_to(_man.rest_position(chain[1]))
	var line := to - from
	var long := clampf(line.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.98)
	line = line.normalized()
	var along := (l1 * l1 - l2 * l2 + long * long) / (2.0 * long)
	var way := normal + turn * (Vector3.LEFT if chain[0] == 5 else Vector3.RIGHT) * 0.7
	way -= line * way.dot(line)
	joints[chain[1]] = from + line * along + way.normalized() * sqrt(maxf(l1 * l1 - along * along, 0.0))
	joints[chain[2]] = from + line * long


## Up off his back in one swing of the legs, and on to his feet where he will be stood.
func _kip(delta: float, up: float, ground: Vector3, normal: Vector3, stand: Transform3D) -> void:
	var clip: Dictionary = _takes().kip
	if is_nan(_kip_yaw):
		var head := turn * Vector3.UP
		_kip_yaw = atan2(-head.x, -head.z)
		_up_pose = pose.duplicate()
		_turn0 = turn
		_at0 = at - ground
	var raw: Array[Quaternion] = []
	raw.resize(17)
	var off := _sample(clip, up * float(clip.length), false, raw)
	var gone := smoothstep(0.0, 0.2, up)
	var home := smoothstep(0.6, 1.0, up)
	var ride: Array[Quaternion] = _poses["rise"]
	for i in range(1, 17):
		pose[i] = _up_pose[i].slerp(raw[i], gone).slerp(ride[i], home)
	var yaw := Quaternion(Vector3.UP, _kip_yaw)
	var spin := _turn0.slerp(yaw * raw[0], gone).slerp(stand.basis.get_rotation_quaternion(), home)
	var want := _pose_at(spin, yaw * off, ground, ground, normal)
	_carry(delta, (ground + _at0).lerp(want, gone).lerp(stand.origin, smoothstep(0.55, 1.0, up)), ground, normal)
	_hold_off(delta, ground)
	base = ground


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
	for n in 3: # a scuff where his hips or a hand first meet the street, once each, and nowhere else
		var j: int = [0, 7, 13][n]
		if up <= 0.0 and _t > 0.1 and _scuffed & (1 << n) == 0 and joints[j].y - ground.y < 0.3:
			_scuffed |= 1 << n
			VFX.burst(Vector3(joints[j].x, ground.y + 0.05, joints[j].z), "scuff")
	if not _cap.is_empty() and up <= 0.0 and (high > 0.8 or wait > 0.32 or aloft > 0.01 or _on_an_edge(ground)):
		if not _worn.is_empty():
			_from = _worn.duplicate()
		_cap = {} # over an edge, or thrown: the plans know what to do in the air
		take = ""
		rest = RESTS[kind]
	if not _cap.is_empty():
		_rate = clampf(float(_cap.length) / (0.5 if brief else 0.72), 0.85, 1.8 if brief else 1.45)
	if up <= 0.0 and Input.is_action_just_pressed("ollie"):
		_pressed_at = _t
	if not _cap.is_empty() and not proud and (rest == "back" or kind == "seat") and _takes().has("kip") and absf(_pressed_at - float(_cap.hit) / _rate) < PROUD_WINDOW:
		proud = true
	if up > 0.0 and proud:
		hit = 0.0
		_kip(delta, up, ground, normal, stand)
		_was_up = true
		return
	if not _cap.is_empty() and up <= 0.0:
		if _t * _rate >= float(_cap.hit):
			_hit_t += delta
		hit = _bump * smoothstep(0.0, 0.06, _hit_t) * (1.0 - smoothstep(0.08, 0.3, _hit_t))
		_play(delta, ground, normal, drift)
		return
	if down >= IMPACT:
		if _hit_t == 0.0 and kind in ["dive", "hurled"]: # his legs do not know he has stopped: up and over behind him
			for i: int in [9, 10, 15, 16]:
				_vel[i] += normal * _bump * (4.0 if (i < 12) == (side > 0.0) else 2.2) * (1.0 if i == 10 or i == 16 else 0.4)
		_hit_t += delta
		if not brief and kind in ["roll", "dive", "hurled", "knees"]: # the plan goes on for as long as the slide does, however soon the caller is through with it
			down = minf(down, IMPACT + _hit_t / SLIDE * (1.0 - IMPACT))
	hit = _bump * smoothstep(0.0, 0.06, _hit_t) * (1.0 - smoothstep(0.08, 0.3, _hit_t))
	var row := _row(down)
	if kind == "hip" and brief and float(row[5]) > 56.0:
		row[5] = lerpf(56.0, 0.0, clampf((float(row[5]) - 56.0) / 306.0, 0.0, 1.0)) # no time to go over: on to his side, and up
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
	var fold := hit * hit * (0.15 if kind == "dive" or kind == "hurled" else 0.75) # his forearms have those two
	pose[1] = Quaternion(Vector3.RIGHT, -fold * 0.5) * pose[1]
	pose[2] = Quaternion(Vector3.RIGHT, -fold * 0.35) * pose[2]
	pose[4] = Quaternion(Vector3.RIGHT, -fold * 0.4) * pose[4]
	if rest == "sit": # down and done for a moment: his back and shoulders heave
		var breath := sin(_t * 9.0) * 0.2 * smoothstep(0.7, 0.9, down) * (1.0 - smoothstep(0.0, 0.2, up))
		pose[2] = Quaternion(Vector3.RIGHT, breath) * pose[2]
		pose[4] = Quaternion(Vector3.RIGHT, -breath * 1.5) * pose[4]
	_make_way(delta, drift)
	firm = lerpf(firm, 24.0, aloft)
	var spin := Quaternion(Vector3.UP, _yaw + _veer) * Quaternion(Vector3.RIGHT, deg_to_rad(row[3])) * Quaternion(Vector3.BACK, deg_to_rad(-float(row[4]) * side)) \
			* Quaternion(Vector3.UP, _face * (1.0 - smoothstep(0.0, 0.3, down)) + deg_to_rad(float(row[5]) * -side))
	if kind == "hip" and not brief and up <= 0.0: # (the plan ends curled on one row: his shoulders begin to leave the road)
		var draws := smoothstep(SETTLED - 0.08, SETTLED + 0.24, _t)
		var shin := 9 if side > 0.0 else 15
		pose[shin] = Quaternion(Vector3.RIGHT, -0.9 * draws) * pose[shin]
		pose[4] = Quaternion(Vector3.RIGHT, 0.5 * sin(PI * draws)) * pose[4]
		var lift := (spin * Vector3.UP).cross(Vector3.UP)
		if lift.length() > 0.2:
			spin = Quaternion(lift.normalized(), LIFT * draws) * spin
	if aloft > 0.01: # he keeps his feet under him for as long as there is air under them
		var upright := Quaternion(Vector3.UP, _yaw + _veer) * Quaternion(Vector3.RIGHT, -0.24) * Quaternion(Vector3.UP, _face * (1.0 - smoothstep(0.0, 0.3, down)))
		spin = spin.slerp(upright, 0.85 * aloft)
	var ahead := Quaternion(Vector3.UP, _yaw + _veer) * Vector3(0, 0, -float(row[2]) * _carried)
	_brace = smoothstep(0.0, 0.1, down) * (1.0 - smoothstep(IMPACT, IMPACT + 0.2, down)) * float(high < 0.5) if up <= 0.0 else 0.0
	if kind == "blown" or kind == "hurled":
		_brace *= smoothstep(0.05, 0.2, down) # first he is hit, then he thinks of his hands
	_propped = smoothstep(0.74, 0.84, down) * float(rest in ["side", "prone"]) if up <= 0.0 else 0.0 # his hands keep the road until he gets up
	_rest_hips = float(REST_HIPS.get(rest, 0.0)) * smoothstep(0.56, 0.94, down) if up <= 0.0 else 0.0
	var feet := 1.0 - smoothstep(0.05, 0.22, down)
	if up > 0.0:
		if not _was_up:
			_was_up = true
			_up_pose = (pose if _worn.is_empty() else _worn).duplicate()
		# from however he lies to however he will ride, by the way that starts there
		var way: Array = WAYS[rest]
		var n := 0
		while n < way.size() - 1 and up > float(way[n][0]):
			n += 1
		var since := float(way[n - 1][0]) if n > 0 else 0.0
		var k := smoothstep(since, float(way[n][0]), up)
		var was: Array[Quaternion] = _up_pose
		if n > 0:
			was = _poses[way[n - 1][1]]
		var next: Array[Quaternion] = _poses[way[n][1]]
		for i in 17:
			pose[i] = was[i].slerp(next[i], k)
		var pitch := lerpf(float(way[maxi(n - 1, 0)][2]), float(way[n][2]), k)
		var rise_at := smoothstep(float(way[-2][0]), float(way[-1][0]) + 0.06, up)
		var get := smoothstep(0.0, 0.34, up)
		var home := stand.basis.get_rotation_quaternion()
		var nose := turn * Vector3.FORWARD
		var lying := nose if absf(nose.y) < 0.75 else (turn * Vector3.UP) * -signf(nose.y)
		var flat := Vector3(lying.x, 0.0, lying.z)
		var now := Quaternion(Vector3.UP, atan2(-flat.x, -flat.z)) if flat.length() > 0.05 else home
		var lean := -0.5 * side * (1.0 - rise_at) * (1.0 if rest in ["prone", "side", "prop"] else 0.4)
		var kneel := now.slerp(home, smoothstep(0.1, 0.85, up)) * Quaternion(Vector3.RIGHT, pitch) * Quaternion(Vector3.BACK, lean)
		spin = kneel
		steady = lerpf(11.0, 17.0, up)
		firm = 24.0
		var seated := rest == "sit" or rest == "back" # he stays on his backside while he sits up
		feet = smoothstep(0.28 if seated else 0.0, 0.6 if seated else 0.3, up)
		ahead *= 1.0 - get
		_shove *= 1.0 - get
	if turn.dot(spin) < 0.0:
		spin = -spin
	# nobody lets his head hit the road if his neck can help it; rolling over it, it is tucked in
	var head := joints[4]
	var gap := (_under(4, head, ground - Vector3.UP * high) - head).dot(normal) + FLESH[4]
	var held := clampf((gap + (0.16 if kind in ["dive", "hurled"] else 0.11)) * (5.0 if kind in ["dive", "hurled"] else 4.0), 0.0, 0.7) if kind != "roll" and kind != "seat" and down > 0.15 else 0.0
	_lift = lerpf(_lift, held, 1.0 - exp(-24.0 * delta))
	var tip := (head - joints[0]).cross(normal)
	if _lift > 0.005 and tip.length() > 0.05:
		for i: int in [1, 2, 3]:
			var frame := turn * _bone_q[Humanoid.PARENTS[i]]
			pose[i] = Quaternion((frame.inverse() * tip).normalized(), _lift * (0.3 if i < 3 else 0.6)) * pose[i]
	_lying = smoothstep(0.26, 0.5, down) if up <= 0.0 else 1.0 - 0.6 * smoothstep(0.3, 0.7, up)
	if rest == "kneel" or rest == "sit": # up on his knees or his backside, the thighs go forward again
		_lying *= 1.0 - 0.85 * (smoothstep(0.6, 0.8, down) if up <= 0.0 else 1.0)
	for n in 2: # the leg he lies on is the long one
		_spread[n] = lerpf(0.55, (0.24 if kind == "seat" else 0.4) if (n == 0) == (side > 0.0) else 0.14, _lying)
	var ticks := clampi(ceili(delta / TICK), 1, 8)
	var h := delta / ticks
	var start := base
	for n in ticks:
		var k := float(n + 1) / ticks
		_tick(h, start.lerp(ground, k), normal, drift, spin, ahead, high, float(row[1]), firm, steady, feet, up, stand)
	_round_posts()
	_hold_off(delta, ground)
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


## Whatever the springs and the takes make of him, a pole is solid: what is drawn is all of him moved aside by as little
## as clears every bone of his trunk and legs, to the side he was already moved to while that will do.
func _hold_off(delta: float, ground: Vector3) -> void:
	var own := Vector3.ZERO if _hips_were == Vector3.INF else joints[0] - ground - _hips_were
	_hips_were = joints[0] - ground
	var near: Array[Vector4] = []
	for post in posts:
		if Vector2(post.x - joints[0].x, post.z - joints[0].z).length() < 2.5:
			near.append(post)
	if near.is_empty() and dodge == Vector3.ZERO:
		return
	var seen := _as_drawn()
	var want := dodge * exp(-3.0 * delta) # back to where the fall has him, as soon as there is room
	if _inside(seen, near, want):
		want = dodge
		if _inside(seen, near, want):
			var first := dodge.normalized() if dodge.length() > 0.01 else Vector3.ZERO
			if first == Vector3.ZERO and not near.is_empty() and _passed_on.has(near[0]):
				first = _passed_on[near[0]]
			if first == Vector3.ZERO:
				first = Vector3(joints[0].x - near[0].x, 0.0, joints[0].z - near[0].z).normalized()
			var found := false
			for far in range(1, 36):
				for turned: int in [0, 1, -1, 2, -2, 3, -3, 4, -4, 5, -5, 6, -6, 7, -7, 8]:
					var there := dodge + first.rotated(Vector3.UP, turned * PI / 8.0) * (far * 0.035)
					if not _inside(seen, near, there):
						want = there
						found = true
						break
				if found:
					break
	var step := (want - dodge).limit_length(DODGE_RATE * delta)
	var both := own + step
	var most := maxf(HIPS_STEP, own.length())
	if both.length() > most:
		step = both.limit_length(most) - own
	dodge += step


## The joints as they will be drawn: a leg is solved from hip to foot with its own lengths, so a knee that was nudged
## about here may come out somewhere else.
func _as_drawn() -> PackedVector3Array:
	var out := joints.duplicate()
	for chain: Array in [LIMBS[2], LIMBS[3]]:
		var from := joints[chain[0]]
		var l1 := _man.rest_position(chain[1]).distance_to(_man.rest_position(chain[0]))
		var l2 := _man.rest_position(chain[2]).distance_to(_man.rest_position(chain[1]))
		var line := joints[chain[2]] - from
		var long := clampf(line.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.001)
		line = line.normalized()
		var way := joints[chain[1]] - (from + joints[chain[2]]) * 0.5
		way -= line * way.dot(line)
		var along := (l1 * l1 - l2 * l2 + long * long) / (2.0 * long)
		out[chain[1]] = from + line * along + way.normalized() * sqrt(maxf(l1 * l1 - along * along, 0.0))
		out[chain[2]] = from + line * long
	return out


## Would any of his trunk or legs be in one of these with all of him moved `by`?
func _inside(seen: PackedVector3Array, near: Array[Vector4], by: Vector3) -> bool:
	var coming := Vector2(_hips_v.x, _hips_v.z) * LOOK_AHEAD
	for post in near:
		var foot := Vector2(post.x - by.x, post.z - by.z)
		for bone: Array in SOLID:
			var a := Vector2(seen[bone[0]].x, seen[bone[0]].z)
			var b := Vector2(seen[bone[1]].x, seen[bone[1]].z)
			var room := post.w + float(bone[2])
			# where he is, and where he is about to be
			if Geometry2D.get_closest_point_to_segment(foot, a, b).distance_to(foot) < room or Geometry2D.get_closest_point_to_segment(foot - coming, a, b).distance_to(foot - coming) < room:
				return true
	return false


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
	if up <= 0.0 and drop < 0.05:
		var uneven := 0.0 # half over an edge he lies on what there is, he does not kneel on air
		for i in floors.size():
			uneven = maxf(uneven, absf(floors[i] - floors[0]))
		if uneven < 0.15:
			high = maxf(high, _rest_hips)
	var goal := road + ahead + _shove + normal * high
	if _rest_hips > 0.0: # winded: his weight goes back and forth over his hands
		goal += (spin * Vector3.FORWARD).slide(normal).normalized() * sin(_t * 8.0) * 0.035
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
	if up <= 0.0 and drop < 0.05 and feet <= 0.0 and (_rest_hips <= 0.0 or (at - goal).dot(normal) > 0.03) and deep < -air - 0.01: # up on knees or hands he is meant to be clear of it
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
				if rest == "sit" or rest == "back": # sat up, the hand is beside the hip that side, not ahead of him
					under = a + turn * Vector3.RIGHT * 0.2 * side
				under -= normal * ((under - road).dot(normal) - FLESH[end])
				var long := 0.16 if rest == "back" else 0.14 if rest == "prone" else 0.28 if rest == "sit" else 0.0 # sitting or shoving up first, the hand has the road longer
				to = to.lerp(under, smoothstep(0.0, 0.08, up) * (1.0 - smoothstep(0.42 + long, 0.62 + long, up)))
				tone = lerpf(tone, 60.0, 1.0 - smoothstep(0.35 + long, 0.5 + long, up))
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
