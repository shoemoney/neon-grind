shader_type spatial;
// Painted, plated and raw metals: chrome, rails, dark steel, gold, skate steel, shipping containers, hazard paint.
#include "common.gdshaderinc"
uniform vec3 base_color : source_color = vec3(0.3, 0.3, 0.33);
uniform float metallic = 1.0;
uniform float roughness = 0.3;
uniform float brushed = 0.0;
uniform float grime = 0.3;
uniform float corrugation = 0.0; // > 0: vertical ribs (containers)
uniform float chips = 0.0; // paint chips showing rust
uniform float seams = 0.0; // riveted sheets (skate steel)
uniform float hazard = 0.0; // yellow and black diagonal paint
#include "vert.gdshaderinc"
#include "sight.gdshaderinc"

void fragment() {
	vec3 n = normalize(wnrm);
	if (!IN_SHADOW_PASS && abs(n.y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
		discard;
	}
	vec2 uv; vec3 t; vec3 b;
	dom_axis(wpos, n, uv, t, b);
	vec2 fw = fwidth(uv);
	vec4 big = texture(noise_tex, uv * 0.14 + 0.2);
	vec4 fine = texture(noise_tex, uv * 0.9);
	vec3 col = base_color;
	float rough = roughness;
	float metal = metallic;
	vec2 nx = (texture(soft_tex, uv * 0.6).rg - 0.5) * 0.06;
	if (brushed > 0.0) {
		float streak = texture(noise_tex, vec2(uv.x * 0.08 + uv.y * 0.01, uv.y * 2.3)).g;
		rough += (streak - 0.5) * brushed;
		col *= 0.9 + streak * 0.2;
		// grooves along the grain stretch highlights across it
		float groove = texture(noise_tex, vec2(uv.x * 0.11, uv.y * 7.0)).b;
		nx.y += (groove - 0.5) * brushed * 1.4 * (1.0 - smoothstep(0.004, 0.02, fw.y));
	}
	if (hazard > 0.0) {
		float d = (uv.x + uv.y) / 0.6;
		float s = aa_step(0.25, abs(fract(d) - 0.5), fwidth(d));
		col = mix(vec3(0.02), vec3(0.95, 0.6, 0.03), s);
		metal = 0.0; rough = 0.4;
	}
	if (corrugation > 0.0 && abs(n.y) < 0.6) {
		float x = uv.x / 0.28;
		float k = 1.0 - smoothstep(0.03, 0.12, fw.x);
		float tri = fract(x) - 0.5;
		float slope = clamp(sin(x * 6.28318) * 2.0, -1.0, 1.0);
		nx.x += slope * corrugation * k;
		col *= 1.0 - (0.5 - abs(tri)) * 0.5 * k;
		// frame rails at container joins (2.5 m stacks)
		float fr = aa_line((fract((wpos.y - 0.15) / 2.5) - 0.5) * 2.5 - 1.25, 0.08, fw.y) + aa_line((fract((wpos.y - 0.15) / 2.5) - 0.5) * 2.5 + 1.25, 0.08, fw.y);
		col *= 1.0 - clamp(fr, 0.0, 1.0) * 0.4;
		nx.x *= 1.0 - clamp(fr, 0.0, 1.0);
	}
	if (seams > 0.0) {
		vec2 sh = vec2(1.22, 2.44);
		vec2 d = (abs(fract(uv / sh) - 0.5) - 0.5) * sh;
		float joint = max(aa_line(d.x, 0.006, fw.x), aa_line(d.y, 0.006, fw.y));
		col *= 1.0 - joint * 0.7;
		vec2 sp = (fract(uv / 0.305) - 0.5) * 0.305;
		float screw = (1.0 - smoothstep(0.008, 0.008 + fw.x, length(sp))) * step(max(d.x, d.y), -0.015) * step(-0.07, max(d.x, d.y));
		col *= 1.0 - screw * 0.6;
		float scuff = smoothstep(0.6, 0.85, texture(noise_tex, vec2(uv.x * 0.09, uv.y * 1.1)).g) * smoothstep(0.4, 0.7, big.g);
		col += scuff * 0.08;
		rough = mix(rough, 0.18, scuff);
	}
	float dirt = smoothstep(0.45, 0.8, texture(noise_tex, vec2(uv.x * 0.5, uv.y * 0.07)).g) * big.r;
	col *= 1.0 - dirt * grime;
	rough += dirt * grime * 0.4;
	if (chips > 0.0) {
		float c = smoothstep(1.0 - chips, 1.0 - chips + 0.04, big.g * 0.7 + fine.g * 0.45 - 0.08);
		float rust_run = smoothstep(0.55, 0.85, texture(noise_tex, vec2(uv.x * 0.7, uv.y * 0.05)).g) * chips;
		vec3 rust = mix(vec3(0.16, 0.055, 0.02), vec3(0.05, 0.025, 0.015), fine.r);
		col = mix(col, col * vec3(0.7, 0.45, 0.3), rust_run);
		col = mix(col, rust, c);
		metal = mix(metal, 0.2, c);
		rough = mix(rough, 0.75, c);
	}
	// rain beads
	rough = mix(rough, rough * 0.55, smoothstep(0.5, 0.7, fine.r) * step(0.3, n.y));
	float bead_k = (1.0 - smoothstep(0.0025, 0.007, max(fw.x, fw.y))) * smoothstep(-0.2, 0.3, n.y);
	if (bead_k > 0.0) {
		vec2 cell = uv * 34.0;
		vec3 h = hash32(floor(cell));
		vec2 d = fract(cell) - 0.5 - (h.xy - 0.5) * 0.5;
		float size = 0.1 + 0.26 * h.z * h.z;
		float bead = smoothstep(size, size * 0.7, length(d)) * step(0.45, h.x) * bead_k;
		nx += d / size * bead * 0.7;
		rough = mix(rough, 0.05, bead);
	}
	ALBEDO = col;
	METALLIC = metal;
	EMISSION = col * city_spill(wpos) * 0.18 * (1.0 - metal * 0.7);
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
}
