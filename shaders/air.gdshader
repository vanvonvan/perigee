shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never;
// The glow round the planet's edge, on a slightly bigger sphere seen from inside.
uniform vec3 sun = vec3(0.0, 0.0, 1.0);
uniform vec3 air : source_color = vec3(0.2, 0.75, 1.0);
varying vec3 normal_w;
void vertex() { normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }
void fragment() {
	float k = clamp(-dot(-NORMAL, VIEW), 0.0, 1.0);
	k = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float lit = smoothstep(-0.35, 0.5, dot(normal_w, sun));
	ALBEDO = air * pow(k, 3.0) * 4.0 * (lit + 0.04);
}
