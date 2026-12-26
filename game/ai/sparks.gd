extends MultiMeshInstance3D
## The small lights of a night crowd: phone torches, glow sticks and sparklers in the hands they hold up, all in one draw.
## Unshaded added light that never shrinks to nothing, so a crowd still shows from across the park.

const MOST := 24
const BLUE := Color("19b5ff")
const GOLD := Color("ffc93c")
enum { TORCH, STICK, SPARKLER }

static var _shader: Shader


func _init() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying flat vec4 ink;
varying flat vec4 how; // kind, lean, seed
void vertex() {
	ink = COLOR;
	how = INSTANCE_CUSTOM;
	vec3 at = MODEL_MATRIX[3].xyz; // the instance's own place, already part of the model matrix
	float far = max(1.0, length(at - CAMERA_POSITION_WORLD) / 14.0);
	float kind = INSTANCE_CUSTOM.x;
	vec2 size = kind < 0.5 ? vec2(0.2) : (kind < 1.5 ? vec2(0.16, 0.5) : vec2(0.42));
	float a = kind > 0.5 && kind < 1.5 ? INSTANCE_CUSTOM.y : 0.0;
	vec2 p = VERTEX.xy * size * far;
	p = vec2(p.x * cos(a) - p.y * sin(a), p.x * sin(a) + p.y * cos(a));
	vec4 eye = VIEW_MATRIX * vec4(at, 1.0);
	eye.xy += p;
	POSITION = PROJECTION_MATRIX * eye;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float d = length(q);
	float light;
	if (how.x < 0.5) {
		light = smoothstep(1.0, 0.1, d) * 0.6 + smoothstep(0.4, 0.2, d) * 2.5;
	} else if (how.x < 1.5) {
		float rod = smoothstep(0.34, 0.12, abs(q.x)) * smoothstep(1.0, 0.82, abs(q.y));
		light = rod * 2.6 + smoothstep(1.0, 0.0, abs(q.x)) * smoothstep(1.0, 0.6, abs(q.y)) * 0.35;
	} else {
		float a = atan(q.y, q.x);
		float ray = pow(abs(sin(a * 5.0 + floor(TIME * 14.0) * 2.3 + how.z)), 8.0);
		light = smoothstep(1.0, 0.05, d) * ray * 2.4 + smoothstep(0.3, 0.05, d) * 3.0;
	}
	ALBEDO = ink.rgb * light;
}
"""
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = MOST
	mm.visible_instance_count = 0
	multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-200, -20, -200), Vector3(400, 80, 400))


## One light: where the hand is, what he holds and how it leans just now.
func put(i: int, at: Vector3, kind: int, color: Color, lean: float) -> void:
	multimesh.set_instance_transform(i, Transform3D(Basis(), at))
	multimesh.set_instance_color(i, color)
	multimesh.set_instance_custom_data(i, Color(float(kind), lean, float(i) * 1.7, 0.0))
