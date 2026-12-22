shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, sss_mode_skin;
// Everybody but the hero. One material per sculpt; who a person is (clothes, hair, skin, crew colour)
// comes in as instance uniforms, so a street of strangers costs no extra materials.
// zones: red skin, green top, blue trousers, green+blue hair.
#include "res://look/shaders/sight.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;
uniform sampler2D emit_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform sampler2D zone_tex : hint_default_black, filter_linear_mipmap;
// average linear brightness of top, trousers and hair in the texture: a tint replaces that average
uniform vec3 zone_mean = vec3(0.1);
uniform float glow_energy = 1.3;
// a floor under black cloth so a figure still reads against a night street
uniform float lift = 0.05;

instance uniform vec4 top_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 legs_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 hair_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);
instance uniform vec4 skin_tone : source_color = vec4(1.0, 1.0, 1.0, 1.0);
instance uniform vec4 edge : source_color = vec4(0.45, 0.6, 1.0, 0.1);
instance uniform vec4 glow_tint : source_color = vec4(1.0, 1.0, 1.0, 0.0);

varying vec3 world_normal;

void vertex() {
	world_normal = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	if (!IN_SHADOW_PASS && cut_person(VERTEX, FRAGCOORD.xy)) { discard; } // look/: off unless Look feeds this material
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 zone = texture(zone_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	float light = dot(base, vec3(0.2126, 0.7152, 0.0722));
	float hair = zone.g * zone.b;
	float top = zone.g * (1.0 - zone.b);
	float legs = zone.b * (1.0 - zone.g);
	base = mix(base, top_tint.rgb * clamp(light / zone_mean.x, 0.12, 2.2), top * top_tint.a);
	base = mix(base, legs_tint.rgb * clamp(light / zone_mean.y, 0.12, 2.2), legs * legs_tint.a);
	base = mix(base, hair_tint.rgb * clamp(light / zone_mean.z, 0.1, 2.0), hair * hair_tint.a);
	base = mix(base, base * skin_tone.rgb, zone.r);
	float cloth = (1.0 - zone.r) * (1.0 - orm.b);
	ALBEDO = base;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	// rain sits on shoulders, heads and thighs
	float up = smoothstep(0.35, 0.9, normalize(world_normal).y);
	ROUGHNESS = orm.g * (1.0 - 0.32 * up * cloth);
	METALLIC = orm.b;
	SPECULAR = mix(0.5, 0.38, zone.r);
	SSS_STRENGTH = zone.r * 0.35;
	// fibres catch light at grazing angles; skin and metal do not
	RIM = cloth * smoothstep(0.35, 0.8, orm.g) * 0.45;
	RIM_TINT = 0.6;
	float facing = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0) * (0.55 + 0.45 * up);
	vec3 glow = texture(emit_tex, UV).rgb;
	glow = mix(glow, glow_tint.rgb * max(glow.r, max(glow.g, glow.b)), glow_tint.a);
	EMISSION = glow * glow_energy + base * lift + edge.rgb * rim * edge.a;
}
