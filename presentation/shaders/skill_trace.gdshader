shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

// One quad per cast, local space in the XZ plane. Marks are decorative and never danger zones.
uniform sampler2D noise_tex : filter_linear, repeat_enable;
instance uniform vec4 tint : source_color;
instance uniform vec4 design; // pattern, fold count, evolution tier, chirality
instance uniform float age = 0.0;

float stroke(float d, float w) {
	float aa = max(0.004, fwidth(d));
	return 1.0 - smoothstep(w, w + aa, abs(d));
}

void fragment() {
	vec2 p = 2.0 * UV - 1.0;
	float r = max(0.001, length(p));
	float a = atan(p.y, p.x + 0.00001);
	float t = age;
	float bloom = 1.0 - pow(1.0 - t, 4.0);
	float radius = 0.28 + 0.62 * bloom;
	float count = design.y;
	float k = 6.283185 / count;
	float z = a + design.w * (0.22 * bloom + 0.15 * t);
	float sector = mod(z + k * 0.5, k) - k * 0.5;
	vec2 q = r * vec2(cos(sector), abs(sin(sector)));
	float f = q.x / radius;
	float grain = texture(noise_tex, p * 0.68 - t * 0.15).x;
	float detail = texture(noise_tex, p * 1.7 + t * 0.13).x;
	float pattern = design.x;
	float core;
	float halo;
	if (pattern < 0.5) {
		// Faceted steel chevrons, broken at each joint.
		float edge = q.x + q.y * 0.52 - radius;
		core = stroke(edge, 0.014) * (1.0 - smoothstep(0.16, 0.26, q.y));
		core += stroke(q.y - 0.09 * (1.0 - f), 0.007) * smoothstep(0.44, 0.91, f);
		halo = exp(-abs(edge) * 13.0);
	} else if (pattern < 1.5) {
		// Fractured, curling front. The ring opens into separate tongues of flame.
		float flame = r + 0.19 * (grain - 0.4) + 0.052 * sin(a*count + r*6.0 - 4.0*t);
		core = stroke(flame - radius, 0.018) * smoothstep(0.24, 0.57, detail);
		halo = exp(-abs(flame - radius + 0.07)*9.0) * grain * 1.85;
	} else if (pattern < 2.5) {
		// Six-fold ice dendrites.
		float fork = abs(fract(f * 3.0) - 0.34) * 0.34;
		core = stroke(q.y, 0.015) + stroke(q.y - fork, 0.009) * (1.0-smoothstep(0.07,0.16,q.y));
		core *= smoothstep(0.1, 0.34, f) * (1.0-smoothstep(0.91,1.04,f));
		halo = exp(-q.y*8.0) * smoothstep(0.15,0.51,f);
	} else if (pattern < 3.5) {
		// Forked discharge.
		float bolt = q.y - abs(grain - 0.51) * 0.33;
		core = stroke(bolt, 0.009) + 0.45*stroke(bolt - 0.09 * detail, 0.006);
		halo = exp(-abs(bolt) * 26.0);
	} else if (pattern < 4.5) {
		// Sweeping crescent blades with tapered tails.
		float sweep = fract((a * design.w + r * 1.9 - bloom*2.6) / k);
		float blade = r - radius + sweep * 0.24;
		core = stroke(blade, 0.045 * sweep) * sweep;
		halo = exp(-abs(blade + 0.05) * 16.0) * sweep;
	} else if (pattern < 5.5) {
		// Stained glass rose.
		float petal = length(vec2(q.x - radius*0.56, q.y * count * 0.39)) - radius*0.39;
		core = stroke(petal, 0.009) + stroke(q.y + abs(q.x-radius*0.74)*0.42 - 0.058, 0.012);
		halo = exp(-abs(petal)*15.0);
	} else {
		// Sand and stone fissures.
		float crack = q.y - abs(grain-0.46) * 0.41;
		core = stroke(crack, 0.022*(1.0-t)) * smoothstep(0.21,0.5,detail);
		halo = exp(-abs(crack)*19.0) * grain;
	}
	if (design.z >= 5.0) {
		float point = abs(f - 0.82) * 0.36 + q.y;
		core += stroke(point - 0.049, 0.009);
	}
	float flecks = smoothstep(0.75,0.88,detail) * smoothstep(0.55,0.76,f);
	float envelope = (1.0 - smoothstep(radius-0.035, radius+0.095,r)) * smoothstep(0.035,0.20,r);
	float visibility = (1.0 - smoothstep(0.36,1.0,t)) * envelope * tint.a;
	vec3 gold = vec3(1.0,0.53,0.115);
	vec3 glow = mix(tint.rgb, design.z >= 8.0 ? gold : vec3(1.0), 0.34 * min(core,1.0));
	ALBEDO = glow * 1.62;
	ALPHA = clamp((core * 0.86 + halo * 0.29 + flecks) * visibility,0.0,1.0);
}
