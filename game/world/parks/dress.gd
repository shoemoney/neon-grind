## Shared surface dressing: panel skins on ramps, decals that follow a profile, busy walls. Visual only.
## `k` is a SkateKit (untyped: SkateKit preloads this file).

const SHEET := 2.44


## Position, surface normal at arc length `s` along a (run, rise) profile, as Vector2 pairs.
static func at(profile: PackedVector2Array, s: float) -> Array:
	var left := s
	for i in profile.size() - 1:
		var d := profile[i + 1] - profile[i]
		var l := d.length()
		if left <= l or i == profile.size() - 2:
			return [profile[i] + d * clampf(left / maxf(l, 0.001), 0.0, 1.0), Vector2(-d.y, d.x).normalized()]
		left -= l
	return [profile[0], Vector2(0, 1)]


static func length(profile: PackedVector2Array) -> float:
	var total := 0.0
	for i in profile.size() - 1:
		total += profile[i].distance_to(profile[i + 1])
	return total


static func point(origin: Vector3, yaw: float, profile: PackedVector2Array, s: float, lat: float, lift: float) -> Vector3:
	var e := at(profile, s)
	var p: Vector2 = e[0]
	var n: Vector2 = e[1]
	var f := Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
	var r := Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)
	return origin + f * (p.x + n.x * lift) + Vector3.UP * (p.y + n.y * lift) + r * lat


static func normal(yaw: float, profile: PackedVector2Array, s: float) -> Vector3:
	var n: Vector2 = at(profile, s)[1]
	return (Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)) * n.x + Vector3.UP * n.y


## A patch of the ramp surface from arc length s0..s1 and lateral a0..a1, `lift` above it.
## flip = image top at s0 (for a viewer looking back down the ramp direction).
static func patch(k: RefCounted, mat: String, origin: Vector3, yaw: float, profile: PackedVector2Array, s0: float, s1: float, a0: float, a1: float, lift: float, flip: bool = false, uv: Rect2 = Rect2(0, 0, 1, 1)) -> void:
	var rows := maxi(1, ceili((s1 - s0) / 0.45))
	if mat.begins_with("tag:"):
		uv = k.piece(mat, point(origin, yaw, profile, (s0 + s1) * 0.5, (a0 + a1) * 0.5, 0.0), false)
	for i in rows:
		var t0 := float(i) / rows
		var t1 := float(i + 1) / rows
		var sa := lerpf(s0, s1, t0)
		var sb := lerpf(s0, s1, t1)
		var a := point(origin, yaw, profile, sa, a0, lift)
		var b := point(origin, yaw, profile, sa, a1, lift)
		var c := point(origin, yaw, profile, sb, a1, lift)
		var d := point(origin, yaw, profile, sb, a0, lift)
		var na := normal(yaw, profile, sa + 0.02)
		var nb := normal(yaw, profile, sb - 0.02)
		var u0 := 1.0 if flip else 0.0
		var u1 := 0.0 if flip else 1.0
		var va := t0 if flip else 1.0 - t0
		var vb := t1 if flip else 1.0 - t1
		var ta := uv.position + Vector2(u0, va) * uv.size
		var tb := uv.position + Vector2(u1, va) * uv.size
		var tc := uv.position + Vector2(u1, vb) * uv.size
		var td := uv.position + Vector2(u0, vb) * uv.size
		k.tri(mat, a, b, c, na, na, nb, false, ta, tb, tc)
		k.tri(mat, a, c, d, na, nb, nb, false, ta, tc, td)


## Sheets as they get laid and re-laid: staggered rows, thin joints with screws, replaced boards, a bolted patch,
## a steel threshold, and the black lanes people actually ride.
static func skin(k: RefCounted, origin: Vector3, yaw: float, width: float, profile: PackedVector2Array) -> void:
	var total := length(profile)
	var rows := maxi(1, roundi(total / 1.22))
	var rh := total / rows
	var hw := width * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(origin.x) * 13.0 + absf(origin.z) * 7.0)
	for r in rows:
		var s0 := r * rh
		var s1 := s0 + rh
		var x := -hw - (SHEET * 0.5 if r % 2 else 0.0)
		while x < hw - 0.05:
			var a := maxf(x, -hw)
			var b := minf(x + SHEET, hw)
			if rng.randf() < 0.2 and b - a > 0.3:
				patch(k, "ply_dark", origin, yaw, profile, s0, s1, a, b, 0.0035)
			if x > -hw + 0.05:
				patch(k, "metal_dark", origin, yaw, profile, s0, s1, x - 0.005, x + 0.005, 0.006)
				for d: float in [-0.05, 0.05]:
					for i in 3:
						var s := lerpf(s0 + 0.12, s1 - 0.12, i / 2.0)
						patch(k, "wax", origin, yaw, profile, s - 0.009, s + 0.009, x + d - 0.009, x + d + 0.009, 0.007)
			x += SHEET
		if r > 0:
			patch(k, "metal_dark", origin, yaw, profile, s0 - 0.005, s0 + 0.005, -hw, hw, 0.006)
			var sx := -hw + 0.15
			while sx < hw - 0.1:
				patch(k, "wax", origin, yaw, profile, s0 - 0.055, s0 - 0.037, sx - 0.009, sx + 0.009, 0.007)
				sx += 0.41
	# threshold plate, its bolts and the bright line boards have worn along it
	patch(k, "ramp_steel", origin, yaw, profile, 0.0, 0.34, -hw, hw, 0.008)
	patch(k, "chrome", origin, yaw, profile, 0.0, 0.025, -hw, hw, 0.0095)
	var bx := -hw + 0.2
	while bx < hw - 0.1:
		patch(k, "chrome", origin, yaw, profile, 0.25, 0.285, bx - 0.0175, bx + 0.0175, 0.0105)
		bx += 0.61
	for i in maxi(1, int(width * total / 48.0)): # bolted patches over soft spots
		var s := rng.randf_range(0.6, maxf(0.7, total - 1.4))
		var lat := rng.randf_range(-hw + 0.2, hw - 1.2)
		var w := rng.randf_range(0.55, 1.0)
		patch(k, "ramp_steel", origin, yaw, profile, s, s + 0.6, lat, lat + w, 0.009)
		for c: Vector2 in [Vector2(0.04, 0.04), Vector2(0.04, w - 0.07), Vector2(0.53, 0.04), Vector2(0.53, w - 0.07), Vector2(0.28, 0.04), Vector2(0.28, w - 0.07)]:
			patch(k, "wax", origin, yaw, profile, s + c.x, s + c.x + 0.03, lat + c.y, lat + c.y + 0.03, 0.011)
	if k.surface_free("scuff"):
		var x := -hw + rng.randf_range(0.0, 0.7)
		while x < hw - 0.8:
			var w := minf(rng.randf_range(1.3, 2.0), hw - x)
			var from := rng.randf_range(0.0, 0.45) # another strip of the picture each time, half of them mirrored
			var part := rng.randf_range(0.4, 0.55)
			var strip := Rect2(from, 0, part, 1) if rng.randf() < 0.5 else Rect2(from + part, 0, -part, 1)
			patch(k, "px:scuff", origin, yaw, profile, rng.randf_range(0.05, 0.5), minf(total * rng.randf_range(0.6, 0.97), rng.randf_range(3.2, 7.5)), x, x + w, 0.0125 + 0.0002 * fmod(absf(x) * 3.0, 5.0), rng.randf() < 0.25, strip)
			x += w + rng.randf_range(0.2, 1.8)
		x = -hw + rng.randf_range(0.3, 1.5)
		while x < hw - 1.0:
			var w := minf(rng.randf_range(1.0, 2.4), hw - x)
			patch(k, "px:stain", origin, yaw, profile, total * rng.randf_range(0.25, 0.5), total * rng.randf_range(0.86, 0.99), x, x + w, 0.014)
			x += w + rng.randf_range(1.0, 3.2)
	for i in int(width * 0.9):
		var s0 := rng.randf_range(0.5, maxf(0.6, total - 0.9))
		var lat := rng.randf_range(-hw + 0.2, hw - 0.3)
		patch(k, "wax", origin, yaw, profile, s0, s0 + rng.randf_range(0.25, 0.9), lat, lat + 0.022, 0.0155)
		if i % 5 == 0:
			var tones: Array = ["paint_white", "paint_blue", "paint_magenta", "paint_amber"]
			patch(k, tones[rng.randi() % 4], origin, yaw, profile, s0, s0 + 0.09, -lat, -lat + 0.14, 0.016)


## Dress a flat wall. centre = middle of the wall face, n = outward normal. Keeps art clear of tag spots.
static func wall(k: RefCounted, centre: Vector3, n: Vector3, width: float, height: float, seed_: int, rival: bool = false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var u := Vector3.UP.cross(n).normalized()
	var yaw := atan2(n.x, n.z)
	var base := centre - Vector3.UP * height * 0.5
	var put := func(mat: String, x: float, y: float, w: float, h: float, depth: float) -> void:
		k.box(base + u * x + Vector3.UP * y + n * depth * 0.5, Vector3(w, h, depth), yaw, mat, false)
	var clear := func(x: float, w: float) -> bool:
		var p: Vector3 = base + u * x
		if k.city != null and "tag_spots" in k.city:
			for t: Dictionary in k.city.get("tag_spots"):
				var tp: Vector3 = t.pos
				if absf((tp - p).dot(n)) < 0.6 and absf((tp - p).dot(u)) < 1.7 + w * 0.5 and absf(tp.y - centre.y) < height:
					return false
		return true
	# panel joints, cap, plinth, bolts
	var panels := maxi(1, roundi(width / 2.4))
	for i in panels + 1:
		var x := -width * 0.5 + width * i / panels
		x = clampf(x, -width * 0.5 + 0.04, width * 0.5 - 0.04)
		put.call("metal_dark", x, height * 0.5, 0.05, height - 0.04, 0.016)
		for y: float in [0.3, height - 0.3]:
			put.call("chrome", x + 0.12, y, 0.05, 0.05, 0.024)
	put.call("metal_dark", 0.0, height - 0.06, width, 0.1, 0.05)
	put.call("metal_dark", 0.0, 0.11, width, 0.2, 0.025)
	if height > 2.6:
		put.call("metal_dark", 0.0, height * 0.52, width, 0.04, 0.016)
	# cable tray with drops
	var ty := height - 0.28
	put.call("ramp_steel", 0.0, ty, width - 0.6, 0.05, 0.09)
	put.call("paint_blue" if not rival else "paint_magenta", 0.0, ty + 0.05, width - 0.8, 0.025, 0.05)
	var x := -width * 0.5 + rng.randf_range(1.0, 2.5)
	while x < width * 0.5 - 0.8:
		var drop := rng.randf_range(0.3, height * 0.55)
		put.call("metal_dark", x, ty - drop * 0.5, 0.035, drop, 0.05)
		put.call("ramp_steel", x, ty - drop, 0.22, 0.28, 0.1)
		put.call("neon_amber", x, ty - drop + 0.06, 0.04, 0.04, 0.11)
		x += rng.randf_range(5.0, 9.0)
	# graffiti, posters, vents, stickers
	var tw := minf(5.0, (height - 0.35) * 2.2)
	var th := tw * 0.43
	x = -width * 0.5 + tw * 0.5 + rng.randf_range(0.2, 1.5)
	var i := 0
	while x <= width * 0.5 - tw * 0.5 and tw > 1.2:
		var theirs := rival if i % 3 != 2 else not rival
		if clear.call(x, tw):
			var y := clampf(rng.randf_range(0.4, 0.55) * height, th * 0.5 + 0.1, height - th * 0.5 - 0.1)
			k.decal("tag:tag_rival" if theirs else "tag:tag_shoe", base + u * x + Vector3.UP * y + n * (0.028 + 0.002 * (i % 3)), n, Vector3.UP, tw, th)
		x += tw + rng.randf_range(1.2, 3.5)
		i += 1
	x = -width * 0.5 + rng.randf_range(1.0, 4.0)
	while x < width * 0.5 - 0.8:
		if clear.call(x, 1.0):
			match rng.randi() % 3:
				0:
					var vy := height * 0.3
					put.call("ramp_steel", x, vy, 0.9, 0.55, 0.035)
					for s in 5:
						put.call("metal_dark", x, vy - 0.2 + s * 0.1, 0.78, 0.035, 0.05)
				1:
					for s in 6:
						var tones: Array = ["paint_white", "paint_blue", "paint_magenta", "paint_amber"]
						var sw := rng.randf_range(0.1, 0.3)
						put.call(tones[rng.randi() % 4], x + rng.randf_range(-0.6, 0.6), rng.randf_range(0.25, minf(1.5, height - 0.5)), sw, sw * rng.randf_range(0.5, 1.0), 0.02 + 0.001 * s)
				2:
					if height > 2.4:
						var ads: Array = ["ad_chrome", "ad_energy", "ad_noodle", "ad_rodeo"]
						var aw := minf(3.2, height * 0.9)
						put.call("metal_dark", x, height * 0.55, aw + 0.14, aw * 0.56 + 0.14, 0.035)
						k.decal("ad:" + String(ads[rng.randi() % 4]), base + u * x + Vector3.UP * height * 0.55 + n * 0.045, n, Vector3.UP, aw, aw * 0.56)
					else:
						k.logo(base + u * x + Vector3.UP * height * 0.5 + n * 0.03, n, Vector3.UP, minf(1.1, height * 0.65))
		x += rng.randf_range(3.5, 6.5)
