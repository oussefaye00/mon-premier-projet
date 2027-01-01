shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Feu tricolore : INSTANCE_CUSTOM.x = 0 rouge, 1 orange, 2 vert.
#include "res://shaders/color.gdshaderinc"
global uniform float g_night;
varying flat int v_p;
varying flat int v_s;

void vertex() {
	v_p = int(CUSTOM0.x * 255.0 + 0.5);
	v_s = int(INSTANCE_CUSTOM.x + 0.5);
}

void fragment() {
	vec3 c = v_p == 0 ? vec3(0.62, 0.63, 0.62) : vec3(0.03, 0.03, 0.032);
	EMISSION = vec3(0.0);
	if (v_p >= 2) {
		vec3 k = v_p == 2 ? vec3(1.0, 0.06, 0.03) : (v_p == 3 ? vec3(1.0, 0.45, 0.03) : vec3(0.05, 1.0, 0.35));
		c = k * 0.10;
		if (v_p - 2 == v_s) { EMISSION = srgb(k * mix(2.6, 3.4, g_night)); }
	}
	ALBEDO = srgb(c);
	ROUGHNESS = 0.6;
}
