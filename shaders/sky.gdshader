shader_type sky;
render_mode use_quarter_res_pass;
// Stars, clouds of gas, a band of far stars, sometimes a galaxy, and the sun.
uniform vec3 tint_a : source_color = vec3(0.34, 0.09, 0.46);
uniform vec3 tint_b : source_color = vec3(0.03, 0.27, 0.42);
uniform vec3 where = vec3(0.0);        // which part of the endless clouds
uniform float grain = 2.1;             // how small the clouds are
uniform float gas = 1.0;               // how much of them
uniform float threads = 0.0;           // 0 clouds, 1 thin glowing threads
uniform vec3 band_axis = vec3(0.3, 0.9, 0.2);
uniform float band = 0.0;              // how bright the band of stars is
uniform vec3 band_tint : source_color = vec3(0.8, 0.75, 0.9);
uniform vec3 galaxy = vec3(0.0);       // where it is; 0 for none
uniform vec3 sun_tint : source_color = vec3(1.0, 0.86, 0.68);

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float noise(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float fbm(vec3 p) {
	float s = 0.0, a = 0.5;
	for (int i = 0; i < 5; i++) { s += a * noise(p); p = p * 2.03 + 7.1; a *= 0.5; }
	return s;
}
vec3 stars(vec3 d, float cells, float rare) {
	vec3 p = d * cells, c = floor(p);
	float h = hash(c);
	if (h < rare) return vec3(0.0);
	vec3 o = vec3(hash(c + 3.1), hash(c + 7.7), hash(c + 13.3)) * 0.6 + 0.2;
	float r = length(p - c - o);
	float k = (h - rare) / (1.0 - rare);
	vec3 tint = mix(vec3(0.6, 0.75, 1.0), vec3(1.0, 0.8, 0.6), hash(c + 21.0));
	return tint * exp(-r * r * 190.0) * (0.25 + 2.4 * k * k * k);
}

vec3 clouds(vec3 d) {
	vec3 q = d * grain + where;
	float w = fbm(q + 3.0);
	float n = fbm(q + w * 1.8);
	float cloud = smoothstep(0.36, 0.80, n);
	float dark = smoothstep(0.35, 0.65, fbm(q * 2.3 + 11.0));
	float wisp = pow(cloud, 2.0) * 0.8 + cloud * 0.16;
	if (threads > 0.0) {
		float line = pow(clamp(1.0 - abs(n - 0.47) * 9.0, 0.0, 1.0), 3.0) + 0.5 * pow(clamp(1.0 - abs(w - 0.5) * 11.0, 0.0, 1.0), 3.0);
		wisp = mix(wisp, line * 0.55 + cloud * 0.10, threads);
	}
	vec3 c = mix(tint_a, tint_b, smoothstep(0.38, 0.62, w)) * wisp * mix(0.25, 1.1, dark) * gas;
	c += vec3(0.9, 0.35, 0.25) * pow(cloud, 5.0) * dark * 0.2 * gas;
	if (band > 0.0) {
		float off = dot(d, normalize(band_axis)) + (w - 0.5) * 0.16;
		float lanes = smoothstep(0.62, 0.40, fbm(d * 5.0 + where + 20.0) + 0.16 * exp(-off * off * 300.0));
		c += band_tint * (exp(-off * off * 40.0) * 0.045 + exp(-off * off * 170.0) * 0.12) * mix(0.10, 1.0, lanes) * band;
	}
	return c;
}
vec3 spiral(vec3 d) {
	vec3 g = normalize(galaxy);
	float near = dot(d, g);
	if (near < 0.93) return vec3(0.0);
	vec3 u = normalize(cross(g, vec3(0.2, 1.0, 0.1))), v = cross(g, u);
	vec2 p = vec2(dot(d, u), dot(d, v)) * 5.5;
	p = vec2(p.x * 0.86 + p.y * 0.5, (p.y * 0.86 - p.x * 0.5) * 2.3);
	float r = length(p);
	float arm = 0.5 + 0.5 * cos(2.0 * atan(p.y, p.x) - log(r + 0.03) * 5.5);
	float dust = noise(vec3(p * 9.0, 1.0)) * 0.5 + noise(vec3(p * 23.0, 4.0)) * 0.5;
	vec3 c = vec3(0.45, 0.6, 1.0) * pow(arm, 2.0) * exp(-r * 2.6) * (0.35 + 1.1 * dust) * 0.9;
	c += vec3(1.0, 0.82, 0.6) * (exp(-r * 13.0) * 1.3 + exp(-r * 4.5) * 0.16);
	return c * smoothstep(1.3, 0.8, r);
}

void sky() {
	if (AT_QUARTER_RES_PASS) {
		COLOR = clouds(EYEDIR);
		ALPHA = 1.0;
	} else {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 c = clouds(EYEDIR);      // it has no quarter pass
#else
		vec3 c = QUARTER_RES_COLOR.rgb;
#endif
		c += vec3(0.0015, 0.002, 0.006);
		c += stars(EYEDIR, 70.0, 0.93) + stars(EYEDIR, 150.0, 0.95) * 0.5;
		if (band > 0.0) {
			float off = dot(EYEDIR, normalize(band_axis));
			c += stars(EYEDIR, 210.0, 0.80) * exp(-off * off * 40.0) * band * 1.3;
		}
		if (length(galaxy) > 0.0) c += spiral(EYEDIR);
		if (LIGHT0_ENABLED) {
			float s = max(0.0, dot(EYEDIR, LIGHT0_DIRECTION));
			c += sun_tint * (smoothstep(0.9993, 0.9996, s) * 14.0 + pow(s, 700.0) * 0.9 + pow(s, 40.0) * 0.10);
		}
		COLOR = c;
	}
}
