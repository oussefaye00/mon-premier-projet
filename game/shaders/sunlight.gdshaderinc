// Le soleil sous OpenGL et WebGL. Godot y ajoute une lumière à ombres dans une seconde passe, en additionnant des couleurs
// déjà codées (sRGB) : tout est délavé. On calcule donc ici ce qu'il faut ajouter pour que la somme tombe juste.
// Vaut tant qu'un effet d'écran est actif (voir daylight.gd) : la courbe de rendu est alors appliquée après l'addition.
global uniform vec3 g_sky_side;     // lumière du ciel sur une face verticale
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
global uniform vec4 g_sky_up;      // lumière du ciel sur une face vers le haut ; a = 1 quand le soleil porte des ombres
global uniform vec3 g_sky_dn;
varying float v_sky;               // part de ciel visible, écrite par fragment()
varying vec3 v_glow;               // lumière déjà posée par fragment() : lampadaires, fenêtres
#define OPEN_SKY(x) v_sky = x; v_glow = vec3(0.0);
#define SHINE(e) EMISSION = srgb(e); v_glow = e;

void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 l = LIGHT_COLOR * ATTENUATION / PI * nl;
	float k = 1.0;
	if (LIGHT_IS_DIRECTIONAL && g_sky_up.a > 0.5) {
		float y = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
		vec3 b = max(ALBEDO, vec3(0.004));
		vec3 a = b * mix(g_sky_side, y > 0.0 ? g_sky_up.rgb : g_sky_dn, abs(y)) * v_sky + v_glow;
		l = lin(max(srgb(a + b * l) - srgb(a), vec3(0.0))) / b;
		k = 0.5;
	}
	DIFFUSE_LIGHT += l;
	if (ROUGHNESS < 0.7) {
		float nh = clamp(dot(NORMAL, normalize(VIEW + LIGHT)), 0.0, 1.0);
		float r = ROUGHNESS * ROUGHNESS;
		float d = nh * nh * (r * r - 1.0) + 1.0;
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * nl * SPECULAR_AMOUNT * k * 0.0035 * r * r / (d * d);
	}
}
#else
#define OPEN_SKY(x)
#define SHINE(e) EMISSION = e;
#endif
