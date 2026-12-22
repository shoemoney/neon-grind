shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
// Gas tube: saturated halo at the silhouette, white-hot core where the surface faces the eye.
// Written as emission on a black surface so global illumination picks it up and tints its surroundings.
uniform vec3 color : source_color = vec3(0.1, 0.71, 1.0);
uniform float energy = 3.0;
#include "knee.gdshaderinc"

void fragment() {
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float core = pow(facing, 5.0);
	vec3 c = mix(color * (0.55 + 0.45 * facing), mix(color, vec3(1.0), 0.75), core * 0.75);
	float hum = 1.0 + 0.025 * sin(TIME * 53.0) * sin(TIME * 7.3);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	EMISSION = calm(c * energy * hum, length(VERTEX));
}

void light() {}
