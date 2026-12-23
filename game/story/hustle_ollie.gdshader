shader_type spatial;
// Five boards over a stack of money, lit one after the other like an old motel sign.
render_mode unshaded, cull_disabled;
uniform sampler2D art : source_color, filter_linear_mipmap;

void fragment() {
	vec3 c = pow(texture(art, UV).rgb, vec3(1.5)); // richer than the picture: the night grade pales it
	float beat = mod(TIME * 3.2, 8.0);
	float lane = floor(UV.x * 5.0);
	float on = smoothstep(lane - 0.25, lane + 0.05, beat) * (1.0 - smoothstep(lane + 0.95, lane + 1.35, beat));
	on = max(on, step(4.0, lane) * step(4.0, beat) * (0.55 + 0.45 * cos(beat * 6.2832))); // it lands and blinks
	float cash = step(0.40, UV.x) * step(UV.x, 0.60) * smoothstep(0.62, 0.66, UV.y);
	float lit = mix(mix(0.13, 1.0, on), 0.42, cash);
	ALBEDO = vec3(0.004, 0.006, 0.012) + c * lit * 1.5;
}
