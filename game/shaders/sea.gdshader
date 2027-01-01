shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
#include "res://shaders/city.gdshaderinc"
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D shore : filter_linear, repeat_disable;
uniform vec4 shore_rect;
uniform sampler2D wide : filter_linear, repeat_disable;      // rivage de toute la région
uniform vec4 wide_rect;
uniform float g_time;
varying vec3 v_w;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(v_w.x * 0.11 + TIME * 0.9) * 0.10 + sin(v_w.z * 0.17 - TIME * 1.1) * 0.08;
}

void fragment() {
	float dist = length(VERTEX);
	vec2 p = v_w.xz;
	vec2 n1 = texture(noise, p * 0.021 + vec2(TIME * 0.011, TIME * 0.007)).xy * 2.0 - 1.0;
	vec2 n2 = texture(noise, p * 0.083 - vec2(TIME * 0.017, -TIME * 0.013)).xy * 2.0 - 1.0;
	vec2 n3 = texture(noise, p * 0.0043 + vec2(TIME * 0.002)).xy * 2.0 - 1.0;
	float fade = 1.0 / (1.0 + dist * 0.004);
	vec2 n = (n1 * 0.55 + n2 * 0.35 * fade + n3 * 0.5) * 0.34 * mix(0.45, 1.0, fade);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(n.x, 1.0, n.y)), 0.0)).xyz);
	vec2 su = (p - shore_rect.xy) / shore_rect.zw;
	vec2 wu = (p - wide_rect.xy) / wide_rect.zw;
	float s = su.x > 0.02 && su.y > 0.02 && su.x < 0.98 && su.y < 0.98 ? texture(shore, su).r : (wu.x > 0.0 && wu.y > 0.0 && wu.x < 1.0 && wu.y < 1.0 ? texture(wide, wu).r : 1.0);
	float d = s * s * 160.0;                 // distance au rivage (m)
	vec3 deep = vec3(0.006, 0.055, 0.085);
	vec3 shallow = vec3(0.045, 0.23, 0.22);
	vec3 col = mix(shallow, deep, smoothstep(0.0, 60.0, d + n1.x * 8.0));
	float wave = sin(d * 0.55 + TIME * 0.75 + n1.x * 4.0);
	float foam = smoothstep(0.55, 0.95, wave) * smoothstep(26.0, 2.0, d) + smoothstep(3.6, 0.4, d + n1.y * 2.2);
	foam *= smoothstep(-0.25, 0.45, n2.x + n1.y * 0.8);
	foam += smoothstep(0.62, 0.80, n1.x * 0.6 + n3.x * 0.9) * 0.35 * fade;
	ALBEDO = srgb(mix(col, vec3(0.86, 0.90, 0.90), clamp(foam, 0.0, 1.0) * 0.85));
	ROUGHNESS = mix(0.07 + 0.16 * (1.0 - fade), 0.8, clamp(foam, 0.0, 1.0));
	SPECULAR = 0.5;
	OPEN_SKY(1.0)
}
