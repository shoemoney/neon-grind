// Wind-up telegraph: a hard-edged arc that closes as the blow comes in, over a darkened floor so it
// reads through any light show. Mixed, never added: it cannot bloom.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float width = 0.02; // half the line, metres
uniform float shade = 0.3;
instance uniform float progress = 0.0;
instance uniform float radius = 0.8;
instance uniform vec2 lane = vec2(0.0); // width and length in metres: then the quad is a path, start at its near end

void fragment() {
	if (lane.x > 0.0) {
		// The path of a charge: a dim bed that fills from him to where the blow falls, two hairlines and one arrow head
		// riding the front of the filling. Both ends are drawn out to nothing, so it is never a bar across the yard.
		float x = (UV.x - 0.5) * lane.x;
		float z = (1.0 - UV.y) * lane.y;
		float ends = smoothstep(0.2, 1.1, z) * (1.0 - smoothstep(lane.y - 1.4, lane.y - 0.1, z));
		float inside = step(abs(x), lane.x * 0.5 - 0.03);
		float front = progress * lane.y * 0.92;
		float edge = 1.0 - smoothstep(width * 0.9, width * 1.1, abs(abs(x) - (lane.x * 0.5 - 0.06)));
		float head = front - abs(x) * 0.75;
		float arrow = (1.0 - smoothstep(width * 1.6, width * 1.9, abs(z - head))) * step(abs(x), lane.x * 0.32);
		float filled = step(z, head) * smoothstep(head - 3.0, head, z);
		ALBEDO = mix(mix(vec3(0.015, 0.0, 0.0), tint.rgb * 0.45, filled * 0.7), tint.rgb * 1.1, max(edge, arrow));
		ALPHA = inside * ends * max(max(shade * 0.55 + filled * 0.22, edge * mix(0.35, 0.8, progress)), arrow * 0.95);
	} else {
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
		float dark = step(r, radius) * shade * mix(1.0, 0.55, smoothstep(1.5, 3.0, radius)); // a wide one stays light
		vec3 col = mix(vec3(0.015, 0.0, 0.0), tint.rgb * 0.2, grow * 0.5);
		float alpha = max(dark + grow * shade * 0.2, border * 0.7);
		col = mix(col, tint.rgb * mix(0.55, 1.15, on), line);
		ALBEDO = col;
		ALPHA = max(alpha, line * mix(0.6, 1.0, on));
	}
}
