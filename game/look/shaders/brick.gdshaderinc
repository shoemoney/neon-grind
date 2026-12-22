void brick_surface(vec2 uv, vec2 fw, vec3 ca, vec3 cb, out vec3 col, out vec2 nx, out float rough) {
	vec2 g = uv / vec2(0.24, 0.08);
	g.x += 0.5 * mod(floor(g.y), 2.0);
	vec3 h = hash32(floor(g));
	vec2 d = (abs(fract(g) - 0.5) - 0.5) * vec2(0.24, 0.08);
	float far = smoothstep(0.015, 0.06, max(fw.x, fw.y));
	float mortar = max(aa_line(d.x, 0.006, fw.x), aa_line(d.y, 0.006, fw.y));
	vec4 big = texture(noise_tex, uv * 0.09);
	vec4 soft = texture(soft_tex, uv * 0.9);
	col = mix(cb, ca, mix(h.x, 0.5, far)) * (0.75 + soft.b * 0.5) * (0.7 + big.r * 0.6);
	col = mix(col, vec3(0.13, 0.12, 0.12), mix(mortar, 0.18, far));
	float grime = smoothstep(0.45, 0.8, texture(noise_tex, vec2(uv.x * 0.4, uv.y * 0.03)).g);
	col *= 1.0 - grime * 0.55;
	nx = ((soft.rg * 2.0 - 1.0) * 0.3 + sign(fract(g) - 0.5) * vec2(aa_line(d.x, 0.012, fw.x), aa_line(d.y, 0.012, fw.y)) * 0.35) * (1.0 - far);
	rough = mix(0.62, 0.3, smoothstep(0.4, 0.7, big.g));
}
