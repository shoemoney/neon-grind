shader_type spatial;
#include "common.gdshaderinc"
uniform vec3 brick_a : source_color = vec3(0.3, 0.11, 0.08);
uniform vec3 brick_b : source_color = vec3(0.16, 0.07, 0.07);
#include "brick.gdshaderinc"
#include "vert.gdshaderinc"

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 uv; vec3 t; vec3 b;
	dom_axis(wpos, n, uv, t, b);
	vec3 col; vec2 nx; float rough;
	brick_surface(uv, fwidth(uv), brick_a, brick_b, col, nx, rough);
	ALBEDO = col;
	ROUGHNESS = rough;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
}
