shader_type spatial;
// The bought props, taken into the night: their wood goes down to the tone of our birch, wheels have been over
// it, rain has stood on it. One atlas for all pieces. Tangents come from the derivatives, so the mesh needs none.
#include "res://look/shaders/common.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic;
#include "res://look/shaders/vert.gdshaderinc"
#include "res://look/shaders/sight.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
		discard; // see-through between the lens and the rider
	}
	vec3 n = normalize(wnrm);
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float wood = smoothstep(0.012, 0.05, base.r - base.b); // steel and grip tape are blue-grey, wood is not
	vec3 col = base * mix(vec3(0.8, 0.84, 0.92), vec3(1.12, 0.88, 0.64), wood);
	col = mix(col, col * col * 2.1, wood * 0.55); // more depth between the grain and the board
	vec2 uv = abs(n.x) > abs(n.z) ? wpos.zx : wpos.xz;
	float lane = smoothstep(0.4, 0.6, texture(noise_tex, wpos.xz * 0.17).r) * smoothstep(0.6, 0.9, n.y);
	float wheel = smoothstep(0.66, 0.74, texture(noise_tex, vec2(uv.x * 4.1 + uv.y * 0.12, uv.y * 0.06)).g);
	wheel = max(wheel, smoothstep(0.68, 0.75, texture(noise_tex, vec2(uv.y * 3.3 - uv.x * 0.2, uv.x * 0.07) + 0.3).r) * 0.8);
	col = mix(col, vec3(0.03, 0.028, 0.03), wheel * lane * 0.72 * wood);
	float damp = smoothstep(0.5, 0.66, texture(noise_tex, wpos.xz * 0.08).r) * smoothstep(0.2, 0.7, n.y);
	col *= mix(0.72, 1.0, smoothstep(0.0, 0.35, wpos.y - 0.15 + (1.0 - n.y) * 0.05)); // street dirt creeps up from the foot
	ALBEDO = col * (1.0 - damp * 0.3);
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.4;
	ROUGHNESS = clamp(mix(orm.g, orm.g * 0.55, damp), 0.12, 1.0);
	METALLIC = orm.b * 0.8;
	SPECULAR = 0.35;
	EMISSION = ALBEDO * city_spill(wpos) * 0.18;
	vec3 dpx = dFdx(VERTEX); vec3 dpy = dFdy(VERTEX);
	vec2 dux = dFdx(UV); vec2 duy = dFdy(UV);
	vec3 vn = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec3 p1 = cross(dpy, vn); vec3 p2 = cross(vn, dpx);
	vec3 t = p1 * dux.x + p2 * duy.x;
	vec3 b = p1 * dux.y + p2 * duy.y;
	float k = inversesqrt(max(max(dot(t, t), dot(b, b)), 1e-12));
	vec2 m = texture(normal_tex, UV).xy * 2.0 - 1.0;
	vec3 bumped = normalize(vn + (t * m.x - b * m.y) * k * 0.9);
	NORMAL = dot(bumped, vn) > 0.0 ? bumped : vn;
}
