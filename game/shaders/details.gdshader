shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying flat vec4 v_k;
varying vec3 v_w;

void vertex() {
	v_k = CUSTOM0;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	COLOR.rgb = lin(COLOR.rgb);
}

void fragment() {
	int k = int(v_k.x * 255.0 + 0.5);
	vec3 col = COLOR.rgb;
	vec4 z = zone(v_w.xz);
	float ro = 0.72;
	if (k == 1) { col *= tx(texture(atlas, UV).rgb); }
	else if (k == 5) {                       // tôle de conteneur, ondulée par le calcul
		float s = sin(UV.x * 6.2832 * 22.0);
		col *= 0.86 + 0.14 * s;
		ro = 0.6;
	}
	float sp = 0.35;
	if (k == 6) { ro = 0.46; sp = 0.5; }     // bronze patiné
	ALBEDO = srgb(col);
	ROUGHNESS = mix(ro, ro * 0.6, g_wet);
	SPECULAR = sp;
	AO = mix(0.75, 1.0, z.r);
	OPEN_SKY(AO)
	vec3 e = col * LAMP * z.g * 0.9;
	if (k == 2) { e = vec3(1.0, 0.74, 0.44) * 5.0; }
	vec3 shine = e * g_night;
	SHINE(shine)
}
