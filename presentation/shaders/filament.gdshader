shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;

instance uniform vec4 tint : source_color;
instance uniform float fade = 1.0;
instance uniform bool bolt = false;

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = UV.y;
	float d = abs(x);
	float core = exp(-d * 17.0);
	float aura = exp(-d * 3.7);
	if (bolt) {
		float branch = 0.19 + 0.28 * sin(y * 13.0 + TIME * 5.0);
		float crack = abs(x - branch - 0.065 * sin(y * 64.0));
		float tip = sin(y * 3.14159);
		core += exp(-crack * 38.0) * 0.75 * tip;
		aura += exp(-crack * 9.0) * 0.47 * tip;
	} else {
		float s = sin(y * 5.0 + TIME * 9.0) * 0.14;
		core = exp(-abs(d - 0.56 + s) * 33.0);
		aura *= smoothstep(0.0, 0.2, y) * (1.0 - smoothstep(0.76, 1.0, y));
	}
	vec3 hue = bolt ? mix(tint.rgb, vec3(0.08, 0.19, 1.0), 0.74) : tint.rgb;
	ALBEDO = mix(hue * 2.7, vec3(3.0), core);
	ALPHA = min(1.0, (aura * 0.85 + core) * tint.a * fade) * (1.0 - smoothstep(0.74, 1.0, d));
}
