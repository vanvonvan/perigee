shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
// Air burning round the ship as it dives in. The mesh is a cone round the nose,
// open to the back; UV.y runs from the tip backwards.
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;
uniform vec3 color : source_color = vec3(1.0, 0.5, 0.2);
uniform float power = 0.0;
varying float round_it;
void vertex() { round_it = atan(VERTEX.y, VERTEX.x) / 6.2832; }
void fragment() {
	float n = texture(noise_map, vec2(round_it * 2.0, UV.y * 0.5 - TIME * 2.6)).r * 0.6 + texture(noise_map, vec2(round_it * 5.0, UV.y * 0.9 - TIME * 4.4)).r * 0.4;
	float edge = pow(clamp(1.0 - abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.6);
	float body = smoothstep(0.30, 0.75, n + (1.0 - UV.y) * 0.35) * pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.7) * (0.45 + edge * 0.5);
	ALBEDO = mix(color, vec3(1.0, 0.92, 0.8), smoothstep(0.4, 1.0, body)) * body * power * 3.0;
}
