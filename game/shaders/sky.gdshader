shader_type sky;
// Ciel du jour et de la nuit, avec voile de poussière (harmattan) et nuages.
#include "res://shaders/color.gdshaderinc"
uniform vec3 sun_dir = vec3(0.3, 0.8, 0.2);
uniform vec3 moon_dir = vec3(-0.3, 0.6, -0.4);
uniform float night = 0.0;
uniform float dusk = 0.0;
uniform float haze = 0.35;
uniform float cloud = 0.35;
uniform float storm = 0.0;
uniform float drift = 0.0;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	float mu = dot(d, sun_dir);
	float day = 1.0 - night;
	vec3 zen = mix(vec3(0.070, 0.205, 0.52), vec3(0.16, 0.25, 0.42), haze);
	vec3 hor = mix(vec3(0.46, 0.63, 0.80), vec3(0.76, 0.70, 0.60), haze);
	vec3 c = mix(hor, zen, pow(y, mix(0.42, 0.60, haze)));
	c *= mix(1.0, 0.16, dusk);
	// lueur du couchant et du levant
	float g = pow(max(mu * 0.5 + 0.5, 0.0), 3.0);
	vec3 warm = mix(vec3(1.0, 0.42, 0.13), vec3(0.95, 0.26, 0.20), smoothstep(0.05, 0.35, y));
	c += warm * dusk * g * exp(-y * 4.5) * 1.15;
	c += vec3(0.34, 0.20, 0.32) * dusk * exp(-y * 3.0) * 0.35;
	c *= day;
	c += vec3(0.010, 0.015, 0.030) * night * (1.0 + 1.3 * exp(-y * 5.0)) + vec3(0.050, 0.031, 0.018) * night * exp(-y * 8.0);
	// étoiles, lune
	if (!AT_CUBEMAP_PASS && night > 0.2 && d.y > 0.0) {
		vec3 p = d * 190.0;
		vec3 q = floor(p);
		float s = step(0.9965, hash(q)) * smoothstep(0.02, 0.3, y) * smoothstep(0.40, 0.08, length(p - q - 0.5));
		c += vec3(0.8, 0.86, 1.0) * s * hash(q + 7.0) * 0.7 * night * (1.0 - cloud * 0.7);
	}
	float mm = dot(d, moon_dir);
	c += vec3(0.95, 0.94, 0.86) * smoothstep(0.99955, 0.99968, mm) * night * 1.4 + vec3(0.10, 0.12, 0.16) * pow(max(mm, 0.0), 220.0) * night;
	// nuages
	if (d.y > 0.015) {
		vec2 uv = d.xz / (d.y + 0.16) * 0.19 + vec2(drift, drift * 0.4);
		float n = texture(noise, uv).b * 0.62 + texture(noise, uv * 2.7 + 0.31).b * 0.27 + texture(noise, uv * 6.1 - drift).b * 0.13;
		float th = mix(0.62, 0.30, cloud);
		float a = smoothstep(th, th + 0.20, n) * smoothstep(0.015, 0.16, d.y);
		float lit = clamp(0.55 + (n - th) * -1.1 + 0.35 * pow(max(mu, 0.0), 6.0), 0.0, 1.2);
		vec3 cc = mix(vec3(0.52, 0.55, 0.62), vec3(1.0, 0.985, 0.95), lit) * day * mix(1.0, 0.24, dusk) + warm * dusk * (0.25 + g) * 0.55 * day;
		cc = mix(cc, vec3(0.20, 0.215, 0.24) * day, storm * 0.85) + vec3(0.026, 0.025, 0.030) * night;
		c = mix(c, cc, a * 0.92);
	}
	c = mix(c, vec3(0.30, 0.31, 0.33) * day * mix(1.0, 0.3, dusk) + vec3(0.034, 0.030, 0.031) * night, storm * 0.75);      // la nuit, la ville éclaire les nuages par-dessous
	// disque solaire
	if (!AT_CUBEMAP_PASS) {
		c += vec3(1.0, 0.86, 0.62) * smoothstep(0.99985, 0.99994, mu) * 14.0 * day * (1.0 - storm);
	}
	c += mix(vec3(1.0, 0.80, 0.52), vec3(1.0, 0.45, 0.16), dusk) * (pow(max(mu, 0.0), 420.0) * 0.9 + pow(max(mu, 0.0), 28.0) * 0.12) * day * (1.0 - storm);
	// sol poussiéreux vu d'en bas : évite d'éclairer les sous-faces comme le ciel
	if (AT_CUBEMAP_PASS) {
		vec3 gr = mix(vec3(0.20, 0.165, 0.12) * mix(1.0, 0.25, dusk) * day * (1.0 - storm * 0.6), vec3(0.035, 0.022, 0.012), night);
		c = mix(c, gr, smoothstep(0.02, -0.14, d.y));
	}
	COLOR = srgb(c);
}
