extends RefCounted
## Fewer shader texts for the first launch. The engine translates one text for every combination of switches a
## StandardMaterial3D has, about 3 CPU seconds each, and most switches here differ without showing: emission off is
## the same picture as black emission, and a missing texture reads the same through any channel.
## Call it on a new material BEFORE it goes onto a mesh or a node: the engine translates at that moment, and a change
## afterwards costs one more text instead of one less.

## `both`: also drop back face culling, for flat things on a wall or the ground, where the back is never in sight.
## Not for solid shapes: their back faces land in the shadow map and roughen their own shadow edge.
static func tidy(m: StandardMaterial3D, both := false) -> StandardMaterial3D:
	if both and m.cull_mode == BaseMaterial3D.CULL_BACK:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and m.depth_draw_mode == BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY:
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED # see-through things write no depth either way
	if m.roughness_texture == null:
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return m
	if not m.emission_enabled:
		m.emission_enabled = true
		m.emission = Color.BLACK
		m.emission_texture = null
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	elif m.emission_operator == BaseMaterial3D.EMISSION_OP_MULTIPLY and m.emission.r == m.emission.g and m.emission.g == m.emission.b:
		# grey x texture is black + texture with the grey in the strength
		m.emission_energy_multiplier *= m.emission.srgb_to_linear().r if m.emission_texture else 0.0
		m.emission = Color.BLACK
		m.emission_operator = BaseMaterial3D.EMISSION_OP_ADD
	return m
