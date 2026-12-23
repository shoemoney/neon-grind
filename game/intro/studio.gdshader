shader_type spatial;
// The S of the logo: thick glass with a lamp in it. At rest the front shows exactly the colours of the picture.
uniform sampler2D logo : source_color, filter_linear_mipmap_anisotropic;
uniform float wake = 0.0; // the lamp, 0..1
uniform float band = -9.0; // where the light that runs through it is
uniform float flash = 0.0;
uniform float point = 0.0; // 0: all of it, 1: only what is left in the middle
varying vec3 at;
varying vec3 out_way;

void vertex() {
	at = VERTEX;
	out_way = NORMAL;
}

void fragment() {
	vec3 into = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	float front = smoothstep(0.75, 0.97, out_way.z);
	vec2 uv = (vec2(at.x, -at.y) * 100.0 + 512.0) / 1024.0;
	vec3 face = texture(logo, uv).rgb;
	// deeper in the glass: the same colours, pulled along the way we look
	vec2 deep = uv + vec2(into.x, -into.y) * 0.035;
	vec3 under = textureLod(logo, deep, 4.0).rgb;
	float run = exp(-pow((at.x * 0.55 + at.y - band) * 1.1, 2.0));
	float veins = 0.5 + 0.5 * sin(at.x * 7.0 + at.y * 11.0 + sin(at.y * 5.0 + at.x * 3.0) * 1.6 + into.x * 9.0);
	float still = smoothstep(0.75, 1.0, wake);
	vec3 lit = mix(mix(under, face, 0.55) * (0.55 + 0.7 * veins), face, still);
	vec3 side = vec3(0.0, 0.16, 0.55) * (0.35 + 0.65 * smoothstep(0.55, 1.05, at.z)) + under * 0.25;
	vec3 glow = mix(side, lit, front);
	float keep = mix(1.0, exp(-dot(at.xy - vec2(0.9, -0.2), at.xy - vec2(0.9, -0.2)) * 5.0), point);
	ALBEDO = vec3(0.002, 0.008, 0.02);
	ROUGHNESS = 0.05;
	SPECULAR = 0.45;
	EMISSION = glow * keep * (wake * 0.94 + run * 1.6 + 0.006) + vec3(0.25, 0.7, 1.0) * flash * keep;
}
