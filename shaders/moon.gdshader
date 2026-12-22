shader_type spatial;
render_mode unshaded;
// A bare moon: dark plains, bright highlands and craters.
uniform sampler3D noise_map : repeat_enable, filter_linear;
uniform vec3 tint : source_color = vec3(0.6, 0.58, 0.55);
uniform vec3 plains : source_color = vec3(0.2, 0.19, 0.2);
uniform vec3 sun = vec3(0.0, 0.0, 1.0);
uniform float seed = 0.0;
varying vec3 local;
varying vec3 sun_l;
vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}
// How high the ground is near the closest crater: a bowl with a raised rim.
float craters(vec3 p, float many) {
	p = p * many + seed;
	vec3 c = floor(p);
	float h = 0.0;
	for (int x = -1; x <= 1; x++) for (int y = -1; y <= 1; y++) for (int z = -1; z <= 1; z++) {
		vec3 o = c + vec3(float(x), float(y), float(z));
		vec3 k = hash3(o);
		float r = 0.18 + 0.34 * k.x * k.y;
		float d = length(p - o - 0.25 - k * 0.5) / r;
		h += (smoothstep(0.0, 0.95, d) - 1.0) * r * step(d, 0.95) + exp(-pow((d - 1.0) / 0.16, 2.0)) * r * 0.35;
	}
	return h / many;
}
float height(vec3 p) {
	return craters(p, 2.6) + craters(p + 3.0, 7.0) * 0.9 + texture(noise_map, p * 1.7 + seed).r * 0.05;
}
void vertex() {
	local = normalize(VERTEX);
	sun_l = inverse(mat3(MODEL_MATRIX)) * sun;
}
void fragment() {
	vec3 n = normalize(local), s = normalize(sun_l);
	float day = dot(n, s);
	vec3 c = vec3(0.004, 0.005, 0.009);
	if (day > -0.1) {
		vec3 a = normalize(cross(n, vec3(0.13, 1.0, 0.07))), b = cross(n, a);
		float h = height(n), e = 0.012;
		vec3 bump = normalize(n - (a * (height(n + a * e) - h) + b * (height(n + b * e) - h)) / e * 0.8);
		float low = texture(noise_map, n * 0.55 + seed * 0.37).r + (texture(noise_map, n * 2.2).r - 0.5) * 0.3;
		vec3 paint = mix(plains, tint, smoothstep(0.42, 0.58, low)) * (0.8 + 0.5 * texture(noise_map, n * 6.0).r);
		c += paint * max(0.0, dot(bump, s)) * smoothstep(-0.06, 0.10, day) * 1.5;
	}
	ALBEDO = c;
}
