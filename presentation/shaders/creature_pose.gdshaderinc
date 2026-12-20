uniform float wind_strength = 1.0;     // 地图零件摇摆幅度

// x 跑动相位（弧度，CPU 按移动距离累加）  y 移动强度 0-1  z 攻击进度 0-1（0 = 不在攻击）  w 受击 0-1
instance uniform vec4 anim_a = vec4(0.0);
// x 闪白 0-1  y 攻击类型（0 挥击 1 施法 2 蓄力冲刺 3 砸地）  z 随机种子  w 预留
instance uniform vec4 anim_b = vec4(0.0);

varying float v_glow;

mat3 rot_x(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(1, 0, 0), vec3(0, c, s), vec3(0, -s, c)); }
mat3 rot_y(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(c, 0, -s), vec3(0, 1, 0), vec3(s, 0, c)); }
mat3 rot_z(float a) { float c = cos(a); float s = sin(a); return mat3(vec3(c, s, 0), vec3(-s, c, 0), vec3(0, 0, 1)); }

// 攻击时手臂抬起角度（绕 x 轴，正值向前上方抬）
float arm_attack(float t, float kind) {
	if (t <= 0.0) return 0.0;
	if (kind > 2.5) {  // 砸地：双手高举 → 猛砸
		return t < 0.5 ? mix(0.0, 2.8, smoothstep(0.0, 0.5, t)) : mix(2.8, 0.5, smoothstep(0.5, 0.65, t)) * (1.0 - smoothstep(0.75, 1.0, t));
	}
	if (kind > 1.5) return 0.4 * sin(t * 3.14159);  // 蓄力冲刺：手臂后收
	if (kind > 0.5) return 1.5 * sin(min(t / 0.6, 1.0) * 1.5708) * (1.0 - smoothstep(0.7, 1.0, t));  // 施法：前指
	// 挥击：后拉 → 向前劈 → 收回
	return t < 0.35 ? mix(0.0, 2.2, smoothstep(0.0, 0.35, t)) : mix(2.2, 0.3, smoothstep(0.35, 0.55, t)) * (1.0 - smoothstep(0.7, 1.0, t));
}

void vertex() {
	float id = floor(UV.x + 0.01);
	v_glow = step(0.25, fract(UV.x + 0.01));
	vec3 pivot = vec3(UV.y, UV2.x, UV2.y);
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	float seed = anim_b.z;
	float ph = anim_a.x;
	float move = anim_a.y;
	float atk = anim_a.z;
	float hurt = anim_a.w;
	float kind = anim_b.y;
	float idle = 1.0 - move;
	vec3 wpos = MODEL_MATRIX[3].xyz;
	mat3 r = mat3(1.0);
	vec3 off = vec3(0.0);

	if (id > 0.5 && id < 2.5) {           // 腿：前后交替
		float side = id < 1.5 ? 1.0 : -1.0;
		float stride = sin(ph) * side;
		// A planted foot stays low while the trailing foot folds on the return stroke.
		float recovery = max(cos(ph) * side, 0.0) * move;
		float shin = smoothstep(0.36, 0.86, 1.0 - p.y / max(pivot.y, 0.08));
		off.y += shin * recovery * recovery * pivot.y * 0.19;
		off.z += shin * recovery * pivot.y * 0.14;
		r = rot_x(stride * 0.55 * move);
	} else if (id > 2.5 && id < 4.5) {    // 手臂：与腿反向摆 + 攻击动作 + 待机轻晃
		float side = id < 3.5 ? 1.0 : -1.0;
		float a = -sin(ph) * 0.45 * move * side + sin(TIME * 1.7 + seed + side) * 0.06 * idle;
		a += arm_attack(atk, kind) * (kind > 0.5 && kind < 1.5 && side > 0.0 ? 0.5 : 1.0);
		float swipe = kind < 0.5 ? sin(atk * 3.14159) : 0.0;
		float spread = kind > 0.5 && kind < 1.5 ? sin(atk * 3.14159) * 0.48 : 0.0;
		r = rot_y(side * swipe * 0.4) * rot_x(a) * rot_z(side * (hurt * 0.5 + spread));
	} else if (id > 4.5 && id < 5.5) {    // 头：走路点头、待机左右看、受击后仰
		r = rot_y(sin(TIME * 0.6 + seed) * 0.25 * idle) * rot_x(cos(ph * 2.0) * 0.06 * move + hurt * 0.35 - atk * 0.15);
	} else if (id > 5.5 && id < 6.5) {    // 尾巴：摆动
		r = rot_y(sin(TIME * 4.0 + seed) * 0.45) * rot_x(sin(TIME * 2.3 + seed) * 0.15);
	} else if (id > 6.5 && id < 8.5) {    // 翅膀：拍动（绕前后轴）
		float side = id < 7.5 ? 1.0 : -1.0;
		r = rot_z(side * (sin(TIME * 14.0 + seed) * 0.55 + 0.1));
	} else if (id > 8.5 && id < 9.5) {    // 衣摆 / 飘带：越往下摆得越大，移动时向后飘
		float k = clamp((pivot.y - p.y) / max(pivot.y, 0.2), 0.0, 1.2);
		off.x += sin(TIME * 2.2 + seed + p.y * 4.0) * 0.035 * k;
		off.z += (sin(TIME * 1.7 + seed + p.x * 5.0) * 0.025 + move * 0.07) * k;
	} else if (id > 9.5 && id < 10.5) {   // 火焰：闪烁拉伸 + 摇曳
		float h = max(p.y - pivot.y, 0.0);
		float f = sin(TIME * 13.0 + seed * 3.0 + wpos.x) * 0.5 + sin(TIME * 7.3 + seed) * 0.5;
		off.y += h * f * 0.18;
		off.x += sin(TIME * 9.0 + h * 14.0 + seed) * h * 0.25;
		off.z += cos(TIME * 8.0 + h * 11.0 + seed) * h * 0.2;
	} else if (id > 10.5 && id < 11.5) {  // 风吹摇摆（树、草、旗）：按世界坐标错开相位
		float h = max(p.y - pivot.y, 0.0);
		float w = sin(TIME * 1.3 + wpos.x * 0.21 + wpos.z * 0.17) * 0.6 + sin(TIME * 2.9 + wpos.z * 0.3) * 0.25;
		float lean = (0.035 + 0.06 / (1.0 + h)) * wind_strength;
		off.x += w * lean * h;
		off.z += cos(TIME * 1.1 + wpos.x * 0.13) * lean * 0.5 * h;
		off += vec3(sin(TIME * 6.0 + p.x * 9.0 + p.z * 7.0), 0.0, cos(TIME * 5.0 + p.y * 8.0)) * 0.008 * h * wind_strength;
	} else if (id > 11.5) {               // 环绕物：绕枢轴竖轴旋转 + 上下漂浮
		r = rot_y(TIME * 1.4 + seed);
		off.y += sin(TIME * 2.2 + seed) * 0.04;
	}
	// Blend the parent and limb transforms at shoulder and hip seams.
	float weight = 1.0;
	if (id > 0.5 && id < 4.5) {
		weight = smoothstep(0.015, 0.135, length(p - pivot));
	}
	p += weight * (r * (p - pivot) - (p - pivot)) + off;
	n = mix(n, r * n, weight);

	// 整体：走路起伏、待机呼吸、攻击前倾、受击后仰、冲刺蓄力下蹲抖动
	float lean = hurt * 0.25 - (kind < 2.5 ? sin(atk * 3.14159) * 0.2 : 0.0);
	float squash = 1.0 - hurt * 0.08 - (kind > 1.5 && kind < 2.5 ? sin(atk * 3.14159) * 0.18 : 0.0);
	p.y *= squash + sin(TIME * 2.0 + seed) * 0.015 * idle;
	if (kind > 1.5 && kind < 2.5 && atk > 0.0) p.x += sin(TIME * 70.0) * 0.025 * atk;
	float windup = smoothstep(0.0, 0.32, atk) - smoothstep(0.32, 0.57, atk);
	float cut = smoothstep(0.32, 0.57, atk) - smoothstep(0.57, 1.0, atk);
	float twist = kind < 0.5 ? (windup - cut) * 0.29 * smoothstep(0.24, 1.05, p.y) : 0.0;
	mat3 body = rot_y(twist) * rot_x(lean) * rot_z(sin(ph) * 0.05 * move);
	p = body * p;
	n = body * n;
	p.y += abs(sin(ph)) * 0.05 * move;
#ifdef FALLEN
	local_pos = VERTEX;
	// The same local pose is used on both sides of the switch to the death mesh.
	float t = progress;
	float fall = smoothstep(0.04, 0.61, t);
	if (mode == 1) {
		p.xz *= 1.0 - fall * 0.48;
		p.y += t * t * 1.3;
		p = rot_y(fall * 0.7) * p;
	} else if (mode == 2) {
		// Scatter by joint, keeping each rigid bone intact.
		float h = id * 26.9 + anim_b.z;
		p += vec3(cos(h), 0.0, sin(h)) * fall * 0.44;
		p.y = max(0.04, p.y + sin(t * 5.4) * 0.23 - t * t * 4.6);
	} else if (mode == 3) {
		p -= vec3(0.0, 0.65, 0.0);
		p *= 1.0 - 0.22 * sin(t * 6.283) + t * 0.35;
		p.y += 0.65;
	} else {
		float tilt = fall * 1.49 + sin(t * 8.6) * fall * 0.068;
		p = rot_x(tilt) * p;
		p.y += fall * 0.15 + 0.13 * sin(min(t * 5.1, 3.14159));
		p.z += 0.23 * fall;
		p.y = max(p.y, 0.018);
	}
#endif
	VERTEX = p;
	NORMAL = normalize(n);
}
