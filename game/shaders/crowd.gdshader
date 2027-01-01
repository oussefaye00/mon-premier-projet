shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/people.gdshaderinc"
#include "res://shaders/crowd.gdshaderinc"

void vertex() {
	skin_vertex(CUSTOM0, CUSTOM1, INSTANCE_CUSTOM, VERTEX, NORMAL, true);
	vec3 a; vec3 b; vec4 k; float ao;
	dress(CUSTOM0, CUSTOM1, INSTANCE_CUSTOM, COLOR, VERTEX, a, b, k, ao);
	v_a = a; v_b = b; v_m = k; v_ao = ao;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col; float ro; float sp;
	person(UV, UV2, col, ro, sp);
	vec4 z = zone(v_w.xz);
	if (!FRONT_FACING) { NORMAL = -NORMAL; col *= 0.55; }
	ALBEDO = srgb(col); ROUGHNESS = mix(ro, ro * 0.75, g_wet); SPECULAR = sp;
	AO = mix(0.6, 1.0, z.r);
	OPEN_SKY(AO)
	vec3 shine = col * (LAMP * z.g * g_night * 1.15 + vec3(0.075, 0.07, 0.062) * (1.0 - g_night));
	SHINE(shine)
}
