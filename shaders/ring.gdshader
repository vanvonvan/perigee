shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// The planet's rings. UV.x runs from the inner to the outer edge.
uniform vec3 tint : source_color = vec3(0.75, 0.72, 0.85);
float h(float x) { return fract(sin(x * 91.7) * 4375.5); }
float n(float x) { float i = floor(x), f = fract(x); return mix(h(i), h(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void fragment() {
	float r = UV.x;
	float a = n(r * 60.0) * 0.5 + n(r * 17.0) * 0.5;
	a *= smoothstep(0.0, 0.06, r) * (1.0 - smoothstep(0.9, 1.0, r)) * (1.0 - 0.85 * smoothstep(0.02, 0.0, abs(r - 0.62) - 0.02));
	ALBEDO = tint * a * a * 0.55;
}
