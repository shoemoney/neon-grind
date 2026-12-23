shader_type spatial;
// A drop that stands on black steel: clear in the middle, the lamp caught twice, light along its lower edge.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
uniform float lamp = 1.0;
uniform vec3 tone : source_color = vec3(0.55, 0.78, 1.0);

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = pow(1.0 - clamp(n.z, 0.0, 1.0), 2.0);
	float spark = smoothstep(0.93, 0.99, dot(n, normalize(vec3(-0.35, 0.62, 0.7))));
	float pool = smoothstep(0.55, 0.98, dot(n, normalize(vec3(0.35, -0.72, 0.6)))); // the light goes through and gathers below
	ALBEDO = tone * (0.03 + pool * 0.55 + edge * 0.22) * lamp + vec3(0.95, 0.98, 1.0) * spark * 2.4 * lamp;
	ALPHA = clamp(0.30 + pool * 0.5 + spark + edge * 0.35, 0.0, 1.0);
}
