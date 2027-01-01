shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D tile_mask : filter_linear, repeat_disable;
uniform sampler2D shore : filter_linear, repeat_disable;
uniform vec4 shore_rect;
varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 t = (vec2(v_w.x + 768.0, 640.0 - v_w.z) / 128.0 + 1.0) / 13.0;
	float m = 0.0;
	if (t.x > 0.0 && t.x < 1.0 && t.y > 0.0 && t.y < 1.0) { m = textureLod(tile_mask, t, 0.0).r; }
	VERTEX.y -= m > 0.02 ? 1.0 + 3.0 * m : 0.0;
}

void fragment() {
	vec2 s = (v_w.xz - shore_rect.xy) / shore_rect.zw;
	if (texture(shore, s).g < 0.5) { discard; }
	ALBEDO = texture(tex, UV).rgb;
	ROUGHNESS = 1.0;
	OPEN_SKY(1.0)
	vec3 shine = tx(ALBEDO) * LAMP * 0.22 * g_night;
	SHINE(shine)
}
