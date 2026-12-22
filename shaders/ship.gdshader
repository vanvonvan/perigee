shader_type spatial;
// The player's ship. Vertex colour says what a part is: r light or dark paint,
// g a strip of light, b glows with the engine's heat, a how much panelling.
uniform vec3 trim : source_color = vec3(0.12, 0.75, 1.0);
uniform float damage = 0.0;   // 0 whole, 1 wreck
uniform float heat = 0.5;     // of the engine
uniform float power = 1.0;    // of the lights
varying vec3 local;
varying vec3 facing;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise(vec3 x) {
	vec3 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	local = VERTEX;
	facing = NORMAL;
}

void fragment() {
	// Panels: rows along the ship, each cut across at its own places.
	vec2 q = vec2(local.z / 0.72, (abs(facing.y) > 0.62 ? local.x : local.y + 3.0) / 0.46);
	float row = floor(q.x);
	q.y += hash(vec3(row, 3.0, 1.0)) * 0.9;
	vec2 cell = vec2(row, floor(q.y));
	vec2 f = fract(q);
	vec2 px = max(fwidth(q), vec2(1e-4));
	vec2 gap = min(f, 1.0 - f) * vec2(0.72, 0.46);
	vec2 soft = px * vec2(0.72, 0.46);
	float seam = 1.0 - min(smoothstep(0.004, 0.012 + soft.x, gap.x), smoothstep(0.004, 0.012 + soft.y, gap.y));
	seam *= COLOR.a * (1.0 - smoothstep(0.15, 0.5, max(px.x, px.y)));
	float tone = hash(vec3(cell, 7.0));
	float grime = noise(local * vec3(5.0, 5.0, 1.3));

	vec3 dark = vec3(0.045, 0.052, 0.07);
	vec3 pale = vec3(0.46, 0.50, 0.57);
	float light = COLOR.r;
	// A few panels in the other paint, and a band of colour round the nose.
	light = mix(light, 0.12, step(0.86, tone) * COLOR.a * step(0.5, light));
	vec3 paint = mix(dark, pale, light) * (0.80 + 0.30 * tone * COLOR.a) * (0.72 + 0.42 * grime);
	float band = (step(-3.18, local.z) * step(local.z, -2.86) + step(-2.74, local.z) * step(local.z, -2.67)) * step(0.5, COLOR.r);
	paint = mix(paint, trim * 0.30, band);
	paint *= (1.0 - 0.75 * seam) * (1.0 - step(0.01, COLOR.b) * 0.9);

	// Burnt patches spread as the hull goes, with embers at their rims.
	float n = noise(local * 1.7 + 5.0) * 0.62 + noise(local * 5.5) * 0.38;
	float t = mix(0.90, 0.30, clamp(damage, 0.0, 1.0));
	float burnt = smoothstep(t, t + 0.05, n) * step(0.02, damage);
	float ember = burnt * (1.0 - smoothstep(t + 0.01, t + 0.07, n));
	float crack = burnt * smoothstep(0.52, 0.60, noise(local * 7.0)) * smoothstep(0.68, 0.60, noise(local * 7.0));
	float flick = 0.7 + 0.3 * sin(TIME * 9.0 + local.z * 6.0);

	ALBEDO = mix(paint, vec3(0.006, 0.005, 0.005), burnt * 0.94);
	ROUGHNESS = mix(0.36 + 0.22 * grime, 0.95, burnt);
	METALLIC = 0.25 * (1.0 - burnt);
	SPECULAR = 0.55;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.5);
	float w = fwidth(UV.x);
	float line = (1.0 - smoothstep(0.008 + w * 0.6, 0.008 + w * 1.8, UV.x)) * UV.y;
	vec3 glow = trim * (line * 0.75 + rim * 0.08) * power * (1.0 - burnt);
	glow += (trim * 2.6 + 0.25) * COLOR.g * power * (1.0 - 0.8 * burnt);
	// Vents glow orange; the throat of the engine (light paint) deep blue to white.
	vec3 warm = COLOR.r > 0.5 ? mix(vec3(0.0, 0.10, 0.34), vec3(0.7, 0.93, 1.0), smoothstep(0.45, 1.0, COLOR.b)) * mix(0.6, 3.2, smoothstep(0.5, 1.0, COLOR.b)) : vec3(1.0, 0.30, 0.05) * 2.4;
	glow += warm * COLOR.b * heat;
	glow += vec3(1.0, 0.22, 0.02) * (ember * 0.9 + crack * 0.35) * flick;
	EMISSION = glow;
}
