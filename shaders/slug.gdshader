shader_type spatial;
render_mode unshaded, shadows_disabled;
// A raider's shot. Solid red round a hot core: added light alone would vanish
// in front of a bright planet.
void fragment() {
	float face = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	vec3 rim = vec3(0.75, 0.0, 0.015);
	vec3 body = vec3(1.9, 0.05, 0.02);
	vec3 core = vec3(3.2, 1.3, 0.45);
	ALBEDO = mix(mix(rim, body, smoothstep(0.15, 0.55, face)), core, smoothstep(0.95, 0.998, face));
}
