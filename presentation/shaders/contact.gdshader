shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

instance uniform vec4 tint : source_color;
instance uniform float age = 0.0;
instance uniform float tilt = 0.0;
instance uniform float power = 1.0;

void vertex() {
	MODELVIEW_MATRIX = mat4(vec4(1., 0., 0., 0.), vec4(0., 1., 0., 0.),
		vec4(0., 0., 1., 0.), MODELVIEW_MATRIX[3]);
	VERTEX.xy *= power;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x + 0.0001) - tilt;
	float k = 1.0 - age;
	float beam = exp(-abs(sin(a)) * r * 67.0) * (1.0 - smoothstep(0.1, 0.98, r));
	float crossbeam = exp(-abs(cos(a)) * r * 56.0) * (1.0 - smoothstep(0.0, 0.53, r));
	float rays = pow(max(0.0, cos(7.0 * a + sin(3.0 * a))), 15.0);
	float shard = rays * exp(-abs(r - (0.86 - 0.71*k*k)) * 10.0);
	float core = exp(-r * (8.0 + age * 14.0));
	ALBEDO = mix(3.0 * tint.rgb, vec3(3.0), core);
	ALPHA = clamp((core + (beam + crossbeam) * k + shard) * k * tint.a, 0.0, 1.0);
}
