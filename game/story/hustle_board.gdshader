shader_type spatial;
// The board behind the medals: midnight felt in the light of four picture lamps, a brass line round it.
uniform vec2 size = vec2(13.4, 2.66);

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }

void fragment() {
	vec2 m = UV * size; // metres from the upper left corner
	float fade = 1.0 - smoothstep(0.004, 0.02, fwidth(m.x)); // the weave goes before it can shimmer
	float weave = mix(0.5, hash(floor(m * 160.0)), fade);
	vec3 felt = vec3(0.014, 0.024, 0.05) * (0.75 + 0.5 * weave);
	float lane = (fract(UV.x * 4.0) - 0.5) * size.x * 0.25;
	float wide = 0.34 + m.y * 0.5;
	float pool = exp(-lane * lane / (wide * wide)) * exp(-m.y * 0.62) * smoothstep(-0.1, 0.25, m.y);
	vec2 e = min(m, size - m);
	float d = min(e.x, e.y);
	float w = fwidth(d);
	float brass = smoothstep(0.075 - w, 0.075, d) * (1.0 - smoothstep(0.105, 0.105 + w, d));
	ALBEDO = mix(felt, vec3(0.7, 0.45, 0.16), brass);
	METALLIC = brass * 0.6;
	ROUGHNESS = mix(0.95, 0.35, brass);
	EMISSION = vec3(1.0, 0.7, 0.36) * pool * mix(0.13, 0.6, brass) * (0.85 + 0.3 * weave) + vec3(0.4, 0.25, 0.08) * brass * 0.12;
}
