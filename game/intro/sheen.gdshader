shader_type spatial;
// A light that travels along the steel; laid over whatever the steel is.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tone : source_color = vec3(0.6, 0.8, 1.0);
uniform vec2 way = vec2(0.64, 0.77); // along this line, seen from the front
uniform float at = -20.0; // where on it the light is, metres
uniform float narrow = 1.0;
uniform float gain = 0.0;
varying vec3 here;
varying vec3 out_way;

void vertex() {
	here = VERTEX;
	out_way = NORMAL;
	VERTEX += NORMAL * 0.002;
}

float grit(vec2 p) {
	return fract(sin(dot(floor(p), vec2(41.3, 289.1))) * 43758.5453);
}

void fragment() {
	float d = dot(here.xy, way) - at;
	float run = exp(-d * d * narrow);
	vec2 along = vec2(dot(here.xy, way) * 5.0, dot(here.xy, vec2(way.y, -way.x)) * 90.0 + here.z * 90.0);
	float worn = 0.75 + 0.25 * mix(grit(along), grit(along * 0.37), 0.5);
	ALBEDO = tone * run * gain * worn * (0.35 + 0.65 * max(0.0, out_way.z));
}
