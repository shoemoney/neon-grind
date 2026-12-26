shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Standing tongues of burning fuel out of flame.png: upright, turned to the lens, each on its own beat.
uniform sampler2D flip : hint_default_transparent, filter_linear_mipmap, repeat_disable;
uniform float energy = 2.2;
varying flat float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618034 + 0.27);
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 right = normalize(cross(up, INV_VIEW_MATRIX[2].xyz));
	vec3 at = MODEL_MATRIX[3].xyz;
	float w = length(MODEL_MATRIX[0].xyz);
	float h = length(MODEL_MATRIX[1].xyz);
	vec3 p = at + right * VERTEX.x * w + up * (VERTEX.y + 0.45) * h;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(p, 1.0));
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
}

void fragment() {
	float life = clamp(COLOR.a, 0.0, 1.0);
	float f = mod(TIME * (26.0 + seed * 18.0) + seed * 64.0, 64.0);
	float i = floor(f);
	vec2 uv = UV;
	// each tongue leans and whips on its own, so that no two stand like candles
	float high = 1.0 - uv.y;
	uv.x += sin(TIME * (5.0 + seed * 6.0) + seed * 30.0 + high * 4.0) * 0.16 * high * high;
	uv = clamp(uv, 0.01, 0.99);
	if (seed > 0.5) {
		uv.x = 1.0 - uv.x;
	}
	vec4 a = texture(flip, (uv + vec2(mod(i, 8.0), floor(i / 8.0))) / 8.0);
	i = mod(i + 1.0, 64.0);
	vec4 b = texture(flip, (uv + vec2(mod(i, 8.0), floor(i / 8.0))) / 8.0);
	vec4 t = mix(a, b, fract(f));
	float heat = t.r;
	vec3 c = mix(vec3(0.5, 0.03, 0.0), vec3(1.0, 0.26, 0.01), smoothstep(0.1, 0.35, heat));
	c = mix(c, vec3(1.0, 0.6, 0.1), smoothstep(0.4, 0.75, heat));
	c = mix(c, vec3(1.0, 0.9, 0.55), smoothstep(0.82, 1.0, heat));
	float al = t.a * smoothstep(0.0, 0.25, life) * smoothstep(0.0, 0.1, 1.0 - life) * smoothstep(0.6, 1.8, -VERTEX.z);
	ALBEDO = c * energy * al;
	ALPHA = al * 0.55;
}
