shader_type spatial;
// World-space slate inlay and biome-specific terrain.
uniform vec4 stone_color : source_color = vec4(0.36, 0.34, 0.31, 1.0);
uniform vec4 ash_color : source_color = vec4(0.18, 0.16, 0.15, 1.0);
uniform vec4 ember_color : source_color = vec4(0.55, 0.22, 0.08, 1.0);
uniform int biome = 0;
uniform float grout_strength = 1.0;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D slate : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float line(float distance_to_line, float width) {
	return 1.0 - smoothstep(width, width + 0.045, abs(distance_to_line));
}

float seal(vec2 p, float r) {
	float a = atan(p.y, p.x + 0.00001);
	float ray = abs(sin(a * 4.0));
	float diamond = abs(r - 7.5) + ray * 1.5;
	float tick = line(sin(a * 48.0), 0.07) * line(r - 7.5, 0.12);
	float arc = line(abs(r - 7.5) - 0.35, 0.034) + tick;
	float outer = line(r - 8.35, 0.009) + line(r - 6.65, 0.009);
	float spokes = line(ray * r, 0.045) * line(r - 5.3, 1.8);
	return clamp(mix(arc + outer + spokes, 0.0, line(diamond, 1.03))
		+ line(diamond - 0.95, 0.045) + line(diamond, 0.45)
		+ line(r - 3.45, 0.02), 0.0, 1.0);
}

void fragment() {
	vec2 p = world_pos.xz;
	float n = texture(noise_tex, p * 0.009).r;
	float grit = texture(noise_tex, p * 0.17).r;
	vec3 rock = texture(slate, p / 16.0).rgb;
	float luminosity = dot(rock, vec3(0.3, 0.58, 0.12));
	float layer = smoothstep(0.2, 0.84, n + (grit - 0.5) * 0.3);
	vec3 col = mix(ash_color.rgb, stone_color.rgb, layer);
	float metal = 0.0;
	if (biome == 0) {
		float r = length(p);
		metal = seal(p, r) * smoothstep(0.08, 0.55, grit + luminosity);
		col = (rock * vec3(0.94, 1.09, 1.22) + col * 0.31) * vec3(0.46, 0.56, 0.68) * (1.04 - layer * 0.62);
		col = mix(col, vec3(0.46, 0.27, 0.108), metal * 0.74);
		EMISSION = ember_color.rgb * metal * 0.16;
	} else if (biome == 1) {
		float drift = texture(noise_tex, vec2(p.x * 0.008, p.y * 0.052) + n * 0.1).r;
		col *= 0.65 + drift * 0.55 + luminosity;
		col += vec3(0.18, 0.32, 0.42) * line(n - 0.45, 0.002) * (1.0 - drift);
	} else if (biome == 2) {
		float wave = sin(p.y * 5.5 + p.x * 1.2 + 18.0 * n);
		col *= 0.76 + wave * 0.1 + grit * 0.42;
	} else {
		float moss = smoothstep(0.45, 0.78, grit * 0.55 + n * 0.6);
		col = mix(col * (0.7 + luminosity * 4.0), vec3(0.11, 0.16, 0.03), moss * 0.6);
	}
	ALBEDO = col;
	ROUGHNESS = clamp(0.91 - 0.32 * layer * grout_strength - metal * 0.26, 0.34, 0.96);
	METALLIC = metal * 0.48;
}
