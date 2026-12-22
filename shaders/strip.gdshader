shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Lights in the station. UV.x is how far along; UV.y: 0 long strips, 1 rings, 2 the ends.
uniform vec3 near_color : source_color = vec3(0.15, 0.85, 1.0);
uniform vec3 far_color : source_color = vec3(1.0, 0.25, 0.75);
uniform float total = 2700.0;
void fragment() {
	vec3 c = mix(near_color, far_color, smoothstep(0.1, 0.9, UV.x / total));
	float run = pow(0.5 + 0.5 * sin(UV.x * 0.045 - TIME * 9.0), 6.0);
	float power = UV.y < 0.5 ? 0.7 + run * 3.2 : (UV.y < 1.5 ? 1.5 + run * 2.5 : 3.0 + sin(TIME * 5.0));
	ALBEDO = c * power;
}
