shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Where a searchlight lands: a soft round of light, brighter in the middle, broken up by the wet.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.6);
uniform float strength = 0.22;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float body = smoothstep(1.0, 0.35, r) * 0.6 + exp(-r * r * 7.0) * 0.5;
	float wet = 0.6 + 0.8 * texture(noise_tex, wpos.xz * 0.21 + vec2(TIME * 0.02)).g;
	ALBEDO = tint * strength * body * wet * smoothstep(0.6, 2.0, -VERTEX.z);
}
