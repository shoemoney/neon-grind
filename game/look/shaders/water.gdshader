shader_type spatial;
#include "common.gdshaderinc"
uniform vec3 deep : source_color = vec3(0.008, 0.025, 0.035);
#include "vert.gdshaderinc"

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 p = wpos.xz;
	vec2 a = texture(soft_tex, p * 0.11 + TIME * vec2(0.012, 0.03)).rg - 0.5;
	vec2 b = texture(soft_tex, p * 0.29 - TIME * vec2(0.025, 0.018)).rg - 0.5;
	vec2 c = texture(soft_tex, p * 0.81 + TIME * vec2(-0.06, 0.05)).rg - 0.5;
	vec2 nx = a * 0.22 + b * 0.16 + c * 0.08;
	ALBEDO = vec3(0.24, 0.34, 0.4);
	EMISSION = deep * city_spill(wpos);
	ROUGHNESS = 0.03;
	METALLIC = 0.85;
	SPECULAR = 0.7;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), nx), 0.0)).xyz);
}
