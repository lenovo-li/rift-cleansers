shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_disabled;

instance uniform vec4 tint : source_color;
instance uniform float progress = 0.0;
instance uniform bool blast = false;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float aa = max(fwidth(r), 0.005);
	float edge = smoothstep(0.94 - aa, 0.94, r);
	float angle = atan(p.y, p.x + 0.00001);
	float marks = step(0.52, cos(angle * 16.0)) * smoothstep(0.79, 0.83, r);
	float wave = sin(r * 23.0 - TIME * 4.0 + sin(6.0 * angle) * 0.3);
	float fill = blast ? 1.0 - smoothstep(progress - aa, progress + aa, r) : 0.61 + wave * 0.23;
	float lead = blast ? 1.0 - smoothstep(0.0, 0.038, abs(progress - r)) : 0.0;
	float hot = max(edge, max(marks * 0.65, lead));
	vec3 base = mix(tint.rgb, vec3(1.0, 0.022, 0.004), blast ? 0.62 : 0.05);
	ALBEDO = mix(base, base * 1.65 + vec3(0.32, 0.17, 0.065), hot);
	ALPHA = min(0.96, 0.11 + tint.a * fill + hot * 0.84) * (1.0 - smoothstep(1.0 - aa, 1.0, r));
}
