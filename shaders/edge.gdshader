shader_type spatial;
// Dark facets with glowing edges, for rocks, wreckage and the ship.
// UV.x is the distance to the nearest edge, in the model's own units.
// Instances (rocks) also send: x heat 0-1, y flash 0-1, z golden 0 or 1, w how
// far it has faded in 0-1.
uniform vec3 base : source_color = vec3(0.05, 0.06, 0.09);
uniform vec3 edge : source_color = vec3(0.30, 0.45, 0.95);
uniform vec3 hot : source_color = vec3(1.0, 0.06, 0.16);
uniform vec3 gold : source_color = vec3(1.0, 0.66, 0.08);
uniform float edge_width = 0.02;
uniform float edge_power = 1.6;
uniform float grain = 3.0;
uniform float windows = 0.0; // small lit windows, for the station's outside
uniform float stripes = 0.0; // warning stripes, for gates
uniform float coarse = 1.0;  // bigger panels and windows, for things seen from far off
uniform float metal = 0.0;   // 0 rock, 1 the ship's plating
uniform float fade_from = 260.0;
uniform float fade_to = 720.0;
uniform bool cooling = false;  // wreckage: glows at first, then goes dark
uniform bool instanced = false;
varying vec4 info;
varying vec3 local;
varying float dist;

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
	info = instanced ? INSTANCE_CUSTOM : vec4(0.0, 0.0, 0.0, 1.0);
	if (cooling) info = vec4(0.0, 0.0, INSTANCE_CUSTOM.y, 1.0);
	local = VERTEX;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float cooled = cooling ? info.z : 0.0;
	// Fading in: more and more of its points show.
	if (info.w < 0.999 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= info.w) discard;
	float heat = info.x;
	float px = fwidth(UV.x);
	float w = max(edge_width, px * 0.9);
	float line = 1.0 - smoothstep(w, w + px * 1.4, UV.x);
	float halo = exp(-UV.x / (edge_width * 5.0)) * 0.22;
	float n = noise(local * grain) * 0.6 + noise(local * grain * 2.7) * 0.4;
	float golden = cooling ? 0.0 : info.z;
	vec3 c = mix(edge, gold, golden);
	c = mix(c, hot, smoothstep(0.0, 0.45, heat));
	float far = 1.0 - smoothstep(fade_from, fade_to, dist);
	float beat = 1.0 + heat * 2.2 * (0.6 + 0.4 * sin(TIME * 26.0));
	ALBEDO = base * (0.45 + n * 1.1) + c * 0.02;
	// Plating: panels of slightly different metal, and light caught at the rim.
	float panel = hash(floor(local / coarse * vec3(2.2, 3.0, 1.1)) + 4.0);
	ALBEDO = mix(ALBEDO, base * (0.75 + 0.5 * panel), metal);
	ROUGHNESS = mix(0.62 + n * 0.25, 0.30 + panel * 0.15, metal);
	METALLIC = mix(0.15, 0.55, metal);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * metal;
	if (stripes > 0.0) {
		float band = smoothstep(0.42, 0.5, abs(fract((local.x + local.y) / 13.0) - 0.5) * 2.0 - 0.02);
		ALBEDO = mix(ALBEDO, c * 0.5, band * stripes);
		EMISSION = c * band * stripes * 0.22;
	}
	vec3 lamps = vec3(0.0);
	if (windows > 0.0) {
		vec3 cell = local / coarse / vec3(4.5, 4.5, 6.0);
		vec3 f = abs(fract(cell) - 0.5);
		float on = step(0.90, hash(floor(cell) + 0.5)) * step(max(f.y, f.z), 0.24);
		lamps = mix(vec3(1.0, 0.75, 0.4), vec3(0.5, 0.85, 1.0), step(0.6, hash(floor(cell) + 7.0))) * on * windows;
	}
	vec3 veins = golden * gold * smoothstep(0.56, 0.72, n) * 1.6;
	EMISSION = (stripes > 0.0 ? EMISSION : vec3(0.0)) + lamps + edge * rim * 0.35 + (c * (line + halo) * UV.y * edge_power * beat + c * heat * 0.10 + veins) * mix(0.10, 1.0, far) + vec3(0.8, 0.95, 1.0) * info.y * 1.5;
	if (cooling) EMISSION = EMISSION * pow(1.0 - cooled, 4.0) * 2.5 + edge * smoothstep(0.45, 0.7, n) * pow(1.0 - cooled, 5.0) * 2.0;
}
