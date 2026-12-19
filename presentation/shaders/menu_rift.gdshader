shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent : source_color = vec4(0.4, 0.7, 0.9, 1.0);

void fragment() {
	vec2 p = UV - vec2(0.157, 0.48);
	p.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float angle = atan(p.y, p.x);
	float r = length(p);
	float wave = sin(angle * 5.0 + TIME * 0.65) * 0.006 + sin(11.0 * angle - TIME) * 0.003;
	float rim = 0.002 / (0.004 + abs(r - 0.222 - wave));
	float halo = exp(-5.0 * r) * 0.32 + rim * (0.6 + 0.4 * sin(3.0 * angle - TIME));
	float fog = 0.07 * (1.0 + sin(9.0 * UV.y + 3.0 * sin(UV.x * 6.0 + TIME * 0.18)));
	float edges = smoothstep(0.1, 0.4, abs(UV.x - 0.5));
	COLOR = vec4(vec3(0.006, 0.011, 0.022) + accent.rgb * (halo + fog * edges), 1.0);
}
