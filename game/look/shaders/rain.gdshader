shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A falling drop: faint on its own, catching the colour of whatever lamp or sign is near it.
uniform float energy = 1.0;
uniform float near_fade = 3.5;
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider: no drop is drawn across him

void fragment() {
	float x = 1.0 - abs(UV.x - 0.5) * 2.0;
	float y = sin(UV.y * 3.14159) * mix(0.35, 1.0, UV.y);
	ALBEDO = COLOR.rgb * 1.6;
	EMISSION = COLOR.rgb * 0.035 * energy; // next to nothing in the dark: rain is seen where light falls through it
	float clear = 1.0;
	if (hero.w > 0.0 && VERTEX.z > hero.z - 0.5) {
		vec2 off = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy; // where this drop lands on the rider's plane
		clear = smoothstep(0.55, 1.25, length(off * vec2(1.0, 0.72)) / hero.w);
	}
	ALPHA = x * y * COLOR.a * smoothstep(0.3, near_fade, -VERTEX.z) * clear;
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (LIGHT_IS_DIRECTIONAL ? 0.12 : 1.15);
}
