// The brute's guard: a faint lattice on the raised shield that flares where and when it is struck.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
instance uniform float hit = 0.0;
instance uniform float up = 1.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	vec2 g = abs(fract(vec2(p.x * 2.5 + p.y * 2.5, p.x * 2.5 - p.y * 2.5)) - 0.5);
	float lattice = step(0.43, max(g.x, g.y));
	float edge = step(0.9, max(abs(p.x), abs(p.y)));
	float wave = step(abs(length(p) - (1.0 - hit) * 1.5), 0.16) * step(0.02, hit);
	vec3 cool = vec3(0.36, 0.44, 0.60); // worn steel, not a goal net: it only lights up when struck
	ALBEDO = mix(cool * 0.8, vec3(1.5), max(wave, hit * hit * 0.7));
	ALPHA = up * max(edge * 0.5, max(lattice * (0.10 + hit * 0.86), wave * 0.9)) + hit * 0.3 * up;
}
