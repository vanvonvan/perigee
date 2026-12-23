shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, blend_mix;
// A dead star: black, with a hot disc round it, and it bends the light of
// whatever is behind. Drawn on a square that faces the camera.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depths : hint_depth_texture, repeat_disable, filter_nearest;
uniform float roll = 0.0;    // how the disc's axis leans on the screen
uniform float tilt = 0.3;    // -1..1, how much of the disc's face is seen
uniform float there = 1.0;
const float WIDE = 6.0;      // the square's half width, in radii of the star

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise(vec2 x) {
	vec2 i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
// Glowing gas at a point of the disc's plane, brighter where it comes nearer.
vec3 gas(vec2 q) {
	float far = length(q);
	float a = atan(q.y, q.x);
	float spin = TIME * 2.6 / pow(max(far, 1.0), 1.5);
	vec2 u = vec2(cos(a + spin * 3.0), sin(a + spin * 3.0));
	float streaks = noise(vec2(far * 9.0, 3.0) + u * 1.6) * 0.65 + noise(vec2(far * 24.0, 9.0) + u * 3.0) * 0.35;
	float in_ = smoothstep(1.55, 1.95, far) * (1.0 - smoothstep(2.6, 4.3, far));
	vec3 warm = mix(vec3(1.0, 0.86, 0.66), vec3(0.90, 0.17, 0.10), smoothstep(1.7, 3.6, far));
	return warm * in_ * (0.10 + 2.6 * streaks * streaks * streaks) * (1.0 + 0.65 * q.x / max(far, 0.1)) * 1.15;
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0) * WIDE;
	float far = length(p);
	// Light passing close comes from farther round.
	vec2 px = vec2(dFdx(SCREEN_UV.x) / dFdx(p.x), dFdy(SCREEN_UV.y) / dFdy(p.y));
	float bend = 2.6 * (1.0 - smoothstep(1.8, 4.6, far));
	vec2 from = p - p / max(far * far, 0.2) * bend;
	vec2 spot = clamp(SCREEN_UV + (from - p) * px, vec2(0.002), vec2(0.998));
	// Only what is behind the star is bent; the ship in front must not show twice.
	// Neighbours too, or the softened edges of near things stay as outlines.
	vec2 dot_ = 2.0 / VIEWPORT_SIZE;
	for (int i = 0; i < 5; i++) {
		vec2 at_ = spot + dot_ * vec2(i == 1 ? 1.0 : (i == 2 ? -1.0 : 0.0), i == 3 ? 1.0 : (i == 4 ? -1.0 : 0.0));
		float z = textureLod(depths, at_, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec4 at = INV_PROJECTION_MATRIX * vec4(at_ * 2.0 - 1.0, z * 2.0 - 1.0, 1.0);
#else
		vec4 at = INV_PROJECTION_MATRIX * vec4(at_ * 2.0 - 1.0, z, 1.0);
#endif
		if (abs(at.w) > 1e-7 && at.z / at.w > VERTEX.z) {
			spot = SCREEN_UV;
			break;
		}
	}
	vec3 c = textureLod(screen, spot, 0.0).rgb;
	float w = fwidth(far);
	c *= smoothstep(1.0 - w, 1.0 + w, far) * smoothstep(0.9, 1.5, far);
	// The disc: its far half goes behind the hole, and is seen again bent up over it.
	float s = sin(roll), k = cos(roll);
	vec2 q = vec2(p.x * k - p.y * s, p.x * s + p.y * k);
	float open = sign(tilt) * max(abs(tilt), 0.10);
	bool front = q.y * open < 0.0;
	vec3 disc = gas(vec2(q.x, q.y / open));
	float hole = smoothstep(1.0 - w, 1.0 + w, far);
	disc *= front ? 1.0 : hole;
	c += disc;
	float rim = exp(-pow((far - 1.12) / 0.07, 2.0)) + 0.35 * exp(-pow((far - 1.36) / 0.13, 2.0));
	c += vec3(1.0, 0.72, 0.45) * rim * 1.7 * (0.75 + 0.35 * q.x / max(far, 0.1));
	ALBEDO = c;
	ALPHA = there * clamp(max(1.0 - smoothstep(2.6, 5.2, far), dot(disc, vec3(0.9))), 0.0, 1.0);
}
