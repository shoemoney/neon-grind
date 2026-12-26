class_name SkateKit
extends RefCounted
## Procedural skate architecture. Geometry is batched per material per chunk; every curve comes from
## sweep(): a (run, rise) profile swept along a path with outward directions.
## Local frame of a ramp: you ride along `forward` (yaw 0 = -Z) and the ramp rises that way.
## Rail points are the top contact surface. Rails and posts have no collision, so nothing snags.

const Plain := preload("res://look/plain.gd")
const Mirror := preload("res://look/mirror.gd")
const DryLines := preload("res://look/dry_lines.gd")
const HARD_ANGLE := 0.6
const TUBE_R := 0.045
const SHADOW_CASTERS: Array = ["concrete", "concrete_dark", "brick", "ramp_ply", "graphite", # the dark cuts of both lie on them, a few millimetres up
		"metal_dark", "ramp_steel", "rail_metal", "container_blue", "container_rust", "granite", "yard_concrete", "yard_dark", "yard_rail", "cut_concrete", "scrap", "prop"]
## Small stuff, drawn only from inside or beside its own district: metres from the camera to the district's middle.
const FINE: Array = ["chrome", "wax", "tint_v", "pool"]
const FINE_RANGE := 100.0
## Flat colours merged into one material per district: alpha = self-light.
const NEONS: Dictionary = {"neon_blue": Color("19b5ff"), "neon_magenta": Color("ff2e88"), "neon_amber": Color("ffb020"),
		"neon_teal": Color("19ffd0"), "neon_red": Color("ff2430"), "neon_white": Color("e6f0ff"), "neon_gang": Color("ff2e88")}
const PAINTS: Dictionary = {"paint_white": Color(0.75, 0.78, 0.85, 0.25), "paint_blue": Color(0.05, 0.45, 0.85, 0.35),
		"paint_magenta": Color(0.8, 0.1, 0.42, 0.35), "paint_amber": Color(0.85, 0.55, 0.08, 0.3), "scar": Color(0.55, 0.57, 0.62, 0.05),
		"cloth": Color(0.14, 0.2, 0.36, 0.12), "banner": Color(0.3, 0.01, 0.05, 0.35), "brass": Color(0.55, 0.42, 0.2, 0.16),
		"leaf": Color(0.08, 0.55, 0.4, 0.8), "grass": Color(0.2, 0.75, 0.55, 0.7), "lamp": Color(1.0, 0.85, 0.6, 2.2), "lamp_cool": Color(0.81, 0.9, 1.0, 2.0),
		"plant": Color(0.04, 0.22, 0.1, 0.0), "foliage": Color(0.13, 0.42, 0.24, 0.1), "leaf_dark": Color(0.05, 0.17, 0.1, 0.03), "foliage_lit": Color(0.3, 0.58, 0.3, 0.14), "hazard_flat": Color(0.9, 0.65, 0.05, 0.1),
		"ember": Color(1.0, 0.1, 0.02, 1.1),
		# the Razorbacks' shed: painted a shade of its own light, so no corner of it is a hole
		"den_wall": Color(0.36, 0.29, 0.23, 0.2), "den_dado": Color(0.5, 0.18, 0.07, 0.2), "den_rib": Color(0.6, 0.38, 0.15, 0.2), "den_roof": Color(0.22, 0.19, 0.2, 0.2),
		"tarp_blue": Color(0.04, 0.17, 0.34, 0.14), "tarp_olive": Color(0.25, 0.24, 0.09, 0.12), "tarp_red": Color(0.36, 0.05, 0.03, 0.14), "sky_slit": Color(0.25, 0.5, 0.9, 0.9),
		"skirt_panel": Color(0.21, 0.25, 0.36, 0.42), "skirt_rib": Color(0.27, 0.34, 0.5, 0.45), "hq_rib": Color(0.34, 0.3, 0.36, 0.24), "hq_window": Color(1.0, 0.72, 0.4, 0.9), "hq_roof": Color(0.2, 0.19, 0.24, 0.3), "ply_a": Color(0.6, 0.45, 0.29, 0.03), "ply_b": Color(0.27, 0.18, 0.11, 0.01), "lumber": Color(0.4, 0.3, 0.2, 0.02), "lumber_new": Color(0.56, 0.43, 0.28, 0.03),
		"inside": Color(0.11, 0.075, 0.05, 0.05), "under": Color(0.34, 0.23, 0.14, 0.16), "inner": Color(0.3, 0.21, 0.13, 0.07), "inner_lit": Color(0.62, 0.4, 0.2, 0.42), "rubble": Color(0.33, 0.33, 0.35, 0.01), "rubber": Color(0.045, 0.045, 0.05, 0.0), "cone": Color(0.95, 0.27, 0.05, 0.25), "star_gold": Color(1.0, 0.72, 0.24, 0.7), "ivory": Color(0.66, 0.6, 0.5, 0.03), "ivory_dark": Color(0.4, 0.33, 0.25, 0.02)}
const WASHES: Dictionary = {"tint_dark": Color(0.0, 0.0, 0.02, 0.15), "tint_light": Color(0.75, 0.78, 0.9, 0.09),
		"tint_warm": Color(0.35, 0.22, 0.14, 0.14), "tint_paint": Color(0.82, 0.83, 0.86, 0.5), "tint_yellow": Color(0.78, 0.6, 0.14, 0.55)}
const WOOD_CHUNKS: Array = ["Mega", "Yard", "HQ", "Hideout", "LayersYard", "LayersHQ", "Den", "PortablePlaza", "PortableHeights", "PortableYard", "PatchedYard"]
## A material used for a handful of triangles in a district borrows a neighbour's: one draw call each.
const BORROW: Dictionary = {
	"Plaza": {"neon_magenta": "neon_blue", "neon_amber": "neon_white", "plaza_tile": "civic", "ply_dark": "ramp_ply", "container_blue": "graphite_dark", "container_rust": "graphite_dark"},
	"Cut": {"neon_blue": "neon_teal", "neon_magenta": "neon_teal", "container_blue": "graphite", "curb": "granite", "concrete": "cut_concrete"},
	"Yard": {"neon_magenta": "neon_amber", "graphite_dark": "graphite", "terrazzo": "yard_poured", "plaza_tile": "yard_poured", "poured": "yard_poured", "concrete": "yard_concrete", "concrete_dark": "yard_dark", "rail_metal": "yard_rail", "ad:ad_noodle": "ad:ad_energy", "ad:ad_chrome": "ad:ad_skate", "ad:ad_rodeo": "ad:ad_energy"},
	"Heights": {"neon_blue": "neon_amber", "neon_magenta": "neon_amber", "neon_teal": "neon_white", "asphalt": "concrete", "concrete_dark": "concrete", "granite": "terrazzo"},
	"HQ": {"ad:ad_chrome": "ad:ad_energy", "graphite_dark": "graphite", "container_blue": "graphite", "hazard": "hazard_flat", "asphalt": "concrete_dark", "paver": "brick_floor", "plaza_tile": "poured", "terrazzo": "poured"},
	"Street": {"granite": "concrete"}, "Roof": {"graphite": "ramp_steel", "graphite_dark": "ramp_steel"}}
## The bought props, converted by tools/parks_props.py. Licensed: the folder is empty in the public repo.
const PROPS := "res://assets/props_skate/"
const Tags := preload("res://world/tags.gd")
const Dress := preload("res://world/parks/dress.gd")
const BuildUp := preload("res://world/parks/build_up.gd")

var root: Node3D
var city: Node3D
var rail_count := 0
var light_count := 0
var joins: Array[Dictionary] = [] ## {foot, dir} where a ramp meets its floor
var transitions: Array[Dictionary] = [] ## {foot, dir, run} curved quarters, for tests
var uprights: Array[PackedVector3Array] = [] ## [foot, top, (radius, 0, 0)] of all that is thin and tall, solid or not: the lens steps aside for it
var thin_of: PackedStringArray = [] ## the chunk each was built in, so the test can name it
var thin: Array[PackedVector3Array] = [] ## the same for everything from knee height up: what test_parks holds clear of the lines
var ghost := false ## build collision, rails and joins but draw nothing: a bought prop stands there
var props: Resource ## geometry of the bought props by name, or null
var _kerbs: Array = [] ## [from, to] along the ground where rain water gathers: ramp feet, ledge and kerb bases
var _lanes: Array = [] ## [from, to] along the ground that is skated dry: under low rails (ramp run-ups come from joins)
var _dried := 0 ## joins already handed to DryLines
var _ride := 0.0 ## 1 while the light being drawn marks an edge you can ride (neon_line.gdshader)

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
	if ResourceLoader.exists(PROPS + "pieces.res") and OS.get_environment("NOPROPS") == "": # NOPROPS=1 shows the public build
		props = load(PROPS + "pieces.res")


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
	_mark_posts()
	var wood: bool = String(_chunk.name) in WOOD_CHUNKS
	var region := _region(String(_chunk.name))
	for id: String in _batch:
		var b: Dictionary = _batch[id]
		var mid: String = id
		if not wood and id == "ramp_ply":
			mid = "graphite"
		elif not wood and id == "ply_dark":
			mid = "graphite_dark"
		mid = (BORROW.get(region, {}) as Dictionary).get(mid, mid)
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
			_pending[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "c": PackedColorArray()}
		var p: Dictionary = _pending[key]
		p.v.append_array(b.v)
		p.n.append_array(b.n)
		p.uv.append_array(b.uv)
		if mid == "neon_v": # what did not say how thin it is stays as it is
			var from: int = (p.uv2 as PackedVector2Array).size()
			var uv2: PackedVector2Array = b.get("uv2", PackedVector2Array())
			uv2.resize((b.v as PackedVector3Array).size())
			p.uv2.resize(from)
			p.uv2.append_array(uv2)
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


## A thin dark post beside a line reads as nothing until you are in it. In the Plaza, where the lines run past them,
## each wears amber bands at board height and a lit edge above, on all four sides.
var _marked := 0

func _mark_posts() -> void:
	var from := _marked
	var to := uprights.size()
	_marked = to
	if _region(String(_chunk.name)) != "Plaza":
		return
	for i in range(from, to):
		var foot := uprights[i][0]
		var tall := uprights[i][1].y - foot.y
		var r := maxf(uprights[i][2].x, 0.035)
		if tall < 0.9 or foot.y > 2.5:
			continue
		var wide := r * 2.0 + 0.025
		var low := tall < 1.8
		for y: float in ([tall * 0.55] if low else [0.55, 0.95]):
			box(foot + Vector3(0, y, 0), Vector3(wide, 0.2, wide), 0.0, "paint_amber", false)
		for side_: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var from_y := tall * 0.72 if low else 1.25
			box(foot + Vector3(0, (from_y + minf(tall, 3.4)) * 0.5, 0) + side_ * (r + 0.008), Vector3(0.022, minf(tall, 3.4) - from_y, 0.022), 0.0, "neon_white", false)
	# what the marks themselves added needs no marking
	uprights.resize(to)
	_marked = to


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
	return "Roof" if chunk.contains("Roof") else "Street"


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
		if not (p.uv2 as PackedVector2Array).is_empty():
			arr[Mesh.ARRAY_TEX_UV2] = p.uv2
		if not (p.c as PackedColorArray).is_empty():
			arr[Mesh.ARRAY_COLOR] = p.c
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_material(0, material(id))
		var mi := MeshInstance3D.new()
		mi.name = key.replace("|", "_").replace(":", "_")
		mi.mesh = mesh
		if not id in SHADOW_CASTERS or (key.begins_with("Roof") and not id in ["ramp_steel", "metal_dark"]):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# bolts, screws, scuffs and stains are under a pixel from the next district over
		if (id in FINE or id.begins_with("px:")) and id != "px:voss" and key.get_slice("|", 0) in ["Plaza", "Yard", "Heights", "HQ"]:
			mi.visibility_range_end = FINE_RANGE
		root.add_child(mi)
	_pending = {}
	Mirror.kerb(_kerbs)
	_kerbs.clear()
	for i in range(_dried, joins.size()):
		var foot: Vector3 = joins[i].foot
		_lanes.append([foot - (joins[i].dir as Vector3) * 4.5, foot])
	_dried = joins.size()
	DryLines.add(_lanes)
	_lanes.clear()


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
	elif id == "prop":
		m = _surface("prop", {})
		for t: String in ["albedo", "normal", "orm"]:
			(m as ShaderMaterial).set_shader_parameter(t + "_tex", load(PROPS + t + ".res"))
	elif _accent(id) != null:
		m = _accent(id)
	elif _look != null and id != "plant":
		m = _skate_surface(id)
		if m == null:
			m = _look.call("mat", id) as Material
	if m == null:
		m = _fallback(id)
	if m is StandardMaterial3D:
		Plain.tidy(m as StandardMaterial3D, true)
	_mats[id] = m
	return m


## Lighter cuts of the Look shaders for anything you ride, so transitions read at night.
func _skate_surface(id: String) -> Material:
	match id:
		"concrete": return _surface("paving", {"base_color": Color(0.5, 0.5, 0.54), "alt_color": Color(0.36, 0.37, 0.42), "wet": 0.22, "panel": 4.0})
		"concrete_dark": return _surface("paving", {"base_color": Color(0.29, 0.29, 0.34), "alt_color": Color(0.2, 0.2, 0.25), "wet": 0.32, "panel": 4.0})
		"ramp_steel": return _look.call("shader_mat", "metal", {"base_color": Color(0.42, 0.47, 0.58), "metallic": 0.35, "roughness": 0.38, "brushed": 0.2, "grime": 0.3, "seams": 1.0}) as Material
		"ramp_ply": return _surface("birch", {"wood": Color(0.6, 0.5, 0.4)})
		"ply_dark": return _surface("birch", {"wood": Color(0.45, 0.36, 0.3)})
		"graphite": return _look.call("shader_mat", "metal", {"base_color": Color(0.4, 0.46, 0.6), "metallic": 0.18, "roughness": 0.42, "brushed": 0.15, "grime": 0.35}) as Material
		"graphite_dark": return _look.call("shader_mat", "metal", {"base_color": Color(0.27, 0.31, 0.43), "metallic": 0.22, "roughness": 0.38, "brushed": 0.25, "grime": 0.3}) as Material
		"corrugated": return _look.call("shader_mat", "metal", {"base_color": Color(0.2, 0.215, 0.23), "metallic": 0.3, "roughness": 0.5, "corrugation": 0.85, "chips": 0.18, "grime": 0.6}) as Material
		"wax": return _look.call("shader_mat", "metal", {"base_color": Color(0.05, 0.05, 0.065), "metallic": 0.5, "roughness": 0.16, "grime": 0.6}) as Material
		# the Yard is lit warm: its concrete sits two steps down so the rider stands off it
		"yard_poured": return _surface("paving", {"base_color": Color(0.3, 0.25, 0.2), "alt_color": Color(0.3, 0.15, 0.08), "wet": 0.5, "panel": 2.4, "rusted": 0.8})
		"yard_concrete": return _surface("paving", {"base_color": Color(0.33, 0.29, 0.22), "alt_color": Color(0.28, 0.2, 0.09), "wet": 0.5, "panel": 4.0, "rusted": 0.65})
		# works concrete soaked in rust and oil, cast in big bays; rails in chipped safety orange. Nobody mistakes it for the plaza
		"yard_dark": return _surface("paving", {"base_color": Color(0.25, 0.2, 0.17), "alt_color": Color(0.36, 0.16, 0.07), "wet": 0.55, "panel": 6.0, "rusted": 1.0})
		"yard_rail": return _look.call("shader_mat", "metal", {"base_color": Color(0.86, 0.36, 0.04), "metallic": 0.15, "roughness": 0.42, "brushed": 0.1, "grime": 0.45, "chips": 0.36}) as Material
		# the drain: damp, green in the pores, always a film of water on the flat
		"cut_concrete": return _surface("paving", {"base_color": Color(0.19, 0.215, 0.23), "alt_color": Color(0.09, 0.13, 0.11), "wet": 0.42, "panel": 5.0})
		"scrap": return _look.call("shader_mat", "metal", {"base_color": Color(0.36, 0.33, 0.31), "metallic": 0.62, "roughness": 0.46, "brushed": 0.25, "grime": 0.75, "chips": 0.46}) as Material
		"granite": return _look.call("shader_mat", "slab", {"base_color": Color(0.46, 0.47, 0.55), "tile_size": 0.9, "wet": 0.5, "wear": 0.3}) as Material
		# district grounds: each reads as its own stuff from across the park
		"paver": return _surface("paving", {"style": 2, "unit": Vector2(0.4, 0.2), "base_color": Color(0.45, 0.41, 0.4), "alt_color": Color(0.33, 0.31, 0.33), "wet": 0.3})
		"terrazzo": return _look.call("shader_mat", "slab", {"base_color": Color(0.66, 0.62, 0.6), "tile_size": 1.8, "wet": 0.4, "wear": 0.35}) as Material
		"poured": return _surface("paving", {"base_color": Color(0.43, 0.43, 0.44), "alt_color": Color(0.32, 0.33, 0.37), "wet": 0.12, "panel": 2.4})
		"brick_floor": return _surface("paving", {"style": 1, "unit": Vector2(0.24, 0.12), "base_color": Color(0.4, 0.26, 0.22), "alt_color": Color(0.27, 0.19, 0.18), "wet": 0.2})
		"asphalt": return _look.call("mat", "asphalt_wet") as Material
		# the plaza: the same dark wet granite, cut in slabs twice the size so its pattern is its own. Chrome Heights: black
		# polished stone under a brass grid
		"civic": return _look.call("shader_mat", "slab", {"base_color": Color(0.22, 0.23, 0.27), "tile_size": 2.4, "wet": 0.75, "wear": 0.6}) as Material
		"onyx": return _look.call("shader_mat", "slab", {"base_color": Color(0.22, 0.19, 0.17), "tile_size": 3.2, "wet": 0.6, "wear": 0.35}) as Material
	return null


## The parks' own shaders, fed with Look's shared noise and street detail.
func _surface(shader: String, params: Dictionary) -> ShaderMaterial:
	var m: ShaderMaterial = _look.call("shader_mat", shader)
	for tex: Array in [["noise_tex", "noise.png"], ["soft_tex", "soft_n.png"], ["detail_tex", "detail.png"], ["agg_tex", "agg_n.png"]]:
		m.set_shader_parameter(tex[0], _look.call("texture", tex[1]))
	for key: String in params:
		m.set_shader_parameter(key, params[key])
	return _see_through(m)


## Look dissolves these where they stand between the lens and the rider.
func _see_through(m: ShaderMaterial) -> ShaderMaterial:
	if _look != null and _look.has_method("cut_away_material"):
		_look.call("cut_away_material", m)
	return m


## Posters are LCD screens, tags and the deck are painted surfaces. Id = "ad:file", "tag:file" or "deck".
func _art(id: String) -> Material:
	var file := "res://assets/tex/deck.png" if id == "deck" else "res://assets/tex/ads/%s.png" % id.get_slice(":", 1).replace("tag_", "tags_")
	if not ResourceLoader.exists(file):
		return _fallback("concrete_dark")
	var tex: Texture2D = load(file)
	if id.begins_with("tag:") and _look != null:
		var paint := ShaderMaterial.new()
		paint.shader = load("res://look/shaders/tag_paint.gdshader")
		paint.set_shader_parameter("art", tex)
		paint.set_shader_parameter("noise_tex", _look.call("texture", "noise.png"))
		return paint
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
	if name in ["cracks", "scuff", "stain", "tyre"]: # all but black: lighting them costs a pass over the whole floor and shows nothing
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if name.begins_with("mural"):
		m.emission_enabled = true
		m.emission_texture = m.albedo_texture
		m.emission_energy_multiplier = 0.24
	return m


## Additive radial glow for the patch of light under a work lamp.
func _pool() -> Material:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_fog = true # fog on an additive surface is added light
	m.vertex_color_use_as_albedo = true # white here: one shader with the headlight cones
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
		var sm: ShaderMaterial = _look.call("shader_mat", "merge_paint") if id == "paint_v" else ShaderMaterial.new()
		if id == "neon_v":
			sm.shader = load("res://look/shaders/neon_line.gdshader")
		return _see_through(sm)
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
	if mat != "" and not ghost:
		var d: Dictionary = _b(mat)
		# Packed arrays are values: write back through the dictionary.
		d.v.append_array(PackedVector3Array([a, b, c]))
		d.n.append_array(PackedVector3Array([na, nb, nc]))
		d.uv.append_array(PackedVector2Array([ua, ub, uc]))
	if collide:
		_col.append_array(PackedVector3Array([a, b, c]))


## Adds a bought prop to the batch: drawn only, never collision. Its own frame: metres, y up, riding along +X.
## Everything above 0.3 m comes down by `lower`, which shortens legs and leaves tubes round.
func prop(name: String, at: Transform3D, lower: float = 0.0) -> void:
	var src: Dictionary = props.get_meta(name)
	var v: PackedVector3Array = (src.v as PackedVector3Array).duplicate()
	if lower != 0.0:
		for i in v.size():
			if v[i].y > 0.3:
				v[i].y -= lower
	var nb := at.basis.inverse().transposed()
	var n: PackedVector3Array = (src.n as PackedVector3Array).duplicate()
	for i in n.size():
		n[i] = (nb * n[i]).normalized()
	var d: Dictionary = _b("prop")
	d.v.append_array(at * v)
	d.n.append_array(n)
	d.uv.append_array(src.uv)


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
	# ramp wood knows where it lies: metres across, and rows of sheets up the ramp (solid.gdshader, birch)
	var laid := mat == "ramp_ply" and not closed and path.size() == 2
	var across := 1.0
	var from := 0.0
	var row := 1.22
	var up := 0.0
	var rows := 0 # sheets up to the lip, a flat deck behind it not counted: birch puts its wear there
	if laid:
		across = path[0].distance_to(path[1])
		from = 4.88 * (1.0 + float(int(absf(path[0].x) * 3.0 + absf(path[0].z) * 7.0) % 40)) # no two ramps cut from the same boards
		row = Dress.length(profile)
		row /= maxf(1.0, roundf(row / 1.22))
		var lip := profile.size() - 1
		while lip > 1 and absf(profile[lip].y - profile[lip - 1].y) < 0.001:
			lip -= 1
		rows = roundi(Dress.length(profile.slice(0, lip + 1)) / row)
		from += 1000.0 * rows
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
			if laid:
				var lo := 2.0 + up / row
				var hi := lo + p.distance_to(q) / row
				tri(mat, a, b, c, na, nb, nc, collide, Vector2(from, lo), Vector2(from + across, lo), Vector2(from + across, hi))
				tri(mat, a, c, d, na, nc, nd, collide, Vector2(from, lo), Vector2(from + across, hi), Vector2(from, hi))
				up += p.distance_to(q)
				continue
			tri(mat, a, b, c, na, nb, nc, collide)
			tri(mat, a, c, d, na, nc, nd, collide)


## Straight ramp of any profile with side skirts and end caps down to origin.y.
func ramp(origin: Vector3, yaw: float, width: float, profile: PackedVector2Array, mat: String, skirt: String = "concrete_dark", trim: String = "", collide: bool = true) -> void:
	var kind := "cast"
	var framed := skirt != ""
	if mat == "ramp_ply" and String(_chunk.name) in WOOD_CHUNKS:
		kind = "timber"
		if skirt != "":
			skirt = "" # open framing: BuildUp fills in what you see behind the studs
	elif mat in ["ramp_ply", "ramp_steel", "graphite"]:
		kind = "steel"
	var f := fwd(yaw)
	var r := side(yaw)
	var hw := width * 0.5
	var cap := "ply_dark" if kind == "timber" and framed else skirt
	var flank := skirt in ["concrete_dark", "metal_dark"]
	if flank:
		skirt = "skirt_panel"
		cap = skirt
	sweep(PackedVector3Array([origin - r * hw, origin + r * hw]), PackedVector3Array([f, f]), profile, mat, collide)
	if flank and not ghost:
		_ribs(origin, f, r * (hw + 0.012), profile)
	if profile[0].y < 0.01 and mat != "":
		_kerbs.append([origin - f * 0.25 - r * hw, origin - f * 0.25 + r * hw])
		for sgn: float in [-1.0, 1.0]:
			var edge := origin + r * sgn * (hw + 0.2)
			_kerbs.append([edge, edge + f * profile[profile.size() - 1].x])
		if not ghost:
			_edge_wear(origin, yaw, width, profile)
	for sgn: float in [-1.0, 1.0]:
		var base := origin + r * hw * sgn
		for i in profile.size() - 1:
			var p := profile[i]
			var q := profile[i + 1]
			quad(skirt, base + f * p.x + Vector3.UP * p.y, base + f * q.x + Vector3.UP * q.y, base + f * q.x, base + f * p.x, r * sgn, collide)
			if trim != "":
				# a light strip tucked under the nosing, not a glowing outline
				var o := r * sgn * 0.022
				var ta := base + o + f * p.x + Vector3.UP * maxf(0.0, p.y - 0.085)
				var tb := base + o + f * q.x + Vector3.UP * maxf(0.0, q.y - 0.085)
				quad(trim, ta, tb, base + o + f * q.x + Vector3.UP * maxf(0.0, q.y - 0.105), base + o + f * p.x + Vector3.UP * maxf(0.0, p.y - 0.105), r * sgn, false)
				if NEONS.has(trim):
					var h := Vector3.UP * 0.01
					var low := Vector3.UP * maxf(0.0, p.y - 0.105)
					_thin(trim, [ta, tb, base + o + f * q.x + Vector3.UP * maxf(0.0, q.y - 0.105), ta, base + o + f * q.x + Vector3.UP * maxf(0.0, q.y - 0.105), base + o + f * p.x + low], [h, h, -h, h, -h, -h])
	for e: int in [0, profile.size() - 1]:
		var pt := profile[e]
		if pt.y > 0.001:
			var c := origin + f * pt.x
			var away := f if e > 0 else -f
			quad(cap, c - r * hw + Vector3.UP * pt.y, c + r * hw + Vector3.UP * pt.y, c + r * hw, c - r * hw, away, collide)
			if flank and not ghost and pt.y >= 0.45:
				_back(c + away * 0.012, r * hw, away, pt.y, trim)
	BuildUp.dress(self, origin, yaw, width, profile, kind, framed)


## The frame that shows on a ramp's flank: a post every metre and a half and a rail along the foot, on both sides.
func _ribs(origin: Vector3, f: Vector3, out: Vector3, profile: PackedVector2Array) -> void:
	var last := -1.0
	for i in profile.size():
		var p := profile[i]
		if p.y < 0.45 or (last >= 0.0 and absf(p.x - last) < 1.5):
			continue
		last = p.x
		for sgn: float in [-1.0, 1.0]:
			var at := origin + out * sgn + f * p.x
			quad("skirt_rib", at - f * 0.05, at + f * 0.05, at + f * 0.05 + Vector3.UP * (p.y - 0.12), at - f * 0.05 + Vector3.UP * (p.y - 0.12), out.normalized() * sgn, false)
	var run := profile[profile.size() - 1].x
	for sgn: float in [-1.0, 1.0]:
		var a := origin + out * sgn
		quad("skirt_rib", a + Vector3.UP * 0.08, a + f * run + Vector3.UP * 0.08, a + f * run + Vector3.UP * 0.17, a + Vector3.UP * 0.17, out.normalized() * sgn, false)


## The high end of a ramp seen from behind: a frame, a brace and a lit strip, so it is never a flat black square.
func _back(c: Vector3, half: Vector3, away: Vector3, h: float, trim: String) -> void:
	var n := maxi(2, roundi(half.length() * 2.0 / 1.1))
	var across := half.normalized() * 0.05
	for i in n + 1:
		var at := c - half + half * (2.0 * i / n)
		at -= half.normalized() * 0.05 * (2.0 * i / n - 1.0) ## the outer posts stay inside the edge
		quad("skirt_rib", at - across + Vector3.UP * (h - 0.06), at + across + Vector3.UP * (h - 0.06), at + across, at - across, away, false)
	for y: float in [0.08, h * 0.52]:
		quad("skirt_rib", c - half + Vector3.UP * (y + 0.09), c + half + Vector3.UP * (y + 0.09), c + half + Vector3.UP * y, c - half + Vector3.UP * y, away, false)
	if NEONS.has(trim):
		var o := away * 0.006
		quad(trim, c - half + o + Vector3.UP * (h - 0.12), c + half + o + Vector3.UP * (h - 0.12), c + half + o + Vector3.UP * (h - 0.16), c - half + o + Vector3.UP * (h - 0.16), away, false)


## Whether this district can afford an extra blended surface: the Cut, the roofs and the street keep theirs down.
func surface_free(_what: String) -> bool:
	return _region(String(_chunk.name)) in ["Plaza", "Yard", "Heights", "HQ"]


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

## What years do to the edges of a ramp: paint along both sides, mostly ridden off. Flat strips a few millimetres proud.
## (Loose dark triangles for bites read as torn graphics from a few metres off.)
func _edge_wear(origin: Vector3, yaw: float, width: float, profile: PackedVector2Array) -> void:
	var total := Dress.length(profile)
	if width < 1.4 or total < 1.2:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(origin.x) * 31.0 + absf(origin.z) * 17.0 + width * 7.0)
	var hw := width * 0.5
	var paint: String = {"Yard": "paint_amber", "HQ": "paint_blue", "Heights": "paint_white", "Plaza": "paint_white", "Cut": "scar"}.get(_region(String(_chunk.name)), "scar")
	for sgn: float in [-1.0, 1.0]:
		var s := 0.15
		while s < total - 0.3:
			var run := minf(rng.randf_range(0.35, 1.1), total - 0.1 - s)
			Dress.patch(self, paint, origin, yaw, profile, s, s + run, sgn * (hw - 0.17) - 0.045, sgn * (hw - 0.17) + 0.045, 0.006)
			s += run + rng.randf_range(0.12, 0.6)
	# broad stains and rubber on the faces of the concrete and steel banks, so a slab is not one even grey
	if surface_free("stain") and not String(_chunk.name) in WOOD_CHUNKS:
		for i in int(width * total / 14.0):
			var at := rng.randf_range(0.0, maxf(0.1, total - 1.6))
			var w := minf(rng.randf_range(0.9, 2.6), width - 0.4)
			var lat := rng.randf_range(-hw + 0.1, hw - 0.1 - w)
			Dress.patch(self, "px:stain" if i % 2 else "px:tyre", origin, yaw, profile, at, minf(total - 0.05, at + rng.randf_range(1.2, 3.2)), lat, lat + w, 0.0072 + 0.0002 * (i % 4))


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
	_ride = 1.0
	tube(under, 0.012, neon, closed, 4)
	_ride = 0.0
	_coping_blocks(lip, outs, closed)
	tube(vis, TUBE_R, "rail_metal", closed)
	BuildUp.coping_wear(self, vis, closed, TUBE_R)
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
## Pass `profile` for sides other than a round transition (a banked pit, say).
func bowl(center: Vector3, rim_half: Vector2, corner: float, depth: float, radius: float, mat: String, floor_mat: String, neon: String = "neon_blue", profile := PackedVector2Array()) -> Array:
	var p := arc_profile(radius, depth) if profile.is_empty() else profile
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
	if profile.is_empty():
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
	_ride = 1.0
	tube(PackedVector3Array([lip - r, lip + r]), 0.016, neon)
	_ride = 0.0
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
		if i > 0 and i < steps - 1:
			continue # light on the first and last step only: a lamp per step shimmers from across the park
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
		for sgn: float in [-1.0, 1.0]:
			_kerbs.append([Vector3(pts[i].x, base_y, pts[i].z) + offs[i] * sgn * 1.9, Vector3(pts[j].x, base_y, pts[j].z) + offs[j] * sgn * 1.9])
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
				strip(neon, p + o + d, q + o + d, 0.022, sn)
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
	_ride = 1.0
	tube(under, 0.011, neon, false, 4)
	_ride = 0.0
	tube(vis, TUBE_R, "rail_metal")
	if pts[0].y - floor_y < 1.2 and floors.is_empty():
		for i in pts.size() - 1:
			_lanes.append([Vector3(pts[i].x, floor_y, pts[i].z), Vector3(pts[i + 1].x, floor_y, pts[i + 1].z)])
	register(pts, kind)
	for e: int in [0, pts.size() - 1]:
		var out := (pts[e] - pts[1 if e == 0 else pts.size() - 2]).normalized()
		# the end is bent down so nothing catches a leg, with a lit cap
		var bent := vis[e] + out * 0.2 + Vector3.DOWN * 0.1
		tube(PackedVector3Array([vis[e], vis[e] + out * 0.09 + Vector3.DOWN * 0.012, bent]), TUBE_R, "rail_metal")
		tube(PackedVector3Array([bent, bent + (out * 0.05 + Vector3.DOWN * 0.05)]), TUBE_R * 1.12, neon)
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


## Parking curbs in a chain, each centred on a point and turned along the run: slappy, hop, slappy.
func curbs(points: Array, length: float = 2.6, neon: String = "") -> void:
	for i in points.size():
		var p: Vector3 = points[i]
		var d: Vector3 = (points[mini(i + 1, points.size() - 1)] as Vector3) - (points[maxi(i - 1, 0)] as Vector3)
		var h := Vector3(d.x, 0, d.z).normalized() * length * 0.5
		wall_path(PackedVector3Array([p - h, p + h]), 0.36, 0.26, p.y, "poured", neon)
		for t: float in [-0.7, 0.0, 0.7]:
			var o := h.normalized().cross(Vector3.UP) * 0.186
			for sgn: float in [-1.0, 1.0]:
				quad("hazard_flat", p + h * (t - 0.13) + o * sgn + Vector3.UP * 0.03, p + h * (t + 0.13) + o * sgn + Vector3.UP * 0.03,
					p + h * (t + 0.13) + o * sgn + Vector3.UP * 0.2, p + h * (t - 0.13) + o * sgn + Vector3.UP * 0.2, o * sgn, false)


## Lone star inlaid flat in the floor.
func star(at: Vector3, radius: float, turn: float, mat: String) -> void:
	for i in 10:
		var r0 := radius if i % 2 == 0 else radius * 0.4
		var r1 := radius * 0.4 if i % 2 == 0 else radius
		var a0 := turn - PI / 2 + TAU * i / 10.0
		var a1 := turn - PI / 2 + TAU * (i + 1) / 10.0
		tri(mat, at, at + Vector3(cos(a0), 0, sin(a0)) * r0, at + Vector3(cos(a1), 0, sin(a1)) * r1, Vector3.UP, Vector3.UP, Vector3.UP, false)
	ribbon(arc_points(at, radius * 1.12, 0.0, TAU, 40), 0.07, mat, true)


func manual_pad(origin: Vector3, yaw: float, width: float, length: float, height: float = 0.28, neon: String = "neon_blue") -> void:
	var f := fwd(yaw)
	var ease := maxf(0.9, height * 2.6)
	var p := bank_profile(ease, height, true)
	var full := p.duplicate()
	for i in range(p.size() - 1, -1, -1):
		full.append(Vector2(length - p[i].x, p[i].y))
	var start := origin - f * (length * 0.5)
	ramp(start, yaw, width, full, "poured" if height > 0.4 else "plaza_tile", "concrete_dark", neon)
	joins.append({"foot": start, "dir": f})
	var r := side(yaw) * (width * 0.5 - 0.05)
	for sgn: float in [-1.0, 1.0]:
		var a := origin + r * sgn - f * (length * 0.5 - ease) + Vector3.UP * (height + 0.02)
		var b := origin + r * sgn + f * (length * 0.5 - ease) + Vector3.UP * (height + 0.02)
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


## Pumping bumps in a row along `yaw`: smooth up and down, no edge to catch. origin = middle of the row.
func rollers(origin: Vector3, yaw: float, width: float, count: int, spacing: float, height: float, mat: String = "poured", neon: String = "neon_blue") -> void:
	var f := fwd(yaw)
	var full: PackedVector2Array = []
	for i in 21:
		var t := i / 20.0
		full.append(Vector2(spacing * 0.86 * t, height * 0.5 * (1.0 - cos(TAU * t))))
	for i in count:
		var start := origin + f * (spacing * (i - (count - 1) * 0.5) - spacing * 0.43)
		ramp(start, yaw, width, full, mat, "concrete_dark", neon)
		joins.append({"foot": start, "dir": f})
		joins.append({"foot": start + f * spacing * 0.86, "dir": -f})
		var top := start + f * spacing * 0.43 + Vector3.UP * (height + 0.008)
		ribbon(PackedVector3Array([top - side(yaw) * width * 0.48, top + side(yaw) * width * 0.48]), 0.09, "hazard_flat")


## Banked turn: a curved bank with a lip and a grindable outer edge. Foot radius `r` round `c`.
func berm(c: Vector3, r: float, a0: float, a1: float, height: float, mat: String = "poured", neon: String = "neon_blue") -> void:
	var p := bank_profile(height * 2.2, height, true)
	var run := p[p.size() - 1].x
	p.append(Vector2(run + 0.55, height))
	var n := maxi(8, int(absf(a1 - a0) * r / 0.7))
	var path: PackedVector3Array = []
	var outs: PackedVector3Array = []
	for i in n + 1:
		var a := lerpf(a0, a1, float(i) / n)
		outs.append(Vector3(cos(a), 0, sin(a)))
		path.append(c + outs[i] * r)
	sweep(path, outs, p, mat)
	var lip: PackedVector3Array = []
	var foot: PackedVector3Array = []
	var glow: PackedVector3Array = []
	for i in n + 1:
		lip.append(path[i] + outs[i] * (run + 0.55) + Vector3.UP * (height + 0.012))
		foot.append(path[i] - outs[i] * 0.04 + Vector3.UP * 0.006)
		glow.append(path[i] + outs[i] * (run + 0.565) + Vector3.UP * (height - 0.2))
	for i in n:
		var down := Vector3.DOWN * (height + 0.012)
		quad("concrete_dark", lip[i], lip[i + 1], lip[i + 1] + down, lip[i] + down, (outs[i] + outs[i + 1]).normalized())
	for e: int in [0, n]:
		var t := (path[1] - path[0]).normalized() * (-1.0 if e == 0 else 1.0) if e == 0 else (path[n] - path[n - 1]).normalized()
		for k in p.size() - 1:
			var q := path[e] + outs[e] * p[k].x
			var w := path[e] + outs[e] * p[k + 1].x
			quad("concrete_dark", q + Vector3.UP * p[k].y, w + Vector3.UP * p[k + 1].y, w, q, t)
	tube(lip, 0.035, "chrome")
	tube(glow, 0.014, neon, false, 4)
	ribbon(foot, 0.03, neon)
	register(lip, "ledge")
	joins.append({"foot": path[n / 2], "dir": outs[n / 2]})


## Tube whose radius follows `radii`: horns, tusks, bristles.
func taper(pts: PackedVector3Array, radii: PackedFloat32Array, mat: String, sides: int = 8) -> void:
	var rings: Array = []
	var x := Vector3.ZERO
	for i in pts.size():
		var t := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		# carry the frame along, so a tusk that turns through the vertical does not twist and pinch
		x = (x - t * x.dot(t)).normalized() if i > 0 else t.cross(Vector3.UP if absf(t.y) < 0.95 else Vector3.RIGHT).normalized()
		var y := x.cross(t)
		var ring: PackedVector3Array = []
		for k in sides:
			ring.append(x * cos(TAU * k / sides) + y * sin(TAU * k / sides))
		rings.append(ring)
	for i in pts.size() - 1:
		for k in sides:
			var l := (k + 1) % sides
			var a: Vector3 = rings[i][k]
			var b: Vector3 = rings[i + 1][k]
			var c: Vector3 = rings[i + 1][l]
			var d: Vector3 = rings[i][l]
			tri(mat, pts[i] + a * radii[i], pts[i + 1] + b * radii[i + 1], pts[i + 1] + c * radii[i + 1], a, b, c, false)
			tri(mat, pts[i] + a * radii[i], pts[i + 1] + c * radii[i + 1], pts[i] + d * radii[i], a, c, d, false)


## A cut steel plate with real thickness: corners in order, `n` outward, `t` thick, a rivet near each corner.
func plate(mat: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, t: float, rivets: bool = true) -> void:
	var o := n * t
	quad(mat, a + o, b + o, c + o, d + o, n, false)
	var mid := (a + b + c + d) * 0.25
	var rim: Array = [a, b, c, d]
	for i in 4:
		var p: Vector3 = rim[i]
		var q: Vector3 = rim[(i + 1) % 4]
		var out := ((p + q) * 0.5 - mid).normalized()
		quad(mat, p, q, q + o, p + o, out, false)
	if not rivets:
		return
	for p: Vector3 in rim:
		var r := p.lerp(mid, 0.2) + o
		var u := (b - a).normalized() * 0.03
		var v := u.cross(n).normalized() * 0.03
		var top := r + n * 0.022
		for q: Array in [[u, v], [v, -u], [-u, -v], [-v, u]]:
			tri("chrome", top, r + q[0], r + q[1], (n + (q[0] as Vector3) * 14.0).normalized(), n, n, false)


func tube(pts: PackedVector3Array, radius: float, mat: String, closed: bool = false, sides: int = 8) -> void:
	var n := pts.size()
	for i in n - 1:
		_upright(pts[i], pts[i + 1], radius)
	if n == 2 and radius < 0.25 and absf(pts[1].y - pts[0].y) > 0.7 and Vector2(pts[1].x - pts[0].x, pts[1].z - pts[0].z).length() < 0.1 and city != null and city.get("posts") is Array:
		(city.get("posts") as Array).append(Vector4(pts[0].x, minf(pts[0].y, pts[1].y), pts[0].z, radius))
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
			if NEONS.has(mat):
				_thin(mat, [a, b, c, a, c, d], [a - pts[i], b - pts[j], c - pts[j], a - pts[i], c - pts[j], d - pts[i]])


func _upright(a: Vector3, b: Vector3, r: float) -> void:
	var tall := absf(b.y - a.y)
	if r <= 0.25 and tall > 0.7 and Vector2(b.x - a.x, b.z - a.z).length() < 0.35 * tall and not ghost:
		var one := PackedVector3Array([a if a.y < b.y else b, b if a.y < b.y else a, Vector3(r, 0.0, 0.0)])
		thin.append(one)
		thin_of.append(String(_chunk.name))
		if tall > 1.2:
			uprights.append(one)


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
		if NEONS.has(mat):
			_thin(mat, [a - o, a + o, b + o, a - o, b + o, b - o], [-o, o, o, -o, o, -o])


## Tell the neon shader how far the six vertices just added lie from the middle line of their tube or strip. tri() may
## have swapped two of each to wind them, so they are found again by where they are.
func _thin(mat: String, at: Array, out: Array) -> void:
	if ghost or not _batch.has(mat):
		return
	var d: Dictionary = _batch[mat]
	var v: PackedVector3Array = d.v
	var from := v.size() - at.size()
	if from < 0:
		return
	var uv: PackedVector2Array = d.uv
	var uv2: PackedVector2Array = d.get("uv2", PackedVector2Array())
	uv2.resize(v.size())
	for i in range(from, v.size()):
		var t := from + (i - from) / 3 * 3
		for k in range(t - from, t - from + 3):
			if v[i].is_equal_approx(at[k]):
				var o: Vector3 = out[k]
				uv[i] = Vector2(o.x, o.y)
				uv2[i] = Vector2(o.z, _ride)
				break
	d.uv = uv
	d.uv2 = uv2


## A thin upright strip of light along a wall from a to b, `tall` downwards: widened like the tubes when far.
func strip(mat: String, a: Vector3, b: Vector3, tall: float, n: Vector3) -> void:
	var down := Vector3.DOWN * tall
	quad(mat, a, b, b + down, a + down, n, false)
	if NEONS.has(mat):
		var h := -down * 0.5
		_thin(mat, [a, b, b + down, a, b + down, a + down], [h, h, -h, h, -h, -h])


# ---------------------------------------------------------------- solids and dressing

## `lid` false: no top face is drawn, for a block that carries a floor of its own. Two faces a millimetre apart are one cell
## to the bounced light (SDFGI), which takes the colour of whichever was drawn last: the hidden one can light the room.
func box(center: Vector3, size: Vector3, yaw: float, mat: String, collide: bool = true, lid: bool = true) -> void:
	var b := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	_upright(center - Vector3.UP * h.y, center + Vector3.UP * h.y, maxf(h.x, h.z))
	for axis in 3:
		for sgn: float in [-1.0, 1.0]:
			if not lid and axis == 1 and sgn > 0.0:
				continue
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


## Floor of `outer` at height y with rectangular holes. zones = [[Rect2, material], ...], last match wins.
func floor_plan(outer: Rect2, y: float, base_mat: String, zones: Array = [], holes: Array = []) -> void:
	var xs: Array = [outer.position.x, outer.end.x]
	var zs: Array = [outer.position.y, outer.end.y]
	for r: Rect2 in holes + zones.map(func(z: Array) -> Rect2: return z[0]):
		xs.append_array([clampf(r.position.x, outer.position.x, outer.end.x), clampf(r.end.x, outer.position.x, outer.end.x)])
		zs.append_array([clampf(r.position.y, outer.position.y, outer.end.y), clampf(r.end.y, outer.position.y, outer.end.y)])
	xs.sort()
	zs.sort()
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var x0: float = xs[i]
			var x1: float = xs[i + 1]
			var z0: float = zs[j]
			var z1: float = zs[j + 1]
			if x1 - x0 < 0.001 or z1 - z0 < 0.001:
				continue
			var mid := Vector2((x0 + x1) * 0.5, (z0 + z1) * 0.5)
			if holes.any(func(h: Rect2) -> bool: return h.has_point(mid)):
				continue
			var mat := base_mat
			for z: Array in zones:
				if (z[0] as Rect2).has_point(mid):
					mat = z[1]
			floor_rect(x0, z0, x1, z1, y, mat)


## Raised block of ground: the unit the districts are planned in. `r` is the flat top. Each side
## ("n" -z, "e" +x, "s" +z, "w" -x) is "bank", "quarter", "ledge" (vertical, grindable lip), "wall" or
## "" (butts against something), or ["ledge", from, to] to leave the lip open where stairs go.
## Two neighbouring banks or quarters meet in a rounded hip.
func mesa(r: Rect2, y0: float, y1: float, sides: Dictionary, top: String, flank: String, neon: String = "neon_blue", bank_run: float = 2.5) -> void:
	var h := y1 - y0
	floor_rect(r.position.x, r.position.y, r.end.x, r.end.y, y1, top)
	var c: Array = [Vector3(r.position.x, y0, r.position.y), Vector3(r.end.x, y0, r.position.y), Vector3(r.end.x, y0, r.end.y), Vector3(r.position.x, y0, r.end.y)]
	var outs: Array = [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)]
	var kinds: Array = []
	for id: String in ["n", "e", "s", "w"]:
		var v: Variant = sides.get(id, "")
		kinds.append(v if v is Array else [v])
	var profs: Dictionary = {"bank": bank_profile(h * bank_run, h, true), "quarter": arc_profile(h * 1.15, h)}
	for i in 4:
		var a: Vector3 = c[i]
		var b: Vector3 = c[(i + 1) % 4]
		var out: Vector3 = outs[i]
		var kind: String = kinds[i][0]
		var up := Vector3.UP * h
		var t := (b - a).normalized()
		if profs.has(kind):
			var ramp_up: PackedVector2Array = profs[kind]
			var run := ramp_up[ramp_up.size() - 1].x
			var down: PackedVector2Array = []
			for k in range(ramp_up.size() - 1, -1, -1):
				down.append(Vector2(run - ramp_up[k].x, ramp_up[k].y))
			sweep(PackedVector3Array([a, b]), PackedVector3Array([out, out]), down, flank)
			var next: String = kinds[(i + 1) % 4][0]
			var prev: String = kinds[(i + 3) % 4][0]
			if next == kind:
				var path: PackedVector3Array = []
				var fan: PackedVector3Array = []
				for k in 13:
					path.append(b)
					fan.append(out.slerp(outs[(i + 1) % 4], k / 12.0))
				sweep(path, fan, down, flank)
				var arc: PackedVector3Array = []
				for d: Vector3 in fan:
					arc.append(b + d * (run + 0.04) + Vector3.UP * 0.006)
				ribbon(arc, 0.022, neon)
			for e: Array in [[a, -t, prev], [b, t, next]]:
				if e[2] != kind:
					for k in down.size() - 1:
						var p: Vector3 = e[0]
						quad("concrete_dark", p + out * down[k].x + Vector3.UP * down[k].y, p + out * down[k + 1].x + Vector3.UP * down[k + 1].y, p + out * down[k + 1].x, p + out * down[k].x, e[1])
			var foot := (a + b) * 0.5 + out * run
			joins.append({"foot": foot, "dir": -out})
			_foot_line(foot, -out, t * a.distance_to(b) * 0.5, neon)
			if kind == "quarter":
				transitions.append({"foot": foot, "dir": -out, "run": run})
				coping(PackedVector3Array([a + up, b + up]), PackedVector3Array([-out, -out]), false, "ledge", neon)
			_ridden((a + b) * 0.5 + out * run, atan2(out.x, out.z), a.distance_to(b), ramp_up)
		elif kind != "":
			quad("", a, b, b + up, a + up, out)
			var spans: Array = [[a, b]]
			if kinds[i].size() == 3:
				var lo: float = minf(kinds[i][1], kinds[i][2])
				var hi: float = maxf(kinds[i][1], kinds[i][2])
				var along := func(p: Vector3) -> float: return p.x if out.x == 0.0 else p.z
				var at := func(v: float) -> Vector3: return a + t * absf(v - float(along.call(a)))
				spans = [[a, at.call(lo if float(along.call(a)) < float(along.call(b)) else hi)], [at.call(hi if float(along.call(a)) < float(along.call(b)) else lo), b]]
				quad(flank, spans[0][1], spans[1][0], spans[1][0] + up, spans[0][1] + up, out, false)
			for sp: Array in spans:
				if (sp[0] as Vector3).distance_to(sp[1]) > 0.3:
					_retaining(sp[0], sp[1], out, h, flank, neon, kind == "ledge")


## Vertical face with block joints and a stone lip: waxed chamfer, steel edge, light under it.
func _retaining(a: Vector3, b: Vector3, out: Vector3, h: float, mat: String, neon: String, grind: bool) -> void:
	var up := Vector3.UP
	var len := a.distance_to(b)
	var t := (b - a) / len
	quad(mat, a, b, b + up * (h - 0.05), a + up * (h - 0.05), out, false)
	quad("wax", a + up * (h - 0.05), b + up * (h - 0.05), b + up * (h + 0.004) - out * 0.05, a + up * (h + 0.004) - out * 0.05, (out + up).normalized(), false)
	quad("granite", a + up * (h + 0.004) - out * 0.05, b + up * (h + 0.004) - out * 0.05, b + up * (h + 0.004) - out * 0.42, a + up * (h + 0.004) - out * 0.42, up, false)
	var lip := out * 0.012
	quad("granite", a + lip + up * (h - 0.2), b + lip + up * (h - 0.2), b + lip + up * (h - 0.05), a + lip + up * (h - 0.05), out, false)
	quad("chrome", a + lip * 1.4 + up * (h - 0.075), b + lip * 1.4 + up * (h - 0.075), b + lip * 1.4 + up * (h - 0.05), a + lip * 1.4 + up * (h - 0.05), out, false)
	if neon != "":
		quad(neon, a + lip * 1.4 + up * (h - 0.235), b + lip * 1.4 + up * (h - 0.235), b + lip * 1.4 + up * (h - 0.21), a + lip * 1.4 + up * (h - 0.21), out, false)
	if not grind:
		return
	_wear(a + up * (h + 0.004) - out * 0.2, b + up * (h + 0.004) - out * 0.2, out * 0.2, up, a.y, 3)
	register(PackedVector3Array([a + up * (h + 0.012), b + up * (h + 0.012)]), "ledge")


## Wheel lines and a scuffed foot on a bank: `foot` is mid foot, yaw faces up it.
func _ridden(foot: Vector3, yaw: float, width: float, p: PackedVector2Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(foot.x * 17.0 + foot.z * 5.0)
	var total := Dress.length(p)
	for i in int(width * 0.8):
		var lat := rng.randf_range(-width * 0.5 + 0.2, width * 0.5 - 0.3)
		var s0 := rng.randf_range(0.05, total * 0.45)
		Dress.patch(self, "wax", foot, yaw, p, s0, s0 + rng.randf_range(0.3, total * 0.5), lat, lat + rng.randf_range(0.015, 0.035), 0.006)
	var x := -width * 0.5 + rng.randf_range(0.8, 2.5)
	while x < width * 0.5 - 1.6:
		Dress.patch(self, "px:scuff", foot, yaw, p, 0.05, total * 0.95, x, x + 1.5, 0.008 + 0.0002 * fmod(absf(x), 5.0))
		x += rng.randf_range(2.6, 6.0)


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
	_upright(base, base + Vector3.UP * height, radius)
	var path: PackedVector3Array = []
	var outs: PackedVector3Array = []
	for i in segs:
		var a := TAU * float(i) / float(segs)
		outs.append(Vector3(cos(a), 0, sin(a)))
		path.append(base)
	# posts and barrels get a solid collider: a hollow one can swallow the rider
	var solid := collide and radius < 1.0
	sweep(path, outs, PackedVector2Array([Vector2(radius, 0), Vector2(radius, height), Vector2(0, height)]), mat, collide and not solid, true)
	if solid:
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = base + Vector3.UP * height * 0.5
		_body.add_child(cs)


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
	var uv := piece(mat, center, absf(normal.y) < 0.5)
	tri(mat, a, b, c, normal, normal, normal, false, uv.position, uv.position + Vector2(uv.size.x, 0), uv.end)
	tri(mat, a, c, d, normal, normal, normal, false, uv.position, uv.end, uv.position + Vector2(0, uv.size.y))


## The part of a picture to show: all of it, or for "tag:tag_rival" and "tag:tag_shoe" one of the crew's pieces.
static func piece(mat: String, at: Vector3, paper: bool) -> Rect2:
	if not mat.begins_with("tag:tag_"):
		return Rect2(0, 0, 1, 1)
	var crew := mat.substr(8)
	return Tags.rect(crew, Tags.pick(crew, at, paper))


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
