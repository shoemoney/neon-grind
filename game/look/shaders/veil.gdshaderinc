// Unlit layers laid over the picture. One text for all kinds, see light.gdshaderinc; the blend mode is no part of it.
uniform int kind = 0; // 0 steam, 1 grime, 2 ground shadow, 3 fire and smoke
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float fire = 1.0;
uniform float energy = 4.0;
uniform float softness = 0.5;
uniform float density = 1.0;
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider: no fireball swallows him
varying vec3 wp;
varying float open_;
varying float seed;
varying float fade;
varying flat float across_m; // fire and smoke: metres across
float h21(vec2 p) { vec3 p3 = fract(vec3(p.xyx) * 0.1031); p3 += dot(p3, p3.yzx + 33.33); return fract((p3.x + p3.y) * p3.z); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y);
}
uniform vec4 wake[10];
float gust(vec3 p, float reach) {
	float g = 0.0;
	for (int i = 0; i < 10; i++) {
		g = max(g, wake[i].w * smoothstep(reach, reach * 0.2, distance(p, wake[i].xyz)));
	}
	return min(g, 1.0);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	open_ = 0.0;
	seed = 0.0;
	fade = 1.0;
	if (kind == 0) {
		// steam from a grate: a card that always faces you, torn open by whoever rides through it. COLOR = tint and density
		vec3 at = MODEL_MATRIX[3].xyz;
		seed = fract(at.x * 0.37 + at.z * 0.71);
		float tall = 1.0 - UV.y;
		float g = gust(at + vec3(0.0, 0.6, 0.0), 4.0);
		open_ = g;
		vec3 to = CAMERA_POSITION_WORLD - at;
		vec3 right = normalize(vec3(to.z, 0.0, -to.x) + vec3(1e-4, 0.0, 0.0));
		float wide = length(MODEL_MATRIX[0].xyz);
		float sway = sin(TIME * 0.7 + tall * 2.4 + seed * 9.0) * 0.22 * tall + g * sin(TIME * 5.0 + tall * 4.0) * 0.5 * tall;
		vec3 p = at + right * (VERTEX.x * wide * (0.45 + 0.75 * tall) * (1.0 + g * 0.7) + sway * wide) + vec3(tall * 0.3, tall * length(MODEL_MATRIX[1].xyz), 0.0);
		float dist = length(to);
		fade = smoothstep(1.2, 4.0, dist) * (1.0 - smoothstep(70.0, 95.0, dist));
		VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	} else if (kind == 3) {
		seed = fract(float(INSTANCE_ID) * 0.618034);
		float s = length(MODEL_MATRIX[0].xyz);
		across_m = s;
		vec3 sc = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.0);
		float a = seed * 6.283;
		mat4 rot = mat4(vec4(cos(a), sin(a), 0.0, 0.0), vec4(-sin(a), cos(a), 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]) * rot * mat4(vec4(sc.x, 0.0, 0.0, 0.0), vec4(0.0, sc.y, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	}
}
void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	if (kind == 0) {
		float tall = 1.0 - UV.y;
		vec2 q = vec2(UV.x * 1.6 + seed * 9.0, UV.y * 2.2 + TIME * (0.42 + 0.1 * seed));
		float n = vnoise(q * 1.6 + vnoise(q * 3.0 - TIME * 0.2) * 0.7) * 0.65 + vnoise(q * 5.0) * 0.35;
		float across = abs(UV.x - 0.5) * 2.0 + (vnoise(vec2(UV.y * 5.0 + TIME * 0.8, seed * 7.0)) - 0.5) * 0.5;
		float shape = smoothstep(0.95, 0.1, across) * smoothstep(0.0, 0.16, tall) * (1.0 - smoothstep(0.35, 1.0, tall));
		ALBEDO = paint;
		ALPHA = COLOR.a * shape * smoothstep(0.24, 0.78, n) * fade * (1.0 - open_ * 0.55);
	} else if (kind == 1) {
		// grime laid over a wall: streaks falling from a sill, rust, condensate. COLOR rgb = stain, a = strength
		float run = vnoise(vec2((wp.x + wp.z) * 9.0, floor(wp.y / 7.0)));
		float fall = 1.0 - UV.y;
		float a = smoothstep(0.35, 0.8, run) * smoothstep(1.0 - run, 1.0, fall + 0.15) * smoothstep(0.0, 0.2, UV.x) * smoothstep(1.0, 0.8, UV.x);
		ALBEDO = paint * 0.35;
		ALPHA = a * COLOR.a * (1.0 - smoothstep(30.0, 70.0, length(VERTEX)));
	} else if (kind == 2) {
		// soft dark patch under anything standing on the pavement, multiplied in. COLOR.a = strength
		vec2 q = abs(UV - 0.5) * 2.0;
		float a = (1.0 - smoothstep(0.35, 1.0, q.x)) * (1.0 - smoothstep(0.35, 1.0, q.y));
		ALBEDO = vec3(1.0 - a * COLOR.a);
		ALPHA = 1.0;
	} else {
		// procedural flipbook for fireballs, smoke and soft puffs. COLOR.a carries the particle's remaining life
		float life = clamp(COLOR.a, 0.0, 1.0);
		float age = 1.0 - life;
		vec2 p = UV - 0.5;
		float n = texture(noise_tex, UV * 0.55 + vec2(seed, seed * 3.1) + vec2(0.0, age * 0.35)).g;
		float n2 = texture(noise_tex, UV * 1.3 - vec2(seed * 2.0, age * 0.5)).g;
		float d = length(p) * 2.0 + (n - 0.5) * 1.1 + (n2 - 0.5) * 0.5;
		float body = smoothstep(1.0, 1.0 - softness, d) * smoothstep(1.0, 0.75, length(p) * 2.0);
		float heat = clamp((life - 0.35) * 1.8 + (n2 - 0.5) * 1.4 - d * 0.35, 0.0, 1.0) * fire;
		vec3 hot = mix(vec3(0.9, 0.16, 0.02), vec3(1.0, 0.85, 0.45), smoothstep(0.35, 0.9, heat)) * energy;
		ALBEDO = mix(COLOR.rgb, hot, smoothstep(0.02, 0.35, heat));
		float clear = 1.0;
		if (hero.w > 0.0 && VERTEX.z > hero.z - 1.5) {
			vec2 off = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy;
			clear = smoothstep(0.75, 1.5, length(off * vec2(1.0, 0.72)) / hero.w); // all the way to zero: twenty faint layers still add up to a wall
		}
		ALPHA = density * clear * body * smoothstep(0.12, 0.6, life) * mix(0.75, 1.0, heat) * smoothstep(max(1.0, across_m * 0.8), max(3.0, across_m * 3.0), -VERTEX.z);
	}
}
