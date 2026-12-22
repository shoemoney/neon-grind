// Close-range street dirt: wheel marks, gum, paint flecks and fine cracks from one tiling texture.
uniform sampler2D detail_tex : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;

struct Dirt { float marks; float gum; float fleck; float crack; };

Dirt street_dirt(vec2 p) {
	vec4 a = texture(detail_tex, p * 0.21);
	// a second rotated, larger tap decides where each kind collects so the tile never reads as repeating
	vec4 b = texture(detail_tex, mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p * 0.083 + 0.37);
	float patchy = texture(noise_tex, p * 0.063 + 0.8).r;
	Dirt d;
	d.marks = max(a.r * smoothstep(0.3, 0.6, patchy), b.r * 0.7);
	d.gum = a.g * step(0.42, texture(noise_tex, p * 0.11).g);
	d.fleck = a.b * smoothstep(0.55, 0.75, patchy);
	d.crack = max(a.a * smoothstep(0.65, 0.4, patchy), b.a * 0.8);
	return d;
}
