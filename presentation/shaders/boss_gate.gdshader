shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
instance uniform vec4 tint : source_color;
instance uniform float age = 0.0;
instance uniform float rays = 8.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.0001);
	float spoke = abs(sin(a * rays * 0.5));
	float gem = abs(r - 0.75) + spoke * 0.19;
	float line = abs(gem - 0.135);
	float band = abs(abs(r - 0.75) - 0.072);
	float wheel = exp(-115.0 * band) * smoothstep(0.14, 0.18, gem);
	float teeth = smoothstep(0.94, 1.0, cos(a * 6.0 * rays)) * exp(-54.0 * abs(r - 0.94));
	float glow = exp(-11.0 * abs(r - 0.75));
	float core = max(wheel, exp(-97.0 * line)) + teeth + exp(-30.0 * gem);
	ALBEDO = tint.rgb * 2.2 + vec3(0.42, 0.23, 0.12) * core;
	ALPHA = clamp(core + glow * 0.35, 0.0, 1.0) * (1.0 - smoothstep(0.42, 1.0, age));
}
