shader_type spatial;
// Every flat accent colour (paint, cloth, brass, leaves, lamps) in one material.
// COLOR.rgb = sRGB colour, COLOR.a = self-light / 4.
#include "res://look/shaders/sight.gdshaderinc"

varying vec3 wnrm;

void vertex() {
	wnrm = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
		discard; // see-through between the lens and the rider
	}
	vec3 c = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = c;
	ROUGHNESS = 0.55;
	METALLIC = 0.15;
	EMISSION = c * COLOR.a * 4.0;
}
