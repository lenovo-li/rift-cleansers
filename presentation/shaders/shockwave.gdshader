shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// 冲击波：平面上一圈向外扩散的亮环，边缘带噪声扰动，随 progress 变细并淡出。

instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 wave_color : source_color = vec4(0.5, 0.8, 1.0, 1.0);
uniform float thickness = 0.12;
uniform sampler2D noise_tex : filter_linear, repeat_enable;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 dir = p / max(0.001, r);
	float surge = 1.0 - pow(1.0 - progress, 3.0);
	float noise = texture(noise_tex, dir * 0.7 + progress * 0.19).r;
	float dust = texture(noise_tex, dir * 1.47 + r * 0.12).r;
	float front = surge * (0.86 + noise * 0.13);
	float d = front - r;
	float w = thickness * (1.0 - 0.6 * progress);
	float core = exp(-abs(d) * 6.5 / w);
	float tail = smoothstep(-0.02, 0.02, d) * exp(-max(d, 0.0) * 0.62 / w);
	float sparks = smoothstep(0.53, 0.75, dust) * tail;
	float ripple = exp(-abs(d - 1.2 * w) * 3.0 / w) * noise;
	ALBEDO = mix(wave_color.rgb * 2.3, vec3(2.1), core * 0.52);
	ALPHA = clamp((core + ripple * 0.43 + tail * 0.18 + sparks) *
		(1.0 - progress * progress) * wave_color.a * smoothstep(0.0, 0.06, r), 0.0, 1.0);
}
