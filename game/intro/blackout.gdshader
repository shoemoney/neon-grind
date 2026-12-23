shader_type spatial;
// Over the whole picture: the city goes dark block by block, by where things stand, until only one tower burns.
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled, cull_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float gone = 0.0; // 0..1 of the blocks
uniform float sky = 0.0; // how dark what is behind them all is
uniform vec2 keep = vec2(196.0, -196.0); // the middle of the one that stays
uniform float wide = 23.0;
uniform float bolt = 0.0; // lightning: everything is seen for a moment
uniform float dim = 0.0; // how dark all of it is before that
uniform vec2 strike = vec2(0.62, -0.78); // over there
uniform vec3 gold : source_color = vec3(1.0, 0.72, 0.3);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float chance(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float jag(float y) {
	float a = 0.0;
	float size = 0.085;
	float f = 7.0;
	for (int i = 0; i < 5; i++) {
		float k = y * f;
		a += (mix(chance(vec2(floor(k), f)), chance(vec2(floor(k) + 1.0, f)), fract(k)) - 0.5) * size;
		size *= 0.55;
		f *= 2.1;
	}
	return a;
}

void fragment() {
	vec3 c = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float z = textureLod(depth, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	vec3 at = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	float far = step(z, 0.00002);
	vec2 cell = floor(at.xz / 30.0);
	float when = 0.06 + 0.84 * (0.55 * chance(cell) + 0.45 * smoothstep(320.0, 20.0, distance(at.xz, keep)));
	float out_ = smoothstep(when, when + 0.012, gone);
	float flick = step(when - 0.035, gone) * step(0.5, fract((gone - when) * 60.0)); // a tube before it dies
	float mine = 1.0 - smoothstep(wide, wide + 2.0, max(abs(at.x - keep.x), abs(at.z - keep.y)));
	float dark = max(out_, flick * 0.7) * (1.0 - mine) * (1.0 - far);
	float grey = dot(c, vec3(0.3, 0.55, 0.15));
	c = mix(c, vec3(grey) * vec3(0.012, 0.018, 0.035) + vec3(0.05, 0.075, 0.13) * bolt * (0.3 + grey), dark);
	c *= 1.0 - far * sky;
	c = mix(c, c * mix(vec3(1.0), gold * 1.5, 0.6), mine * (1.0 - far) * smoothstep(0.5, 1.0, gone));
	c *= 1.0 - dim * (1.0 - bolt);
	c += c * bolt * 1.6 + vec3(0.10, 0.15, 0.26) * bolt * (grey + 0.05) * (1.0 - far);
	if (bolt > 0.001 && far > 0.5) {
		vec3 d = normalize(mat3(INV_VIEW_MATRIX) * (v.xyz / v.w));
		vec2 side = vec2(-strike.y, strike.x);
		float x = dot(d.xz, side) / max(0.1, dot(d.xz, strike));
		float near = exp(-pow(x * 2.0, 2.0)) * step(0.0, dot(d.xz, strike));
		c += vec3(0.16, 0.22, 0.42) * bolt * near * (0.5 + 0.8 * chance(floor(d.xy * 3.0)) * 0.3);
		for (int i = 0; i < 3; i++) {
			float k = float(i);
			float from = 0.62 - 0.17 * k; // the branches leave it further down
			float lean = (k == 0.0 ? 0.0 : (k == 1.0 ? 0.42 : -0.36)) * max(0.0, from - d.y);
			float line = abs(x - 0.09 - jag(d.y + 3.0 * k) * (k == 0.0 ? 1.0 : 0.7) - lean - (k == 0.0 ? 0.0 : jag(d.y) - jag(d.y)));
			float thick = k == 0.0 ? 1.0 : 0.45;
			c += (vec3(0.9, 0.95, 1.0) * smoothstep(0.0042 * thick, 0.0, line) * 3.0 + vec3(0.35, 0.5, 1.0) * thick * 0.004 / (line + 0.008)) * bolt * step(d.y, from + 0.3 * step(k, 0.5));
		}
	}
	ALBEDO = c;
}
