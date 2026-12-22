// Wind-up telegraph: a hard-edged arc that closes as the blow comes in, over a darkened floor so it
// reads through any light show. Mixed, never added: it cannot bloom.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float width = 0.02; // half the line, metres
uniform float shade = 0.3;
instance uniform float progress = 0.0;
instance uniform float radius = 0.8;

void fragment() {
	// the quad is 2 * (radius + 0.12) metres wide
	vec2 p = (UV - 0.5) * 2.0 * (radius + 0.12);
	float r = length(p);
	float d = abs(r - radius);
	float line = 1.0 - smoothstep(width * 0.8, width, d);
	float border = 1.0 - smoothstep(width * 1.7, width * 1.9, d);
	float a = fract(atan(p.x, -p.y) / TAU);
	float on = step(a, progress);
	// the danger also grows out from the middle, so time left reads without following the arc round
	float grow = step(r, radius * progress) * step(r, radius);
	float dark = step(r, radius) * shade;
	vec3 col = mix(vec3(0.015, 0.0, 0.0), tint.rgb * 0.2, grow * 0.6);
	float alpha = max(dark + grow * shade * 0.2, border * 0.7);
	col = mix(col, tint.rgb * mix(0.55, 1.15, on), line);
	ALBEDO = col;
	ALPHA = max(alpha, line * mix(0.6, 1.0, on));
}
