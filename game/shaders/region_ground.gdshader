shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;
// Sol de la région : la vraie couleur vue par satellite, avec le grain du sable, de la terre et de l'herbe quand on s'approche.
#include "res://shaders/city.gdshaderinc"
uniform sampler2DArray sol : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 rect;
uniform sampler2D toits : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray tex_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D tile_mask : filter_nearest, repeat_disable;
varying vec3 v_w;
varying vec3 v_n;

void vertex() {
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
}

void fragment() {
	vec2 t = (v_w.xz - vec2(-768.0)) / 128.0;
	if (t.x >= 0.0 && t.y >= 0.0 && t.x < 11.0 && t.y < 11.0) {          // le Plateau détaillé a son propre sol
		if (texelFetch(tile_mask, ivec2(int(t.x) + 1, 11 - int(t.y)), 0).r > 0.5) { discard; }
	}
	float dist = length(VERTEX);
	vec2 su = clamp((v_w.xz - rect.xy) / rect.zw, 0.0001, 0.9999) * 2.0;
	vec4 s = textureGrad(sol, vec3(clamp(fract(su), 0.0002, 0.9998), floor(su.x) + 2.0 * floor(su.y)), dFdx(su), dFdy(su));
	vec3 sat = tx(s.rgb);
	float water = 1.0 - smoothstep(0.15, 0.40, s.a);
	float town = clamp(s.a * 2.0 - 1.0, 0.0, 1.0);
	float green = smoothstep(0.004, 0.055, sat.g - sat.r * 0.86);
	float l = dot(sat, vec3(0.3, 0.55, 0.15));
	sat = mix(vec3(l) * vec3(1.06, 1.0, 0.88), sat, mix(1.0, 0.72, town)) * 0.76;                                   // l'image vue de l'espace est voilée par l'air
	vec3 nz = texture(noise, v_w.xz * 0.013).rgb;
	float near = 1.0 - smoothstep(60.0, 420.0, dist);
	vec3 col = sat;
	vec3 n = normalize(v_n);
	float ro = 0.95;
	if (near > 0.002) {
		vec3 sand = tx(texture(tex_a, vec3(v_w.xz * 0.25, 9.0)).rgb);
		vec3 dirt = tx(texture(tex_a, vec3(v_w.zx * 0.21, 6.0)).rgb);
		vec3 grass = tx(texture(tex_a, vec3(v_w.xz * 0.25, 5.0)).rgb);
		vec3 wide = tx(texture(tex_a, vec3(v_w.zx * 0.031 + 0.3, 6.0)).rgb);
		vec3 bare = mix(sand, dirt, smoothstep(0.35, 0.65, nz.b + (wide.r - 0.3) * 0.8));
		float g = smoothstep(0.35, 0.75, green * 0.9 + (nz.g - 0.5) * 0.9 + (1.0 - town) * 0.08 - town * 0.22);
		vec3 mat = mix(bare / vec3(0.607, 0.440, 0.240), grass / vec3(0.167, 0.200, 0.046), g);          // grain seul, autour de 1
		vec3 mean = mix(vec3(0.350, 0.290, 0.212), vec3(0.120, 0.138, 0.052), g);
		vec3 tint = clamp(mix(sat * 1.15, mean, 0.55) / mean, vec3(0.45), vec3(1.7));
		float det = 1.0 - smoothstep(12.0, 120.0, dist);
		col = mix(sat, mean * mix(vec3(1.0), mat, 0.30 + 0.70 * det) * tint * (0.82 + 0.36 * nz.r), near);
		vec3 fine = tx(texture(tex_a, vec3(v_w.zx * 1.07, 6.0)).rgb) / vec3(0.607, 0.440, 0.240);      // gravillons, à portée de pas
		col *= mix(1.0, 0.45 + 0.55 * dot(fine, vec3(0.333)), (1.0 - smoothstep(4.0, 26.0, dist)) * (1.0 - g));
		vec2 nm = (texture(tex_b, vec3(v_w.xz * 0.25, g > 0.5 ? 5.0 : 9.0)).xy * 2.0 - 1.0) * det;
		n = normalize(n + vec3(nm.x, 0.0, -nm.y) * 0.8);
	}
	// vue d'avion : trame réelle de toits et de ruelles là où la ville est dense
	float roofs = texture(toits, v_w.xz / 1024.0).r;
	col *= mix(1.0, 0.45 + roofs * 1.45, smoothstep(0.25, 0.8, town) * (1.0 - near) * (1.0 - smoothstep(2500.0, 9000.0, dist)) * 0.85);
	if (water > 0.01) {
		vec2 w = texture(noise, v_w.xz * 0.03 + vec2(TIME * 0.008, TIME * 0.005)).xy + texture(noise, v_w.zx * 0.11 - TIME * 0.012).xy - 1.0;
		n = normalize(mix(n, vec3(w.x * 0.10, 1.0, w.y * 0.10), water));
		col = mix(col, sat * 0.62, water);
		ro = mix(ro, 0.07, water);
	}
	vec4 z = zone(v_w.xz);
	col *= mix(1.0, 0.60, g_wet * (1.0 - water));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = srgb(col);
	ROUGHNESS = mix(ro, ro * 0.7, g_wet);
	SPECULAR = mix(0.25, 0.5, water);
	AO = 1.0;
	OPEN_SKY(1.0)
	vec3 shine = col * LAMP * z.g * g_night * 1.8;
	// de loin, la ville allumée
	float far = smoothstep(300.0, 1200.0, dist) * town;
	shine += LAMP * far * g_night * (0.05 + 0.55 * smoothstep(0.55, 0.8, texture(noise, v_w.xz * 0.019).r));
	SHINE(shine)
}
