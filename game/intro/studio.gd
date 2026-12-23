class_name StudioLogo
extends Control
## The company's own opening, as before a film in a cinema: the logo as a thing of steel and glass, in the rain. 7 seconds.
## Alone: run intro/studio.tscn, or add one of these and call play(); it plays its sound, says `finished` and stays black.
## In a film: set `alone` to false and call pose(t) every frame. It has a world of its own and touches nothing outside it.
## Every length is in beats of 2/3 s, because the score of the director's cut runs under it (tools/make_intro_score.py).

signal finished

const Kit := preload("res://ui/ui_kit.gd")
const Shape := preload("res://intro/logo_shape.gd")
const LOGO: Texture2D = preload("res://assets/tex/logo.png")
const GLASS: Shader = preload("res://intro/studio.gdshader")
const WATER: Shader = preload("res://intro/water.gdshader")
const SHEEN: Shader = preload("res://intro/sheen.gdshader")
const SOUND := "res://assets/music/intro_director.ogg"
const BEAT := 60.0 / 90.0
const WAKES := 2.0 ## the lamp in the S comes on
const PARTS := 4.0 ## both halves are seen, apart
const LOCK := 6.0 ## and hit each other
const WORDS_AT := 7.5
const DARK := 10.0 ## the lamp goes out, down to one point
const LENGTH := 11.0
const NAME: PackedStringArray = ["ShoeMoney ", "BIG AI", " Productions"] ## exact, all three together
const STILL_FOR := 0.05 ## seconds they stand a hand apart before they touch
const STEEL := 1.1 ## metres the frame is thick; the logo is 9.6 wide
const RIM := 0.085 ## how wide the white line round the S is
const UNSEEN := 2 ## pictures of its own it must have drawn before anybody sees one
const FIELD: Array[Vector2] = [Vector2(196, 428), Vector2(321, 268), Vector2(895, 332), Vector2(940, 430), Vector2(622, 826)]

var alone := true
var calm := false ## reduced flashes
var still := false ## reduced motion
var t := 0.0
var playing := false
var _view := SubViewport.new()
var _picture := TextureRect.new()
var _since := 0 ## how many pictures the engine had drawn when we came up
var _cam := Camera3D.new()
var _steel := Node3D.new()
var _letter := Node3D.new()
var _glass := ShaderMaterial.new()
var _white := StandardMaterial3D.new()
var _air := StandardMaterial3D.new()
var _worn := StandardMaterial3D.new()
var _field := StandardMaterial3D.new()
var _words: Array[MeshInstance3D] = []
var _key := SpotLight3D.new()
var _edge := SpotLight3D.new()
var _heart := OmniLight3D.new()
var _drops := MultiMeshInstance3D.new()
var _spots: Array[Transform3D] = [] ## where they stand
var _off: PackedVector3Array = [] ## and how they leave
var _slide: Dictionary = {} ## the ones that cannot wait: index -> [when, how fast]
var _wet := ShaderMaterial.new()
var _sheen := ShaderMaterial.new()
var _shine := ShaderMaterial.new()
var _behind := SpotLight3D.new()
var _rain: GPUParticles3D
var _water: GPUParticles3D
var _fire: GPUParticles3D
var _env := Environment.new()
var _noise := FastNoiseLite.new()
var _hit := false
var _sound: AudioStreamPlayer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_noise.frequency = 0.4
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	_picture.texture = _view.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	_build()
	_cover()
	visibility_changed.connect(_cover)
	pose(0.0)
	if alone and (get_tree().current_scene == self or get_parent() == get_tree().root):
		play()


## The first picture of a view is whatever lay in the card's memory before it. So we come up black, the view draws
## although nobody sees it, and pose() takes the black away.
func _cover() -> void:
	_picture.visible = false
	_since = Engine.get_frames_drawn()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED


func play() -> void:
	t = 0.0
	playing = true
	_cover()
	if ResourceLoader.exists(SOUND):
		_sound = AudioStreamPlayer.new()
		_sound.stream = load(SOUND)
		add_child(_sound)
		_sound.play()


func _process(delta: float) -> void:
	if not playing:
		return
	pose(t + delta)
	if _sound:
		_sound.volume_db = lerpf(0.0, -60.0, smoothstep((LENGTH - 0.4) * BEAT, LENGTH * BEAT, t))
	if t >= LENGTH * BEAT:
		playing = false
		if _sound:
			_sound.stop()
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_picture.visible = false
		finished.emit()


# ---------------------------------------------------------------- how it is made

static func _at(p: Vector2) -> Vector2:
	return Vector2(p.x - 512.0, 512.0 - p.y) / 100.0


static func _line(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		if out.is_empty() or out[-1].distance_to(_at(p)) > 0.004:
			out.append(_at(p))
	var area := 0.0
	for i in out.size():
		area += out[i].cross(out[(i + 1) % out.size()])
	if area < 0.0: # the other way round than the clock, y up
		out.reverse()
	return out


## A solid with that outline from z = `back` to `front`, its front edge taken off by `bevel`. Round where the line is round.
static func _solid(line: PackedVector2Array, back: float, front: float, bevel: float) -> ArrayMesh:
	var n := line.size()
	var out: Array[Vector2] = [] # which way is out, at both ends of every side
	for i in n:
		var d := (line[(i + 1) % n] - line[i]).normalized()
		out.append(Vector2(d.y, -d.x))
	var inner := PackedVector2Array()
	var soft: Array = []
	for i in n:
		var a := out[(i - 1 + n) % n]
		var b := out[i]
		var mid := (a + b).normalized()
		inner.append(line[i] - mid * bevel / maxf(0.45, mid.dot(b)))
		soft.append([mid, mid] if a.dot(b) > 0.86 else [a, b]) # as the side before sees it, and the side after
	var st := SurfaceTool.new()
	var brim := SurfaceTool.new()
	for tool: SurfaceTool in [st, brim]:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var caps: Array = [[line, back, Vector3.FORWARD]]
	for poly in Geometry2D.offset_polygon(line, -bevel, Geometry2D.JOIN_MITER): # `inner` crosses itself in tight corners
		caps.append([poly, front, Vector3.BACK])
	for cap: Array in caps:
		var poly: PackedVector2Array = cap[0]
		var tris := Geometry2D.triangulate_polygon(poly)
		for k in range(0, tris.size(), 3):
			var three := [tris[k], tris[k + 1], tris[k + 2]]
			var turn := (poly[three[1]] - poly[three[0]]).cross(poly[three[2]] - poly[three[0]])
			if (turn > 0.0) == ((cap[2] as Vector3).z > 0.0): # front faces are clockwise
				three.reverse()
			for v: int in three:
				st.set_normal(cap[2])
				st.add_vertex(Vector3(poly[v].x, poly[v].y, cap[1]))
	for i in n:
		var j := (i + 1) % n
		var na: Vector2 = soft[i][1]
		var nb: Vector2 = soft[j][0]
		for ring: Array in [[line[i], line[j], back, line[i], line[j], front - bevel, 0.0], [line[i], line[j], front - bevel, inner[i], inner[j], front, 1.0]]:
			var up: float = ring[6]
			var a := Vector3(na.x, na.y, up).normalized()
			var b := Vector3(nb.x, nb.y, up).normalized()
			var p := [Vector3(ring[0].x, ring[0].y, ring[2]), Vector3(ring[1].x, ring[1].y, ring[2]), Vector3(ring[4].x, ring[4].y, ring[5]), Vector3(ring[3].x, ring[3].y, ring[5])]
			for v: Array in [[p[0], a], [p[2], b], [p[1], b], [p[0], a], [p[3], a], [p[2], b]]:
				var to := brim if up > 0.0 else st
				to.set_normal(v[1])
				to.add_vertex(v[0])
	return brim.commit(st.commit()) # surface 1 is the edge


func _add(mesh: Mesh, mat: Material, to: Node3D, edge: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	if edge:
		mi.set_surface_override_material(0, mat)
		mi.set_surface_override_material(1, edge)
	else:
		mi.material_override = mat
	to.add_child(mi)
	return mi


func _build() -> void:
	# nothing to see round it but a few lamps: they are what steel and glass show
	var sky := Image.create(512, 256, false, Image.FORMAT_RGBF)
	sky.fill(Color(0.004, 0.006, 0.012))
	for lamp: Array in [[40, 60, 30, 5, Color(3.0, 4.2, 6.0)], [180, 40, 90, 4, Color(1.6, 2.2, 3.0)], [330, 90, 8, 60, Color(0.3, 1.8, 4.5)], [430, 70, 5, 70, Color(4.0, 4.4, 5.0)], [120, 150, 60, 3, Color(0.2, 0.6, 1.4)]]:
		for x in range(lamp[0], lamp[0] + lamp[2]):
			for y in range(lamp[1], lamp[1] + lamp[3]):
				sky.set_pixel(x, y, lamp[4])
	var pan := PanoramaSkyMaterial.new()
	pan.panorama = ImageTexture.create_from_image(sky)
	var dome := Sky.new()
	dome.sky_material = pan
	dome.radiance_size = Sky.RADIANCE_SIZE_256
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.0, 0.0005, 0.0015)
	_env.sky = dome
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.2, 0.35, 0.6)
	_env.ambient_light_energy = 0.03
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.05
	var world := WorldEnvironment.new()
	world.environment = _env
	_view.add_child(world)
	_cam.near = 0.02
	_view.add_child(_cam)
	_view.add_child(_steel)
	_view.add_child(_letter)

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.035, 0.038, 0.045)
	dark.metallic = 0.9
	dark.roughness = 0.24
	var grain := NoiseTexture2D.new()
	var fine := FastNoiseLite.new()
	fine.frequency = 0.02
	fine.seed = 7
	grain.noise = fine
	grain.seamless = true
	grain.as_normal_map = true
	grain.bump_strength = 1.6
	dark.normal_enabled = true
	dark.normal_texture = grain
	dark.normal_scale = 0.35
	dark.uv1_triplanar = true
	dark.uv1_scale = Vector3.ONE * 0.45
	var worn := _worn # where hands have been: bright, as the thin line round the black in the picture
	worn.albedo_color = Color(0.62, 0.66, 0.72)
	worn.metallic = 1.0
	worn.roughness = 0.16
	worn.emission_enabled = true
	worn.emission = Color(0.55, 0.68, 0.85)
	for row: Array in [[dark, _sheen], [worn, _shine]]:
		(row[1] as ShaderMaterial).shader = SHEEN
		(row[0] as Material).next_pass = row[1]
	for part in Shape.frame():
		_add(_solid(_line(part), -STEEL * 0.5, STEEL * 0.5, 0.065), dark, _steel, worn)
	# the wet air behind it takes the light: black steel needs something to be black against
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.width = 256
	soft.height = 256
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(0, 0, 0, 1))
	fade.add_point(0.35, Color(0.42, 0.42, 0.42))
	fade.add_point(0.7, Color(0.08, 0.08, 0.08))
	soft.gradient = fade
	_air.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_air.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_air.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_air.albedo_texture = soft
	var far := QuadMesh.new()
	far.size = Vector2(46, 30)
	var haze := _add(far, _air, _view_root())
	haze.position = Vector3(0, 0, -6.0)
	for m: StandardMaterial3D in [_field, _white]:
		m.albedo_color = Color(0.75, 0.78, 0.82)
		m.roughness = 0.35
		m.emission_enabled = true
		m.emission = Color.WHITE
	var inside := PackedVector2Array(FIELD)
	_add(_solid(_line(inside), -0.32, -0.12, 0.02), _field, _steel)

	var letter := _line(Shape.letter())
	var wide := Geometry2D.offset_polygon(letter, RIM, Geometry2D.JOIN_MITER)
	_add(_solid(wide[0], 0.30, 0.58, 0.03), _white, _letter)
	_glass.shader = GLASS
	_glass.set_shader_parameter("logo", LOGO)
	_add(_solid(letter, 0.58, 1.06, 0.055), _glass, _letter)

	# rain that stands on the steel until something hits it
	var bead := SphereMesh.new()
	bead.radius = 0.5
	bead.height = 1.0
	bead.radial_segments = 20
	bead.rings = 10
	_wet.shader = WATER
	bead.material = _wet
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bead
	var rng := RandomNumberGenerator.new()
	rng.seed = 2089
	for part in Shape.frame():
		var line := _line(part)
		var box := Rect2(line[0], Vector2.ZERO)
		for p in line:
			box = box.expand(p)
		for k in int(box.get_area() * 60.0):
			var p := box.position + Vector2(rng.randf(), rng.randf()) * box.size
			if Geometry2D.is_point_in_polygon(p, line):
				var s := 0.014 + 0.05 * pow(rng.randf(), 3.0)
				if rng.randf() < 0.10:
					s = rng.randf_range(0.045, 0.075)
					_slide[_spots.size()] = [rng.randf_range(-0.6, 1.3), rng.randf_range(0.5, 1.4)]
				_spots.append(Transform3D(Basis.from_scale(Vector3(s, s * rng.randf_range(1.0, 1.4), s * 0.6)), Vector3(p.x, p.y, STEEL * 0.5)))
				_off.append(Vector3(p.x * rng.randf_range(0.6, 1.6) + rng.randf_range(-2.0, 2.0), p.y * rng.randf_range(0.5, 1.3) + rng.randf_range(0.0, 4.5), rng.randf_range(4.0, 15.0)))
	mm.instance_count = _spots.size()
	for i in _spots.size():
		mm.set_instance_transform(i, _spots[i])
	_drops.multimesh = mm
	_drops.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_drops.custom_aabb = AABB(Vector3(-30, -30, -5), Vector3(60, 60, 60))
	_steel.add_child(_drops)

	var x := 0.0
	for i in 3:
		var text := TextMesh.new()
		text.font = Kit.WORDMARK
		text.text = NAME[i].strip_edges()
		text.font_size = 96
		text.pixel_size = 0.72 / 96.0
		text.depth = 0.10
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.02, 0.02, 0.025)
		m.roughness = 0.3
		m.emission_enabled = true
		m.emission = Color("19b5ff") if i == 1 else Color(0.93, 0.96, 1.0)
		var mi := _add(text, m, _view_root())
		var w := text.get_aabb().size.x
		mi.position = Vector3(x + w * 0.5, -4.75, 0.0)
		x += w + 0.34
		_words.append(mi)
	for mi in _words:
		mi.position.x -= (x - 0.34) * 0.5

	for l: SpotLight3D in [_key, _edge, _behind]:
		l.spot_range = 40.0
		l.spot_angle = 32.0
		l.light_specular = 1.2
		_view.add_child(l)
	_key.shadow_enabled = true
	_key.light_color = Color(0.9, 0.95, 1.0)
	_edge.light_color = Color(0.25, 0.65, 1.0)
	_behind.light_color = Color(0.45, 0.75, 1.0)
	_heart.light_color = Color(0.1, 0.55, 1.0)
	_heart.omni_range = 7.0
	_view.add_child(_heart)
	_rain = _shower(700, 1.1, Vector3(9.0, 0.5, 5.0), Vector3.DOWN, 2.0, 17.0, 0.0, Vector2(0.012, 0.55), Color(0.35, 0.5, 0.7, 0.35), 1.0)
	_rain.position = Vector3(0, 8.5, 0)
	_rain.preprocess = 1.0
	_rain.emitting = true
	_water = _shower(420, 1.1, Vector3(4.2, 3.0, 0.2), Vector3(0, 0.55, 0.8), 85.0, 11.0, -19.0, Vector2(0.022, 0.26), Color(0.65, 0.85, 1.0, 0.9), 1.5)
	_fire = _shower(190, 0.7, Vector3(2.0, 2.0, 0.1), Vector3(0, 0.15, 0.4), 180.0, 26.0, -14.0, Vector2(0.03, 0.9), Color(1.0, 0.78, 0.42), 4.0)
	for p: GPUParticles3D in [_water, _fire]:
		p.one_shot = true
		p.explosiveness = 0.98
		p.position = Vector3(0, 0, 0.5)


func _view_root() -> Node3D:
	return _steel


func _shower(amount: int, life: float, box: Vector3, way: Vector3, spread: float, speed: float, fall: float, size_: Vector2, color: Color, energy: float) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box
	pm.direction = way.normalized()
	pm.spread = spread
	pm.initial_velocity_min = speed * (0.9 if spread < 5.0 else 0.15)
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, fall, 0)
	pm.color = color
	if spread > 5.0:
		pm.color_ramp = VFX._life_ramp()
	var q := QuadMesh.new()
	q.size = size_
	q.material = VFX._shader("streak", {"energy": energy, "near_fade": 1.0})
	var p := GPUParticles3D.new()
	p.process_material = pm
	p.draw_pass_1 = q
	p.amount = amount
	p.lifetime = life
	p.fixed_fps = 0
	p.emitting = false
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	p.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.add_child(p)
	return p


# ---------------------------------------------------------------- what it does

## The picture at `at` seconds.
func pose(at: float) -> void:
	t = at
	_picture.visible = is_visible_in_tree() and Engine.get_frames_drawn() - _since >= UNSEEN
	_view.size = Vector2i(maxi(2, int(size.x)), maxi(2, int(size.y)))
	var b := at / BEAT
	var since := at - LOCK * BEAT
	var locked := since >= 0.0
	# the lamp
	var wake := 0.0
	if b >= WAKES:
		wake = 0.35 * smoothstep(WAKES, WAKES + 1.6, b)
	if locked:
		wake = 1.0
	var out := smoothstep(DARK, DARK + 0.75, b)
	var last := 1.0 - smoothstep(DARK + 0.4, LENGTH, b)
	_glass.set_shader_parameter("wake", wake * last)
	_glass.set_shader_parameter("point", out)
	_glass.set_shader_parameter("band", lerpf(-6.0, 7.5, clampf((b - WAKES) / 2.6, 0.0, 1.0)) if not locked else lerpf(-7.0, 9.0, clampf((since - 0.25) / 1.5, 0.0, 1.0)))
	_glass.set_shader_parameter("flash", (0.0 if calm else 0.8) * exp(-maxf(0.0, since) * 9.0) * float(locked))
	var white := (smoothstep(0.0, 0.5 if calm else 0.05, since) if locked else 0.0) * (1.0 - out)
	_white.emission_energy_multiplier = 0.82 * white
	_field.emission_energy_multiplier = 0.55 * white
	var coming := clampf((b - PARTS) / (LOCK - PARTS), 0.0, 1.0) * float(not locked and b >= PARTS)
	var parts := float(not locked and b >= PARTS)
	_worn.emission_energy_multiplier = 0.42 * white + 0.02 + parts * (0.10 + 0.25 * coming)
	for m: StandardMaterial3D in [_field, _white]:
		m.albedo_color = Color(0.75, 0.78, 0.82) * maxf(0.06, white)
	_heart.light_energy = (1.8 * wake + (0.0 if calm else 9.0) * exp(-maxf(0.0, since) * 6.0) * float(locked)) * (1.0 - out)
	var glow := 0.045 + 0.05 * wake + (0.0 if calm else 0.5) * exp(-maxf(0.0, since) * 5.0) * float(locked) + 0.42 * float(locked) * smoothstep(0.0, 0.6, since) + parts * (0.10 + 0.42 * coming * coming)
	_air.albedo_color = Color(0.10, 0.42, 1.0) * glow * (1.0 - out)
	for i in 3:
		var on := smoothstep(0.0, 0.35, at - (WORDS_AT + 0.25 * i) * BEAT) * (1.0 - smoothstep(DARK - 0.1, DARK + 0.5, b))
		_words[i].visible = on > 0.0
		(_words[i].material_override as StandardMaterial3D).emission_energy_multiplier = 0.95 * on
	# the two halves
	var go := clampf((at - PARTS * BEAT) / ((LOCK - PARTS) * BEAT - STILL_FOR), 0.0, 1.0)
	var steel := 3.2 * (1.0 - pow(go, 2.4)) + 0.06 # heavy: it comes slowly and does not stop
	var glass := 7.4 * (1.0 - pow(go, 1.5)) + 0.10 # and the S flies past the lens into it
	if b < PARTS:
		steel = 2.4
		glass = 3.4
	if locked:
		steel = 0.0
		glass = 0.0
	var back := 0.10 * exp(-maxf(0.0, since) * 11.0) * cos(since * 38.0) * float(locked)
	_steel.position = Vector3(0, 0, -steel - back)
	_letter.position = Vector3(0, 0, glass + back)
	_steel.rotation = Vector3(0, 0.05 * steel, 0.02 * steel)
	_letter.rotation = Vector3(0.0, -0.035 * glass, -0.03 * glass) if b >= PARTS else Vector3(0.0, -0.12, -0.05)
	_heart.position = _letter.position + Vector3(0.3, 0.0, 1.8)
	_leave(at, since)
	_water.visible = locked
	_fire.visible = locked
	if locked and not _hit:
		_hit = true
		for p: GPUParticles3D in [_water, _fire]:
			p.restart()
			p.emitting = true
	elif not locked:
		_hit = false
	# one narrow light runs up the edge ahead of the lens; at the end a wide and slow one goes over the black face
	_shine.set_shader_parameter("at", lerpf(-3.4, 3.2, smoothstep(0.0, WAKES * 0.96, b)) if b < WAKES else lerpf(-7.0, 7.0, clampf((b - LOCK - 0.9) / 3.0, 0.0, 1.0)))
	_shine.set_shader_parameter("narrow", 9.0 if b < WAKES else 1.2)
	_shine.set_shader_parameter("gain", (2.6 if b < WAKES else 0.9 * float(locked)) * (1.0 - out))
	_sheen.set_shader_parameter("at", lerpf(-7.0, 7.0, clampf((b - LOCK - 0.9) / 3.0, 0.0, 1.0)) if locked else lerpf(-3.6, 3.0, smoothstep(0.0, WAKES * 0.96, b)))
	_sheen.set_shader_parameter("narrow", 0.22 if locked else 1.6)
	_sheen.set_shader_parameter("gain", (0.17 if locked else 0.10 * float(b < WAKES)) * (1.0 - out))
	_wet.set_shader_parameter("lamp", 0.75 if b < WAKES else 1.0)
	# lamps that travel along the edges
	_edge.look_at_from_position(Vector3(lerpf(-9.0, 9.0, fposmod(b * 0.21, 1.0)), 7.0, 5.0), Vector3(-1, 0.5, 0), Vector3.UP)
	_edge.light_energy = (16.0 if b < WAKES or locked else 6.0) * (1.0 - out)
	_key.look_at_from_position(Vector3(-6.0 + b * 0.5, 7.5, 9.5), Vector3.ZERO, Vector3.UP)
	_key.light_energy = (1.2 if b < PARTS else (1.0 if not locked else 5.0)) * (1.0 - out)
	_behind.look_at_from_position(Vector3(-5.0, 4.5, -9.0), Vector3(0, 0, 1.0), Vector3.UP)
	_behind.light_energy = parts * (10.0 + 26.0 * coming)
	_lens(b, since)


func _lens(b: float, since: float) -> void:
	var eye: Vector3
	var to: Vector3
	var fov := 32.0
	var hand := 0.12
	if b < WAKES: # along the upper left edge of the frame: we do not know what it is
		var u := b / WAKES
		var a := Vector3(-4.75, 0.95, -2.4 + STEEL * 0.5)
		var c := Vector3(-2.45, 3.68, -2.4 + STEEL * 0.5)
		var here := a.lerp(c, 0.10 + 0.52 * u)
		eye = here + Vector3(-0.75, -0.25, 1.15)
		to = here + Vector3(0.75, 0.72, -0.12)
		fov = 34.0
	elif b < PARTS: # and along something that is glass
		var u := (b - WAKES) / (PARTS - WAKES)
		var here := Vector3(-1.95, 0.9, 4.45).lerp(Vector3(-0.55, -1.15, 4.45), u)
		eye = here + Vector3(-1.05, 0.35, 1.55)
		to = here + Vector3(0.35, -0.12, -0.2)
		fov = 36.0
	elif since < 0.0: # the frame, black against the wet air, and the S comes over our shoulder
		var u := clampf((t - PARTS * BEAT) / ((LOCK - PARTS) * BEAT - STILL_FOR), 0.0, 1.0)
		eye = Vector3(3.4, -3.3, 5.0).lerp(Vector3(1.3, -2.1, 8.6), u * u * (3.0 - 2.0 * u))
		to = Vector3(-0.4, 0.5, -3.0).lerp(Vector3.ZERO, u)
		fov = lerpf(58.0, 48.0, u)
		hand = 0.0 if u >= 1.0 or still else 0.25 + 1.1 * u * u
	else: # it stands there
		var k := 1.0 - pow(1.0 - clampf(since / 1.25, 0.0, 1.0), 3.0)
		eye = Vector3(lerpf(1.3, 0.0, k), lerpf(-2.1, -0.75, k), lerpf(8.6, 17.4, k) - 0.10 * maxf(0.0, since - 1.25))
		to = Vector3(0, lerpf(0.0, -0.75, k), 0)
		fov = lerpf(48.0, 36.0, k)
		hand = (0.0 if still else 3.4) * exp(-since * 6.0)
	_cam.fov = fov
	_cam.look_at_from_position(eye, to, Vector3.UP)
	var n := Vector3(_noise.get_noise_2d(t * 26.0, 0.0), _noise.get_noise_2d(t * 23.0, 40.0), 0.0) * deg_to_rad(hand)
	_cam.rotate_object_local(Vector3.RIGHT, n.x)
	_cam.rotate_object_local(Vector3.UP, n.y)


## The water on the steel: most of it stands, some of it runs and falls off the edge, and one blow sends all of it out.
func _leave(at: float, since: float) -> void:
	_drops.visible = since < 1.1
	var mm := _drops.multimesh
	if since < 0.0:
		for i: int in _slide:
			var row: Array = _slide[i]
			var gone := maxf(0.0, at - float(row[0]))
			var ran := float(row[1]) * gone * gone * 0.8
			var free := maxf(0.0, ran - 0.7) # by then it is over the edge
			var to := _spots[i]
			to.basis = to.basis.scaled(Vector3(1.0 - 0.2 * minf(ran, 1.0), 1.0 + 0.8 * minf(ran, 1.0), 1.0))
			to.origin += Vector3(0.03 * sin(ran * 9.0 + i), -ran, 0.4 * free)
			mm.set_instance_transform(i, to)
	elif since < 1.1:
		var small := 1.0 - smoothstep(0.5, 1.1, since)
		for i in _spots.size():
			var to := _spots[i]
			var way := _off[i]
			to.basis = to.basis.scaled(Vector3.ONE * maxf(0.001, small * 1.5))
			to.origin += way * (1.0 - exp(-since * 1.8)) / 1.8 + Vector3(0, -7.0 * since * since, 0)
			mm.set_instance_transform(i, to)
