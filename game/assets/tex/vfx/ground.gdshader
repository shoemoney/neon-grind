shader_type spatial;
render_mode blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, unshaded, fog_disabled;
// Everything a blast or a fire leaves flat on the street. what: 0 burning fuel, 1 the mirror of a fire in wet asphalt,
// 2 the ring that runs through the puddles, 3 scorch, 4 flash of light on the ground.
uniform int what = 0;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
instance uniform float age = 0.0; // 0 to 1 over its life
instance uniform float power = 1.0;
instance uniform float seed = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float fade = smoothstep(0.5, 1.6, -VERTEX.z);
	if (what == 0) {
		// fuel on wet stone: dark and glossy, torn at the edge, with tongues of flame crawling over it
		float n = texture(noise_tex, p * 0.35 + seed).g;
		float fine = texture(noise_tex, p * 1.15 - seed).g;
		float flow = texture(noise_tex, p * 0.9 + vec2(seed, -TIME * 0.35)).g;
		float flow2 = texture(noise_tex, p * 1.6 + vec2(-TIME * 0.22, seed)).g;
		float spread = 1.0 - pow(1.0 - clamp(age * 9.0, 0.0, 1.0), 3.0);
		float die = smoothstep(0.62, 1.0, age);
		float edge = spread * (0.85 + (n - 0.5) * 1.5 + (fine - 0.5) * 0.7) - die * (0.3 + (flow - 0.5));
		float in_ = smoothstep(edge, edge - 0.22, r);
		float lick = smoothstep(0.56, 0.8, flow * 0.6 + flow2 * 0.6 - 0.1) * (1.0 - die);
		float rim = smoothstep(0.1, 0.0, abs(r - edge + 0.1)) * smoothstep(0.45, 0.65, flow2) * (1.0 - die);
		vec3 c = vec3(1.0, 0.27, 0.015) * (lick * 1.5 + rim * 1.3) + vec3(1.0, 0.72, 0.28) * smoothstep(0.78, 0.95, flow) * (1.0 - die);
		float al = in_ * 0.62 * (1.0 - smoothstep(0.92, 1.0, age));
		// where it bites: one hot line, round and steady, for as long as it bites (blast.gd Pool.burning)
		float line = smoothstep(0.045, 0.015, abs(r - 0.87 * spread + (fine - 0.5) * 0.02)) * step(age, 0.72);
		float beat = 0.85 + 0.15 * sin(TIME * 9.0);
		ALBEDO = mix(c * in_ * power + vec3(0.012, 0.007, 0.004) * al, vec3(1.9, 0.2, 0.07) * beat, line) * fade;
		ALPHA = max(al, line * 0.95) * fade;
	} else if (what == 1) {
		// stretched toward the eye and torn by the ripples of the wet: a mirror on a road
		float ripple = texture(noise_tex, vec2(p.x * 0.5 + seed, p.y * 3.1 + TIME * 0.5)).g - 0.5;
		float x = p.x + ripple * 0.5;
		float torn = smoothstep(0.34, 0.66, texture(noise_tex, vec2(p.x * 1.7 - seed, p.y * 1.1 - TIME * 0.22)).g);
		float body = exp(-x * x * 5.0) * smoothstep(1.0, 0.0, abs(p.y)) * (0.25 + torn * 1.2);
		vec3 c = mix(vec3(0.6, 0.1, 0.005), vec3(1.0, 0.48, 0.1), body);
		ALBEDO = c * body * power * fade;
		ALPHA = 0.0;
	} else if (what == 2) {
		float n = texture(noise_tex, p * 0.45 + seed).g;
		float out_ = 1.0 - pow(1.0 - age, 2.5);
		float d = r + (n - 0.5) * 0.12;
		float ring = smoothstep(0.035, 0.0, abs(d - out_ * 0.94)) + 0.45 * smoothstep(0.025, 0.0, abs(d - out_ * 0.66));
		float wet = 0.35 + 0.65 * smoothstep(0.42, 0.62, texture(noise_tex, p * 0.8 - seed).g);
		ALBEDO = vec3(0.55, 0.66, 0.85) * ring * wet * (1.0 - age) * power * fade;
		ALPHA = 0.0;
	} else if (what == 3) {
		float n = texture(noise_tex, p * 0.6 + seed).g;
		float fine = texture(noise_tex, p * 2.3 - seed).g;
		float a = atan(p.y, p.x);
		float ray = texture(noise_tex, vec2(a * 1.3, seed)).g;
		float black = smoothstep(1.0, 0.25, r + (n - 0.5) * 0.9 + (fine - 0.5) * 0.45 - (ray - 0.5) * 0.7);
		float ember = smoothstep(0.66, 0.8, fine) * black * smoothstep(0.55, 0.0, age) * step(r, 0.6);
		float al = black * 0.86 * smoothstep(1.0, 0.7, age) * fade;
		ALBEDO = vec3(1.0, 0.28, 0.03) * ember * 2.0 + vec3(0.006, 0.005, 0.005) * al;
		ALPHA = al;
	} else {
		float body = exp(-r * r * 3.5) * smoothstep(1.0, 0.7, r);
		ALBEDO = vec3(1.0, 0.55, 0.2) * body * (1.0 - age) * power * fade;
		ALPHA = 0.0;
	}
}
