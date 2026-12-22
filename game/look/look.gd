class_name Look
extends Node3D
## The wet neon night: material library, sky, lights, fog, rain, moods and the post pass.
## Add one Look node to the world; Look.mat()/neon()/poster()/hero_light() are static and work without it.

const SHADERS := "res://look/shaders/"
const TEX := "res://assets/tex/look/"
const MATERIAL_IDS: PackedStringArray = ["asphalt_wet", "concrete", "concrete_dark", "metal_dark", "chrome", "plaza_tile", "brick", "container_blue", "container_rust", "facade_a", "facade_b", "facade_c", "facade_d", "glass", "gold", "neon_blue", "neon_magenta", "neon_amber", "neon_teal", "neon_red", "neon_white", "rail_metal", "ramp_ply", "ramp_steel", "water", "hazard", "curb"]
const NEON_COLORS: Dictionary = {"neon_blue": Color("19b5ff"), "neon_magenta": Color("ff2e88"), "neon_amber": Color("ffb020"), "neon_teal": Color("19ffd0"), "neon_red": Color("ff2430"), "neon_white": Color("e6f0ff")}

const MOODS: Dictionary = {
	"title": {
		"key_yaw": -38.0, "exposure": 1.08, "ambient": 0.86, "amb_c": Color(0.4, 0.34, 0.46), "glow": 0.85, "saturation": 1.12, "contrast": 1.08,
		"moon": Color(0.66, 0.66, 0.88), "moon_e": 0.6, "rim": Color(1.0, 0.36, 0.55), "rim_e": 0.45,
		"zenith": Color(0.024, 0.02, 0.045), "horizon": Color(0.14, 0.085, 0.17), "glow_a": Color(0.75, 0.14, 0.45), "glow_b": Color(0.16, 0.36, 0.68),
		"fog": Color(0.13, 0.11, 0.27), "fog_d": 0.0072, "haze": 0.022, "haze_c": Color(0.66, 0.56, 0.74), "haze_e": Color(0.11, 0.05, 0.13),
		"overclock": 0.0, "chase": 0.0, "vignette": 0.6},
	"play": {
		"key_yaw": -38.0, "exposure": 1.32, "ambient": 1.18, "amb_c": Color(0.44, 0.42, 0.47), "glow": 0.65, "saturation": 1.1, "contrast": 1.05,
		"moon": Color(0.74, 0.78, 0.94), "moon_e": 0.7, "rim": Color(1.0, 0.56, 0.36), "rim_e": 0.4,
		"zenith": Color(0.026, 0.032, 0.06), "horizon": Color(0.13, 0.11, 0.18), "glow_a": Color(0.62, 0.2, 0.4), "glow_b": Color(0.18, 0.4, 0.62),
		"fog": Color(0.085, 0.14, 0.27), "fog_d": 0.0058, "haze": 0.015, "haze_c": Color(0.66, 0.64, 0.74), "haze_e": Color(0.06, 0.05, 0.08),
		"overclock": 0.0, "chase": 0.0, "vignette": 0.42},
	"overclock": {
		"key_yaw": -38.0, "exposure": 1.28, "ambient": 1.18, "amb_c": Color(0.28, 0.45, 0.58), "glow": 1.0, "saturation": 0.9, "contrast": 1.14,
		"moon": Color(0.35, 0.8, 1.0), "moon_e": 1.0, "rim": Color(0.1, 0.71, 1.0), "rim_e": 0.6,
		"zenith": Color(0.004, 0.018, 0.05), "horizon": Color(0.02, 0.12, 0.2), "glow_a": Color(0.05, 0.45, 0.75), "glow_b": Color(0.05, 0.55, 0.9),
		"fog": Color(0.04, 0.2, 0.32), "fog_d": 0.0075, "haze": 0.02, "haze_c": Color(0.4, 0.75, 1.0), "haze_e": Color(0.0, 0.1, 0.18),
		"overclock": 1.0, "chase": 0.0, "vignette": 0.65},
	"chase": {
		"key_yaw": -38.0, "exposure": 1.32, "ambient": 1.18, "amb_c": Color(0.43, 0.41, 0.46), "glow": 0.7, "saturation": 1.08, "contrast": 1.08,
		"moon": Color(0.72, 0.74, 0.9), "moon_e": 0.65, "rim": Color(0.9, 0.3, 0.3), "rim_e": 0.3,
		"zenith": Color(0.022, 0.024, 0.052), "horizon": Color(0.12, 0.08, 0.15), "glow_a": Color(0.7, 0.1, 0.14), "glow_b": Color(0.1, 0.2, 0.75),
		"fog": Color(0.09, 0.11, 0.24), "fog_d": 0.0062, "haze": 0.018, "haze_c": Color(0.62, 0.6, 0.72), "haze_e": Color(0.045, 0.03, 0.06),
		"overclock": 0.0, "chase": 1.0, "vignette": 0.5},
	"boss": {
		"key_yaw": -105.0, "exposure": 1.53, "ambient": 1.30, "amb_c": Color(0.42, 0.43, 0.48), "glow": 0.45, "saturation": 1.02, "contrast": 1.06,
		"moon": Color(1.0, 0.56, 0.5), "moon_e": 0.55, "rim": Color(1.0, 0.76, 0.36), "rim_e": 0.55,
		"zenith": Color(0.02, 0.008, 0.022), "horizon": Color(0.09, 0.04, 0.08), "glow_a": Color(0.75, 0.05, 0.1), "glow_b": Color(0.6, 0.38, 0.06),
		"fog": Color(0.08, 0.08, 0.14), "fog_d": 0.0048, "haze": 0.009, "haze_c": Color(0.58, 0.57, 0.66), "haze_e": Color(0.012, 0.008, 0.012),
		"overclock": 0.0, "chase": 0.0, "vignette": 0.62},
}

## Split-tone per district: [darks multiplier, lights multiplier, accent for fog, fill and rim].
const DISTRICT_GRADES: Dictionary = {
	"Diamond Plaza": [Color(0.84, 1.03, 1.14), Color(1.13, 1.0, 0.85), Color(0.2, 0.62, 0.8)],
	"Neon Row": [Color(1.12, 0.88, 1.08), Color(0.94, 1.09, 0.93), Color(0.85, 0.22, 0.55)],
	"The Cut": [Color(0.82, 1.07, 1.06), Color(1.16, 1.0, 0.76), Color(0.1, 0.62, 0.55)],
	"Razorback Yard": [Color(1.12, 0.9, 1.0), Color(1.12, 0.94, 0.92), Color(0.75, 0.16, 0.38)],
	"Chrome Heights": [Color(0.88, 0.93, 1.13), Color(1.16, 1.03, 0.76), Color(0.85, 0.6, 0.22)],
}

static var _punch := 0.0
static var _cache: Dictionary = {}
static var _textures: Dictionary = {}

var mood := "play"
var _requested := "play"
var _boss := false
var police: Node3D
var _city_done := false
var _embers: GPUParticles3D
var _shadow_tone := Color.WHITE
var _high_tone := Color.WHITE
var _accent := Color(0.2, 0.62, 0.8)
var _district := "Diamond Plaza"
var _district_wait := 0.0
var _dof: CameraAttributesPractical
var environment: Environment
var moon: DirectionalLight3D
var rim: DirectionalLight3D
var rain: Node3D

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
var _healing := false
var _hp := -1.0
var _bolt_wait := 7.0
var _bolt_t := -1.0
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

static func shader_mat(shader: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHADERS + shader + ".gdshader")
	m.set_shader_parameter("noise_tex", texture("noise.png"))
	m.set_shader_parameter("soft_tex", texture("soft_n.png"))
	if shader == "slab" or shader == "asphalt":
		m.set_shader_parameter("detail_tex", texture("detail.png"))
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
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			return g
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
		var m := ShaderMaterial.new()
		m.shader = load(SHADERS + "hero_edge.gdshader")
		m.set_shader_parameter("color", color)
		m.set_shader_parameter("strength", 0.1)
		_cache[key] = m
	return _cache[key]

## One hard frame of contrast for a landed blow.
static func impact(amount := 1.0) -> void:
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
	add_child((load("res://look/characters.gd") as GDScript).new())
	_embers = _make_embers()
	_values = MOODS[mood].duplicate()
	apply_quality()
	_apply()

func set_mood(name: String, seconds := 1.2) -> void:
	if not MOODS.has(name):
		return
	_requested = name
	_change(name, seconds)

## A live boss health bar overrides the everyday moods until it goes away.
func _on_boss(_title: String, fraction: float) -> void:
	_boss = fraction > 0.0
	_change(_requested, 1.5)

func _change(name: String, seconds: float) -> void:
	if _boss and (name == "play" or name == "chase"):
		name = "boss"
	if name == mood:
		return
	mood = name
	if environment == null:
		return
	_from = _values.duplicate()
	_blend = 0.0
	_blend_time = maxf(seconds, 0.001)

## 0..1 fraction of top speed; drives radial blur and aberration.
func set_speed(v: float) -> void:
	_speed_target = clampf(v, 0.0, 1.0)

func flash_damage(amount := 0.7) -> void:
	# health regeneration also reports hp_changed; a heal must not pulse red
	if _healing:
		_healing = false
		return
	_damage = clampf(maxf(_damage, amount), 0.0, 1.0)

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
	e.ssr_enabled = _quality >= 1
	e.ssr_max_steps = 64 if _quality == 2 else 28
	e.ssao_enabled = _quality >= 1
	e.ssil_enabled = _quality == 2
	# High: real bounce light from lamps, windows and neon. Lower tiers keep the district-tinted ambient.
	e.sdfgi_enabled = _quality == 2
	moon.light_angular_distance = 1.4 if _quality == 2 else 0.0
	RenderingServer.gi_set_use_half_resolution(true)
	RenderingServer.environment_set_sdfgi_ray_count(RenderingServer.ENV_SDFGI_RAY_COUNT_32)
	RenderingServer.environment_set_sdfgi_frames_to_converge(RenderingServer.ENV_SDFGI_CONVERGE_IN_20_FRAMES)
	RenderingServer.environment_set_sdfgi_frames_to_update_light(RenderingServer.ENV_SDFGI_UPDATE_LIGHT_IN_8_FRAMES)
	e.volumetric_fog_enabled = _quality >= 1
	_fog_volume.visible = _quality >= 1
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if _quality == 2 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	moon.directional_shadow_max_distance = [50.0, 80.0, 110.0][_quality]
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM if _quality == 2 else RenderingServer.ENV_SSAO_QUALITY_LOW, true, 0.5, 2, 50.0, 300.0)
	RenderingServer.environment_set_ssr_half_size(_quality < 2)
	RenderingServer.environment_set_volumetric_fog_volume_size(96 if _quality == 2 else 64, 64)
	rain.call("apply_quality", _quality)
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
	e.glow_hdr_scale = 1.4
	e.glow_bloom = 0.01
	e.set("glow_levels/1", 0.0)
	e.set("glow_levels/2", 0.8)
	e.set("glow_levels/3", 0.7)
	e.set("glow_levels/4", 0.5)
	e.set("glow_levels/5", 0.35)
	e.set("glow_levels/6", 0.15)
	e.ssr_fade_in = 0.18
	e.ssr_fade_out = 2.5
	e.ssr_depth_tolerance = 0.5 # fewer holes crawling across the big wet floors
	e.sdfgi_cascades = 4
	e.sdfgi_min_cell_size = 0.3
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
	e.tonemap_exposure = v.exposure
	e.ambient_light_energy = float(v.ambient) + _flash * 1.4
	e.ambient_light_color = (v.amb_c as Color).lerp(_accent, 0.22)
	e.glow_intensity = v.glow
	e.adjustment_saturation = v.saturation
	e.adjustment_contrast = v.contrast
	e.fog_light_color = (v.fog as Color).lerp(_accent * 0.28, 0.35).lerp(Color(0.55, 0.65, 1.0), minf(_flash, 1.0) * 0.5)
	e.fog_density = clampf(float(v.fog_d) * 95.0, 0.0, 0.9) # depth fog: opacity at the far end
	moon.light_color = v.moon
	moon.light_energy = float(v.moon_e) + _flash * 5.0
	moon.rotation_degrees.y = v.key_yaw
	rim.light_color = v.rim
	rim.light_energy = v.rim_e
	for k: String in ["zenith", "horizon", "glow_a", "glow_b"]:
		_sky_mat.set_shader_parameter(k, v[k])
	_fog_mat.set_shader_parameter("density", v.haze)
	_fog_mat.set_shader_parameter("color", v.haze_c)
	_fog_mat.set_shader_parameter("glow", v.haze_e)

func _process(delta: float) -> void:
	var real := delta / maxf(Engine.time_scale, 0.01)
	var dirty := false
	if _blend < 1.0:
		_blend = minf(1.0, _blend + real / _blend_time)
		var target: Dictionary = MOODS[mood]
		var k := smoothstep(0.0, 1.0, _blend)
		for key: String in target:
			_values[key] = lerp(_from[key], target[key], k)
		dirty = true
	# distant lightning: two quick pulses
	_bolt_wait -= real
	if _bolt_wait <= 0.0:
		_bolt_wait = randf_range(8.0, 19.0)
		_bolt_t = 0.0
	if _bolt_t >= 0.0:
		_bolt_t += real
		_flash = maxf(0.0, 1.0 - _bolt_t * 5.0) + 0.8 * maxf(0.0, 1.0 - absf(_bolt_t - 0.28) * 9.0)
		if _bolt_t > 0.45:
			_bolt_t = -1.0
			_flash = 0.0
		_sky_mat.set_shader_parameter("flash", _flash)
		dirty = true
	if dirty:
		_apply()

	_speed = lerpf(_speed, _speed_target, 1.0 - exp(-6.0 * real))
	_damage = maxf(0.0, _damage - real * 1.8)
	var over: float = _values.overclock
	var g := get_node_or_null("/root/G")
	var player: Variant = g.get("player") if g else null
	if player is Object and is_instance_valid(player) and player.get("overclock") == true:
		over = 1.0
	var boosting: bool = player is Object and is_instance_valid(player) and player.get("boosting") == true
	_boost = move_toward(_boost, 1.0 if boosting else 0.0, real * 4.0)
	_post.set_shader_parameter("boost", _boost)
	_post.set_shader_parameter("speed", _speed)
	_post.set_shader_parameter("overclock", over)
	_post.set_shader_parameter("chase", _values.chase)
	police.set("strength", _values.chase)
	rain.call("freeze", over)
	_city_once()
	_grade(real, over, cam_position())
	_punch = maxf(0.0, _punch - real * 14.0)
	_post.set_shader_parameter("punch", minf(_punch, 1.0))
	_focus()
	_post.set_shader_parameter("vignette", _values.vignette)
	_post.set_shader_parameter("damage", _damage)

	var cam := get_viewport().get_camera_3d()
	if cam:
		var p := cam.global_position
		_fog_volume.global_position = Vector3(snappedf(p.x, 2.0), 10.0, snappedf(p.z, 2.0))

## Once the city exists: cap over-bright materials and add the sign shafts.
func _city_once() -> void:
	var g := get_node_or_null("/root/G")
	var city: Variant = g.get("city") if g else null
	if _city_done or not (city is Node and is_instance_valid(city)) or (city as Node).get_child_count() == 0:
		return
	_city_done = true
	(load("res://look/city_pass.gd") as GDScript).call("run", city)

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
	if want == (cam.attributes != null and cam.attributes == _dof) and not want:
		return
	if want:
		if _dof == null:
			_dof = CameraAttributesPractical.new()
			_dof.dof_blur_far_enabled = true
			_dof.dof_blur_amount = 0.055
		var focus := 9.0
		var player: Variant = g.get("player") if g else null
		if player is Node3D and is_instance_valid(player):
			focus = cam.global_position.distance_to((player as Node3D).global_position)
		_dof.dof_blur_far_distance = focus + 7.0
		_dof.dof_blur_far_transition = 18.0
		cam.attributes = _dof
	else:
		cam.attributes = null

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
	var weight: float = {"title": 0.6, "play": 1.0, "chase": 0.45, "boss": 0.3, "overclock": 0.0}.get(mood, 1.0)
	weight *= 1.0 - over
	var k := 1.0 - exp(-1.6 * real)
	_shadow_tone = _shadow_tone.lerp(Color.WHITE.lerp(grade[0], weight), k)
	_high_tone = _high_tone.lerp(Color.WHITE.lerp(grade[1], weight), k)
	var accent: Color = grade[2]
	if not accent.is_equal_approx(_accent):
		_accent = _accent.lerp(accent, k)
		_apply()
	_post.set_shader_parameter("shadow_tone", Vector3(_shadow_tone.r, _shadow_tone.g, _shadow_tone.b))
	_post.set_shader_parameter("high_tone", Vector3(_high_tone.r, _high_tone.g, _high_tone.b))
	# embers drift up through the boss fight
	_embers.emitting = mood == "boss"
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
	q.material = shader_mat("streak", {"energy": 6.0, "near_fade": 2.0})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = 260
	p.lifetime = 3.5
	p.preprocess = 2.0
	p.emitting = false
	p.local_coords = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-20, -6, -20), Vector3(40, 20, 40))
	add_child(p)
	return p
