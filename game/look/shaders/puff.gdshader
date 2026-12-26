shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// Dust and vapour that catches the light around it. COLOR.a carries the particle's remaining life.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float glow = 0.12;
uniform float volume = 0.0; // 1: a ball with a lit and a dark side (smoke); 0: vapour, bright from any side
uniform float dense = 1.0; // smoke: how much one cloud covers at its thickest
uniform vec4 clear_of = vec4(0.0); // smoke: view-space centre and radius of the man behind it who has to be seen (Voss)
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider
varying float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618034);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float life = clamp(COLOR.a, 0.0, 1.0);
	float n = texture(noise_tex, UV * 0.6 + vec2(seed, seed * 3.1) + vec2(0.0, (1.0 - life) * 0.3)).g;
	float fine = texture(noise_tex, UV * 1.9 + vec2(seed * 5.3, seed) + vec2(0.0, (1.0 - life) * 0.7)).g;
	n = mix(n, fine, volume * 0.45); // smoke is torn and billows, vapour is soft
	float d = length(UV - 0.5) * 2.0 + (n - 0.5) * mix(0.9, 2.2, volume);
	vec2 out_ = (UV - 0.5) * vec2(2.0, -2.0) + (n - 0.5) * 0.7;
	NORMAL = normalize(vec3(out_, 0.75));
	ALBEDO = COLOR.rgb * mix(1.0, 0.35 + 1.3 * n, volume);
	AO = 1.0 - 0.8 * volume; // the light of the sky on every side of it made it a white ball
	EMISSION = COLOR.rgb * glow;
	float body = smoothstep(1.0, 0.1, d) * min(life * 1.3, 1.0);
	if (volume > 0.0) {
		// it thins out from the first moment and tears open from the middle
		float r = length(UV - 0.5) * 2.0;
		float age = 1.0 - life;
		float thick = 1.05 - r + (n - 0.5) * 1.5 - age * 0.95 - (1.0 - smoothstep(0.0, 0.7, r)) * age * 0.7;
		body = mix(body, smoothstep(0.0, 0.6, thick) * smoothstep(0.0, 0.45, life), volume);
		if (clear_of.w > 0.0 && VERTEX.z > clear_of.z) {
			vec2 off = VERTEX.xy * (clear_of.z / VERTEX.z) - clear_of.xy;
			body *= smoothstep(0.6, 1.3, length(off) / clear_of.w);
		}
	}
	ALPHA = body * dense * smoothstep(1.0, 0.7, length(UV - 0.5) * 2.0) * smoothstep(0.6, 2.4, -VERTEX.z);
	if (hero.w > 0.0 && VERTEX.z > hero.z - 0.4) { // nearer the lens than his back: it opens round him
		vec2 near_him = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy;
		ALPHA *= smoothstep(0.7, 1.4, length(near_him * vec2(1.0, 0.72)) / hero.w);
	}
}

void light() {
	// scatter from any side, like a cloud of droplets
	float side = clamp(dot(NORMAL, LIGHT) * 0.6 + 0.4, 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * mix(0.45, side * side, volume);
	float most = max(DIFFUSE_LIGHT.r, max(DIFFUSE_LIGHT.g, DIFFUSE_LIGHT.b));
	DIFFUSE_LIGHT *= min(1.0, mix(1.6, 0.8, volume) / max(most, 0.001)); // ten lamps on one cloud: their colour, not their sum
}
