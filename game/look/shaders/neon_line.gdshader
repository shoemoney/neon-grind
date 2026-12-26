shader_type spatial;
render_mode unshaded;
// Look's neon tube (screen.gdshader) with colour and energy per vertex, so every neon colour in a district shares one
// draw call. COLOR.rgb = sRGB colour, COLOR.a = energy / 4. A tube or strip thinner than about a pixel and a half is
// widened to that and dimmed to match, so it cannot flicker as the camera moves. UV and UV2.x: from the middle line of
// the tube or strip out to this vertex, metres.
#include "res://look/shaders/knee.gdshaderinc"
#include "res://look/shaders/sight.gdshaderinc"
const float LEAST = 1.5; // pixels across

varying vec3 wnrm;
varying float thinned;
varying float ride; // UV2.y: an edge you can ride

void vertex() {
	wnrm = MODEL_NORMAL_MATRIX * NORMAL;
	ride = UV2.y;
	vec3 out_ = vec3(UV.x, UV.y, UV2.x);
	float r = length(out_);
	thinned = 1.0;
	if (r > 1e-4 && PROJECTION_MATRIX[3][3] < 0.5) { // only through a lens: not in the flat cameras of shadows and SDFGI
		float depth = max(-(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z, 0.1);
		float half_ = PROJECTION_MATRIX[3][3] < 0.5 ? LEAST * depth / abs(PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y) : 0.0;
		if (half_ > r) {
			VERTEX += out_ / r * (half_ - r);
			thinned = mix(1.0, r / half_, 0.85);
		}
	}
}

void fragment() {
	if (!IN_SHADOW_PASS && abs(normalize(wnrm).y) < 0.995 && cut_away(VERTEX, FRAGCOORD.xy)) {
		discard; // see-through between the lens and the rider
	}
	vec3 color = pow(COLOR.rgb, vec3(2.2));
	float facing = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float core = pow(facing, 5.0) * thinned * thinned;
	vec3 c = mix(color * (0.55 + 0.45 * facing), mix(color, vec3(1.0), 0.75), core * 0.75);
	float hum = 1.0 + 0.025 * sin(TIME * 53.0) * sin(TIME * 7.3);
	// rails and lips near him burn brightest; trim, and whatever is far, step down
	float dist = length(VERTEX);
	float rank = ride > 0.5 ? mix(1.3, 0.8, smoothstep(14.0, 45.0, dist)) : mix(0.72, 0.42, smoothstep(8.0, 40.0, dist));
	ALBEDO = calm(c * COLOR.a * 4.0 * hum * thinned * rank, dist);
}
