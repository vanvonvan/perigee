shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Specks that fill a box round the camera for ever, drawn out along the way
// the ship flies. They are what makes speed visible.
uniform vec3 eye;
uniform vec3 velocity;
uniform float box = 170.0;
uniform float streak = 0.018;
uniform float strength = 1.0;
varying float glow;
varying vec2 at;

void vertex() {
	vec3 seed = INSTANCE_CUSTOM.xyz * box;
	vec3 rel = mod(seed - eye, box) - box * 0.5;
	vec3 tail = -velocity * streak * (0.6 + INSTANCE_CUSTOM.w);
	vec3 mid = rel + tail * UV.y;
	vec3 side = normalize(cross(tail + vec3(1e-4), mid));
	float wide = 0.035 + 0.05 * INSTANCE_CUSTOM.w;
	wide = max(wide, length(rel) * 0.0007);
	vec3 world = eye + mid + side * (UV.x - 0.5) * wide * 2.0;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	float d = length(rel);
	glow = (1.0 - smoothstep(box * 0.30, box * 0.5, d)) * smoothstep(3.0, 12.0, d) * (0.3 + INSTANCE_CUSTOM.w);
	at = UV;
}

void fragment() {
	float across = 1.0 - abs(at.x - 0.5) * 2.0;
	ALBEDO = vec3(0.55, 0.75, 1.0) * glow * strength * across * (1.0 - at.y * 0.8);
}
