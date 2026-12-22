// Wind-up telegraph: a 2.5 cm arc on the ground that closes as the blow comes in. No fill, no bloom.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
instance uniform float progress = 0.0;
instance uniform float radius = 0.8;

void fragment() {
	// the quad is 2 * (radius + 0.05) metres wide
	vec2 p = (UV - 0.5) * 2.0 * (radius + 0.05);
	float d = abs(length(p) - radius);
	float line = 1.0 - smoothstep(0.0125, 0.02, d);
	float a = fract(atan(p.x, -p.y) / TAU);
	float on = step(a, progress);
	ALBEDO = tint.rgb;
	// a faint full circle shows where it will close
	ALPHA = line * mix(0.22, 0.95, on);
}
