shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back, sss_mode_skin;
// The skin round the eyes of the hero and of Voss: the same look as the head beside it, with eyes that move.
#include "eyes.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D skin_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float specular = 0.45;
uniform float rim = 0.06;
uniform float rim_tint = 0.7;
uniform float hollows = 0.0; // the red of orm_tex is baked shade: how much of it counts under direct light
uniform float tone = 1.0; // exposure of the skin, set by look/characters.gd

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	vec3 n;
	float drawn;
	float wet = draw_eyes(UV2, base, n, drawn);
	ALBEDO = base * mix(tone, 1.0, wet);
	ROUGHNESS = mix(mix(orm.g, 0.55, drawn), 0.08, wet);
	METALLIC = orm.b * (1.0 - wet);
	if (hollows > 0.0) {
		AO = mix(orm.r, 1.0, wet);
		AO_LIGHT_AFFECT = hollows;
	}
	SPECULAR = mix(specular, 0.5, wet);
	NORMAL_MAP = mix(texture(normal_tex, UV).rgb, vec3(0.5, 0.5, 1.0), max(drawn, wet));
	if (wet > 0.0 && dot(head_turn, head_turn) > 0.5) {
		NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(turned(head_turn, n), 0.0)).xyz, wet));
		EMISSION = vec3(0.85, 0.92, 1.0) * eye_spark(NORMAL, VIEW, length(VERTEX)) * wet * 0.8 + base * wet * 0.14; // never two black holes
	}
	SSS_STRENGTH = texture(skin_tex, UV).r * 0.35 * (1.0 - wet);
	RIM = rim;
	RIM_TINT = rim_tint;
}
