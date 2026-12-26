shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// Smoke and dust out of puff.png, lit from the side the lamp is on. COLOR.a: the life that is left.
uniform sampler2D flip : hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform float dense = 1.0;
uniform float glow = 0.02;
uniform vec2 span = vec2(0.05, 0.75); // the frames a life runs through
uniform float thin = 1.0; // how soon it lets the street through
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider
varying flat float seed;
varying flat float wide; // metres across

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618034 + 0.13);
	float a = seed * 6.283 + (1.0 - COLOR.a) * (seed - 0.5) * 2.4;
	mat4 turn = mat4(vec4(cos(a), sin(a), 0.0, 0.0), vec4(-sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	float s = length(MODEL_MATRIX[0].xyz);
	wide = s;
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
	float a = seed * 6.283 + age * (seed - 0.5) * 2.4;
	vec2 n = (t.gb - 0.5) * 2.0;
	n = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * n;
	NORMAL = normalize(vec3(n, 0.6));
	ALBEDO = COLOR.rgb;
	AO = 0.25;
	EMISSION = COLOR.rgb * glow;
	ALPHA = t.a * dense * smoothstep(0.0, 0.55 * thin, life) * smoothstep(0.0, 0.08, age + 0.04) * smoothstep(max(0.5, wide * 0.8), max(2.0, wide * 3.0), -VERTEX.z); // a big one near the lens is a wall
	if (hero.w > 0.0 && VERTEX.z > hero.z - 0.4) { // nearer the lens than his back: it opens round him
		vec2 near_him = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy;
		ALPHA *= smoothstep(0.7, 1.4, length(near_him * vec2(1.0, 0.72)) / hero.w);
	}
}

void light() {
	float side = clamp(dot(NORMAL, LIGHT) * 0.7 + 0.3, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * side;
}
