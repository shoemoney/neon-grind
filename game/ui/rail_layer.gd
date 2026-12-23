extends MeshInstance2D
## Every rail of the city as one mesh, so a map pays one draw call for them. Points are in metres;
## the shader keeps the line the same width on screen at any zoom, with a soft edge and a glow.

const Kit := preload("res://ui/ui_kit.gd")
const SHADER := """
shader_type canvas_item;
uniform float metres_per_px = 0.5;
uniform float half_px = 4.0; // to the end of the glow
uniform float core_px = 0.8; // half the solid line
uniform float glow = 0.3;
varying float side;
void vertex() {
	side = COLOR.r * 2.0 - 1.0;
	VERTEX += UV * side * half_px * metres_per_px;
}
void fragment() {
	float d = abs(side) * half_px;
	float core = 1.0 - smoothstep(core_px - 0.5, core_px + 0.7, d);
	float halo = pow(1.0 - abs(side), 1.5) * glow;
	COLOR = vec4(mix(vec3(0.1, 0.71, 1.0), vec3(0.75, 0.93, 1.0), core), max(core * 0.92, halo));
}
"""

static var _meshes: Dictionary = {} ## least length -> ArrayMesh, for the city in _city
static var _city := 0

var least := 0.0 ## rails shorter than this many metres are left out
var _built := 0


func _init(shortest: float = 0.0, half: float = 4.0, core: float = 0.8, glow: float = 0.3) -> void:
	least = shortest
	var sh := Shader.new()
	sh.code = SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("half_px", half)
	mat.set_shader_parameter("core_px", core)
	mat.set_shader_parameter("glow", glow)
	material = mat


func set_scale_px(px_per_metre: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("metres_per_px", 1.0 / maxf(px_per_metre, 0.01))


## Takes the mesh for the city Kit.city_geo() last read. Cheap when nothing changed.
func refresh() -> void:
	if _built == Kit._geo_city:
		return
	_built = Kit._geo_city
	if _city != _built:
		_city = _built
		_meshes.clear()
	if not _meshes.has(least):
		_meshes[least] = _make(least)
	mesh = _meshes[least]


static func _make(shortest: float) -> ArrayMesh:
	var verts := PackedVector2Array()
	var normals := PackedVector2Array()
	var sides := PackedColorArray()
	var index := PackedInt32Array()
	for line in Kit.rail_lines:
		var pts: PackedVector2Array = line.points
		var span := 0.0
		for i in range(1, pts.size()):
			span += pts[i].distance_to(pts[i - 1])
		if span < shortest or span < 0.01:
			continue
		for i in pts.size():
			var before := (pts[i] - pts[maxi(0, i - 1)]).normalized()
			var after := (pts[mini(pts.size() - 1, i + 1)] - pts[i]).normalized()
			var along := (before + after).normalized()
			if along == Vector2.ZERO:
				along = after if after != Vector2.ZERO else before
			var n := along.orthogonal()
			for s: float in [0.0, 1.0]:
				verts.append(pts[i])
				normals.append(n)
				sides.append(Color(s, 0, 0))
			if i > 0:
				var v := verts.size()
				index.append_array([v - 4, v - 3, v - 2, v - 3, v - 1, v - 2])
	var out := ArrayMesh.new()
	if verts.is_empty():
		return out
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = normals
	arrays[Mesh.ARRAY_COLOR] = sides
	arrays[Mesh.ARRAY_INDEX] = index
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
