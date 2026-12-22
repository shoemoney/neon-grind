shader_type spatial;
render_mode unshaded;
// Look's neon tube (look/shaders/neon.gdshader) with colour and energy per vertex, so every neon
// colour in a district shares one draw call. COLOR.rgb = sRGB colour, COLOR.a = energy / 4.
#include "res://look/shaders/knee.gdshaderinc"
#include "res://look/shaders/sight.gdshaderinc"

varying vec3 wnrm;

void vertex() {
	wnrm = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
		discard; // see-through between the lens and the rider
	}
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float core = pow(facing, 5.0);
	vec3 c = mix(color * (0.55 + 0.45 * facing), mix(color, vec3(1.0), 0.75), core * 0.75);
	float hum = 1.0 + 0.025 * sin(TIME * 53.0) * sin(TIME * 7.3);
	ALBEDO = calm(c * COLOR.a * 4.0 * hum, length(VERTEX));
}
