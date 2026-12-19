shader_type canvas_item;
render_mode unshaded;
uniform sampler2D art : source_color, filter_linear_mipmap;
uniform vec4 accent : source_color = vec4(1.0);

float sparks(vec2 p, float speed) {
	p *= vec2(33., 17.);
	p.y += TIME * speed;
	p.x += TIME * speed * 0.32 + 0.13 * sin(p.y + TIME);
	vec2 id = floor(p);
	float n = fract(sin(dot(id, vec2(17.876, 79.21))) * 13677.74);
	vec2 q = fract(p) - vec2(0.2 + 0.6*n, 0.5);
	q.x += q.y * 0.3;
	return step(0.84,n) * (1.0-smoothstep(0.004,0.045,length(q * vec2(1.0,0.46)))) * (0.55+0.45*sin(TIME*2.+n*143.));
}

void fragment() {
	vec2 uv = UV;
	vec3 col = texture(art,uv).rgb;
	float left = 1.-smoothstep(0.23,0.448,uv.x);
	col = mix(col,vec3(0.017,0.037,0.059),left*0.93);
	col *= 1.-0.83*smoothstep(0.755,0.94,uv.y);
	vec2 q = (uv-vec2(0.748,0.747))*vec2(11.,41.);
	col *= 1.-0.95*exp(-dot(q,q));
	float dust = sparks(uv,0.54)+sparks(uv*1.3+0.2,0.9);
	col += vec3(1.,0.62,0.22)*dust*(1.-left);
	float light = exp(-9.*length((uv-vec2(0.452,0.23))*vec2(1.5,1.)));
	col += (0.1+0.045*sin(TIME*2.)) * light * (vec3(1.,0.47,0.11)+0.23*accent.rgb);
	COLOR = vec4(col,1.);
}
