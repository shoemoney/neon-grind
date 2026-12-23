shader_type spatial;
// Everything solid that may open up round the rider (sight.gdshaderinc): one text for five kinds, see light.gdshaderinc.
// What each starts from: Look.SURFACES.
#include "res://look/shaders/common.gdshaderinc"
#include "res://look/shaders/detail.gdshaderinc"
#include "res://look/shaders/wet.gdshaderinc"
uniform int kind = 0; // 0 metal, 1 paving, 2 birch, 3 prop, 4 merge_paint
uniform vec3 base_color : source_color = vec3(0.3, 0.3, 0.33);
uniform float metallic = 1.0;
uniform float roughness = 0.3;
uniform float brushed = 0.0;
uniform float grime = 0.3;
uniform float corrugation = 0.0; // > 0: vertical ribs (containers)
uniform float chips = 0.0; // paint chips showing rust
uniform float seams = 0.0; // riveted sheets (skate steel)
uniform float hazard = 0.0; // yellow and black diagonal paint
uniform sampler2D agg_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int style = 0; // 0 poured, 1 herringbone brick, 2 pavers
uniform vec3 alt_color : source_color = vec3(0.3);
uniform vec2 unit = vec2(0.24, 0.12); // brick or paver size in metres
uniform float panel = 3.0; // saw-cut spacing of poured concrete
uniform float wet = 0.35;
uniform float wear = 1.0;
uniform vec3 wood : source_color = vec3(0.6, 0.45, 0.32);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic;
#include "res://look/shaders/vert.gdshaderinc"
#include "res://look/shaders/sight.gdshaderinc"

// What a lens half a metre off a surface still finds: grains and pores laid out by arithmetic, so they have an edge at any
// size, and are gone before they are smaller than a pixel. per_m: how many to the metre each way, share: how many are there.
float grains(vec2 uv, vec2 per_m, vec2 fw, float share) {
	vec2 w = fw * per_m;
	float k = 1.0 - smoothstep(0.3, 1.0, max(w.x, w.y));
	if (k <= 0.0) {
		return 0.0;
	}
	vec2 g = uv * per_m;
	g.y += hash12(vec2(floor(g.x), 3.1));
	vec3 h = hash32(floor(g));
	vec2 half_ = 0.14 + 0.28 * h.yz;
	vec2 e = smoothstep(half_ + 0.06 + w * 0.5, half_ - 0.06 - w * 0.5, abs(fract(g) - 0.5));
	return e.x * e.y * step(1.0 - share, h.x) * k;
}
// A hairline: where a smooth field crosses its middle. Crisp however close.
float hairline(float field, float wide) {
	float w = fwidth(field);
	return (1.0 - smoothstep(wide, wide + w * 1.4 + 1e-4, abs(field - 0.5))) * clamp(0.02 / max(w, 1e-4), 0.0, 1.0);
}

void fragment() {
	// what the engine assumes where a kind says nothing
	SPECULAR = 0.5;
	AO = 1.0;
	AO_LIGHT_AFFECT = 0.0;
	if (kind == 0) {
		// Painted, plated and raw metals: chrome, rails, dark steel, gold, skate steel, shipping containers, hazard paint.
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
		if (max(seams, max(brushed, chips)) > 0.0) { // sheet that is ridden, leant on and rained on: hair scratches, pits, dulled rubs
			float hair = max(hairline(texture(noise_tex, vec2(uv.x * 0.9 + uv.y * 0.13, uv.y * 0.11)).r, 0.0015), hairline(texture(noise_tex, vec2(uv.x * 0.17, uv.y * 0.74 - uv.x * 0.2) + 0.4).b, 0.0015)) * smoothstep(0.35, 0.6, big.g);
			float pit = grains(uv, vec2(140.0, 118.0), fw, 0.12);
			col += col * hair * 0.7;
			col *= 1.0 - pit * 0.45;
			rough = mix(rough, 0.7, max(pit, hair * 0.5));
			nx += (vec2(big.r, fine.g) - 0.5) * pit * 0.4;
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
	} else if (kind == 1) {
		// Skate park ground and flatwork that stays crisp at board height: poured concrete with exposed aggregate and saw cuts, brick laid herringbone, and running-bond pavers.
		if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
			discard; // see-through between the lens and the rider
		}
		vec3 n = normalize(wnrm);
		vec2 uv; vec3 t; vec3 b;
		dom_axis(wpos, n, uv, t, b);
		vec2 fw = max(fwidth(uv), vec2(1e-4));
		float dist = length(wpos - CAMERA_POSITION_WORLD);
		float near = 1.0 - smoothstep(6.0, 22.0, dist);
		float level = smoothstep(0.7, 0.95, n.y);
		vec4 big = texture(noise_tex, uv * 0.047 + 0.11);
		vec4 mid = texture(noise_tex, uv * 0.31 + 0.4);
		vec4 agg = texture(agg_tex, uv * 1.15);
		vec4 fine = texture(agg_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 3.1);
		vec3 col = base_color;
		vec2 nx = vec2(0.0);
		float joint = 0.0;
		float rough = 0.74;
		float far = smoothstep(0.25, 0.8, max(fw.x, fw.y) / max(min(unit.x, unit.y), 0.01));
		if (style == 0) {
			vec2 d = (fract(uv / panel) - 0.5) * panel;
			joint = max(aa_line(abs(d.x) - panel * 0.5, 0.007, fw.x), aa_line(abs(d.y) - panel * 0.5, 0.007, fw.y));
			vec3 h = hash32(floor(uv / panel));
			col *= 0.88 + h.x * 0.2;
			// what breaks the repeat from ten to a hundred metres: tone that drifts across the whole place, pours of six
			// slabs cast on different days, and patches sawn out and filled
			float drift = texture(noise_tex, uv * 0.0113 + 0.3).r * 0.6 + texture(noise_tex, uv.yx * 0.0191 + 0.71).g * 0.4;
			vec3 pour = hash32(floor(uv / (panel * vec2(3.0, 2.0)) + 0.37) + 19.0);
			col *= mix(1.0, (0.76 + 0.6 * smoothstep(0.3, 0.7, drift)) * (0.82 + 0.34 * pour.x), wear);
			col = mix(col, col * vec3(1.05, 0.99, 0.91), pour.y * 0.8 * wear); // more than a breath of warmth and the yard goes orange under its lamps
			col = mix(col, alt_color * (0.8 + 0.4 * mid.r), smoothstep(0.42, 0.7, texture(noise_tex, uv * 0.017 + 0.57).b * 0.85 + mid.g * 0.15) * 0.32 * wear);
			vec2 lot = uv / (panel * 2.0) + 0.21;
			vec3 fix = hash32(floor(lot) + 7.0);
			vec2 half_ = vec2(0.5 + fix.x * 1.3, 0.45 + fix.y * 1.1);
			vec2 off = abs((fract(lot) - 0.32 - fix.yx * 0.36) * panel * 2.0) - half_;
			float sawn = max(off.x, off.y);
			float filled = step(0.7, fix.z) * aa_step(0.0, -sawn, max(fw.x, fw.y)) * wear;
			col = mix(col, alt_color * (0.55 + 0.5 * fix.x), filled * 0.75);
			joint = max(joint * (1.0 - filled), step(0.7, fix.z) * aa_line(sawn, 0.012, max(fw.x, fw.y)) * wear);
			// arrises crumble: dark bites out of the slab edges
			float rim = min(panel * 0.5 - abs(d.x), panel * 0.5 - abs(d.y));
			col *= 1.0 - 0.45 * smoothstep(0.09, 0.0, rim) * smoothstep(0.5, 0.72, mid.b) * wear * (1.0 - filled);
			// the skin wears through to stone chips where people ride
			float worn = smoothstep(0.42, 0.68, mid.g * 0.6 + big.g * 0.4) * wear;
			col *= mix(1.0, 0.74 + agg.b * 0.55, (0.35 + worn * 0.65) * mix(0.35, 1.0, near));
			col = mix(col, alt_color, smoothstep(0.55, 0.8, big.b) * 0.35);
			nx += (agg.rg - 0.5) * (0.12 + worn * 0.4) * near;
			// board-formed walls: planks and tie holes
			float plank = aa_line((fract(uv.y / 0.3) - 0.5) * 0.3, 0.004, fw.y) * (1.0 - level);
			vec2 tie = (fract(uv / 1.2 + 0.5) - 0.5) * 1.2;
			joint = max(joint, max(plank * 0.5, (1.0 - smoothstep(0.02, 0.026 + fw.x, length(tie))) * (1.0 - level)));
			float drip = texture(noise_tex, vec2(uv.x * 0.55, uv.y * 0.035)).g;
			col *= 1.0 - smoothstep(0.5, 0.8, drip) * 0.4 * (1.0 - level) * wear;
		} else {
			vec2 cell; vec2 d;
			if (style == 1) {
				// herringbone of 2:1 bricks on a grid of brick widths
				vec2 g = uv / unit.y;
				vec2 c = floor(g);
				vec2 f = fract(g);
				float k = mod(c.x - c.y, 4.0);
				vec2 lo = vec2(0.0); vec2 size = vec2(1.0);
				if (k < 0.5) { size.x = 2.0; }
				else if (k < 1.5) { size.x = 2.0; lo.x = -1.0; }
				else if (k < 2.5) { size.y = 2.0; lo.y = -1.0; }
				else { size.y = 2.0; }
				vec2 p = f - lo;
				d = (0.5 * size - abs(p - 0.5 * size)) * unit.y;
				cell = c + lo;
			} else {
				vec2 g = uv / unit;
				g.x += 0.5 * mod(floor(g.y), 2.0);
				d = (0.5 - abs(fract(g) - 0.5)) * unit;
				cell = floor(g);
			}
			vec3 h = hash32(cell);
			col = mix(alt_color, base_color, mix(h.x, 0.5, far)) * mix(0.8 + h.y * 0.4, 1.0, far);
			joint = max(aa_line(d.x, 0.005, fw.x), aa_line(d.y, 0.005, fw.y)) * (1.0 - far) + far * 0.12;
			// rounded shoulders and a slight tilt per unit
			float edge = smoothstep(0.016, 0.0, min(d.x, d.y)) * near;
			nx += (h.yz - 0.5) * 0.05 * (1.0 - far) - edge * 0.12;
			col *= 0.78 + agg.b * 0.42 * mix(0.4, 1.0, near);
			nx += (agg.rg - 0.5) * 0.16 * near;
			// moss and grit packed in the joints here and there
			col = mix(col, vec3(0.05, 0.075, 0.035), joint * smoothstep(0.5, 0.7, big.r) * 0.8);
			rough = 0.66 + h.z * 0.14;
		}
		col *= 1.0 + (fine.b - 0.5) * 0.35 * near;
		float sand = grains(uv, vec2(290.0, 260.0), fw, 0.4);
		float chip = grains(mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv, vec2(74.0, 61.0), fw, 0.16);
		float craze = hairline(texture(noise_tex, uv * 0.63 + 0.17).r, 0.001) * smoothstep(0.4, 0.62, mid.r) * (style == 0 ? 1.0 : 0.4);
		col *= 1.0 - sand * 0.3 - craze * 0.4;
		col = mix(col, mix(col * 0.55, col * 1.5 + 0.03, step(0.5, mid.b)), chip * 0.75);
		rough += sand * 0.1;
		nx += (agg.rg - 0.5) * chip * 0.5;
		nx += (fine.rg - 0.5) * 0.12 * near;
		Dirt dirt = street_dirt(uv);
		col *= 1.0 - smoothstep(0.55, 0.85, texture(noise_tex, uv * 0.13 + 0.7).g) * 0.25 * wear;
		col *= 1.0 - dirt.marks * 0.6 * level * wear;
		col = mix(col, vec3(0.018, 0.016, 0.018), dirt.gum * 0.75 * level * wear);
		col = mix(col, vec3(0.42, 0.41, 0.38), dirt.fleck * 0.3 * wear);
		col *= 1.0 - dirt.crack * 0.42 * wear;
		col *= 1.0 - joint * 0.62;
		// The Cut in its downpour: water runs down the banks in sheets, and a sheet of water mirrors the signs above
		float drain = smoothstep(-100.0, -108.0, wpos.x);
		float soaked = drain * smoothstep(0.0, 0.35, n.y) * (1.0 - smoothstep(0.94, 0.985, n.y)); // the flat has its puddles
		float film = drain * smoothstep(0.94, 0.985, n.y) * mix(0.45, 1.0, smoothstep(0.35, 0.65, big.g)); // and between them it is never dry
		rough = mix(rough, 0.3, film * 0.8);
		col *= 1.0 - 0.12 * film;
		float sheet = 0.0;
		if (soaked > 0.0) {
			float run = texture(noise_tex, vec2(wpos.z * 0.42, wpos.y * 0.11 + TIME * 0.09)).g * 0.6 + texture(noise_tex, vec2(wpos.z * 1.7, wpos.y * 0.35 + TIME * 0.31)).r * 0.4;
			sheet = soaked * mix(0.5, 1.0, smoothstep(0.38, 0.58, run));
			rough = mix(rough, 0.16, sheet * 0.85);
			col *= 1.0 - 0.12 * sheet;
			nx *= 1.0 - 0.75 * sheet;
			nx += (texture(soft_tex, vec2(wpos.z * 0.8, wpos.y * 0.5 + TIME * 0.22)).rg - 0.5) * 0.1 * sheet;
		}
		vec2 pool = pooling(uv, wet * 0.75) * smoothstep(0.93, 0.995, n.y) * smoothstep(0.05, 0.3, wet);
		rough = mix(rough, 0.34, pool.y);
		rough = mix(rough, 0.05, pool.x);
		nx = mix(nx, swell(uv) + rain_rings(uv, dist) * 0.16, pool.x);
		col *= 1.0 - wet * 0.3 - pool.y * 0.3;
		float mirror = max(pool.x * 0.8, pool.y * 0.2);
		ALBEDO = mix(col, vec3(0.2, 0.21, 0.24), mirror);
		METALLIC = mirror;
		EMISSION = col * city_spill(wpos) * level * 0.4 * (1.0 - mirror);
		ROUGHNESS = clamp(rough + joint * 0.15, 0.04, 1.0);
		SPECULAR = 0.4;
		vec3 wn = bump(n, t, b, nx);
		float shine = max(max(pool.x, pool.y * 0.22), max(sheet * 0.3, film * 0.2));
		if (shine > 0.02 && dist < 60.0) {
			EMISSION += sign_streaks(wpos, wn, CAMERA_POSITION_WORLD) * shine * 0.7;
		}
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	} else if (kind == 2) {
		// Ramp birch at board height: fine straight grain, cathedral figure, sheet seams, countersunk screws and thin black wheel lines. Matte enough that lamps do not burn a hole in it.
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
		float pore = texture(noise_tex, vec2(uv.x * 5.3, uv.y * 0.55) + h.zx).r * 0.55 + texture(noise_tex, vec2(uv.x * 8.7 + uv.y * 0.04, uv.y * 0.41) + h.xy).b * 0.45;
		vec3 col = wood * (0.84 + h.x * 0.26);
		col *= 0.84 + figure * 0.24;
		col *= 0.86 + fibre * 0.28;
		col *= 1.0 - smoothstep(0.53, 0.68, pore) * 0.24 * near;
		col = mix(col, col * vec3(1.06, 0.92, 0.8), h.z * 0.6);
		// open pores run with the grain; a few splinters have lifted; the glue line shows where the face has gone through
		float ticks = grains(uv, vec2(230.0, 21.0), fw, 0.4);
		float lifted = grains(uv + 0.7, vec2(90.0, 5.5), fw, 0.05);
		vec2 slant = mat2(vec2(0.86, -0.51), vec2(0.51, 0.86)) * uv; // scraped by boards that went over sideways
		float rub = hairline(texture(noise_tex, slant * vec2(0.8, 0.035) + h.xy).g, 0.0018) * smoothstep(0.45, 0.6, texture(noise_tex, uv * 0.23 + 0.6).b);
		col *= 1.0 - ticks * 0.34;
		col = mix(col, col * vec3(1.5, 1.42, 1.3) + 0.02, lifted * 0.7);
		col = mix(col, col * 1.55 + 0.015, rub * 0.7);
		float joint = max(aa_line(d.x, 0.0035, fw.x), aa_line(d.y, 0.0035, fw.y));
		vec2 sp = vec2((fract(uv.x / 0.305) - 0.5) * 0.305, d.y + 0.035);
		float screw = 1.0 - smoothstep(0.006, 0.007 + fw.x, length(sp));
		// wheel lines: narrow, mostly along the ride, only where people roll
		float lane = smoothstep(0.42, 0.62, texture(noise_tex, uv * 0.13).r);
		float wheel = smoothstep(0.67, 0.74, texture(noise_tex, vec2(uv.x * 1.31 + uv.y * 0.12, uv.y * 0.043)).g) * lane;
		wheel = max(wheel, smoothstep(0.69, 0.75, texture(noise_tex, vec2(uv.y * 1.17 - uv.x * 0.2, uv.x * 0.051) + 0.3).r) * lane * 0.7);
		wheel *= 0.55 + 0.45 * step(0.45, fibre);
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
	} else if (kind == 3) {
		// The bought props, taken into the night: their wood goes down to the tone of our birch, wheels have been over it, rain has stood on it. One atlas for all pieces. Tangents come from the derivatives, so the mesh needs none.
		if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
			discard; // see-through between the lens and the rider
		}
		vec3 n = normalize(wnrm);
		vec3 base = texture(albedo_tex, UV).rgb;
		vec3 orm = texture(orm_tex, UV).rgb;
		float timber = smoothstep(0.012, 0.05, base.r - base.b); // steel and grip tape are blue-grey, wood is not
		vec3 col = base * mix(vec3(0.8, 0.84, 0.92), vec3(1.12, 0.88, 0.64), timber);
		col = mix(col, col * col * 2.1, timber * 0.55); // more depth between the grain and the board
		vec2 uv = abs(n.x) > abs(n.z) ? wpos.zx : wpos.xz;
		float lane = smoothstep(0.4, 0.6, texture(noise_tex, wpos.xz * 0.17).r) * smoothstep(0.6, 0.9, n.y);
		float wheel = smoothstep(0.66, 0.74, texture(noise_tex, vec2(uv.x * 4.1 + uv.y * 0.12, uv.y * 0.06)).g);
		wheel = max(wheel, smoothstep(0.68, 0.75, texture(noise_tex, vec2(uv.y * 3.3 - uv.x * 0.2, uv.x * 0.07) + 0.3).r) * 0.8);
		col = mix(col, vec3(0.03, 0.028, 0.03), wheel * lane * 0.72 * timber);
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
	} else {
		// Every flat accent colour (paint, cloth, brass, leaves, lamps) in one material. COLOR.rgb = sRGB colour, COLOR.a = self-light / 4.
		if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
			discard; // see-through between the lens and the rider
		}
		vec3 c = pow(COLOR.rgb, vec3(2.2));
		ALBEDO = c;
		ROUGHNESS = 0.55;
		METALLIC = 0.15;
		EMISSION = c * COLOR.a * 4.0;
	}
}
