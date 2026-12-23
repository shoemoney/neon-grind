shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
// Things that shine on the street themselves: LCD billboards and gas tubes. One text, see light.gdshaderinc.
uniform int kind = 0; // 0 poster, 1 neon
uniform sampler2D tex : source_color, hint_default_black, filter_linear_mipmap_anisotropic;
uniform float energy = 1.5;
uniform vec3 color : source_color = vec3(0.1, 0.71, 1.0);
#include "res://look/shaders/knee.gdshaderinc"

void light() {}

void fragment() {
	if (kind == 0) {
		// LCD billboard: mesh UVs, scanlines, subpixel grain and a slow refresh bar. Emissive, so it lights the street.
		float y = UV.y * 260.0;
		float aa = 1.0 - smoothstep(0.2, 0.6, fwidth(y));
		float scan = 1.0 - 0.3 * aa * (0.5 + 0.5 * sin(y * 6.28318));
		float bar = 1.0 + 0.18 * smoothstep(0.92, 1.0, fract(UV.y * 0.7 - TIME * 0.12));
		vec4 s = texture(tex, UV);
		vec3 c = vec3(texture(tex, UV + vec2(0.0015, 0.0)).r, s.g, texture(tex, UV - vec2(0.0015, 0.0)).b);
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		EMISSION = calm((c * s.a + vec3(0.004, 0.006, 0.012)) * min(energy, 1.1) * scan * bar, length(VERTEX));
	} else {
		// Gas tube: saturated halo at the silhouette, white-hot core where the surface faces the eye. Written as emission on a black surface so global illumination picks it up and tints its surroundings.
		float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
		float core = pow(facing, 5.0);
		vec3 c = mix(color * (0.55 + 0.45 * facing), mix(color, vec3(1.0), 0.75), core * 0.75);
		float hum = 1.0 + 0.025 * sin(TIME * 53.0) * sin(TIME * 7.3);
		ALBEDO = vec3(0.0);
		ROUGHNESS = 1.0;
		EMISSION = calm(c * energy * hum, length(VERTEX));
	}
}
