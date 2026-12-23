// The brute's shield when it is struck: a wave of light runs out over the plate from the middle and the edge rings.
// Between blows there is nothing here: the shield itself is steel (gear.gd).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
instance uniform float hit = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p * vec2(0.8, 1.0));
	float at = (1.0 - hit) * 1.5;
	float wave = smoothstep(0.13, 0.0, abs(r - at)) * step(0.02, hit);
	float edge = smoothstep(0.8, 1.0, max(abs(p.x), abs(p.y))) * hit;
	ALBEDO = mix(vec3(0.5, 0.66, 1.0), vec3(0.95, 1.05, 1.25), wave);
	ALPHA = wave * hit * 0.35 + edge * 0.4 + pow(hit, 6.0) * 0.25;
}
