shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Puts far rocks a little out of focus. It is drawn after everything solid and
// before sparks, dust and shots, which therefore stay sharp, as do the stars.
uniform sampler2D screen : hint_screen_texture, filter_linear;
uniform sampler2D depth : hint_depth_texture, filter_nearest;
uniform float from = 170.0;
uniform float to = 480.0;
uniform float most = 0.0052;      // blur radius, as a part of the screen's height
uniform float world_from = 2500.0; // the planet comes into focus as it gets near
uniform float world_to = 11000.0;

void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }

float far_of(vec2 uv, mat4 inv) {
	float d = texture(depth, uv).r;
	if (d <= 0.0) return 1e9;
	vec4 v = inv * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}
float soft(float z) {
	if (z > 1e8) return 0.0;
	if (z > 1500.0) return smoothstep(world_from, world_to, z) * 0.45;
	return smoothstep(from, to, z);
}
void fragment() {
	float z = far_of(SCREEN_UV, INV_PROJECTION_MATRIX);
	float mine = soft(z);
	vec3 sum = texture(screen, SCREEN_UV).rgb;
	float total = 1.0;
	vec2 shape = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) * most;
	// Most of the picture is empty space or close by: nothing soft here or
	// near here means nothing to do.
	float any_soft = mine;
	for (int i = 0; i < 4; i++) {
		vec2 o = vec2(i < 2 ? -0.65 : 0.65, i % 2 == 0 ? -0.65 : 0.65);
		any_soft = max(any_soft, soft(far_of(SCREEN_UV + o * shape, INV_PROJECTION_MATRIX)));
	}
	if (any_soft > 0.02) {
		sum = min(sum, vec3(mix(8.0, 1.0, smoothstep(0.0, 0.3, mine))));
		float a = 0.0;
		for (int i = 1; i <= 12; i++) {
			a += 2.399963;
			float r = sqrt(float(i) / 12.0);
			vec2 uv = SCREEN_UV + vec2(cos(a), sin(a)) * r * shape;
			float tz = far_of(uv, INV_PROJECTION_MATRIX);
			// Something behind this point only shows if this point is itself soft.
			float s = tz > z ? mine : soft(tz);
			float w = smoothstep(r - 0.25, r + 0.05, s);
			vec3 tap = texture(screen, uv).rgb;
			// A lone bright star would show up as a ring of dots.
			w /= 1.0 + 3.0 * max(0.0, max(tap.r, max(tap.g, tap.b)) - 0.5);
			sum += min(tap, vec3(1.2)) * w;
			total += w;
		}
	}
	ALBEDO = sum / total;
}
