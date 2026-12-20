shader_type spatial;
// 模型顶点动画（敌人、Boss、地图零件共用）。Blender 端 lowpoly.part() 把每个零件的分区和枢轴写进两层 UV：
//   UV.x  = 分区编号 + 0.5（发光零件）  UV.y = 枢轴 x    UV2 = 枢轴 (y, z)   —— 模型空间，y 上、-z 前
// 分区编号与 tools/blender/lowpoly.py 的 PARTS 一致：
//   0 body  1 leg_l  2 leg_r  3 arm_l  4 arm_r  5 head  6 tail  7 wing_l  8 wing_r  9 cloth  10 flame  11 sway  12 spin
// 敌人每帧通过实例参数传状态（MeshInstance3D.set_instance_shader_parameter）；MultiMesh 零件不传，只用时间和世界坐标做环境动画。
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(1.0);
uniform float emission_energy = 0.0;   // 精英整体微光
uniform float glow_energy = 0.9;       // 发光零件（眼睛、余烬、晶体）
uniform float roughness_value = 0.85;
#include "res://presentation/shaders/creature_pose.gdshaderinc"

void fragment() {
	vec3 albedo = COLOR.rgb * tint.rgb;
	float flash = anim_b.x;
	ALBEDO = mix(albedo, vec3(1.0), flash);
	ROUGHNESS = roughness_value;
	float pulse = 0.75 + 0.25 * sin(TIME * 3.0 + anim_b.z * 5.0);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = edge * (vec3(0.045, 0.075, 0.12) + albedo * 0.34) + albedo * (emission_energy + v_glow * glow_energy * pulse) + vec3(flash * 1.4);
}
