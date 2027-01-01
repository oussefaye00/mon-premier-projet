shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/people.gdshaderinc"
uniform vec3 skin : source_color = vec3(0.36, 0.23, 0.16);
uniform vec3 hair : source_color = vec3(0.05, 0.04, 0.04);
uniform vec3 top1 : source_color = vec3(0.8);
uniform vec3 top2 : source_color = vec3(0.2);
uniform vec3 bot1 : source_color = vec3(0.2, 0.3, 0.5);
uniform vec3 bot2 : source_color = vec3(0.1, 0.15, 0.3);
uniform vec3 head1 : source_color = vec3(0.8);
uniform vec3 head2 : source_color = vec3(0.3);
uniform vec3 shoe : source_color = vec3(0.6);
uniform vec3 patterns = vec3(0.0, 1.0, 0.0);      // tissu du haut, du bas, de la coiffe
uniform float embroidery = 0.0;
uniform float beard = 0.0;
uniform float phone = 0.0;
uniform float outside = 1.0;

void vertex() {
	int m = int(COLOR.r * 255.0 / 16.0);
	v_ao = COLOR.g * 255.0 / 190.0;
	v_m = vec4(float(m), 0.0, 0.0, beard);
	v_a = tx(skin); v_b = tx(hair);
	if (m == 1) { v_a = tx(top1); v_b = tx(top2); v_m.yz = vec2(patterns.x, embroidery); }
	else if (m == 2) { v_a = tx(bot1); v_b = tx(bot2); v_m.y = patterns.y; }
	else if (m == 3) { v_a = tx(shoe); }
	else if (m == 4) { v_a = tx(hair); }
	else if (m == 5) { v_a = tx(head1); v_b = tx(head2); v_m.y = patterns.z; }
	else if (m == 7) { v_a = vec3(0.86, 0.60, 0.05); }           // mètre de couturière
	else if (m == 11) { v_a = tx(hair); v_b = tx(skin); }
	else if (m == 8) { v_a = vec3(0.72, 0.71, 0.68); }
	else if (m == 9) { v_a = vec3(0.012); if (phone < 0.5) { VERTEX = vec3(0.0); } }
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col; float ro; float sp;
	person(UV, UV2, col, ro, sp);
	if (v_m.x > 6.5 && v_m.x < 7.5) { col *= mix(1.0, 0.2, step(0.84, fract(UV.y * 50.0)) * step(UV.x, fract(UV.y * 10.0) > 0.8 ? 0.8 : 0.45)); }
	vec4 z = mix(vec4(1.0, 0.0, 0.0, 0.0), zone(v_w.xz), outside);
	if (!FRONT_FACING) { NORMAL = -NORMAL; col *= 0.55; }
	ALBEDO = srgb(col); ROUGHNESS = mix(ro, ro * 0.75, g_wet * outside); SPECULAR = sp;
	AO = mix(0.6, 1.0, z.r);
	OPEN_SKY(AO)
	vec3 shine = col * (LAMP * z.g * g_night * 1.15 + vec3(0.075, 0.07, 0.062) * (1.0 - g_night));
	SHINE(shine)
}
