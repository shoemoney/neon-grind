shader_type spatial;
// Spray paint on a wall or floor. Closer than the picture has texels, it keeps a hard edge and gains the grain of the
// concrete under it, instead of going soft.
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley;
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 size = vec2(textureSize(art, 0));
	vec2 step_ = fwidth(UV * size);
	float near = 1.0 - smoothstep(0.35, 1.1, max(step_.x, step_.y));
	vec4 c = texture(art, UV);
	if (near > 0.0) {
		vec2 d = 1.4 / size;
		vec3 soft = 0.25 * (texture(art, UV + d).rgb + texture(art, UV - d).rgb + texture(art, UV + vec2(d.x, -d.y)).rgb + texture(art, UV - vec2(d.x, -d.y)).rgb);
		c.rgb = clamp(c.rgb + (c.rgb - soft) * 1.3 * near, 0.0, 1.0);
		c.a = mix(c.a, smoothstep(0.28, 0.72, c.a), near * 0.85);
		float grain = texture(noise_tex, (wp.xz + wp.yy * vec2(0.7, -0.7)) * 1.7).r - 0.5;
		c.rgb *= 1.0 + grain * 0.55 * near;
		c.a *= 1.0 - smoothstep(0.1, 0.45, -grain) * 0.45 * near;
	}
	ALBEDO = c.rgb;
	ALPHA = c.a;
	EMISSION = c.rgb * 0.3;
	ROUGHNESS = 0.6;
}
