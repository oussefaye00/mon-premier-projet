// Foule : les poses viennent d'une texture (66 colonnes par silhouette, une ligne par image).
uniform sampler2D bones : filter_nearest, repeat_disable;
uniform sampler2D palette : source_color, filter_nearest, repeat_disable;

void skin_vertex(vec4 c0, vec4 c1, vec4 inst, inout vec3 v, inout vec3 n, bool full) {
	ivec4 k = ivec4(c0 * 255.0 + 0.5);
	int base = int(c1.w * 255.0 + 0.5) * 66;
	int ra = int(inst.x + 0.5);
	int rb = int(inst.y + 0.5);
	vec4 r0; vec4 r1; vec4 r2;
	int c = base + k.x * 3;
	if (full) {
		vec3 w = vec3(c1.xy, max(0.0, 1.0 - c1.x - c1.y));
		float m = inst.z;
		r0 = w.x * mix(texelFetch(bones, ivec2(c, ra), 0), texelFetch(bones, ivec2(c, rb), 0), m);
		r1 = w.x * mix(texelFetch(bones, ivec2(c + 1, ra), 0), texelFetch(bones, ivec2(c + 1, rb), 0), m);
		r2 = w.x * mix(texelFetch(bones, ivec2(c + 2, ra), 0), texelFetch(bones, ivec2(c + 2, rb), 0), m);
		if (w.y > 0.004) {
			c = base + k.y * 3;
			r0 += w.y * mix(texelFetch(bones, ivec2(c, ra), 0), texelFetch(bones, ivec2(c, rb), 0), m);
			r1 += w.y * mix(texelFetch(bones, ivec2(c + 1, ra), 0), texelFetch(bones, ivec2(c + 1, rb), 0), m);
			r2 += w.y * mix(texelFetch(bones, ivec2(c + 2, ra), 0), texelFetch(bones, ivec2(c + 2, rb), 0), m);
		}
		if (w.z > 0.004) {
			c = base + k.z * 3;
			r0 += w.z * mix(texelFetch(bones, ivec2(c, ra), 0), texelFetch(bones, ivec2(c, rb), 0), m);
			r1 += w.z * mix(texelFetch(bones, ivec2(c + 1, ra), 0), texelFetch(bones, ivec2(c + 1, rb), 0), m);
			r2 += w.z * mix(texelFetch(bones, ivec2(c + 2, ra), 0), texelFetch(bones, ivec2(c + 2, rb), 0), m);
		}
	} else {
		r0 = texelFetch(bones, ivec2(c, ra), 0);
		r1 = texelFetch(bones, ivec2(c + 1, ra), 0);
		r2 = texelFetch(bones, ivec2(c + 2, ra), 0);
	}
	vec4 p = vec4(v, 1.0);
	v = vec3(dot(r0, p), dot(r1, p), dot(r2, p));
	n = normalize(vec3(dot(r0.xyz, n), dot(r1.xyz, n), dot(r2.xyz, n)));
}

// inst.w : 1 téléphone en main, puis 2 x graine ; tint : couleur 1, couleur 2, peau + 8 x pantalon, tissu + 16 broderie + 32 x coiffe
void dress(vec4 c0, vec4 c1, vec4 inst, vec4 tint, inout vec3 v) {
	int m = int(c0.w * 255.0 + 0.5);
	int f = int(inst.w + 0.5);
	int sk = int(tint.z + 0.5);
	int pt = int(tint.w + 0.5);
	v_ao = c1.z * 255.0 / 190.0;
	v_m = vec4(float(m), 0.0, 0.0, float((f >> 1) & 3) * 0.4);
	vec3 k1 = texelFetch(palette, ivec2(int(tint.x + 0.5), 0), 0).rgb;
	vec3 k2 = texelFetch(palette, ivec2(int(tint.y + 0.5), 1), 0).rgb;
	vec3 hr = texelFetch(palette, ivec2(24 + ((f >> 3) & 7), 2), 0).rgb;
	if (m == 0) { v_a = texelFetch(palette, ivec2(sk & 7, 2), 0).rgb; v_b = hr; }
	else if (m == 1) { v_a = k1; v_b = k2; v_m.yz = vec2(float(pt & 15), float((pt >> 4) & 1)); }
	else if (m == 2) { v_a = texelFetch(palette, ivec2(16 + (sk >> 3), 2), 0).rgb; v_b = v_a * 0.6; v_m.y = (sk >> 3) < 4 ? 1.0 : 0.0; }
	else if (m == 3) { v_a = texelFetch(palette, ivec2(8 + ((f >> 5) & 7), 2), 0).rgb; v_b = v_a; }
	else if (m == 4) { v_a = hr; v_b = hr; }
	else if (m == 5) { int h = pt >> 5; v_a = h == 0 ? k1 : k2; v_b = h == 0 ? k2 : k1; v_m.y = h == 0 ? float(pt & 15) : 5.0; }
	else if (m == 7) { v_a = vec3(0.72, 0.30, 0.03); v_b = v_a; }
	else if (m == 8) { v_a = vec3(0.70, 0.69, 0.66); v_b = v_a; }
	else if (m == 10) { v_a = vec3(0.30, 0.48, 0.62); v_b = v_a; }
	else { v_a = vec3(0.012); v_b = v_a; if ((f & 1) == 0) { v = vec3(0.0); } }
}
