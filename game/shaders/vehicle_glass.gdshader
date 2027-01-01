shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx, blend_mix, depth_draw_never;
// Vitres du véhicule du joueur : on voit à travers, avec un reflet du ciel.
#include "res://shaders/color.gdshaderinc"
uniform float inside = 0.0;

void fragment() {
	ALBEDO = srgb(vec3(0.02, 0.03, 0.035));
	ROUGHNESS = 0.05;
	SPECULAR = 0.6;
	float f = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALPHA = mix(0.30 + 0.45 * f, 0.05 + 0.10 * f, inside);
}
