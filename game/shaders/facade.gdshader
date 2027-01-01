shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/city.gdshaderinc"
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray tex_b : filter_linear_mipmap, repeat_enable;
uniform vec3 accents[12] : source_color;
varying flat vec4 v_k;
varying vec3 v_w;
varying vec3 v_n;

void vertex() {
	v_k = CUSTOM0;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	COLOR.rgb = lin(COLOR.rgb);
}

void fragment() {
	float layer = floor(v_k.x * 255.0 + 0.5);
	int acc = int(v_k.y * 255.0 + 0.5);
	vec4 a = texture(tex_a, vec3(UV, layer));
	a.rgb = tx(a.rgb);
	vec4 b = texture(tex_b, vec3(UV, layer));
	float wall = smoothstep(0.70, 0.92, a.a);
	float ac = smoothstep(0.15, 0.40, a.a) * (1.0 - wall);
	vec3 col = a.rgb * mix(mix(vec3(1.0), tx(accents[acc]), ac), COLOR.rgb, wall);
	col *= mix(vec3(1.0), vec3(1.14, 1.0, 0.80), step(0.5, v_k.w) * (1.0 - g_night));      // sous la halle, la lumière du jour a déjà rebondi sur le sable et les murs
	float h = COLOR.a * 25.0;
	vec3 n = normalize(v_n);
	vec4 z = zone(v_w.xz + n.xz * 1.8);
	float up = step(0.7, n.y);
	float inn = step(0.5, v_k.w);      // intérieur de halle : ni ciel, ni poussière, lampes au plafond
	// poussière et projections au pied des murs
	float dirt = (1.0 - smoothstep(0.0, 1.5, h + (a.r - 0.5) * 1.6)) * (1.0 - up) * (1.0 - inn) * 0.55;
	col = mix(col, col * vec3(0.62, 0.50, 0.38) + vec3(0.035, 0.022, 0.010), dirt);
	vec3 t = up > 0.5 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 u = cross(n, t);
	vec2 nm = (b.xy * 2.0 - 1.0) * mix(1.0, 0.45, wall);
	vec3 w = normalize(t * nm.x + u * nm.y + n * sqrt(max(0.05, 1.0 - dot(nm, nm))));
	NORMAL = normalize((VIEW_MATRIX * vec4(w, 0.0)).xyz);
	float ao = mix(z.r, 1.0, smoothstep(0.0, 15.0, h) * 0.75);
	ao = mix(mix(ao, 1.0, up), 0.62, inn);
	ALBEDO = srgb(col * mix(1.0, 0.72, g_wet * up * (1.0 - inn)));
	ROUGHNESS = mix(b.z, b.z * 0.45, g_wet * up * (1.0 - inn));
	SPECULAR = 0.4;
	AO = ao;
	OPEN_SKY(AO)
	AO_LIGHT_AFFECT = 0.25;
	// nuit : lampadaires sur le bas des façades, fenêtres et boutiques éclairées
	float lh = (h - 5.0) / 6.5;
	vec3 e = col * LAMP * z.g * exp(-lh * lh) * 1.9 * (1.0 - up);
	e = mix(e, col * LAMP * (0.16 + z.g * 1.3), inn);
	float r = hash1(floor(UV) + vec2(v_k.z * 255.0, floor(v_w.y * 0.31) + floor(dot(v_w.xz, t.xz) * 0.31)));
	bool shop = layer >= 28.0 && layer <= 46.0;
	float on = shop ? step(0.22, hash1(vec2(v_k.z * 91.0, 3.0))) : step(layer == 20.0 || layer == 21.0 || layer == 22.0 ? 0.80 : 0.62, r);
	vec3 wc = shop ? mix(vec3(1.0, 0.86, 0.66), vec3(0.80, 0.92, 1.0), step(0.6, fract(v_k.z * 37.0))) : mix(vec3(1.0, 0.70, 0.38), vec3(0.92, 0.95, 1.0), step(0.7, fract(r * 17.0)));
	e += (1.0 - inn) * (a.rgb * 1.6 + 0.12) * wc * b.a * on * (shop ? 1.35 : 0.30 + 0.55 * fract(r * 53.0));
	vec3 shine = e * g_night;
	// claustras vus de l'intérieur : le jour passe par les trous
	shine += g_sky_side * (1.0 - g_night) * inn * step(12.0, layer) * step(layer, 14.0) * (1.0 - smoothstep(0.04, 0.16, dot(a.rgb, vec3(0.333)))) * 1.6;
	SHINE(shine)
}
