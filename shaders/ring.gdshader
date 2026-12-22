shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
// The planet's rings. UV.x runs from the inner to the outer edge.
uniform sampler3D noise_map : repeat_enable, filter_linear;
uniform vec3 tint : source_color = vec3(0.75, 0.72, 0.85);
uniform vec3 sun = vec3(0.0, 0.0, 1.0);
varying vec3 local;
varying vec3 sun_l;
float h(float x) { return fract(sin(x * 91.7) * 4375.5); }
float n(float x) { float i = floor(x), f = fract(x); return mix(h(i), h(i + 1.0), f * f * (3.0 - 2.0 * f)); }
void vertex() {
	local = VERTEX;
	sun_l = normalize(inverse(mat3(MODEL_MATRIX)) * sun);
}
void fragment() {
	float r = UV.x;
	float px = fwidth(r);
	float a = n(r * 17.0) * 0.55 + mix(n(r * 60.0), 0.5, smoothstep(0.004, 0.02, px)) * 0.30 + mix(n(r * 240.0), 0.5, smoothstep(0.001, 0.005, px)) * 0.22;
	a = smoothstep(0.22, 0.85, a);
	a *= smoothstep(0.0, 0.06, r) * (1.0 - smoothstep(0.9, 1.0, r)) * (1.0 - 0.9 * smoothstep(0.02, 0.0, abs(r - 0.62) - 0.02));
	// Close by, it turns out to be made of pieces.
	float bits = texture(noise_map, local * 45.0).r * 0.5 + texture(noise_map, local * 130.0).r * 0.5;
	a *= mix(0.72 + 0.5 * smoothstep(0.30, 0.70, bits), 1.0, smoothstep(0.0003, 0.0012, px));
	// The planet's shadow falls across it.
	vec3 s = normalize(sun_l);
	float along = dot(local, s);
	float dark = along < 0.0 ? 1.0 - smoothstep(0.97, 1.02, length(local - s * along)) : 0.0;
	ALBEDO = tint * mix(0.62, 0.012, dark);
	float dist = -VERTEX.z;
	ALPHA = clamp(a * 0.62, 0.0, 1.0) * smoothstep(20.0, 260.0, dist);
}
