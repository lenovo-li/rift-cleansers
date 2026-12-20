shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
instance uniform vec4 tint : source_color;
instance uniform float extension = 0.0;
instance uniform float fade = 1.0;

void fragment() {
	// Signed distance to the exact swept disk used by GroundZone.contains().
	vec2 p = UV * 2.0 - 1.0;
	p.y *= 1.0 + extension;
	vec2 nearest = vec2(0.0, clamp(p.y, -extension, extension));
	float r = length(p - nearest);
	float n = texture(noise_tex, p * 0.32 + vec2(0.0, TIME*0.09)).r;
	float swirl = texture(noise_tex, p*0.75 - vec2(TIME*0.073,n*0.14)).r;
	float band = exp(-abs(r - 0.976)*92.0);
	float tide = 0.81 + sin(TIME*2.9 + p.x*3.4) * 0.045 + n*0.08;
	float wake = exp(-abs(r-tide)*19.0) * smoothstep(0.26,0.68,swirl);
	float wisps = smoothstep(0.49,0.8,swirl) * n;
	float mask = 1.0 - smoothstep(0.98,1.0,r);
	ALBEDO = tint.rgb * 1.6;
	ALPHA = mask * fade * tint.a * (0.065 + wisps*0.62 + wake*0.48 + band);
}
