// Couleurs. Sous Vulkan, le moteur calcule en lumière linéaire. Sous OpenGL et WebGL, il attend des couleurs codées (sRGB)
// et ne convertit pas les textures : ces deux fonctions donnent la même image partout.
vec3 lin(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
vec3 tx(vec3 c) { return lin(c); }           // couleur lue dans une texture ou un réglage « source_color »
vec3 srgb(vec3 c) { return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0)); }   // couleur rendue au moteur
#else
vec3 tx(vec3 c) { return c; }
vec3 srgb(vec3 c) { return c; }
#endif
