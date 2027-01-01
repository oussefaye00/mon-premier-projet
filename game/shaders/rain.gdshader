shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_mix;
// Pluie sans calcul côté processeur : des traits rangés dans un cube qui suit la caméra.
#include "res://shaders/color.gdshaderinc"
global uniform float g_night;
uniform float amount = 0.0;
uniform vec3 eye;
varying float v_a;

void vertex() {
	vec3 seed = CUSTOM0.xyz;                  // place dans le cube, de 0 à 1
	vec3 box = vec3(13.0, 10.0, 13.0);
	float sp = 9.0 + 3.0 * CUSTOM0.w;
	vec3 p = seed * box;
	p.y -= TIME * sp;
	p.x += TIME * 0.9;
	p = mod(p - eye, box) - box * 0.5 + eye;
	vec3 d = p - eye;
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), vec3(d.x, 0.0, d.z) + vec3(0.001)));
	VERTEX = p + side * VERTEX.x * 0.009 + vec3(-0.06, 1.0, 0.0) * VERTEX.y * 0.42;
	v_a = step(CUSTOM0.w, amount) * smoothstep(0.4, 1.6, length(d)) * (1.0 - smoothstep(4.6, 6.5, length(d.xz)));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	ALBEDO = srgb(vec3(0.78, 0.84, 0.92));
	ALPHA = mix(0.46, 0.26, g_night) * v_a * (1.0 - abs(UV.y * 2.0 - 1.0));
}
