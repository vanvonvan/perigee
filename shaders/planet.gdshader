shader_type spatial;
render_mode unshaded;
// All the planets. Everything happens in the ball's own space, where its radius
// is 1. What the colours mean:
//   ocean:  a deep water  b shallows  c green land  d dry land
//   desert: a canyons     b plains    c dunes       d frost and dust
//   gas:    a dark bands  b bands     c bright      d storms
//   ice:    a deep ice    b ice       c snow        d dirt in the cracks
//   lava:   a crust       b ridges    c glow        d hottest
//   storm:  a depths      b cloud     c tops        d lightning
uniform sampler3D noise_map : repeat_enable, filter_linear;
uniform int kind = 0;
uniform vec3 a : source_color;
uniform vec3 b : source_color;
uniform vec3 c : source_color;
uniform vec3 d : source_color;
uniform vec3 air : source_color;
uniform float thick = 1.0;
uniform float clouds = 0.5;
uniform vec3 sun = vec3(0.0, 0.0, 1.0);   // in the world
uniform float turned = 0.0;               // how far the clouds have moved
varying vec3 local;
varying vec3 sun_l;
varying vec3 eye;

// One layer of noise about 0; layers too fine for the screen fade out.
float layer(vec3 p, float f, float px) {
	if (px * f > 0.035) return 0.0;
	// Rounded steps between the texels, or slopes would show the grid.
	vec3 q = p * f * 64.0 + 0.5, i = floor(q), k = q - i;
	q = (i + mix(k, k * k * (3.0 - 2.0 * k), 0.8) - 0.5) / 64.0;
	return (texture(noise_map, q).r - 0.5) * (1.0 - smoothstep(0.012, 0.035, px * f));
}
// The bending of coasts and of veins hardly changes from one point to the next,
// so it is worked out once for each pixel and handed on.
vec3 land_bend(vec3 p, float px) {
	return vec3(layer(p + 0.3, 0.9, px), layer(p + 0.7, 0.8, px), layer(p + 0.1, 0.7, px)) * 0.16;
}
vec3 vein_bend(vec3 p, float px) {
	return vec3(layer(p + 0.5, 2.6, px), layer(p + 0.2, 2.3, px), layer(p, 2.1, px)) * 0.10;
}
float land(vec3 p, vec3 bend, float px) {
	p += bend;
	return 0.5 + layer(p, 0.36, px) * 0.95 + layer(p, 1.15, px) * 0.42 + layer(p, 3.7, px) * 0.17 + layer(p, 11.0, px) * 0.075 + layer(p, 33.0, px) * 0.032 + layer(p, 97.0, px) * 0.013;
}
// Thin lines that branch: canyons, cracks, lava.
float veins(vec3 p, vec3 bend, float px) {
	vec3 q = p + bend;
	float big = 1.0 - smoothstep(0.0, 0.060 + px * 3.0, abs(layer(q, 0.75, px)));
	float small = 1.0 - smoothstep(0.0, 0.055 + px * 9.0, abs(layer(q + 0.4, 2.2, px)));
	return max(big, small * 0.6);
}
float height(vec3 p, vec3 lb, vec3 vb, float px) {
	float h = land(p, lb, px);
	if (kind == 0) return max(h, 0.52);
	if (kind == 1) return h - 0.10 * veins(p, vb, px) + 0.012 * sin(h * 95.0);
	if (kind == 3) return h * 0.35 - 0.09 * veins(p, vb, px);
	return h * 0.8 - 0.12 * veins(p, vb, px);
}
float cover(vec3 p, float px, bool rough) {
	float s = turned;
	p = vec3(p.x * cos(s) - p.z * sin(s), p.y, p.x * sin(s) + p.z * cos(s));
	vec3 q = p * vec3(1.0, 1.5, 1.0);
	q += vec3(layer(q, 0.8, px), layer(q + 0.4, 0.9, px), layer(q + 0.8, 0.7, px)) * 0.26;
	if (rough) return 0.5 + layer(q, 0.55, px) * 0.75 + layer(q, 1.9, px) * 0.45 + layer(q, 6.1, px) * 0.24;
	return 0.5 + layer(q, 0.55, px) * 0.75 + layer(q, 1.9, px) * 0.45 + layer(q, 6.1, px) * 0.24 + layer(q, 19.0, px) * 0.13 + layer(q, 55.0, px) * 0.06 + layer(q, 160.0, px) * 0.03;
}

void vertex() {
	local = normalize(VERTEX);
	mat3 back = inverse(mat3(MODEL_MATRIX));
	sun_l = normalize(back * sun);
	eye = back * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
}

void fragment() {
	vec3 n = normalize(local);
	vec3 s = normalize(sun_l);
	vec3 look = normalize(eye - n);
	float px = length(fwidth(local));
	float day = dot(n, s);
	float lat = abs(n.y);
	vec3 t1 = normalize(cross(n, vec3(0.13, 1.0, 0.07)));
	vec3 t2 = cross(n, t1);
	vec3 paint;
	vec3 glow = vec3(0.0);
	vec3 bump = n;
	float shine = 0.0;
	float night = 1.0 - smoothstep(-0.16, 0.06, day);

	if (kind == 2 || kind == 5) {
		// Nothing but weather. Bands drift past each other and curl at the edges.
		float calm = kind == 2 ? 1.0 : 0.35;
		float swirl = layer(n * vec3(1.0, 2.0, 1.0) + vec3(turned * 0.4, 0.0, 0.0), 0.8, px);
		vec3 q = n * vec3(0.7, mix(2.2, 6.5, calm), 0.7);
		q += swirl * vec3(0.55, 0.20, 0.55);
		q.xz += layer(q, 1.7, px) * 0.20;
		float fine = layer(q, 0.9, px) * 0.9 + layer(q, 2.9, px) * 0.45 + layer(q, 8.7, px) * 0.24 + layer(q, 26.0, px) * 0.13 + layer(q, 70.0, px) * 0.06;
		float band = 0.5 + 0.5 * sin(n.y * mix(7.0, 19.0, calm) + swirl * 5.0 + layer(n, 0.4, px) * 6.0);
		float k = clamp(band * mix(0.40, 0.74, calm) + (0.5 + fine) * mix(0.60, 0.28, calm), 0.0, 1.0);
		paint = mix(a, b, smoothstep(0.15, 0.55, k));
		paint = mix(paint, c, smoothstep(0.50, 0.88, k));
		// One great storm, and small ones.
		vec3 at = normalize(vec3(0.75, -0.34, 0.60));
		vec2 o = vec2(dot(n - at, normalize(cross(at, vec3(0.0, 1.0, 0.0)))), (n.y - at.y) * 1.8);
		float r = length(o) * 4.2;
		if (r < 1.6 && dot(n, at) > 0.0) {
			float turn = atan(o.y, o.x) + 3.5 / (0.35 + r) + turned * 6.0;
			float arm = 0.5 + 0.5 * sin(turn * 2.0 + r * 9.0 + fine * 5.0);
			vec3 eyewall = mix(d, c, arm * 0.6) * (0.75 + fine * 0.7);
			paint = mix(paint, eyewall, smoothstep(1.35, 0.75, r + fine * 0.5));
		}
		bump = normalize(n + (t1 * (layer(q + t1 * 0.01, 2.9, px) - layer(q, 2.9, px)) + t2 * (layer(q + t2 * 0.01, 2.9, px) - layer(q, 2.9, px))) * -3.0);
		if (kind == 5) {
			// Lightning, deep in the clouds of the night side.
			vec3 cell = floor(n * 5.0);
			float near_it = smoothstep(0.42, 0.0, length(fract(n * 5.0) - 0.5));
			float beat = fract(sin(dot(cell, vec3(12.99, 78.2, 37.7)) + floor(TIME * 7.0) * 3.17) * 43758.5);
			glow += d * step(0.97, beat) * near_it * near_it * smoothstep(0.35, 0.8, 0.5 + fine) * (0.25 + night) * 1.6;
		}
	} else {
		vec3 lb = land_bend(n, px);
		vec3 vb = kind == 0 ? vec3(0.0) : vein_bend(n, px);
		float h = height(n, lb, vb, px);
		float e = max(px * 1.6, 0.0007);
		float steep = kind == 3 ? 0.085 : (kind == 1 ? 0.09 : 0.13);
		// Down low, under a low sun, full relief would be all black shadow.
		steep *= mix(0.35, 1.0, smoothstep(0.02, 0.4, length(eye) - 1.0));
		// No slopes to work out in the dark or on open sea.
		if (day > -0.18 && !(kind == 0 && h < 0.5201)) {
			bump = normalize(n - (t1 * (height(normalize(n + t1 * e), lb, vb, px) - h) + t2 * (height(normalize(n + t2 * e), lb, vb, px) - h)) / e * steep);
		}
		float v = kind == 0 ? 0.0 : veins(n, vb, px);
		float rough = layer(n, 21.0, px);
		if (kind == 0) {
			float dry = smoothstep(0.525, 0.532, h);
			float up = clamp((h - 0.53) * 4.5, 0.0, 1.0);
			vec3 ground = mix(c, d, smoothstep(0.10, 0.55, up + rough * 0.9 + layer(n, 1.7, px) * 0.8));
			ground = mix(ground, vec3(0.75, 0.80, 0.86), smoothstep(0.62, 0.85, up + rough * 0.5));
			vec3 water = mix(a, b, smoothstep(0.42, 0.528, h));
			paint = mix(water, ground * (0.8 + rough), dry);
			float cap = smoothstep(0.80, 0.87, lat + layer(n, 2.4, px) * 0.22);
			paint = mix(paint, vec3(0.80, 0.87, 0.94), cap);
			shine = (1.0 - dry) * (1.0 - cap);
			// Towns, where the land is low.
			vec2 g = vec2(atan(n.z, n.x) * 2200.0, n.y * 2200.0);
			float town = smoothstep(0.02, 0.22, layer(n + 0.3, 2.6, px)) * smoothstep(0.0, 0.18, layer(n, 13.0, px) + 0.05);
			float dots = fract(sin(dot(floor(g), vec2(12.99, 78.23))) * 43758.5);
			float lamp = mix(0.05 + 1.1 * smoothstep(0.02, 0.22, layer(n, 27.0, px) + layer(n, 60.0, px)), smoothstep(0.55, 1.0, dots) * smoothstep(0.6, 0.1, length(fract(g) - 0.5)) * 2.6, 1.0 - smoothstep(0.00016, 0.0005, px));
			glow += vec3(1.0, 0.66, 0.28) * town * lamp * dry * (1.0 - cap) * night * 1.5;
		} else if (kind == 1) {
			paint = mix(a, b, smoothstep(0.25, 0.50, h + rough * 0.25));
			paint = mix(paint, c, smoothstep(0.50, 0.72, h + rough * 0.35));
			paint *= 0.86 + 0.20 * sin(h * 95.0);
			paint = mix(paint, a * 0.7, v * 0.65);
			paint = mix(paint, d, smoothstep(0.88, 0.94, lat + layer(n, 2.4, px) * 0.20));
		} else if (kind == 3) {
			paint = mix(b, c, smoothstep(0.36, 0.60, h * 1.6 + rough * 0.3 + layer(n, 1.3, px) * 0.6));
			paint = mix(paint, a, v * 0.85);
			paint = mix(paint, d, smoothstep(0.55, 1.0, v) * smoothstep(0.0, 0.2, layer(n + 0.6, 0.8, px)) * 0.8);
			shine = 0.35;
		} else {
			paint = mix(a, b, smoothstep(0.30, 0.65, h + rough * 0.4));
			float flow = v * smoothstep(0.02, 0.22, layer(n + 0.2, 0.9, px));
			float lake = smoothstep(0.24, 0.17, land(n, lb, px));
			float hot = max(flow, lake) * (0.75 + 0.25 * sin(TIME * 0.8 + layer(n, 5.0, px) * 20.0));
			glow += mix(c, d * 1.6, smoothstep(0.55, 1.0, hot)) * hot * hot * 2.4;
		}
	}

	// Light: soft where the air scatters it, sunset colours along the edge of night.
	float sunny = clamp(dot(bump, s), 0.0, 1.0);
	float lit = mix(sunny, smoothstep(-0.12, 0.6, dot(bump, s)), 0.45) * smoothstep(-0.14, 0.12, day);
	vec3 dusk = mix(vec3(1.0), vec3(1.25, 0.72, 0.45), exp(-pow((day - 0.02) / 0.16, 2.0)) * min(1.0, thick));
	vec3 light = vec3(1.0, 0.96, 0.90) * lit * dusk * 1.9;
	vec3 color = paint * (light + air * 0.010) + glow;
	if (shine > 0.0) {
		vec3 half_way = normalize(look + s);
		float glint = pow(max(0.0, dot(normalize(mix(n, bump, 0.5)), half_way)), 160.0) * 0.8 + pow(max(0.0, dot(n, half_way)), 24.0) * 0.05;
		color += vec3(1.0, 0.88, 0.70) * glint * shine * smoothstep(-0.05, 0.15, day);
	}
	if (clouds > 0.0) {
		float from = mix(0.80, 0.42, clouds);
		float over = smoothstep(from, from + 0.34, cover(n, px, false));
		float shade = day > -0.14 ? smoothstep(from, from + 0.34, cover(normalize(n + s * 0.014), px, true)) : 0.0;
		color *= 1.0 - 0.55 * shade * (1.0 - over) * lit;
		vec3 tops = (kind == 0 ? vec3(0.92, 0.95, 1.0) : mix(d, vec3(1.0), 0.15)) * (light * (1.0 - 0.45 * shade * over) + air * 0.015);
		color = mix(color, tops, over * (kind == 0 ? 0.94 : 0.70));
	}
	// Air: the more of it to look through, the more it hides.
	float slant = clamp(dot(n, look), 0.0, 1.0);
	float haze = clamp(exp(-slant * 7.0) * 0.9 * thick + 0.006 * thick, 0.0, 0.92);
	float haze_lit = smoothstep(-0.22, 0.35, day);
	vec3 low_sun = mix(air, vec3(1.0, 0.50, 0.22), exp(-pow((day + 0.02) / 0.14, 2.0)) * 0.65);
	color = mix(color, low_sun * haze_lit * 1.05, haze * (0.35 + 0.65 * haze_lit));
	ALBEDO = color;
}
