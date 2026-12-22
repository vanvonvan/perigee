shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
varying vec3 local;
void vertex() { local = VERTEX; }
void fragment() {
	float k = 1.0 - smoothstep(0.1, 0.5, abs(local.z));
	ALBEDO = mix(vec3(0.05, 0.6, 1.0), vec3(0.85, 1.0, 1.0), 0.45) * 5.0 * k;
}
