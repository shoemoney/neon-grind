// Contact flash on a camera-facing quad. Mode 0: a burst thrown along the blow like a comb, white core,
// coloured body, dark rim. Mode 1: a broken shock ring. Both are over in a few frames.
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
		// eleven uneven teeth, long on the side the blow travels to
		float k = (a / TAU + 0.5) * 11.0;
		float tooth = pow(1.0 - abs(fract(k) - 0.5) * 2.0, 2.4);
		float bias = pow(0.5 + 0.5 * cos(a), 1.7);
		float len = mix(0.26, 1.0, bias) * mix(0.6, 1.0, hash(floor(k) + 3.0));
		float reach = mix(0.24, len, tooth) * mix(0.7, 1.0, min(1.0, age * 5.0));
		// eaten away from the middle as it dies
		float hole = max(0.0, age - 0.35) * 1.5;
		float body = step(r, reach) * step(hole, r + 0.001);
		float rim = step(r, reach + 0.05) * step(hole - 0.05, r);
		float core = step(r, reach * 0.55 * (1.0 - age));
		ALBEDO = mix(vec3(0.02, 0.01, 0.03), mix(tint.rgb * 1.1, vec3(1.7), core), body);
		ALPHA = max(body, rim * 0.75) * (1.0 - smoothstep(0.75, 1.0, age));
	} else {
		float at = mix(0.25, 0.92, 1.0 - pow(1.0 - age, 3.0));
		float w = 0.045 * (1.0 - age);
		float gap = step(0.28, hash(floor((a / TAU + 0.5) * 14.0)));
		float ring = step(abs(r - at), w) * gap;
		ALBEDO = mix(tint.rgb, vec3(1.3), 0.45);
		ALPHA = ring * (1.0 - age) * 0.6;
	}
}
