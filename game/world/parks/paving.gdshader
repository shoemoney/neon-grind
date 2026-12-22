shader_type spatial;
// Skate park ground and flatwork that stays crisp at board height: poured concrete with exposed
// aggregate and saw cuts, brick laid herringbone, and running-bond pavers.
#include "res://look/shaders/common.gdshaderinc"
#include "res://look/shaders/detail.gdshaderinc"
#include "res://look/shaders/wet.gdshaderinc"
uniform sampler2D agg_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int style = 0; // 0 poured, 1 herringbone brick, 2 pavers
uniform vec3 base_color : source_color = vec3(0.4);
uniform vec3 alt_color : source_color = vec3(0.3);
uniform vec2 unit = vec2(0.24, 0.12); // brick or paver size in metres
uniform float panel = 3.0; // saw-cut spacing of poured concrete
uniform float wet = 0.35;
uniform float wear = 1.0;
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
	nx += (fine.rg - 0.5) * 0.12 * near;
	Dirt dirt = street_dirt(uv);
	col *= 1.0 - smoothstep(0.55, 0.85, texture(noise_tex, uv * 0.13 + 0.7).g) * 0.25 * wear;
	col *= 1.0 - dirt.marks * 0.6 * level * wear;
	col = mix(col, vec3(0.018, 0.016, 0.018), dirt.gum * 0.75 * level * wear);
	col = mix(col, vec3(0.42, 0.41, 0.38), dirt.fleck * 0.3 * wear);
	col *= 1.0 - dirt.crack * 0.42 * wear;
	col *= 1.0 - joint * 0.62;
	vec2 pool = pooling(uv, wet * 0.75) * smoothstep(0.93, 0.995, n.y) * smoothstep(0.05, 0.3, wet);
	rough = mix(rough, 0.34, pool.y);
	rough = mix(rough, 0.05, pool.x);
	nx = mix(nx, swell(uv) + rain_rings(uv, dist) * 0.16, pool.x);
	col *= 1.0 - wet * 0.3 - pool.y * 0.3;
	float mirror = max(pool.x * 0.8, pool.y * 0.2);
	ALBEDO = mix(col, vec3(0.34, 0.36, 0.41), mirror);
	METALLIC = mirror;
	EMISSION = col * city_spill(wpos) * level * 0.4 * (1.0 - mirror);
	ROUGHNESS = clamp(rough + joint * 0.15, 0.04, 1.0);
	SPECULAR = 0.4;
	NORMAL = normalize((VIEW_MATRIX * vec4(bump(n, t, b, nx), 0.0)).xyz);
}
