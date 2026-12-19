shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// 斩击弧 / 旋风带（vfx_kit 的 SlashArc、Swirl）：UV.x 沿弧（0 起刀 → 1 收刀），UV.y 从内缘到外缘。
// progress 0→1：刀光从起刀端扫到收刀端，拖尾逐渐消散；外缘是最亮的刀锋。
// progress < 0 表示循环模式（旋风带）：不扫描，只滚动噪声条纹。

instance uniform float progress = 0.0;
instance uniform vec4 tint : source_color = vec4(0.6, 0.85, 1.0, 1.0);
instance uniform float fade = 1.0;
uniform sampler2D noise_tex : filter_linear, repeat_enable;

void fragment() {
	float u = UV.x;
	float v = UV.y;
	float body;
	if (progress < 0.0) {
		body = smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.75, 1.0, u));
	} else {
		float head = mix(-0.1, 1.25, progress);
		// 刀头之后亮、之前没有；拖尾长度随时间缩短
		float tail = mix(0.9, 0.15, progress);
		body = smoothstep(head - tail, head, u) * (1.0 - smoothstep(head, head + 0.06, u));
	}
	float scroll = TIME * (progress < 0.0 ? 1.6 : 0.4);
	float streak = texture(noise_tex, vec2(u * 0.55 - scroll, v * 2.0 + sin(u * 7.0) * 0.06)).r;
	float distance_to_edge = (1.0 - v) / max(0.02, body);
	float edge = exp(-abs(distance_to_edge - 0.065) * 26.0);
	float silk = smoothstep(0.32, 0.79, streak) * exp(-distance_to_edge * 2.0);
	float fillet = exp(-abs(distance_to_edge - 0.37) * 38.0) * streak;
	ALBEDO = mix(tint.rgb * 2.4, vec3(2.5), edge * 0.74);
	ALPHA = clamp(sqrt(body) * (edge + 0.86 * silk + fillet + 0.15 * v) * fade * tint.a, 0.0, 1.0);
}
