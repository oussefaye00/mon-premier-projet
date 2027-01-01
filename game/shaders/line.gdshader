shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// TER, BRT, voies et stations. UV.x : matière (0 mat, 1 vitre, 2 feu blanc, 3 ballast, 4 affichage, 5 béton, 6 habitacle, 7 laque, 8 feu rouge, 9 rail) ; UV.y : sens d'ouverture d'une porte ; UV2 : mètres.
#include "res://shaders/city.gdshaderinc"
uniform float doors = 0.0;
varying flat float v_m;
varying vec3 v_w;
varying vec3 v_c;

void vertex() {
	VERTEX.z += UV.y * doors * 0.62;
	v_m = UV.x;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_c = lin(COLOR.rgb);
}

void fragment() {
	int m = int(v_m + 0.5);
	vec3 c = v_c;
	float ro = 0.75;
	float sp = 0.3;
	vec3 em = vec3(0.0);
	vec4 z = zone(v_w.xz);
	if (m == 1) { ro = 0.08; sp = 0.8; em = vec3(0.55, 0.44, 0.28) * g_night * 0.55; }
	else if (m == 2) { em = vec3(1.0, 0.95, 0.85) * mix(0.35, 1.5, g_night); }
	else if (m == 8) { em = vec3(1.0, 0.06, 0.03) * mix(0.15, 1.0, g_night); }
	else if (m == 3) {
		float s = fract(UV2.y / 0.6);
		float n = hash1(floor(v_w.xz * 9.0));
		float fade = clamp(1.0 - fwidth(UV2.y) * 2.5, 0.0, 1.0);
		c *= mix(0.86, 0.6 + 0.55 * n, fade);
		float t = step(s, 0.42) * step(abs(abs(UV2.x) - 2.1), 1.25);
		c = mix(c, vec3(0.33, 0.315, 0.29) * (0.85 + 0.2 * n), t * mix(0.4, 1.0, fade));
		ro = 0.95;
	}
	else if (m == 4) { em = c * mix(0.5, 0.9, g_night); }
	else if (m == 5) {
		float n = hash1(floor(v_w.xz * 3.0));
		vec2 q = abs(fract(UV2 / vec2(1.0, 1.0)) - 0.5);
		c *= 0.94 + 0.08 * n - 0.14 * smoothstep(0.485, 0.497, max(q.x, q.y)) * clamp(1.0 - fwidth(UV2.y) * 9.0, 0.0, 1.0);
		ro = mix(0.85, 0.35, g_wet);
	}
	else if (m == 6) { em = c * mix(0.10, 0.55, g_night); }
	else if (m == 7) { ro = 0.28; sp = 0.5; }
	else if (m == 9) { ro = 0.3; sp = 0.7; }
	ALBEDO = srgb(c);
	ROUGHNESS = ro;
	SPECULAR = sp;
	AO = z.r;
	OPEN_SKY(AO)
	em += c * LAMP * z.g * g_night * 1.1;
	SHINE(em)
}
