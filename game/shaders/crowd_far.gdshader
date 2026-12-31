shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/people.gdshaderinc"
#include "res://shaders/crowd.gdshaderinc"

void vertex() {
	skin_vertex(CUSTOM0, CUSTOM1, INSTANCE_CUSTOM, VERTEX, NORMAL, false);
	dress(CUSTOM0, CUSTOM1, INSTANCE_CUSTOM, COLOR, VERTEX);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 z = zone(v_w.xz);
	vec3 col = (v_m.y > 1.5 ? mix(v_a, v_b, 0.35) : v_a) * min(v_ao, 1.0);
	ALBEDO = col; ROUGHNESS = 0.9;
	AO = mix(0.6, 1.0, z.r);
	EMISSION = col * LAMP * z.g * g_night * 1.15;
}
