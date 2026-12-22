shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Engine flame on an open cone. UV.y runs from the engine to the tip.
uniform vec3 color : source_color = vec3(0.25, 0.75, 1.0);
uniform float power = 1.0;
uniform float knots = 0.0;       // bright knots along it, as in a real jet
uniform bool instanced = false;  // then each one sends how visible it is
varying float seen;
void vertex() { seen = instanced ? INSTANCE_CUSTOM.x : 1.0; }
void fragment() {
	float body = pow(1.0 - UV.y, 1.6);
	float face = pow(clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 1.5);
	float flick = 0.85 + 0.15 * sin(TIME * 90.0 + UV.y * 26.0);
	float knot = pow(0.5 + 0.5 * cos(UV.y * 40.0 - 0.6), 4.0) * smoothstep(0.75, 0.1, UV.y);
	vec3 plain = color * 2.2 + vec3(1.0) * pow(1.0 - UV.y, 5.0) * 1.6;
	// It starts out clear, so that the engine shows.
	vec3 jet = (color * 1.5 + (color * 2.2 + 0.7) * knot) * smoothstep(0.0, 0.16, UV.y);
	ALBEDO = mix(plain, jet, knots) * body * face * flick * power * seen;
}
