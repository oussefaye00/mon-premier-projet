// Véhicules : roues qui tournent selon la distance, braquage, feux, peinture par véhicule.
uniform sampler2D veh_a : source_color, filter_linear_mipmap, repeat_disable;    // couleur, a = peinture
uniform sampler2D veh_b : filter_linear_mipmap, repeat_disable;                  // R brillance, G phares, B feux
uniform float column_tilt = 0.42;                                                // inclinaison de la colonne de direction
uniform vec4 susp = vec4(0.0);                                                  // débattement des roues : avant gauche, avant droite, arrière gauche, arrière droite
varying flat vec4 v_l;
varying flat vec3 v_paint;
varying float v_ao;
varying flat float v_in;        // 1 : habitacle, éclairé doucement pour rester lisible
varying float v_side;
varying vec3 v_w;

void car_vertex(vec4 k0, vec4 inst, vec4 tint, vec2 uv2, inout vec2 uv, inout vec3 v, inout vec3 n) {
	int p = int(k0.x * 255.0 + 0.5);
	float ry = k0.z * 2.0;
	if (p == 1 || p == 2) {
		float c = cos(inst.x); float s = sin(inst.x);
		vec2 q = v.yz - vec2(ry, uv2.x);
		v.yz = vec2(q.x * c - q.y * s, q.x * s + q.y * c) + vec2(ry, uv2.x);
		n.yz = vec2(n.y * c - n.z * s, n.y * s + n.z * c);
	}
	if (p == 1 || p == 6) {
		float c = cos(inst.y); float s = sin(inst.y);
		vec2 q = v.xz - uv2.yx;
		v.xz = vec2(q.x * c + q.y * s, -q.x * s + q.y * c) + uv2.yx;
		n.xz = vec2(n.x * c + n.z * s, -n.x * s + n.z * c);
	}
	if (p == 1 || p == 2) { v.y += p == 1 ? (uv2.y > 0.0 ? susp.x : susp.y) : (uv2.y > 0.0 ? susp.z : susp.w); }
	if (p == 3) { uv.y += floor(tint.a * 5.99) * 50.0 / 2048.0; }
	if (p == 4) {                                    // volant : tourne autour de sa colonne
		vec3 o = vec3(uv2.y, ry, uv2.x);
		vec3 ax = normalize(vec3(0.0, sin(column_tilt), -cos(column_tilt)));
		float a = -inst.y * 7.0;
		vec3 q = v - o;
		v = o + q * cos(a) + cross(ax, q) * sin(a) + ax * dot(ax, q) * (1.0 - cos(a));
		n = n * cos(a) + cross(ax, n) * sin(a) + ax * dot(ax, n) * (1.0 - cos(a));
	}
}

vec4 car_lights(float bits) {      // frein, phares, clignotant gauche, clignotant droit
	int b = int(bits + 0.5);
	return vec4(float(b & 1), float((b >> 1) & 1), float((b >> 2) & 1), float((b >> 3) & 1));
}

void car_look(vec2 uv, out vec3 col, out float ro, out float sp, out vec3 em) {
	vec4 a = texture(veh_a, uv);
	a.rgb = tx(a.rgb);
	vec4 b = texture(veh_b, uv);
	col = a.rgb * mix(vec3(1.0), v_paint, a.a) * mix(0.35, 1.0, v_ao);
	ro = clamp(0.95 - 1.3 * b.r, 0.05, 1.0);
	sp = mix(0.25, 0.70, b.r);
	float bl = v_side > 0.0 ? v_l.z : v_l.w;
	em = vec3(1.0, 0.93, 0.80) * b.g * (v_l.y * 3.2 + 0.03) + vec3(1.0, 0.05, 0.03) * b.b * (v_l.x * 2.6 + v_l.y * 0.55) + vec3(1.0, 0.42, 0.04) * max(b.g, b.b) * bl * 2.4;
}
