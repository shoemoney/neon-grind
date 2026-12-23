shader_type spatial;
// Ramp birch at board height: fine straight grain, cathedral figure, sheet seams, countersunk screws
// and thin black wheel lines. Matte enough that lamps do not burn a hole in it.
#include "res://look/shaders/common.gdshaderinc"
uniform vec3 wood : source_color = vec3(0.6, 0.45, 0.32);
#include "res://look/shaders/vert.gdshaderinc"
#include "res://look/shaders/sight.gdshaderinc"

void fragment() {
	if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
		discard; // see-through between the lens and the rider
	}
	vec3 n = normalize(wnrm);
	vec2 uv; vec3 t; vec3 b;
	dom_axis(wpos, n, uv, t, b);
	vec2 fw = max(fwidth(uv), vec2(1e-4));
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float near = 1.0 - smoothstep(5.0, 18.0, dist);
	vec2 sheet = vec2(1.22, 2.44);
	vec2 g = uv / sheet;
	g.y += 0.5 * mod(floor(g.x), 2.0);
	vec3 h = hash32(floor(g));
	vec2 d = (abs(fract(g) - 0.5) - 0.5) * sheet;
	// cathedral arches: contour lines of a stretched field
	float field = texture(noise_tex, vec2(uv.x * 0.75, uv.y * 0.14) + h.xy).g * 9.0 + uv.x * 3.0;
	float ring = abs(fract(field) - 0.5) * 2.0;
	float ring_k = clamp(0.35 / max(fwidth(field), 0.001), 0.0, 1.0);
	float figure = mix(0.5, smoothstep(0.15, 0.95, ring), ring_k);
	float fibre = texture(noise_tex, vec2(uv.x * 7.0, uv.y * 0.3) + h.yz).b;
	float pore = texture(noise_tex, vec2(uv.x * 23.0, uv.y * 0.9) + h.zx).r;
	vec3 col = wood * (0.84 + h.x * 0.26);
	col *= 0.84 + figure * 0.24;
	col *= 0.86 + fibre * 0.28;
	col *= 1.0 - smoothstep(0.56, 0.72, pore) * 0.4 * near;
	col = mix(col, col * vec3(1.06, 0.92, 0.8), h.z * 0.6);
	float joint = max(aa_line(d.x, 0.0035, fw.x), aa_line(d.y, 0.0035, fw.y));
	vec2 sp = vec2((fract(uv.x / 0.305) - 0.5) * 0.305, d.y + 0.035);
	float screw = 1.0 - smoothstep(0.006, 0.007 + fw.x, length(sp));
	// wheel lines: narrow, mostly along the ride, only where people roll
	float lane = smoothstep(0.42, 0.62, texture(noise_tex, uv * 0.13).r);
	float wheel = smoothstep(0.67, 0.74, texture(noise_tex, vec2(uv.x * 4.1 + uv.y * 0.12, uv.y * 0.06)).g) * lane;
	wheel = max(wheel, smoothstep(0.69, 0.75, texture(noise_tex, vec2(uv.y * 3.3 - uv.x * 0.2, uv.x * 0.07) + 0.3).r) * lane * 0.7);
	col = mix(col, vec3(0.035, 0.032, 0.034), wheel * 0.7);
	col *= 1.0 - smoothstep(0.55, 0.85, texture(noise_tex, uv * 0.29 + 0.4).g) * 0.2;
	col = mix(col, vec3(0.03), max(joint * 0.85, screw));
	float damp = smoothstep(0.52, 0.66, texture(noise_tex, uv * 0.08).r);
	ALBEDO = col * (1.0 - damp * 0.3);
	ROUGHNESS = mix(0.68, 0.42, damp) - fibre * 0.08 + joint * 0.2;
	SPECULAR = 0.32;
	METALLIC = screw * 0.7;
	EMISSION = ALBEDO * city_spill(wpos) * 0.18;
	vec2 nx = vec2((fibre - 0.5) * 0.16 + (pore - 0.5) * 0.1, 0.0) * near;
	nx += sign(fract(g) - 0.5) * vec2(aa_line(d.x, 0.007, fw.x), aa_line(d.y, 0.007, fw.y)) * 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
}
