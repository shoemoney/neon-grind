// White-hot impact star (mode 0) and directional slash (mode 1), drawn on a quad that faces the camera.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
instance uniform float age = 0.0;
instance uniform float angle = 0.0;
uniform int mode = 0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float c = cos(angle);
	float s = sin(angle);
	p = mat2(vec2(c, -s), vec2(s, c)) * p;
	float fade = 1.0 - age;
	float v;
	if (mode == 0) {
		float r = length(p);
		float a = atan(p.y, p.x);
		float spikes = pow(abs(cos(a * 4.0)), 18.0) * 0.75 + pow(abs(cos(a * 2.0)), 40.0) * 0.25;
		float reach = 0.16 + spikes * (0.35 + age * 0.6);
		v = smoothstep(reach, reach * 0.55, r);
	} else {
		float taper = max(0.0, 1.0 - p.x * p.x);
		v = smoothstep(0.11 * taper * fade, 0.0, abs(p.y - p.x * p.x * 0.22)) * step(0.02, taper);
	}
	vec3 hot = mix(tint.rgb * 2.0, vec3(3.0), smoothstep(0.55, 1.0, v) * fade);
	ALBEDO = hot * v * fade;
	ALPHA = 1.0;
}
