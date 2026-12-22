// Contact flash on a camera-facing quad. Mode 0: a white-hot point and thin rays that leave it along the blow,
// each as long as it likes, cooling to the tint. Mode 1: a broken shock ring. Mode 2: a glint on steel, four thin rays. All are over in a few frames.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
instance uniform float age = 0.0;
instance uniform float angle = 0.0;
uniform int mode = 0;

float hash(float n) { return fract(sin(n * 91.7) * 4375.5); }

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float c = cos(angle);
	float s = sin(angle);
	p = mat2(vec2(c, -s), vec2(s, c)) * p;
	float r = length(p);
	float a = atan(p.y, p.x);
	if (mode == 0) {
		float k = (a / TAU + 0.5) * 19.0;
		float id = floor(k);
		float len = mix(0.2, 1.0, pow(0.5 + 0.5 * cos(a), 2.0)) * mix(0.35, 1.0, hash(id + 3.0));
		float head = len * (1.0 - pow(1.0 - min(1.0, age * 2.6 + 0.35), 2.0));
		float tail = len * max(0.0, age - 0.12) * 1.15;
		float along = clamp((r - tail) / max(head - tail, 0.001), 0.0, 1.0);
		float off = abs(fract(k) - 0.5 + (hash(id + 11.0) - 0.5) * 0.5) * r * TAU / 19.0;
		float w = 0.03 * sin(along * 3.14159) * mix(0.5, 1.0, hash(id + 7.0)) + 0.0005;
		float ray = smoothstep(w, w * 0.25, off) * step(tail, r) * step(r, head);
		float core = exp(-r * r * mix(42.0, 130.0, age)) * (1.0 - age);
		float heat = clamp(max(ray * (1.0 - along * 0.6), core * 1.5) * (1.15 - age), 0.0, 1.0);
		ALBEDO = mix(tint.rgb * 0.9, vec3(1.9, 1.8, 1.65), smoothstep(0.3, 0.85, heat));
		ALPHA = clamp(ray + core * 1.3, 0.0, 1.0) * (1.0 - smoothstep(0.7, 1.0, age));
	} else if (mode == 2) {
		float k = sin(min(1.0, age * 1.15) * PI);
		vec2 q = abs(p) / max(0.001, k);
		float ray = max((1.0 - q.x) * step(q.y, 0.075 * (1.0 - q.x)), (0.62 - q.y) * step(q.x, 0.075 * (0.62 - q.y)));
		float heart = step(length(q), 0.13);
		ALBEDO = mix(tint.rgb * 1.2, vec3(1.8), max(heart, step(0.45, ray)));
		ALPHA = max(heart, step(0.001, ray));
	} else {
		float at = mix(0.25, 0.92, 1.0 - pow(1.0 - age, 3.0));
		float w = 0.045 * (1.0 - age);
		float gap = step(0.28, hash(floor((a / TAU + 0.5) * 14.0)));
		float ring = step(abs(r - at), w) * gap;
		ALBEDO = mix(tint.rgb, vec3(1.3), 0.45);
		ALPHA = ring * (1.0 - age) * 0.6;
	}
}
