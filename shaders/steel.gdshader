shader_type spatial;
// Steel spheres: nothing breaks them. Smooth and shiny, so they can't be taken
// for rock. The strip of light turns red when one is in the way.
// Each one sends: x danger 0-1, z a number of its own, w fading in as for rocks.
uniform vec3 calm : source_color = vec3(0.75, 0.9, 1.0);
uniform vec3 hot : source_color = vec3(1.0, 0.05, 0.10);
uniform vec3 sky_a : source_color = vec3(0.34, 0.09, 0.46);
uniform vec3 sky_b : source_color = vec3(0.03, 0.27, 0.42);
varying vec4 info;
varying vec3 local;
varying mat3 turn;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() {
	info = INSTANCE_CUSTOM;
	local = normalize(VERTEX);
	turn = mat3(VIEW_MATRIX);
}
void fragment() {
	float there = info.w < 0.0 ? -info.w : info.w * 2.5;
	if (there < 0.999 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= there) discard;
	float seen = info.w < 0.0 ? 1.0 : smoothstep(0.25, 1.0, info.w);
	vec3 p = normalize(local);
	float px = length(fwidth(p));
	// Plates: rows between the poles, each cut into its own number of pieces.
	float lat = asin(clamp(p.y, -1.0, 1.0)) / 3.14159 + 0.5;
	float row = floor(lat * 9.0);
	float many = 4.0 + floor(10.0 * sin((row + 0.5) / 9.0 * 3.14159));
	float lon = (atan(p.z, p.x) / 6.28318 + 0.5) * many + row * 0.37;
	float plate = hash(vec2(floor(mod(lon, many)), row) + floor(info.z * 50.0));
	vec2 e = vec2(abs(fract(lon) - 0.5) * 6.28318 / many * cos((lat - 0.5) * 3.14159), abs(fract(lat * 9.0) - 0.5) * 3.14159 / 9.0);
	vec2 edge = vec2(3.14159 / many * cos((lat - 0.5) * 3.14159), 3.14159 / 18.0) - e;
	float seam = 1.0 - smoothstep(0.010, 0.014 + px * 1.5, min(edge.x, edge.y));
	float strip = 1.0 - smoothstep(0.035, 0.040 + px * 1.5, abs(p.y));
	// In dashes, so that you can see it spin.
	float dash = abs(fract((atan(p.z, p.x) / 6.28318 + 0.5) * 7.0) - 0.5);
	strip *= smoothstep(0.10, 0.12 + px * 2.0, dash);
	float frame = 1.0 - smoothstep(0.085, 0.090 + px * 1.5, abs(p.y));

	vec3 metal = vec3(0.50, 0.53, 0.58) * (0.72 + 0.42 * plate);
	metal = mix(metal, vec3(0.09, 0.10, 0.12), max(seam * 0.85, frame));
	ALBEDO = metal * seen;
	METALLIC = 0.65;
	ROUGHNESS = 0.20 + 0.16 * plate + 0.3 * seam;
	SPECULAR = 0.7;
	// What it mirrors: the colours of this world's sky.
	vec3 r = reflect(-VIEW, NORMAL) * turn;
	vec3 sky = mix(sky_b, sky_a, smoothstep(-0.5, 0.7, r.y + 0.35 * sin(r.x * 3.0 + r.z * 2.0)));
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	vec3 shine = sky * (0.30 + 0.9 * rim) * (1.0 - 0.8 * max(seam, frame));
	float heat = smoothstep(0.0, 0.4, info.x);
	float beat = 0.7 + 0.3 * sin(TIME * (3.0 + 22.0 * heat) + info.z * 40.0);
	vec3 lamp = mix(calm * 0.9, hot * 4.0, heat) * strip * beat;
	EMISSION = (shine + lamp + hot * heat * (0.10 + rim * 0.9)) * seen;
}
