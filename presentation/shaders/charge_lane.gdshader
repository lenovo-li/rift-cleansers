shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
instance uniform float progress = 0.0;
instance uniform float distance_m = 16.0;
instance uniform float radius = 2.5;

void fragment() {
	float x = abs(UV.x - 0.5) * 2.0 * radius;
	float along = (1.0 - UV.y) * (distance_m + 2.0 * radius) - radius;
	float d = length(vec2(x, along - clamp(along, 0.0, distance_m)));
	float aa = max(fwidth(d), 0.02);
	float edge = smoothstep(radius - 0.14 - aa, radius - 0.14, d);
	float sweep = smoothstep(along - 0.22, along + 0.22, progress * distance_m);
	float chev = abs(fract((along + x * 0.7 - progress * 4.0) / 3.0) - 0.5);
	float arrows = (1.0 - smoothstep(0.045, 0.085, chev)) * (1.0 - smoothstep(0.42, 0.81, x / radius));
	float ink = max(edge, arrows);
	ALBEDO = mix(vec3(0.78, 0.014, 0.026), vec3(1.8, 0.41, 0.055), ink);
	ALPHA = min(0.96, 0.21 + sweep * 0.24 + ink * 0.57) * (1.0 - smoothstep(radius - aa, radius, d));
}
