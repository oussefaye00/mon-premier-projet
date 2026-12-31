shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Ombre douce posée sous les véhicules et les passants.
void vertex() {
	vec4 p = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	p.xyz *= 1.0 - 0.0035;
	POSITION = PROJECTION_MATRIX * p;
}
void fragment() {
	vec2 d = abs(UV * 2.0 - 1.0);
	float r = length(max(d - vec2(0.45), 0.0)) / 0.55;
	ALBEDO = vec3(0.0);
	ALPHA = (1.0 - smoothstep(0.0, 1.0, r)) * COLOR.a;
}
