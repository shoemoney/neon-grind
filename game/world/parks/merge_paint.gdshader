shader_type spatial;
// Every flat accent colour (paint, cloth, brass, leaves, lamps) in one material.
// COLOR.rgb = sRGB colour, COLOR.a = self-light / 4.

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c;
	ROUGHNESS = 0.55;
	METALLIC = 0.15;
	EMISSION = c * COLOR.a * 4.0;
}
