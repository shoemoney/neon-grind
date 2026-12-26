shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// The gang's iron (ai/gear.gd): worn paint with its own relief and roughness, and it goes dot by dot with the man who
// wears it, as player/gear.gdshader does for plain things. The sheets come from tools/rig_cast.py.
#define PERSON
#include "res://look/shaders/sight.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

void fragment() {
	if (!IN_SHADOW_PASS && cut_person(VERTEX, FRAGCOORD.xy)) { discard; }
	vec3 base = texture(albedo_tex, UV).rgb * COLOR.rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	ALBEDO = base;
	// a little of its own colour: a black plate keeps its shape against a black street
	EMISSION = base * 0.035;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = orm.g;
	METALLIC = orm.b * 0.8;
	RIM = 0.35;
	RIM_TINT = 0.5;
}
