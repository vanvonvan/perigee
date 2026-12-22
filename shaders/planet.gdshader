shader_type spatial;
render_mode unshaded;
// A banded world with storms, a night side and a thin bright air.
uniform vec3 sun = vec3(0.0, 0.0, 1.0);
uniform vec3 dark : source_color = vec3(0.03, 0.10, 0.20);
uniform vec3 mid : source_color = vec3(0.07, 0.42, 0.50);
uniform vec3 light : source_color = vec3(0.86, 0.80, 0.70);
uniform vec3 air : source_color = vec3(0.25, 0.85, 1.0);
varying vec3 local;
varying vec3 normal_w;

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
	for (int i = 0; i < 6; i++) { s += a * noise(p); p = p * 2.07 + 5.3; a *= 0.5; }
	return s;
}
void vertex() {
	local = normalize(VERTEX);
	normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 p = local;
	float w = fbm(p * 3.0 + TIME * 0.004);
	float swirl = fbm(vec3(p.x * 4.0, p.y * 13.0, p.z * 4.0) + w * 2.6);
	float band = sin(p.y * 15.0 + w * 5.0 + swirl * 2.0) * 0.5 + 0.5;
	vec3 c = mix(dark, mid, smoothstep(0.1, 0.75, band * 0.6 + swirl * 0.5));
	c = mix(c, light, smoothstep(0.55, 0.85, swirl * 0.75 + band * 0.25));
	float day = dot(normal_w, sun);
	float lit = smoothstep(-0.12, 0.55, day);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 storm = vec3(0.6, 0.8, 1.0) * step(0.985, noise(vec3(floor(TIME * 7.0)) + p * 9.0)) * smoothstep(0.1, -0.2, day) * 0.4;
	ALBEDO = c * lit * 1.05 + c * 0.012 + air * rim * (lit * 1.3 + 0.03) + storm * w;
}
