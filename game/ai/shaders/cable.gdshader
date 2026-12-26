shader_type spatial;
// A thick rubber power line. UV.x is metres from the transformer; light runs along it toward what it feeds.
instance uniform float live = 1.0;

void fragment() {
	float clamp_ = step(0.93, fract(UV.x / 1.7));
	ALBEDO = mix(vec3(0.022, 0.022, 0.028), vec3(0.42, 0.29, 0.09), clamp_);
	METALLIC = 0.7 * clamp_;
	ROUGHNESS = mix(0.38, 0.3, clamp_);
	float run = fract((UV.x - TIME * 5.0) / 3.2);
	float pulse = smoothstep(0.55, 0.92, run) * (1.0 - smoothstep(0.92, 1.0, run));
	float seam = 1.0 - smoothstep(0.08, 0.2, abs(UV.y - 0.5));
	EMISSION = vec3(0.1, 0.62, 1.0) * live * (1.0 - clamp_) * seam * (0.12 + 2.4 * pulse);
}
