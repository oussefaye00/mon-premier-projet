shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;
// Murs et toits de la région. Un seul rectangle par mur : étages, travées, rideaux de boutique et acrotère sont calculés ici.
// UV : mètres le long du mur, hauteur ; UV2 : longueur (-1 pour un toit), hauteur totale ; CUSTOM0 : fenêtre, rez-de-chaussée, accent, étages (+128 : sur rue).
#include "res://shaders/city.gdshaderinc"
uniform sampler2DArray tex_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray tex_b : filter_linear_mipmap, repeat_enable;
uniform vec3 accents[12] : source_color;
varying flat ivec4 v_k;
varying flat vec4 v_c;
varying vec3 v_w;
varying vec3 v_n;

void vertex() {
	v_k = ivec4(CUSTOM0 * 255.0 + 0.5);
	v_w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_n = NORMAL;
	v_c = vec4(lin(COLOR.rgb), COLOR.a);
}

void fragment() {
	vec3 n = normalize(v_n);
	float h = UV.y;
	float seed = v_c.a * 255.0;
	float layer;
	vec2 uv;
	vec2 dx;
	vec2 dy;
	float r = 0.5;
	bool roof = UV2.x < 0.0;
	bool inner = false;
	bool shop = false;
	vec3 tint = v_c.rgb;
	float gap = 1.0;
	if (roof) {
		layer = float(v_k.x);
		uv = UV / 3.2;
		dx = dFdx(uv);
		dy = dFdy(uv);
		tint = mix(vec3(0.46, 0.42, 0.365), v_c.rgb * 1.15, 0.5) * (0.72 + 0.5 * hash1(vec2(seed, 9.0)));
	} else {
		float H = UV2.y;
		float n_ = float(v_k.w & 127);
		bool front = v_k.w > 127;
		bool solid = n_ < 0.5;                                     // cage d'escalier, clôture, fers
		float gh = n_ > 1.5 ? 3.6 : max(H - 0.5, 2.6);
		float bays = max(1.0, floor(UV2.x / 3.15 + 0.5));
		float x = UV.x / UV2.x * bays;
		float bay = floor(x);
		float side = floor(v_n.x * 3.0) * 7.0 + floor(v_n.z * 3.0) * 13.0 + floor(UV2.x * 3.0);
		float fh = n_ > 1.5 ? (H - 0.5 - gh) / (n_ - 1.0) : 3.1;
		dx = dFdx(vec2(x, h / 3.3));
		dy = dFdy(vec2(x, h / 3.3));
		float lev = 0.0;
		inner = !FRONT_FACING;
		if (solid) {
			layer = float(v_k.x);
			uv = vec2(x, 1.0 - h / max(H, 0.1));
		} else if (h > H - 0.5 || inner) {
			layer = tint.r < 0.32 ? 25.0 : 54.0;
			uv = vec2(x, 1.0 - clamp((h - H + 0.5) / 0.5, 0.0, 1.0));
			if (layer > 50.0) { layer = 0.0; }
		} else {
			if (h < gh) {
				uv = vec2(x, 1.0 - clamp(h / gh, 0.0, 1.0));
				layer = float(v_k.y);
				r = hash1(vec2(bay + side, seed));
				if (front) {
					if (layer < 28.5 + 9.0 && layer > 27.5) { layer = r < 0.62 ? layer : (r < 0.80 ? 37.0 : 29.0); }
					else if (r > 0.45 && bays > 1.5) { layer = r > 0.72 ? 7.0 : 0.0; if (layer == 7.0) { uv.y = clamp(1.0 - h / 3.1, 0.0, 1.0); } }
				} else { layer = r < 0.16 ? 9.0 : 0.0; uv.y = clamp(1.0 - h / 3.1, 0.0, 1.0); }
				shop = layer >= 28.0 && layer <= 36.0;
			} else {
				float y = (h - gh) / fh;
				lev = floor(y) + 1.0;
				uv = vec2(x, 1.0 - fract(y));
				r = hash1(vec2(bay + side, seed + floor(lev) * 0.0));
				layer = float(v_k.x);
				if (front) { if (r > 0.86) { layer = 0.0; } }
				else {
					float blind = hash1(vec2(side, seed + 3.0));
					layer = blind < 0.55 ? (blind < 0.2 ? 1.0 : 0.0) : (r < 0.34 ? 8.0 : (r < 0.5 ? 9.0 : 0.0));
				}
			}
			if (tint.r < 0.32 && layer < 1.5) { layer = 25.0; }              // parpaings apparents
			r = hash1(vec2(bay + side, seed + lev * 5.0));
		}
		gap = smoothstep(0.0, 0.35, H - h) * 0.25 + 0.75;
	}
	vec4 a = textureGrad(tex_a, vec3(uv, layer), dx, dy);
	a.rgb = tx(a.rgb);
	vec4 b = textureGrad(tex_b, vec3(uv, layer), dx, dy);
	float wall = smoothstep(0.70, 0.92, a.a);
	float ac = smoothstep(0.15, 0.40, a.a) * (1.0 - wall);
	vec3 col = a.rgb * mix(mix(vec3(1.0), tx(accents[v_k.z % 12]), ac), tint, wall);
	if (roof) { col = mix(col, a.rgb * tint * 1.1, 0.7); }
	float up = roof ? 1.0 : 0.0;
	float dirt = (1.0 - smoothstep(0.0, 1.3, h + (a.r - 0.5) * 1.6)) * (1.0 - up) * 0.60;
	if (!roof && h < 0.02) { col = vec3(0.30, 0.25, 0.19) * (0.8 + 0.4 * hash1(floor(v_w.xz * 9.0))); }      // soubassement dans la pente
	col = mix(col, col * vec3(0.62, 0.50, 0.38) + vec3(0.040, 0.027, 0.014), dirt);
	float streak = smoothstep(0.55, 0.9, hash1(vec2(floor(UV.x * 2.3), seed))) * smoothstep(2.2, 0.0, UV2.y - h) * (1.0 - up);      // coulures sous l'acrotère
	col *= (1.0 - 0.16 * streak) * gap;
	if (!roof) {
		vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), n));
		vec2 nm = (b.xy * 2.0 - 1.0) * mix(1.0, 0.45, wall);
		if (inner) { n = -n; }
		n = normalize(t * nm.x + vec3(0.0, 1.0, 0.0) * nm.y + n * sqrt(max(0.05, 1.0 - dot(nm, nm))));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	vec4 z = zone(v_w.xz + v_n.xz * 1.8);
	ALBEDO = srgb(col * mix(1.0, 0.72, g_wet * up));
	ROUGHNESS = mix(b.z, b.z * 0.45, g_wet * up);
	SPECULAR = 0.4;
	float ao = mix(mix(0.72, 1.0, smoothstep(0.0, 4.0, h)), 1.0, up);
	AO = ao;
	OPEN_SKY(AO)
	AO_LIGHT_AFFECT = 0.25;
	float lh = (h - 5.0) / 6.5;
	vec3 e = col * LAMP * z.g * exp(-lh * lh) * 1.9 * (1.0 - up);
	float on = shop ? step(0.25, hash1(vec2(seed, 3.0))) : step(0.58, r);
	vec3 wc = shop ? mix(vec3(1.0, 0.86, 0.66), vec3(0.80, 0.92, 1.0), step(0.6, fract(seed * 0.37))) : mix(vec3(1.0, 0.70, 0.38), vec3(0.92, 0.95, 1.0), step(0.7, fract(r * 17.0)));
	e += (a.rgb * 1.6 + 0.12) * wc * b.a * on * (1.0 - up) * (shop ? 1.35 : 0.30 + 0.55 * fract(r * 53.0));
	vec3 shine = e * g_night;
	SHINE(shine)
}
