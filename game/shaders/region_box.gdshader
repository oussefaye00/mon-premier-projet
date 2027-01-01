shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_disabled;
// Un bâtiment vu de loin : un volume, ses étages et ses travées. Il s'efface dès que le vrai quartier est chargé.
#include "res://shaders/city.gdshaderinc"
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 accents[12] : source_color;
uniform sampler2D sec_mask : filter_nearest, repeat_disable;
uniform sampler2D tile_mask : filter_nearest, repeat_disable;
uniform vec2 origin;
varying flat vec4 v_k;
varying flat vec4 v_c;
varying vec2 v_m;
varying flat vec2 v_s;
varying vec3 v_n;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	ivec2 s = ivec2(floor(vec2(c.x - origin.x, -c.z - origin.y) / 256.0));
	vec2 t = floor((c.xz - vec2(-768.0)) / 128.0);
	bool gone = texelFetch(sec_mask, s, 0).r > 0.5;
	if (t.x >= 0.0 && t.y >= 0.0 && t.x < 11.0 && t.y < 11.0) { gone = texelFetch(tile_mask, ivec2(int(t.x) + 1, 11 - int(t.y)), 0).r > 0.5; }
	if (gone) { VERTEX = vec3(0.0, -99999.0, 0.0); }
	v_k = INSTANCE_CUSTOM;
	v_c = vec4(lin(COLOR.rgb), COLOR.a);
	vec3 sz = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	v_s = vec2(abs(NORMAL.x) > 0.5 ? sz.z : sz.x, sz.y - 2.0);
	v_m = vec2(UV.x, UV.y * sz.y - 2.0);
	v_n = NORMAL;
}

void fragment() {
	float n_ = floor(v_k.a / 64.0);
	float win = v_k.a - n_ * 64.0;
	vec3 col;
	float glow = 0.0;
	if (v_n.y > 0.5) {
		col = mix(vec3(0.40, 0.365, 0.315), lin(v_k.rgb) * 1.0, 0.5) * (0.72 + 0.5 * hash1(v_k.rg * 97.0));
	} else {
		float bays = max(1.0, floor(v_s.x / 3.15 + 0.5));
		vec2 uv = vec2(v_m.x * bays, v_m.y / v_s.y * n_);
		vec4 a = texture(tex_a, vec3(uv.x, -uv.y, win));
		a.rgb = tx(a.rgb);
		float wall = smoothstep(0.6, 0.9, a.a);
		float ac = smoothstep(0.15, 0.40, a.a) * (1.0 - wall);
		float blind = step(0.5, abs(v_n.x)) * 0.7;
		col = a.rgb * mix(mix(vec3(1.0), tx(accents[int(v_c.a * 15.0 + 0.5) % 12]), ac), v_c.rgb, wall);
		col = mix(col, v_c.rgb * 0.78, blind);
		float r = hash1(floor(uv) + v_k.rg * 255.0);
		glow = step(0.62, r) * (1.0 - wall) * 0.6 * (1.0 - blind * 0.6);
		col *= mix(0.72, 1.0, smoothstep(0.0, 4.0, v_m.y));
	}
	ALBEDO = srgb(col);
	ROUGHNESS = 0.9;
	AO = 1.0;
	OPEN_SKY(1.0)
	vec3 shine = vec3(1.0, 0.72, 0.42) * glow * g_night;
	SHINE(shine)
}
