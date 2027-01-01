shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/city.gdshaderinc"
#include "res://shaders/vehicle.gdshaderinc"

void vertex() {
	car_vertex(CUSTOM0, INSTANCE_CUSTOM, COLOR, UV2, UV, VERTEX, NORMAL);
	v_l = car_lights(INSTANCE_CUSTOM.z);
	v_side = VERTEX.x;
	v_paint = COLOR.rgb;
	v_ao = CUSTOM0.y;
	v_in = CUSTOM0.w;
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 col; float ro; float sp; vec3 em;
	car_look(UV, col, ro, sp, em);
	vec4 z = zone(v_w.xz);
	col *= mix(1.0, 0.55, v_in * g_night);      // la nuit, l'habitacle reste dans l'ombre : on voit mieux la route
	ALBEDO = srgb(col);
	ROUGHNESS = mix(ro, ro * 0.6, g_wet);
	SPECULAR = sp;
	AO = mix(0.6, 1.0, z.r) * v_ao;
	OPEN_SKY(AO)
	vec3 shine = em + col * LAMP * z.g * g_night * 1.1 + col * v_in * mix(0.16, 0.05, g_night);
	SHINE(shine)
}
