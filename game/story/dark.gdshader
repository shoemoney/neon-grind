// Lights out in one district, for the blackout and the EMP: everything inside lo..hi goes to a fifth. People keep an
// edge in the colour of their side, a lit visor and whatever glows on them, so a fight stays readable.
shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform vec3 lo;
uniform vec3 hi;
uniform int count = 0;
uniform vec4 head[24]; // xyz, w: height of the head over the feet
uniform vec4 tint[24]; // rgb of his side, a: 1 when he wears a visor
uniform vec4 facing[24]; // xz

vec3 spot(mat4 inv_p, mat4 inv_v, vec2 uv) {
	vec4 view = inv_p * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return (inv_v * vec4(view.xyz / view.w, 1.0)).xyz;
}

float away(mat4 inv_p, vec2 uv) {
	vec4 view = inv_p * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return -view.z / view.w;
}

void fragment() {
	vec3 seen = texture(screen_tex, SCREEN_UV).rgb;
	vec3 world = spot(INV_PROJECTION_MATRIX, INV_VIEW_MATRIX, SCREEN_UV);
	vec3 inside = step(lo, world) * step(world, hi);
	float dark = inside.x * inside.y * inside.z;
	vec3 night = seen * vec3(0.2, 0.24, 0.4);
	int who = -1;
	for (int i = 0; i < count; i++) {
		vec3 d = world - head[i].xyz;
		if (dot(d.xz, d.xz) < 0.5 && d.y < 0.4 && d.y > 0.06 - head[i].w) {
			who = i;
			break;
		}
	}
	if (who >= 0) {
		float z = away(INV_PROJECTION_MATRIX, SCREEN_UV);
		vec2 px = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) / 900.0;
		float edge = 0.0;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7854;
			vec2 off = vec2(cos(a), sin(a)) * px;
			// a lamp from high on the right: full there, a breath on the far side
			float side = 0.12 + 0.88 * smoothstep(-0.1, 0.9, dot(vec2(cos(a), sin(a)), vec2(0.6, -0.8)));
			edge = max(edge, side * step(z + 0.35, away(INV_PROJECTION_MATRIX, SCREEN_UV + off * 1.6)));
			edge = max(edge, side * 0.45 * step(z + 0.35, away(INV_PROJECTION_MATRIX, SCREEN_UV + off * 4.0)));
			edge = max(edge, side * 0.16 * step(z + 0.35, away(INV_PROJECTION_MATRIX, SCREEN_UV + off * 8.0)));
		}
		float glows = smoothstep(0.5, 1.0, max(seen.r, max(seen.g, seen.b)));
		night = mix(seen * vec3(0.3, 0.33, 0.46), seen, glows) + tint[who].rgb * edge * 1.25;
		vec3 d = world - head[who].xyz;
		float front = dot(normalize(d.xz + vec2(0.0001)), facing[who].xz);
		night += tint[who].rgb * tint[who].a * 3.0 * smoothstep(0.045, 0.02, abs(d.y - 0.07)) * smoothstep(0.25, 0.6, front) * step(length(d), 0.24);
	}
	ALBEDO = mix(seen, night, dark);
}
