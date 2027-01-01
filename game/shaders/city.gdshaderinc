// Fonctions communes aux matières de la ville.
#include "res://shaders/color.gdshaderinc"
#include "res://shaders/sunlight.gdshaderinc"
global uniform float g_night;      // 0 plein jour, 1 nuit
global uniform float g_wet;        // 0 sec, 1 pluie
global uniform float g_wind;
uniform sampler2D zone_light : filter_linear, repeat_disable, hint_default_white;   // R ciel visible, G lampadaires, B sable, A creux humides
const vec4 ZONE_RECT = vec4(-832.0, -832.0, 1536.0, 1536.0);   // x, z du coin nord-ouest, étendue
const vec3 LAMP = vec3(1.0, 0.62, 0.30);

float hash1(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec4 zone(vec2 xz) { return texture(zone_light, (xz - ZONE_RECT.xy) / ZONE_RECT.zw); }
