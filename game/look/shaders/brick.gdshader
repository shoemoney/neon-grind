shader_type spatial;
#include "common.gdshaderinc"
uniform vec3 brick_a : source_color = vec3(0.3, 0.11, 0.08);
uniform vec3 brick_b : source_color = vec3(0.16, 0.07, 0.07);
#include "brick.gdshaderinc"
#include "vert.gdshaderinc"
#include "wet.gdshaderinc"

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 uv; vec3 t; vec3 b;
	dom_axis(wpos, n, uv, t, b);
	vec3 col; vec2 nx; float rough;
	brick_surface(uv, fwidth(uv), brick_a, brick_b, col, nx, rough);
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float floor_k = smoothstep(0.93, 0.995, n.y);
	vec2 pool = pooling(uv, 0.6) * floor_k;
	nx = mix(nx * (1.0 - 0.6 * floor_k), swell(uv) + rain_rings(uv, dist) * 0.16, pool.x);
	rough = mix(mix(rough, rough * 0.6, floor_k), 0.17, pool.y);
	rough = mix(rough, 0.04, pool.x);
	col = mix(col, vec3(dot(col, vec3(0.33))) * vec3(1.15, 0.98, 1.0), floor_k * 0.55); // paving, not a red wall lying down
	col *= 1.0 - pool.y * 0.3;
	float mirror = max(pool.x * 0.8, pool.y * 0.25);
	ALBEDO = mix(col, vec3(0.34, 0.36, 0.41), mirror);
	METALLIC = mirror;
	EMISSION = col * city_spill(wpos) * floor_k * 0.55 * (1.0 - mirror);
	SPECULAR = 0.5;
	ROUGHNESS = rough;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
}
