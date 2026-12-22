shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Impact star: a hot core with long points, billboarded, random roll per burst.
uniform vec3 color : source_color = vec3(0.85, 0.93, 1.0);
uniform float roll = 0.0;
uniform float fade = 1.0;

void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	mat4 rot = mat4(vec4(cos(roll), sin(roll), 0.0, 0.0), vec4(-sin(roll), cos(roll), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]) * rot;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float points = pow(max(0.0, 1.0 - abs(p.x) * 9.0), 2.0) * (1.0 - abs(p.y)) + pow(max(0.0, 1.0 - abs(p.y) * 9.0), 2.0) * (1.0 - abs(p.x));
	vec2 q = mat2(vec2(0.707, 0.707), vec2(-0.707, 0.707)) * p;
	points += 0.6 * (pow(max(0.0, 1.0 - abs(q.x) * 11.0), 2.0) * max(0.0, 1.0 - abs(q.y) * 1.7) + pow(max(0.0, 1.0 - abs(q.y) * 11.0), 2.0) * max(0.0, 1.0 - abs(q.x) * 1.7));
	float core = pow(max(0.0, 1.0 - r * 3.2), 2.0);
	ALBEDO = color * (points * 1.5 + core * 2.0) * fade * smoothstep(0.6, 2.2, -VERTEX.z);
}
