class_name Poses
extends RefCounted
## Pose library. Values are Euler degrees in body space (model faces -Z, +X is its right),
## applied on top of a canonical "arms hanging, legs straight" stance, so they read the same on every rig.
##
## Torso bones (hips spine chest neck head): Vector3(x, y, z)
##   x < 0 bends forward, y > 0 turns left, z > 0 leans left.
## Limb bones: Vector3(flex, yaw, out), mirrored per side
##   flex > 0 swings forward (elbows: flex > 0 bends; knees: flex < 0 bends),
##   yaw > 0 rotates outward, out > 0 lifts away from the body.
## "_hips": Vector3 offset in metres for a 1.8 m body.

const IDLE: Dictionary = {
	"spine": Vector3(-2, 0, 0), "chest": Vector3(1, 0, 0), "head": Vector3(-1, 0, 0),
	"upper_arm.L": Vector3(2, 0, 3), "upper_arm.R": Vector3(2, 0, 3),
	"forearm.L": Vector3(14, 0, 0), "forearm.R": Vector3(14, 0, 0),
}

## Static poses reachable through Humanoid.set_pose().
const LIBRARY: Dictionary = {
	"idle": IDLE,
	"ride": {
		"hips": Vector3(-6, 0, 0), "spine": Vector3(-13, 0, 0), "chest": Vector3(-8, 0, 0),
		"neck": Vector3(6, 0, 0), "head": Vector3(8, 0, 0),
		"upper_arm.L": Vector3(24, 10, 34), "forearm.L": Vector3(34, 0, 0),
		"upper_arm.R": Vector3(-4, 0, 38), "forearm.R": Vector3(30, 0, 0),
		"hand.L": Vector3(8, 0, -6), "hand.R": Vector3(8, 0, -6),
	},
	"air": {
		"spine": Vector3(-20, 0, 0), "chest": Vector3(-10, 0, 0), "head": Vector3(12, 0, 0),
		"upper_arm.L": Vector3(48, 10, 56), "forearm.L": Vector3(52, 0, 0),
		"upper_arm.R": Vector3(-14, -10, 68), "forearm.R": Vector3(40, 0, 0),
	},
	"grab": {
		"hips": Vector3(-10, 0, 0), "spine": Vector3(-24, 0, 0), "chest": Vector3(-14, 0, 0),
		"neck": Vector3(12, 0, 0), "head": Vector3(18, 0, 0),
		"upper_arm.L": Vector3(30, 10, 92), "forearm.L": Vector3(45, 0, 0),
		"upper_arm.R": Vector3(-20, -10, 100), "forearm.R": Vector3(32, 0, 0),
	},
	"grind": {
		"hips": Vector3(-8, 0, 0), "spine": Vector3(-18, 0, 0), "chest": Vector3(-6, 0, 0),
		"head": Vector3(10, 0, 0),
		"upper_arm.L": Vector3(30, 0, 34), "forearm.L": Vector3(44, 0, 0),
		"upper_arm.R": Vector3(-14, 0, 36), "forearm.R": Vector3(48, 0, 0),
	},
	"manual": {
		"spine": Vector3(-8, 0, 0), "chest": Vector3(2, 0, 0),
		"upper_arm.L": Vector3(44, 0, 50), "forearm.L": Vector3(36, 0, 0),
		"upper_arm.R": Vector3(-22, 0, 62), "forearm.R": Vector3(34, 0, 0),
	},
	"push": {
		"spine": Vector3(-10, 0, 0), "chest": Vector3(-6, 0, 0),
		"upper_arm.L": Vector3(14, 0, 24), "forearm.L": Vector3(45, 0, 0),
		"upper_arm.R": Vector3(-24, 0, 26), "forearm.R": Vector3(30, 0, 0),
	},
	"wallride": {
		"spine": Vector3(-20, 0, 0), "chest": Vector3(-6, 0, 0), "head": Vector3(8, 0, 0),
		"upper_arm.L": Vector3(50, 0, 50), "forearm.L": Vector3(30, 0, 0),
		"upper_arm.R": Vector3(10, 0, 105), "forearm.R": Vector3(10, 0, 0),
	},
	"skitch": {
		"hips": Vector3(-12, 0, 0), "spine": Vector3(-22, 0, 0), "chest": Vector3(-10, 0, 0),
		"neck": Vector3(10, 0, 0), "head": Vector3(16, 0, 0),
		"upper_arm.L": Vector3(75, -10, 20), "forearm.L": Vector3(12, 0, 0),
		"upper_arm.R": Vector3(-30, 0, 34), "forearm.R": Vector3(40, 0, 0),
	},
	"bail": {
		"spine": Vector3(-25, 0, 10), "chest": Vector3(-10, 15, 0), "head": Vector3(15, -20, 0),
		"upper_arm.L": Vector3(110, 0, 60), "forearm.L": Vector3(40, 0, 0),
		"upper_arm.R": Vector3(-20, 0, 120), "forearm.R": Vector3(60, 0, 0),
		"thigh.L": Vector3(70, 0, 20), "shin.L": Vector3(-95, 0, 0),
		"thigh.R": Vector3(10, 0, 28), "shin.R": Vector3(-40, 0, 0),
	},
	"kneel": {
		"spine": Vector3(-26, 0, 0), "chest": Vector3(-8, 0, 0), "head": Vector3(22, 0, 0),
		"upper_arm.L": Vector3(40, 0, 14), "forearm.L": Vector3(20, 0, 0),
		"upper_arm.R": Vector3(10, 0, 40), "forearm.R": Vector3(30, 0, 0),
		"thigh.L": Vector3(92, 0, 6), "shin.L": Vector3(-100, 0, 0),
		"thigh.R": Vector3(-6, 0, 6), "shin.R": Vector3(-112, 0, 0),
	},
	"sprawl": {
		# flat enough to read whether lying on the back or the front
		"spine": Vector3(0, 0, 8), "head": Vector3(8, 40, 0),
		"upper_arm.L": Vector3(0, 0, 78), "forearm.L": Vector3(4, 0, 0),
		"upper_arm.R": Vector3(0, 0, 148), "forearm.R": Vector3(6, 0, 0),
		"thigh.L": Vector3(0, 0, 16), "shin.L": Vector3(-6, 0, 0),
		"thigh.R": Vector3(2, 0, 24), "shin.R": Vector3(-14, 0, 0),
	},
}

## Chrome-arm sweep, sampled by Skater.attacking_t (0..1). Keys are [t, pose].
const ATTACK: Array = [
	[0.0, {}],
	[0.25, {"chest": Vector3(-6, 34, 0), "spine": Vector3(-12, 18, 0),
		"upper_arm.L": Vector3(-35, 45, 80), "forearm.L": Vector3(105, 0, 0),
		"upper_arm.R": Vector3(45, -20, 40), "forearm.R": Vector3(60, 0, 0)}],
	[0.5, {"chest": Vector3(-14, -34, 0), "spine": Vector3(-18, -18, 0),
		"upper_arm.L": Vector3(20, -65, 96), "forearm.L": Vector3(6, 0, 0),
		"upper_arm.R": Vector3(-35, 0, 55), "forearm.R": Vector3(45, 0, 0)}],
	[0.7, {"chest": Vector3(-10, -40, 0), "upper_arm.L": Vector3(30, -95, 80), "forearm.L": Vector3(20, 0, 0)}],
	[1.0, {}],
]

## Timed NPC actions: dur seconds, then loop, hold the last key, or end. "plant": feet stay on the floor.
const ACTIONS: Dictionary = {
	"punch": {"dur": 0.6, "plant": true, "quick": 2.8, "keys": [
		[0.0, {}],
		[0.16, {"chest": Vector3(0, -32, 0), "upper_arm.R": Vector3(-35, 0, 28), "forearm.R": Vector3(120, 0, 0),
			"upper_arm.L": Vector3(55, 0, 18), "forearm.L": Vector3(85, 0, 0), "_hips": Vector3(0, -0.06, 0.04)}],
		[0.28, {"spine": Vector3(-12, 14, 0), "chest": Vector3(-6, 30, 0), "upper_arm.R": Vector3(94, -8, 6), "forearm.R": Vector3(4, 0, 0),
			"upper_arm.L": Vector3(10, 0, 28), "forearm.L": Vector3(100, 0, 0), "_hips": Vector3(0, -0.09, -0.16)}],
		[0.6, {}],
	]},
	"hit": {"dur": 0.5, "plant": true, "quick": 2.8, "keys": [
		[0.0, {}],
		[0.09, {"spine": Vector3(18, 8, 4), "chest": Vector3(14, 10, 0), "head": Vector3(22, -10, 8),
			"upper_arm.L": Vector3(35, 0, 45), "forearm.L": Vector3(40, 0, 0),
			"upper_arm.R": Vector3(20, 0, 55), "forearm.R": Vector3(30, 0, 0), "_hips": Vector3(0, -0.08, 0.14)}],
		[0.5, {}],
	]},
	"fall": {"dur": 0.8, "plant": false, "hold": true, "keys": [
		[0.0, {}],
		[0.25, {"hips": Vector3(28, 0, 0), "head": Vector3(-20, 0, 0),
			"upper_arm.L": Vector3(60, 0, 70), "upper_arm.R": Vector3(75, 0, 60),
			"thigh.L": Vector3(35, 0, 6), "shin.L": Vector3(-50, 0, 0), "thigh.R": Vector3(10, 0, 4), "shin.R": Vector3(-20, 0, 0),
			"_hips": Vector3(0, -0.22, 0.18)}],
		[0.65, {"hips": Vector3(90, 0, 0), "head": Vector3(-8, 25, 0),
			"upper_arm.L": Vector3(12, 0, 68), "forearm.L": Vector3(30, 0, 0),
			"upper_arm.R": Vector3(8, 0, 40), "forearm.R": Vector3(50, 0, 0),
			"thigh.L": Vector3(4, 0, 10), "shin.L": Vector3(-6, 0, 0), "thigh.R": Vector3(24, 0, 8), "shin.R": Vector3(-42, 0, 0),
			"_hips": Vector3(0, -0.83, 0.45)}],
		[0.8, {"hips": Vector3(88, 0, 0), "head": Vector3(-12, 30, 0),
			"upper_arm.L": Vector3(8, 0, 74), "forearm.L": Vector3(24, 0, 0),
			"upper_arm.R": Vector3(4, 0, 42), "forearm.R": Vector3(46, 0, 0),
			"thigh.L": Vector3(3, 0, 12), "shin.L": Vector3(-4, 0, 0), "thigh.R": Vector3(20, 0, 10), "shin.R": Vector3(-36, 0, 0),
			"_hips": Vector3(0, -0.83, 0.46)}],
	]},
	"shoot": {"dur": 0.9, "plant": true, "quick": 2.8, "keys": [
		[0.0, {}],
		[0.22, {"chest": Vector3(0, 12, 0), "upper_arm.R": Vector3(88, -14, 4), "forearm.R": Vector3(4, 0, 0),
			"upper_arm.L": Vector3(72, -42, 6), "forearm.L": Vector3(32, 0, 0), "head": Vector3(-4, -8, 0), "_hips": Vector3(0, -0.07, 0)}],
		[0.4, {"chest": Vector3(0, 12, 0), "upper_arm.R": Vector3(88, -14, 4), "forearm.R": Vector3(4, 0, 0),
			"upper_arm.L": Vector3(72, -42, 6), "forearm.L": Vector3(32, 0, 0), "_hips": Vector3(0, -0.07, 0)}],
		[0.46, {"chest": Vector3(9, 8, 0), "upper_arm.R": Vector3(108, -14, 4), "forearm.R": Vector3(14, 0, 0),
			"upper_arm.L": Vector3(88, -42, 6), "forearm.L": Vector3(40, 0, 0), "_hips": Vector3(0, -0.07, 0.04)}],
		[0.62, {"chest": Vector3(0, 12, 0), "upper_arm.R": Vector3(88, -14, 4), "forearm.R": Vector3(4, 0, 0),
			"upper_arm.L": Vector3(72, -42, 6), "forearm.L": Vector3(32, 0, 0), "_hips": Vector3(0, -0.07, 0)}],
		[0.9, {}],
	]},
	"taunt": {"dur": 1.8, "plant": true, "keys": [
		[0.0, {}],
		[0.3, {"chest": Vector3(10, 0, 0), "head": Vector3(14, 0, 0),
			"upper_arm.L": Vector3(20, 0, 82), "forearm.L": Vector3(40, 0, 0),
			"upper_arm.R": Vector3(20, 0, 82), "forearm.R": Vector3(40, 0, 0)}],
		[0.6, {"spine": Vector3(-10, 0, 0), "upper_arm.R": Vector3(60, -20, 40), "forearm.R": Vector3(115, 0, 0),
			"upper_arm.L": Vector3(20, 0, 60), "forearm.L": Vector3(60, 0, 0), "_hips": Vector3(0, -0.08, 0)}],
		[0.9, {"chest": Vector3(8, 0, 0), "upper_arm.R": Vector3(150, 0, 30), "forearm.R": Vector3(30, 0, 0),
			"upper_arm.L": Vector3(10, 0, 40), "forearm.L": Vector3(50, 0, 0)}],
		[1.2, {"upper_arm.R": Vector3(110, 0, 30), "forearm.R": Vector3(95, 0, 0),
			"upper_arm.L": Vector3(10, 0, 40), "forearm.L": Vector3(50, 0, 0)}],
		[1.45, {"upper_arm.R": Vector3(150, 0, 30), "forearm.R": Vector3(30, 0, 0)}],
		[1.8, {}],
	]},
	"cower": {"dur": 0.5, "plant": true, "hold": true, "keys": [
		[0.0, {}],
		[0.5, {"hips": Vector3(-12, 0, 0), "spine": Vector3(-30, 0, 0), "chest": Vector3(-20, 0, 0), "head": Vector3(-18, 0, 0),
			"upper_arm.L": Vector3(118, -18, 24), "forearm.L": Vector3(118, 0, 0),
			"upper_arm.R": Vector3(108, -18, 24), "forearm.R": Vector3(125, 0, 0), "_hips": Vector3(0, -0.45, 0.12)}],
	]},
	"idle_phone": {"dur": 4.0, "plant": true, "loop": true, "idle": true, "keys": [
		[0.0, {"head": Vector3(-24, 0, 0), "neck": Vector3(-10, 0, 0),
			"upper_arm.R": Vector3(18, -14, 8), "forearm.R": Vector3(98, -30, 0), "_hips": Vector3(0.02, -0.01, 0)}],
		[2.0, {"head": Vector3(-20, -6, 0), "neck": Vector3(-10, 0, 0), "spine": Vector3(-2, -3, 2),
			"upper_arm.R": Vector3(20, -14, 8), "forearm.R": Vector3(102, -30, 0), "_hips": Vector3(-0.025, -0.012, 0)}],
		[4.0, {"head": Vector3(-24, 0, 0), "neck": Vector3(-10, 0, 0),
			"upper_arm.R": Vector3(18, -14, 8), "forearm.R": Vector3(98, -30, 0), "_hips": Vector3(0.02, -0.01, 0)}],
	]},
	# --- directional reactions ("hit_l" = struck from the left, so the body whips right)
	"hit_l": {"dur": 0.55, "plant": true, "quick": 2.6, "keys": [[0.0, {}],
		[0.1, {"spine": Vector3(4, -22, -24), "chest": Vector3(0, -26, -16), "head": Vector3(6, -30, -26),
			"upper_arm.L": Vector3(30, 0, 20), "upper_arm.R": Vector3(10, 0, 85), "forearm.R": Vector3(20, 0, 0), "_hips": Vector3(0.16, -0.08, 0)}],
		[0.55, {}]]},
	"hit_r": {"dur": 0.55, "plant": true, "quick": 2.6, "keys": [[0.0, {}],
		[0.1, {"spine": Vector3(4, 22, 24), "chest": Vector3(0, 26, 16), "head": Vector3(6, 30, 26),
			"upper_arm.R": Vector3(30, 0, 20), "upper_arm.L": Vector3(10, 0, 85), "forearm.L": Vector3(20, 0, 0), "_hips": Vector3(-0.16, -0.08, 0)}],
		[0.55, {}]]},
	"hit_back": {"dur": 0.6, "plant": true, "quick": 2.6, "keys": [[0.0, {}],
		[0.11, {"spine": Vector3(-6, 0, 0), "chest": Vector3(22, 6, 0), "head": Vector3(28, 0, 0),
			"upper_arm.L": Vector3(-55, 0, 45), "upper_arm.R": Vector3(-40, 0, 55), "forearm.L": Vector3(10, 0, 0), "_hips": Vector3(0, -0.1, -0.22)}],
		[0.32, {"spine": Vector3(-30, 0, 0), "upper_arm.L": Vector3(60, 0, 35), "upper_arm.R": Vector3(50, 0, 45), "_hips": Vector3(0, -0.16, -0.14)}],
		[0.6, {}]]},
	"stagger": {"dur": 1.2, "plant": true, "quick": 1.6, "keys": [[0.0, {}],
		[0.2, {"spine": Vector3(24, 10, 14), "head": Vector3(18, 0, 10), "upper_arm.L": Vector3(120, 0, 70), "upper_arm.R": Vector3(-30, 0, 80), "_hips": Vector3(0.14, -0.14, 0.2)}],
		[0.48, {"spine": Vector3(8, -14, -18), "head": Vector3(-8, 14, -10), "upper_arm.L": Vector3(-40, 0, 95), "upper_arm.R": Vector3(110, 0, 60), "_hips": Vector3(-0.16, -0.18, 0.12)}],
		[0.8, {"spine": Vector3(-26, 0, 8), "head": Vector3(14, 0, 0), "upper_arm.L": Vector3(60, 0, 40), "upper_arm.R": Vector3(30, 0, 55), "_hips": Vector3(0.04, -0.2, 0)}],
		[1.2, {}]]},
	"tumble": {"dur": 1.1, "plant": false, "quick": 2.2, "then": "getup", "keys": [[0.0, {}],
		[0.16, {"hips": Vector3(-70, 0, 0), "spine": Vector3(-35, 0, 0), "upper_arm.L": Vector3(120, 0, 30), "upper_arm.R": Vector3(100, 0, 40),
			"thigh.L": Vector3(60, 0, 5), "shin.L": Vector3(-80, 0, 0), "thigh.R": Vector3(20, 0, 5), "shin.R": Vector3(-40, 0, 0), "_hips": Vector3(0, -0.35, -0.2)}],
		[0.34, {"hips": Vector3(-175, 0, 0), "spine": Vector3(-45, 0, 0), "head": Vector3(-30, 0, 0),
			"thigh.L": Vector3(105, 0, 10), "shin.L": Vector3(-125, 0, 0), "thigh.R": Vector3(95, 0, 10), "shin.R": Vector3(-115, 0, 0), "_hips": Vector3(0, -0.62, -0.1)}],
		[0.52, {"hips": Vector3(-265, 0, 0), "spine": Vector3(-35, 0, 0), "upper_arm.L": Vector3(60, 0, 60), "upper_arm.R": Vector3(40, 0, 70), "_hips": Vector3(0, -0.66, 0)}],
		[0.72, {"hips": Vector3(-355, 0, 0), "spine": Vector3(-28, 0, 0), "head": Vector3(14, 0, 0), "thigh.L": Vector3(95, 0, 8), "shin.L": Vector3(-105, 0, 0),
			"thigh.R": Vector3(20, 0, 20), "shin.R": Vector3(-110, 0, 0), "_hips": Vector3(0, -0.55, 0)}],
		[1.1, {"spine": Vector3(-30, 8, 0), "head": Vector3(18, 0, 0), "upper_arm.L": Vector3(45, 0, 30), "thigh.L": Vector3(90, 0, 8), "shin.L": Vector3(-100, 0, 0),
			"thigh.R": Vector3(5, 0, 12), "shin.R": Vector3(-105, 0, 0), "_hips": Vector3(0, -0.52, 0)}]]},
	"getup": {"dur": 1.0, "plant": false, "keys": [
		[0.0, {"hips": Vector3(45, 0, 0), "spine": Vector3(-30, 0, 0), "upper_arm.L": Vector3(-30, 0, 30), "upper_arm.R": Vector3(-20, 0, 40),
			"thigh.L": Vector3(70, 0, 8), "shin.L": Vector3(-90, 0, 0), "thigh.R": Vector3(50, 0, 10), "shin.R": Vector3(-60, 0, 0), "_hips": Vector3(0, -0.72, 0.2)}],
		[0.45, {"spine": Vector3(-35, 0, 0), "head": Vector3(12, 0, 0), "upper_arm.L": Vector3(45, 0, 20), "thigh.L": Vector3(92, 0, 8), "shin.L": Vector3(-100, 0, 0),
			"thigh.R": Vector3(-5, 0, 8), "shin.R": Vector3(-108, 0, 0), "_hips": Vector3(0, -0.5, 0)}],
		[0.75, {"spine": Vector3(-18, 0, 0), "thigh.L": Vector3(40, 0, 4), "shin.L": Vector3(-55, 0, 0), "thigh.R": Vector3(10, 0, 4), "shin.R": Vector3(-40, 0, 0), "_hips": Vector3(0, -0.2, 0)}],
		[1.0, {}]]},
	# --- melee: a long readable wind-up, then the strike
	"swing_a": {"dur": 0.85, "plant": true, "quick": 2.6, "keys": [[0.0, {}],
		[0.3, {"spine": Vector3(8, -28, -8), "chest": Vector3(4, -34, 0), "head": Vector3(-4, 40, 0), "upper_arm.R": Vector3(-50, 20, 120), "forearm.R": Vector3(105, 0, 0),
			"upper_arm.L": Vector3(70, -20, 40), "forearm.L": Vector3(40, 0, 0), "_hips": Vector3(0.05, -0.1, 0.12)}],
		[0.42, {"spine": Vector3(-20, 30, 8), "chest": Vector3(-8, 36, 0), "head": Vector3(8, -30, 0), "upper_arm.R": Vector3(100, -60, 55), "forearm.R": Vector3(15, 0, 0),
			"upper_arm.L": Vector3(-40, 0, 40), "forearm.L": Vector3(80, 0, 0), "_hips": Vector3(-0.05, -0.16, -0.24)}],
		[0.85, {}]]},
	"swing_b": {"dur": 0.8, "plant": true, "quick": 2.6, "keys": [[0.0, {}],
		[0.24, {"spine": Vector3(-10, 34, 8), "chest": Vector3(-4, 30, 0), "head": Vector3(0, -38, 0), "upper_arm.R": Vector3(70, -100, 70), "forearm.R": Vector3(95, 0, 0),
			"upper_arm.L": Vector3(10, 0, 55), "forearm.L": Vector3(70, 0, 0), "_hips": Vector3(-0.06, -0.12, 0)}],
		[0.36, {"spine": Vector3(-6, -34, -10), "chest": Vector3(0, -40, 0), "head": Vector3(0, 30, 0), "upper_arm.R": Vector3(30, 40, 108), "forearm.R": Vector3(8, 0, 0),
			"upper_arm.L": Vector3(50, -30, 30), "forearm.L": Vector3(90, 0, 0), "_hips": Vector3(0.08, -0.14, -0.14)}],
		[0.8, {}]]},
	"block": {"dur": 0.2, "plant": true, "hold": true, "quick": 2.4, "keys": [[0.0, {}],
		[0.2, {"spine": Vector3(-10, 14, 0), "head": Vector3(-10, -10, 0), "upper_arm.L": Vector3(75, -34, 10), "forearm.L": Vector3(125, 0, 0),
			"upper_arm.R": Vector3(60, -30, 12), "forearm.R": Vector3(130, 0, 0), "_hips": Vector3(0, -0.14, 0.06)}]]},
	# --- bystanders
	"dive": {"dur": 1.0, "plant": false, "quick": 1.8, "then": "getup", "keys": [[0.0, {}],
		[0.14, {"spine": Vector3(-20, 0, 0), "upper_arm.L": Vector3(-30, 0, 20), "upper_arm.R": Vector3(-30, 0, 20), "thigh.L": Vector3(50, 0, 5), "shin.L": Vector3(-80, 0, 0),
			"thigh.R": Vector3(30, 0, 5), "shin.R": Vector3(-60, 0, 0), "_hips": Vector3(0, -0.3, 0)}],
		[0.42, {"hips": Vector3(-75, 0, 25), "head": Vector3(45, 0, 0), "upper_arm.L": Vector3(170, 0, 20), "upper_arm.R": Vector3(160, 0, 30),
			"thigh.L": Vector3(-20, 0, 8), "shin.L": Vector3(-20, 0, 0), "thigh.R": Vector3(10, 0, 8), "shin.R": Vector3(-50, 0, 0), "_hips": Vector3(0.45, -0.3, -0.3)}],
		[1.0, {"hips": Vector3(-88, 0, 0), "head": Vector3(35, 0, 0), "upper_arm.L": Vector3(150, 0, 45), "forearm.L": Vector3(70, 0, 0),
			"upper_arm.R": Vector3(140, 0, 55), "forearm.R": Vector3(80, 0, 0), "thigh.L": Vector3(0, 0, 14), "shin.R": Vector3(-45, 0, 0), "_hips": Vector3(0.6, -0.82, -0.4)}]]},
	"cheer": {"dur": 1.1, "plant": true, "loop": true, "idle": true, "quick": 1.8, "keys": [
		[0.0, {"head": Vector3(8, 0, 0), "upper_arm.L": Vector3(20, 0, 130), "forearm.L": Vector3(50, 0, 0), "upper_arm.R": Vector3(20, 0, 130), "forearm.R": Vector3(50, 0, 0), "_hips": Vector3(0, -0.14, 0)}],
		[0.3, {"spine": Vector3(8, 0, 0), "head": Vector3(16, 0, 0), "upper_arm.L": Vector3(10, 0, 168), "forearm.L": Vector3(8, 0, 0), "upper_arm.R": Vector3(10, 0, 168), "forearm.R": Vector3(8, 0, 0), "_hips": Vector3(0, 0.02, 0)}],
		[0.62, {"head": Vector3(8, 0, 0), "upper_arm.L": Vector3(20, 0, 130), "forearm.L": Vector3(55, 0, 0), "upper_arm.R": Vector3(10, 0, 165), "forearm.R": Vector3(10, 0, 0), "_hips": Vector3(0.05, -0.13, 0)}],
		[1.1, {"head": Vector3(8, 0, 0), "upper_arm.L": Vector3(20, 0, 130), "forearm.L": Vector3(50, 0, 0), "upper_arm.R": Vector3(20, 0, 130), "forearm.R": Vector3(50, 0, 0), "_hips": Vector3(0, -0.14, 0)}]]},
	"film": {"dur": 3.0, "plant": true, "loop": true, "idle": true, "keys": [
		[0.0, {"head": Vector3(-6, 0, 0), "upper_arm.R": Vector3(82, -20, 4), "forearm.R": Vector3(62, -20, 0), "upper_arm.L": Vector3(76, -30, 4), "forearm.L": Vector3(74, -20, 0), "_hips": Vector3(0, -0.04, 0)}],
		[1.5, {"chest": Vector3(0, 16, 0), "head": Vector3(-6, 6, 0), "upper_arm.R": Vector3(90, -26, 4), "forearm.R": Vector3(56, -20, 0), "upper_arm.L": Vector3(84, -34, 4), "forearm.L": Vector3(68, -20, 0), "_hips": Vector3(0.04, -0.09, 0)}],
		[3.0, {"head": Vector3(-6, 0, 0), "upper_arm.R": Vector3(82, -20, 4), "forearm.R": Vector3(62, -20, 0), "upper_arm.L": Vector3(76, -30, 4), "forearm.L": Vector3(74, -20, 0), "_hips": Vector3(0, -0.04, 0)}]]},
	# --- standing around
	"lean": {"dur": 4.0, "plant": true, "loop": true, "idle": true, "keys": [
		[0.0, {"spine": Vector3(10, 0, 5), "head": Vector3(-8, 12, -4), "upper_arm.L": Vector3(-20, 0, 8), "forearm.L": Vector3(30, 0, 0), "upper_arm.R": Vector3(-22, 0, 14), "forearm.R": Vector3(75, -40, 0), "_hips": Vector3(0.1, -0.05, 0.08)}],
		[2.0, {"spine": Vector3(12, -6, 6), "head": Vector3(-4, -26, -2), "upper_arm.L": Vector3(-20, 0, 8), "forearm.L": Vector3(30, 0, 0), "upper_arm.R": Vector3(-22, 0, 14), "forearm.R": Vector3(75, -40, 0), "_hips": Vector3(0.11, -0.06, 0.08)}],
		[4.0, {"spine": Vector3(10, 0, 5), "head": Vector3(-8, 12, -4), "upper_arm.L": Vector3(-20, 0, 8), "forearm.L": Vector3(30, 0, 0), "upper_arm.R": Vector3(-22, 0, 14), "forearm.R": Vector3(75, -40, 0), "_hips": Vector3(0.1, -0.05, 0.08)}]]},
	"crossed": {"dur": 3.5, "plant": true, "loop": true, "idle": true, "keys": [
		[0.0, {"spine": Vector3(3, 0, 0), "head": Vector3(4, 0, 0), "upper_arm.L": Vector3(34, -40, 10), "forearm.L": Vector3(105, -55, 0), "upper_arm.R": Vector3(28, -40, 10), "forearm.R": Vector3(112, -55, 0), "_hips": Vector3(-0.04, -0.01, 0)}],
		[1.8, {"spine": Vector3(5, 8, 0), "head": Vector3(-3, -18, 0), "upper_arm.L": Vector3(34, -40, 10), "forearm.L": Vector3(105, -55, 0), "upper_arm.R": Vector3(28, -40, 10), "forearm.R": Vector3(112, -55, 0), "_hips": Vector3(0.05, -0.01, 0)}],
		[3.5, {"spine": Vector3(3, 0, 0), "head": Vector3(4, 0, 0), "upper_arm.L": Vector3(34, -40, 10), "forearm.L": Vector3(105, -55, 0), "upper_arm.R": Vector3(28, -40, 10), "forearm.R": Vector3(112, -55, 0), "_hips": Vector3(-0.04, -0.01, 0)}]]},
	"crouch": {"dur": 3.0, "plant": true, "loop": true, "idle": true, "keys": [
		[0.0, {"spine": Vector3(-20, 0, 0), "head": Vector3(14, 10, 0), "upper_arm.L": Vector3(55, 0, 14), "forearm.L": Vector3(50, -20, 0), "upper_arm.R": Vector3(60, 0, 14), "forearm.R": Vector3(40, -20, 0), "_hips": Vector3(0, -0.52, 0.14)}],
		[1.5, {"spine": Vector3(-24, 6, 0), "head": Vector3(16, -22, 0), "upper_arm.L": Vector3(55, 0, 14), "forearm.L": Vector3(50, -20, 0), "upper_arm.R": Vector3(60, 0, 14), "forearm.R": Vector3(40, -20, 0), "_hips": Vector3(0.03, -0.53, 0.14)}],
		[3.0, {"spine": Vector3(-20, 0, 0), "head": Vector3(14, 10, 0), "upper_arm.L": Vector3(55, 0, 14), "forearm.L": Vector3(50, -20, 0), "upper_arm.R": Vector3(60, 0, 14), "forearm.R": Vector3(40, -20, 0), "_hips": Vector3(0, -0.52, 0.14)}]]},
	"smoke": {"dur": 4.0, "plant": true, "loop": true, "idle": true, "keys": [
		[0.0, {"upper_arm.R": Vector3(12, 0, 10), "forearm.R": Vector3(30, 0, 0), "upper_arm.L": Vector3(4, 0, 6), "_hips": Vector3(0.05, -0.02, 0)}],
		[1.0, {"head": Vector3(-4, 0, 0), "upper_arm.R": Vector3(36, -34, 16), "forearm.R": Vector3(135, -30, 0), "upper_arm.L": Vector3(4, 0, 6), "_hips": Vector3(0.05, -0.02, 0)}],
		[1.9, {"head": Vector3(-4, 0, 0), "upper_arm.R": Vector3(36, -34, 16), "forearm.R": Vector3(135, -30, 0), "_hips": Vector3(0.05, -0.02, 0)}],
		[2.7, {"head": Vector3(18, -16, 0), "chest": Vector3(6, 0, 0), "upper_arm.R": Vector3(14, 0, 16), "forearm.R": Vector3(45, 0, 0), "_hips": Vector3(-0.05, -0.02, 0)}],
		[4.0, {"upper_arm.R": Vector3(12, 0, 10), "forearm.R": Vector3(30, 0, 0), "upper_arm.L": Vector3(4, 0, 6), "_hips": Vector3(0.05, -0.02, 0)}]]},
	"spray": {"dur": 1.6, "plant": true, "loop": true, "idle": true, "quick": 1.6, "keys": [
		[0.0, {"chest": Vector3(0, 14, 0), "head": Vector3(4, 8, 0), "upper_arm.R": Vector3(105, 20, 10), "forearm.R": Vector3(30, 0, 0), "upper_arm.L": Vector3(8, 0, 20), "_hips": Vector3(0.1, -0.06, -0.04)}],
		[0.4, {"chest": Vector3(0, -16, 0), "head": Vector3(-6, -10, 0), "upper_arm.R": Vector3(70, -34, 12), "forearm.R": Vector3(45, 0, 0), "upper_arm.L": Vector3(8, 0, 20), "_hips": Vector3(-0.1, -0.14, -0.04)}],
		[0.8, {"chest": Vector3(0, 12, 0), "head": Vector3(14, 6, 0), "upper_arm.R": Vector3(130, 6, 14), "forearm.R": Vector3(20, 0, 0), "upper_arm.L": Vector3(8, 0, 20), "_hips": Vector3(0.08, -0.03, -0.04)}],
		[1.2, {"chest": Vector3(0, -10, 0), "head": Vector3(-14, -6, 0), "upper_arm.R": Vector3(55, -20, 10), "forearm.R": Vector3(40, 0, 0), "upper_arm.L": Vector3(8, 0, 20), "_hips": Vector3(-0.08, -0.24, -0.04)}],
		[1.6, {"chest": Vector3(0, 14, 0), "head": Vector3(4, 8, 0), "upper_arm.R": Vector3(105, 20, 10), "forearm.R": Vector3(30, 0, 0), "upper_arm.L": Vector3(8, 0, 20), "_hips": Vector3(0.1, -0.06, -0.04)}]]},

}
