shader_type sky;
// Low overcast lit from below by the city, horizon glow, distant lightning.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.012, 0.018, 0.045);
uniform vec3 horizon : source_color = vec3(0.075, 0.06, 0.16);
uniform vec3 glow_a : source_color = vec3(0.55, 0.1, 0.45);
uniform vec3 glow_b : source_color = vec3(0.05, 0.3, 0.7);
uniform float flash = 0.0;

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec2 uv = d.xz / (up + 0.22);
	float c = texture(noise_tex, uv * 0.14).r * 0.65 + texture(noise_tex, uv * 0.41 + 0.3).g * 0.35;
	float cloud = smoothstep(0.32, 0.75, c);
	float low = exp(-up * 4.0);
	vec3 col = mix(zenith, horizon, low);
	float side = texture(noise_tex, d.xz * 0.23 + 0.6).r;
	vec3 city = mix(glow_b, glow_a, smoothstep(0.4, 0.62, side));
	col += city * cloud * (0.12 + 0.5 * low) * 0.55;
	col += city * exp(-up * 11.0) * 0.35;
	col *= 0.75 + 0.5 * cloud;
	float bolt = smoothstep(0.55, 1.0, dot(normalize(d.xz + 1e-4), vec2(-0.6, -0.8)));
	col += vec3(0.5, 0.6, 0.9) * flash * bolt * (0.2 + cloud) * (1.0 - smoothstep(0.1, 0.7, up));
	col = mix(col, horizon * 0.35, smoothstep(0.0, -0.15, d.y));
	if (AT_CUBEMAP_PASS) {
		// signage that only reflections see: wet and polished surfaces pick up neon SSR cannot reach
		float az = atan(d.x, d.z) * 4.138; // 26 slots around the horizon
		float slot = floor(az);
		float h = fract(sin(slot * 91.73) * 4375.85);
		float h2 = fract(sin(slot * 47.11) * 2917.33);
		vec3 sign_col = h < 0.3 ? vec3(0.1, 0.71, 1.0) : (h < 0.55 ? vec3(1.0, 0.18, 0.53) : (h < 0.85 ? vec3(1.0, 0.56, 0.12) : vec3(0.2, 1.0, 0.8)));
		float bar = step(0.25, fract(az)) * step(fract(az), 0.3 + h2 * 0.45) * step(0.03, d.y) * step(d.y, 0.1 + h2 * 0.32);
		col += sign_col * bar * step(0.2, h2) * 2.2;
	}
	COLOR = col;
}
