shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Engine flame on an open cone. UV.y runs from the engine to the tip.
uniform vec3 color : source_color = vec3(0.25, 0.75, 1.0);
uniform float power = 1.0;
uniform bool instanced = false;  // then each one sends how visible it is
varying float seen;
void vertex() { seen = instanced ? INSTANCE_CUSTOM.x : 1.0; }
void fragment() {
	float body = pow(1.0 - UV.y, 1.6);
	float face = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	float flick = 0.85 + 0.15 * sin(TIME * 90.0 + UV.y * 26.0);
	ALBEDO = (color * 2.2 + vec3(1.0) * pow(1.0 - UV.y, 5.0) * 1.6) * body * face * flick * power * seen;
}
