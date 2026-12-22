shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Rain-lit glow spilling from a big sign, soft on every edge and gone when the camera is close.
uniform vec3 color : source_color = vec3(0.1, 0.71, 1.0);
uniform float strength = 0.11;

void fragment() {
	float across = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x);
	float along = pow(1.0 - UV.y, 1.6) * smoothstep(0.0, 0.08, UV.y);
	float dist = length(VERTEX);
	float facing = abs(dot(NORMAL, VIEW));
	ALBEDO = color * strength * across * along * smoothstep(5.0, 16.0, dist) * smoothstep(0.1, 0.5, facing);
}
