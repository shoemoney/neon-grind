shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// The dust a heavy blow knocks off the street: a thin torn ring that runs outward along the floor, lit by whatever
// lamp or sign is there. It lies under every body, so it hides nobody.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
instance uniform float age = 0.0;
instance uniform float power = 0.4;
instance uniform float seed = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float a = atan(p.y, p.x) / TAU;
	float n = texture(noise_tex, vec2(a * 3.0 + seed, r * 0.7 - age * 0.4)).g;
	float front = mix(0.3, 0.88, 1.0 - pow(1.0 - age, 3.0));
	float off = r - front + (n - 0.5) * 0.16;
	// a sharp leading edge and a short tail behind it
	float band = smoothstep(0.05, 0.0, off) * smoothstep(-0.17, 0.0, off);
	ALBEDO = vec3(0.5, 0.45, 0.42);
	EMISSION = ALBEDO * 0.1;
	ALPHA = band * smoothstep(0.15, 0.55, n) * power * (1.0 - smoothstep(0.35, 1.0, age)) * smoothstep(1.0, 0.85, r);
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.45;
	float most = max(DIFFUSE_LIGHT.r, max(DIFFUSE_LIGHT.g, DIFFUSE_LIGHT.b));
	DIFFUSE_LIGHT *= min(1.0, 1.1 / max(most, 0.001)); // their colour, not their sum
}
