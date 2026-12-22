class_name SkateKit
extends RefCounted
## Procedural skate architecture. Geometry is batched per material per chunk; every curve comes from
## sweep(): a (run, rise) profile swept along a path with outward directions.
## Local frame of a ramp: you ride along `forward` (yaw 0 = -Z) and the ramp rises that way.
## Rail points are the top contact surface. Rails and posts have no collision, so nothing snags.

const HARD_ANGLE := 0.6
const TUBE_R := 0.045
const SHADOW_CASTERS: Array = ["concrete", "concrete_dark", "plaza_tile", "brick", "ramp_ply", "ply_dark", "graphite", "graphite_dark",
		"metal_dark", "ramp_steel", "rail_metal", "container_blue", "container_rust", "granite"]
## Flat colours merged into one material per district: alpha = self-light.
const NEONS: Dictionary = {"neon_blue": Color("19b5ff"), "neon_magenta": Color("ff2e88"), "neon_amber": Color("ffb020"),
		"neon_teal": Color("19ffd0"), "neon_red": Color("ff2430"), "neon_white": Color("e6f0ff")}
const PAINTS: Dictionary = {"paint_white": Color(0.75, 0.78, 0.85, 0.25), "paint_blue": Color(0.05, 0.45, 0.85, 0.35),
		"paint_magenta": Color(0.8, 0.1, 0.42, 0.35), "paint_amber": Color(0.85, 0.55, 0.08, 0.3), "scar": Color(0.55, 0.57, 0.62, 0.05),
		"cloth": Color(0.14, 0.2, 0.36, 0.12), "banner": Color(0.3, 0.01, 0.05, 0.35), "brass": Color(0.55, 0.42, 0.2, 0.16),
		"leaf": Color(0.08, 0.55, 0.4, 0.8), "grass": Color(0.2, 0.75, 0.55, 0.7), "lamp": Color(1.0, 0.85, 0.6, 2.2),
		"plant": Color(0.04, 0.22, 0.1, 0.0), "hazard_flat": Color(0.9, 0.65, 0.05, 0.1)}
const WASHES: Dictionary = {"tint_dark": Color(0.0, 0.0, 0.02, 0.26), "tint_light": Color(0.75, 0.78, 0.9, 0.09),
		"tint_warm": Color(0.35, 0.22, 0.14, 0.14), "tint_paint": Color(0.82, 0.83, 0.86, 0.5), "tint_yellow": Color(0.78, 0.6, 0.14, 0.55)}
const WOOD_CHUNKS: Array = ["Yard", "HQ", "Hideout", "LayersYard", "LayersHQ", "Den"]
const Dress := preload("res://world/parks/dress.gd")

var root: Node3D
var city: Node3D
var rail_count := 0
var light_count := 0
var joins: Array[Dictionary] = [] ## {foot, dir} where a ramp meets its floor
var transitions: Array[Dictionary] = [] ## {foot, dir, run} curved quarters, for tests

var _chunk: Node3D
var _batch: Dictionary = {}
var _pending: Dictionary = {}
var _col := PackedVector3Array()
var _body: StaticBody3D
var _mats: Dictionary = {}
var _look: GDScript


func _init(root_node: Node3D, city_node: Node3D) -> void:
	root = root_node
	city = city_node
	if ResourceLoader.exists("res://look/look.gd"):
		var s: GDScript = load("res://look/look.gd") as GDScript
		if s != null and s.can_instantiate():
			_look = s


# ---------------------------------------------------------------- batching

func begin(chunk_name: String) -> void:
	_chunk = Node3D.new()
	_chunk.name = chunk_name
	root.add_child(_chunk)
	_batch = {}
	_col = PackedVector3Array()
	_body = StaticBody3D.new()
	_body.collision_layer = 1
	_body.collision_mask = 0
	_chunk.add_child(_body)


## Collision stays per chunk; geometry is pooled by district and material and built by flush().
func commit() -> void:
	var wood: bool = String(_chunk.name) in WOOD_CHUNKS
	var region := _region(String(_chunk.name))
	for id: String in _batch:
		var b: Dictionary = _batch[id]
		var mid: String = id
		if not wood and id == "ramp_ply":
			mid = "graphite"
		elif not wood and id == "ply_dark":
			mid = "graphite_dark"
		var colour := Color.WHITE
		if NEONS.has(mid):
			colour = Color(NEONS[mid], (2.0 if mid == "neon_white" else 2.8) / 4.0)
			mid = "neon_v"
		elif PAINTS.has(mid):
			colour = PAINTS[mid]
			colour.a /= 4.0
			mid = "paint_v"
		elif WASHES.has(mid):
			colour = WASHES[mid]
			mid = "tint_v"
		var key := region + "|" + mid
		if not _pending.has(key):
			_pending[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "c": PackedColorArray()}
		var p: Dictionary = _pending[key]
		p.v.append_array(b.v)
		p.n.append_array(b.n)
		p.uv.append_array(b.uv)
		if mid in ["neon_v", "paint_v", "tint_v"]:
			var cs: PackedColorArray = []
			cs.resize((b.v as PackedVector3Array).size())
			cs.fill(colour)
			p.c.append_array(cs)
	if not _col.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(_col)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		_body.add_child(cs)
	_batch = {}


static func _region(chunk: String) -> String:
	for key: String in ["Plaza", "Cut", "Yard", "Heights", "HQ"]:
		if chunk.contains(key):
			return key
	if chunk in ["Den"]:
		return "Yard"
	if chunk in ["Mega", "Arena"]:
		return "Heights"
	if chunk == "Hideout":
		return "HQ"
	return "Street" if chunk != "Rooftops" else "Roof"


## One mesh per district per material. Only the big solids cast shadows: every caster is redrawn
## once per shadow cascade, which was most of the parks' draw calls.
func flush() -> void:
	for key: String in _pending:
		var p: Dictionary = _pending[key]
		var id := key.get_slice("|", 1)
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = p.v
		arr[Mesh.ARRAY_NORMAL] = p.n
		arr[Mesh.ARRAY_TEX_UV] = p.uv
		if not (p.c as PackedColorArray).is_empty():
			arr[Mesh.ARRAY_COLOR] = p.c
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, material(id))
		var mi := MeshInstance3D.new()
		mi.name = key.replace("|", "_").replace(":", "_")
		mi.mesh = mesh
		if not id in SHADOW_CASTERS:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_pending = {}


func material(id: String) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m: Material = null
	if id == "logo":
		var lm := StandardMaterial3D.new()
		if ResourceLoader.exists("res://assets/tex/logo.png"):
			var tex: Texture2D = load("res://assets/tex/logo.png")
			lm.albedo_texture = tex
			lm.emission_enabled = true
			lm.emission_texture = tex
			lm.emission_energy_multiplier = 0.05
		lm.albedo_color = Color(0.42, 0.45, 0.52) # a painted inlay, not a lamp under the rider
		lm.roughness = 0.6
		lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		lm.alpha_scissor_threshold = 0.6
		m = lm
	elif id.begins_with("px:"):
		m = _painted(id.substr(3))
	elif id.begins_with("ad:") or id.begins_with("tag:") or id == "deck":
		m = _art(id)
	elif id == "pool":
		m = _pool()
	elif _accent(id) != null:
		m = _accent(id)
	elif _look != null and id != "plant":
		m = _skate_surface(id)
		if m == null:
			m = _look.call("mat", id) as Material
	if m == null:
		m = _fallback(id)
	_mats[id] = m
	return m


## Lighter cuts of the Look shaders for anything you ride, so transitions read at night.
func _skate_surface(id: String) -> Material:
	match id:
		"concrete": return _look.call("shader_mat", "slab", {"base_color": Color(0.5, 0.52, 0.6), "wet": 0.22, "wear": 0.7}) as Material
		"concrete_dark": return _look.call("shader_mat", "slab", {"base_color": Color(0.27, 0.28, 0.36), "wet": 0.3, "wear": 0.7}) as Material
		"ramp_steel": return _look.call("shader_mat", "metal", {"base_color": Color(0.42, 0.47, 0.58), "metallic": 0.35, "roughness": 0.38, "brushed": 0.2, "grime": 0.3, "seams": 1.0}) as Material
		"ramp_ply": return _look.call("shader_mat", "ply", {"wood": Color(0.6, 0.47, 0.36)}) as Material
		"ply_dark": return _look.call("shader_mat", "ply", {"wood": Color(0.45, 0.35, 0.31)}) as Material
		"graphite": return _look.call("shader_mat", "metal", {"base_color": Color(0.4, 0.46, 0.6), "metallic": 0.18, "roughness": 0.42, "brushed": 0.15, "grime": 0.35}) as Material
		"graphite_dark": return _look.call("shader_mat", "metal", {"base_color": Color(0.27, 0.31, 0.43), "metallic": 0.22, "roughness": 0.38, "brushed": 0.25, "grime": 0.3}) as Material
		"corrugated": return _look.call("shader_mat", "metal", {"base_color": Color(0.2, 0.215, 0.23), "metallic": 0.3, "roughness": 0.5, "corrugation": 0.85, "chips": 0.18, "grime": 0.6}) as Material
		"wax": return _look.call("shader_mat", "metal", {"base_color": Color(0.05, 0.05, 0.065), "metallic": 0.5, "roughness": 0.16, "grime": 0.6}) as Material
		"granite": return _look.call("shader_mat", "slab", {"base_color": Color(0.46, 0.47, 0.55), "tile_size": 0.9, "wet": 0.5, "wear": 0.3}) as Material
	return null


## Posters are LCD screens, tags and the deck are painted surfaces. Id = "ad:file", "tag:file" or "deck".
func _art(id: String) -> Material:
	var file := "res://assets/tex/deck.png" if id == "deck" else "res://assets/tex/ads/%s.png" % id.get_slice(":", 1)
	if not ResourceLoader.exists(file):
		return _fallback("concrete_dark")
	var tex: Texture2D = load(file)
	if id.begins_with("ad:") and _look != null:
		return _look.call("poster", tex, 0.85) as Material
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.emission_enabled = true
	m.emission_texture = tex
	m.emission_energy_multiplier = 0.3 if id.begins_with("tag:") else 0.5
	m.roughness = 0.6
	if id.begins_with("tag:"):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	return m


## Textures drawn by tools/parks_tex.py: grime, murals and floor wear (alpha blended), and the arena floor.
func _painted(name: String) -> Material:
	var file := "res://assets/tex/parks/%s.png" % name
	if not ResourceLoader.exists(file):
		return _fallback("concrete_dark")
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(file) as Texture2D
	if name == "voss":
		var mr: Texture2D = load("res://assets/tex/parks/voss_mr.png")
		m.metallic = 1.0
		m.metallic_texture = mr
		m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		m.roughness_texture = mr
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		return m
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.roughness = 0.04 if name == "puddle" else 0.8
	m.render_priority = -2 if name in ["patch", "stain", "silt"] else -1
	if name.begins_with("mural"):
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.07
	return m


## Additive radial glow for the patch of light under a work lamp.
func _pool() -> Material:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.82, 0.55, 0.3))
	g.set_color(1, Color(1.0, 0.75, 0.45, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	m.albedo_texture = tex
	return m


func _accent(id: String) -> Material:
	if id == "neon_v" or id == "paint_v":
		var sm := ShaderMaterial.new()
		sm.shader = load("res://world/parks/merge_%s.gdshader" % id.get_slice("_", 0))
		return sm
	if id == "tint_v":
		var w := StandardMaterial3D.new()
		w.vertex_color_use_as_albedo = true
		w.vertex_color_is_srgb = true
		w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		w.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		w.roughness = 0.6
		w.render_priority = -3
		return w
	return null


func _fallback(id: String) -> StandardMaterial3D:
	var cols: Dictionary = {
		"asphalt_wet": Color(0.05, 0.055, 0.07), "concrete": Color(0.32, 0.33, 0.36), "concrete_dark": Color(0.16, 0.17, 0.2),
		"metal_dark": Color(0.08, 0.09, 0.11), "chrome": Color(0.7, 0.74, 0.8), "plaza_tile": Color(0.22, 0.24, 0.3),
		"brick": Color(0.3, 0.14, 0.11), "container_blue": Color(0.05, 0.2, 0.38), "container_rust": Color(0.35, 0.14, 0.07),
		"glass": Color(0.1, 0.18, 0.25), "gold": Color(0.85, 0.62, 0.2), "rail_metal": Color(0.75, 0.78, 0.84),
		"ramp_ply": Color(0.34, 0.25, 0.17), "ramp_steel": Color(0.2, 0.23, 0.28), "water": Color(0.02, 0.09, 0.11),
		"hazard": Color(0.9, 0.65, 0.05), "curb": Color(0.45, 0.46, 0.48), "plant": Color(0.04, 0.22, 0.1),
	}
	var neon: Dictionary = {
		"neon_blue": Color("19b5ff"), "neon_magenta": Color("ff2e88"), "neon_amber": Color("ffb020"),
		"neon_teal": Color("1fe0c8"), "neon_red": Color("e0183c"), "neon_white": Color(0.9, 0.95, 1.0),
	}
	var m := StandardMaterial3D.new()
	if neon.has(id):
		m.albedo_color = neon[id]
		m.emission_enabled = true
		m.emission = neon[id]
		m.emission_energy_multiplier = 2.4
		return m
	m.albedo_color = cols.get(id, Color(0.3, 0.3, 0.33))
	m.roughness = 0.75
	if id in ["chrome", "rail_metal", "gold"]:
		m.metallic = 0.9
		m.roughness = 0.25
	elif id in ["metal_dark", "ramp_steel", "glass", "water"]:
		m.metallic = 0.6
		m.roughness = 0.2 if id in ["glass", "water"] else 0.45
	return m


func _b(id: String) -> Dictionary:
	if not _batch.has(id):
		_batch[id] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array()}
	return _batch[id]


## Triangle with explicit normals; winding is derived from them, so it is always right.
func tri(mat: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, collide: bool = true, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	var face := (c - a).cross(b - a)
	if face.length_squared() < 1e-10:
		return
	if face.dot(na + nb + nc) < 0.0:
		var p := b
		b = c
		c = p
		var n := nb
		nb = nc
		nc = n
		var u := ub
		ub = uc
		uc = u
	if mat != "":
		var d: Dictionary = _b(mat)
		# Packed arrays are values: write back through the dictionary.
		d.v.append_array(PackedVector3Array([a, b, c]))
		d.n.append_array(PackedVector3Array([na, nb, nc]))
		d.uv.append_array(PackedVector2Array([ua, ub, uc]))
	if collide:
		_col.append_array(PackedVector3Array([a, b, c]))


func quad(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, collide: bool = true) -> void:
	tri(mat, a, b, c, n, n, n, collide)
	tri(mat, a, c, d, n, n, n, collide)


static func fwd(yaw: float) -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)


static func side(yaw: float) -> Vector3:
	return Basis(Vector3.UP, yaw) * Vector3(1, 0, 0)


# ---------------------------------------------------------------- core sweep

## path[i] is a floor point, outs[i] the horizontal direction of increasing run. profile = (run, rise).
func sweep(path: PackedVector3Array, outs: PackedVector3Array, profile: PackedVector2Array, mat: String, collide: bool = true, closed: bool = false) -> void:
	var segn: PackedVector2Array = []
	for i in profile.size() - 1:
		var d := profile[i + 1] - profile[i]
		segn.append(Vector2(-d.y, d.x).normalized())
	var count := path.size() if closed else path.size() - 1
	for s in segn.size():
		var n0 := segn[s]
		var n1 := segn[s]
		if s > 0 and absf(segn[s - 1].angle_to(segn[s])) < HARD_ANGLE:
			n0 = (segn[s - 1] + segn[s]).normalized()
		if s < segn.size() - 1 and absf(segn[s].angle_to(segn[s + 1])) < HARD_ANGLE:
			n1 = (segn[s] + segn[s + 1]).normalized()
		var p := profile[s]
		var q := profile[s + 1]
		for i in count:
			var j := (i + 1) % path.size()
			var a := path[i] + outs[i] * p.x + Vector3.UP * p.y
			var b := path[j] + outs[j] * p.x + Vector3.UP * p.y
			var c := path[j] + outs[j] * q.x + Vector3.UP * q.y
			var d := path[i] + outs[i] * q.x + Vector3.UP * q.y
			var na := outs[i] * n0.x + Vector3.UP * n0.y
			var nb := outs[j] * n0.x + Vector3.UP * n0.y
			var nc := outs[j] * n1.x + Vector3.UP * n1.y
			var nd := outs[i] * n1.x + Vector3.UP * n1.y
			tri(mat, a, b, c, na, nb, nc, collide)
			tri(mat, a, c, d, na, nc, nd, collide)


## Straight ramp of any profile with side skirts and end caps down to origin.y.
func ramp(origin: Vector3, yaw: float, width: float, profile: PackedVector2Array, mat: String, skirt: String = "concrete_dark", trim: String = "", collide: bool = true) -> void:
	var f := fwd(yaw)
	var r := side(yaw)
	var hw := width * 0.5
	sweep(PackedVector3Array([origin - r * hw, origin + r * hw]), PackedVector3Array([f, f]), profile, mat, collide)
	for sgn: float in [-1.0, 1.0]:
		var base := origin + r * hw * sgn
		for i in profile.size() - 1:
			var p := profile[i]
			var q := profile[i + 1]
			quad(skirt, base + f * p.x + Vector3.UP * p.y, base + f * q.x + Vector3.UP * q.y, base + f * q.x, base + f * p.x, r * sgn, collide)
			if trim != "":
				var o := r * sgn * 0.012
				var lo := Vector3.DOWN * 0.028
				quad(trim, base + o + f * p.x + Vector3.UP * p.y, base + o + f * q.x + Vector3.UP * q.y, base + o + f * q.x + Vector3.UP * maxf(0.0, q.y + lo.y), base + o + f * p.x + Vector3.UP * maxf(0.0, p.y + lo.y), r * sgn, false)
	for e: int in [0, profile.size() - 1]:
		var pt := profile[e]
		if pt.y > 0.001:
			var c := origin + f * pt.x
			quad(skirt, c - r * hw + Vector3.UP * pt.y, c + r * hw + Vector3.UP * pt.y, c + r * hw, c - r * hw, f if e > 0 else -f, collide)


# ---------------------------------------------------------------- profiles

## Circular transition from flat to `height`; past 90 degrees it goes vertical.
static func arc_profile(radius: float, height: float, segs: int = 24) -> PackedVector2Array:
	var h := minf(height, radius)
	var th := acos(clampf(1.0 - h / radius, -1.0, 1.0))
	var p: PackedVector2Array = []
	for i in segs + 1:
		var a := th * float(i) / float(segs)
		p.append(Vector2(radius * sin(a), radius * (1.0 - cos(a))))
	if height > radius + 0.001:
		p.append(Vector2(radius, height))
	return p


## Smooth S-shaped bank: flat at both ends, max slope about 1.4 * height / length.
static func s_profile(length: float, height: float, y0: float = 0.0, segs: int = 24) -> PackedVector2Array:
	var p: PackedVector2Array = []
	for i in segs + 1:
		var t := float(i) / float(segs)
		var e := lerpf(t, t * t * (3.0 - 2.0 * t), 0.85)
		p.append(Vector2(length * t, y0 + height * e))
	return p


## Straight bank with filleted foot (and lip when `ease_top`).
static func bank_profile(length: float, height: float, ease_top: bool = false) -> PackedVector2Array:
	var p: PackedVector2Array = []
	var f := 0.22
	var k := height / (1.0 - (f if ease_top else f * 0.5))
	var n := 24
	var y := 0.0
	for i in n + 1:
		var t := float(i) / float(n)
		p.append(Vector2(length * t, y))
		var tm := t + 0.5 / float(n)
		var slope := clampf(tm / f, 0.0, 1.0)
		if ease_top:
			slope = minf(slope, clampf((1.0 - tm) / f, 0.0, 1.0))
		y += slope * k / float(n)
	p[n] = Vector2(length, height)
	return p


## Profile from a heading that changes along arc length: keys = [[metres, degrees_at_end], ...].
static func angle_profile(y0: float, keys: Array, step: float = 0.5, start_deg: float = 0.0) -> PackedVector2Array:
	var p := PackedVector2Array([Vector2(0.0, y0)])
	var ang := deg_to_rad(start_deg)
	var pos := Vector2(0.0, y0)
	for k: Array in keys:
		var length: float = k[0]
		var to := deg_to_rad(float(k[1]))
		var n := maxi(1, ceili(length / step))
		for i in n:
			var a := lerpf(ang, to, (float(i) + 0.5) / float(n))
			pos += Vector2(cos(a), sin(a)) * length / float(n)
			p.append(pos)
		ang = to
	return p


# ---------------------------------------------------------------- ramps

## Returns the run (foot to lip). The coping is registered as a rail.
func quarter_pipe(origin: Vector3, yaw: float, width: float, radius: float, height: float, deck_depth: float, mat: String = "ramp_ply", neon: String = "neon_blue") -> float:
	var p := arc_profile(radius, height)
	var lip := p[p.size() - 1]
	if deck_depth > 0.0:
		p.append(Vector2(lip.x + deck_depth, height))
	ramp(origin, yaw, width, p, mat, "concrete_dark", neon)
	if mat == "ramp_ply":
		Dress.skin(self, origin, yaw, width, p)
	var f := fwd(yaw)
	var r := side(yaw) * (width * 0.5)
	var c := origin + f * lip.x + Vector3.UP * height
	coping(PackedVector3Array([c - r, c + r]), PackedVector3Array([f, f]), false, "ledge", neon)
	_foot_line(origin, f, r, neon)
	joins.append({"foot": origin, "dir": f})
	transitions.append({"foot": origin, "dir": f, "run": lip.x})
	return lip.x


## lip[i] = lip points at deck height, outs[i] = from transition outward to deck.
func coping(lip: PackedVector3Array, outs: PackedVector3Array, closed: bool = false, kind: String = "ledge", neon: String = "neon_blue") -> void:
	var vis: PackedVector3Array = []
	var pts: PackedVector3Array = []
	for i in lip.size():
		vis.append(lip[i] + outs[i] * 0.015 + Vector3.UP * (0.03 - TUBE_R))
		pts.append(lip[i] + Vector3.UP * 0.03)
	var under: PackedVector3Array = []
	for i in lip.size():
		under.append(lip[i] - outs[i] * 0.03 + Vector3.DOWN * 0.09)
	tube(under, 0.012, neon, closed, 4)
	_coping_blocks(lip, outs, closed)
	tube(vis, TUBE_R, "rail_metal", closed)
	register(pts, kind, closed)


func _coping_blocks(lip: PackedVector3Array, outs: PackedVector3Array, closed: bool) -> void:
	var n := lip.size()
	for i in (n if closed else n - 1):
		var j := (i + 1) % n
		if outs[i].length_squared() < 0.5:
			continue
		var len := lip[i].distance_to(lip[j])
		var parts := maxi(1, roundi(len / 1.2))
		for k in parts:
			var t0 := float(k) / parts + 0.012 / maxf(len, 0.1)
			var t1 := float(k + 1) / parts - 0.012 / maxf(len, 0.1)
			if t1 <= t0:
				continue
			var a := lip[i].lerp(lip[j], t0) + Vector3.UP * 0.006
			var b := lip[i].lerp(lip[j], t1) + Vector3.UP * 0.006
			var oa := outs[i].lerp(outs[j], t0)
			var ob := outs[i].lerp(outs[j], t1)
			quad("granite", a + oa * 0.05, b + ob * 0.05, b + ob * 0.34, a + oa * 0.34, Vector3.UP, false)
			quad("wax", a + oa * 0.05 + Vector3.UP * 0.001, b + ob * 0.05 + Vector3.UP * 0.001, b + ob * 0.09 + Vector3.UP * 0.001, a + oa * 0.09 + Vector3.UP * 0.001, Vector3.UP, false)


## Two facing quarters with a flat bottom; rides along `forward` both ways. origin = centre of the flat.
func half_pipe(origin: Vector3, yaw: float, width: float, radius: float, height: float, flat: float, deck: float, mat: String = "ramp_ply", neon: String = "neon_blue") -> void:
	var f := fwd(yaw)
	quarter_pipe(origin + f * flat * 0.5, yaw, width, radius, height, deck, mat, neon)
	quarter_pipe(origin - f * flat * 0.5, yaw + PI, width, radius, height, deck, mat, neon)


## Surface of revolution around a rounded rectangle. rim = outer size of the lip. Returns the rim outline.
func bowl(center: Vector3, rim_half: Vector2, corner: float, depth: float, radius: float, mat: String, floor_mat: String, neon: String = "neon_blue") -> Array:
	var p := arc_profile(radius, depth)
	var run := p[p.size() - 1].x
	var base := Vector3(center.x, center.y - depth, center.z)
	var inner := rounded_rect(rim_half - Vector2(run, run), maxf(0.0, corner - run), 12)
	var path: PackedVector3Array = []
	var outs: PackedVector3Array = []
	for e: Array in inner:
		var pos: Vector2 = e[0]
		var n: Vector2 = e[1]
		path.append(base + Vector3(pos.x, 0, pos.y))
		outs.append(Vector3(n.x, 0, n.y))
	sweep(path, outs, p, mat, true, true)
	for i in path.size():
		tri(floor_mat, base, path[i], path[(i + 1) % path.size()], Vector3.UP, Vector3.UP, Vector3.UP)
	var rim: PackedVector3Array = []
	var rim2: Array = []
	for i in path.size():
		var q := path[i] + outs[i] * run + Vector3.UP * depth
		rim.append(q)
		rim2.append(Vector2(q.x, q.z))
	coping(rim, outs, true, "ledge", neon)
	var glow: PackedVector3Array = []
	for i in path.size():
		glow.append(path[i] + Vector3.UP * 0.012)
	ribbon(glow, 0.14, neon, true)
	transitions.append({"foot": base + Vector3(0, 0, -(rim_half.y - run)), "dir": Vector3(0, 0, -1), "run": run})
	return rim2


## [[pos: Vector2, outward normal: Vector2], ...] counter-ordered around the origin.
static func rounded_rect(half: Vector2, corner: float, segs: int = 10) -> Array:
	var out: Array = []
	var centres: Array = [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	for k in 4:
		var s: Vector2 = centres[k]
		var c := Vector2(s.x * (half.x - corner), s.y * (half.y - corner))
		for i in segs + 1:
			var a := (float(k) + float(i) / float(segs)) * PI * 0.5
			var n := Vector2(cos(a), sin(a))
			var q := c + n * corner
			if out.is_empty() or (out[out.size() - 1][0] as Vector2).distance_squared_to(q) > 1e-6:
				out.append([q, n])
	if out.size() > 1 and (out[0][0] as Vector2).distance_squared_to(out[out.size() - 1][0]) < 1e-6:
		out.pop_back()
	return out


func _foot_line(origin: Vector3, f: Vector3, half: Vector3, neon: String) -> void:
	var o := origin - f * 0.04 + Vector3.UP * 0.006
	ribbon(PackedVector3Array([o - half, o + half]), 0.022, neon)


func bank(origin: Vector3, yaw: float, width: float, length: float, height: float, mat: String = "concrete", trim: String = "") -> void:
	ramp(origin, yaw, width, bank_profile(length, height, true), mat, "concrete_dark", trim)
	joins.append({"foot": origin, "dir": fwd(yaw)})
	_foot_line(origin, fwd(yaw), side(yaw) * width * 0.5, trim if trim != "" else "neon_white")


func wedge(origin: Vector3, yaw: float, width: float, length: float, height: float, mat: String = "ramp_ply", trim: String = "") -> void:
	ramp(origin, yaw, width, bank_profile(length, height), mat, "concrete_dark", trim)
	joins.append({"foot": origin, "dir": fwd(yaw)})


## Curved launch ramp: flat at the foot, `angle` degrees at the lip. Returns the run.
func kicker(origin: Vector3, yaw: float, width: float, height: float, angle: float = 30.0, mat: String = "ramp_steel", neon: String = "neon_blue") -> float:
	var th := deg_to_rad(angle)
	var rad := height / (1.0 - cos(th))
	var p := arc_profile(rad, height, 24)
	ramp(origin, yaw, width, p, mat, "metal_dark", neon)
	var f := fwd(yaw)
	var lip := origin + f * p[p.size() - 1].x + Vector3.UP * height
	var r := side(yaw) * (width * 0.5)
	tube(PackedVector3Array([lip - r, lip + r]), 0.016, neon)
	_foot_line(origin, f, r, neon)
	joins.append({"foot": origin, "dir": f})
	return p[p.size() - 1].x


## Two quarters back to back with a shared coping; origin = centre.
func spine(origin: Vector3, yaw: float, width: float, radius: float, height: float, mat: String = "ramp_ply", neon: String = "neon_blue") -> void:
	var p := arc_profile(radius, height)
	var run := p[p.size() - 1].x
	var f := fwd(yaw)
	for k in 2:
		var d := f if k == 0 else -f
		var foot := origin - d * (run + 0.06)
		var q := p.duplicate()
		q.append(Vector2(run + 0.06, height))
		ramp(foot, yaw + PI * k, width, q, mat, "concrete_dark", neon)
		joins.append({"foot": foot, "dir": d})
		transitions.append({"foot": foot, "dir": d, "run": run})
	var r := side(yaw) * (width * 0.5)
	coping(PackedVector3Array([origin + Vector3.UP * height - r, origin + Vector3.UP * height + r]), PackedVector3Array([Vector3.ZERO, Vector3.ZERO]))


## Flat-topped pyramid / manual table with rounded corners, banks all round.
func pyramid(origin: Vector3, top_half: Vector2, length: float, height: float, mat: String = "concrete", neon: String = "neon_blue") -> void:
	var out := rounded_rect(top_half, 0.5, 10)
	var path: PackedVector3Array = []
	var outs: PackedVector3Array = []
	var top: PackedVector3Array = []
	for e: Array in out:
		var pos: Vector2 = e[0]
		var n: Vector2 = e[1]
		path.append(origin + Vector3(pos.x, 0, pos.y))
		outs.append(Vector3(n.x, 0, n.y))
		top.append(origin + Vector3(pos.x, height, pos.y))
	var prof: PackedVector2Array = []
	var bp := bank_profile(length, height, true)
	for i in range(bp.size() - 1, -1, -1):
		prof.append(Vector2(length - bp[i].x, bp[i].y))
	sweep(path, outs, prof, mat, true, true)
	for i in top.size():
		tri(mat, origin + Vector3.UP * height, top[i], top[(i + 1) % top.size()], Vector3.UP, Vector3.UP, Vector3.UP)
	var glow: PackedVector3Array = []
	for t: Vector3 in top:
		glow.append(t + Vector3.UP * 0.012)
	ribbon(glow, 0.03, neon, true)
	for d: Vector3 in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var ext := top_half.x if absf(d.x) > 0.5 else top_half.y
		joins.append({"foot": origin + d * (ext + length), "dir": -d})


## Bank up, table with a flat rail on it, bank down, ledge along one side. Rides along `forward`.
func funbox(origin: Vector3, yaw: float, width: float, table: float, height: float, bank_len: float = 3.2, mat: String = "ramp_ply", neon: String = "neon_blue") -> void:
	var f := fwd(yaw)
	var r := side(yaw)
	var p := bank_profile(bank_len, height, true)
	var full := p.duplicate()
	var total := bank_len * 2.0 + table
	for i in range(p.size() - 1, -1, -1):
		full.append(Vector2(total - p[i].x, p[i].y))
	var start := origin - f * (total * 0.5)
	ramp(start, yaw, width, full, mat, "concrete_dark", neon)
	joins.append({"foot": start, "dir": f})
	joins.append({"foot": origin + f * (total * 0.5), "dir": -f})
	var rp := origin + r * (width * 0.22)
	round_rail(PackedVector3Array([
		rp - f * (table * 0.5 + bank_len * 0.8) + Vector3.UP * 0.55,
		rp - f * (table * 0.5) + Vector3.UP * (height + 0.45),
		rp + f * (table * 0.5) + Vector3.UP * (height + 0.45),
		rp + f * (table * 0.5 + bank_len * 0.8) + Vector3.UP * 0.55]), origin.y, neon)
	var lp := origin - r * (width * 0.5 + 0.35)
	ledge(PackedVector3Array([lp - f * (table * 0.5 + 0.8), lp + f * (table * 0.5 + 0.8)]), height + 0.12, 0.7, "concrete_dark", neon)


## origin = centre of the top edge at TOP height; stairs descend along `forward`.
## The collider is a smooth ramp over the step noses.
func stair_set(origin: Vector3, yaw: float, steps: int, width: float, bottom_y: float, rail_offsets: Array = [], hubbas: bool = true, neon: String = "neon_blue", run: float = 0.34) -> float:
	var f := fwd(yaw)
	var r := side(yaw)
	var rise := (origin.y - bottom_y) / float(steps)
	var total := run * float(steps)
	var hw := width * 0.5
	var base := Vector3(origin.x, bottom_y, origin.z)
	var top := origin.y - bottom_y
	for i in steps:
		var h := top - rise * float(i + 1)
		var a := base + f * (run * float(i))
		var b := base + f * (run * float(i + 1))
		var up := Vector3.UP * h
		quad("concrete", a - r * hw + up, a + r * hw + up, b + r * hw + up, b - r * hw + up, Vector3.UP, false)
		quad("concrete_dark", a - r * hw + up + Vector3.UP * rise, a + r * hw + up + Vector3.UP * rise, a + r * hw + up, a - r * hw + up, f, false)
		var nose := a + Vector3.UP * (h + rise + 0.008)
		quad("chrome", nose - r * hw, nose + r * hw, nose + r * hw - f * 0.05, nose - r * hw - f * 0.05, Vector3.UP, false)
		for gr: float in [0.085, 0.115]:
			var gp := nose - f * gr + Vector3.DOWN * 0.004
			quad("wax", gp - r * hw * 0.98, gp + r * hw * 0.98, gp + r * hw * 0.98 - f * 0.014, gp - r * hw * 0.98 - f * 0.014, Vector3.UP, false)
		var wear := nose - f * 0.19 + r * hw * 0.7 * sin(i * 2.4 + origin.x) + Vector3.DOWN * 0.005
		quad("scar", wear - r * 0.22, wear + r * 0.22, wear + r * 0.22 - f * 0.035, wear - r * 0.22 - f * 0.035, Vector3.UP, false)
		var g := nose + f * 0.008 + Vector3.DOWN * 0.035
		quad(neon, g - r * hw, g + r * hw, g + r * hw + Vector3.DOWN * 0.025, g - r * hw + Vector3.DOWN * 0.025, f, false)
	var prof := PackedVector2Array([Vector2(0, top), Vector2(total - 0.4, top * 0.4 / total), Vector2(total - 0.1, top * 0.13 / total), Vector2(total + 0.2, 0.0)])
	sweep(PackedVector3Array([base - r * hw, base + r * hw]), PackedVector3Array([f, f]), prof, "", true)
	for sgn: float in [-1.0, 1.0]:
		var e := base + r * hw * sgn
		tri("concrete_dark", e + Vector3.UP * top, e + f * total, e, r * sgn, r * sgn, r * sgn)
	joins.append({"foot": base + f * (total + 0.2), "dir": -f})
	for off: float in rail_offsets:
		var p := origin + r * off
		var lo := Vector3(p.x, bottom_y, p.z) + f * total
		var pts := PackedVector3Array([p - f * 1.2 + Vector3.UP * 0.6, p + Vector3.UP * 0.62, lo + Vector3.UP * 0.62, lo + f * 1.4 + Vector3.UP * 0.6])
		round_rail(pts, bottom_y, neon, [origin.y, origin.y, bottom_y, bottom_y])
	if hubbas:
		for sgn: float in [-1.0, 1.0]:
			var p := origin + r * (hw + 0.4) * sgn
			var lo := Vector3(p.x, bottom_y, p.z) + f * total
			hubba(PackedVector3Array([p - f * 1.4, p, lo, lo + f * 0.8]), 0.45, 0.8, neon)
	return total


## Sloped stair-side ledge: top follows pts + height, sides reach down to the lowest point.
func hubba(pts: PackedVector3Array, height: float, width: float, neon: String) -> void:
	var low := pts[0].y
	for p: Vector3 in pts:
		low = minf(low, p.y)
	wall_path(pts, width, height, low, "concrete_dark", neon, true)


# ---------------------------------------------------------------- ledges, rails

## Solid wall along a polyline: top = point + height, bottom = base_y. Both top edges are grindable.
func wall_path(pts: PackedVector3Array, width: float, height: float, base_y: float, mat: String, neon: String, grind: bool = true, closed: bool = false) -> void:
	var n := pts.size()
	var offs: PackedVector3Array = []
	for i in n:
		var a := pts[(i - 1 + n) % n] if (closed or i > 0) else pts[i]
		var b := pts[(i + 1) % n] if (closed or i < n - 1) else pts[i]
		var t := b - a
		t.y = 0.0
		offs.append(t.normalized().cross(Vector3.UP) * width * 0.5)
	var count := n if closed else n - 1
	for i in count:
		var j := (i + 1) % n
		var a := pts[i] + Vector3.UP * height
		var b := pts[j] + Vector3.UP * height
		var up := (b - a).cross(offs[i]).normalized()
		if up.y < 0.0:
			up = -up
		# collider: the plain block
		tri("", a - offs[i], a + offs[i], b + offs[j], up, up, up)
		tri("", a - offs[i], b + offs[j], b - offs[j], up, up, up)
		var ch := 0.045
		var ia := offs[i].normalized() * ch
		var ib := offs[j].normalized() * ch
		var down := Vector3.DOWN * ch
		quad(mat, a - offs[i] + ia, a + offs[i] - ia, b + offs[j] - ib, b - offs[j] + ib, up, false)
		for sgn: float in [-1.0, 1.0]:
			var p := a + offs[i] * sgn
			var q := b + offs[j] * sgn
			var p0 := Vector3(p.x, base_y, p.z)
			var q0 := Vector3(q.x, base_y, q.z)
			var sn := offs[i].normalized() * sgn
			quad("", p, q, q0, p0, sn)
			quad(mat, p + down, q + down, q0, p0, sn, false)
			# waxed chamfer with a thin steel lip
			quad("wax", p - ia * sgn, q - ib * sgn, q + down, p + down, (sn + up).normalized(), false)
			var o := sn * 0.006
			quad("chrome", p + o + down, q + o + down, q + o + down * 1.45, p + o + down * 1.45, sn, false)
			if neon != "":
				var d := Vector3.DOWN * minf(0.2, (height + pts[i].y - base_y) * 0.55)
				quad(neon, p + o + d, q + o + d, q + o + d + Vector3.DOWN * 0.022, p + o + d + Vector3.DOWN * 0.022, sn, false)
		_wear(a, b, offs[i], up, base_y, i)
	if not closed:
		for e: int in [0, n - 1]:
			var p := pts[e] + Vector3.UP * height
			var p0 := Vector3(p.x, base_y, p.z)
			var t := (pts[e] - pts[1 if e == 0 else n - 2])
			t.y = 0.0
			quad(mat, p - offs[e], p + offs[e], p0 + offs[e], p0 - offs[e], t.normalized())
	if grind:
		for sgn: float in [-1.0, 1.0]:
			var edge: PackedVector3Array = []
			for i in n:
				edge.append(pts[i] + offs[i] * sgn + Vector3.UP * (height + 0.012))
			register(edge, "ledge", closed)


func ledge(pts: PackedVector3Array, height: float = 0.5, width: float = 0.8, mat: String = "concrete_dark", neon: String = "neon_blue") -> void:
	wall_path(pts, width, height, pts[0].y, mat, neon)


## Coping-block joints, bolted steel end plates, skate-stop scars and stickers on one ledge segment.
func _wear(a: Vector3, b: Vector3, off: Vector3, up: Vector3, base_y: float, seed_: int) -> void:
	var len := a.distance_to(b)
	if len < 0.05:
		return
	var t := (b - a) / len
	var o := off.normalized()
	var w := off.length()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(a.x * 31.0 + a.z * 57.0) + seed_
	var lift := up * 0.0025
	var x := 0.6
	while x < len - 0.3:
		var p := a + t * x + lift
		quad("wax", p - off * 0.9 - t * 0.008, p + off * 0.9 - t * 0.008, p + off * 0.9 + t * 0.008, p - off * 0.9 + t * 0.008, up, false)
		x += 1.2
	for i in int(len * 3.0):
		var p := a + t * rng.randf_range(0.05, len - 0.05) + o * rng.randf_range(-0.6, 0.6) * w + lift * 1.4
		var d := (o * rng.randf_range(0.4, 1.0) + t * rng.randf_range(-0.5, 0.5)).normalized() * rng.randf_range(0.04, 0.14)
		var sw := t * 0.006
		quad("scar" if i % 3 == 0 else "wax", p - d - sw, p + d - sw, p + d + sw, p - d + sw, up, false)
	var h := a.y - base_y
	if h < 0.2:
		return
	for sgn: float in [-1.0, 1.0]:
		var sn := o * sgn
		x = rng.randf_range(0.3, 1.4)
		var k := 0
		while x < len - 0.25:
			var c := a + t * x + off * sgn + sn * 0.009 + Vector3.DOWN * h * 0.5
			var hh := Vector3.UP * minf(h * 0.3, 0.14)
			if k % 2 == 0:
				var hw := t * 0.11
				quad("ramp_steel", c - hw - hh, c + hw - hh, c + hw + hh, c - hw + hh, sn, false)
				for bx: float in [-0.075, 0.075]:
					for by: float in [-0.65, 0.65]:
						var q := c + t * bx + hh * by + sn * 0.004
						quad("chrome", q - t * 0.014 + Vector3.DOWN * 0.014, q + t * 0.014 + Vector3.DOWN * 0.014, q + t * 0.014 + Vector3.UP * 0.014, q - t * 0.014 + Vector3.UP * 0.014, sn, false)
			else:
				var tones: Array = ["paint_white", "paint_blue", "paint_magenta", "paint_amber"]
				var sw := t * rng.randf_range(0.05, 0.11)
				var sh := Vector3.UP * rng.randf_range(0.03, 0.07)
				var lean := t * rng.randf_range(-0.02, 0.02)
				quad(tones[rng.randi() % 4], c - sw - sh, c + sw - sh, c + sw + sh + lean, c - sw + sh + lean, sn, false)
			x += rng.randf_range(1.1, 2.4)
			k += 1


## Arc ledge around `center` from angle a0 to a1 (radians, 0 = +X, PI/2 = +Z).
func arc_ledge(center: Vector3, radius: float, a0: float, a1: float, height: float = 0.5, width: float = 0.8, neon: String = "neon_blue") -> void:
	ledge(arc_points(center, radius, a0, a1, maxi(8, int(absf(a1 - a0) * radius / 0.8))), height, width, "concrete_dark", neon)


static func arc_points(center: Vector3, radius: float, a0: float, a1: float, n: int) -> PackedVector3Array:
	var p: PackedVector3Array = []
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / float(n))
		p.append(center + Vector3(cos(a) * radius, 0, sin(a) * radius))
	return p


## Grindable tube on posts. `floors` optionally gives the floor height under each point.
func round_rail(pts: PackedVector3Array, floor_y: float, neon: String = "neon_blue", floors: Array = [], kind: String = "rail", post_gap: float = 2.8) -> void:
	var vis: PackedVector3Array = []
	var under: PackedVector3Array = []
	for p: Vector3 in pts:
		vis.append(p + Vector3.DOWN * TUBE_R)
		under.append(p + Vector3.DOWN * (TUBE_R * 2.0 + 0.012))
	tube(under, 0.011, neon, false, 4)
	tube(vis, TUBE_R, "rail_metal")
	register(pts, kind)
	for e: int in [0, pts.size() - 1]:
		var out := (pts[e] - pts[1 if e == 0 else pts.size() - 2]).normalized()
		tube(PackedVector3Array([vis[e], vis[e] + out * 0.1]), TUBE_R * 1.15, neon)
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	var posts := maxi(2, int(total / post_gap) + 1)
	for k in posts:
		var d := lerpf(0.25, total - 0.25, float(k) / float(posts - 1))
		for i in pts.size() - 1:
			var seg := pts[i].distance_to(pts[i + 1])
			if d <= seg or i == pts.size() - 2:
				var t := clampf(d / maxf(seg, 0.001), 0.0, 1.0)
				var q := vis[i].lerp(vis[i + 1], t)
				var fy := floor_y if floors.is_empty() else lerpf(float(floors[i]), float(floors[i + 1]), t)
				if q.y - fy > 0.08:
					tube(PackedVector3Array([Vector3(q.x, fy, q.z), q + Vector3.DOWN * 0.02]), 0.035, "metal_dark")
					box(Vector3(q.x, fy + 0.012, q.z), Vector3(0.18, 0.024, 0.18), 0.0, "chrome", false)
					for bx: float in [-0.065, 0.065]:
						for bz: float in [-0.065, 0.065]:
							box(Vector3(q.x + bx, fy + 0.03, q.z + bz), Vector3(0.022, 0.016, 0.022), 0.0, "wax", false)
					var along := Vector3(pts[i + 1].x - pts[i].x, 0, pts[i + 1].z - pts[i].z).normalized()
					var head := q + Vector3.DOWN * 0.06
					tube(PackedVector3Array([head + Vector3.DOWN * 0.13, head + along * 0.13 + Vector3.UP * 0.02]), 0.014, "ramp_steel", false, 4)
					tube(PackedVector3Array([head + Vector3.DOWN * 0.13, head - along * 0.13 + Vector3.UP * 0.02]), 0.014, "ramp_steel", false, 4)
					tube(PackedVector3Array([head + Vector3.DOWN * 0.1, head + Vector3.DOWN * 0.04]), 0.048, "chrome", false, 8)
				break
			d -= seg


func flat_rail(a: Vector3, b: Vector3, height: float, neon: String = "neon_blue") -> void:
	var up := Vector3.UP * height
	round_rail(PackedVector3Array([a + up, b + up]), a.y, neon)


func manual_pad(origin: Vector3, yaw: float, width: float, length: float, height: float = 0.28, neon: String = "neon_blue") -> void:
	var f := fwd(yaw)
	var p := bank_profile(0.9, height, true)
	var full := p.duplicate()
	for i in range(p.size() - 1, -1, -1):
		full.append(Vector2(length - p[i].x, p[i].y))
	var start := origin - f * (length * 0.5)
	ramp(start, yaw, width, full, "plaza_tile", "concrete_dark", neon)
	joins.append({"foot": start, "dir": f})
	var r := side(yaw) * (width * 0.5 - 0.05)
	for sgn: float in [-1.0, 1.0]:
		var a := origin + r * sgn - f * (length * 0.5 - 0.9) + Vector3.UP * (height + 0.02)
		var b := origin + r * sgn + f * (length * 0.5 - 0.9) + Vector3.UP * (height + 0.02)
		tube(PackedVector3Array([a + Vector3.DOWN * 0.02, b + Vector3.DOWN * 0.02]), 0.025, "chrome")
		register(PackedVector3Array([a, b]), "ledge")


func register(pts: PackedVector3Array, kind: String, closed: bool = false) -> Rail:
	rail_count += 1
	var rail := Rail.new(pts.duplicate(), kind, closed)
	if city != null and city.has_method("add_rail"):
		city.call("add_rail", rail)
	return rail


## Launch assist for the Skater: leaving `lip` heading `forward` arcs to `rail`, or to `target`
## rising `apex` above the higher of the two.
func launcher(lip: Vector3, forward: Vector3, half_width: float, target: Vector3, rail: Rail = null, apex: float = 0.6) -> void:
	var m := Marker3D.new()
	m.position = lip
	m.set_meta("forward", forward)
	m.set_meta("half", half_width)
	m.set_meta("target", target)
	m.set_meta("apex", apex)
	if rail != null:
		m.set_meta("rail", rail)
	m.add_to_group("launchers")
	root.add_child(m)


func tube(pts: PackedVector3Array, radius: float, mat: String, closed: bool = false, sides: int = 8) -> void:
	var n := pts.size()
	var rings: Array = []
	for i in n:
		var a := pts[(i - 1 + n) % n] if (closed or i > 0) else pts[i]
		var b := pts[(i + 1) % n] if (closed or i < n - 1) else pts[i]
		var t := (b - a).normalized()
		var x := t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT).normalized()
		var y := x.cross(t)
		var ring: PackedVector3Array = []
		for k in sides:
			var an := TAU * float(k) / float(sides)
			ring.append(x * cos(an) + y * sin(an))
		rings.append(ring)
	for i in (n if closed else n - 1):
		var j := (i + 1) % n
		var r0: PackedVector3Array = rings[i]
		var r1: PackedVector3Array = rings[j]
		for k in sides:
			var l := (k + 1) % sides
			var a := pts[i] + r0[k] * radius
			var b := pts[j] + r1[k] * radius
			var c := pts[j] + r1[l] * radius
			var d := pts[i] + r0[l] * radius
			tri(mat, a, b, c, r0[k], r1[k], r1[l], false)
			tri(mat, a, c, d, r0[k], r1[l], r0[l], false)


## A round-topped post you can natas spin on: a 5 cm "post" rail at the top centre.
func post(top: Vector3) -> void:
	register(PackedVector3Array([top + Vector3(0, 0, -0.025), top + Vector3(0, 0, 0.025)]), "post")


## Flat glowing strip along points.
func ribbon(pts: PackedVector3Array, width: float, mat: String, closed: bool = false) -> void:
	var n := pts.size()
	for i in (n if closed else n - 1):
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var o := (b - a).cross(Vector3.UP).normalized() * width * 0.5
		quad(mat, a - o, a + o, b + o, b - o, Vector3.UP, false)


# ---------------------------------------------------------------- solids and dressing

func box(center: Vector3, size: Vector3, yaw: float, mat: String, collide: bool = true) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	for axis in 3:
		for sgn: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sgn
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var c := n * h[axis]
			quad(mat, center + b * (c - u - v), center + b * (c + u - v), center + b * (c + u + v), center + b * (c - u + v), b * n, false)
	if collide:
		var shape := BoxShape3D.new()
		shape.size = size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = Transform3D(b, center)
		_body.add_child(cs)


func floor_rect(x0: float, z0: float, x1: float, z1: float, y: float, mat: String) -> void:
	var nx := maxi(1, ceili((x1 - x0) / 12.0))
	var nz := maxi(1, ceili((z1 - z0) / 12.0))
	for i in nx:
		for k in nz:
			var a := Vector3(lerpf(x0, x1, float(i) / nx), y, lerpf(z0, z1, float(k) / nz))
			var c := Vector3(lerpf(x0, x1, float(i + 1) / nx), y, lerpf(z0, z1, float(k + 1) / nz))
			quad(mat, a, Vector3(c.x, y, a.z), c, Vector3(a.x, y, c.z), Vector3.UP)


## Floor between a convex outline (Vector2 x,z around `rect`'s hole) and the rectangle.
func floor_around(outline: Array, rect: Rect2, y: float, mat: String) -> void:
	var mid := Vector2.ZERO
	for p: Vector2 in outline:
		mid += p
	mid /= float(outline.size())
	var lo := rect.position
	var hi := rect.end
	var corners: Array = [lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y)]
	var proj := func(p: Vector2) -> Vector2:
		var d := p - mid
		var t := INF
		if absf(d.x) > 1e-6:
			t = minf(t, ((hi.x if d.x > 0 else lo.x) - mid.x) / d.x)
		if absf(d.y) > 1e-6:
			t = minf(t, ((hi.y if d.y > 0 else lo.y) - mid.y) / d.y)
		return mid + d * t
	var v := func(p: Vector2) -> Vector3:
		return Vector3(p.x, y, p.y)
	for i in outline.size():
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % outline.size()]
		var qa: Vector2 = proj.call(a)
		var qb: Vector2 = proj.call(b)
		var poly: Array = [a, b, qb]
		for c: Vector2 in corners:
			var span := (qa - mid).angle_to(qb - mid)
			var ang := (qa - mid).angle_to(c - mid)
			if signf(ang) == signf(span) and absf(ang) < absf(span):
				poly.append(c)
		poly.append(qa)
		for k in range(1, poly.size() - 1):
			tri(mat, v.call(poly[0]), v.call(poly[k]), v.call(poly[k + 1]), Vector3.UP, Vector3.UP, Vector3.UP)


## Shipping container 6 long (local X), 2.6 high, 2.5 deep; top edges grindable, sides wallridable.
## `edges` lists which long sides get a grind rail (+1 local +Z, -1 local -Z): leave out buried ones.
func container(at: Vector3, yaw: float, mat: String = "container_rust", neon: String = "", edges: Array = [-1.0, 1.0]) -> void:
	var b := Basis(Vector3.UP, yaw)
	box(at + Vector3(0, 1.3, 0), Vector3(6.0, 2.6, 2.5), yaw, mat)
	for sz: float in [-1.0, 1.0]:
		for i in 11:
			box(at + b * Vector3(-2.6 + 0.52 * i, 1.3, sz * 1.262), Vector3(0.22, 2.3, 0.03), yaw, mat, false)
		for y: float in [0.06, 2.55]:
			box(at + b * Vector3(0, y, sz * 1.25), Vector3(6.04, 0.12, 0.09), yaw, "metal_dark", false)
			for i in 13:
				box(at + b * Vector3(-2.88 + 0.48 * i, y, sz * 1.3), Vector3(0.045, 0.045, 0.02), yaw, "chrome", false)
		if sz in edges:
			register(PackedVector3Array([at + b * Vector3(-3, 2.62, sz * 1.25), at + b * Vector3(3, 2.62, sz * 1.25)]), "ledge")
	for sx: float in [-1.0, 1.0]:
		for x: float in [-0.55, 0.0, 0.55]:
			box(at + b * Vector3(sx * 3.012, 1.3, x), Vector3(0.03, 2.3, 0.07), yaw, "chrome", false)
		if neon != "":
			box(at + b * Vector3(sx * 3.02, 1.3, -1.15), Vector3(0.03, 2.2, 0.07), yaw, neon, false)


func barrel(at: Vector3, mat: String = "container_rust", band: String = "hazard") -> void:
	cylinder(at, 0.36, 1.05, mat, true, 14)
	for y: float in [0.28, 0.74]:
		cylinder(at + Vector3(0, y, 0), 0.375, 0.07, band, false, 14)


func cylinder(base: Vector3, radius: float, height: float, mat: String, collide: bool = true, segs: int = 24) -> void:
	var path: PackedVector3Array = []
	var outs: PackedVector3Array = []
	for i in segs:
		var a := TAU * float(i) / float(segs)
		outs.append(Vector3(cos(a), 0, sin(a)))
		path.append(base)
	sweep(path, outs, PackedVector2Array([Vector2(radius, 0), Vector2(radius, height), Vector2(0, height)]), mat, collide, true)


func planter(at: Vector3, size: Vector2, neon: String = "neon_blue", grind: bool = true) -> void:
	var hx := size.x * 0.5
	var pts := PackedVector3Array([at + Vector3(-hx, 0, 0), at + Vector3(hx, 0, 0)])
	wall_path(pts, size.y, 0.5, at.y, "concrete", neon, grind)
	box(at + Vector3(0, 0.56, 0), Vector3(size.x - 0.5, 0.12, size.y - 0.5), 0.0, "metal_dark", false)
	var n := int(size.x / 0.7)
	for i in n:
		var p := at + Vector3(-hx + 0.6 + (size.x - 1.2) * float(i) / maxf(1.0, n - 1.0), 0.66, 0.0)
		var hh := 0.34 + 0.16 * absf(sin(i * 2.7 + at.x))
		box(p + Vector3(0, hh * 0.4, 0), Vector3(0.52, hh, minf(0.6, size.y - 0.55)), 0.4 * sin(i * 1.9), "plant", false)
		box(p + Vector3(0.1, hh * 0.9 + 0.03, 0.05), Vector3(0.07, 0.07, 0.07), 0.7, "neon_teal", false)


## Floodlight mast; a real light only when energy > 0.
func mast(at: Vector3, height: float, aim: Vector3, color: Color, energy: float = 0.0, neon: String = "neon_white") -> void:
	box(at + Vector3(0, height * 0.5, 0), Vector3(0.28, height, 0.28), 0.0, "metal_dark")
	var d := Vector3(aim.x - at.x, 0, aim.z - at.z).normalized()
	var yaw := atan2(-d.x, -d.z)
	var head := at + Vector3(0, height, 0) + d * 0.3
	box(head, Vector3(1.5, 0.55, 0.28), yaw, "metal_dark", false)
	for x: float in [-0.48, 0.0, 0.48]:
		box(head + side(yaw) * x + d * 0.16, Vector3(0.38, 0.34, 0.04), yaw, neon, false)
	if energy > 0.0:
		light(head + d * height * 1.1 + Vector3(0, -0.5, 0), color, energy, height * 3.0)


## Box truss between two points.
func truss(a: Vector3, b: Vector3, size: float = 0.45, mat: String = "metal_dark") -> void:
	var t := (b - a).normalized()
	var x := t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT).normalized() * size * 0.5
	var y := x.cross(t).normalized() * size * 0.5
	var c: Array = [x + y, -x + y, -x - y, x - y]
	for o: Vector3 in c:
		tube(PackedVector3Array([a + o, b + o]), 0.035, mat, false, 5)
	var n := maxi(1, int(a.distance_to(b) / size / 1.6))
	for i in n:
		var p := a.lerp(b, float(i) / n)
		var q := a.lerp(b, float(i + 1) / n)
		for k in 4:
			var from: Vector3 = c[k] if i % 2 == 0 else c[(k + 1) % 4]
			var to: Vector3 = c[(k + 1) % 4] if i % 2 == 0 else c[k]
			tube(PackedVector3Array([p + from, q + to]), 0.02, mat, false, 4)


## Textured quad: centre, facing normal, up vector, width, height.
func decal(mat: String, center: Vector3, normal: Vector3, up: Vector3, width: float, height: float) -> void:
	var r := up.cross(normal).normalized() * width * 0.5
	var u := up.normalized() * height * 0.5
	var a := center - r + u
	var b := center + r + u
	var c := center + r - u
	var d := center - r - u
	tri(mat, a, b, c, normal, normal, normal, false, Vector2(0, 0), Vector2(1, 0), Vector2(1, 1))
	tri(mat, a, c, d, normal, normal, normal, false, Vector2(0, 0), Vector2(1, 1), Vector2(0, 1))


func logo(center: Vector3, normal: Vector3, up: Vector3, size: float) -> void:
	decal("logo", center, normal, up, size, size)


func label(text: String, pos: Vector3, rot: Vector3, px: float, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	if ResourceLoader.exists("res://assets/fonts/BlackOpsOne-Regular.ttf"):
		l.font = load("res://assets/fonts/BlackOpsOne-Regular.ttf")
	l.font_size = 160
	l.pixel_size = px
	l.outline_size = 0
	l.modulate = color
	l.position = pos
	l.rotation = rot
	l.double_sided = false
	l.visibility_range_end = 45.0
	_chunk.add_child(l)


func light(pos: Vector3, color: Color, energy: float, range_m: float) -> void:
	light_count += 1
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy * 3.2
	l.omni_range = range_m * 1.25
	l.omni_attenuation = 0.8
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 90.0
	l.distance_fade_length = 25.0
	_chunk.add_child(l)


func tag(pos: Vector3, normal: Vector3, district: String) -> void:
	if city != null and "tag_spots" in city:
		var spots: Array = city.get("tag_spots")
		spots.append({"pos": pos, "normal": normal.normalized(), "district": district})


func mark(id: String, pos: Vector3) -> void:
	if city != null and "marks" in city:
		var m: Dictionary = city.get("marks")
		m[id] = pos


func add_node(n: Node3D) -> void:
	_chunk.add_child(n)


func solid_box_only(center: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = center
	_body.add_child(cs)


## Chrome coping on an existing edge (terrace lips, roll-in sides), registered as a ledge.
func edge_rail(pts: PackedVector3Array, kind: String = "ledge") -> void:
	var vis: PackedVector3Array = []
	var top: PackedVector3Array = []
	for p: Vector3 in pts:
		vis.append(p + Vector3.DOWN * 0.005)
		top.append(p + Vector3.UP * 0.03)
	tube(vis, 0.035, "chrome")
	register(top, kind)
