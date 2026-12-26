class_name Look
extends Node3D
## The wet neon night: material library, sky, lights, fog, rain, moods and the post pass.
## Add one Look node to the world; Look.mat()/neon()/poster()/hero_light() are static and work without it.

const Plain := preload("res://look/plain.gd")
const Mirror := preload("res://look/mirror.gd")
const DryLines := preload("res://look/dry_lines.gd")
const SHADERS := "res://look/shaders/"
const TEX := "res://assets/tex/look/"
const MATERIAL_IDS: PackedStringArray = ["asphalt_wet", "concrete", "concrete_dark", "metal_dark", "chrome", "plaza_tile", "brick", "container_blue", "container_rust", "facade_a", "facade_b", "facade_c", "facade_d", "glass", "gold", "neon_blue", "neon_magenta", "neon_amber", "neon_teal", "neon_red", "neon_white", "rail_metal", "ramp_ply", "ramp_steel", "water", "hazard", "curb"]
const NEON_COLORS: Dictionary = {"neon_blue": Color("19b5ff"), "neon_magenta": Color("ff2e88"), "neon_amber": Color("ffb020"), "neon_teal": Color("19ffd0"), "neon_red": Color("ff2430"), "neon_white": Color("e6f0ff")}

const MOODS: Dictionary = {
	"title": {
		"bloom_at": 1.3, "protect": 0.2, "key_yaw": -38.0, "exposure": 1.08, "ambient": 0.86, "amb_c": Color(0.4, 0.34, 0.46), "glow": 0.85, "saturation": 1.12, "contrast": 1.08,
		"moon": Color(0.66, 0.66, 0.88), "moon_e": 0.6, "rim": Color(1.0, 0.36, 0.55), "rim_e": 0.45,
		"zenith": Color(0.024, 0.02, 0.045), "horizon": Color(0.14, 0.085, 0.17), "glow_a": Color(0.75, 0.14, 0.45), "glow_b": Color(0.16, 0.36, 0.68),
		"fog": Color(0.13, 0.11, 0.27), "fog_d": 0.0072, "fog_near": 28.0, "fog_far": 210.0, "haze": 0.022, "haze_c": Color(0.66, 0.56, 0.74), "haze_e": Color(0.11, 0.05, 0.13),
		"overclock": 0.0, "chase": 0.0, "vignette": 0.6},
	"play": {
		"bloom_at": 1.4, "protect": 0.4, "key_yaw": -38.0, "exposure": 1.3, "ambient": 0.72, "amb_c": Color(0.42, 0.42, 0.5), "glow": 0.5, "saturation": 1.12, "contrast": 1.08,
		"moon": Color(0.74, 0.78, 0.94), "moon_e": 0.7, "rim": Color(1.0, 0.56, 0.36), "rim_e": 0.4,
		"zenith": Color(0.026, 0.032, 0.06), "horizon": Color(0.13, 0.11, 0.18), "glow_a": Color(0.62, 0.2, 0.4), "glow_b": Color(0.18, 0.4, 0.62),
		"fog": Color(0.09, 0.15, 0.3), "fog_d": 0.0069, "fog_near": 22.0, "fog_far": 210.0, "haze": 0.015, "haze_c": Color(0.66, 0.64, 0.74), "haze_e": Color(0.06, 0.05, 0.08),
		"overclock": 0.0, "chase": 0.0, "vignette": 0.42},
	"overclock": {}, # no weather of its own: it keeps the mood it started in (see _refresh)
	"chase": {
		"bloom_at": 1.4, "protect": 0.5, "key_yaw": -38.0, "exposure": 1.3, "ambient": 0.74, "amb_c": Color(0.43, 0.41, 0.48), "glow": 0.5, "saturation": 1.1, "contrast": 1.08,
		"moon": Color(0.72, 0.74, 0.9), "moon_e": 0.65, "rim": Color(0.9, 0.3, 0.3), "rim_e": 0.3,
		"zenith": Color(0.022, 0.024, 0.052), "horizon": Color(0.12, 0.08, 0.15), "glow_a": Color(0.7, 0.1, 0.14), "glow_b": Color(0.1, 0.2, 0.75),
		"fog": Color(0.09, 0.11, 0.24), "fog_d": 0.0062, "fog_near": 28.0, "fog_far": 210.0, "haze": 0.018, "haze_c": Color(0.62, 0.6, 0.72), "haze_e": Color(0.045, 0.03, 0.06),
		"overclock": 0.0, "chase": 1.0, "vignette": 0.5},
	"boss": {
		"bloom_at": 1.8, "protect": 0.7, "key_yaw": -105.0, "exposure": 1.38, "ambient": 1.05, "amb_c": Color(0.4, 0.44, 0.54), "glow": 0.28, "saturation": 1.04, "contrast": 1.14,
		"moon": Color(0.7, 0.8, 1.0), "moon_e": 0.95, "rim": Color(0.6, 0.72, 1.0), "rim_e": 0.45,
		"zenith": Color(0.02, 0.008, 0.022), "horizon": Color(0.09, 0.04, 0.08), "glow_a": Color(0.75, 0.05, 0.1), "glow_b": Color(0.16, 0.2, 0.34),
		"fog": Color(0.02, 0.026, 0.055), "fog_d": 0.0078, "fog_near": 20.0, "fog_far": 72.0, "haze": 0.009, "haze_c": Color(0.58, 0.57, 0.66), "haze_e": Color(0.012, 0.008, 0.012),
		"overclock": 0.0, "chase": 0.0, "vignette": 0.5},
}

## Split-tone per district: [darks multiplier, lights multiplier, accent for fog, fill and rim].
const DISTRICT_GRADES: Dictionary = {
	"Diamond Plaza": [Color(0.86, 1.02, 1.13), Color(1.1, 1.0, 0.88), Color(0.16, 0.58, 0.85)],
	"Neon Row": [Color(1.07, 0.94, 1.06), Color(1.04, 0.99, 0.98), Color(0.9, 0.2, 0.62)],
	"The Cut": [Color(0.93, 1.02, 1.05), Color(0.97, 1.01, 1.02), Color(0.08, 0.66, 0.4)],
	"Razorback Yard": [Color(1.02, 0.99, 1.0), Color(1.06, 1.0, 0.92), Color(0.95, 0.42, 0.12)],
	"Chrome Heights": [Color(0.9, 0.96, 1.12), Color(1.05, 1.03, 0.95), Color(0.6, 0.7, 0.95)],
}
## The air of each district, multiplied onto the mood. haze: ground mist, fog: distance, rain: how hard
## it falls (1 = the full emitters), clear: metres before the mist begins, moon/ambient: how much light, tint: how far the accent colours it all.
const DISTRICT_AIR: Dictionary = {
	"Diamond Plaza": {"clear": 5.0, "haze": 0.7, "fog": 0.5, "rain": 0.6, "moon": 0.6, "ambient": 1.0, "tint": 0.22, "sat": 1.0, "contrast": 1.0}, # open, clean, cool
	"Neon Row": {"clear": 0.0, "haze": 2.0, "fog": 1.15, "rain": 0.45, "moon": 0.75, "ambient": 1.12, "tint": 0.26, "sat": 1.06, "contrast": 1.0}, # steam and pink light
	"The Cut": {"clear": 6.0, "haze": 1.7, "fog": 1.35, "rain": 1.0, "moon": 1.05, "ambient": 1.05, "tint": 0.14, "sat": 0.98, "contrast": 0.99}, # downpour in a drain: the green is in the mist and the tubes, not in the concrete
	"Razorback Yard": {"clear": 13.0, "haze": 1.5, "fog": 1.2, "rain": 0.55, "moon": 1.5, "ambient": 1.45, "tint": 0.1, "sat": 0.96, "contrast": 1.03}, # sodium lamps and smoke over grey concrete
	"Chrome Heights": {"clear": 5.0, "haze": 0.45, "fog": 0.65, "rain": 0.3, "moon": 1.0, "ambient": 0.95, "tint": 0.24, "sat": 0.9, "contrast": 1.07}, # cold, expensive, crisp
}

## Graphics tiers. Measure them with COST=1 tools/shot.sh res://tests/test_look.gd out.png
const TIERS: Array[Dictionary] = [
	{"name": "Low", "scale": 0.77, "ssr": 0, "ssao": false, "ssil": false, "sdfgi": false, "fog": 0, "splits": 2, "shadow_far": 45.0, "spill": 16, "glow": true},
	{"name": "Medium", "scale": 1.0, "ssr": 32, "ssao": true, "ssil": false, "sdfgi": false, "fog": 64, "splits": 2, "shadow_far": 80.0, "spill": 36, "glow": true},
	{"name": "High", "scale": 1.0, "ssr": 28, "ssao": true, "ssil": true, "sdfgi": true, "fog": 96, "splits": 4, "shadow_far": 110.0, "spill": 56, "glow": true},
]

const KICK := 0.3
const HOLE := 0.95 ## radius of the cut-away around the rider, metres
static var _punch := 0.0
static var fight := 0.0 ## 0 skating, 1 enemies within reach: the rider's own effects step back
const FIGHT_RANGE := 11.0
var _fight_wait := 0.0
var _fight_on := false
var _hushed := 0.0 ## how far the colour of the place has stepped back for a fight
static var _cutaway: Array[WeakRef] = [] ## materials that dissolve between the lens and the rider
static var _cache: Dictionary = {}
static var _textures: Dictionary = {}

var mood := "play"
var _requested := "play"
var _place := "play" ## the mood underneath Overclock
var _overclock := false
var _target: Dictionary = MOODS["play"].duplicate()
var _kick := 0.0 ## the entry punch, gone in KICK seconds
var _was_over := false
var _boss := false
var police: Node3D
var _city_done := false
var _embers: GPUParticles3D
var _shadow_tone := Color.WHITE
var _high_tone := Color.WHITE
var _accent := Color(0.2, 0.62, 0.8)
var _district := "Diamond Plaza"
var _district_wait := 0.0
var _hero: Node
var _air: Dictionary = DISTRICT_AIR["Diamond Plaza"].duplicate()
var _warmed := false
var _booted := false
var _dof: CameraAttributesPractical
var environment: Environment
var moon: DirectionalLight3D
var rim: DirectionalLight3D
var rain: Node3D
var street: Node3D
var floods: Node3D
var _cinema: Node3D ## lamps and moods for film scenes, look/cinema.gd
var _cine: Dictionary = {} ## the scene being lit; empty in play
var _dof_cam: Camera3D
var _people: Node ## look/characters.gd
var _mirror: Node ## the signs standing water shows
var _pieces: Array[AABB] = [] ## his own graffiti in The Cut, see hero_light.gd
var _hidden := 0.0 ## how far the hole in front of him is open
var _hidden_for := 0.0

var _values: Dictionary = {}
var _from: Dictionary = {}
var _blend := 1.0
var _blend_time := 1.2
var _sky_mat: ShaderMaterial
var _fog_mat: ShaderMaterial
var _fog_volume: FogVolume
var _post: ShaderMaterial
var _speed := 0.0
var _boost := 0.0
var _speed_target := 0.0
var _damage := 0.0
var _over := 0.0
var _healing := false
var _hp := -1.0
var _bolt_wait := 7.0
var _bolt_t := -1.0
var _bolt_power := 1.0
var _flash := 0.0
var _quality := 2


# ---------------------------------------------------------------- materials

## Textures get their mip chain built here so it does not depend on editor import settings.
static func texture(file: String) -> Texture2D:
	if not _textures.has(file):
		var img: Image = null
		var path := TEX + file
		if ResourceLoader.exists(path):
			img = (load(path) as Texture2D).get_image()
		else:
			img = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img.is_compressed():
			img.decompress()
		img.generate_mipmaps()
		_textures[file] = ImageTexture.create_from_image(img)
	return _textures[file]

## Change what a mesh in the world counts as. Out of sight while it happens: the engine lets go of the lamps
## on a mesh by its layers of now, not of then, so a lamp would keep hold of the mesh for ever, complain when
## it is freed ("indexing did not unpair") and now and then crash the game while closing.
static func set_layers(mesh: VisualInstance3D, layers: int) -> void:
	if mesh.layers == layers:
		return
	var shown := mesh.is_inside_tree() and mesh.is_visible_in_tree()
	if shown:
		RenderingServer.instance_set_visible(mesh.get_instance(), false)
	mesh.layers = layers
	if shown:
		RenderingServer.instance_set_visible(mesh.get_instance(), true)

## The additive shapes by name: shader file, what sets it apart from the others in there, what it starts from.
const LIGHTS: Dictionary = {
	"streak": ["light", {"kind": 0}],
	"ribbon": ["light", {"kind": 1, "energy": 2.5}],
	"shaft": ["light", {"kind": 2}],
	"ghost": ["light", {"kind": 3, "color": Color(0.15, 0.72, 1.0)}],
	"hero_edge": ["light", {"kind": 4, "strength": 0.13}],
	"star": ["light_front", {"kind": 5, "color": Color(0.85, 0.93, 1.0)}],
	"rim": ["light", {"kind": 6, "near_fade": 4.0, "strength": 1.1}],
	"rain": ["drop", {"ring": false}],
	"splash": ["drop", {"ring": true}],
	"fire": ["veil", {"kind": 3}],
}

## The same for surfaces: shader_mat() looks here first.
const SURFACES: Dictionary = {
	"metal": ["solid", {"kind": 0, "base_color": Color(0.3, 0.3, 0.33)}],
	"paving": ["solid", {"kind": 1, "base_color": Color(0.4, 0.4, 0.4), "wet": 0.35, "wear": 1.0}],
	"birch": ["solid", {"kind": 2, "wood": Color(0.6, 0.45, 0.32)}],
	"prop": ["solid", {"kind": 3}],
	"merge_paint": ["solid", {"kind": 4}],
	"slab": ["stone", {"kind": 0}],
	"brick": ["stone", {"kind": 1}],
	"poster": ["screen", {"kind": 0, "energy": 1.5}],
	"neon": ["screen", {"kind": 1, "energy": 3.0}],
}

## One of LIGHTS. They share a shader: never load one by file name.
static func light(what: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + LIGHTS[what][0] + ".gdshader")
	var first: Dictionary = LIGHTS[what][1]
	for k: String in first:
		m.set_shader_parameter(k, first[k])
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

static func shader_mat(shader: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var own: Array = SURFACES.get(shader, [shader, {}])
	m.shader = load(SHADERS + own[0] + ".gdshader")
	if shader == "metal":
		cut_away_material(m)
	m.set_shader_parameter("noise_tex", texture("noise.png"))
	m.set_shader_parameter("soft_tex", texture("soft_n.png"))
	if own[0] in ["asphalt", "solid", "stone"]:
		m.set_shader_parameter("contacts_tex", Mirror.contacts())
		m.set_shader_parameter("kerb_tex", Mirror.kerbs())
		m.set_shader_parameter("smear_tex", Mirror.smear())
		m.set_shader_parameter("dry_tex", DryLines.texture())
	if shader == "slab" or shader == "asphalt":
		m.set_shader_parameter("detail_tex", texture("detail.png"))
		m.set_shader_parameter("agg_tex", texture("agg_n.png"))
	for k: String in own[1]:
		m.set_shader_parameter(k, own[1][k])
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

static func mat(id: String) -> Material:
	if not _cache.has(id):
		_cache[id] = _make(id)
	return _cache[id]

static func _metal(color: Color, metallic: float, roughness: float, extra: Dictionary = {}) -> ShaderMaterial:
	var p := {"base_color": color, "metallic": metallic, "roughness": roughness}
	p.merge(extra, true)
	return shader_mat("metal", p)

static func _make(id: String) -> Material:
	if NEON_COLORS.has(id):
		return neon(NEON_COLORS[id], 2.0 if id == "neon_white" else 2.8)
	match id:
		"asphalt_wet": return shader_mat("asphalt", {"agg_tex": texture("agg_n.png")})
		"concrete": return shader_mat("slab", {"base_color": Color(0.33, 0.33, 0.35), "wet": 0.4})
		"concrete_dark": return shader_mat("slab", {"base_color": Color(0.16, 0.165, 0.19), "wet": 0.45})
		"curb": return shader_mat("slab", {"base_color": Color(0.36, 0.36, 0.38), "wet": 0.6, "wear": 0.6})
		"plaza_tile": return shader_mat("slab", {"base_color": Color(0.22, 0.23, 0.27), "tile_size": 1.2, "wet": 0.75, "wear": 0.6})
		"brick": return shader_mat("brick")
		"facade_a": return shader_mat("facade", {"style": 0})
		"facade_b": return shader_mat("facade", {"style": 1})
		"facade_c": return shader_mat("facade", {"style": 2})
		"facade_d": return shader_mat("facade", {"style": 3})
		"metal_dark": return _metal(Color(0.09, 0.095, 0.11), 0.85, 0.36, {"brushed": 0.15, "grime": 0.5})
		"chrome": return _metal(Color(0.78, 0.82, 0.88), 1.0, 0.07, {"grime": 0.12})
		"gold": return _metal(Color(0.95, 0.66, 0.25), 1.0, 0.2, {"brushed": 0.18, "grime": 0.15})
		"rail_metal": return _metal(Color(0.55, 0.6, 0.68), 1.0, 0.22, {"brushed": 0.35, "grime": 0.3})
		"ramp_steel": return _metal(Color(0.28, 0.3, 0.34), 0.9, 0.34, {"brushed": 0.2, "grime": 0.4, "seams": 1.0})
		"container_blue": return _metal(Color(0.02, 0.13, 0.3), 0.35, 0.38, {"corrugation": 0.75, "chips": 0.34, "grime": 0.55})
		"container_rust": return _metal(Color(0.33, 0.075, 0.03), 0.25, 0.5, {"corrugation": 0.75, "chips": 0.55, "grime": 0.6})
		"hazard": return _metal(Color.WHITE, 0.0, 0.4, {"hazard": 1.0, "chips": 0.3, "grime": 0.55})
		"ramp_ply": return shader_mat("ply")
		"water": return shader_mat("water")
		"glass":
			var g := StandardMaterial3D.new()
			g.albedo_color = Color(0.02, 0.05, 0.09, 0.45)
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.metallic = 0.7
			g.roughness = 0.04
			return Plain.tidy(g)
	push_warning("Look.mat: unknown id " + id)
	return _metal(Color(0.2, 0.2, 0.24), 0.0, 0.6)

static func neon(color: Color, energy: float) -> Material:
	var key := "neon %s %.2f" % [color.to_html(), energy]
	if not _cache.has(key):
		_cache[key] = shader_mat("neon", {"color": color, "energy": energy})
	return _cache[key]

static func poster(tex: Texture2D, energy: float) -> Material:
	return shader_mat("poster", {"tex": tex, "energy": energy})

## Barely-there fresnel edge for a character that needs lifting off its background:
## assign to MeshInstance3D.material_overlay. Nothing applies it by default.
static func rim_material(color: Color) -> Material:
	var key := "rim " + color.to_html()
	if not _cache.has(key):
		_cache[key] = light("hero_edge", {"color": color, "strength": 0.1})
	return _cache[key]

## Scale a glowing colour so it keeps its hue: past `cap` in luminance the tonemapper and the bloom turn
## gold and orange into a white blot. Near-white lights may go brighter, they have no hue to lose.
static func tame(c: Color, cap := 0.62) -> Color:
	var peak := maxf(c.r, maxf(c.g, c.b))
	if peak <= 0.0:
		return c
	var sat := 1.0 - minf(c.r, minf(c.g, c.b)) / peak
	var lum := (c.r * 0.3 + c.g * 0.59 + c.b * 0.11) * c.a
	var room := cap * lerpf(1.9, 1.0, sat)
	if lum <= room:
		return c
	var k := room / lum
	return Color(c.r * k, c.g * k, c.b * k, c.a)

## The player asked for no flashes: everything that would blink or strobe becomes a gentle fade.
static func gentle() -> bool:
	var tree := Engine.get_main_loop() as SceneTree
	var g := tree.root.get_node_or_null("G") if tree else null
	return g != null and bool((g.get("settings") as Dictionary).get("reduce_flash", false))

## Feed a material whose shader includes sight.gdshaderinc. Never register one the hero wears.
static func cut_away_material(m: ShaderMaterial) -> void:
	if not m.has_meta("look_cut"):
		m.set_meta("look_cut", true)
		_cutaway.append(weakref(m))

static func cuts_away(m: Material) -> bool:
	return m != null and m.has_meta("look_cut")

## One hard frame of contrast for a landed blow.
static func impact(amount := 1.0) -> void:
	if not gentle():
		_punch = maxf(_punch, amount)

## Blue rim from behind plus a soft key from the camera side, so the hero reads against any wall.
static func hero_light(target: Node3D) -> void:
	if target.has_node("HeroLight"):
		return
	var h: Node3D = (load("res://look/hero_light.gd") as GDScript).new()
	h.name = "HeroLight"
	target.add_child(h)


# ---------------------------------------------------------------- world

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 40 # after the camera has moved, so nothing here trails a cut by a frame
	_build_environment()
	_build_lights()
	_build_post()
	rain = (load("res://look/rain.gd") as GDScript).new()
	add_child(rain)
	var g := get_node_or_null("/root/G")
	if g:
		g.connect("hp_changed", _on_hp)
		g.connect("boss_hp", _on_boss)
	police = (load("res://look/police.gd") as GDScript).new()
	add_child(police)
	add_child((load("res://look/rider_fx.gd") as GDScript).new())
	_people = (load("res://look/characters.gd") as GDScript).new()
	add_child(_people)
	add_child((load("res://look/line_glow.gd") as GDScript).new())
	add_child((load("res://look/ghosts.gd") as GDScript).new())
	street = (load("res://look/street_light.gd") as GDScript).new()
	add_child(street)
	floods = (load("res://look/floods.gd") as GDScript).new()
	add_child(floods)
	_mirror = Mirror.new()
	add_child(_mirror)
	_cinema = (load("res://look/cinema.gd") as GDScript).new()
	add_child(_cinema)
	_embers = _make_embers()
	_values = MOODS[mood].duplicate()
	apply_quality()
	_apply()

func set_mood(name: String, seconds := 1.2) -> void:
	if not MOODS.has(name):
		return
	_overclock = name == "overclock"
	if not _overclock:
		_requested = name
	_refresh(seconds)

## A live boss health bar overrides the everyday moods until it goes away.
func _on_boss(_title: String, fraction: float) -> void:
	_boss = fraction > 0.0
	_refresh(1.5)

## Overclock is laid over the mood it starts in, so the district and the fight keep their colours.
func _refresh(seconds: float) -> void:
	if not _cine.is_empty():
		return # a film scene holds the picture; cine_end() catches up with whatever the game asked for
	var place := "boss" if _boss and (_requested == "play" or _requested == "chase") else _requested
	var name := "overclock" if _overclock else place
	if name == mood and place == _place:
		return
	mood = name
	_place = place
	_target = MOODS[place].duplicate()
	if _overclock:
		_target.overclock = 1.0
		_target.vignette = float(_target.vignette) + 0.1
	if environment == null:
		return
	_from = _values.duplicate()
	_blend = 0.0
	_blend_time = maxf(seconds, 0.001)

## Light a film scene. Put the camera in place first, then call it on every cut:
##   look.cine("villain", 0.0, {"subject": voss, "side": 1.0, "focus": 0.0})
## name: skyline street villain hideout silhouette hero, or a game mood (title play chase boss).
## seconds: 0 cuts, more fades. opts: "subject" Node3D or Vector3 the lamps stand around (none: no lamps),
## "side" -1 key from camera left, 1 from the right, "focus" metres (0 = the subject), "blur" 0..0.1,
## "lightning" true lets the weather strike by itself, "embers" true, "lamps" 0..n scales all three lamps,
## plus any key of MOODS (exposure, ambient, haze ...) or of cinema.gd (key, rim, fill, people, rain ...).
## Until cine_end() the game's own set_mood() calls are remembered but not shown.
func cine(name: String, seconds := 0.0, opts: Dictionary = {}) -> void:
	var film: Dictionary = (_cinema.get_script() as Script).get_script_constant_map()["MOODS"]
	if not film.has(name) and (not MOODS.has(name) or name == "overclock"):
		push_warning("Look.cine: unknown mood " + name)
		return
	var rig: Dictionary = {"key": [Color(1.0, 0.95, 0.9), 0.0], "key_at": Vector2(50, 35), "rim": [Color(0.4, 0.75, 1.0), 0.0], "fill": [Color.WHITE, 0.0], "people": 1.0, "district": 1.0, "rain": -1.0}
	var air: Dictionary = MOODS.get(name, MOODS["title"]).duplicate()
	if film.has(name):
		rig.merge(film[name], true)
		air.merge(film[name]["air"], true)
	var known: Array = ["subject", "side", "focus", "blur", "lightning", "embers", "lamps"]
	for k: String in opts:
		if air.has(k) and not rig.has(k): # "rim" is a lamp here; the sky's own back light is "rim_e"
			air[k] = opts[k]
		elif rig.has(k) or k in known:
			rig[k] = opts[k]
		else:
			push_warning("Look.cine: unknown option " + k)
	var dim: float = rig.get("lamps", 1.0)
	for k: String in ["key", "rim", "fill"]:
		rig[k] = [rig[k][0], float(rig[k][1]) * dim]
	air["overclock"] = 0.0
	_cine = rig
	mood = name
	_place = "boss" if name == "boss" else "cine"
	_from = _values.duplicate()
	_target = air
	_blend = 0.0
	_blend_time = maxf(seconds, 0.001)
	_cinema.call("light", rig, rig.get("subject"), float(rig.get("side", -1.0)), seconds)
	_people_light(float(rig.people))
	_hidden = 0.0
	if float(rig.rain) >= 0.0:
		rain.call("set_heavy", rig.rain)
	if seconds <= 0.0:
		_cut()

## Give the picture back: the game's own mood, focus, rain and character light. Safe to call at any time.
func cine_end(seconds := 0.0) -> void:
	if _cine.is_empty():
		return
	_cine = {}
	_cinema.call("dark")
	_people_light(1.0)
	rain.call("set_heavy", _air.rain)
	mood = ""
	_refresh(seconds)
	if seconds <= 0.0:
		_cut()
	_focus()

func in_cine() -> bool:
	return not _cine.is_empty()

## One bolt of lightning with its thunder, 0..1 strong. With "reduce flashes" on it is a slow glow.
func bolt(power := 1.0) -> void:
	_bolt_power = clampf(power, 0.0, 1.0)
	_bolt_t = 0.0
	_thunder()

func _people_light(k: float) -> void:
	for c in get_children():
		if c.has_method("set_people_light"):
			c.call("set_people_light", k)
	var hero := get_tree().root.find_child("HeroLight", true, false) if _hero == null or not is_instance_valid(_hero) else _hero
	if hero:
		hero.call("set_share", k)

## No easing on a cut: mood and district are in place in the frame that shows them.
func _cut() -> void:
	_blend = 1.0
	_values = _target.duplicate()
	_over = 0.0 if _cine.size() > 0 else _over
	_district_wait = 0.0
	_grade(100.0, _over, cam_position())
	_apply()
	_focus()

## 0..1 fraction of top speed; drives radial blur and aberration.
func set_speed(v: float) -> void:
	_speed_target = clampf(v, 0.0, 1.0)

func flash_damage(amount := 0.7) -> void:
	# health regeneration also reports hp_changed; a heal must not pulse red
	if _healing:
		_healing = false
		return
	_damage = clampf(maxf(_damage, minf(amount, 0.3) if gentle() else amount), 0.0, 1.0)

func _on_hp(hp: float, max_hp: float) -> void:
	if _hp < 0.0:
		_hp = max_hp
	_healing = hp >= _hp and hp < max_hp
	if hp < _hp:
		flash_damage(0.4 + (_hp - hp) / max_hp * 2.0)
	_hp = hp

func apply_quality() -> void:
	var g := get_node_or_null("/root/G")
	if g:
		_quality = clampi(int((g.get("settings") as Dictionary).get("quality", 2)), 0, 2)
	if environment == null:
		return
	var e := environment
	var t := TIERS[_quality]
	var steps: int = t.ssr
	e.ssr_enabled = steps > 0
	e.ssr_max_steps = maxi(steps, 1)
	e.ssao_enabled = t.ssao
	e.ssil_enabled = t.ssil
	# High: real bounce light from lamps, windows and neon. Lower tiers keep the district-tinted ambient.
	e.sdfgi_enabled = t.sdfgi
	moon.light_angular_distance = 0.0 # a wider moon softens its shadows with distance: 0.44 ms in the plaza for something shadow_blur does as well at night
	RenderingServer.gi_set_use_half_resolution(true)
	# 16 rays and half-size reflections: 0.8 ms off the median and the slowest frames, same picture in play
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_16)
	RenderingServer.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_20_FRAMES)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_8_FRAMES)
	var fog: int = t.fog
	e.volumetric_fog_enabled = fog > 0
	_fog_volume.visible = fog > 0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if int(t.splits) == 4 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = t.shadow_far
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if _quality == 2 else RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssr_half_size(true)
	if fog > 0:
		RenderingServer.environment_set_volumetric_fog_volume_size(fog, 64)
	var view := get_viewport()
	if view:
		var scale: float = t.scale
		view.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
		view.scaling_3d_scale = scale
	# the fill lights are sorted by how much neon feeds them, so the weakest go first
	var spill := get_tree().get_nodes_in_group("look_spill")
	for i in spill.size():
		(spill[i] as Node3D).visible = i < int(t.spill)
	var pools := get_tree().get_nodes_in_group("look_flood")
	for i in pools.size():
		(pools[i] as Node3D).visible = i < [20, 32, 99][_quality]
	rain.call("apply_quality", _quality)
	street.call("apply_quality", _quality)
	for c in get_children():
		if c != rain and c != street and c.has_method("apply_quality"):
			c.call("apply_quality", _quality)
	_apply()

func _build_environment() -> void:
	_sky_mat = shader_mat("sky")
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_sky_contribution = 0.15
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.adjustment_enabled = true
	e.glow_enabled = true
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	e.glow_hdr_threshold = 1.3
	e.glow_hdr_scale = 1.2
	e.glow_hdr_luminance_cap = 2.2 # however many layers stack up, one pixel feeds the bloom only this much
	e.glow_bloom = 0.01
	e.set("glow_levels/1", 0.0)
	e.set("glow_levels/2", 0.8)
	e.set("glow_levels/3", 0.6)
	e.set("glow_levels/4", 0.32)
	e.set("glow_levels/5", 0.14)
	e.set("glow_levels/6", 0.0)
	e.ssr_fade_in = 0.18
	e.ssr_fade_out = 2.5
	e.ssr_depth_tolerance = 0.5 # fewer holes crawling across the big wet floors
	# a jump across the map rebuilds every cascade in one frame: three wide ones, not four
	e.sdfgi_cascades = 3
	e.sdfgi_min_cell_size = 0.4
	e.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	e.sdfgi_use_occlusion = false
	e.sdfgi_read_sky_light = true
	e.sdfgi_bounce_feedback = 0.6
	e.sdfgi_energy = 2.4
	e.ssao_radius = 0.75
	e.ssao_intensity = 3.0
	e.ssao_light_affect = 0.25
	e.ssao_power = 1.6
	e.ssil_radius = 4.0
	e.ssil_intensity = 1.2
	e.fog_enabled = true
	# depth fog: the foreground stays crisp, cool haze builds from the midground out
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_depth_begin = 28.0
	e.fog_depth_end = 210.0
	e.fog_depth_curve = 0.8
	e.fog_sky_affect = 0.15
	e.fog_aerial_perspective = 0.15
	e.volumetric_fog_density = 0.0015
	e.volumetric_fog_albedo = Color(0.6, 0.65, 0.85)
	e.volumetric_fog_anisotropy = 0.45
	e.volumetric_fog_length = 70.0
	e.volumetric_fog_ambient_inject = 0.0
	environment = e
	var we := WorldEnvironment.new()
	we.environment = e
	add_child(we)
	_fog_mat = shader_mat("fog")
	_fog_volume = FogVolume.new()
	_fog_volume.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	_fog_volume.size = Vector3(130.0, 30.0, 130.0)
	_fog_volume.material = _fog_mat
	_fog_volume.position.y = 10.0
	add_child(_fog_volume)

func _build_lights() -> void:
	moon = DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-52.0, -38.0, 0.0)
	moon.shadow_enabled = true
	moon.shadow_blur = 2.2
	moon.shadow_opacity = 0.74 # bounce light never leaves a shadow black
	moon.light_specular = 0.4
	moon.light_volumetric_fog_energy = 0.5
	add_child(moon)
	rim = DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-14.0, 146.0, 0.0)
	rim.light_specular = 0.0 # grazing fill: any specular smears a hot bar across the wet floor
	rim.light_volumetric_fog_energy = 0.15
	rim.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(rim)

func _build_post() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_post = shader_mat("post")
	rect.material = _post
	layer.add_child(rect)

func _apply() -> void:
	var v := _values
	var e := environment
	# the district's air gives way when a mission beat takes over the colour
	var w := _air_weight()
	var tint := lerpf(0.2, float(_air.tint), w)
	e.tonemap_exposure = v.exposure
	e.ambient_light_energy = float(v.ambient) * lerpf(1.0, _air.ambient, w) + _flash * 1.4
	var free := 1.0 - 0.75 * _hushed # in a fight orange and red belong to the warnings, not to the district
	e.ambient_light_color = (v.amb_c as Color).lerp(_accent, tint * free)
	e.glow_intensity = v.glow
	e.glow_hdr_threshold = v.bloom_at
	e.adjustment_saturation = float(v.saturation) * lerpf(1.0, _air.sat, w)
	e.adjustment_contrast = float(v.contrast) * lerpf(1.0, _air.contrast, w)
	e.fog_light_color = (v.fog as Color).lerp(_accent * 0.28, 0.55 * w).lerp(Color(0.55, 0.65, 1.0), minf(_flash, 1.0) * 0.5)
	e.fog_density = clampf(float(v.fog_d) * 95.0 * lerpf(1.0, _air.fog, w), 0.0, 0.85) # depth fog: opacity at the far end
	e.fog_depth_begin = v.fog_near
	e.fog_depth_end = v.fog_far
	moon.light_color = v.moon
	moon.light_energy = float(v.moon_e) * lerpf(1.0, _air.moon, w) + _flash * 2.6
	moon.rotation_degrees.y = v.key_yaw
	rim.light_color = (v.rim as Color).lerp(_accent, 0.5 * w).lerp(Color(0.62, 0.7, 0.9), 0.75 * _hushed)
	rim.light_energy = v.rim_e
	for k: String in ["zenith", "horizon", "glow_a", "glow_b"]:
		var c: Color = v[k]
		_sky_mat.set_shader_parameter(k, c.lerp(_accent * c.v, 0.45 * w) if k.begins_with("glow") else c)
	_fog_mat.set_shader_parameter("density", float(v.haze) * lerpf(1.0, _air.haze, w))
	_fog_mat.set_shader_parameter("color", (v.haze_c as Color).lerp(_accent, 0.35 * w))
	_fog_mat.set_shader_parameter("glow", v.haze_e)
	_fog_mat.set_shader_parameter("rain", float(_air.rain) if _cine.is_empty() else maxf(float(_cine.rain), 0.0))
	_fog_mat.set_shader_parameter("clear", float(_air.clear) if _cine.is_empty() else 0.0)

## How far the district rules the picture in the current mood.
func _air_weight() -> float:
	if not _cine.is_empty():
		return _cine.district
	return {"title": 0.5, "play": 1.0, "chase": 0.7, "boss": 0.15}.get(_place, 1.0)

func _thunder() -> void:
	var g := get_node_or_null("/root/G")
	var sfx := get_node_or_null("/root/Sfx")
	if sfx and sfx.has_method("thunder") and (g == null or g.get("state") != "pause"):
		# a bright bolt is a close bolt, and close thunder comes sooner
		sfx.call("thunder", lerpf(2.4, 0.5, _bolt_power))

func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	var dirty := false
	var calm := gentle()
	if typeof(_cine.get("subject")) == TYPE_OBJECT and not is_instance_valid(_cine["subject"]):
		_cine.erase("subject")
	if _blend < 1.0:
		_blend = minf(1.0, _blend + real / _blend_time)
		var target := _target
		var k := smoothstep(0.0, 1.0, _blend)
		for key: String in target:
			_values[key] = lerp(_from[key], target[key], k) if _blend < 1.0 else target[key]
		dirty = true
	# distant lightning: two quick pulses
	if _cine.is_empty() or _cine.get("lightning", false):
		_bolt_wait -= real
	if _bolt_wait <= 0.0:
		_bolt_wait = randf_range(9.0, 24.0)
		_bolt_t = 0.0
		_bolt_power = randf_range(0.35, 1.0)
		_thunder()
	if _bolt_t >= 0.0:
		_bolt_t += real
		if calm:
			_flash = 0.16 * sin(minf(_bolt_t / 1.6, 1.0) * PI) # one slow glow on the horizon
		else:
			_flash = maxf(exp(-_bolt_t * 7.0) * smoothstep(0.0, 0.03, _bolt_t), 0.75 * exp(-maxf(_bolt_t - 0.2, 0.0) * 6.0) * smoothstep(0.17, 0.2, _bolt_t)) # strike, second stroke, afterglow
		_flash *= _bolt_power
		if _bolt_t > (1.6 if calm else 0.9):
			_bolt_t = -1.0
			_flash = 0.0
		_sky_mat.set_shader_parameter("flash", _flash)
		dirty = true
	if absf(fight - _hushed) > 0.04 or (fight != _hushed and (fight == 0.0 or fight == 1.0)):
		_hushed = fight
		floods.call("hush", _hushed)
		dirty = true
	if dirty:
		_apply()

	_speed = lerpf(_speed, _speed_target, 1.0 - exp(-6.0 * real))
	_damage = maxf(0.0, _damage - real * (0.35 if calm else 1.8))
	var over: float = _values.overclock
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	if player is Object and is_instance_valid(player) and player.get("overclock") == true:
		over = 1.0
	if not _cine.is_empty():
		over = 0.0
	var on := over > 0.99 or (_overclock and _cine.is_empty())
	if on and not _was_over and not calm:
		_kick = 1.0
	_was_over = on
	_kick = maxf(0.0, _kick - real / KICK)
	_post.set_shader_parameter("kick", _kick * _kick * (3.0 - 2.0 * _kick))
	_over = move_toward(_over, over, real * (0.8 if calm else (60.0 if over > _over else 2.5)))
	over = _over
	_post.set_shader_parameter("strobe", 0.0 if calm else 1.0)
	police.set("strobe", not calm)
	var boosting: bool = player is Object and is_instance_valid(player) and player.get("boosting") == true
	_boost = move_toward(_boost, 1.0 if boosting else 0.0, real * 4.0)
	_post.set_shader_parameter("boost", _boost)
	_post.set_shader_parameter("speed", _speed)
	_post.set_shader_parameter("smear", lerpf(1.0, 0.33, fight)) # with enemies about their blows must be read
	_post.set_shader_parameter("overclock", over)
	_post.set_shader_parameter("chase", _values.chase)
	police.set("strength", _values.chase)
	rain.call("freeze", over)
	_city_once()
	_boot()
	_grade(real, over, cam_position())
	_punch = maxf(0.0, _punch - real * 14.0)
	_post.set_shader_parameter("punch", minf(_punch, 1.0))
	_sense_fight(real)
	_focus()
	_spot_hero()
	_post.set_shader_parameter("vignette", _values.vignette)
	if _hero and is_instance_valid(_hero):
		_hero.call("set_overclock", over, _kick)
		_hero.call("set_heat", clampf((float(_values.protect) - 0.5) / 0.4, 0.0, 1.0))
		_edge_him()
	_post.set_shader_parameter("damage", _damage)

	var cam := get_viewport().get_camera_3d()
	if cam:
		var p := cam.global_position
		_fog_mat.set_shader_parameter("eye", p)
		_fog_volume.global_position = Vector3(snappedf(p.x, 2.0), 10.0, snappedf(p.z, 2.0))

## Once the city exists: cap over-bright materials and add the sign shafts.
func _city_once() -> void:
	var g := get_node_or_null("/root/G")
	var city: Variant = g.get("city") if g else null
	if _city_done or not (city is Node and is_instance_valid(city)) or (city as Node).get_child_count() == 0 or half_built(city):
		return
	_city_done = true
	(load("res://look/city_pass.gd") as GDScript).call("run", city)
	_pieces.assign((load("res://look/city_pass.gd") as GDScript).call("drain_pieces", city))
	street.call("adopt", city)
	floods.call("adopt", city)
	# the lamps streak in the water as the signs do
	var bright: Array = ((load("res://look/city_pass.gd") as GDScript).get("signs") as Array).duplicate()
	for spot: SpotLight3D in floods.spots:
		bright.append([spot.global_position, spot.light_color, 0.6])
	_mirror.call("adopt", bright)
	apply_quality()

## On a start with a window the city is laid over many pictures: streets first, the parks handed over last. Swept in
## between, it had no hover lamps, no signs for the wet floor and hardly a lamp from its neon.
static func half_built(city: Node) -> bool:
	return city.has_node("CityBlocks") and not city.has_node("SkateParks")

## Shader warm-up, behind the loading screen and without help from outside: the first frame with a rider
## and a camera draws every effect, tier-dependent pass and mood-bound light this folder owns; the frame
## the game says it is ready, whatever smoke is left over is swept away.
func _boot() -> void:
	if _booted:
		return
	var scene := get_tree().current_scene
	var cam := get_viewport().get_camera_3d()
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	if scene == null or cam == null or not (player is Node3D and is_instance_valid(player)):
		return
	if not _warmed:
		_warmed = true
		var at := cam.global_position - cam.global_basis.z * 7.0
		for kind in VFX.KINDS:
			VFX.burst(at, kind)
		VFX.strike(at, Vector3.UP)
		for child in get_children():
			if child.has_method("warm"):
				child.call("warm", at)
		_embers.emitting = true
	if scene.get("ready_to_play") == true:
		_booted = true
		VFX.clear()
		_embers.restart()
		_embers.emitting = _place == "boss"
		for child in get_children():
			if child.has_method("cool"):
				child.call("cool")

## In a brawl the floor shines behind him: his own thin edge (hero_light.gd sets it anew every frame) goes warm and
## stronger, so his outline holds. The gang have their back lights (characters.gd).
func _edge_him() -> void:
	var k: float = _mirror.get("fight_dim")
	if k <= 0.0 or not _cine.is_empty() or _hero == null or not is_instance_valid(_hero):
		return
	var edge := _hero.get("_edge") as ShaderMaterial
	edge.set_shader_parameter("color", (edge.get_shader_parameter("color") as Color).lerp(Color(1.0, 0.86, 0.62), 0.6 * k))
	edge.set_shader_parameter("around", maxf(float(edge.get_shader_parameter("around")), k))
	edge.set_shader_parameter("strength", float(edge.get_shader_parameter("strength")) + 0.7 * k)

## Living enemies close to the rider. In within a third of a second, out over two, so it never flickers.
func _sense_fight(real: float) -> void:
	_fight_wait -= real
	if _fight_wait <= 0.0:
		_fight_wait = 0.2
		var g := get_node_or_null("/root/G")
		var player: Variant = g.get("player") if g else null
		var scene := get_tree().current_scene
		var crowd: Variant = scene.get("crowd") if scene else null
		_fight_on = false
		if player is Node3D and is_instance_valid(player) and crowd is Node and is_instance_valid(crowd):
			_fight_on = fighting((player as Node3D).global_position, crowd.get("actors"))
	fight = move_toward(fight, 1.0 if _fight_on else 0.0, real * (3.0 if _fight_on else 0.5))

static func fighting(at: Vector3, actors: Array) -> bool:
	for n: Variant in actors:
		if is_instance_valid(n) and n is Node3D and not str(n.get("kind")).begins_with("ped") and float(n.get("hp")) > 0.0 and (n as Node3D).global_position.distance_to(at) < FIGHT_RANGE:
			return true
	return false

## Where the rider stands on screen, so the grade can dodge him up and hold the city down.
func _spot_hero() -> void:
	var cam := get_viewport().get_camera_3d()
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	if not _cine.is_empty(): # the picture is built around whoever the scene is about, or nobody
		player = _cine.get("subject")
	var out := Vector4.ZERO
	if cam and player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree():
		var at := (player as Node3D).get_global_transform_interpolated().origin + Vector3(0.0, 0.95, 0.0)
		if not cam.is_position_behind(at):
			var size := get_viewport().get_visible_rect().size
			var p := cam.unproject_position(at) / size
			var reach := 1.15 / maxf(cam.global_position.distance_to(at), 0.8) / tan(deg_to_rad(cam.fov) * 0.5) * 0.5
			out = Vector4(p.x, p.y, clampf(reach, 0.04, 0.45), size.x / size.y)
	_post.set_shader_parameter("hero", out)
	if cam and (_speed > 0.5 or _kick > 0.0): # only then is anything smeared
		var seen: Array = [player] if player is Node3D and is_instance_valid(player) else []
		seen.append_array(_people.get("near_people"))
		_post.set_shader_parameter("people", _people.call("boxes", cam, seen, get_viewport().get_visible_rect().size))
	_post.set_shader_parameter("protect", _values.protect)
	_cut_away(cam, g)

## The last resort, after the camera has done what it can: only while solid geometry really hides the
## rider for a moment, a small dithered hole opens around him. People in front of him thin out at once.
func _cut_away(cam: Camera3D, g: Node) -> void:
	if cam == null or _cutaway.is_empty():
		return
	var a := Vector4.ZERO
	var player: Variant = g.get("player") if g else null
	var real := get_process_delta_time() / maxf(Engine.time_scale, 0.01)
	if player is Node3D and is_instance_valid(player) and (player as Node3D).is_inside_tree() and g.get("state") == "play" and _cine.is_empty():
		var at := (player as Node3D).get_global_transform_interpolated().origin
		var p := cam.global_transform.affine_inverse() * (at + Vector3(0.0, 0.95, 0.0))
		# the camera knows the thin things no collider stands for (struts, posts) and has already stepped aside for them
		var scene := get_tree().current_scene
		var rig: Variant = scene.get("rig") if scene else null
		var post: bool = rig is Node and is_instance_valid(rig) and rig.get("post_cover") == true
		_hidden_for = _hidden_for + real if post or hides(cam.global_position, at) else 0.0
		_hidden = move_toward(_hidden, 1.0 if _hidden_for > (0.05 if post else 0.12) else 0.0, real * (8.0 if post else 5.0))
		a = Vector4(p.x, p.y, p.z, HOLE * _hidden)
	else:
		_hidden = 0.0
	for w in _cutaway:
		var m := w.get_ref() as ShaderMaterial
		if m:
			m.set_shader_parameter("sight_a", a)
			m.set_shader_parameter("sight_people", 0.8 if a.z < 0.0 else 0.0)

## True when both his head and his middle are behind something solid.
func hides(eye: Vector3, at: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	for up: float in [1.55, 0.9]:
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * up, 1)).is_empty():
			return false
	return true

## Soft depth of field, only where nobody is steering: title, photo mode and cinematic shots.
func _focus() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var g := get_node_or_null("/root/G")
	var scene := get_tree().current_scene
	var rig: Variant = scene.get("rig") if scene else null
	var menus: Variant = scene.get("menus") if scene else null
	var want: bool = g != null and g.get("state") == "title"
	if rig is Node and is_instance_valid(rig):
		var modes: Dictionary = (rig as Node).get_script().get_script_constant_map().get("Mode", {})
		want = want or rig.get("mode") == modes.get("CINEMATIC", -1)
	if menus is Node and is_instance_valid(menus):
		var photo: Variant = menus.get("photo")
		want = want or (photo is Node and photo.has_method("active") and photo.active())
	want = want or not _cine.is_empty()
	if _dof_cam != null and (not want or _dof_cam != cam):
		if is_instance_valid(_dof_cam) and _dof_cam.attributes == _dof:
			_dof_cam.attributes = null
		_dof_cam = null
	if want:
		_dof_cam = cam
		if _dof == null:
			_dof = CameraAttributesPractical.new()
			_dof.dof_blur_far_enabled = true
		var focus := 9.0
		var player: Variant = g.get("player") if g else null
		if player is Node3D and is_instance_valid(player):
			focus = cam.global_position.distance_to((player as Node3D).global_position)
		_dof.dof_blur_far_distance = focus + 45.0 # the shopfronts behind him are part of the picture; only the far skyline softens
		_dof.dof_blur_far_transition = 140.0
		_dof.dof_blur_amount = 0.018
		_dof.dof_blur_near_enabled = false
		if not _cine.is_empty():
			var who: Variant = _cine.get("subject")
			if who is Vector3:
				focus = cam.global_position.distance_to(who)
			elif who is Node3D and is_instance_valid(who):
				focus = cam.global_position.distance_to((who as Node3D).global_position + Vector3.UP)
			if float(_cine.get("focus", 0.0)) > 0.0:
				focus = _cine.focus
			if _cine.has("blur"): # a real lens: the depth of the sharp zone grows with the distance
				_dof.dof_blur_amount = _cine.blur
				_dof.dof_blur_far_distance = focus * 1.25 + 0.3
				_dof.dof_blur_far_transition = focus * 1.5 + 2.0
				_dof.dof_blur_near_enabled = focus > 1.2
				_dof.dof_blur_near_distance = focus * 0.7
				_dof.dof_blur_near_transition = focus * 0.4
		cam.attributes = _dof

func cam_position() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else Vector3.ZERO

## Ease the colour script towards the district under the camera; mission beats override it.
func _grade(real: float, over: float, at: Vector3) -> void:
	var g := get_node_or_null("/root/G")
	var city: Variant = g.get("city") if g else null
	_district_wait -= real
	if _district_wait <= 0.0 and city is Object and is_instance_valid(city) and city.has_method("district_at"):
		_district_wait = 0.4
		_district = city.call("district_at", at)
	var grade: Array = DISTRICT_GRADES.get(_district, DISTRICT_GRADES["Diamond Plaza"])
	var weight: float = {"title": 0.6, "play": 1.0, "chase": 0.45, "boss": 0.3}.get(_place, 1.0)
	if not _cine.is_empty():
		weight = _cine.district
	var k := 1.0 - exp(-1.6 * real)
	_shadow_tone = _shadow_tone.lerp(Color.WHITE.lerp(grade[0], weight), k)
	_high_tone = _high_tone.lerp(Color.WHITE.lerp(grade[1], weight), k)
	var accent: Color = grade[2]
	var air: Dictionary = DISTRICT_AIR.get(_district, DISTRICT_AIR["Diamond Plaza"])
	if absf(accent.r - _accent.r) + absf(accent.g - _accent.g) + absf(accent.b - _accent.b) + absf(float(air.haze) - float(_air.haze)) > 0.004:
		_accent = _accent.lerp(accent, k)
		for key: String in air:
			_air[key] = lerpf(_air[key], air[key], k)
		_apply()
		if _cine.is_empty() or float(_cine.rain) < 0.0:
			rain.call("set_heavy", _air.rain)
		var hero := get_tree().root.find_child("HeroLight", true, false) if _hero == null else _hero
		if hero and is_instance_valid(hero):
			_hero = hero
			hero.call("set_accent", _accent)
			hero.call("set_pieces", _pieces)
	_post.set_shader_parameter("shadow_tone", Vector3(_shadow_tone.r, _shadow_tone.g, _shadow_tone.b))
	_post.set_shader_parameter("high_tone", Vector3(_high_tone.r, _high_tone.g, _high_tone.b))
	# embers drift up through the boss fight
	_embers.emitting = _place == "boss" or not _booted or bool(_cine.get("embers", false))
	if _embers.emitting:
		var cam := get_viewport().get_camera_3d()
		if cam:
			_embers.global_position = at - cam.global_basis.z * 9.0 + Vector3(0.0, -2.2, 0.0)

func _make_embers() -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(12.0, 1.0, 12.0)
	pm.direction = Vector3.UP
	pm.spread = 35.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.8
	pm.gravity = Vector3(0.25, 0.35, 0.1)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.4
	pm.turbulence_noise_scale = 2.0
	pm.color = Color(1.0, 0.42, 0.1, 0.9)
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.set_color(fade.get_point_count() - 1, Color(1, 0.3, 0.2, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	pm.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(0.034, 0.085)
	q.material = light("streak", {"energy": 4.0, "near_fade": 4.0})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = 150 # a few to say the place burns; more were a haze of red over the warnings
	p.lifetime = 3.5
	p.preprocess = 2.0
	p.emitting = false
	p.local_coords = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-20, -6, -20), Vector3(40, 20, 40))
	add_child(p)
	return p
