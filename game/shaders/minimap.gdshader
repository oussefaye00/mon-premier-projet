shader_type canvas_item;
// Mini-carte ronde qui tourne avec la caméra, dans un cadre peint à la main (triangles alternés).
uniform sampler2D map : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 center = vec2(0.5);
uniform float rot = 0.0;
uniform vec2 span = vec2(0.07);
uniform sampler2D near_map : source_color, filter_linear, repeat_disable;      // plan des rues alentour
uniform vec4 near_rect;
uniform float dim = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float c = cos(rot);
	float s = sin(rot);
	vec2 m = p / 0.90;
	vec2 d = vec2(m.x * c - m.y * s, m.x * s + m.y * c);
	vec2 q = d * span + center;
	vec3 col = texture(map, q).rgb;
	vec4 n = texture(near_map, d * near_rect.z + near_rect.xy);
	col = mix(col, n.rgb, n.a * near_rect.w);
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) { col = vec3(0.72, 0.70, 0.66); }
	col = mix(col, col * vec3(0.42, 0.50, 0.78), dim);
	float t = atan(p.y, p.x) / 6.2831853 * 30.0 + 30.0;
	float tri = abs(fract(t) - 0.5) * 2.0;
	float k = (r - 0.90) / 0.085;
	vec3 blue = vec3(0.113, 0.384, 0.70);
	vec3 a = mod(floor(t), 2.0) < 1.0 ? vec3(0.968, 0.725, 0.11) : vec3(0.847, 0.224, 0.169);
	vec3 ring = k < 1.0 - tri ? a : blue;
	float w = fwidth(r);
	col = mix(col, ring, smoothstep(0.90 - w, 0.90 + w, r));
	col = mix(col, vec3(1.0, 0.953, 0.855), smoothstep(0.018, 0.018 - w, abs(r - 0.90)));
	COLOR = vec4(col, 1.0 - smoothstep(0.99 - w, 0.99, r));
}
