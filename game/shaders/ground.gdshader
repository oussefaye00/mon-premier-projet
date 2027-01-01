shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/city.gdshaderinc"
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray tex_b : filter_linear_mipmap, repeat_enable;
// taille d'un motif, en mètres : bitume, voie, pavés, dalles, bordure, herbe, terre, quai, place, sable, roche, peinture, carreaux, pavés ronds
const float SC[14] = float[14](0.25, 0.25, 0.5, 0.25, 0.5, 0.25, 0.25, 0.125, 0.25, 0.25, 0.125, 0.5, 0.5, 0.5);
varying flat vec4 v_k;
varying vec3 v_w;
varying vec3 v_n;

void vertex() {
	v_k = CUSTOM0;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
	COLOR.rgb = lin(COLOR.rgb);
	// marquage : rapproché de l'œil pour ne jamais clignoter avec le bitume
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	p.xyz *= 1.0 - 0.0022 * CUSTOM0.y;
	POSITION = PROJECTION_MATRIX * p;
}

void fragment() {
	int L = int(v_k.x * 255.0 + 0.5);
	vec2 uv = UV * SC[L];
	vec4 a = texture(tex_a, vec3(uv, float(L)));
	a.rgb = tx(a.rgb);
	vec4 b = texture(tex_b, vec3(uv, float(L)));
	vec4 z = zone(v_w.xz);
	vec3 col = a.rgb;
	float far = clamp(-VERTEX.z / 60.0, 0.0, 1.0);
	if (L <= 1 || L == 5 || L == 6 || L == 9 || L == 7) {      // casse la répétition des grandes surfaces
		vec3 c2 = tx(texture(tex_a, vec3(uv.yx * 0.23 + 0.37, float(L))).rgb);
		col *= mix(0.72 + 1.0 * dot(c2, vec3(0.33)) / 0.36 * 0.28, 1.0, 0.25);
	}
	col *= L == 11 ? COLOR.rgb : mix(vec3(1.0), COLOR.rgb, step(0.5, float(L == 4 || L == 7)));
	if (L <= 1) { col = col * 1.55 + vec3(0.018, 0.015, 0.011); }
	float dust = z.b * (L == 11 ? 0.45 : (L <= 3 || L == 7 || L == 8 || L == 12 || L == 13 ? 1.0 : 0.0));
	dust *= smoothstep(0.02, 0.60, dust + (0.5 - a.a) * 0.6);
	col = mix(col, vec3(0.50, 0.355, 0.215) * (0.75 + 0.5 * a.a), dust * 0.80);
	vec3 n = normalize(v_n);
	vec3 t = abs(n.y) > 0.6 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 bt = cross(n, t);
	vec2 nm = (b.xy * 2.0 - 1.0) * (1.0 - far * 0.6);
	float pud = g_wet * smoothstep(0.35, 0.70, z.a + (0.5 - a.a) * 0.25) * step(0.9, n.y);
	nm *= 1.0 - pud * 0.92;
	vec3 w = normalize(t * nm.x + bt * nm.y + n);
	NORMAL = normalize((VIEW_MATRIX * vec4(w, 0.0)).xyz);
	col *= mix(1.0, 0.55, g_wet * 0.9);
	ALBEDO = srgb(col);
	float ro = mix(b.z, 0.97, dust * 0.6);
	ROUGHNESS = mix(mix(ro, ro * 0.62, g_wet), 0.06, pud);
	SPECULAR = 0.35 + 0.3 * pud;
	AO = z.r * b.a;
	OPEN_SKY(AO)
	AO_LIGHT_AFFECT = 0.15;
	vec3 shine = col * LAMP * z.g * g_night * 1.8;
	if (g_wet * g_night > 0.01 && n.y > 0.8) {      // la nuit, le sol mouillé renvoie les lampadaires en longues traînées
		vec3 eye = normalize(CAMERA_POSITION_WORLD - v_w);
		vec3 r = reflect(-eye, normalize(mix(vec3(0.0, 1.0, 0.0), w, 0.35)));
		float s = zone(v_w.xz + r.xz / max(r.y, 0.10) * 4.6).g;
		shine += LAMP * s * s * (0.04 + 0.96 * pow(1.0 - clamp(eye.y, 0.0, 1.0), 4.0)) * g_wet * g_night * mix(0.35, 1.1, pud);
	}
	SHINE(shine)
}
