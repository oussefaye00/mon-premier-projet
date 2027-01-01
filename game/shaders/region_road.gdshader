shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Rues de la région. COLOR.r : genre (0 à 8 routes revêtues, 9 chemin revêtu, 10 trottoir, 11 béton des ponts, 12 voie ferrée, 13 rue de sable, 14 piste, 15 sentier) ;
// COLOR.g : 1 sens unique, 2 et 4 carrefour au début, à la fin, 8 bout arrondi.
#include "res://shaders/city.gdshaderinc"
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D tile_mask : filter_nearest, repeat_disable;
varying vec3 v_w;
varying vec3 v_n;
varying flat ivec2 v_k;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
	v_k = ivec2(int(COLOR.r * 255.0 / 16.0 + 0.3), int(COLOR.g * 255.0 + 0.5));
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	p.xyz *= 1.0 - (v_k.x == 11 ? 0.0 : 0.0020 + 0.05 * CUSTOM0.x * 255.0 / 1000.0);          // rapprochée de l'œil : jamais de clignotement avec le sol
	POSITION = PROJECTION_MATRIX * p;
}

float line(float x, float w, float aa) { return 1.0 - smoothstep(w - aa, w + aa, abs(x)); }

void fragment() {
	vec2 q = (v_w.xz - vec2(-768.0)) / 128.0;
	if (q.x >= 0.0 && q.y >= 0.0 && q.x < 11.0 && q.y < 11.0) {
		if (texelFetch(tile_mask, ivec2(int(q.x) + 1, 11 - int(q.y)), 0).r > 0.5) { discard; }
	}
	int k = v_k.x;
	bool cap = (v_k.y & 8) != 0;
	float dist = length(VERTEX);
	float w = UV2.x;
	float e = min(UV.x, w - UV.x);                                      // distance au bord
	vec3 nz = texture(noise, v_w.xz * 0.045).rgb;
	vec3 n2 = texture(noise, v_w.xz * 0.19).rgb;
	float rag = (nz.g - 0.5) * 1.1 + (n2.b - 0.5) * 0.5;
	vec3 n = normalize(v_n);
	vec3 col;
	float ro = 0.92;
	float L = 0.0;
	vec2 uv = v_w.xz * 0.25;
	if (k == 11) { uv = UV * 0.5; L = 3.0; }
	else if (k == 10) { L = 3.0; }
	else if (k == 12) { uv = v_w.xz * 0.35; L = 10.0; }
	else if (k >= 13) { uv = v_w.zx * 0.23; L = 6.0; }
	else if (k == 9) { L = 2.0; uv = v_w.xz * 0.5; }
	vec4 a = texture(tex_a, vec3(uv, L));
	a.rgb = tx(a.rgb);
	vec4 b = texture(tex_b, vec3(uv, L));
	col = a.rgb;
	if (!cap && k != 11 && k != 10 && e < (k >= 13 ? 0.55 : 0.28) + rag * (k >= 13 ? 1.3 : 0.55)) { discard; }      // bord rongé par le sable
	if (k == 10 && e < 0.06 + rag * 0.16) { discard; }
	if (k <= 8) {
		vec3 c2 = tx(texture(tex_a, vec3(uv.yx * 0.19 + 0.37, 0.0)).rgb);
		col *= 0.72 + dot(c2, vec3(0.33)) / 0.36 * 0.28;
		col = col * 1.45 + vec3(0.020, 0.017, 0.013);
		float patch_ = smoothstep(0.60, 0.66, texture(noise, v_w.xz * 0.021 + 0.4).g);
		col *= mix(1.0, 0.74, patch_ * 0.7);                               // reprises d'enrobé
		ro = 0.86;
		if (!cap && k <= 5) {
			float aa = fwidth(UV.x) * 0.7 + 0.004;
			float s = UV.y;
			float room = 9.0;
			float on = (((v_k.y & 2) != 0) ? step(room, s) : 1.0) * (((v_k.y & 4) != 0) ? step(room, UV2.y - s) : 1.0);
			bool one = (v_k.y & 1) != 0;
			float m = 0.0;
			float lanes = one ? max(1.0, floor(w / 3.4)) : max(2.0, floor(w / 3.4 * 0.5) * 2.0);
			float x = UV.x / w * lanes;
			float near_ = abs(x - floor(x + 0.5)) * w / lanes;
			float idx = floor(x + 0.5);
			if (idx > 0.5 && idx < lanes - 0.5) {
				bool mid = !one && abs(idx - lanes * 0.5) < 0.1;
				m = line(near_, 0.065, aa) * (mid && lanes > 2.5 ? 1.0 : step(fract(s / 9.0), 0.36));
			}
			if (k <= 3) { m = max(m, line(e - 0.42, 0.06, aa)); }
			m *= on * smoothstep(0.18, 0.5, n2.r + 0.16) * (k <= 2 ? 0.92 : 0.66);
			col = mix(col, vec3(0.66, 0.64, 0.58), m);
		}
		float dust = smoothstep(1.7, 0.2, e + rag * 1.2) * (k <= 2 ? 0.55 : 0.85) + smoothstep(0.60, 0.95, nz.b) * (k >= 4 ? 0.42 : 0.14);
		if (cap) { dust = smoothstep(0.52, 0.80, nz.b) * 0.5; }
		col = mix(col, vec3(0.340, 0.282, 0.206) * (0.8 + 0.4 * a.a), clamp(dust, 0.0, 0.9) * 0.75);
	} else if (k == 10) {
		col = mix(col * 1.05, vec3(0.340, 0.282, 0.206), smoothstep(0.45, 0.95, nz.b + n2.g * 0.3) * 0.8);
	} else if (k == 12) {
		col = col * vec3(0.80, 0.74, 0.68);
		float s = UV.y / 0.62;
		float x = UV.x - w * 0.5;
		float sl = line(fract(s) - 0.5, 0.2, fwidth(s)) * step(abs(x), 1.28);
		col = mix(col, vec3(0.44, 0.42, 0.39), sl * 0.85);
		float r = line(abs(x) - 0.7525, 0.045, fwidth(x) + 0.01);
		col = mix(col, vec3(0.30, 0.25, 0.22), r);
		ro = mix(0.95, 0.35, r);
	} else if (k >= 13) {
		float c = abs(UV.x - w * 0.5);
		float rut = line(c - 0.78, 0.30, 0.22);
		col = mix(col * 0.62, vec3(0.350, 0.292, 0.215) * (0.75 + a.a * 0.5), 0.55);
		col *= 0.93 + 0.20 * nz.r;
		if (k <= 14 && !cap) { col *= 1.0 - 0.13 * rut; }
	}
	vec2 nm = (b.xy * 2.0 - 1.0) * (1.0 - smoothstep(10.0, 70.0, dist));
	if (k == 11) {
		col = mix(vec3(0.46, 0.44, 0.40), col, 0.35) * (0.8 + 0.3 * nz.r);
	} else {
		n = normalize(n + vec3(nm.x, 0.0, -nm.y) * 0.7);
	}
	float pud = g_wet * smoothstep(0.52, 0.70, nz.g) * step(float(k), 14.5) * step(0.9, n.y);
	n = normalize(mix(n, vec3(0.0, 1.0, 0.0), pud * 0.9 * step(0.5, n.y)));
	col *= mix(1.0, 0.52, g_wet);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec4 z = zone(v_w.xz);
	ALBEDO = srgb(col);
	ROUGHNESS = mix(mix(ro, ro * 0.6, g_wet), 0.06, pud);
	SPECULAR = 0.35;
	AO = 1.0;
	OPEN_SKY(1.0)
	vec3 shine = col * LAMP * z.g * g_night * 1.9;
	SHINE(shine)
}
