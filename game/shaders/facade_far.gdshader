shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://shaders/city.gdshaderinc"
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 accents[12] : source_color;
uniform sampler2D tile_mask : filter_nearest, repeat_disable;   // 1 = dalle déjà affichée en détail
varying flat vec4 v_k;

void vertex() {
	v_k = CUSTOM0;
	ivec2 t = ivec2(CUSTOM0.zw * 255.0 + 0.5);
	if (t.x > 0 && texelFetch(tile_mask, t, 0).r > 0.5) { VERTEX = vec3(0.0, -500.0, 0.0); }
	COLOR.rgb = lin(COLOR.rgb);
}

void fragment() {
	float layer = floor(v_k.x * 255.0 + 0.5);
	vec4 a = texture(tex_a, vec3(UV, layer));
	a.rgb = tx(a.rgb);
	float wall = smoothstep(0.6, 0.9, a.a);
	float ac = smoothstep(0.15, 0.40, a.a) * (1.0 - wall);
	vec3 col = a.rgb * mix(mix(vec3(1.0), tx(accents[int(v_k.y * 255.0 + 0.5)]), ac), COLOR.rgb, wall);
	ALBEDO = srgb(col);
	ROUGHNESS = 0.9;
	AO = mix(0.6, 1.0, COLOR.a);
	OPEN_SKY(AO)
	float r = hash1(floor(UV) + v_k.yz * 255.0 + floor(COLOR.rg * 90.0));
	vec3 shine = vec3(1.0, 0.72, 0.42) * step(0.62, r) * (1.0 - wall) * 0.55 * g_night;
	SHINE(shine)
}
