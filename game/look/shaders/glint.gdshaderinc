// A line of light lying on the street: only where the ground really is, and brightest where it is wet.
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
#ifdef WETNESS
uniform sampler2D ground_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
#endif
uniform vec3 color : source_color = vec3(0.7, 0.85, 1.0);
uniform float energy = 1.0;

void fragment() {
	vec4 seen = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
	float gap = abs(seen.z / seen.w - VERTEX.z); // over an edge or cut by a bank there is nothing to lie on
	float lies = 1.0 - smoothstep(0.12, 0.4, gap);
#ifdef WETNESS
	float wet = mix(0.03, 1.0, 1.0 - smoothstep(0.08, 0.34, texture(ground_tex, SCREEN_UV).w)); // damp asphalt is not wet
#else
	float wet = 0.6;
#endif
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float along = sin(UV.y * 3.14159);
	ALBEDO = color * energy;
	ALPHA = across * along * wet * lies * COLOR.a * smoothstep(0.7, 1.9, -VERTEX.z);
}
