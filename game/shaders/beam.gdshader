shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Lumière des phares posée sur la chaussée : deux nappes qui s'élargissent et se rejoignent devant la voiture.
#include "res://shaders/color.gdshaderinc"
global uniform float g_wet;

void vertex() {
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	p.xyz *= 1.0 - 0.035;                    // rapprochée de l'œil sans changer de place à l'écran : elle ne passe pas sous une chaussée bombée
	POSITION = PROJECTION_MATRIX * p;
}

void fragment() {
	float z = UV.y;                          // 0 au pare-chocs, 1 au bout du faisceau
	float x = abs(UV.x * 2.0 - 1.0);         // symétrique : un calcul pour les deux phares
	float w = mix(0.10, 0.40, z);
	float c = x - mix(0.15, 0.22, z);
	float side = exp(-c * c / (w * w)) + 0.55 * exp(-x * x / (w * w * 1.6));
	float along = smoothstep(0.0, 0.22, z) * pow(1.0 - z, 0.95);
	float k = side * along * smoothstep(1.0, 0.72, x) * COLOR.a * mix(1.0, 0.72, g_wet);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	k *= 0.34;                               // ici l'addition se fait sur des couleurs déjà codées : elle éclaircit davantage
#endif
	ALBEDO = srgb(vec3(1.0, 0.86, 0.64) * k * 0.55);
}
