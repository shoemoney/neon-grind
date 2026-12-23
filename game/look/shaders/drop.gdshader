shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, fog_disabled;
// Falling drops and the rings they make, lit by whatever lamp or sign is near. One text for both (see light.gdshaderinc).
uniform bool ring = false;
uniform float energy = 1.0;
uniform float near_fade = 3.5;
uniform vec4 hero = vec4(0.0); // view-space centre and radius of the rider: no drop is drawn across him
uniform vec2 size = vec2(0.007, 0.4); // of a drop at scale 1: metres wide and long
uniform float fall = 0.0; // its speed, metres a second; 0: a speck off a crown or a drip, drawn as the mesh is
uniform vec3 drift = vec3(0.0); // speed of the lens
varying float thin;
uniform float strength = 0.22;
uniform float thickness = 0.22;
uniform vec2 near = vec2(0.6, 2.2); // ring: fades out towards the lens
uniform float glow = 1.0; // ring: share that shows without light (effects of the rider keep all of it)

void vertex() {
	thin = 1.0;
	if (!ring && fall > 0.0 && PROJECTION_MATRIX[3][3] < 0.5) { // only through a lens: these sums do not hold in the flat cameras of shadows and SDFGI
		// laid out here, along the way the drop takes past the lens (the particle system gives its velocity as Y)
		vec3 at = MODEL_MATRIX[3].xyz;
		float s = length(MODEL_MATRIX[1].xyz);
		vec3 run = MODEL_MATRIX[1].xyz / max(s, 1e-4) * fall - drift;
		float speed = max(length(run), 1e-3);
		vec3 see = at - CAMERA_POSITION_WORLD;
		float tall = 2.0 * max(length(see), 0.3) / PROJECTION_MATRIX[1][1]; // metres in the height of the picture out there
		float most = 0.055 + 0.025 * clamp(length(drift) / 12.0, 0.0, 1.0); // never a line across the picture
		float len = min(size.y * s * min(speed / fall, 1.8), most * tall);
		float wide = max(size.x * s, PROJECTION_MATRIX[3][3] < 0.5 ? tall / VIEWPORT_SIZE.y * 2.0 : 0.0); // thinner than that it breaks into dots: that wide, and as much dimmer
		thin = size.x * s / wide * (1.0 - smoothstep(9.0, 17.0, length(see))); // further off the haze takes over
		VERTEX = at + normalize(cross(run, see) + vec3(1e-5)) * (UV.x - 0.5) * wide + run / speed * (0.5 - UV.y) * len;
		NORMAL = -normalize(see);
		MODELVIEW_MATRIX = VIEW_MATRIX;
		MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
	}
}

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
		vec2 off_ = (UV - 0.5) * 2.0;
		float x = 1.0 - off_.x * off_.x;
		float y = 1.0 - off_.y * off_.y;
		x *= x * thin; // soft all round, no edge and no end
		y *= y;
		ALBEDO = COLOR.rgb;
		EMISSION = COLOR.rgb * 0.1 * energy; // next to nothing in the dark: rain is seen where light falls through it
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
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (ring ? (LIGHT_IS_DIRECTIONAL ? 0.25 : 1.0) : (LIGHT_IS_DIRECTIONAL ? 0.08 : 1.15));
	float most = max(DIFFUSE_LIGHT.r, max(DIFFUSE_LIGHT.g, DIFFUSE_LIGHT.b));
	DIFFUSE_LIGHT *= min(1.0, (ring ? 2.2 : 1.0) / max(most, 0.001)); // beside a lamp a drop glints in its colour, it is no white dash
}
