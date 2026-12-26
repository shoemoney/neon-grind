shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A fireball out of puff.png: the heat in it is the colour, what has cooled is soot that hides what is behind.
uniform sampler2D flip : hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform float energy = 2.6;
uniform vec2 span = vec2(0.0, 0.8);
varying flat float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618034 + 0.41);
	float a = seed * 6.283 + (1.0 - COLOR.a) * (seed - 0.5) * 1.6;
	mat4 turn = mat4(vec4(cos(a), sin(a), 0.0, 0.0), vec4(-sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]) * turn;
}

vec4 frame(vec2 uv, float f) {
	float i = floor(f);
	vec4 a = texture(flip, (uv + vec2(mod(i, 8.0), floor(i / 8.0))) / 8.0);
	i = min(i + 1.0, 63.0);
	vec4 b = texture(flip, (uv + vec2(mod(i, 8.0), floor(i / 8.0))) / 8.0);
	return mix(a, b, fract(f));
}

void fragment() {
	float life = clamp(COLOR.a, 0.0, 1.0);
	float age = 1.0 - life;
	vec4 t = frame(clamp(UV, 0.01, 0.99), mix(span.x, span.y, age) * 63.0);
	float heat = clamp(t.r * (1.35 - age * 1.1) + (1.0 - age) * 0.12 * t.a - age * 0.1, 0.0, 1.0);
	vec3 c = mix(vec3(0.0), vec3(0.55, 0.03, 0.0), smoothstep(0.03, 0.22, heat));
	c = mix(c, vec3(1.0, 0.3, 0.02), smoothstep(0.2, 0.45, heat));
	c = mix(c, vec3(1.0, 0.68, 0.16), smoothstep(0.45, 0.7, heat));
	c = mix(c, vec3(1.0, 0.95, 0.72), smoothstep(0.75, 0.98, heat));
	float near = smoothstep(0.8, 2.6, -VERTEX.z);
	float al = t.a * smoothstep(0.0, 0.35, life) * near * 0.9;
	vec3 soot = vec3(0.012, 0.009, 0.01);
	ALBEDO = (c * energy * smoothstep(0.02, 0.3, heat) + soot) * al;
	ALPHA = al;
}
