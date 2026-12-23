shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// Whatever somebody wears or carries: hats, bags, weapons, a shield, an umbrella. Plain materials cannot go dot by dot, and
// gear that went by transparency stood in the air while the body under it was gone. look/characters.gd (_fit) turns them into
// this one, with their own numbers, so everything on a person goes by the same dots at the same moment.
#define PERSON
#include "res://look/shaders/sight.gdshaderinc"
uniform vec4 colour : source_color = vec4(1.0);
uniform sampler2D colour_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float painted = 0.0; // 1: the vertices carry the colour
uniform float metal = 0.0;
uniform float rough = 1.0;
uniform float shine = 0.5;
uniform float rim = 0.0;
uniform float rim_tint = 0.5;
uniform float lamp = 0.0; // 1: gives light and takes none
uniform vec3 glow : source_color = vec3(0.0);
uniform float glow_energy = 1.0;

void vertex() {
	vec3 c = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	COLOR.rgb = mix(vec3(1.0), c, painted);
}

void fragment() {
	if (!IN_SHADOW_PASS && cut_person(VERTEX, FRAGCOORD.xy)) { discard; }
	vec3 base = colour.rgb * COLOR.rgb * texture(colour_tex, UV).rgb;
	ALBEDO = base * (1.0 - lamp);
	EMISSION = base * lamp + glow * glow_energy;
	METALLIC = metal * (1.0 - lamp);
	ROUGHNESS = mix(rough, 1.0, lamp);
	SPECULAR = shine * (1.0 - lamp);
	RIM = rim * (1.0 - lamp);
	RIM_TINT = rim_tint;
}
