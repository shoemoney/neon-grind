// World-space helpers shared by every surface material. No mesh UVs needed.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soft_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}
// Dominant axis projection: returns uv and the two world axes it runs along.
void dom_axis(vec3 p, vec3 n, out vec2 uv, out vec3 t, out vec3 b) {
	vec3 a = abs(n);
	if (a.y >= a.x && a.y >= a.z) {
		uv = p.xz; t = vec3(1.0, 0.0, 0.0); b = vec3(0.0, 0.0, 1.0);
	} else if (a.x >= a.z) {
		uv = vec2(p.z * -sign(n.x), p.y); t = vec3(0.0, 0.0, -sign(n.x)); b = vec3(0.0, 1.0, 0.0);
	} else {
		uv = vec2(p.x * sign(n.z), p.y); t = vec3(sign(n.z), 0.0, 0.0); b = vec3(0.0, 1.0, 0.0);
	}
}
// Anti-aliased 1 inside a band of half width hw around 0 (x in the same units as fw).
float aa_line(float x, float hw, float fw) {
	return clamp((hw - abs(x)) / max(fw, 1e-4) + 0.5, 0.0, 1.0) * clamp(2.0 * hw / max(fw, 2.0 * hw), 0.0, 1.0);
}
float aa_step(float edge, float x, float fw) {
	return clamp((x - edge) / max(fw, 1e-4) + 0.5, 0.0, 1.0);
}
vec3 bump(vec3 n, vec3 t, vec3 b, vec2 xy) {
	return normalize(n + t * xy.x + b * xy.y);
}
