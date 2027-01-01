shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// Halo au sol et colonne légère : là où il faut aller.
#include "res://shaders/color.gdshaderinc"
uniform vec3 tint : source_color = vec3(0.97, 0.72, 0.11);

void fragment() {
	float w = 0.5 + 0.5 * sin(UV.x * 62.83 + TIME * 1.5);
	ALBEDO = srgb(mix(tx(tint), vec3(1.0, 0.95, 0.85), w * 0.35));
	ALPHA = pow(1.0 - UV.y, 2.2) * 0.55;
}
