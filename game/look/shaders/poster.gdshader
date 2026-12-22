shader_type spatial;
render_mode specular_disabled, ambient_light_disabled;
// LCD billboard: mesh UVs, scanlines, subpixel grain and a slow refresh bar. Emissive, so it lights the street.
uniform sampler2D tex : source_color, hint_default_black, filter_linear_mipmap_anisotropic;
uniform float energy = 1.5;
#include "knee.gdshaderinc"

void fragment() {
	float y = UV.y * 260.0;
	float aa = 1.0 - smoothstep(0.2, 0.6, fwidth(y));
	float scan = 1.0 - 0.3 * aa * (0.5 + 0.5 * sin(y * 6.28318));
	float bar = 1.0 + 0.18 * smoothstep(0.92, 1.0, fract(UV.y * 0.7 - TIME * 0.12));
	vec4 s = texture(tex, UV);
	vec3 c = vec3(texture(tex, UV + vec2(0.0015, 0.0)).r, s.g, texture(tex, UV - vec2(0.0015, 0.0)).b);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 1.0;
	EMISSION = calm((c * s.a + vec3(0.004, 0.006, 0.012)) * min(energy, 1.1) * scan * bar, length(VERTEX));
}

void light() {}
