shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;
// Studio light painted straight onto a character, so black cloth reads whatever its albedo: a rim from
// behind on one side, a weaker counter rim on the other and a soft key that models the form.
uniform vec3 color : source_color = vec3(0.1, 0.71, 1.0);
uniform vec3 counter : source_color = vec3(1.0, 0.42, 0.22);
uniform float strength = 0.13;
uniform float fill = 0.0;
uniform vec3 fill_color : source_color = vec3(0.62, 0.72, 1.0);

void fragment() {
	vec3 n = normalize(NORMAL);
	float facing = clamp(dot(n, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - facing, 3.2);
	float side = smoothstep(-0.25, 0.75, n.x * 0.75 + n.y * 0.55);
	float other = smoothstep(0.1, 0.9, -n.x * 0.9 + n.y * 0.15);
	float key = clamp(dot(n, normalize(vec3(-0.45, 0.65, 0.6))) * 0.6 + 0.4, 0.0, 1.0);
	ALBEDO = (color * side + counter * other * 0.45) * edge * strength + fill_color * fill * key * key;
}
