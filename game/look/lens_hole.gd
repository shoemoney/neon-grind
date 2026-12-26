extends RefCounted
## Gives the rest of the city the see-through hole round the rider that metal and painted concrete already have
## (shaders/sight.gdshaderinc): walls, stone, signs, awnings, posts. Their shaders are copied with three lines added
## and put back on the same materials, so every setting a material has, or is given later, stays. Look then opens
## and shuts the hole on all of them together; while it is shut the added lines do nothing.

const Look := preload("res://look/look.gd")
const Index := preload("res://look/sight_index.gd")
const SHADERS := "res://look/shaders/"
## No awning, sign, post or loose piece of the city is seen nearer the lens than GONE, and it thins out up to GONE + BAND: an awning the lens is in,
## a pier or a sign it brushes past. Never the ground, nor a ramp well under the lens. He is never that near.
const GONE := 2.2
const BAND := 0.4
const NEAR := "\n\tif (!IN_SHADOW_PASS && lens_near > 0.0 && length(VERTEX) < lens_near + %s) {\n\t\tfloat up = (mat3(INV_VIEW_MATRIX) * NORMAL).y;\n\t\tif (up < 0.97 && (up < 0.35 || (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y > INV_VIEW_MATRIX[3].y - 0.7) && smoothstep(lens_near, lens_near + %s, length(VERTEX)) <= fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715))))) {\n\t\t\tdiscard;\n\t\t}\n\t}\n"
## Only what is higher than his knees goes (the hole aims at his chest): never the ground, the rail or the deck he is on.
const ADD := "\n\tif (!IN_SHADOW_PASS && cut_away(VERTEX, FRAGCOORD.xy) && (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y > (INV_VIEW_MATRIX * vec4(sight_a.xyz, 1.0)).y - 0.65) {\n\t\tdiscard;\n\t}\n"

static var _made := {} ## shader -> its copy with the hole, or null where it cannot have one
static var _mats: Array[WeakRef] = [] ## every material wearing one
static var _on := false


## Only the chase camera dissolves what is near it: a film scene is composed with its walls.
static func near(on: bool) -> void:
	if on == _on:
		return
	_on = on
	for w in _mats:
		var m := w.get_ref() as ShaderMaterial
		if m:
			m.set_shader_parameter("lens_near", GONE if on else 0.0)


static func dress(city: Node) -> void:
	for n: Node in city.find_children("*", "GeometryInstance3D", true, false):
		var all: Array = []
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			for i in (n as MeshInstance3D).mesh.get_surface_count():
				all.append((n as MeshInstance3D).get_active_material(i))
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and (n as MultiMeshInstance3D).multimesh.mesh:
			var mesh := (n as MultiMeshInstance3D).multimesh.mesh
			if (n as MultiMeshInstance3D).material_override:
				all.append((n as MultiMeshInstance3D).material_override)
			else:
				for i in mesh.get_surface_count():
					all.append(mesh.surface_get_material(i))
		for m: Variant in all:
			if m is ShaderMaterial:
				_open(m)
			elif m is BaseMaterial3D and Index.solid(m):
				(m as BaseMaterial3D).distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
				(m as BaseMaterial3D).distance_fade_min_distance = GONE
				(m as BaseMaterial3D).distance_fade_max_distance = GONE + BAND


static func _open(m: ShaderMaterial) -> void:
	var was := m.shader
	if was == null or not Index.solid(m) or was.code.contains("uniform float lens_near") or _made.values().has(was):
		return
	var opens := Index.cut(m) # the hole is its own already: only the near part is added
	var built := Index.wall(m) # a building's own material: only its narrow pieces dissolve
	if not _made.has(was):
		_made[was] = _copy(was, opens, built)
	if _made[was] != null:
		m.shader = _made[was]
		m.set_shader_parameter("lens_near", GONE if _on else 0.0)
		_mats.append(weakref(m))
		if not opens:
			Look.cut_away_material(m)


static func _copy(was: Shader, opens: bool, built: bool) -> Shader:
	var code := was.code
	var find := RegEx.create_from_string("void\\s+fragment\\s*\\(\\s*\\)\\s*\\{")
	var bodies := find.search_all(code) # (one text for several kinds holds several, look/shaders/solid.gdshader)
	var kind := code.find("shader_type spatial;")
	if bodies.is_empty() or kind < 0:
		return null
	bodies.reverse()
	# (the city's wall shader also draws flat paint, alpha one: sign backs, frames, dark metal. Those are things, not walls.)
	var painted := " || COLOR.a >= 0.9" if code.contains("walls_d") else ""
	for body in bodies:
		code = code.insert(body.get_end(), (NEAR.replace("lens_near > 0.0", "lens_near > 0.0 && (lens_piece > 0.5%s)" % painted) if built else NEAR) % [BAND, BAND] + ("" if opens else ADD))
	# the include has to stand before the first use and after shader_type and render_mode
	var after := code.find(";", code.find("render_mode", kind)) if code.find("render_mode", kind) >= 0 else code.find(";", kind)
	code = code.insert(after + 1, "\nuniform float lens_near = 0.0;\n" + ("varying float lens_piece;\n" if built else "") + ("" if opens else "#include \"%ssight.gdshaderinc\"\n" % SHADERS))
	if built and not code.contains("const vec3 ROOM"): # how wide this piece is can only be asked where the instance's own matrix is known
		var vertex := RegEx.create_from_string("void\\s+vertex\\s*\\(\\s*\\)\\s*\\{")
		var ask := "\n\tvec2 lens_wide = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[2].xyz));\n\tlens_piece = max(lens_wide.x, lens_wide.y) < %s && abs(lens_wide.x - 1.0) + abs(lens_wide.y - 1.0) > 0.001 ? 1.0 : 0.0;\n" % Index.PIECE
		if vertex.search(code) == null: # it may come in with an include (look/shaders/vert.gdshaderinc): then that is written out
			for found in RegEx.create_from_string("#include \"([^\"]+)\"").search_all(code):
				var path := found.get_string(1)
				var part := load(path if path.begins_with("res://") else SHADERS + path) as ShaderInclude
				if part != null and vertex.search(part.code) != null:
					code = code.replace(found.get_string(0), part.code)
		var heads := vertex.search_all(code)
		heads.reverse()
		for head in heads:
			code = code.insert(head.get_end(), ask)
		if heads.is_empty():
			code += "\nvoid vertex() {%s}\n" % ask
	# a copy has no folder of its own: includes by bare name would be lost
	code = RegEx.create_from_string("#include \"(?!res://)").sub(code, "#include \"" + SHADERS, true)
	var out := Shader.new()
	out.code = code
	return out
