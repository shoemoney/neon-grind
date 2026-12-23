## Last pass: no bare slabs. Every large flat wall and quarter back, plus tags on the Cut's banks.
const Kit := preload("res://world/skate_kit.gd")
const Dress := preload("res://world/parks/dress.gd")
const Patched := preload("res://world/parks/patched.gd")
const Y := 0.15


static func build(k: Kit) -> void:
	var n := Vector3(0, 0, -1)
	var s := Vector3(0, 0, 1)
	var w := Vector3(-1, 0, 0)
	var e := Vector3(1, 0, 0)
	# [centre x, y, z, normal, width, height, razorback territory]
	var groups: Dictionary = {
		"WallsPlaza": [
			[0.0, 0.975, 48.0, s, 44.0, 1.65, false], [-14.1, 0.975, 42.69, n, 15.6, 1.65, false], [14.1, 0.975, 42.69, n, 15.6, 1.65, false],
			[-47.99, 1.05, -10.0, w, 5.0, 1.8, false], [-47.99, 1.05, 10.0, w, 5.0, 1.8, false], [47.99, 1.05, -10.0, e, 5.0, 1.8, false], [47.99, 1.05, 10.0, e, 5.0, 1.8, false],
			[-32.0, 0.75, -47.66, n, 17.0, 1.2, false], [32.0, 0.75, -47.66, n, 17.0, 1.2, false]],
		"WallsHQ": [
			[0.0, 1.05, 77.34, n, 28.0, 1.8, false], [0.0, 1.05, 132.66, s, 28.0, 1.8, false],
			[-46.64, 0.9, 105.0, w, 36.0, 1.5, false], [46.64, 0.9, 105.0, e, 36.0, 1.5, false],
			[0.0, 3.65, 158.0, s, 40.0, 7.0, false], [-20.26, 3.65, 149.0, w, 17.6, 7.0, false], [20.26, 3.65, 149.0, e, 17.6, 7.0, false]],
		"WallsYard": [
			[106.0, 2.2, 136.0, n, 7.6, 4.1, true], [122.0, 2.2, 136.0, n, 7.6, 4.1, true],
			[102.0, 2.2, 139.2, w, 5.4, 4.1, true], [126.0, 2.2, 153.0, e, 5.4, 4.1, true], [126.0, 2.2, 139.2, e, 5.4, 4.1, true],
			[115.0, 0.85, 74.45, n, 14.0, 1.4, true]],
		"WallsHeights": [
			[89.6, 1.575, -108.0, s, 7.0, 2.85, true], [106.4, 1.575, -108.0, s, 7.0, 2.85, true],
			[89.6, 4.5, -120.0, s, 7.0, 3.0, false], [106.4, 4.5, -120.0, s, 7.0, 3.0, false],
			[76.0, 3.075, -139.0, w, 38.0, 5.85, false], [76.0, 1.575, -114.0, w, 12.0, 2.85, true],
			[132.0, 1.575, -133.0, e, 50.0, 2.85, false], [104.0, 3.075, -158.0, n, 56.0, 5.85, false]],
	}
	var i := 11
	for chunk: String in groups:
		k.begin(chunk)
		if chunk == "WallsYard":
			i += 21 # its three long walls are patched.gd's; the rest keep their dressing
		for q: Array in groups[chunk]:
			Dress.wall(k, Vector3(q[0], q[1], q[2]), q[3], q[4], q[5], i, q[6])
			i += 7
		k.commit()
	k.begin("PatchedYard") # the three long ones
	Patched.wall(k, Vector3(122.2, 2.15, 112.0), w, 24.0, 4.0, 0)
	Patched.wall(k, Vector3(141.8, 2.15, 112.0), e, 24.0, 4.0, 1)
	Patched.wall(k, Vector3(114.0, 2.2, 156.0), s, 24.0, 4.1, 2)
	k.commit()
	_cut_graffiti(k)
	Patched.banks(k)


## Throw-ups on the curved banks of the drain, facing across it.
static func _cut_graffiti(k: Kit) -> void:
	k.begin("CutGraffiti")
	var bank := Kit.arc_profile(5.0, 5.15)
	var spots: Array = [-145.0, -84.0, 2.0, 80.0, 140.0]
	for side: float in [-1.0, 1.0]:
		for j in spots.size():
			var z: float = spots[j] + (9.0 if side < 0 else 0.0)
			var foot := Vector3(-125.0 + side * 9.0, -5.0, z)
			var rival := (j + int(side + 1.0)) % 5 != 2 # one of his to a bank, big, and the light knows where it is
			var width := 8.5 if j % 2 == 0 else 6.5
			Dress.patch(k, "tag:tag_rival" if rival else "tag:tag_shoe", foot, -side * PI / 2, bank, 2.2, 2.2 + width * 0.43, -width * 0.5, width * 0.5, 0.015)
		# drain stencils and marker stripes between the pieces
		var z := -150.0
		while z < 150.0:
			if absf(absf(z) - 60.0) > 13.0:
				var foot := Vector3(-125.0 + side * 9.0, -5.0, z)
				Dress.patch(k, "paint_amber", foot, -side * PI / 2, bank, 0.9, 2.0, -0.09, 0.09, 0.012)
				Dress.patch(k, "metal_dark", foot, -side * PI / 2, bank, 0.1, 6.4, 3.5, 3.56, 0.01)
			z += 16.0
	k.commit()
