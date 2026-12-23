shader_type spatial;
// The light of a lamp in wet air: a soft ball and one long flat streak. People stand in front of it.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled, cull_disabled;
uniform vec3 color : source_color = vec3(1.0, 0.82, 0.6);
uniform float fade = 1.0;
uniform float streak = 1.0;

void vertex() {
	float wide = length(MODEL_MATRIX[0].xyz);
	float high = length(MODEL_MATRIX[1].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(INV_VIEW_MATRIX[0].xyz * wide, 0.0), vec4(INV_VIEW_MATRIX[1].xyz * high, 0.0), vec4(INV_VIEW_MATRIX[2].xyz, 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ball = pow(max(0.0, 1.0 - r * 3.2), 3.0) * 1.5 + 0.05 * pow(max(0.0, 1.0 - r), 2.0);
	float line = streak * pow(max(0.0, 1.0 - abs(p.x)), 3.0) * exp(-abs(p.y) * 70.0) * 0.8;
	ALBEDO = color * (ball + line) * fade * 1.5;
}
