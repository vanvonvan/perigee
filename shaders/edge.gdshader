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
uniform float metal = 0.0;   // 0 rock, 1 the ship's plating
uniform float fade_from = 260.0;
uniform float fade_to = 720.0;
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
	local = VERTEX;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	// Fading in: more and more of its points show. The distance blur smooths them.
	if (info.w < 0.999 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= info.w) discard;
	float heat = info.x;
	float px = fwidth(UV.x);
	float w = max(edge_width, px * 0.9);
	float line = 1.0 - smoothstep(w, w + px * 1.4, UV.x);
	float halo = exp(-UV.x / (edge_width * 5.0)) * 0.22;
	float n = noise(local * grain) * 0.6 + noise(local * grain * 2.7) * 0.4;
	vec3 c = mix(edge, gold, info.z);
	c = mix(c, hot, smoothstep(0.0, 0.45, heat));
	float far = 1.0 - smoothstep(fade_from, fade_to, dist);
	float beat = 1.0 + heat * 2.2 * (0.6 + 0.4 * sin(TIME * 26.0));
	ALBEDO = base * (0.45 + n * 1.1) + c * 0.02;
	// Plating: panels of slightly different metal, and light caught at the rim.
	float panel = hash(floor(local * vec3(2.2, 3.0, 1.1)) + 4.0);
	ALBEDO = mix(ALBEDO, base * (0.75 + 0.5 * panel), metal);
	ROUGHNESS = mix(0.62 + n * 0.25, 0.30 + panel * 0.15, metal);
	METALLIC = mix(0.15, 0.55, metal);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * metal;
	vec3 veins = info.z * gold * smoothstep(0.56, 0.72, n) * 1.6;
	EMISSION = edge * rim * 0.35 + (c * (line + halo) * UV.y * edge_power * beat + c * heat * 0.10 + veins) * mix(0.10, 1.0, far) + vec3(0.8, 0.95, 1.0) * info.y * 1.5;
}
