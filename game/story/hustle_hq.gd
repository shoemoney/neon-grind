extends Node3D
## Shoe HQ as he has paid for it, built onto the house the parks builder made: 1 lights,
## 2 two lit rails from the roof down to the plaza under a neon sign, 3 a wall of medals and two beams over the roof.
## And the rent, in bundles on a pallet by the door. The pictures are drawn by a script of our own.

const Plain := preload("res://look/plain.gd")
const Kit := preload("res://world/skate_kit.gd")
const Goods := preload("res://story/hustle_goods.gd")
const Y := 0.15
const FRONT := 139.9 ## z of the brick front, facing north
const PILE: Array[Vector3i] = [Vector3i(50, 7, 3), Vector3i(250, 20, 6), Vector3i(500, 40, 10), Vector3i(750, 60, 14), Vector3i(1000, 84, 20)] ## from this rent on: bundles, loose notes
const BUNDLE := Vector3(0.42, 0.1, 0.18)
const DISC := 0.46

var turf: TurfWar
var _stages: Array[Node3D] = []
var _rails: Array[Rail] = []
var _pile: MultiMesh
var _notes: MultiMesh
var _stand: Node3D ## the pallet and the lamp over it
var _sum: Label3D
var _shown := -1
var _wall: MultiMesh
var _metals: PackedInt32Array = [] ## what hangs there now
var _kept: Array = [] ## art and shaders, read before the game starts so that buying a stage does not stall it
var _wait := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # built behind the shop page, not in the first second back on the street
	for file: String in ["note.webp", "medals.webp", "ollie.webp", "medal.gdshader", "board.gdshader", "ollie.gdshader", "chase.gdshader"]:
		_kept.append(load("res://story/hustle_" + file))

## Beside the door, clear of the way in, the shop and the mission ring.
func pile_at() -> Vector3:
	return Vector3(5.6, Y, 138.7)

func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.2
	refresh()

## Brings the building in line with the save. Cheap when nothing has changed.
func refresh() -> void:
	if turf == null or turf.missions == null or not turf.missions._placed or G.city == null:
		return
	var want := Goods.hq_stage()
	if _stages.size() < want: # one at a time, also after loading a save with all three
		_build(_stages.size() + 1)
	for i in _stages.size():
		_show(i, i < want)
	if _pile == null:
		_build_stand()
		_build_pile()
	_fill_pile()
	if _wall and want >= 3:
		_colour_wall()

## A new game keeps the city: what was built stays there, out of sight and out of the way.
func _show(i: int, on: bool) -> void:
	var stage := _stages[i]
	if stage.visible == on:
		return
	stage.visible = on
	for body in stage.find_children("*", "CollisionShape3D", true, false):
		(body as CollisionShape3D).set_deferred("disabled", not on)
	if i == 1:
		for r in _rails: # nobody grinds a rail that is not there
			for k in r.points.size():
				r.points[k].y += 60.0 if on else -60.0

func _build(n: int) -> void:
	var root := Node3D.new()
	root.name = "Stage%d" % n
	add_child(root)
	var k := Kit.new(root, G.city)
	k.begin("HQ_%d" % n)
	match n:
		1: _lights(k)
		2: _drop(k, root)
		_: _trophies(k, root)
	k.commit()
	k.flush()
	_stages.append(root)

## Festoons from the roof to two masts, wall washers and a lit cornice.
func _lights(k: Kit) -> void:
	var lamps: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		var top := Vector3(s * 16.3, Y + 8.0, 131.6)
		k.tube(PackedVector3Array([Vector3(top.x, Y, top.z), top]), 0.07, "metal_dark", false, 8)
		k.box(Vector3(top.x, Y + 0.12, top.z), Vector3(0.5, 0.24, 0.5), 0.0, "concrete_dark", false)
		for far: Vector3 in [Vector3(s * 14.0, Y + 6.7, FRONT), Vector3(s * 4.2, Y + 6.7, FRONT), Vector3(-s * 16.3, Y + 8.0, 131.6)]:
			if far.x * s < -10.0 and s > 0.0:
				continue # the long one between the masts hangs once
			var wire: PackedVector3Array = []
			var steps := 18
			for i in steps + 1:
				var u := float(i) / steps
				var p := top.lerp(far, u)
				p.y -= sin(u * PI) * top.distance_to(far) * 0.055
				wire.append(p)
				if i > 0 and i < steps and i % 2 == 1:
					lamps.append(p + Vector3.DOWN * 0.12)
			k.tube(wire, 0.012, "metal_dark", false, 4)
		for x: float in [6.4, 10.0, 14.0, 18.0]:
			k.box(Vector3(s * x, Y + 0.12, FRONT - 0.35), Vector3(0.5, 0.16, 0.22), 0.0, "neon_amber", false)
		k.box(Vector3(s * 12.3, Y + 6.55, FRONT - 0.04), Vector3(15.2, 0.09, 0.06), 0.0, "neon_amber", false)
		k.light(Vector3(s * 11.0, 1.6, FRONT - 2.6), Color(1.0, 0.72, 0.36), 1.0, 13.0)
	for p in lamps:
		k.cylinder(p, 0.1, 0.19, "lamp", false, 8)
	k.light(Vector3(0, 5.2, 134.5), Color(1.0, 0.8, 0.52), 1.5, 15.0)

## The roof drop: from the roof over the forecourt and past the quarter pipe to the plaza, and the sign that sells it.
func _drop(k: Kit, root: Node3D) -> void:
	var before: int = (G.city.get("rails") as Array).size()
	var track := SurfaceTool.new()
	track.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		var pts: PackedVector3Array = []
		var spine: PackedVector3Array = []
		var run := 0.0
		for i in 45:
			var z := lerpf(143.2, 116.0, i / 44.0)
			var w := clampf((140.4 - z) / (140.4 - 117.0), 0.0, 1.0)
			var at := Vector3(s * lerpf(17.2, 22.4, w), Y + lerpf(7.8, 0.62, lerpf(w, smoothstep(0.0, 1.0, w), 0.6)), z)
			pts.append(at)
			spine.append(at + Vector3.DOWN * minf(0.42, (at.y - Y) * 0.6))
			if i > 0:
				var a := pts[i - 1] + Vector3.DOWN * 0.13
				var b := at + Vector3.DOWN * 0.13
				var o := (b - a).cross(Vector3.UP).normalized() * 0.3
				var next := run + a.distance_to(b)
				var quad := [[a - o, run, 0.0], [a + o, run, 1.0], [b + o, next, 1.0], [a - o, run, 0.0], [b + o, next, 1.0], [b - o, next, 0.0]]
				for v: Array in quad:
					track.set_uv(Vector2(v[1], v[2]))
					track.add_vertex(v[0])
				run = next
				if i % 2 == 0:
					k.tube(PackedVector3Array([spine[i - 1], b + o * 0.9]), 0.02, "metal_dark", false, 4)
					k.tube(PackedVector3Array([spine[i - 1], b - o * 0.9]), 0.02, "metal_dark", false, 4)
		k.round_rail(pts, 100.0, "neon_white")
		k.tube(spine, 0.06, "metal_dark", false, 8)
		for i: int in [14, 25, 35]:
			for side: float in [-1.0, 1.0]:
				k.tube(PackedVector3Array([spine[i], Vector3(spine[i].x + side * 0.16 * spine[i].y, Y, spine[i].z)]), 0.05, "metal_dark", false, 6)
	var strip := MeshInstance3D.new()
	strip.mesh = track.commit()
	strip.material_override = _shader("chase")
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(strip)
	# the sign, on two lattice masts behind the S
	var mid := Vector3(0, Y + 14.9, 141.6)
	k.box(mid + Vector3(0, 0, 0.12), Vector3(22.6, 7.0, 0.16), 0.0, "metal_dark", false)
	for s: float in [-1.0, 1.0]:
		k.truss(Vector3(s * 8.5, Y + 7.3, 142.2), Vector3(s * 8.5, Y + 18.0, 142.2), 0.6)
		k.tube(PackedVector3Array([Vector3(s * 8.5, Y + 14.0, 142.5), Vector3(s * 8.5, Y + 7.3, 147.5)]), 0.06, "metal_dark", false, 6)
		k.box(mid + Vector3(s * 11.28, 0, -0.03), Vector3(0.16, 7.0, 0.12), 0.0, "neon_amber", false)
		k.box(mid + Vector3(0, s * 3.48, -0.03), Vector3(22.6, 0.16, 0.12), 0.0, "neon_amber", false)
	root.add_child(_picture(mid, Vector2(22.2, 6.8), _shader("ollie", "art", "ollie")))
	for r: Rail in (G.city.get("rails") as Array).slice(before):
		_rails.append(r)

## A flat picture on the front, looking north.
func _picture(at: Vector3, size: Vector2, mat: Material) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	quad.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.position = at
	mi.rotation.y = PI
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

func _shader(name_: String, slot: String = "", art: String = "") -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://story/hustle_%s.gdshader" % name_)
	if slot != "":
		mat.set_shader_parameter(slot, load("res://story/hustle_%s.webp" % art))
	return mat

## Medals over the windows: twelve missions on the left, twelve lines on the right, each with its own sign in the
## metal it earned. What he has not earned yet is an empty socket with the sign at the bottom.
func _trophies(k: Kit, root: Node3D) -> void:
	for s: float in [-1.0, 1.0]:
		var board := _picture(Vector3(s * 12.2, Y + 5.22, FRONT - 0.09), Vector2(13.4, 2.6), _shader("board"))
		(board.get_active_material(0) as ShaderMaterial).set_shader_parameter("size", Vector2(13.4, 2.6))
		root.add_child(board)
		k.box(Vector3(s * 12.2, Y + 5.22, FRONT - 0.03), Vector3(13.5, 2.7, 0.1), 0.0, "metal_dark", false)
		for i in 4: # a picture lamp over every six medals
			var x := s * 12.2 + (i - 1.5) * 3.35
			k.tube(PackedVector3Array([Vector3(x, Y + 6.62, FRONT), Vector3(x, Y + 6.86, FRONT - 0.3), Vector3(x, Y + 6.78, FRONT - 0.62)]), 0.025, "brass", false, 6)
			k.box(Vector3(x, Y + 6.74, FRONT - 0.62), Vector3(0.9, 0.09, 0.16), 0.0, "brass", false)
			k.box(Vector3(x, Y + 6.685, FRONT - 0.62), Vector3(0.8, 0.03, 0.1), 0.0, "lamp", false)
	k.label("JOBS DONE", Vector3(-12.2, Y + 6.24, FRONT - 0.1), Vector3(0, PI, 0), 0.0021, Color(1.5, 1.15, 0.6))
	k.label("LINES HELD", Vector3(12.2, Y + 6.24, FRONT - 0.1), Vector3(0, PI, 0), 0.0021, Color(1.5, 1.15, 0.6))
	_wall = MultiMesh.new()
	_wall.transform_format = MultiMesh.TRANSFORM_3D
	_wall.use_custom_data = true
	_wall.mesh = _disc()
	_wall.instance_count = 24
	for i in 24:
		var side := -1.0 if i < 12 else 1.0
		_wall.set_instance_transform(i, Transform3D(Basis(Vector3.UP, PI), Vector3(side * 12.2 + (2.5 - i % 6) * 2.12, Y + 5.53 - (i % 12) / 6 * 1.03, FRONT - 0.09)))
		_wall.set_instance_custom_data(i, Color(i, 0, 0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _wall
	mi.material_override = _shader("medal", "sheet", "medals")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 90.0
	root.add_child(mi)
	for s: float in [-1.0, 1.0]:
		k.light(Vector3(s * 12.2, 6.3, FRONT - 2.2), Color(1.0, 0.82, 0.55), 0.7, 8.0)
		var beam := MeshInstance3D.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 2.4
		tube.bottom_radius = 0.3
		tube.height = 80.0
		tube.radial_segments = 14
		tube.rings = 0
		tube.cap_top = false
		tube.cap_bottom = false
		var light := StandardMaterial3D.new()
		light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		light.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		light.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		light.cull_mode = BaseMaterial3D.CULL_DISABLED
		light.albedo_color = Color(0.1, 0.71, 1.0, 0.055)
		tube.material = Plain.tidy(light)
		beam.mesh = tube
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beam.position = Vector3(s * 15.0, Y + 7.4, 149.0)
		beam.rotation.z = -s * 0.22
		beam.position += beam.basis.y * 40.0
		root.add_child(beam)
		k.cylinder(Vector3(s * 15.0, Y + 7.3, 149.0), 0.55, 0.5, "metal_dark", false, 16)

## A coin lying on the plane z = 0 and looking along +z; UV2.x is 1 on the face and 0 on the edge.
func _disc() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_tangent(Plane(1, 0, 0, 1))
	var n := 36
	for i in n:
		var a := Vector3(cos(TAU * i / n), sin(TAU * i / n), 0)
		var b := Vector3(cos(TAU * (i + 1) / n), sin(TAU * (i + 1) / n), 0)
		var lift := Vector3.BACK * 0.07
		for v: Vector3 in [Vector3.ZERO, b, a]:
			st.set_normal(Vector3.BACK)
			st.set_uv(Vector2(0.5 + v.x * 0.5, 0.5 - v.y * 0.5))
			st.set_uv2(Vector2(1, 0))
			st.add_vertex(v * DISC + lift)
		for v: Array in [[a, 1.0], [b, 1.0], [b, 0.0], [a, 1.0], [b, 0.0], [a, 0.0]]:
			st.set_normal(v[0])
			st.set_uv(Vector2(0.5, 0.5))
			st.set_uv2(Vector2.ZERO)
			st.add_vertex((v[0] as Vector3) * DISC + lift * float(v[1]))
	return st.commit()

## 0 for an empty socket, then bronze, silver and gold.
func _colour_wall() -> void:
	var now: PackedInt32Array = []
	for d in turf.missions._defs.slice(0, 12):
		now.append(turf.missions.medals_of(d["id"]).count(true))
	for line in 12:
		now.append(LegendLines.medal_for(line, LegendLines.best(line)))
	if now == _metals:
		return
	_metals = now
	for i in now.size():
		_wall.set_instance_custom_data(i, Color(i, now[i], 0))

## What the rent lies on: a pallet, and a lamp on the wall that shows it at night.
func _build_stand() -> void:
	_stand = Node3D.new()
	_stand.name = "Stand"
	add_child(_stand)
	var k := Kit.new(_stand, G.city)
	k.begin("HQ_till")
	var at := pile_at()
	for i in 7:
		k.box(at + Vector3((i - 3) * 0.29, 0.125, 0), Vector3(0.24, 0.025, 1.12), 0.0, "lumber", false)
	for z: float in [-0.5, 0.0, 0.5]:
		k.box(at + Vector3(0, 0.06, z), Vector3(1.98, 0.1, 0.1), 0.0, "lumber", false)
	var arm := at + Vector3(0, 2.5, 0)
	k.tube(PackedVector3Array([Vector3(arm.x, arm.y, FRONT), arm + Vector3(0, 0.3, 0.7), arm + Vector3(0, 0.34, 0.3), arm + Vector3(0, 0.14, 0)]), 0.03, "metal_dark", false, 8)
	k.taper(PackedVector3Array([arm + Vector3(0, 0.18, 0), arm + Vector3(0, 0.06, 0), arm + Vector3(0, -0.1, 0)]), PackedFloat32Array([0.05, 0.12, 0.27]), "metal_dark", 16)
	k.cylinder(arm + Vector3(0, -0.13, 0), 0.1, 0.1, "lamp", false, 12)
	k.light(at + Vector3(0, 1.9, -0.25), Color(1.0, 0.78, 0.48), 0.42, 2.9)
	k.commit()
	k.flush()

## A hundred notes with a paper strip round them: pinched in the middle, a little fat at both ends.
func _bundle() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cuts: Array[Vector2] = [Vector2(-0.5, 0.9), Vector2(-0.4, 1.0), Vector2(-0.2, 0.93), Vector2(-0.09, 0.78), Vector2(0.09, 0.78), Vector2(0.2, 0.93), Vector2(0.4, 1.0), Vector2(0.5, 0.9)]
	var face := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv: Rect2) -> void:
		var n := (c - a).cross(b - a).normalized()
		for v: Array in [[a, uv.position], [b, Vector2(uv.end.x, uv.position.y)], [c, uv.end], [a, uv.position], [c, uv.end], [d, Vector2(uv.position.x, uv.end.y)]]:
			st.set_normal(n)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	var h := BUNDLE * 0.5
	for i in cuts.size() - 1:
		var x0 := cuts[i].x * BUNDLE.x
		var x1 := cuts[i + 1].x * BUNDLE.x
		var y0 := cuts[i].y * h.y
		var y1 := cuts[i + 1].y * h.y
		var u := Rect2(cuts[i].x + 0.5, 0.432, cuts[i + 1].x - cuts[i].x, 0.42)
		face.call(Vector3(x0, y0, -h.z), Vector3(x1, y1, -h.z), Vector3(x1, y1, h.z), Vector3(x0, y0, h.z), u)
		u.position.y = 0.862
		u.size.y = 0.066
		face.call(Vector3(x0, y0, h.z), Vector3(x1, y1, h.z), Vector3(x1, -y1, h.z), Vector3(x0, -y0, h.z), u)
		face.call(Vector3(x1, y1, -h.z), Vector3(x0, y0, -h.z), Vector3(x0, -y0, -h.z), Vector3(x1, -y1, -h.z), Rect2(1.0 - u.end.x, u.position.y, u.size.x, u.size.y))
	for s: float in [-1.0, 1.0]:
		var x := s * h.x
		face.call(Vector3(x, h.y * 0.9, h.z * s), Vector3(x, h.y * 0.9, -h.z * s), Vector3(x, -h.y * 0.9, -h.z * s), Vector3(x, -h.y * 0.9, h.z * s), Rect2(0.01, 0.936, 0.41, 0.058))
	return st.commit()

## One note, curled by the rain.
func _note() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(i: int, j: int) -> void:
		var u := i / 6.0
		st.set_uv(Vector2(u, j * 0.425))
		st.add_vertex(Vector3((u - 0.5) * BUNDLE.x, 0.012 + 0.05 * pow(absf(u - 0.45) * 2.0, 2.2) + 0.012 * sin(u * 9.0 + j), (j - 0.5) * BUNDLE.z))
	for i in 6:
		for v: Array in [[i, 0], [i + 1, 0], [i + 1, 1], [i, 0], [i + 1, 1], [i, 1]]:
			at.call(v[0], v[1])
	st.generate_normals()
	return st.commit()

func _build_pile() -> void:
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = load("res://story/hustle_note.webp")
	paper.vertex_color_use_as_albedo = true
	paper.roughness = 0.34 # it has been out in the rain
	paper.metallic_specular = 0.6
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	Plain.tidy(paper)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var most := PILE[PILE.size() - 1]
	_pile = _heap(_bundle(), most.y, paper)
	_notes = _heap(_note(), most.z, paper)
	var slots: Array[Vector3] = [] # four by five to a layer, then a smaller heap on top
	for layer: Array in [[4, 5], [4, 5], [4, 5], [3, 4], [2, 3]]:
		var spots: Array[Vector3] = []
		for i: int in layer[0]:
			for j: int in layer[1]:
				spots.append(Vector3((i - (layer[0] - 1) * 0.5) * 0.445, 0.19 + slots.size() / 20 * 0.1, (j - (layer[1] - 1) * 0.5) * 0.198))
		if layer[0] == 2:
			for v in spots.size():
				spots[v].y = 0.19 + 0.4
		spots.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.length_squared() + a.z * 0.2 < b.length_squared() + b.z * 0.2)
		slots.append_array(spots)
	for i in most.y:
		var where := Transform3D.IDENTITY
		if i < slots.size():
			where = Transform3D(Basis(Vector3.UP, rng.randf_range(-0.1, 0.1) + (PI if rng.randf() < 0.5 else 0.0)), slots[i] + Vector3(rng.randf_range(-0.02, 0.02), 0, rng.randf_range(-0.012, 0.012)))
		else: # the last ones do not fit any more and lean against the front
			var n := i - slots.size()
			where = Transform3D(Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)) * Basis(Vector3.RIGHT, rng.randf_range(-1.15, -0.3)), Vector3((n - 2.5) * 0.4 + rng.randf_range(-0.12, 0.12), 0.085, rng.randf_range(-0.86, -0.7)))
		_pile.set_instance_transform(i, where)
		_pile.set_instance_color(i, Color(0.44, 0.62, 0.48) * rng.randf_range(0.6, 0.95))
	for i in most.z: # around the pallet, some on it
		var a := rng.randf_range(PI * 0.95, TAU * 1.02)
		var r := rng.randf_range(0.75, 1.5)
		_notes.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(-0.12, 0.12)), Vector3(cos(a) * r * 1.25, 0.012, sin(a) * r * 0.95)))
		_notes.set_instance_color(i, Color(0.48, 0.66, 0.52) * rng.randf_range(0.7, 0.95))
	_sum = Label3D.new()
	if ResourceLoader.exists("res://assets/fonts/BlackOpsOne-Regular.ttf"):
		_sum.font = load("res://assets/fonts/BlackOpsOne-Regular.ttf")
	_sum.font_size = 96
	_sum.pixel_size = 0.0036
	_sum.outline_size = 18
	_sum.modulate = Color("#FFE9B8")
	_sum.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sum.visibility_range_end = 45.0
	add_child(_sum)

func _heap(mesh: Mesh, count: int, mat: Material) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.position = pile_at()
	mi.visibility_range_end = 70.0
	add_child(mi)
	return mm

## How many steps high the rent lies: 0 nothing, 5 all of it.
static func step_of(cash: int) -> int:
	var n := 0
	while n < PILE.size() and cash >= PILE[n].x:
		n += 1
	return n

func _fill_pile() -> void:
	var cash := turf.till()
	if cash == _shown:
		return
	_shown = cash
	var step := step_of(cash)
	_pile.visible_instance_count = PILE[step - 1].y if step > 0 else 0
	_notes.visible_instance_count = PILE[step - 1].z if step > 0 else 0
	_stand.visible = step > 0 or Array(G.DISTRICTS).any(func(d: String) -> bool: return turf.owned(d))
	_sum.visible = step > 0
	_sum.text = "$" + Missions.commas(cash)
	_sum.position = pile_at() + Vector3.UP * (0.55 + 0.1 * step)
