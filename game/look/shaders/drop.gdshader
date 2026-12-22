shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
// Falling drops and the rings they make, lit by whatever lamp or sign is near. One text for both (see light.gdshaderinc).
uniform bool ring = false;
uniform float energy = 1.0;
uniform float near_fade = 3.5;
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider: no drop is drawn across him
uniform float strength = 0.22;
uniform float thickness = 0.22;
uniform vec2 near = vec2(0.6, 2.2); // ring: fades out towards the lens
uniform float glow = 1.0; // ring: share that shows without light (effects of the rider keep all of it)

void fragment() {
	if (ring) {
		// flat ring that widens over the particle's life
		float life = clamp(1.0 - COLOR.a, 0.0, 1.0);
		float r = length(UV - 0.5) * 2.0;
		float line = smoothstep(thickness, 0.0, abs(r - 0.2 - life * 0.7));
		ALBEDO = COLOR.rgb * (1.0 - glow);
		EMISSION = COLOR.rgb * glow;
		ALPHA = line * COLOR.a * COLOR.a * strength * smoothstep(near.x, near.y, -VERTEX.z);
		AO = 0.0; // no sky light on it
	} else {
		// faint on its own, catching the colour of what is near it
		float x = 1.0 - abs(UV.x - 0.5) * 2.0;
		float y = sin(UV.y * 3.14159) * mix(0.35, 1.0, UV.y);
		ALBEDO = COLOR.rgb * 1.6;
		EMISSION = COLOR.rgb * 0.035 * energy; // next to nothing in the dark: rain is seen where light falls through it
		float clear = 1.0;
		if (hero.w > 0.0 && VERTEX.z > hero.z - 0.5) {
			vec2 off = VERTEX.xy * (hero.z / VERTEX.z) - hero.xy; // where this drop lands on the rider's plane
			clear = smoothstep(0.55, 1.25, length(off * vec2(1.0, 0.72)) / hero.w);
		}
		// a long lens brings the near drops up as large as a step forward would
		float reach = near_fade * max(PROJECTION_MATRIX[1][1] / 1.54, 1.0);
		ALPHA = x * y * COLOR.a * smoothstep(0.12 * reach, reach, -VERTEX.z) * clear;
		AO = 1.0;
	}
}

void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (ring ? (LIGHT_IS_DIRECTIONAL ? 0.25 : 1.0) : (LIGHT_IS_DIRECTIONAL ? 0.12 : 1.15));
	float most = max(DIFFUSE_LIGHT.r, max(DIFFUSE_LIGHT.g, DIFFUSE_LIGHT.b));
	DIFFUSE_LIGHT *= min(1.0, 2.2 / max(most, 0.001)); // beside a lamp a drop glints in its colour, it is no white dash
}
