shader_type spatial;
// Hero paint. Metal is identified by the steel and brass palette, lit in linear space.
uniform vec4 tint : source_color = vec4(1.0);
uniform bool fabric = false;

void fragment() {
	vec3 paint = COLOR.rgb;
	float lightness = max(max(paint.r,paint.g),paint.b);
	float brass = smoothstep(0.08,0.36,paint.r-paint.b);
	float steel = smoothstep(0.04,0.17,lightness) * (1.0-smoothstep(0.10,0.44,abs(paint.r-paint.b)));
	float metal = fabric ? 0.0 : max(brass, steel);
	float crystal = step(0.4,fract(UV.x)) * step(0.48,lightness);
	vec3 base = paint * tint.rgb;
	float rim = pow(1.0 - max(dot(normalize(NORMAL),VIEW),0.0),3.0);
	ALBEDO = base;
	ROUGHNESS = mix(0.82,0.34,metal);
	METALLIC = metal * 0.39;
	SPECULAR = 0.36;
	EMISSION = base * (0.055 + crystal * (0.63+0.14*sin(TIME*3.1))) +
		rim * mix(vec3(0.12,0.19,0.27),vec3(0.58,0.31,0.1),brass) * (0.16+metal*0.48);
}
