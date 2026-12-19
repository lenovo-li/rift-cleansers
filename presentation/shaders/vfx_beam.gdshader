shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// 光柱（vfx_kit 的 Beam，开口圆筒，UV.y 从底到顶）：向上滚动的噪声能量流，中心比边缘亮，两端淡出。
// 惩击、圣域、陨石拖尾、火球拖尾都用这个。

instance uniform vec4 tint : source_color = vec4(1.0, 0.9, 0.55, 1.0);
instance uniform float fade = 1.0;
uniform float scroll_speed = 2.5;
uniform sampler2D noise_tex : filter_linear, repeat_enable;

void fragment() {
	float y = UV.y;
	float t = TIME * scroll_speed;
	float n = texture(noise_tex, vec2(UV.x * 2.0, y * 0.6 - t * 0.27)).r;
	float filaments = texture(noise_tex, vec2(UV.x * 4.0 + n * 0.18, y * 0.45 - t * 0.4)).r;
	float core = pow(abs(dot(NORMAL, VIEW)), 2.0);
	float ends = smoothstep(0.0, 0.06, y) * (1.0 - smoothstep(0.22, 1.0, y + 0.35 * (n - 0.5)));
	float flame = smoothstep(0.35, 0.81, filaments + 0.24 * n);
	ALBEDO = mix(tint.rgb * 2.4, vec3(2.5, 2.1, 1.8), core * flame * (1.0 - y));
	ALPHA = clamp((core * 0.34 + flame * 0.79) * ends * fade * tint.a, 0.0, 1.0);
}
