// Matières des personnages : peau, yeux, cheveux, tissus à deux couleurs, chaussures.
uniform sampler2D face : filter_linear_mipmap, repeat_enable;          // R relief, G lèvres, B barbe, A sourcils
uniform sampler2DArray cloth : filter_linear_mipmap, repeat_enable;    // R motif, G filet clair, B lumière, A brillance
varying flat vec3 v_a;       // couleur principale
varying flat vec3 v_b;       // couleur du motif, des cheveux ou de la barbe
varying flat vec4 v_m;       // matière, tissu, broderie, barbe
varying float v_ao;
varying vec3 v_w;

// Lumière ajoutée aux personnages. Le jour, le sol renvoie un peu de clarté. La nuit, la peau prend la lueur des rues : sans elle, les visages s'effacent.
vec3 glow(vec3 col, float lamp, float face_on) {
	float is_skin = 1.0 - step(0.5, v_m.x);
	vec3 dark = vec3(0.30, 0.27, 0.29) * is_skin * mix(0.45, 1.1, face_on);
	return col * (LAMP * lamp * g_night * mix(1.15, 2.4, is_skin) + mix(vec3(0.075, 0.07, 0.062), dark, g_night));
}

void person(vec2 uv, vec2 uv2, out vec3 col, out float ro, out float sp) {
	int m = int(v_m.x + 0.5);
	ro = 0.85; sp = 0.30;
	if (m == 0) {
		vec4 t = texture(face, uv);
		col = v_a * t.r * 2.0;
		col = mix(col, col * vec3(1.20, 0.78, 0.78) + vec3(0.016, 0.004, 0.005), t.g * 0.75);
		col = mix(col, v_b, clamp(t.b * v_m.w, 0.0, 1.0));
		col = mix(col, vec3(0.012, 0.010, 0.009), t.a * 0.9);
		col = mix(col, v_a * 1.5 + vec3(0.055, 0.032, 0.024), clamp((v_ao - 1.0) * 4.0, 0.0, 1.0) * 0.7);
		float pore = texture(face, uv * 9.0).r - 0.5;
		col *= 1.0 + pore * 0.25;
		ro = 0.66 - 0.16 * t.g - 0.25 * pore; sp = 0.34;
	} else if (m == 6) {
		float r = length(uv);
		col = mix(vec3(0.045, 0.020, 0.010), vec3(0.44, 0.40, 0.36), smoothstep(0.44, 0.50, r));
		col = mix(vec3(0.004), col, smoothstep(0.17, 0.22, r));
		col = mix(col, vec3(0.9), smoothstep(0.10, 0.05, length(uv - vec2(0.14, 0.17))));
		ro = 0.10; sp = 0.6;
	} else if (m == 1 || m == 2 || m == 5) {
		vec4 t = texture(cloth, vec3(uv * 2.0, v_m.y));
		col = mix(v_a, v_b, t.r);
		col = mix(col, vec3(0.80, 0.76, 0.67), t.g) * t.b * 2.0;
		ro = 0.94 - t.a * 0.65;
		if (v_m.z > 0.5 && uv2.x > 0.02 && uv2.x < 0.98 && uv2.y > 0.01 && uv2.y < 0.98 && m == 1) {
			vec4 e = texture(cloth, vec3(uv2, 8.0));
			col = mix(col, v_b * e.b * 2.0, e.r);
			col = mix(col, vec3(0.80, 0.72, 0.50) * e.b * 2.0, e.g);
		}
	} else if (m == 4) {
		// cheveux crépus ras : petites boucles serrées, et un dégradé vers la peau au bord (v_ao vaut 0,75 au bord et 1 deux centimètres plus haut)
		vec2 p = uv * 430.0;
		vec2 c = floor(p); vec2 f = fract(p) - 0.5;
		float n = fract(sin(dot(c, vec2(12.99, 78.23))) * 43758.5);
		float curl = mix(0.62 + 0.9 * n * (1.0 - dot(f, f) * 2.4), 0.85, clamp(fwidth(p.y) * 0.9 - 0.3, 0.0, 1.0));
		float edge = smoothstep(0.77, 0.97, v_ao + (n - 0.5) * 0.10);
		col = mix(v_b * vec3(0.66, 0.70, 0.74), v_a * 1.35 * curl, 0.15 + 0.85 * edge);
		ro = 0.90; sp = 0.16;
	} else if (m == 11) {                                // nattes collées : rangs du front vers l'arrière, raies visibles
		float x = uv.x / 0.0125;
		float w = abs(fract(x) - 0.5) * 2.0;
		float tw = 0.5 + 0.5 * sin(uv.y * 760.0 + (fract(x) > 0.5 ? 2.6 : 0.0));
		vec3 near = mix(v_a * (0.55 + 1.5 * tw * (1.0 - w * w)), mix(v_a * 0.3, v_b * 0.62, step(uv.y, -0.6)), smoothstep(0.78, 0.96, w));
		col = mix(v_a * 1.05, near, clamp(1.6 - fwidth(x) * 2.4, 0.0, 1.0));
		ro = 0.62;
	} else {
		col = v_a;
		ro = m == 9 ? 0.12 : 0.5;
	}
	if (m != 4) { col *= min(v_ao, 1.0); }
}
