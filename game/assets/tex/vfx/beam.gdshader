shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A searchlight in wet night air: no walls, only what is in it. Soft to nothing at the sides, fading with the distance
// from the lamp, mist drifting and rain falling through it, weaker for a lens that looks along it. Its brightest stays
// far under the red warning rings.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0, 0.86, 0.6);
uniform float strength = 0.12;
uniform float tall = 3.4;
varying float down; // 0 at the lamp, 1 at the far end
varying vec3 wpos;
varying vec3 axis;

void vertex() {
	down = clamp(0.5 - VERTEX.y / tall, 0.0, 1.0);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	axis = normalize(MODEL_MATRIX[1].xyz);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float side = pow(clamp(abs(dot(n, normalize(VIEW))), 0.0, 1.0), 2.6);
	float reach = smoothstep(0.0, 0.05, down) * (1.0 - 0.72 * down) * (1.0 - smoothstep(0.8, 1.0, down));
	float mist = texture(noise_tex, vec2(wpos.x + wpos.z, wpos.y * 1.6) * 0.11 + vec2(TIME * 0.05, TIME * 0.09)).g;
	float drop = smoothstep(0.66, 0.8, texture(noise_tex, vec2(UV.x * 9.0, wpos.y * 0.11 + TIME * 1.35)).g);
	vec3 look = normalize(wpos - CAMERA_POSITION_WORLD);
	float along = 1.0 - 0.8 * smoothstep(0.45, 0.92, abs(dot(look, axis)));
	float lens = smoothstep(0.8, 3.0, -VERTEX.z);
	ALBEDO = tint * strength * side * reach * along * lens * (0.45 + 1.1 * mist + 1.5 * drop);
}
