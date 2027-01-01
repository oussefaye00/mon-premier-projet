shader_type sky;
// Ciel : diffusion de l'air, voile de poussière (harmattan), cumulus éclairés par le soleil, cirrus, étoiles et lune.
#include "res://shaders/color.gdshaderinc"
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.2);
uniform vec3 moon_dir = vec3(-0.3, 0.6, -0.4);
uniform float night = 0.0;
uniform float dusk = 0.0;
uniform float haze = 0.35;
uniform float cloud = 0.35;
uniform float storm = 0.0;
uniform float drift = 0.0;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }

// épaisseur de nuage en un point du plafond ; cover : part de ciel couverte
float puff(vec2 p, float cover, float fine, float crumb) {
	float big = texture(clouds, p).r;
	float d = big * 0.80 + texture(clouds, p * 0.31 + 0.17).r * 0.20;
	d -= crumb * 0.17 * fine;
	return max(0.0, d - (1.0 - cover));
}

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	float mu = dot(d, sun_dir);
	float day = 1.0 - night;
	float hz = haze;
	// air : bleu profond au zénith, blanchi par l'épaisseur d'air vers l'horizon
	float mass = 1.0 / (y + 0.085 + 0.10 * hz);
	vec3 zen = mix(vec3(0.050, 0.165, 0.47), vec3(0.13, 0.22, 0.40), hz * hz);
	vec3 hor = mix(vec3(0.50, 0.66, 0.82), vec3(0.74, 0.68, 0.58), hz);
	vec3 c = mix(zen, hor, 1.0 - exp(-mass * 0.135 - (mass * mass) * 0.0052));
	c *= 0.88 + 0.30 * pow(max(mu * 0.5 + 0.5, 0.0), 4.0);                    // plus clair du côté du soleil
	c *= mix(1.0, 0.16, dusk);
	float g = pow(max(mu * 0.5 + 0.5, 0.0), 3.0);
	vec3 warm = mix(vec3(1.0, 0.42, 0.13), vec3(0.95, 0.26, 0.20), smoothstep(0.05, 0.35, y));
	c += warm * dusk * g * exp(-y * 4.5) * 1.15;
	c += vec3(0.34, 0.20, 0.32) * dusk * exp(-y * 3.0) * 0.35;
	c *= day;
	c += vec3(0.010, 0.015, 0.030) * night * (1.0 + 1.3 * exp(-y * 5.0)) + vec3(0.050, 0.031, 0.018) * night * exp(-y * 8.0);
	if (!AT_CUBEMAP_PASS && night > 0.2 && d.y > 0.0) {
		vec3 p = d * 190.0;
		vec3 q = floor(p);
		float s = step(0.9965, hash(q)) * smoothstep(0.02, 0.3, y) * smoothstep(0.40, 0.08, length(p - q - 0.5));
		c += vec3(0.8, 0.86, 1.0) * s * hash(q + 7.0) * 0.7 * night * (1.0 - cloud * 0.7);
	}
	float mm = dot(d, moon_dir);
	c += vec3(0.95, 0.94, 0.86) * smoothstep(0.99955, 0.99968, mm) * night * 1.4 + vec3(0.10, 0.12, 0.16) * pow(max(mm, 0.0), 220.0) * night;
	// disque et halo du soleil, avant les nuages : ils le cachent vraiment
	vec3 glare = mix(vec3(1.0, 0.82, 0.56), vec3(1.0, 0.45, 0.16), dusk) * (pow(max(mu, 0.0), 900.0) * 1.1 + pow(max(mu, 0.0), 60.0) * 0.16 + pow(max(mu, 0.0), 8.0) * 0.05) * day * (1.0 - storm);
	c += glare;
	if (!AT_CUBEMAP_PASS) { c += vec3(1.0, 0.88, 0.66) * smoothstep(0.99985, 0.99994, mu) * 14.0 * day * (1.0 - storm); }
	if (d.y > 0.012) {
		vec3 sunc = mix(vec3(1.0, 0.975, 0.93), vec3(1.0, 0.50, 0.22), dusk) * day * mix(1.0, 0.55, dusk);
		vec3 amb = mix(vec3(0.50, 0.57, 0.68), vec3(0.34, 0.24, 0.30), dusk) * day * mix(1.0, 0.55, dusk) + vec3(0.024, 0.023, 0.028) * night;
		// cirrus : très haut, très fins
		vec2 hi = d.xz / (d.y + 0.10) * 0.085 + vec2(drift * 0.35, drift * 0.1);
		float ci = texture(clouds, hi).b * 0.65 + texture(clouds, hi * 2.9 + 0.2).b * 0.35;
		ci = smoothstep(0.60 - cloud * 0.15, 1.05, ci) * 0.55 * smoothstep(0.02, 0.22, d.y) * (1.0 - storm);
		c = mix(c, sunc * 0.95 + glare, ci);
		// cumulus : quelques couches traversées, ombrées vers le soleil
		float cover = mix(0.10, 0.98, cloud);
		vec2 dir = d.xz / (d.y + 0.07);
		vec2 wind = vec2(drift * 1.3, drift * 0.5);
		vec2 sunv = sun_dir.xz / max(sun_dir.y + 0.25, 0.30) * 0.016;
		float t = 1.0;                                     // lumière qui passe encore
		vec3 acc = vec3(0.0);
		float fine = AT_CUBEMAP_PASS ? 0.0 : 1.0;
		int steps = AT_CUBEMAP_PASS ? 1 : 5;
		// le détail est lu une seule fois : sinon ses copies décalées dessinent un peigne au bord des nuages
		vec2 mid_ = dir * 0.1245 + wind;
		float crumb = (1.0 - texture(clouds, mid_ * 4.3 + 0.4).g) * 0.62 + (1.0 - texture(clouds, mid_ * 11.7 + 0.1).g) * 0.38;
		for (int i = 0; i < steps; i++) {
			float k = (float(i) + 0.5) / float(steps);
			vec2 p = dir * (0.118 + 0.0130 * k) + wind;
			float shape = 1.0 - pow(abs(k * 2.0 - 0.75), 2.0) * 0.55;          // ventre plat, sommet bombé
			float dn = puff(p, cover * shape, fine, crumb * (1.25 - 0.5 * k));
			if (dn > 0.0) {
				float sh = puff(p + sunv, cover * shape, 0.0, 0.0) + puff(p + sunv * 2.6, cover * shape, 0.0, 0.0) * 0.7;
				float lit = exp(-sh * 3.4) * 0.85 + 0.15;
				float a = 1.0 - exp(-dn * 26.0 / float(steps));
				float rim = pow(max(mu, 0.0), 10.0) * (1.0 - a) * 1.2;
				vec3 cc = sunc * lit * (0.94 + rim) + amb * (0.24 + 0.42 * k);
				acc += t * a * cc;
				t *= 1.0 - a;
			}
		}
		float fade = smoothstep(0.012, 0.13, d.y);
		acc = mix(acc, (1.0 - t) * (vec3(0.17, 0.185, 0.21) * day * (0.6 + 0.5 * texture(clouds, dir * 0.1 + wind).r) * mix(1.0, 0.3, dusk) + vec3(0.034, 0.030, 0.031) * night), storm * 0.85);
		vec3 air = mix(hor, c, 0.5) * mix(1.0, 0.45, dusk) * day;
		float veil = exp(-y * 9.0) * 0.75;                                    // les nuages lointains se perdent dans la brume
		c = mix(c, c * t + mix(acc, air * (1.0 - t), veil), fade);
	}
	c = mix(c, vec3(0.30, 0.31, 0.33) * day * mix(1.0, 0.3, dusk) + vec3(0.034, 0.030, 0.031) * night, storm * 0.55);
	if (AT_CUBEMAP_PASS) {                                                      // sol poussiéreux vu d'en bas : évite d'éclairer les sous-faces comme le ciel
		vec3 gr = mix(vec3(0.20, 0.165, 0.12) * mix(1.0, 0.25, dusk) * day * (1.0 - storm * 0.6), vec3(0.035, 0.022, 0.012), night);
		c = mix(c, gr, smoothstep(0.02, -0.14, d.y));
	}
	COLOR = srgb(c);
}
