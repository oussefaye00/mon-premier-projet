shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
varying flat vec4 v_k;
varying vec3 v_w;

void vertex() {
	v_k = CUSTOM0;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float s = COLOR.a * g_wind;
	float p = w.x * 0.35 + w.z * 0.28;
	w.x += (sin(TIME * 1.7 + p) * 0.10 + sin(TIME * 4.3 + p * 3.1) * 0.035) * s;
	w.z += (cos(TIME * 1.3 + p * 1.2) * 0.08 + sin(TIME * 5.1 + p * 2.7) * 0.03) * s;
	v_w = w;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	COLOR.rgb = lin(COLOR.rgb);
}

void fragment() {
	int k = int(v_k.x * 255.0 + 0.5);
	vec3 col = COLOR.rgb;
	if (k == 1) {
		vec4 t = texture(atlas, UV);
		// garde la masse du feuillage au loin (niveau de détail calculé à la main : OpenGL ES n'a pas textureQueryLod)
		vec2 u = UV * vec2(textureSize(atlas, 0));
		vec2 dx = dFdx(u);
		vec2 dy = dFdy(u);
		float a = t.a * (1.0 + max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy)))) * 0.22);
		if (a < 0.5) { discard; }
		col *= tx(t.rgb);
	}
	vec4 z = zone(v_w.xz);
	NORMAL = FRONT_FACING ? NORMAL : normalize(NORMAL * vec3(0.6, 1.0, 0.6));
	ALBEDO = srgb(col);
	ROUGHNESS = 0.9;
	AO = mix(0.7, 1.0, z.r);
	OPEN_SKY(AO)
	vec3 shine = col * LAMP * z.g * g_night * 0.6;
	SHINE(shine)
}
