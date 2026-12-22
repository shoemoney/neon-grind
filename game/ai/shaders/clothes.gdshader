// One pedestrian texture, many people: rotate the hue of the clothing and leave skin tones alone.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
instance uniform float hue = 0.0;
instance uniform float value = 1.0;

vec3 rgb2hsv(vec3 c) {
	vec4 k = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, k.wz), vec4(c.gb, k.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);
}

vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 h = rgb2hsv(pow(base, vec3(1.0 / 2.2)));
	// skin: warm, moderately saturated, not dark
	float skin = step(0.015, h.x) * step(h.x, 0.115) * step(0.2, h.y) * step(h.y, 0.72) * step(0.3, h.z);
	vec3 shifted = vec3(fract(h.x + hue), min(1.0, h.y * 1.1 + 0.06), h.z * value);
	ALBEDO = mix(pow(hsv2rgb(shifted), vec3(2.2)), base, skin);
	ROUGHNESS = 0.75;
}
