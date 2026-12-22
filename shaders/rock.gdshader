shader_type spatial;
// Rocks. The glow in their cracks and round their outline tells what they are:
// blue is harmless, red is on its way to you, gold holds fuel.
// Each one sends: x danger 0-1, y flash when hit 0-1, z 1 or more if golden plus
// a number of its own below 1, w how far it has faded in 0-1.
// UV: x how deep in a crater, y how high.
uniform sampler2D stone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 calm : source_color = vec3(0.22, 0.42, 1.0);
uniform vec3 hot : source_color = vec3(1.0, 0.05, 0.12);
uniform vec3 gold : source_color = vec3(1.0, 0.62, 0.08);
varying vec4 info;
varying vec3 local;
varying vec3 facing;
varying mat3 turn;
varying float size;
varying float dist;

void vertex() {
	info = INSTANCE_CUSTOM;
	size = length(MODEL_MATRIX[0].xyz);
	mat4 seen = VIEW_MATRIX * MODEL_MATRIX;
	turn = mat3(seen) / size;
	facing = NORMAL;
	dist = length((seen * vec4(VERTEX, 1.0)).xyz);
	// Bigger rocks get more detail, not bigger detail.
	local = VERTEX * (0.30 + size * 0.045) + fract(info.z) * 7.0;
}

vec4 look(vec3 p, vec3 w) {
	return texture(stone, p.zy) * w.x + texture(stone, p.xz) * w.y + texture(stone, p.xy) * w.z;
}

void fragment() {
	// Below 0: see-through because it is right at the camera, but fully lit.
	float there = info.w < 0.0 ? -info.w : info.w * 2.5;
	float lit_in = info.w < 0.0 ? 1.0 : info.w;
	// Fading in: first more and more of its points show, still black against the
	// dark, then it gets its light.
	if (there < 0.999 && fract(52.9829189 * fract(dot(floor(FRAGCOORD.xy), vec2(0.06711056, 0.00583715)))) >= there) discard;
	vec3 n = normalize(facing);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	float own = fract(info.z);
	float golden = step(1.0, info.z);
	float heat = info.x;
	float detail = 1.0 - smoothstep(200.0, 480.0, dist);

	// The stone leans the light about.
	vec3 q = local * 1.7;
	vec2 ax = texture(stone, q.zy).rg - 0.5;
	vec2 ay = texture(stone, q.xz).rg - 0.5;
	vec2 az = texture(stone, q.xy).rg - 0.5;
	vec3 lean = vec3(0.0, ax.y, ax.x) * w.x + vec3(ay.x, 0.0, ay.y) * w.y + vec3(az.xy, 0.0) * w.z;
	n = normalize(n + lean * 2.6 * detail);
	NORMAL = normalize(turn * n);

	vec4 coarse = look(local * 0.62, w);
	float grain = look(q, w).a;
	vec3 paint = mix(vec3(0.115, 0.12, 0.145), vec3(0.20, 0.165, 0.14), smoothstep(0.35, 0.75, own));
	paint = mix(paint, vec3(0.235, 0.235, 0.25), step(0.86, own));
	paint *= 0.18 + 0.95 * grain * grain * 1.6;
	paint *= mix(1.0, 0.30, smoothstep(0.0, 0.7, UV.x)) * (0.55 + 0.7 * UV.y);
	float seen = smoothstep(0.25, 1.0, lit_in);
	ALBEDO = paint * seen;
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;

	// Cracks: only here and there on a harmless rock, everywhere on one that
	// is coming at you or full of fuel.
	float px = fwidth(coarse.b);
	float width = 0.030 + 0.030 * heat + 0.022 * golden;
	float line = 1.0 - smoothstep(width, width + 0.035 + px, coarse.b);
	float halo = exp(-coarse.b * 9.0) * 0.20;
	float where = smoothstep(0.50, 0.62, coarse.a + 0.10 * UV.x);
	where = max(where, max(smoothstep(0.02, 0.35, heat), golden));
	vec3 c = mix(calm, gold, golden);
	c = mix(c, hot, smoothstep(0.0, 0.45, heat));
	float beat = 1.0 + heat * 2.2 * (0.6 + 0.4 * sin(TIME * 26.0));
	float rim = pow(1.0 - clamp(dot(normalize(turn * facing), VIEW), 0.0, 1.0), 2.6);
	float far = 1.0 - smoothstep(420.0, 720.0, dist);
	float near_dark = mix(0.35, 1.0, detail);
	EMISSION = c * ((line * 1.9 + halo) * where * near_dark * beat
		+ rim * (0.42 + 0.5 * golden + 0.9 * heat) * (0.7 + 0.3 * beat)
		+ 0.018 + 0.06 * golden + heat * 0.10) * mix(0.25, 1.0, far)
		* seen + vec3(0.8, 0.95, 1.0) * info.y * 1.5;
}
