shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;

void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float r = length(max(p - vec2(0.22), vec2(0.0)));
	ALBEDO = vec3(0.006, 0.009, 0.017);
	ALPHA = (1.0 - smoothstep(0.06, 0.78, r)) * 0.49;
}
