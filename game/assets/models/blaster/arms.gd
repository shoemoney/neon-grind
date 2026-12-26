extends RefCounted
## His two arms from the elbow down, as the cover art has them. The sculpt's own forearms are cut off his mesh and
## grown again: on his right the jacket sleeve goes on to the wrist, with elbow folds, a ribbed cuff and the piping;
## on his left it ends at the elbow, where the chrome arm (blaster.gd) begins. His right hand gets nails.
## Built once per mesh into the mesh itself, so light, layers and fades treat it as the rest of him.

const Blaster := preload("res://assets/models/blaster/blaster.gd")

const HAND_SIZE := 0.9 ## of the sculpt's hands: wrist to finger tip is his face from chin to hairline
const ROUND := 72 ## points round a sleeve
const STEP := 0.0045 ## metres between its rings
## Metres along the arm from the elbow. [where, radius] of the leather, between the elbow and the cuff.
const SHAPE: Array[Vector2] = [Vector2(-0.07, 0.064), Vector2(0.0, 0.059), Vector2(0.045, 0.053), Vector2(0.10, 0.047), Vector2(0.155, 0.042), Vector2(0.182, 0.0435), Vector2(0.2, 0.039)]
const CUT := -0.03 ## the right sleeve of the sculpt ends here
const CUT_L := -0.012 ## and the left
const HAND_FROM := 0.19 ## the right hand is the sculpt's from here
const CUFF := 0.192 ## the rib starts
const END := 0.229 ## and ends, a finger's width short of the wrist joint
const LEFT_END := 0.004 ## the left sleeve's rib ends here, past the elbow
const RIBS := 24
## The sculpt's right hand is broad and flat, a paddle from across the street: narrower across the knuckles, deeper.
const PALM_WIDE := 0.85
const PALM_DEEP := 1.08
## Read off the sculpt's own maps: the jacket's leather where the sleeve is cut, the angle its piping comes down at,
## and the middle tone of his hand as hero_body.gd lights it.
const LEATHER := Color(0.118, 0.118, 0.118)
const PIPE_AT := 0.97
const SKIN := Color(0.66, 0.47, 0.44)

static var _made: Dictionary = {} ## mesh as it came -> [the mesh with new arms, the piping material]


## `hero` carries `body`, his skinned mesh with its final materials on it.
static func fit(hero: Node3D, body: MeshInstance3D) -> void:
	var source := body.mesh as ArrayMesh
	var sk := body.get_node_or_null(body.skeleton) as Skeleton3D
	if source == null or sk == null or body.skin == null or source.has_meta("arms") or sk.find_bone("hand_thumb_b.R") < 0:
		return
	var named: PackedStringArray = []
	for i in source.get_surface_count():
		named.append(source.surface_get_material(i).resource_name if source.surface_get_material(i) else "")
	if not "hero" in named or not "hero_hand_skin" in named:
		return
	var glow := Color("19b5ff")
	var glows: Variant = hero.get("_glows")
	if glows is Array and not (glows as Array).is_empty():
		glow = ((glows as Array)[0] as StandardMaterial3D).emission
	if not _made.has(source):
		_made[source] = _build(body.skin, sk, source, named, glow)
	var overrides: Array[Material] = []
	for i in source.get_surface_count():
		overrides.append(body.get_surface_override_material(i))
	var built: ArrayMesh = _made[source][0]
	body.mesh = built
	for i in overrides.size():
		body.set_surface_override_material(i, overrides[i])
	# the piping is his own to colour: the shop's suits go on it as on the rest of the jacket
	var piping := (_made[source][1] as StandardMaterial3D).duplicate() as StandardMaterial3D
	piping.emission = glow
	body.set_surface_override_material(built.get_meta("piping"), piping)
	if glows is Array:
		(glows as Array).append(piping)
	for side: String in ["L", "R"]:
		sk.set_bone_pose_scale(sk.find_bone("hand." + side), Vector3.ONE * HAND_SIZE)
	Blaster.fit(hero)


## The bones and measures of one arm.
static func _arm(sk: Skeleton3D, skin: Skin, side: String) -> Dictionary:
	var binds := {}
	for n in skin.get_bind_count():
		var bone := skin.get_bind_bone(n)
		binds[String(sk.get_bone_name(bone)) if bone >= 0 else String(skin.get_bind_name(n))] = n
	var at := func(title: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone(title)).origin
	var u: Vector3 = at.call("upper_arm." + side)
	var e: Vector3 = at.call("forearm." + side)
	var h: Vector3 = at.call("hand." + side)
	var mine := {}
	for title: String in binds:
		if title.ends_with("." + side) and (title.contains("arm") or title.begins_with("hand")):
			mine[binds[title]] = true
	return {
		"side": side, "elbow": e, "up": (e - u).normalized(), "down": (h - e).normalized(), "long": e.distance_to(h),
		"out": Vector3(signf(e.x), 0.0, 0.0), "mine": mine, "binds": binds,
		"upper": binds.get("upper_arm." + side, 0), "bend": binds.get("bend_forearm." + side, binds.get("forearm." + side, 0)),
		"fore": binds.get("forearm." + side, 0),
	}


## The middle of the arm `s` metres past the elbow (before it: negative), with the way it runs and two ways across.
## a = 0 is the outer side.
static func _frame(arm: Dictionary, s: float) -> Array:
	var up: Vector3 = arm.up
	var down: Vector3 = arm.down
	var elbow: Vector3 = arm.elbow
	var soft := 0.035
	var at := elbow + (down if s > 0.0 else up) * s
	var way := down if s > 0.0 else up
	if absf(s) < soft:
		var k := (s + soft) / (2.0 * soft)
		var a := elbow - up * soft
		var b := elbow + down * soft
		at = a.lerp(elbow, k).lerp(elbow.lerp(b, k), k)
		way = up.lerp(down, k).normalized()
	var one := ((arm.out as Vector3) - way * way.dot(arm.out)).normalized()
	return [at, way, one, way.cross(one) * signf((arm.elbow as Vector3).x)]


## [metres along, angle, metres out] of a point, about the straight parts.
static func _round_of(arm: Dictionary, p: Vector3) -> Vector3:
	var r := p - (arm.elbow as Vector3)
	var s := r.dot(arm.down)
	if s < 0.0:
		s = minf(r.dot(arm.up), 0.0)
	var f := _frame(arm, s)
	var d := p - (f[0] as Vector3)
	d -= (f[1] as Vector3) * d.dot(f[1])
	return Vector3(s, atan2(d.dot(f[3]), d.dot(f[2])), d.length())


static func _held(arm: Dictionary, bones: PackedInt32Array, weights: PackedFloat32Array, v: int, per: int) -> float:
	var sum := 0.0
	for k in per:
		if (arm.mine as Dictionary).has(bones[v * per + k]):
			sum += weights[v * per + k]
	return sum


## His right hand, narrowed across and filled out from back to palm, from the wrist on. The bones stay where they
## are: no pivot is out by more than a few millimetres.
static func _shaped(sk: Skeleton3D, arrays: Array) -> Array:
	var rest := sk.get_bone_global_rest(sk.find_bone("hand.R"))
	var into := rest.affine_inverse()
	# across the knuckles toward the thumb, and out of the palm, in the hand bone's own space (tools/hero_hands.py)
	var row := Vector3(-0.68, 0.0, 0.73).normalized()
	var palm := Vector3(-0.73, 0.0, -0.68).normalized()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL].duplicate()
	for i in points.size():
		var q := into * points[i]
		var much := smoothstep(0.004, 0.045, q.y)
		var wide := lerpf(1.0, PALM_WIDE, much)
		var deep := lerpf(1.0, PALM_DEEP, much)
		points[i] = rest * (q + row * q.dot(row) * (wide - 1.0) + palm * q.dot(palm) * (deep - 1.0))
		var n := into.basis * normals[i]
		normals[i] = (rest.basis * (n + row * n.dot(row) * (1.0 / wide - 1.0) + palm * n.dot(palm) * (1.0 / deep - 1.0))).normalized()
	var out := arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = points
	out[Mesh.ARRAY_NORMAL] = normals
	return out


## Those arrays as the engine keeps a surface, in place of `old`, with its material.
static func _surface(arrays: Array, old: Dictionary) -> Dictionary:
	var one := ArrayMesh.new()
	one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var made: Dictionary = (one.get("_surfaces") as Array)[0]
	made.material = old.material
	return made


## The surface without the triangles of this arm that `gone` names, by how far along they sit.
static func _cut(arrays: Array, data: Dictionary, arms: Array, gone: Callable) -> Dictionary:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / points.size()
	var out := PackedInt32Array()
	for t in range(0, index.size(), 3):
		var mid := (points[index[t]] + points[index[t + 1]] + points[index[t + 2]]) / 3.0
		var drop := false
		for arm: Dictionary in arms:
			if signf(mid.x) != signf((arm.elbow as Vector3).x) or _held(arm, bones, weights, index[t], per) < 0.5:
				continue
			var at := _round_of(arm, mid)
			drop = at.z < 0.13 and bool(gone.call(arm, at.x))
		if not drop:
			out.append(index[t])
			out.append(index[t + 1])
			out.append(index[t + 2])
	var made := data.duplicate()
	var wide := (data.index_data as PackedByteArray).size() / int(data.index_count)
	var bytes := PackedByteArray()
	bytes.resize(out.size() * wide)
	for i in out.size():
		if wide == 2:
			bytes.encode_u16(i * 2, out[i])
		else:
			bytes.encode_u32(i * 4, out[i])
	made.index_data = bytes
	made.index_count = out.size()
	made.erase("lods") # they would bring the old arm back at a distance
	return made


## How far out the sculpt stands round the arm at `s`: one number for each of 24 ways.
static func _measure(arm: Dictionary, arrays: Array, s: float, fallback: float) -> PackedFloat32Array:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / points.size()
	var found: Array = []
	for n in 24:
		found.append(PackedFloat32Array())
	for v in points.size():
		if signf(points[v].x) != signf((arm.elbow as Vector3).x) or _held(arm, bones, weights, v, per) < 0.5:
			continue
		var at := _round_of(arm, points[v])
		if absf(at.x - s) < 0.01 and at.z < 0.1:
			(found[posmod(int(floor(at.y / TAU * 24.0)), 24)] as PackedFloat32Array).append(at.z)
	var out := PackedFloat32Array()
	out.resize(24)
	for n in 24:
		var here: PackedFloat32Array = found[n]
		here.sort()
		out[n] = here[int((here.size() - 1) * 0.9)] if not here.is_empty() else -1.0
	for round_ in 24: # a gap takes its neighbours'
		for n in 24:
			if out[n] < 0.0:
				out[n] = maxf(out[(n + 1) % 24], out[(n + 23) % 24])
	var soft := PackedFloat32Array()
	soft.resize(24)
	for n in 24:
		soft[n] = fallback if out[n] < 0.0 else (out[(n + 23) % 24] + out[n] * 2.0 + out[(n + 1) % 24]) * 0.25
	return soft


static func _around(ring: PackedFloat32Array, a: float) -> float:
	var x := fposmod(a / TAU * 24.0 - 0.5, 24.0)
	var i := int(x)
	return lerpf(ring[i % 24], ring[(i + 1) % 24], x - i)


static func _profile(s: float) -> float:
	for i in range(1, SHAPE.size()):
		if s <= SHAPE[i].x:
			return lerpf(SHAPE[i - 1].y, SHAPE[i].y, smoothstep(0.0, 1.0, (s - SHAPE[i - 1].x) / (SHAPE[i].x - SHAPE[i - 1].x)))
	return SHAPE[-1].y


## The creases a leather sleeve takes, none like the next: broken folds that lie mostly round the arm, deepest in the
## crook of the elbow, a few sharp ones, and the gather above the cuff.
static func _fold(noise: FastNoiseLite, s: float, a: float) -> float:
	var round_ := Vector2(cos(a), sin(a))
	var warp := noise.get_noise_3d(round_.x * 1.7, round_.y * 1.7, s * 14.0)
	var soft := noise.get_noise_3d(round_.x * 0.9 + 5.0, round_.y * 0.9, (s + 0.016 * warp + 0.007 * round_.x) * 34.0)
	var sharp := noise.get_noise_3d(round_.x * 1.4, round_.y * 1.4 + 9.0, (s - 0.02 * warp) * 24.0 + 2.0 * round_.y)
	var much := 0.3 + 0.7 * exp(-pow((s - 0.012) / 0.052, 2.0))
	var gather := 0.0036 * exp(-pow((s - 0.181 - 0.004 * warp) / 0.011, 2.0)) * (1.0 + 0.6 * sharp)
	return much * (0.0062 * soft - 0.0026 * exp(-pow(sharp / 0.07, 2.0))) + gather


## One ring-by-ring skin. rows: [s, radius at each of ROUND + 1 points]. `flip` turns it inside out.
static func _tube(arm: Dictionary, rows: Array, keep: Dictionary, lift := 0.0) -> void:
	var first: int = keep.v.size()
	var count := rows.size()
	var across := ROUND + 1
	var grid := PackedVector3Array()
	grid.resize(count * across)
	for i in count:
		var f := _frame(arm, rows[i][0])
		var radius: PackedFloat32Array = rows[i][1]
		for k in across:
			var a := TAU * k / ROUND - PI
			grid[i * across + k] = (f[0] as Vector3) + ((f[2] as Vector3) * cos(a) + (f[3] as Vector3) * sin(a)) * (radius[k] + lift)
	for i in count:
		var s: float = rows[i][0]
		var weight := _weights(arm, s)
		var middle: Vector3 = _frame(arm, s)[0]
		for k in across:
			var along := grid[mini(i + 1, count - 1) * across + k] - grid[maxi(i - 1, 0) * across + k]
			var round_ := grid[i * across + posmod(k + 1, ROUND)] - grid[i * across + posmod(k - 1, ROUND)]
			var n := round_.cross(along).normalized()
			if n.dot(grid[i * across + k] - middle) < 0.0:
				n = -n
			keep.v.append(grid[i * across + k])
			keep.n.append(n)
			var side := (round_ - n * n.dot(round_)).normalized()
			keep.t.append_array(PackedFloat32Array([side.x, side.y, side.z, 1.0 if n.cross(side).dot(along) > 0.0 else -1.0]))
			keep.u.append(Vector2(float(k) / ROUND * 4.0, s / 0.07))
			var near := 0.0
			for step: int in [-3, 3]:
				near += grid[clampi(i + step, 0, count - 1) * across + k].distance_to(_frame(arm, rows[clampi(i + step, 0, count - 1)][0])[0])
			var proud: float = grid[i * across + k].distance_to(middle) - near * 0.5
			var shade := clampf(1.0 + proud * 380.0, 0.4, 2.6)
			var stitch := absf(angle_difference(TAU * k / ROUND - PI, -1.75)) < 0.045 and fposmod(s, 0.0135) < 0.009
			keep.c.append(Color(5.0, 4.6, 4.0) if stitch and s > 0.0 else Color(shade, shade, shade))
			keep.b.append_array(weight[0])
			keep.w.append_array(weight[1])
	for i in count - 1:
		for k in ROUND:
			var a := first + i * across + k
			var b := a + 1
			var c := a + across
			var d := c + 1
			var out: bool = (keep.v[b] - keep.v[a]).cross(keep.v[c] - keep.v[a]).dot(keep.n[a]) > 0.0 # front faces wind clockwise
			keep.i.append_array(PackedInt32Array([a, c, b, b, c, d] if out else [a, b, c, b, d, c]))


## Which bones carry a ring: the upper arm, the half-bent bone in the crook, the forearm.
static func _weights(arm: Dictionary, s: float) -> Array:
	var high := 1.0 - smoothstep(-0.045, 0.0, s)
	var low := smoothstep(0.0, 0.045, s)
	return [PackedInt32Array([arm.upper, arm.bend, arm.fore, 0]), PackedFloat32Array([high, 1.0 - high - low, low, 0.0])]


static func _blank() -> Dictionary:
	return {"c": PackedColorArray(), "v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(), "u": PackedVector2Array(), "b": PackedInt32Array(), "w": PackedFloat32Array(), "i": PackedInt32Array()}


static func _ring(radius: Callable) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ROUND + 1)
	for k in ROUND + 1:
		out[k] = radius.call(TAU * (k % ROUND) / ROUND - PI)
	return out


## The leather, rib and piping of one arm. `wrist`: how far out the hand stands under the cuff; empty on the left.
static func _sleeve(arm: Dictionary, start: PackedFloat32Array, wrist: PackedFloat32Array, pipe_at: float, leather: Dictionary, rib: Dictionary, pipe: Dictionary, lining: Dictionary) -> void:
	var right := not wrist.is_empty()
	var cut := CUT if right else CUT_L
	var stop := CUFF if right else LEFT_END - 0.028
	var noise := FastNoiseLite.new()
	noise.seed = 11 if right else 23
	noise.frequency = 1.0
	noise.fractal_octaves = 2
	var skin_of := func(s: float, a: float) -> float:
		var tuck := lerpf(-0.006, 0.0025, smoothstep(cut - 0.03, cut, s))
		var from := _around(start, a) + tuck
		var to := _profile(s) * (1.0 if right else 0.97) + _fold(noise, s, a)
		var seam := -0.0018 * exp(-pow(angle_difference(a, -2.0) / 0.09, 2.0)) + 0.0009 * exp(-pow((angle_difference(a, -2.0) - 0.2) / 0.09, 2.0))
		return lerpf(from, to, smoothstep(cut - 0.01, cut + 0.065, s)) + seam
	var rows: Array = []
	var s := cut - 0.035
	while s < stop - 0.001:
		var here := s
		rows.append([here, _ring(func(a: float) -> float: return skin_of.call(here, a))])
		s += STEP
	rows.append([stop, _ring(func(a: float) -> float: return skin_of.call(stop, a))])
	_tube(arm, rows, leather)
	# the rib: a narrow knit band that hugs, its lip turned in so that the cloth has a thickness
	var lip := stop + (END - CUFF if right else 0.028)
	var hug := func(here: float, a: float) -> float:
		var round_ := maxf(_around(wrist, a) + 0.0045, 0.0335) if right else _profile(here) * 1.0
		return (round_ if right else round_ * 0.94) + 0.0012 * cos(a * RIBS)
	var band: Array = [[stop, _ring(func(a: float) -> float: return skin_of.call(stop, a) - 0.0008)]]
	for k in 7:
		var here := lerpf(stop + 0.004, lip, k / 6.0)
		band.append([here, _ring(func(a: float) -> float: return hug.call(here, a) + (0.001 if k in [1, 5] else 0.0))])
	band.append([lip + 0.0015, _ring(func(a: float) -> float: return hug.call(lip, a) - 0.0022)])
	band.append([lip - 0.004, _ring(func(a: float) -> float: return hug.call(lip, a) - 0.0055)])
	_tube(arm, band, rib)
	var shut := 0.022 if right else 0.028
	_tube(arm, [band[-1], [lip - 0.006, _ring(func(_a: float) -> float: return shut)]], lining)
	# the piping goes on down the outside of the sleeve, and a ring of it sits above the cuff
	var strip_from := cut - 0.028
	var first: int = pipe.v.size()
	var long := int((stop - 0.006 - strip_from) / STEP)
	for i in long + 1:
		var here := lerpf(strip_from, stop - 0.006, float(i) / long)
		var a := lerpf(pipe_at, 0.2, smoothstep(-0.04, 0.1, here))
		var f := _frame(arm, here)
		var wide := 0.0031 / maxf(skin_of.call(here, a), 0.02)
		for k in 3:
			var at := a + (k - 1) * wide
			var out := (f[2] as Vector3) * cos(at) + (f[3] as Vector3) * sin(at)
			var high: float = skin_of.call(here, at) + (0.0022 if k == 1 else 0.0006)
			var weight := _weights(arm, here)
			pipe.v.append((f[0] as Vector3) + out * high)
			pipe.n.append(out)
			pipe.t.append_array(PackedFloat32Array([1, 0, 0, 1]))
			pipe.u.append(Vector2(k * 0.5, here / 0.07))
			pipe.c.append(Color.WHITE)
			pipe.b.append_array(weight[0])
			pipe.w.append_array(weight[1])
	for i in long:
		for k in 2:
			var a := first + i * 3 + k
			var out: bool = (pipe.v[a + 1] - pipe.v[a]).cross(pipe.v[a + 3] - pipe.v[a]).dot(pipe.n[a]) > 0.0
			pipe.i.append_array(PackedInt32Array([a, a + 3, a + 1, a + 1, a + 3, a + 4] if out else [a, a + 1, a + 3, a + 1, a + 4, a + 3]))


## Five nails: on the back of each last joint of his right hand, laid on the skin that is there.
static func _nails(sk: Skeleton3D, arm: Dictionary, arrays: Array, keep: Dictionary) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / points.size()
	for finger: String in ["index", "middle", "ring", "pinky", "thumb"]:
		var title := "hand_%s_b.R" % finger
		var bind: int = (arm.binds as Dictionary).get(title, -1)
		if bind < 0:
			continue
		var rest := sk.get_bone_global_rest(sk.find_bone(title))
		# the back of a finger is its bone's -z; the thumb lies on its side and turns its nail out, away from the others
		var dorsal := Vector3(0, 0, -1)
		if finger == "thumb":
			var away := rest.basis.inverse() * (rest.origin - sk.get_bone_global_rest(sk.find_bone("hand_index_a.R")).origin)
			dorsal = (dorsal + Vector3(away.x, 0.0, away.z).normalized()).normalized()
		var turn := Basis(Vector3.UP.cross(-dorsal).normalized(), Vector3.UP, -dorsal) # x across, y along, -z out of the back
		var frame := rest * Transform3D(turn, Vector3.ZERO)
		var into := frame.affine_inverse()
		var mine := PackedVector3Array()
		var tip := 0.0
		for v in points.size():
			for k in per:
				if bones[v * per + k] == bind and weights[v * per + k] > 0.5:
					mine.append(into * points[v])
					tip = maxf(tip, mine[-1].y)
		if mine.size() < 20:
			continue
		var long := 0.0135 if finger != "thumb" else 0.0165
		var wide := 0.0052 if finger != "pinky" else 0.0044
		if finger == "thumb":
			wide = 0.0068
		var mid := 0.0
		var count := 0
		for p in mine:
			if p.y > tip - long and p.y < tip - 0.003:
				mid += p.x
				count += 1
		mid /= maxf(count, 1.0)
		var first: int = keep.v.size()
		const ROWS := 6
		const COLS := 7
		var depth := PackedFloat32Array() # how far out the back of the finger is under each row
		for i in ROWS:
			var y := tip - 0.0025 - long * (1.0 - float(i) / (ROWS - 1))
			var back := 9.0
			for p in mine:
				if absf(p.x - mid) < 0.004 and absf(p.y - y) < 0.0035:
					back = minf(back, p.z)
			depth.append(back if back < 8.0 else (depth[-1] if not depth.is_empty() else -0.005))
		for i in ROWS:
			var y := tip - 0.0025 - long * (1.0 - float(i) / (ROWS - 1))
			var w := wide * (0.72 if i == 0 else (0.82 if i == ROWS - 1 else 1.0))
			for k in COLS:
				var u := float(k) / (COLS - 1) * 2.0 - 1.0
				var rim := i == 0 or i == ROWS - 1 or k == 0 or k == COLS - 1
				# a shallow arch over the finger's own round
				var at := Vector3(mid + w * u, y, depth[i] + u * u * 0.0016 - (-0.0002 if rim else 0.0007))
				keep.v.append(frame * at)
				keep.n.append(frame.basis * Vector3(u * 0.45, 0.0, -1.0).normalized())
				keep.t.append_array(PackedFloat32Array([1, 0, 0, 1]))
				keep.u.append(Vector2(float(k) / (COLS - 1), float(i) / (ROWS - 1)))
				keep.c.append(Color.WHITE)
				keep.b.append_array(PackedInt32Array([bind, 0, 0, 0]))
				keep.w.append_array(PackedFloat32Array([1, 0, 0, 0]))
		for i in ROWS - 1:
			for k in COLS - 1:
				var a := first + i * COLS + k
				keep.i.append_array(PackedInt32Array([a, a + 1, a + COLS, a + 1, a + COLS + 1, a + COLS])) # rows go up the finger: clockwise from outside


## Wet pebbled hide, made here: [albedo wear, roughness, normal]. Rain stands on it in beads.
static func _hide() -> Array:
	const N := 256
	var pebble := FastNoiseLite.new()
	pebble.noise_type = FastNoiseLite.TYPE_CELLULAR
	pebble.seed = 2089
	pebble.frequency = 0.085
	var broad := FastNoiseLite.new()
	broad.seed = 7
	broad.frequency = 0.012
	var height := pebble.get_seamless_image(N, N)
	height.convert(Image.FORMAT_RGBA8)
	var scuff := broad.get_seamless_image(N, N)
	scuff.convert(Image.FORMAT_L8)
	var grain := height.get_data()
	var mottle := scuff.get_data()
	var tones := PackedByteArray()
	var roughs := PackedByteArray()
	tones.resize(N * N)
	roughs.resize(N * N)
	for i in N * N:
		var k := mottle[i] / 255.0
		tones[i] = int(clampf(0.86 + 0.22 * (k - 0.5) + 0.08 * (grain[i * 4] / 255.0 - 0.4), 0.0, 1.0) * 255.0)
		roughs[i] = int(clampf(0.56 + 0.3 * (k - 0.5), 0.0, 1.0) * 255.0)
	var tone := Image.create_from_data(N, N, false, Image.FORMAT_L8, tones)
	var rough := Image.create_from_data(N, N, false, Image.FORMAT_L8, roughs)
	tone.convert(Image.FORMAT_RGBA8)
	rough.convert(Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2089
	for n in 90:
		var at := Vector2i(rng.randi_range(0, N - 1), rng.randi_range(0, N - 1))
		var size := rng.randf_range(1.2, 3.0)
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				var d := Vector2(dx, dy).length() / size
				if d < 1.0:
					var p := Vector2i(posmod(at.x + dx, N), posmod(at.y + dy, N))
					var dome := sqrt(1.0 - d * d)
					height.set_pixel(p.x, p.y, Color(0.4 + 0.6 * dome, 0.4 + 0.6 * dome, 0.4 + 0.6 * dome))
					rough.set_pixel(p.x, p.y, Color(0.06, 0.06, 0.06))
	height.bump_map_to_normal_map(1.5)
	var out: Array = []
	for img: Image in [tone, rough, height]:
		img.generate_mipmaps(img == height)
		out.append(ImageTexture.create_from_image(img))
	return out


static func _leather(colour: Color, rough: float, hide: Array, depth: float, title: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = title
	m.vertex_color_use_as_albedo = true
	m.albedo_color = colour
	m.albedo_texture = hide[0]
	m.roughness = rough
	m.roughness_texture = hide[1]
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.metallic_specular = 0.7
	m.normal_enabled = true
	m.normal_texture = hide[2]
	m.normal_scale = depth
	m.rim_enabled = true # as the rest of his jacket has it (look/characters.gd)
	m.rim = 0.16
	m.rim_tint = 0.45
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.set_meta("worn", "yes")
	return m


static func _build(skin: Skin, sk: Skeleton3D, source: ArrayMesh, named: PackedStringArray, glow: Color) -> Array:
	var coat := named.find("hero")
	var hand := named.find("hero_hand_skin")
	var left := _arm(sk, skin, "L")
	var right := _arm(sk, skin, "R")
	var cloth := source.surface_get_arrays(coat)
	var flesh := _shaped(sk, source.surface_get_arrays(hand))
	var wrist := _measure(right, flesh, 0.214, 0.032)

	var surfaces: Array = (source.get("_surfaces") as Array).duplicate()
	surfaces[coat] = _cut(cloth, surfaces[coat], [left, right], func(arm: Dictionary, s: float) -> bool: return s > (CUT if arm.side == "R" else CUT_L))
	surfaces[hand] = _cut(flesh, _surface(flesh, surfaces[hand]), [right], func(_arm_: Dictionary, s: float) -> bool: return s < HAND_FROM)
	var mesh := ArrayMesh.new()
	mesh.set("_surfaces", surfaces)

	var leather := _blank()
	var rib := _blank()
	var pipe := _blank()
	var lining := _blank()
	var nail := _blank()
	_sleeve(right, _measure(right, cloth, CUT - 0.008, 0.062), wrist, PIPE_AT, leather, rib, pipe, lining)
	_sleeve(left, _measure(left, cloth, CUT_L - 0.008, 0.062), PackedFloat32Array(), PIPE_AT, leather, rib, pipe, lining)
	_nails(sk, right, flesh, nail)

	var hide := _hide()
	var dye := LEATHER
	var shine := _leather(dye * Color(1.06, 1.09, 1.16), 1.0, hide, 0.9, "arm_leather") # as the jacket's own maps read
	var knit := _leather(dye, 1.6, hide, 0.35, "arm_rib")
	knit.rim_enabled = false # a matte knit: a rim light on it reads as a blue hoop
	var inside := StandardMaterial3D.new()
	inside.resource_name = "arm_lining"
	inside.albedo_color = Color(0.015, 0.015, 0.02)
	inside.roughness = 1.0
	inside.metallic_specular = 0.05
	inside.cull_mode = BaseMaterial3D.CULL_DISABLED
	inside.set_meta("worn", "yes")
	var piping := StandardMaterial3D.new()
	piping.resource_name = "arm_piping"
	piping.albedo_color = Color(0.03, 0.12, 0.2)
	piping.roughness = 0.35
	piping.emission_enabled = true
	piping.emission = glow
	piping.emission_energy_multiplier = 1.5
	piping.cull_mode = BaseMaterial3D.CULL_DISABLED
	piping.set_meta("worn", "yes")
	var nails := StandardMaterial3D.new()
	nails.resource_name = "arm_nail"
	nails.albedo_color = SKIN.lerp(Color(0.86, 0.62, 0.6), 0.25)
	nails.roughness = 0.2
	nails.cull_mode = BaseMaterial3D.CULL_DISABLED
	nails.set_meta("worn", "yes")
	for row: Array in [[leather, shine], [rib, knit], [pipe, piping], [lining, inside], [nail, nails]]:
		var made: Dictionary = row[0]
		if (made.i as PackedInt32Array).is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = made.v
		arrays[Mesh.ARRAY_NORMAL] = made.n
		arrays[Mesh.ARRAY_COLOR] = made.c
		arrays[Mesh.ARRAY_TANGENT] = made.t
		arrays[Mesh.ARRAY_TEX_UV] = made.u
		arrays[Mesh.ARRAY_BONES] = made.b
		arrays[Mesh.ARRAY_WEIGHTS] = made.w
		arrays[Mesh.ARRAY_INDEX] = made.i
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, row[1])
		if row[1] == piping:
			mesh.set_meta("piping", mesh.get_surface_count() - 1)
	mesh.set_meta("arms", "yes")
	return [mesh, piping]
