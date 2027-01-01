shader_type spatial;
render_mode cull_disabled, shadows_disabled, ambient_light_disabled, diffuse_lambert, specular_disabled;
// Rétroviseurs. « live » : image réelle de la rue derrière la voiture ; sinon silhouette de la rue sous le ciel du moment.
#include "res://shaders/color.gdshaderinc"
global uniform float g_night;
uniform sampler2D back : source_color, filter_linear, repeat_disable;
uniform float live = 0.0;
uniform vec3 sky : source_color = vec3(0.62, 0.70, 0.78);      // couleur de l'horizon

float h1(float x) { return fract(sin(x * 91.7) * 4371.3); }

void fragment() {
	vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
	r.y += (UV2.y - 0.42) * 0.62;                       // glace bombée : on voit plus large que dans un miroir plat
	float a = atan(r.z, r.x) * 11.0 + UV2.x * 5.0;
	float roof = 0.06 + 0.24 * h1(floor(a)) + 0.05 * step(0.6, fract(a)) * h1(floor(a) + 3.0);
	float road = smoothstep(-0.02, -0.035, r.y);
	float house = smoothstep(roof + 0.012, roof, r.y) * (1.0 - road);
	vec3 s = tx(sky);
	float day = clamp(dot(s, vec3(0.8)), 0.02, 1.0);
	vec3 wall = mix(vec3(0.42, 0.31, 0.20), vec3(0.50, 0.46, 0.38), h1(floor(a) + 9.0)) * mix(0.6, 1.0, smoothstep(0.0, 0.12, r.y)) * day * 0.62;
	vec3 c = mix(mix(s * mix(1.0, 0.72, smoothstep(0.05, 0.4, r.y)), wall, house), vec3(0.21, 0.19, 0.17) * day * mix(1.0, 0.7, smoothstep(-0.1, -0.4, r.y)), road);
	c += vec3(0.10, 0.060, 0.030) * g_night * (house + road * 0.6);      // la nuit, les lampadaires
	vec2 rim = smoothstep(vec2(0.0), vec2(0.03), min(UV2, 1.0 - UV2));
	ALBEDO = vec3(0.0);
	EMISSION = srgb(mix(c, tx(texture(back, UV).rgb) * 1.15, live) * mix(0.35, 1.0, rim.x * rim.y));
}
