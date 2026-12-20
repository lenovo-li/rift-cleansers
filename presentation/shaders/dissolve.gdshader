shader_type spatial;
render_mode unshaded, cull_disabled;
// 敌人死亡溶解：噪声低于 progress 的像素被丢弃，边缘发光。每个实例用 instance uniform，共用一个材质。
// 低模没有 UV，噪声按模型空间坐标采样；有顶点色时用顶点色，否则用 base_color。

instance uniform float progress : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 base_color : source_color = vec4(1.0, 0.3, 0.3, 1.0);
instance uniform int mode = 0;
instance uniform vec4 edge_color : source_color = vec4(1.0, 0.75, 0.3, 1.0);
uniform float edge_width = 0.08;
uniform sampler2D noise_tex : filter_linear, repeat_enable;

varying vec3 local_pos;

#define FALLEN
#include "res://presentation/shaders/creature_pose.gdshaderinc"

void fragment() {
	float t = smoothstep(mode == 0 ? 0.40 : 0.14, 1.0, progress);
	float n = texture(noise_tex, local_pos.xz * 0.41 + local_pos.y * 0.28).r;
	float height = clamp(local_pos.y * 0.55, 0.0, 1.0);
	n = n * 0.56 + (mode == 1 ? height : 1.0 - height) * 0.44;
	if (n < t) discard;
	float edge = 1.0 - smoothstep(0.0, edge_width, n - t);
	vec3 body = COLOR.rgb * base_color.rgb;
	ALBEDO = mix(body * (1.0 - t * 0.64), edge_color.rgb * 2.15, edge * step(0.01, t));
	ALBEDO += edge_color.rgb * 0.58 * (1.0 - smoothstep(0.0, 0.13, progress));
}
