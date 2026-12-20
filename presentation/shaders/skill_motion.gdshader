shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D noise_tex : filter_linear, repeat_enable;
instance uniform vec4 tint : source_color;
instance uniform vec4 form; // shape, count, twist, height
instance uniform float age;
varying float seed;
varying float phase;

float hash(float a) {
	return fract(sin(a * 23.617 + 5.97) * 1337.513);
}

void vertex() {
	float i = VERTEX.x;
	float n = form.y;
	float twist = form.z;
	float height = form.w;
	float u = UV.x;
	float side = UV.y * 2.0 - 1.0;
	seed = hash(i);
	float f = (i + 0.5) / n;
	float a = TAU * f;
	float t = clamp((age - seed * 0.11) * 1.15, 0.0, 1.0);
	phase = t;
	float rise = 1.0 - pow(1.0 - t, 4.0);
	float arch = sin(PI * u);
	float w = side * (0.02 + arch * 0.12);
	float r = 0.0;
	float y = 0.0;
	int mode = int(form.x);
	if (mode == 0) {
		// Steel cuts. The leading point sweeps past the target before the heel.
		a = (u - 0.5) * twist * 2.2 + (rise - 0.7) * 1.8;
		r = 0.26 + (0.55 + w) * rise + f * 0.13;
		y = 0.08 + height * (0.13 + mix(u, 1.0-u, mod(i,2.0)) * 0.65 + w * 0.7);
	} else if (mode == 1) {
		a += twist * (u + t * 2.6);
		r = (0.23 + 0.68 * rise) * (0.65 + u * 0.35) + w * 0.6;
		y = 0.07 + height * (0.1 + 0.9*u) * (0.5 + seed*0.55) + w;
	} else if (mode == 2) {
		// Faceted fans of ice growing on a moving front.
		float facet = min(1.0, min(u * 8.0, (1.0-u) * 2.8));
		a += 0.17 * side * facet + u * twist * 0.34;
		r = (0.48 + 0.31*seed + u*twist*0.52) * rise;
		y = height * u * (0.37 + seed*0.84) * rise + 0.03;
	} else if (mode == 3) {
		float beat = floor(t * 6.0);
		a += u * 1.5;
		float bolt = (hash(round(u*19.0) + beat + i*54.0) - 0.5) * 0.4 * arch;
		r = twist * (f - 0.5) + bolt;
		y = u * height * (0.55 + seed * 0.55);
		VERTEX = vec3(sin(a)*r + side*0.078, y, -cos(a)*r + bolt);
	} else if (mode == 4) {
		// Mirrored ranks of feathers sweep up and outward from the shoulders.
		float feather = floor(i * 0.5) * 2.0 / n;
		float span = (0.5 + feather * 0.74) * u * rise;
		float lift = height * (0.58 + feather * 0.48) * u * rise;
		y = 0.17 + lift + w * 0.69 + twist * u * (t-0.5);
		VERTEX = vec3((mod(i, 2.0)*2.0 - 1.0) * span, y, -0.35 * arch + feather * u * 0.75 + w);
	} else if (mode == 5) {
		a += twist * (u + t) + sin(10.0*u - 9.0*t + i) * 0.14;
		r = (0.15 + 0.72 * seed) * rise * (1.0 - 0.55 * u) + w;
		y = 0.04 + height * u * (0.52 + seed*0.65) * (0.26 + rise) + t * 0.22;
		a += side * 0.38 * arch;
	} else if (mode == 6) {
		a += (t + u) * twist;
		r = 0.08 + f * 0.46 * rise + arch * 0.2;
		y = height * u * (1.0 - t*0.45);
		VERTEX = vec3(sin(a)*r + side*(0.05 + w*0.24), y, -cos(a)*r);
	} else if (mode == 7) {
		a += t * twist + side * 2.64/n * min(1.0, min(u*3.6, (1.0-u)*5.7));
		r = (0.72 + 0.18 * arch) * rise;
		y = 0.06 + u * height * (0.46 + 0.54*rise);
	} else if (mode == 8) {
		a += twist * (u + t * 1.4);
		r = (1.0 - rise*0.77) * (0.45 + 0.95*u) + 0.13;
		a += w * 0.57;
		y = 0.05 + height * arch * (0.45 + seed*0.55) + w * 0.5;
	} else if (mode == 9) {
		a = (f - 0.5) * twist * 2.0 + w * 0.46;
		r = rise * (0.24 + 0.96*u);
		y = height * (0.37 + seed * 0.4 + arch*0.31) + w * 0.6;
	} else {
		float h = mix(0.42, 1.0, f);
		VERTEX = vec3((f-0.5)*arch*height + side*0.032, height*(0.38+arch*h), -u);
	}
	if (mode != 3 && mode != 4 && mode != 6 && mode != 10) {
		VERTEX = vec3(sin(a)*r, y, -cos(a)*r);
	}
}

void fragment() {
	// Multisample interpolation can extrapolate beyond narrow triangles.
	float u = clamp(UV.x, 0.0, 1.0);
	float t = clamp(phase, 0.0, 1.0);
	float v = min(1.0, abs(UV.y * 2.0 - 1.0));
	float grain = texture(noise_tex, vec2(u*1.7 - t, UV.y*0.46 + seed)).r;
	float erosion = texture(noise_tex, vec2(u*3.7 - t*1.7, UV.y*0.83 + seed)).r;
	float fade = smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.35, 1.0, t));
	float ends = smoothstep(0.0, 0.13, u) * (1.0-smoothstep(0.84, 1.0, u));
	float core = exp(-v * 12.0);
	float halo = pow(max(0.0, 1.0-v), 1.6) * (0.65 + grain);
	int mode = int(form.x);
	if (mode == 2 || mode == 7) {
		core = pow(v, 13.0) * 0.95 + 0.5 * exp(-v * 40.0);
		halo = (0.2 + 0.32 * step(UV.y, 0.5)) * (0.3 + grain);
		ends = 0.8;
	} else if (mode == 5) {
		float hot = grain * 0.85 + erosion * 0.34 - 0.46 * u;
		core = smoothstep(0.35, 0.68, hot) * (1.0-v);
		halo *= smoothstep(-0.05, 0.35, hot);
	} else if (mode == 10) {
		ends *= exp(-pow(abs(u - t*1.5 + 0.18)*3.8, 2.0));
	} else if (mode == 3 || mode == 6) {
		ends = 1.0 - smoothstep(0.67, 1.0, u);
		halo *= 0.64;
	}
	float breakup = smoothstep(t*0.76 - 0.34, t*0.76 + 0.07, erosion);
	ALBEDO = tint.rgb * (halo*1.15 + core*1.46) + vec3(1.0,0.95,0.91) * core * core * 0.76;
	ALPHA = clamp(tint.a * fade * ends * breakup, 0.0, 1.0);
}
