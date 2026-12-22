shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_disabled, shadows_disabled;
// Dust and vapour that catches the light around it. COLOR.a carries the particle's remaining life.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float glow = 0.12;
varying float seed;

void vertex() {
	seed = fract(float(INSTANCE_ID) * 0.618034);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * length(MODEL_MATRIX[0].xyz), INV_VIEW_MATRIX[1] * length(MODEL_MATRIX[1].xyz), INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	float life = clamp(COLOR.a, 0.0, 1.0);
	float n = texture(noise_tex, UV * 0.6 + vec2(seed, seed * 3.1) + vec2(0.0, (1.0 - life) * 0.3)).g;
	float d = length(UV - 0.5) * 2.0 + (n - 0.5) * 0.9;
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * glow;
	ALPHA = smoothstep(1.0, 0.1, d) * smoothstep(1.0, 0.7, length(UV - 0.5) * 2.0) * min(life * 1.3, 1.0) * smoothstep(0.6, 2.4, -VERTEX.z);
}

void light() {
	// scatter from any side, like a cloud of droplets
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * 0.45;
}
