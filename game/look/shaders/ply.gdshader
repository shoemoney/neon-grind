shader_type spatial;
// Birch ramp ply: 1.22 x 2.44 sheets, seams, screws, grain and wheel scuffs.
#include "common.gdshaderinc"
uniform vec3 wood : source_color = vec3(0.46, 0.31, 0.18);
#include "vert.gdshaderinc"

void fragment() {
	vec3 n = normalize(wnrm);
	vec2 uv; vec3 t; vec3 b;
	dom_axis(wpos, n, uv, t, b);
	vec2 fw = fwidth(uv);
	vec2 sh = vec2(1.22, 2.44);
	vec2 g = uv / sh;
	g.y += 0.5 * mod(floor(g.x), 2.0);
	vec3 h = hash32(floor(g));
	vec2 d = (abs(fract(g) - 0.5) - 0.5) * sh;
	float warp = texture(noise_tex, uv * vec2(0.4, 0.11) + h.xy).g;
	float grain = texture(noise_tex, vec2(uv.x * 1.6 + warp * 0.7, uv.y * 0.09) + h.yz).g;
	float ring = smoothstep(0.35, 0.65, fract(grain * 5.0));
	vec3 col = wood * (0.78 + h.x * 0.35) * (0.82 + ring * 0.22 + grain * 0.2);
	float joint = max(aa_line(d.x, 0.005, fw.x), aa_line(d.y, 0.005, fw.y));
	vec2 sp = vec2((fract(uv.x / 0.305) - 0.5) * 0.305, d.y + 0.035);
	float screw = 1.0 - smoothstep(0.008, 0.009 + fw.x, length(sp));
	float black_wheel = smoothstep(0.56, 0.8, texture(noise_tex, vec2(uv.x * 1.3 + uv.y * 0.05, uv.y * 0.12)).g) * smoothstep(0.45, 0.65, texture(noise_tex, uv * 0.17).r);
	float dirt = smoothstep(0.4, 0.8, texture(noise_tex, uv * 0.29 + 0.4).g);
	col *= 1.0 - dirt * 0.35;
	col = mix(col, vec3(0.03, 0.028, 0.03), black_wheel * 0.7);
	col = mix(col, vec3(0.04), max(joint * 0.8, screw));
	float wet = smoothstep(0.5, 0.7, texture(noise_tex, uv * 0.08).r);
	ALBEDO = col * (1.0 - wet * 0.35) * 0.95;
	ROUGHNESS = mix(0.62, 0.3, wet) + joint * 0.2 + (grain - 0.5) * 0.2;
	METALLIC = screw * 0.8;
	CLEARCOAT = 0.2 * (1.0 - black_wheel) * (0.4 + 0.6 * ring);
	CLEARCOAT_ROUGHNESS = 0.4 + 0.25 * dirt; // a scuffed deck smears a lamp, it does not mirror it
	EMISSION = ALBEDO * city_spill(wpos) * 0.25;
	vec2 nx = (texture(soft_tex, uv * 0.5).rg - 0.5) * 0.1;
	nx += sign(fract(g) - 0.5) * vec2(aa_line(d.x, 0.01, fw.x), aa_line(d.y, 0.01, fw.y)) * 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
}
